extends Node

# ==============================================================================
# SaveSystem — persistência do progresso do jogador.
#
# NÃO declara `class_name`: o nome global já vem do autoload registrado em
# project.godot. Declarar os dois cria colisão de identificador e faz o
# compilador resolver `SaveSystem.metodo()` como chamada estática da classe
# (erro: "Cannot call non-static function ... on the class ... directly").
# Para instanciar uma segunda cópia nos testes, use
# `load("res://scripts/autoload/SaveSystem.gd").new()`.
# ==============================================================================

# --- Caminhos ---
# O caminho é configurável por instância (e não um const fixo) para que os
# testes automatizados possam usar um arquivo SEPARADO — sem isso, rodar a
# suíte de testes sobrescreveria o save real do jogador.
const SAVE_PATH_PADRAO := "user://save.json"

# Pasta de dados do projeto que rodava SEM config/name.
#
# Antes do MED-01, o jogo gravava em "[unnamed project]" — uma pasta
# compartilhada por TODOS os projetos Godot sem nome da máquina. O save antigo
# é resgatado de lá, e só é aceito se o HMAC conferir (ou seja, se for
# realmente um save deste jogo).
const PASTA_SEM_NOME := "[unnamed project]"

# Caminho do arquivo de save, em user://.
#
# A propriedade é pública para que os testes automatizados apontem para um
# arquivo SEPARADO (sem isso, rodar a suíte sobrescreveria o save real do
# jogador). O valor passa por um saneador: um caminho com ".." escaparia da
# pasta do jogo e poderia sobrescrever o save de outro projeto (LOW-01).
var _caminho_save: String = SAVE_PATH_PADRAO

var caminho_save: String:
	get:
		return _caminho_save
	set(valor):
		_caminho_save = _sanear_caminho(valor)

# --- Versionamento do schema ---
# O esquema VIVO e as chaves de verificação moram em SaveIntegrity: os esquemas
# legados (v1, v2) ficam CONGELADOS lá dentro, cada um com a sua semente e a
# sua ordem de campos, para que saves antigos continuem verificáveis.
#
# v1: ouro, nivel, ouro_por_segundo, timestamp_saida, dano_clique (int),
#     nivel_ops, nivel_dano, save_version, hmac
# v2: + nivel_auto, + estado do sistema adaptativo (leitura_dps, leitura_cura,
#     leitura_veneno, olho_adaptacao, eixo_alvo, cooldown_troca)
#     e dano_clique passou a ser float (efeitos multiplicativos de upgrade).
# v3: + inimigo_numero (HIGH-03) e floats quantizados ANTES de gravar e ANTES
#     de assinar (CRIT-01 — o round-trip do JSON quebrava o HMAC de ~0,8% dos
#     saves legítimos).
# v4: + nivel_cura e nivel_veneno (upgrades de estilo da Onda 2), + almas_totais
#     e prestigios (prestígio) e + os dois painéis gerenciais: missoes e
#     conquistas (dicionários, assinados pela serialização canônica).
# v5: + zona (a zona atual do mapa de zonas, índice 0-based).
#
# REGRA DE OURO DA ZONA: o número do inimigo (inimigo_numero) é a verdade da
# progressão e a zona é SEMPRE derivada dele (ZoneCurves.zona_do_indice), em
# qualquer versão do save — inclusive quando o arquivo traz o campo "zona".
# O valor persistido é um espelho legível do save (e a base do "Mapa de
# Atalho" do design): quando diverge do derivado, o DERIVADO vence e o jogador
# é avisado pelo sinal `aviso_save` — o load nunca quebra por causa da zona.
const SaveIntegrity := preload("res://scripts/core/SaveIntegrity.gd")

# --- Limites de sanidade (rangos máximos plausíveis) ---
# Valores acima desses tetos são corrigidos para o teto. Valores abaixo do
# mínimo são corrigidos para o mínimo. Têm o papel de rede de segurança contra
# save corrompido — não substituem a verificação de integridade (HMAC).
#
# Os tetos de OURO e NIVEL vêm de BalanceCurves para que o limite em memória
# (EconomyManager) e o limite do save sejam o mesmo número: assim o jogo nunca
# produz um valor que o próprio save rejeitaria.
const MAX_OURO_POR_SEGUNDO := 1_000_000   # 10^6
const MAX_DANO_CLIQUE := 1_000_000        # 10^6
const MAX_NIVEL_UPGRADE := 5_000          # 5.000
const MAX_LEITURA := 1.0                  # medidores de leitura vão de 0.0 a 1.0
const MAX_OLHO := 100.0                   # Olho de Adaptação vai de 0 a 100
const MAX_COOLDOWN := 3_600.0             # 1 hora de cooldown (segundos)
const MAX_INIMIGO_NUMERO := 100_000        # número do inimigo (curvas exponenciais)
const MAX_ALMAS := 1_000_000              # almas permanentes (prestígio)
const MAX_PRESTIGIOS := 100_000           # número de prestígios realizados

# Tamanho máximo aceito para o arquivo de save (64 KiB). O save real ocupa
# menos de 1 KiB; o limite impede que um arquivo gigante ou malicioso trave o
# carregamento ao ser lido inteiro na memória.
const TAMANHO_MAX_ARQUIVO := 65_536

# Tamanho máximo de CADA painel gerencial (missões/conquistas) já autenticado.
# O conteúdo é validado pelos próprios gerenciadores; este limite existe para
# que um payload enorme não ocupe memória desnecessariamente.
const TAMANHO_MAX_PAYLOAD := 16_384

# Comprimento esperado de um HMAC-SHA256 em hexadecimal.
const TAMANHO_HMAC_HEX := 64

# As sementes que derivam a chave HMAC moram em SaveIntegrity, junto dos
# esquemas a que pertencem (v3 = esquema vivo; v2 e v1 = legados congelados,
# mantidos só para VERIFICAR saves antigos durante a migração).

# Eixos táticos reconhecidos pelo sistema adaptativo.
const EIXOS_VALIDOS := ["dps", "cura", "veneno"]

# Sinal emitido quando o save é rejeitado por falha de integridade ou quando um
# valor autenticado precisa ser ajustado na carga. A HUD usa este sinal para
# avisar o jogador em vez de truncar o progresso dele em silêncio.
signal aviso_save(mensagem: String)

# Intervalo do autosave (brief §3.14: o jogo precisa se salvar sozinho).
#
# 30 segundos é o equilíbrio entre segurança (perder no máximo meio minuto de
# progresso) e custo de escrita (o save é assinado por HMAC a cada gravação).
const INTERVALO_AUTOSAVE_S: float = 30.0

# Sinal emitido quando o autosave dispara.
#
# O SaveSystem não conhece o estado VIVO do jogo — quem o conhece é o Main.
# Ele só avisa "é hora de salvar" e o Main junta o estado e chama salvar().
signal autosave_demandado()

# Último aviso emitido sobre o save. O autoload carrega o arquivo no seu
# `_ready()`, ou seja ANTES da cena (e da HUD) existir: quem chega depois só
# escutaria o sinal em silêncio. Guardar a última mensagem permite que a HUD
# replaye o aviso, para o jogador não ter o progresso truncado sem saber.
var ultimo_aviso: String = ""

# Emite o aviso de save e guarda a última mensagem.
func _avisar(mensagem: String) -> void:
	ultimo_aviso = mensagem
	aviso_save.emit(mensagem)

# --- Estado persistente do jogo ---
var ouro: int = 0
var nivel: int = 1
var ouro_por_segundo: float = BalanceCurves.OPS_BASE
var timestamp_saida: int = 0

# B-01: dano por clique persistido para não resetar ao recarregar.
# Float desde v2: o efeito do upgrade é multiplicativo (1.40^nivel).
var dano_clique: float = BalanceCurves.DANO_BASE

# B-04: níveis de upgrade persistidos entre sessões
var nivel_ops: int = 0
var nivel_dano: int = 0
var nivel_auto: int = 0

# B-07: versionamento do save para validação de integridade
var save_version: int = SaveIntegrity.VERSAO_ATUAL

# B-09: HMAC de integridade do save, calculado sobre os campos persistidos.
# Usado para detecção de adulteração/corrupção com degrade graceful.
var hmac: String = ""

# --- Estado do sistema adaptativo (brief §9.3) ---
# Todos com default seguro: um save v1 sem esses campos continua carregando.
var leitura_dps: float = 0.0
var leitura_cura: float = 0.0
var leitura_veneno: float = 0.0
var olho_adaptacao: float = 0.0
var eixo_alvo: String = ""
var cooldown_troca: float = 0.0

# HIGH-03: o número do inimigo é persistido para que as curvas exponenciais
# continuem acumulando entre sessões (sem isso, cada boot recomeçava no
# inimigo #1 e as recompensas voltavam ao piso).
var inimigo_numero: int = 1

# --- Onda 2: níveis dos upgrades de estilo (cura e veneno) ---
#
# Persistidos junto com o resto do save: a vida máxima do jogador é derivada do
# nível de cura, então perder esse número faria a vida voltar ao piso sem
# qualquer aviso ao jogador.
var nivel_cura: int = 0
var nivel_veneno: int = 0

# --- Prestígio e progressão permanente (brief §3.10 / §9.4) ---
#
# almas_totais é o saldo permanente que multiplica a produção; prestigios é o
# contador de vezes que o jogador reiniciou a corrida.
var almas_totais: int = 0
var prestigios: int = 0

# --- Painéis gerenciais (missões e conquistas) ---
#
# Guardam o payload que o MissionManager e o AchievementManager gravam em
# `to_dict()`. O SaveSystem NÃO interpreta o conteúdo: ele apenas o persiste e
# o assina — a validação de cada campo é do gerenciador dono do painel.
var missoes: Dictionary = {}
var conquistas: Dictionary = {}

# --- Zona atual do mapa de zonas (schema v5) ---
#
# Índice 0-based da zona em que o jogador está (ver ZoneCurves.ZONAS).
#
# A zona é um ESPELHO legível do save: a verdade da progressão é o número do
# inimigo, e a zona é sempre derivada dele no carregamento (ver
# _aplicar_zona). O valor persistido existe para preparar o "Mapa de Atalho"
# (troca de zona manual) do design.
var zona: int = 0

# Carrega o save automaticamente quando o singleton é instanciado pelo Godot
func _ready() -> void:
	carregar()
	_iniciar_autosave()

# Liga o relógio do autosave (brief §3.14).
#
# O timer vive no autoload para não depender da cena: mesmo que a cena principal
# seja recriada, o autosave continua. Quem reage ao sinal é o Main, que sabe
# qual é o estado atual do jogo.
func _iniciar_autosave() -> void:
	var timer := Timer.new()
	timer.name = "TimerAutosave"
	timer.wait_time = INTERVALO_AUTOSAVE_S
	timer.autostart = true
	timer.timeout.connect(_emitir_autosave)
	add_child(timer)


func _emitir_autosave() -> void:
	autosave_demandado.emit()

# ==============================================================================
# GRAVAÇÃO
# ==============================================================================

# Salva o estado atual em user://save.json.
#
# Grava em três etapas para nunca deixar o jogador sem save:
#   1. escreve o conteúdo novo em save.json.tmp
#   2. renomeia o save atual para save.json.bak (backup do progresso anterior)
#   3. renomeia o temporário para save.json
# Se a etapa 3 falhar, o backup é restaurado — o jogador não perde o progresso.
#
# (A versão anterior removia o destino ANTES de renomear: no Windows isso deixa
# uma janela em que não existe save nenhum. O backup elimina essa janela.)
func salvar() -> void:
	var conteudo = JSON.stringify(_montar_dados())
	var arquivo = FileAccess.open(_caminho_temp(), FileAccess.WRITE)
	if arquivo == null:
		push_error("SaveSystem: não foi possível abrir o arquivo temporário para gravação")
		return

	arquivo.store_string(conteudo)
	arquivo.flush()
	arquivo.close()

	var dir = DirAccess.open("user://")
	if dir == null:
		push_error("SaveSystem: não foi possível abrir user:// para gravar o save")
		_remover(_caminho_temp())
		return

	# Passo 1: guarda o save atual como backup (o destino do rename não pode existir)
	if FileAccess.file_exists(caminho_save):
		_remover(_caminho_backup())
		var erro_backup: int = dir.rename(caminho_save, _caminho_backup())
		if erro_backup != OK:
			push_error("SaveSystem: falha ao criar backup do save (código: %d)" % erro_backup)
			_remover(_caminho_temp())
			return

	# Passo 2: promote o temporário a save final
	var erro_renomear: int = dir.rename(_caminho_temp(), caminho_save)
	if erro_renomear != OK:
		push_error("SaveSystem: falha ao renomear save temporário (código: %d)" % erro_renomear)
		# Restaura o backup para não perder o progresso do jogador
		if FileAccess.file_exists(_caminho_backup()):
			var erro_restaurar: int = dir.rename(_caminho_backup(), caminho_save)
			if erro_restaurar != OK:
				push_error("SaveSystem: falha crítica ao restaurar o backup do save (código: %d)" % erro_restaurar)
		_remover(_caminho_temp())

# Monta o dicionário persistido.
#
# O HMAC é calculado SOBRE ESTES MESMOS valores (ver _dados_atuais): o que é
# gravado e o que é assinado são o mesmo número — sem isso, um float que
# mudasse de bits no round-trip do JSON invalidaria o HMAC do save (CRIT-01).
func _montar_dados() -> Dictionary:
	var dados: Dictionary = _dados_atuais()
	dados["hmac"] = _calcular_hmac()
	return dados

# Valores canônicos do estado: é este dicionário que vai para o disco e que
# entra na mensagem do HMAC.
#
# Os floats são QUANTIZADOS antes de tudo (CRIT-01): o JSON do Godot grava 15
# dígitos significativos, mas `str()` — que é o que entra na mensagem do
# HMAC — imprime 14, e o round-trip devolvia um double vizinho em ~0,8% dos
# valores do range real do jogo. Medido no motor: 0 instabilidades em 50 000
# amostras depois da quantização.
func _dados_atuais() -> Dictionary:
	return {
		"ouro": ouro,
		"nivel": nivel,
		"ouro_por_segundo": SaveIntegrity.quantizar(ouro_por_segundo),
		"timestamp_saida": timestamp_saida,
		"dano_clique": SaveIntegrity.quantizar(dano_clique),
		"nivel_ops": nivel_ops,
		"nivel_dano": nivel_dano,
		"nivel_auto": nivel_auto,
		"leitura_dps": SaveIntegrity.quantizar(leitura_dps),
		"leitura_cura": SaveIntegrity.quantizar(leitura_cura),
		"leitura_veneno": SaveIntegrity.quantizar(leitura_veneno),
		"olho_adaptacao": SaveIntegrity.quantizar(olho_adaptacao),
		"eixo_alvo": eixo_alvo,
		"cooldown_troca": SaveIntegrity.quantizar(cooldown_troca),
		"inimigo_numero": inimigo_numero,
		"nivel_cura": nivel_cura,
		"nivel_veneno": nivel_veneno,
		"almas_totais": almas_totais,
		"prestigios": prestigios,
		"missoes": missoes.duplicate(true),
		"conquistas": conquistas.duplicate(true),
		"zona": zona,
		"save_version": save_version
	}

# ==============================================================================
# LEITURA
# ==============================================================================

# Carrega o estado salvo. Se não houver arquivo, mantém os valores padrão.
#
# Fluxo de carregamento:
#   1. Lê o arquivo de save. Se ele estiver ausente ou corrompido, recorre ao
#      backup (.bak) e o promove de volta para o caminho principal — uma queda
#      de energia entre os dois renomeios da gravação não perde mais progresso.
#      Como último recurso, procura o save na pasta do projeto sem nome
#      (MED-01) e o usa se o HMAC dele conferir.
#   2. Lê os campos brutos do JSON, validando apenas o tipo.
#   3. Integridade (HMAC) verificada ANTES de qualquer correção de sanidade —
#      corrigir antes verificaria o HMAC sobre valores já alterados e deixaria
#      a detecção de adulteração ser contornada por valores fora de faixa.
#      O caminho de VERIFICAÇÃO é separado do caminho de MIGRAÇÃO:
#        - versão atual (v3): HMAC obrigatório, sobre os valores quantizados.
#        - versões legadas (v1, v2): HMAC conferido com o esquema da própria
#          versão (chave e ordem de campos próprias, congeladas).
#        - qualquer outra versão: não existe esquema conhecido -> save não confiável.
#      Rebaixar o campo save_version NÃO desliga a verificação de integridade.
#   4. Migração de saves antigos: os campos novos entram com default seguro.
#   5. Validação de sanidade: corrige faixas mínimas e máximas plausíveis e
#      AVISA o jogador quando um valor autenticado precisa ser ajustado.
#   6. Recalcula o HMAC sobre os valores finais.
func carregar() -> void:
	var dados: Dictionary = _ler_dados_do_arquivo(caminho_save)
	if dados.is_empty():
		# Recorre ao backup: ele sobrevive a uma queda de energia entre os dois
		# renomeios da gravação (save.json temporariamente ausente).
		dados = _ler_dados_do_arquivo(_caminho_backup())
		if not dados.is_empty():
			_promover_backup()
		else:
			# Último recurso: o save do projeto que rodava SEM config/name.
			dados = _ler_save_de_projeto_sem_nome()
			if dados.is_empty():
				# Nenhum arquivo de save encontrado — mantém valores padrão.
				#
				# O timestamp recebe o tempo ATUAL (e não zero): com timestamp zero o
				# OfflineReward considera "24 h offline" e o primeiro lançamento daria
				# ouro de graça. O brief (§9.4) trata o primeiro lançamento como um
				# momento próprio (tutorial), sem recompensa offline.
				timestamp_saida = Time.get_unix_time_from_system()
				return

	_aplicar_estado(_estado_carregado(dados))

# Interpreta o dicionário lido e devolve o estado final do save.
#
# Devolve o estado padrão (com aviso ao jogador) quando a integridade falha —
# mas antes disso tenta resgatar o progresso do backup, que costuma ser a
# gravação anterior (íntegra).
func _estado_carregado(dados: Dictionary) -> Dictionary:
	var versao: int = _ler_bruto_int(dados, "save_version", 0)
	var bruto: Dictionary = _ler_bruto(dados)
	var hmac_carregado: String = String(dados.get("hmac", ""))

	if not _verificar_integridade(bruto, versao, hmac_carregado):
		# HMAC ausente, malformado ou divergente = ADULTERAÇÃO (CRIT-02 da
		# auditoria): o estado volta ao padrão e o jogador é avisado.
		#
		# O backup (.bak) NÃO entra neste ramo: ele é o recurso de recuperação
		# para o arquivo AUSENTE, ilegível ou que não é um save (HIGH-02, tratado
		# em `carregar()`). Um arquivo que chegou ao disco com o conteúdo
		# alterado é sinal de adulteração — ressuscitar o backup esconderia a
		# adulteração e devolveria um progresso que o jogador não escolheu.
		#
		# Degrade graceful: os campos cobertos voltam ao padrão. O timestamp
		# recebe o tempo atual (e não zero) para que a carga NÃO gere uma
		# recompensa offline de graça a partir de um save rejeitado.
		var estado: Dictionary = _estado_padrao()
		estado["timestamp_saida"] = Time.get_unix_time_from_system()
		_avisar("Save rejeitado por falha de integridade. O progresso deste arquivo foi reiniciado.")
		return estado

	if versao < SaveIntegrity.VERSAO_ATUAL:
		# v1/v2/v3/v4 -> v5: os campos novos já chegaram com default seguro na
		# leitura bruta (leitura zerada, olho zerado, sem eixo alvo, auto-ataque
		# no nível 0, inimigo no número 1, níveis de estilo e prestígio em 0,
		# painéis vazios, zona 0). O dano_clique deixa de ser int e passa a ser
		# float — a leitura por _ler_bruto_float já converte sem perda.
		push_warning("SaveSystem: save migrado da versão %d para %d" % [versao, SaveIntegrity.VERSAO_ATUAL])
	# O campo "zona" só existe a partir do v5: um save anterior não tem o
	# espelho legível, e a ausência não conta como divergência.
	return _aplicar_sanidade(bruto, dados.has("zona"))

# Procura o save na pasta do projeto que rodava SEM config/name.
#
# A pasta "[unnamed project]" é compartilhada por todos os projetos Godot sem
# nome da máquina: o arquivo só é aceito se o HMAC conferir — ou seja, se for
# realmente um save deste jogo.
func _ler_save_de_projeto_sem_nome() -> Dictionary:
	var pasta: String = OS.get_user_data_dir().get_base_dir().path_join(PASTA_SEM_NOME)
	var dados: Dictionary = _ler_dados_do_arquivo(pasta.path_join("save.json"))
	if dados.is_empty():
		return {}

	var versao: int = _ler_bruto_int(dados, "save_version", 0)
	if not _verificar_integridade(_ler_bruto(dados), versao, String(dados.get("hmac", ""))):
		return {}

	push_warning("SaveSystem: save antigo (projeto sem nome) resgatado.")
	return dados

# Atribui os valores finais do estado à instância.
func _aplicar_estado(estado: Dictionary) -> void:
	ouro = int(estado["ouro"])
	nivel = int(estado["nivel"])
	ouro_por_segundo = float(estado["ouro_por_segundo"])
	timestamp_saida = int(estado["timestamp_saida"])
	dano_clique = float(estado["dano_clique"])
	nivel_ops = int(estado["nivel_ops"])
	nivel_dano = int(estado["nivel_dano"])
	nivel_auto = int(estado["nivel_auto"])
	leitura_dps = float(estado["leitura_dps"])
	leitura_cura = float(estado["leitura_cura"])
	leitura_veneno = float(estado["leitura_veneno"])
	olho_adaptacao = float(estado["olho_adaptacao"])
	eixo_alvo = String(estado["eixo_alvo"])
	cooldown_troca = float(estado["cooldown_troca"])
	inimigo_numero = int(estado["inimigo_numero"])
	nivel_cura = int(estado["nivel_cura"])
	nivel_veneno = int(estado["nivel_veneno"])
	almas_totais = int(estado["almas_totais"])
	prestigios = int(estado["prestigios"])
	missoes = estado["missoes"].duplicate(true)
	conquistas = estado["conquistas"].duplicate(true)
	zona = int(estado["zona"])
	save_version = SaveIntegrity.VERSAO_ATUAL
	hmac = _calcular_hmac()

# Lê e parseia um arquivo de save.
#
# Devolve um dicionário VAZIO quando o arquivo não existe, excede o limite de
# tamanho ou não contém um JSON de objeto válido — para todos esses casos o
# chamador pode recorrer ao backup.
func _ler_dados_do_arquivo(caminho: String) -> Dictionary:
	if not FileAccess.file_exists(caminho):
		return {}

	var arquivo = FileAccess.open(caminho, FileAccess.READ)
	if arquivo == null:
		push_warning("SaveSystem: não foi possível abrir o arquivo de save %s" % caminho)
		return {}

	# Limite de tamanho (MED-03): um arquivo gigante não deve ser lido inteiro
	# na memória. O save real ocupa menos de 1 KiB.
	if arquivo.get_length() > TAMANHO_MAX_ARQUIVO:
		push_warning("SaveSystem: arquivo de save %s excede %d bytes e foi ignorado" % [caminho, TAMANHO_MAX_ARQUIVO])
		arquivo.close()
		return {}

	var conteudo: String = arquivo.get_as_text()
	arquivo.close()

	var dados = JSON.parse_string(conteudo)
	if dados == null or typeof(dados) != TYPE_DICTIONARY:
		return {}

	# Um JSON que é um objeto mas NÃO é um save (sem o campo save_version) é
	# tão corrompido quanto um JSON inválido: o arquivo foi truncado, trocado
	# ou sobrescrito por outra coisa. Nesse caso o chamador recorre ao backup.
	# (Todas as versões do formato de save — v1, v2 — gravam save_version.)
	if not dados.has("save_version"):
		push_warning("SaveSystem: %s não contém save_version — arquivo não é um save válido" % caminho)
		return {}

	return dados

# Promove o backup de volta para o caminho principal do save.
#
# O destino já está ausente ou corrompido (esse é o motivo da promoção), então
# remover antes não abre uma janela de perda: o conteúdo bom está no .bak.
func _promover_backup() -> void:
	var dir = DirAccess.open("user://")
	if dir == null:
		push_error("SaveSystem: não foi possível abrir user:// para restaurar o backup")
		return
	_remover(caminho_save)
	var erro: int = dir.rename(_caminho_backup(), caminho_save)
	if erro != OK:
		push_error("SaveSystem: falha ao promover o backup para o save principal (código: %d)" % erro)
	else:
		push_warning("SaveSystem: save principal ausente ou corrompido — progresso restaurado do backup.")

# Monta o dicionário de valores BRUTOS lidos do save.
#
# Apenas o TIPO é validado aqui (nunca a faixa): o HMAC é conferido sobre estes
# valores, então um clamp anterior mudaria o valor coberto pelo hash e geraria
# um falso positivo de adulteração em saves legítimos.
func _ler_bruto(dados: Dictionary) -> Dictionary:
	return {
		"ouro": _ler_bruto_int(dados, "ouro", 0),
		"nivel": _ler_bruto_int(dados, "nivel", 1),
		"ouro_por_segundo": _ler_bruto_float(dados, "ouro_por_segundo", BalanceCurves.OPS_BASE),
		"timestamp_saida": _ler_bruto_int(dados, "timestamp_saida", 0),
		"dano_clique": _ler_bruto_float(dados, "dano_clique", BalanceCurves.DANO_BASE),
		"nivel_ops": _ler_bruto_int(dados, "nivel_ops", 0),
		"nivel_dano": _ler_bruto_int(dados, "nivel_dano", 0),
		"nivel_auto": _ler_bruto_int(dados, "nivel_auto", 0),
		"leitura_dps": _ler_bruto_float(dados, "leitura_dps", 0.0),
		"leitura_cura": _ler_bruto_float(dados, "leitura_cura", 0.0),
		"leitura_veneno": _ler_bruto_float(dados, "leitura_veneno", 0.0),
		"olho_adaptacao": _ler_bruto_float(dados, "olho_adaptacao", 0.0),
		# eixo_alvo entra no HMAC pelo valor bruto: normalizar antes da
		# verificação tornaria o hash incoerente com o que foi gravado.
		"eixo_alvo": String(dados.get("eixo_alvo", "")),
		"cooldown_troca": _ler_bruto_float(dados, "cooldown_troca", 0.0),
		# HIGH-03: ausente nos saves v1/v2 — o default seguro é o inimigo #1.
		"inimigo_numero": _ler_bruto_int(dados, "inimigo_numero", 1),
		# Ausentes nos saves v1/v2/v3 — o default seguro é nível 0 de estilo.
		"nivel_cura": _ler_bruto_int(dados, "nivel_cura", 0),
		"nivel_veneno": _ler_bruto_int(dados, "nivel_veneno", 0),
		# Ausentes nos saves v1/v2/v3 — o default seguro é zero prestígio.
		"almas_totais": _ler_bruto_int(dados, "almas_totais", 0),
		"prestigios": _ler_bruto_int(dados, "prestigios", 0),
		# Painéis gerenciais: ausentes nos saves v1/v2/v3 (painel vazio).
		"missoes": _ler_bruto_dict(dados, "missoes"),
		"conquistas": _ler_bruto_dict(dados, "conquistas"),
		# Zona do mapa: ausente nos saves v1/v2/v3/v4 — o default seguro é a
		# primeira zona (e a zona final é sempre a DERIVADA do inimigo_numero).
		"zona": _ler_bruto_int(dados, "zona", 0),
		# A versão faz parte da mensagem do HMAC em TODOS os esquemas (v1, v2, v3
		# e v4). Sem esta chave no dicionário bruto, o cálculo do HMAC acessaria
		# uma chave inexistente: o save legítimo era rejeitado por falha de
		# integridade e o progresso voltava ao padrão.
		"save_version": _ler_bruto_int(dados, "save_version", 0)
	}

# Verifica a integridade do save carregado.
#
# A verificação é OBRIGATÓRIA em qualquer versão. Um HMAC ausente ou malformado
# é tratado como adulteração (e não como "sem proteção"), e o esquema usado
# depende da versão gravada — rebaixar o save_version para 1 apenas troca o
# esquema de conferência, nunca a dispensa.
#
# O esquema vivo (v5) confere o HMAC sobre os valores QUANTIZADOS e com os
# painéis serializados de forma canônica: é assim que o arquivo foi gravado,
# e é por isso que o round-trip do JSON (int -> float) não invalida o hash de
# um save legítimo (CRIT-01).
func _verificar_integridade(bruto: Dictionary, versao: int, hmac_carregado: String) -> bool:
	if not _hmac_bem_formado(hmac_carregado):
		push_warning("SaveSystem: HMAC ausente ou malformado — save não íntegro (degrade graceful).")
		return false

	var hmac_esperado: String = ""
	match versao:
		SaveIntegrity.VERSAO_ATUAL:
			# Esquema v5 (vivo): 23 campos — os 22 do v4 mais a zona.
			hmac_esperado = SaveIntegrity.calcular_hmac_v5(SaveIntegrity.quantizar_bruto(bruto))
		SaveIntegrity.VERSAO_LEGADA_4:
			# Esquema v4 (congelado): 22 campos, floats quantizados e os dois
			# painéis gerenciais em serialização canônica — usado só para
			# verificar saves v4 durante a migração.
			hmac_esperado = SaveIntegrity.calcular_hmac_v4(SaveIntegrity.quantizar_bruto(bruto))
		SaveIntegrity.VERSAO_LEGADA_3:
			# Esquema v3 (congelado): 16 campos, floats quantizados e a chave da
			# semente v3 — usado só para verificar saves v3 durante a migração.
			hmac_esperado = SaveIntegrity.calcular_hmac_v3(SaveIntegrity.quantizar_bruto(bruto))
		SaveIntegrity.VERSAO_LEGADA_2:
			# Esquema v2 (congelado): 15 campos, floats crus, chave da semente v2.
			hmac_esperado = SaveIntegrity.calcular_hmac_v2(bruto)
		SaveIntegrity.VERSAO_LEGADA_1:
			# Esquema v1 (congelado): 8 campos, chave da semente v1 e dano_clique
			# gravado como int.
			hmac_esperado = SaveIntegrity.calcular_hmac_v1(bruto)
		_:
			push_warning("SaveSystem: versão de save desconhecida (%d) — integridade não verificável." % versao)
			return false

	if not SaveIntegrity.comparar_hmac(hmac_carregado, hmac_esperado):
		push_warning("SaveSystem: HMAC de integridade não confere. Resetando os campos cobertos (degrade graceful).")
		return false
	return true

# Estado padrão dos campos cobertos pelo HMAC (degrade graceful).
func _estado_padrao() -> Dictionary:
	return {
		"ouro": 0,
		"nivel": 1,
		"ouro_por_segundo": BalanceCurves.OPS_BASE,
		"timestamp_saida": 0,
		"dano_clique": BalanceCurves.DANO_BASE,
		"nivel_ops": 0,
		"nivel_dano": 0,
		"nivel_auto": 0,
		"leitura_dps": 0.0,
		"leitura_cura": 0.0,
		"leitura_veneno": 0.0,
		"olho_adaptacao": 0.0,
		"eixo_alvo": "",
		"cooldown_troca": 0.0,
		"inimigo_numero": 1,
		"nivel_cura": 0,
		"nivel_veneno": 0,
		"almas_totais": 0,
		"prestigios": 0,
		"missoes": {},
		"conquistas": {},
		"zona": 0
	}

# Aplica a validação de sanidade sobre os valores brutos já verificados.
#
# Piso de produção: mesmo com dado corrompido, o jogador nunca fica com zero de
# ouro por segundo ou zero de dano por clique (o jogo travaria).
#
# Os tetos de ouro e nível vêm de BalanceCurves — os mesmos do limite em memória
# do EconomyManager — para que um save honesto nunca seja truncado sem aviso.
#
# `zona_persistida` diz se o ARQUIVO trazia o campo "zona": um save v4 (ou
# anterior) não tem o campo, e a ausência não é divergência — é só a falta do
# espelho legível, que a derivação preenche.
func _aplicar_sanidade(bruto: Dictionary, zona_persistida: bool = false) -> Dictionary:
	var estado: Dictionary = bruto.duplicate()

	estado["ouro"] = _limitar_int(int(bruto["ouro"]), 0, BalanceCurves.OURO_MAXIMO, "ouro")
	estado["nivel"] = _limitar_int(int(bruto["nivel"]), 1, BalanceCurves.NIVEL_MAXIMO, "nivel")
	estado["ouro_por_segundo"] = _limitar_float(float(bruto["ouro_por_segundo"]), BalanceCurves.OPS_BASE, MAX_OURO_POR_SEGUNDO, "ouro_por_segundo")
	estado["timestamp_saida"] = _limitar_int(int(bruto["timestamp_saida"]), 0, 4_102_444_800, "timestamp_saida")
	estado["dano_clique"] = _limitar_float(float(bruto["dano_clique"]), BalanceCurves.DANO_BASE, MAX_DANO_CLIQUE, "dano_clique")
	estado["nivel_ops"] = _limitar_int(int(bruto["nivel_ops"]), 0, MAX_NIVEL_UPGRADE, "nivel_ops")
	estado["nivel_dano"] = _limitar_int(int(bruto["nivel_dano"]), 0, MAX_NIVEL_UPGRADE, "nivel_dano")
	estado["nivel_auto"] = _limitar_int(int(bruto["nivel_auto"]), 0, MAX_NIVEL_UPGRADE, "nivel_auto")
	estado["inimigo_numero"] = _limitar_int(int(bruto["inimigo_numero"]), 1, MAX_INIMIGO_NUMERO, "inimigo_numero")
	estado["nivel_cura"] = _limitar_int(int(bruto["nivel_cura"]), 0, MAX_NIVEL_UPGRADE, "nivel_cura")
	estado["nivel_veneno"] = _limitar_int(int(bruto["nivel_veneno"]), 0, MAX_NIVEL_UPGRADE, "nivel_veneno")
	estado["almas_totais"] = _limitar_int(int(bruto["almas_totais"]), 0, MAX_ALMAS, "almas_totais")
	estado["prestigios"] = _limitar_int(int(bruto["prestigios"]), 0, MAX_PRESTIGIOS, "prestigios")
	# Zona do mapa: a faixa válida é a lista de zonas do ZoneCurves (a fonte
	# da verdade do mapa). Um valor corrompido é corrigido e o jogador avisa.
	estado["zona"] = _limitar_int(int(bruto["zona"]), 0, _max_zona(), "zona")
	estado["leitura_dps"] = _limitar_float(float(bruto["leitura_dps"]), 0.0, MAX_LEITURA, "leitura_dps")
	estado["leitura_cura"] = _limitar_float(float(bruto["leitura_cura"]), 0.0, MAX_LEITURA, "leitura_cura")
	estado["leitura_veneno"] = _limitar_float(float(bruto["leitura_veneno"]), 0.0, MAX_LEITURA, "leitura_veneno")
	estado["olho_adaptacao"] = _limitar_float(float(bruto["olho_adaptacao"]), 0.0, MAX_OLHO, "olho_adaptacao")
	estado["cooldown_troca"] = _limitar_float(float(bruto["cooldown_troca"]), 0.0, MAX_COOLDOWN, "cooldown_troca")

	# Eixo inválido (fora da lista de eixos táticos) é descartado.
	var eixo: String = String(bruto["eixo_alvo"])
	estado["eixo_alvo"] = eixo if EIXOS_VALIDOS.has(eixo) else ""

	# Painéis gerenciais: o conteúdo é validado pelo gerenciador dono dele
	# (MissionManager / AchievementManager); aqui só se descarta um payload
	# enorme — o HMAC já provou que o conteúdo é o que o jogo gravou.
	estado["missoes"] = _validar_payload(bruto["missoes"], "missoes")
	estado["conquistas"] = _validar_payload(bruto["conquistas"], "conquistas")

	# ZONA (regra de ouro): a zona final é sempre a DERIVADA do número do
	# inimigo — ver _aplicar_zona.
	_aplicar_zona(estado, zona_persistida)

	# QUANTIZAÇÃO (CRIT-01): o valor em memória passa a ser EXATAMENTE o valor
	# gravado no arquivo. Sem isso, o HMAC recalculado em memória poderia não
	# bater com o HMAC gravado e o próximo ciclo salvar/carregar invalidaria o
	# save de um jogador que não fez nada de errado.
	for chave in SaveIntegrity.CAMPOS_FLOAT:
		estado[chave] = SaveIntegrity.quantizar(float(estado[chave]))

	var tempo_atual: int = Time.get_unix_time_from_system()
	if int(estado["timestamp_saida"]) > tempo_atual:
		estado["timestamp_saida"] = tempo_atual
		_avisar("O relógio do save estava no futuro e foi ajustado para agora.")
		push_warning("SaveSystem: timestamp_saida está no futuro, corrigido para o tempo atual (%d)" % tempo_atual)
	return estado

# Aplica a REGRA DE OURO da zona sobre o estado já saneado.
#
# A verdade da progressão é o NÚMERO DO INIMIGO: a zona é sempre derivada dele
# (ZoneCurves.zona_do_indice), em qualquer versão do save — inclusive quando o
# arquivo traz o campo "zona".
#
# O valor persistido é um espelho legível do save (e a base do "Mapa de
# Atalho" do design). Quando ele diverge do derivado, o DERIVADO vence e o
# jogador é avisado pelo sinal `aviso_save`: o load não quebra e o jogo não
# trava.
#
# `zona_persistida` é false quando o arquivo NÃO tem o campo "zona" (saves
# v1..v4): a ausência não é divergência, é só a falta do espelho — por isso a
# migração de um save v4 não avisa o jogador.
func _aplicar_zona(estado: Dictionary, zona_persistida: bool) -> void:
	var derivada: int = ZoneCurves.zona_do_indice(int(estado["inimigo_numero"]))
	if zona_persistida and int(estado["zona"]) != derivada:
		_avisar("A zona do save (%d) não corresponde ao progresso (zona %d) e foi ajustada." % [
			int(estado["zona"]), derivada])
		push_warning("SaveSystem: 'zona' divergente (%d) corrigida para %d." % [
			int(estado["zona"]), derivada])
	estado["zona"] = derivada

# Índice da última zona do mapa.
#
# O ZoneCurves é a fonte da verdade do mapa: o save nunca pode apontar para
# uma zona que não existe (e o número de zonas não é repetido aqui).
func _max_zona() -> int:
	return ZoneCurves.ZONAS.size() - 1

# Limita um inteiro à faixa permitida e avisa o jogador quando o valor mudar.
#
# O aviso existe porque um truncamento silencioso faz o jogador perder progresso
# sem entender por quê (MED-04).
func _limitar_int(valor: int, minimo: int, maximo: int, campo: String) -> int:
	var limitado: int = clampi(valor, minimo, maximo)
	if limitado != valor:
		_avisar("Valor de '%s' ajustado no save: %d -> %d." % [campo, valor, limitado])
		push_warning("SaveSystem: '%s' fora da faixa permitida (%d) corrigido para %d." % [campo, valor, limitado])
	return limitado

# Limita um float à faixa permitida e avisa o jogador quando o valor mudar.
func _limitar_float(valor: float, minimo: float, maximo: float, campo: String) -> float:
	var limitado: float = clampf(valor, minimo, maximo)
	if limitado != valor:
		_avisar("Valor de '%s' ajustado no save: %s -> %s." % [campo, str(valor), str(limitado)])
		push_warning("SaveSystem: '%s' fora da faixa permitida (%s) corrigido para %s." % [campo, str(valor), str(limitado)])
	return limitado

# Valida um painel gerencial já autenticado pelo HMAC.
#
# O CONTEÚDO é do gerenciador dono do painel (MissionManager / AchievementManager
# conhecem o formato de cada campo); aqui só se descarta um payload enorme —
# o HMAC já provou que o conteúdo é o que o jogo gravou.
func _validar_payload(valor: Variant, campo: String) -> Dictionary:
	if typeof(valor) != TYPE_DICTIONARY:
		return {}
	var payload: Dictionary = valor
	if SaveIntegrity.canonicalizar(payload).length() > TAMANHO_MAX_PAYLOAD:
		_avisar("O painel de '%s' era grande demais e foi reiniciado." % campo)
		push_warning("SaveSystem: payload '%s' acima do limite (%d) e foi descartado." % [campo, TAMANHO_MAX_PAYLOAD])
		return {}
	return payload.duplicate(true)

# Verifica se o texto tem o formato de um HMAC-SHA256 em hexadecimal.
func _hmac_bem_formado(valor: String) -> bool:
	if valor.length() != TAMANHO_HMAC_HEX:
		return false
	for i in range(valor.length()):
		var caractere: String = valor.substr(i, 1)
		if not (caractere in "0123456789abcdefABCDEF"):
			return false
	return true

# ==============================================================================
# RESET
# ==============================================================================

# Reseta todo o progresso e remove o arquivo de save (B-08).
#
# Deixa um estado limpo: valores padrão na memória e nenhum arquivo de save em disco.
# O próximo salvar() recria o arquivo, então não resta nenhum save parcial ou
# corrompido após o reset.
func resetar() -> void:
	# LOW-02: o aviso anterior deixa de valer — o save foi apagado.
	ultimo_aviso = ""
	ouro = 0
	nivel = 1
	ouro_por_segundo = BalanceCurves.OPS_BASE
	# O timestamp de saída é AGORA, e não zero: o OfflineReward lê timestamp 0
	# como "24 h offline" e devolveria uma recompensa de ~69 120 de ouro no
	# próximo boot de um save recém-resetado. É o mesmo defeito que a
	# auditoria corrigiu em carregar() (que grava o tempo atual quando não há
	# save nenhum) — o reset precisa deixar o estado coerente com ele.
	timestamp_saida = Time.get_unix_time_from_system()
	# B-01 / B-04
	dano_clique = BalanceCurves.DANO_BASE
	nivel_ops = 0
	nivel_dano = 0
	nivel_auto = 0
	# Estado do sistema adaptativo — o chefe "esquece" o estilo do jogador
	leitura_dps = 0.0
	leitura_cura = 0.0
	leitura_veneno = 0.0
	olho_adaptacao = 0.0
	eixo_alvo = ""
	cooldown_troca = 0.0
	# HIGH-03: o jogo volta para o primeiro inimigo
	inimigo_numero = 1
	# Onda 2: os upgrades de estilo voltam ao nível 0
	nivel_cura = 0
	nivel_veneno = 0
	# Prestígio: o reset apaga a corrida E a progressão permanente
	almas_totais = 0
	prestigios = 0
	# Painéis gerenciais: missões e conquistas voltam ao estado inicial
	missoes = {}
	conquistas = {}
	# Zona do mapa: o reset volta para a primeira zona
	zona = 0
	# B-07
	save_version = SaveIntegrity.VERSAO_ATUAL
	# B-09
	hmac = _calcular_hmac()

	# B-08: remove o arquivo completamente em vez de apenas truncar
	var dir = DirAccess.open("user://")
	if dir:
		dir.remove(caminho_save)
		dir.remove(_caminho_temp())
		dir.remove(_caminho_backup())

# ==============================================================================
# MÉTODOS AUXILIARES INTERNOS
# ==============================================================================

# Lê um campo inteiro do JSON validando APENAS o tipo (sem clamp).
# O clamp de faixa é aplicado depois da verificação de integridade — ver
# o passo 5 de carregar(). Aplicá-lo aqui mudaria o valor coberto pelo HMAC
# e dispararia falsos positivos de adulteração.
func _ler_bruto_int(dados: Dictionary, chave: String, padrao: int) -> int:
	if not dados.has(chave):
		return padrao
	var bruto = dados[chave]
	if typeof(bruto) != TYPE_INT and typeof(bruto) != TYPE_FLOAT:
		return padrao
	return int(bruto)

# Lê um campo float do JSON validando o tipo (sem clamp).
# Rejeita NaN e infinito: um valor não finito corromperia a economia inteira.
func _ler_bruto_float(dados: Dictionary, chave: String, padrao: float) -> float:
	if not dados.has(chave):
		return padrao
	var bruto = dados[chave]
	if typeof(bruto) != TYPE_INT and typeof(bruto) != TYPE_FLOAT:
		return padrao
	var valor: float = float(bruto)
	if not is_finite(valor):
		return padrao
	return valor

# Lê um campo de DICIONÁRIO validando APENAS o tipo (sem clamp).
#
# O conteúdo do painel é validado pelo gerenciador dono dele (MissionManager /
# AchievementManager); aqui só se garante que o valor é um dicionário, para
# que a serialização canônica do HMAC não receba um tipo inesperado.
func _ler_bruto_dict(dados: Dictionary, chave: String) -> Dictionary:
	if not dados.has(chave):
		return {}
	var bruto = dados[chave]
	if typeof(bruto) != TYPE_DICTIONARY:
		return {}
	return bruto.duplicate(true)

# Caminho do arquivo temporário usado na escrita atômica.
func _caminho_temp() -> String:
	return caminho_save + ".tmp"

# Caminho do backup do save anterior.
func _caminho_backup() -> String:
	return caminho_save + ".bak"

# Remove um arquivo, ignorando a ausência dele.
func _remover(caminho: String) -> void:
	var dir = DirAccess.open("user://")
	if dir and FileAccess.file_exists(caminho):
		dir.remove(caminho)

# Calcula o HMAC-SHA256 sobre o estado atual persistido.
#
# A função é escolhida pela VERSÃO gravada em save_version: o esquema vivo
# (v5) tem a sua semente e a sua ordem de campos; os esquemas legados (v4,
# v3, v2, v1) ficam congelados em SaveIntegrity, cada um com a sua chave.
#
# A chave, a semente e a ordem dos campos vivem em SaveIntegrity.
func _calcular_hmac() -> String:
	var dados: Dictionary = _dados_atuais()
	match save_version:
		SaveIntegrity.VERSAO_ATUAL:
			return SaveIntegrity.calcular_hmac_v5(dados)
		SaveIntegrity.VERSAO_LEGADA_4:
			return SaveIntegrity.calcular_hmac_v4(dados)
		SaveIntegrity.VERSAO_LEGADA_3:
			return SaveIntegrity.calcular_hmac_v3(dados)
		SaveIntegrity.VERSAO_LEGADA_2:
			return SaveIntegrity.calcular_hmac_v2(dados)
		SaveIntegrity.VERSAO_LEGADA_1:
			return SaveIntegrity.calcular_hmac_v1(dados)
		_:
			push_error("SaveSystem: versão de save desconhecida (%d) — HMAC não calculado." % save_version)
			return ""

# Normaliza o caminho do save: ele precisa ficar dentro da pasta de dados do
# usuário (user://).
#
# Um caminho com ".." escaparia da pasta do jogo e poderia sobrescrever o save
# de OUTRO projeto da máquina (LOW-01). Caminhos fora de user:// são recusados
# pelo mesmo motivo.
func _sanear_caminho(caminho: String) -> String:
	var limpo: String = caminho.strip_edges()
	if limpo == "" or not limpo.begins_with("user://"):
		return SAVE_PATH_PADRAO
	if limpo.contains(".."):
		push_warning("SaveSystem: caminho de save fora de user:// recusado (%s)" % caminho)
		return SAVE_PATH_PADRAO
	return limpo

# Níveis de leitura do sistema adaptativo, no formato que o AdaptationManager
# usa (dicionário por eixo tático).
func obter_niveis_leitura() -> Dictionary:
	return {
		"dps": leitura_dps,
		"cura": leitura_cura,
		"veneno": leitura_veneno
	}

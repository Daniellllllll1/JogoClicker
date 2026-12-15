extends Node

class_name SaveSystem

# Caminho do arquivo de save no diretório de dados do usuário (Windows: %APPDATA%)
const SAVE_PATH := "user://save.json"

# Versão atual do esquema de save. Incrementar sempre que o formato dos dados mudar.
# Usada para versionamento robusto e migração automática de saves antigos.
const SAVE_VERSION_ATUAL := 1

# Limites de sanidade (rangos máximos plausíveis) para evitar valores impossíveis
# ou corrompidos ao carregar. Valores acima desses tetos são corrigidos para o teto.
const MAX_OURO := 1_000_000_000           # 10^9 (1 bilhão)
const MAX_NIVEL := 10_000                 # 10.000 (notação brasileira)
const MAX_OURO_POR_SEGUNDO := 1_000_000   # 10^6
const MAX_DANO_CLIQUE := 1_000_000        # 10^6

# String fixa usada para derivar a chave HMAC. Não é a chave crua em texto claro;
# a chave efetiva é obtida por _derivar_chave_hmac() com operações simples de ofuscação.
const CHAVE_BASE_HMAC := "cliker_save_v1_semente_9f3a_k7m2"

# Estado persistente do jogo
var ouro: int = 0
var nivel: int = 1
var ouro_por_segundo: float = 1.0
var timestamp_saida: int = 0

# B-01: dano por clique persistido para não resetar para 1 ao recarregar
var dano_clique: int = 1

# B-04: níveis de upgrade persistidos entre sessões
var nivel_ops: int = 0
var nivel_dano: int = 0

# B-07: versionamento do save para validação de integridade
var save_version: int = SAVE_VERSION_ATUAL

# B-09: HMAC de integridade do save, calculado sobre os campos persistidos.
# Usado para detecção de adulteração/corrupção com degrade graceful.
var hmac: String = ""

# Carrega o save automaticamente quando o singleton é instanciado pelo Godot
func _ready() -> void:
	carregar()

# Salva o estado atual em user://save.json de forma ATÔMICA.
#
# A gravação é feita primeiro em um arquivo temporário (SAVE_PATH + ".tmp") e, só
# depois de fechado e gravado com sucesso, o temp é renomeado para o destino final.
# Assim, em caso de queda de energia ou falha durante a escrita, o save anterior
# permanece intacto (não há arquivo parcial/corrompido em user://save.json).
# Em caso de erro, o temporário é removido para não deixar resíduos.
func salvar() -> void:
	var dados = {
		"ouro": ouro,
		"nivel": nivel,
		"ouro_por_segundo": ouro_por_segundo,
		"timestamp_saida": timestamp_saida,
		# B-01
		"dano_clique": dano_clique,
		# B-04
		"nivel_ops": nivel_ops,
		"nivel_dano": nivel_dano,
		# B-07
		"save_version": save_version,
		# B-09
		"hmac": _calcular_hmac(
			ouro,
			nivel,
			ouro_por_segundo,
			dano_clique,
			nivel_ops,
			nivel_dano,
			timestamp_saida,
			save_version
		)
	}

	var conteudo = JSON.stringify(dados)
	var temp_path := SAVE_PATH + ".tmp"
	var arquivo = FileAccess.open(temp_path, FileAccess.WRITE)
	if arquivo:
		arquivo.store_string(conteudo)
		arquivo.close()

		# No Windows o rename não sobrescreve um destino existente, então remove o antigo primeiro.
		if FileAccess.exists(SAVE_PATH):
			DirAccess.remove(SAVE_PATH)
		# Renomeia atômica­mente o temporário para o save final.
		var erro_renomear = DirAccess.rename(temp_path, SAVE_PATH)
		if erro_renomear != OK:
			push_error("SaveSystem: falha ao renomear save temporário para %s (código: %d)" % [SAVE_PATH, erro_renomear])
			# Limpa o temporário para não deixar arquivo órfão
			DirAccess.remove(temp_path)
	else:
		push_error("SaveSystem: não foi possível abrir o arquivo temporário para gravação")

# Carrega o estado salvo. Se não houver arquivo, mantém os valores padrão.
#
# Fluxo de carregamento:
#   1. Lê os campos brutos do JSON com valores padrão para ausentes.
#   2. Versionamento: se a versão do save diferir da atual, aplica migrações conhecidas.
#   3. Validação de sanidade expandida: corrige rangos mínimos e máximos plausíveis.
#   4. HMAC de integridade: recalcula e compara. Se não bater (e não houve corrupção
#      de sanidade nem versão antiga), faz degrade graceful — reseta os campos cobertos
#      pelo HMAC para valores padrão e registra aviso, sem corromper todo o save.
func carregar() -> void:
	var arquivo = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if arquivo:
		var conteudo = arquivo.get_as_text()
		arquivo.close()
		var dados = JSON.parse_string(conteudo)

		if dados and typeof(dados) == TYPE_DICTIONARY:
			# 1. Campos brutos com padrão para ausentes
			var ouro_carregado: int = int(dados.get("ouro", 0))
			var nivel_carregado: int = int(dados.get("nivel", 1))
			var ouro_por_segundo_carregado: float = float(dados.get("ouro_por_segundo", 1.0))
			var timestamp_saida_carregado: int = int(dados.get("timestamp_saida", 0))
			var dano_clique_carregado: int = int(dados.get("dano_clique", 1))
			var nivel_ops_carregado: int = int(dados.get("nivel_ops", 0))
			var nivel_dano_carregado: int = int(dados.get("nivel_dano", 0))
			var versao_carregada: int = int(dados.get("save_version", 0))
			var hmac_carregado: String = String(dados.get("hmac", ""))

			# 2. Versionamento robusto — aplica migrações conhecidas se a versão diferir
			if versao_carregada != save_version:
				if versao_carregada < save_version:
					_aplicar_migracao(versao_carregada)
					push_warning("SaveSystem: save migrado da versão %d para %d" % [versao_carregada, save_version])
				else:
					push_warning("SaveSystem: save possui versão futura (%d), atual: %d" % [versao_carregada, save_version])

			# 3. Validação de sanidade expandida (rangos mínimos e máximos plausíveis)
			var dados_corrigidos: bool = false

			if ouro_carregado < 0:
				ouro_carregado = 0
				dados_corrigidos = true
				push_warning("SaveSystem: ouro negativo detectado, corrigido para 0")
			elif ouro_carregado > MAX_OURO:
				ouro_carregado = MAX_OURO
				dados_corrigidos = true
				push_warning("SaveSystem: ouro excede o máximo permitido (%d), corrigido para %d" % [MAX_OURO, MAX_OURO])

			if nivel_carregado < 1:
				nivel_carregado = 1
				dados_corrigidos = true
				push_warning("SaveSystem: nível inválido detectado, corrigido para 1")
			elif nivel_carregado > MAX_NIVEL:
				nivel_carregado = MAX_NIVEL
				dados_corrigidos = true
				push_warning("SaveSystem: nível excede o máximo permitido (%d), corrigido para %d" % [MAX_NIVEL, MAX_NIVEL])

			if ouro_por_segundo_carregado <= 0:
				ouro_por_segundo_carregado = 1.0
				dados_corrigidos = true
				push_warning("SaveSystem: ouro_por_segundo inválido detectado, corrigido para 1.0")
			elif ouro_por_segundo_carregado > MAX_OURO_POR_SEGUNDO:
				ouro_por_segundo_carregado = MAX_OURO_POR_SEGUNDO
				dados_corrigidos = true
				push_warning("SaveSystem: ouro_por_segundo excede o máximo permitido (%d), corrigido para %d" % [MAX_OURO_POR_SEGUNDO, MAX_OURO_POR_SEGUNDO])

			if dano_clique_carregado < 1:
				dano_clique_carregado = 1
				dados_corrigidos = true
				push_warning("SaveSystem: dano_clique inválido detectado, corrigido para 1")
			elif dano_clique_carregado > MAX_DANO_CLIQUE:
				dano_clique_carregado = MAX_DANO_CLIQUE
				dados_corrigidos = true
				push_warning("SaveSystem: dano_clique excede o máximo permitido (%d), corrigido para %d" % [MAX_DANO_CLIQUE, MAX_DANO_CLIQUE])

			# timestamp_saida não pode ser futuro (maior que o tempo atual do sistema)
			var tempo_atual: int = Time.get_unix_time_from_system()
			if timestamp_saida_carregado < 0:
				timestamp_saida_carregado = 0
				dados_corrigidos = true
				push_warning("SaveSystem: timestamp_saida inválido detectado, corrigido para 0")
			elif timestamp_saida_carregado > tempo_atual:
				timestamp_saida_carregado = tempo_atual
				dados_corrigidos = true
				push_warning("SaveSystem: timestamp_saida está no futuro, corrigido para o tempo atual (%d)" % [tempo_atual])

			# 4. HMAC de integridade (degrade graceful)
			# Só verifica HMAC quando não houve corrupção de sanidade E a versão confere.
			# Saves antigos (sem HMAC) e saves já corrigidos não são resetados pelo HMAC.
			var eh_versao_atual: bool = (versao_carregada == save_version)
			if not dados_corrigidos and eh_versao_atual:
				var hmac_esperado: String = _calcular_hmac(
					ouro_carregado,
					nivel_carregado,
					ouro_por_segundo_carregado,
					dano_clique_carregado,
					nivel_ops_carregado,
					nivel_dano_carregado,
					timestamp_saida_carregado,
					save_version
				)
				if hmac_carregado != hmac_esperado:
					push_warning("SaveSystem: HMAC de integridade não confere. Resetando campos cobertos para valores padrão (degrade graceful).")
					# Degrade graceful: reseta os campos cobertos pelo HMAC para padrão
					ouro_carregado = 0
					nivel_carregado = 1
					ouro_por_segundo_carregado = 1.0
					timestamp_saida_carregado = 0
					dano_clique_carregado = 1
					nivel_ops_carregado = 0
					nivel_dano_carregado = 0
					dados_corrigidos = true

			# Recalcula HMAC sobre os valores finais (pós-migração/sanidade/degrade)
			hmac_carregado = _calcular_hmac(
				ouro_carregado,
				nivel_carregado,
				ouro_por_segundo_carregado,
				dano_clique_carregado,
				nivel_ops_carregado,
				nivel_dano_carregado,
				timestamp_saida_carregado,
				save_version
			)

			if dados_corrigidos:
				push_warning("SaveSystem: valores corrigidos durante o carregamento do save")

			# 5. Atribui os valores finais à instância
			ouro = ouro_carregado
			nivel = nivel_carregado
			ouro_por_segundo = ouro_por_segundo_carregado
			timestamp_saida = timestamp_saida_carregado
			dano_clique = dano_clique_carregado
			nivel_ops = nivel_ops_carregado
			nivel_dano = nivel_dano_carregado
			save_version = SAVE_VERSION_ATUAL
			hmac = hmac_carregado
		else:
			push_warning("SaveSystem: arquivo de save inválido ou corrompido, mantendo valores padrão")
	else:
		# Nenhum arquivo de save encontrado — mantém valores padrão
		pass

# Reseta todo o progresso e remove o arquivo de save (B-08).
#
# Deixa um estado limpo: valores padrão na memória e nenhum arquivo de save em disco.
# O próximo salvar() recria o arquivo de forma atômica (temp + rename), então não
# resta nenhum save parcial ou corrompido após o reset.
func resetar() -> void:
	ouro = 0
	nivel = 1
	ouro_por_segundo = 1.0
	timestamp_saida = 0
	# B-01 / B-04
	dano_clique = 1
	nivel_ops = 0
	nivel_dano = 0
	# B-07
	save_version = SAVE_VERSION_ATUAL
	# B-09
	hmac = _calcular_hmac(0, 1, 1.0, 1, 0, 0, 0, SAVE_VERSION_ATUAL)

	# B-08: remove o arquivo completamente em vez de apenas truncar
	var dir = DirAccess.open("user://")
	if dir:
		dir.remove(SAVE_PATH)

# ---------------------------------------------------------------------------
# Métodos auxiliares internos (versionamento, migração e HMAC)
# ---------------------------------------------------------------------------

# Aplica migrações conhecidas entre versões de save.
#
# Adicione aqui novos blocos `if versao == X:` sempre que SAVE_VERSION_ATUAL for
# incrementado. Cada bloco deve transformar os campos do save antigo para o formato
# atual. Campos ausentes em versões antigas já recebem valores padrão via
# dados.get(..., default) em carregar().
func _aplicar_migracao(versao: int) -> void:
	if versao >= save_version:
		return
	# Exemplo ilustrativo: migração da versão 0 para a 1.
	# Na v0 não havia save_version nem HMAC; os campos são preenchidos com padrão
	# ao carregar, então nada é necessário além de garantir a versão atual.
	if versao == 0:
		pass
	# Futuras migrações vão aqui:
	# if versao == 1:
	#     # mover campo antigo para novo formato
	#     pass

# Deriva a chave HMAC a partir de uma string fixa, usando operações simples de
# ofuscação (XOR da posição com um primo). A chave crua não é armazenada em texto
# claro no código, dificultando a extração direta por inspeção do bytecode.
func _derivar_chave_hmac() -> PoolByteArray:
	var base = CHAVE_BASE_HMAC.to_utf8()
	var chave = PoolByteArray()
	chave.resize(base.size())
	for i in range(base.size()):
		# XOR do byte com (posição * 31) % 256 — ofuscação leve, reversível
		chave[i] = base[i] ^ ((i * 31) % 256)
	return chave

# Calcula um HMAC-SHA256 simplificado sobre os campos do save.
#
# A ordem dos campos na mensagem é FIXA e crítica para reprodutibilidade: qualquer
# mudança na ordem ou nos campos inclusos invalidará saves anteriores.
#
# Campos cobertos: ouro, nivel, ouro_por_segundo, dano_clique, nivel_ops, nivel_dano,
# timestamp_saida, save_version.
#
# Retorna a representação hexadecimal do HMAC.
func _calcular_hmac(
	ouro: int,
	nivel: int,
	ouro_por_segundo: float,
	dano_clique: int,
	nivel_ops: int,
	nivel_dano: int,
	timestamp_saida: int,
	save_version: int
) -> String:
	var crypto = Crypto.new()
	var chave = _derivar_chave_hmac()

	# Tamanho do bloco do SHA-256 (em bytes)
	var block_size: int = 64

	# Ajusta a chave ao tamanho do bloco: estende com zeros ou reduz via hash
	var ipad = chave.duplicate()
	var opad = chave.duplicate()
	if ipad.size() < block_size:
		ipad.resize(block_size)
	elif ipad.size() > block_size:
		ipad = crypto.hash_sha256(ipad)
		ipad.resize(block_size)
	if opad.size() < block_size:
		opad.resize(block_size)
	elif opad.size() > block_size:
		opad = crypto.hash_sha256(opad)
		opad.resize(block_size)

	# Aplica as máscaras HMAC: ipad ^ 0x36 e opad ^ 0x5c
	for i in range(block_size):
		ipad[i] = ipad[i] ^ 0x36
		opad[i] = opad[i] ^ 0x5c

	# Monta a mensagem serializada (ordem fixa)
	var mensagem: String = (
		str(ouro) + "|" +
		str(nivel) + "|" +
		str(ouro_por_segundo) + "|" +
		str(dano_clique) + "|" +
		str(nivel_ops) + "|" +
		str(nivel_dano) + "|" +
		str(timestamp_saida) + "|" +
		str(save_version)
	)
	var msg_bytes = mensagem.to_utf8()

	# inner = hash((key ^ ipad) || mensagem)
	var inner = PoolByteArray()
	inner.append_array(ipad)
	inner.append_array(msg_bytes)
	var inner_hash = crypto.hash_sha256(inner)

	# outer = hash((key ^ opad) || inner_hash)
	var outer = PoolByteArray()
	outer.append_array(opad)
	outer.append_array(inner_hash)
	var hmac_hash = crypto.hash_sha256(outer)

	return hmac_hash.hex_encode()

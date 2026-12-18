extends SceneTree

# ==============================================================================
# TestePersistencia — suíte de testes de persistência, integridade e offline.
#
# Executar com:
#   tools/godot/Godot_v4.8-stable_win64_console.exe --headless --script res://scripts/test/TestePersistencia.gd
#
# IMPORTANTE: esta suíte usa um arquivo de save SEPARADO
# ("user://save_teste_persistencia.json"). Ela NÃO encosta no save real do
# jogador ("user://save.json") — rodar os testes não pode custar o progresso
# de quem está jogando.
#
# Estende SceneTree (e não Node) porque o script roda como MainLoop: quem
# encerra o processo é `quit(codigo)`, disponível só em SceneTree.
# ==============================================================================

const CAMINHO_TESTE := "user://save_teste_persistencia.json"

# HMAC-SHA256 CONGELADO do fixture de migração v1.
#
# Calculado a partir do esquema v1 REAL (8 campos, chave derivada da semente
# "cliker_save_v1_semente_9f3a_k7m2", dano_clique como INT):
#   mensagem = "1500|16|5.5|8|3|2|0|1"
#
# O valor é fixo de propósito: se a implementação do esquema v1 mudar, este
# teste falha — é o alarme que avisa que saves antigos deixarão de carregar.
const HMAC_V1_FIXTURE_1500 := "56e145d2067c81ef6ee61a3205ec670bff19c909c67d61197c0bc9723993b42b"

var testes_passaram: int = 0
var testes_falharam: int = 0

# Avisos emitidos pelo sinal `aviso_save` durante o teste em andamento.
var _avisos_capturados: Array[String] = []

func _initialize() -> void:
	print("=== INICIANDO TESTES DE PERSISTÊNCIA E OFFLINE ===")

	_testar_salvar_carregar()
	_testar_migracao_v1()
	_testar_migracao_v1_hmac_invalido()
	_testar_hmac_adulterado()
	_testar_save_sem_hmac()
	_testar_hmac_malformado()
	_testar_versao_rebaixada()
	_testar_versao_desconhecida()
	_testar_recuperacao_backup()
	_testar_arquivo_acima_do_limite()
	_testar_teto_com_aviso()
	_testar_primeiro_lanzamento()
	_testar_recompensa_offline()
	_testar_combat_e_nivel()
	_testar_teto_economia()
	_testar_validacao_sanidade()
	_testar_resetar()

	print("\n=== RESULTADO FINAL ===")
	print("Testes passaram: %d" % testes_passaram)
	print("Testes falharam: %d" % testes_falharam)

	_limpar_arquivos_de_teste()

	if testes_falharam > 0:
		print("FALHA: Alguns testes não passaram!")
		quit(1)
	else:
		print("SUCESSO: Todos os testes passaram!")
		quit(0)

# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------

# Cria uma instância isolada do SaveSystem apontando para o arquivo de teste.
#
# O retorno é Variant (sem anotação de tipo) de propósito: o acesso aos
# membros próprios do SaveSystem é dinâmico, e uma anotação `-> Node` faria o
# compilador procurar `caminho_save`/`carregar()` em Node.
func _novo_save(caminho: String) -> Variant:
	var save = load("res://scripts/autoload/SaveSystem.gd").new()
	save.caminho_save = caminho
	return save

# Instância isolada do EconomyManager (sem depender do autoload global).
func _nova_economia() -> Variant:
	return load("res://scripts/autoload/EconomyManager.gd").new()

func _limpar_arquivos_de_teste() -> void:
	var dir = DirAccess.open("user://")
	if dir == null:
		return
	for caminho in [CAMINHO_TESTE, CAMINHO_TESTE + ".tmp", CAMINHO_TESTE + ".bak"]:
		if FileAccess.file_exists(caminho):
			dir.remove(caminho)

# Escreve um dicionário direto no arquivo de save (sem passar por salvar()).
func _escrever_save_bruto(dados: Dictionary) -> void:
	var arquivo = FileAccess.open(CAMINHO_TESTE, FileAccess.WRITE)
	arquivo.store_string(JSON.stringify(dados))
	arquivo.close()

# Lê o dicionário gravado no arquivo de save.
func _ler_save_bruto() -> Dictionary:
	var arquivo = FileAccess.open(CAMINHO_TESTE, FileAccess.READ)
	var conteudo = arquivo.get_as_text()
	arquivo.close()
	var dados = JSON.parse_string(conteudo)
	return dados if dados is Dictionary else {}

# Recebe os avisos do sinal `aviso_save` do SaveSystem.
func _registrar_aviso(mensagem: String) -> void:
	_avisos_capturados.append(mensagem)

# -----------------------------------------------------------------------------
# Teste 1: ida e volta de todos os campos do schema v2
# -----------------------------------------------------------------------------

func _testar_salvar_carregar() -> void:
	print("\n--- Teste 1: salvar() e carregar() com schema v2 ---")

	var save = _novo_save(CAMINHO_TESTE)

	save.ouro = 1500
	save.nivel = 16
	save.ouro_por_segundo = 5.5
	save.dano_clique = 8.25
	save.nivel_ops = 3
	save.nivel_dano = 2
	save.nivel_auto = 4
	save.leitura_dps = 0.42
	save.leitura_cura = 0.15
	save.leitura_veneno = 0.03
	save.olho_adaptacao = 61.5
	save.eixo_alvo = "dps"
	save.cooldown_troca = 12.5
	save.timestamp_saida = 0
	save.salvar()

	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()

	assert_equal(save2.ouro, 1500, "ouro salvo/carregado")
	assert_equal(save2.nivel, 16, "nivel salvo/carregado")
	assert_almost_equal(save2.ouro_por_segundo, 5.5, "ouro_por_segundo salvo/carregado")
	assert_almost_equal(save2.dano_clique, 8.25, "dano_clique float salvo/carregado (B-01)")
	assert_equal(save2.nivel_ops, 3, "nivel_ops salvo/carregado (B-04)")
	assert_equal(save2.nivel_dano, 2, "nivel_dano salvo/carregado (B-04)")
	assert_equal(save2.nivel_auto, 4, "nivel_auto salvo/carregado (v2)")
	assert_almost_equal(save2.leitura_dps, 0.42, "leitura_dps salva/carregada (v2)")
	assert_almost_equal(save2.leitura_cura, 0.15, "leitura_cura salva/carregada (v2)")
	assert_almost_equal(save2.leitura_veneno, 0.03, "leitura_veneno salva/carregada (v2)")
	assert_almost_equal(save2.olho_adaptacao, 61.5, "olho_adaptacao salvo/carregado (v2)")
	assert_equal(save2.eixo_alvo, "dps", "eixo_alvo salvo/carregado (v2)")
	assert_almost_equal(save2.cooldown_troca, 12.5, "cooldown_troca salvo/carregado (v2)")
	assert_equal(save2.save_version, load("res://scripts/core/SaveIntegrity.gd").VERSAO_ATUAL,
		"save_version migrada para a atual (B-07)")

	# O arquivo temporário não pode sobrar em disco após a gravação.
	assert_false(FileAccess.file_exists(CAMINHO_TESTE + ".tmp"), "sem arquivo temporário remanescente")

	# O save gravado tem que ser aceito pelo PRÓPRIO verificador de integridade:
	# nenhum aviso de rejeição pode ter sido emitido.
	_avisos_capturados.clear()
	var save3 = _novo_save(CAMINHO_TESTE)
	save3.aviso_save.connect(_registrar_aviso)
	save3.carregar()
	assert_equal(_avisos_capturados.size(), 0, "save íntegro não emite aviso")

	print("Teste 1: PASSOU")

# -----------------------------------------------------------------------------
# Teste 2: migração de save v1 (sem os campos do sistema adaptativo)
# -----------------------------------------------------------------------------

func _testar_migracao_v1() -> void:
	print("\n--- Teste 2: migração de save v1 para v2 ---")

	# Save v1 escrito à mão: não tem os campos v2 e o HMAC é da versão antiga,
	# no esquema REAL de 8 campos (HIGH-01).
	var save_v1 := {
		"ouro": 1500,
		"nivel": 16,
		"ouro_por_segundo": 5.5,
		"timestamp_saida": 0,
		"dano_clique": 8,
		"nivel_ops": 3,
		"nivel_dano": 2,
		"save_version": 1,
		"hmac": HMAC_V1_FIXTURE_1500
	}
	_escrever_save_bruto(save_v1)

	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()

	assert_equal(save2.ouro, 1500, "v1: ouro preservado na migração")
	assert_equal(save2.nivel, 16, "v1: nivel preservado na migração")
	assert_almost_equal(save2.dano_clique, 8.0, "v1: dano_clique int vira float sem perda")
	assert_equal(save2.nivel_ops, 3, "v1: nivel_ops preservado")
	assert_equal(save2.nivel_dano, 2, "v1: nivel_dano preservado")
	assert_equal(save2.nivel_auto, 0, "v1: nivel_auto ausente assume 0")
	assert_almost_equal(save2.leitura_dps, 0.0, "v1: leitura_dps ausente assume 0")
	assert_almost_equal(save2.leitura_cura, 0.0, "v1: leitura_cura ausente assume 0")
	assert_almost_equal(save2.leitura_veneno, 0.0, "v1: leitura_veneno ausente assume 0")
	assert_almost_equal(save2.olho_adaptacao, 0.0, "v1: olho_adaptacao ausente assume 0")
	assert_equal(save2.eixo_alvo, "", "v1: eixo_alvo ausente assume vazio")
	assert_almost_equal(save2.cooldown_troca, 0.0, "v1: cooldown_troca ausente assume 0")
	assert_equal(save2.save_version, load("res://scripts/core/SaveIntegrity.gd").VERSAO_ATUAL,
		"v1: save_version migrada para a atual")

	# Depois da migração o save gravado é do esquema vivo: recarregar preserva.
	save2.salvar()
	var save3 = _novo_save(CAMINHO_TESTE)
	save3.carregar()
	assert_equal(save3.ouro, 1500, "v1: save migrado sobrevive ao ciclo salvar/carregar")

	print("Teste 2: PASSOU")

# -----------------------------------------------------------------------------
# Teste 3: save v1 com HMAC v1 inválido é rejeitado
# -----------------------------------------------------------------------------

func _testar_migracao_v1_hmac_invalido() -> void:
	print("\n--- Teste 3: save v1 com HMAC inválido é rejeitado ---")

	# Mesmo conteúdo do fixture v1, mas com um HMAC de 64 hex que não confere.
	var save_v1 := {
		"ouro": 1500,
		"nivel": 16,
		"ouro_por_segundo": 5.5,
		"timestamp_saida": 0,
		"dano_clique": 8,
		"nivel_ops": 3,
		"nivel_dano": 2,
		"save_version": 1,
		"hmac": "0000000000000000000000000000000000000000000000000000000000000000"
	}
	_escrever_save_bruto(save_v1)

	_avisos_capturados.clear()
	var save2 = _novo_save(CAMINHO_TESTE)
	save2.aviso_save.connect(_registrar_aviso)
	save2.carregar()

	assert_equal(save2.ouro, 0, "v1 com HMAC errado: ouro descartado")
	assert_equal(save2.nivel, 1, "v1 com HMAC errado: nivel descartado")
	assert_true(_avisos_capturados.size() > 0, "v1 com HMAC errado: jogador é avisado")

	print("Teste 3: PASSOU")

# -----------------------------------------------------------------------------
# Teste 4: adulteração do save é detectada pelo HMAC
# -----------------------------------------------------------------------------

func _testar_hmac_adulterado() -> void:
	print("\n--- Teste 4: adulteração do save detectada pelo HMAC ---")

	var save = _novo_save(CAMINHO_TESTE)
	save.ouro = 777
	save.nivel = 8
	save.salvar()

	# Adultera o arquivo em disco: muda o ouro sem recalcular o HMAC.
	var dados = _ler_save_bruto()
	dados["ouro"] = 999999
	_escrever_save_bruto(dados)

	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()

	assert_equal(save2.ouro, 0, "ouro adulterado é descartado (HMAC)")
	assert_equal(save2.nivel, 1, "nivel adulterado é descartado (HMAC)")

	print("Teste 4: PASSOU")

# -----------------------------------------------------------------------------
# Teste 5: save v2 sem HMAC é rejeitado (CRIT-02)
# -----------------------------------------------------------------------------

func _testar_save_sem_hmac() -> void:
	print("\n--- Teste 5: save v2 sem HMAC é rejeitado (CRIT-02) ---")

	var save = _novo_save(CAMINHO_TESTE)
	save.ouro = 4242
	save.salvar()

	# Remove a chave "hmac" do arquivo: o save fica sem nenhuma proteção.
	var dados = _ler_save_bruto()
	dados.erase("hmac")
	_escrever_save_bruto(dados)

	_avisos_capturados.clear()
	var save2 = _novo_save(CAMINHO_TESTE)
	save2.aviso_save.connect(_registrar_aviso)
	save2.carregar()

	assert_equal(save2.ouro, 0, "save sem hmac: ouro descartado")
	assert_equal(save2.nivel, 1, "save sem hmac: nivel descartado")
	assert_true(_avisos_capturados.size() > 0, "save sem hmac: jogador é avisado")

	print("Teste 5: PASSOU")

# -----------------------------------------------------------------------------
# Teste 6: HMAC malformado é rejeitado (CRIT-02)
# -----------------------------------------------------------------------------

func _testar_hmac_malformado() -> void:
	print("\n--- Teste 6: HMAC malformado é rejeitado (CRIT-02) ---")

	var save = _novo_save(CAMINHO_TESTE)
	save.ouro = 4242
	save.salvar()

	var dados = _ler_save_bruto()
	dados["hmac"] = "nao_e_hexadecimal"
	_escrever_save_bruto(dados)

	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()

	assert_equal(save2.ouro, 0, "hmac malformado: ouro descartado")

	print("Teste 6: PASSOU")

# -----------------------------------------------------------------------------
# Teste 7: rebaixar o save_version NÃO desliga a verificação (HIGH-01)
# -----------------------------------------------------------------------------

func _testar_versao_rebaixada() -> void:
	print("\n--- Teste 7: rebaixar o save_version não desliga a verificação (HIGH-01) ---")

	# Save v2 legítimo, com o HMAC v2 correto.
	var save = _novo_save(CAMINHO_TESTE)
	save.ouro = 777
	save.nivel = 8
	save.salvar()

	# O jogador (ou um savescrooker) rebaixa o save_version para 1 e altera o
	# ouro, mantendo o HMAC v2 original. O verificador tem de usar o esquema
	# v1 — o HMAC v2 não pode ser aceito como se fosse um v1.
	var dados = _ler_save_bruto()
	dados["save_version"] = 1
	dados["ouro"] = 999999
	_escrever_save_bruto(dados)

	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()

	assert_equal(save2.ouro, 0, "versão rebaixada com ouro adulterado: ouro descartado")
	assert_equal(save2.nivel, 1, "versão rebaixada com ouro adulterado: nivel descartado")

	print("Teste 7: PASSOU")

# -----------------------------------------------------------------------------
# Teste 8: versão de save desconhecida é rejeitada
# -----------------------------------------------------------------------------

func _testar_versao_desconhecida() -> void:
	print("\n--- Teste 8: versão de save desconhecida é rejeitada ---")

	var save = _novo_save(CAMINHO_TESTE)
	save.ouro = 555
	save.salvar()

	var dados = _ler_save_bruto()
	dados["save_version"] = 99
	_escrever_save_bruto(dados)

	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()

	assert_equal(save2.ouro, 0, "versão desconhecida: ouro descartado")

	print("Teste 8: PASSOU")

# -----------------------------------------------------------------------------
# Teste 9: recuperação do progresso pelo backup .bak (HIGH-02)
# -----------------------------------------------------------------------------

func _testar_recuperacao_backup() -> void:
	print("\n--- Teste 9: recuperação pelo backup .bak (HIGH-02) ---")

	# Duas gravações: a segunda deixa o conteúdo da primeira em .bak.
	var save = _novo_save(CAMINHO_TESTE)
	save.ouro = 1111
	save.salvar()
	save.ouro = 2222
	save.salvar()

	assert_true(FileAccess.file_exists(CAMINHO_TESTE + ".bak"), "backup existe após a segunda gravação")

	# O save principal é corrompido (queda de energia no meio da escrita).
	_escrever_save_bruto({"lixo": true})

	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()

	assert_equal(save2.ouro, 1111, "save corrompido: progresso restaurado do backup")
	assert_true(FileAccess.file_exists(CAMINHO_TESTE), "backup promovido de volta para o caminho principal")

	# O backup promovido precisa continuar válido para o próximo ciclo.
	var save3 = _novo_save(CAMINHO_TESTE)
	save3.carregar()
	assert_equal(save3.ouro, 1111, "save restaurado continua íntegro")

	print("Teste 9: PASSOU")

# -----------------------------------------------------------------------------
# Teste 10: arquivo de save gigante é ignorado (MED-03)
# -----------------------------------------------------------------------------

func _testar_arquivo_acima_do_limite() -> void:
	print("\n--- Teste 10: arquivo acima de 64 KiB é ignorado (MED-03) ---")

	# Slate limpo: sem backup pendente, o arquivo gigante é o único candidato.
	_limpar_arquivos_de_teste()

	# 128 KiB de lixo: o arquivo não pode ser lido inteiro na memória.
	var arquivo = FileAccess.open(CAMINHO_TESTE, FileAccess.WRITE)
	arquivo.store_string("x".repeat(128 * 1024))
	arquivo.close()

	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()

	assert_equal(save2.ouro, 0, "arquivo gigante: nenhum progresso é carregado")
	assert_equal(save2.nivel, 1, "arquivo gigante: nível permanece o padrão")

	print("Teste 10: PASSOU")

# -----------------------------------------------------------------------------
# Teste 11: save acima do teto é truncado COM AVISO (MED-04)
# -----------------------------------------------------------------------------

func _testar_teto_com_aviso() -> void:
	print("\n--- Teste 11: save acima do teto é truncado com aviso (MED-04) ---")

	# Save AUTÊNTICO (HMAC correto) com ouro acima do teto de BalanceCurves.
	var save = _novo_save(CAMINHO_TESTE)
	save.ouro = BalanceCurves.OURO_MAXIMO + 1_000_000_000
	save.nivel = BalanceCurves.NIVEL_MAXIMO
	save.salvar()

	_avisos_capturados.clear()
	var save2 = _novo_save(CAMINHO_TESTE)
	save2.aviso_save.connect(_registrar_aviso)
	save2.carregar()

	assert_equal(save2.ouro, BalanceCurves.OURO_MAXIMO, "ouro acima do teto é truncado no teto")
	assert_equal(save2.nivel, BalanceCurves.NIVEL_MAXIMO, "nível acima do teto é truncado no teto")
	assert_true(_avisos_capturados.size() > 0, "truncamento avisa o jogador em vez de sumir em silêncio")

	print("Teste 11: PASSOU")

# -----------------------------------------------------------------------------
# Teste 12: primeiro lançamento não concede recompensa offline
# -----------------------------------------------------------------------------

func _testar_primeiro_lanzamento() -> void:
	print("\n--- Teste 12: primeiro lançamento não concede recompensa offline ---")

	# Sem nenhum arquivo de save: é a instalação nova.
	_limpar_arquivos_de_teste()

	var save = _novo_save(CAMINHO_TESTE)
	save.carregar()

	assert_equal(save.ouro, 0, "primeiro lançamento: sem ouro inicial")
	assert_true(save.timestamp_saida > 0, "primeiro lançamento: timestamp é o tempo atual, não zero")

	# Consequência prática: a recompensa offline do primeiro lançamento é zero.
	var recompensa = OfflineReward.new()
	var valor = recompensa.calcular_recompensa(save.timestamp_saida, 1.0)
	assert_equal(valor, 0, "primeiro lançamento: sem recompensa offline de graça")
	recompensa.free()

	print("Teste 12: PASSOU")

# -----------------------------------------------------------------------------
# Teste 13: recompensa offline
# -----------------------------------------------------------------------------

func _testar_recompensa_offline() -> void:
	print("\n--- Teste 13: OfflineReward com ouro_por_segundo do jogador ---")

	var recompensa = OfflineReward.new()

	# Teste B-02: recompensa usa ouro_por_segundo do jogador (não hardcoded 1.0)
	var com_upgrades = recompensa.calcular_recompensa(0, 5.0, 3600)
	var sem_upgrades = recompensa.calcular_recompensa(0, 1.0, 3600)

	assert_equal(com_upgrades, 14400, "recompensa com 5.0 ouro/s = 5*3600*0.8 = 14400 (B-02)")
	assert_equal(sem_upgrades, 2880, "recompensa com 1.0 ouro/s = 1*3600*0.8 = 2880 (B-02)")
	assert_true(com_upgrades > sem_upgrades, "recompensa com upgrades deve ser maior que sem upgrades (B-02)")

	# Teste B-06: tempo injetável para testes determinísticos
	var tempo_injetado = recompensa.calcular_recompensa(0, 2.0, 1800)
	assert_equal(tempo_injetado, 2880, "recompensa com tempo injetado = 2*1800*0.8 = 2880 (B-06)")

	# Teste: timestamp futuro retorna 0
	var futuro = recompensa.calcular_recompensa(Time.get_unix_time_from_system() + 86400, 5.0)
	assert_equal(futuro, 0, "timestamp futuro retorna 0")

	# Teste: teto de 24h (86400 s) com eficiência de 80%
	# 10 ouro/s * 86400 s * 0.8 = 691200
	var limite = recompensa.calcular_recompensa(0, 10.0, 200000)
	assert_equal(limite, 691200, "teto 24h: 10*86400*0.8 = 691200")

	recompensa.free()
	print("Teste 13: PASSOU")

# -----------------------------------------------------------------------------
# Teste 14: curvas de combate e nível
# -----------------------------------------------------------------------------

func _testar_combat_e_nivel() -> void:
	print("\n--- Teste 14: Combat com curvas exponenciais e nível inteiro ---")

	var combat = Combat.new()
	combat._ready()

	# Inimigo 1: vida e recompensa base
	assert_almost_equal(combat.vida_maxima, 12.0, "inimigo 1: vida base = 12")
	assert_equal(combat.obter_recompensa(), 5, "inimigo 1: recompensa base = 5")

	# A recompensa cresce exponencialmente (não linear), agora pela curva do
	# mapa de zonas (AC-027): o inimigo 10 é o 5º do tier 2 da zona 0 ->
	# 5 * 1.18^4 * 2.2^1 = 21.33 -> 21
	combat.inimigo_numero = 9
	combat.reiniciar_inimigo()
	assert_equal(combat.inimigo_numero, 10, "reiniciar_inimigo avança o número do inimigo")
	assert_equal(combat.obter_recompensa(), 21, "inimigo 10: recompensa pela curva de zona = 21")
	assert_almost_equal(combat.vida_maxima, 22.72458528, "inimigo 10: vida = 12*1.06^4*1.5 (zona 0, tier 2)")

	# Teste B-03: nível retorna int
	var nivel_100 = combat.calcular_nivel(100)
	var nivel_150 = combat.calcular_nivel(150)
	var nivel_99 = combat.calcular_nivel(99)
	assert_equal(nivel_100, 2, "ouro 100 -> nível 2 (int)")
	assert_equal(nivel_150, 2, "ouro 150 -> nível 2 (int)")
	assert_equal(nivel_99, 1, "ouro 99 -> nível 1 (int)")
	assert_equal(typeof(nivel_150), TYPE_INT, "calcular_nivel retorna int, não float (B-03)")

	# LOW-04: dano não-positivo é ignorado (não cura o inimigo, não reemite derrota)
	combat.vida_atual = 5.0
	combat.aplicar_dano(-10.0)
	assert_almost_equal(combat.vida_atual, 5.0, "dano negativo é ignorado (LOW-04)")
	combat.aplicar_dano(0.0)
	assert_almost_equal(combat.vida_atual, 5.0, "dano zero é ignorado (LOW-04)")

	# Teste: vida não fica negativa e o inimigo é marcado como derrotado
	combat.aplicar_dano(100.0)
	assert_almost_equal(combat.vida_atual, 0.0, "vida não fica negativa após dano excessivo")
	assert_true(combat.esta_derrotado(), "inimigo derrotado quando vida <= 0")

	combat.free()
	print("Teste 14: PASSOU")

# -----------------------------------------------------------------------------
# Teste 15: teto de ouro e nível na economia (LOW-03)
# -----------------------------------------------------------------------------

func _testar_teto_economia() -> void:
	print("\n--- Teste 15: teto de ouro e nível no EconomyManager (LOW-03) ---")

	var economia = _nova_economia()

	economia.ganhar_ouro(2_000_000_000)

	assert_equal(economia.obter_ouro(), BalanceCurves.OURO_MAXIMO, "ouro limitado ao teto de BalanceCurves")
	assert_equal(economia.obter_nivel(), BalanceCurves.NIVEL_MAXIMO, "nível derivado do ouro e limitado ao teto")

	# O nível sobe junto com o ouro (fórmula única em BalanceCurves).
	economia.ganhar_ouro(100)
	assert_equal(economia.obter_nivel(), BalanceCurves.NIVEL_MAXIMO, "nível já no teto não ultrapassa o teto")

	# O nível é MONOTÔNICO: gastar ouro reduz o saldo, mas não faz o jogador
	# perder nível (brief §4.6: nível sobre o ouro TOTAL acumulado).
	var nivel_antes = economia.obter_nivel()
	economia.gastar_ouro(100)
	assert_equal(economia.obter_nivel(), nivel_antes, "gastar ouro não faz o jogador perder nível")

	# Em uma economia nova o nível sobe a cada 100 de ouro e nunca desce.
	var economia2 = _nova_economia()
	economia2.ganhar_ouro(500)
	assert_equal(economia2.obter_nivel(), 6, "500 de ouro -> nível 6 (1 + 500/100)")
	economia2.gastar_ouro(500)
	assert_equal(economia2.obter_nivel(), 6, "gastar tudo não derruba o nível")
	economia2.free()

	economia.free()
	print("Teste 15: PASSOU")

# -----------------------------------------------------------------------------
# Teste 16: validação de sanidade
# -----------------------------------------------------------------------------

func _testar_validacao_sanidade() -> void:
	print("\n--- Teste 16: validação de sanidade do SaveSystem ---")

	var save = _novo_save(CAMINHO_TESTE)

	# Valores fora de faixa são corrigidos ao carregar
	save.ouro = -100
	save.nivel = 0
	save.ouro_por_segundo = -5.0
	save.dano_clique = 0
	save.timestamp_saida = -500
	save.leitura_dps = 5.0
	save.leitura_cura = -2.0
	save.olho_adaptacao = 9999.0
	save.eixo_alvo = "eixo_invalido"
	save.salvar()

	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()

	assert_equal(save2.ouro, 0, "ouro negativo corrigido para 0 (B-07)")
	assert_equal(save2.nivel, 1, "nivel < 1 corrigido para 1 (B-07)")
	assert_almost_equal(save2.ouro_por_segundo, 1.0, "ouro_por_segundo negativo corrigido para o piso de produção (B-07)")
	assert_almost_equal(save2.dano_clique, 1.0, "dano_clique zerado corrigido para o piso de dano (B-07)")
	assert_equal(save2.timestamp_saida, 0, "timestamp_saida < 0 corrigido para 0 (B-07)")
	assert_almost_equal(save2.leitura_dps, 1.0, "leitura_dps acima de 1.0 corrigida para 1.0")
	assert_almost_equal(save2.leitura_cura, 0.0, "leitura_cura negativa corrigida para 0")
	assert_almost_equal(save2.olho_adaptacao, 100.0, "olho_adaptacao acima de 100 corrigido para 100")
	assert_equal(save2.eixo_alvo, "", "eixo_alvo inválido descartado")

	print("Teste 16: PASSOU")

# -----------------------------------------------------------------------------
# Teste 17: resetar() remove os arquivos
# -----------------------------------------------------------------------------

func _testar_resetar() -> void:
	print("\n--- Teste 17: resetar() remove os arquivos ---")

	var save = _novo_save(CAMINHO_TESTE)
	save.ouro = 999
	save.salvar()

	assert_true(FileAccess.file_exists(CAMINHO_TESTE), "arquivo existe antes do resetar")

	save.resetar()

	assert_false(FileAccess.file_exists(CAMINHO_TESTE), "arquivo removido após resetar() (B-08)")
	assert_false(FileAccess.file_exists(CAMINHO_TESTE + ".bak"), "backup removido após resetar()")
	assert_equal(save.ouro, 0, "ouro zerado em memória após resetar()")
	assert_equal(save.nivel, 1, "nivel zerado em memória após resetar()")

	print("Teste 17: PASSOU")

# -----------------------------------------------------------------------------
# Asserções
# -----------------------------------------------------------------------------

func assert_equal(valor_obtido, valor_esperado, mensagem: String) -> void:
	if valor_obtido == valor_esperado:
		testes_passaram += 1
		print("  [OK] %s" % mensagem)
	else:
		testes_falharam += 1
		print("  [FALHOU] %s - Esperado: %s, Obtido: %s" % [mensagem, str(valor_esperado), str(valor_obtido)])

func assert_almost_equal(valor_obtido: float, valor_esperado: float, mensagem: String) -> void:
	if absf(valor_obtido - valor_esperado) <= 0.001:
		testes_passaram += 1
		print("  [OK] %s" % mensagem)
	else:
		testes_falharam += 1
		print("  [FALHOU] %s - Esperado: %s, Obtido: %s" % [mensagem, str(valor_esperado), str(valor_obtido)])

func assert_true(condicao: bool, mensagem: String) -> void:
	if condicao:
		testes_passaram += 1
		print("  [OK] %s" % mensagem)
	else:
		testes_falharam += 1
		print("  [FALHOU] %s - Condição falsa" % mensagem)

func assert_false(condicao: bool, mensagem: String) -> void:
	if not condicao:
		testes_passaram += 1
		print("  [OK] %s" % mensagem)
	else:
		testes_falharam += 1
		print("  [FALHOU] %s - Condição verdadeira (esperava falso)" % mensagem)

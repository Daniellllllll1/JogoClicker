extends SceneTree

# ==============================================================================
# TestePersistenciaV5 — suíte de testes do schema de save v5 (23 campos).
#
# Executar com:
#   tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . -s res://scripts/test/TestePersistenciaV5.gd
#
# IMPORTANTE: arquivo de save SEPARADO ("user://save_teste_persistencia_v5.json").
# Esta suíte NÃO encosta no save real do jogador ("user://save.json") — rodar
# os testes não pode custar o progresso de quem está jogando.
# Estende SceneTree (e não Node) porque o script roda como MainLoop: quem
# encerra o processo é `quit(codigo)`, disponível só em SceneTree.
#
# O que o v5 acrescenta ao v4:
#   - "zona": a zona atual do mapa de zonas (índice 0-based, 0..3).
#
# REGRA DE OURO (o contrato mais importante desta suíte): o índice do inimigo
# (`inimigo_numero`) é a VERDADE da progressão e a zona é SEMPRE derivada dele
# via ZoneCurves.zona_do_indice — inclusive quando o arquivo traz o campo
# "zona". O valor gravado é um espelho legível do save (e a base do "Mapa de
# Atalho" do design): quando diverge do derivado, o DERIVADO vence e o jogador
# é avisado pelo sinal `aviso_save` — o load nunca quebra por causa da zona.
# ==============================================================================

const CAMINHO_TESTE := "user://save_teste_persistencia_v5.json"

# O contrato de integridade (esquemas v1..v5, quantização, serialização
# canônica e HMAC) vive no SaveIntegrity: a suíte confere os saves com a MESMA
# implementação que o jogo usa (nenhum HMAC reimplementado dentro do teste).
const SaveIntegrity := preload("res://scripts/core/SaveIntegrity.gd")

# Os 23 campos do esquema v5 (22 do v4 + "zona"). O arquivo em disco tem
# estes 23 campos mais o "hmac" — 24 chaves ao todo.
const CAMPOS_V5: Array[String] = [
	"ouro",
	"nivel",
	"ouro_por_segundo",
	"timestamp_saida",
	"dano_clique",
	"nivel_ops",
	"nivel_dano",
	"nivel_auto",
	"leitura_dps",
	"leitura_cura",
	"leitura_veneno",
	"olho_adaptacao",
	"eixo_alvo",
	"cooldown_troca",
	"inimigo_numero",
	"nivel_cura",
	"nivel_veneno",
	"almas_totais",
	"prestigios",
	"missoes",
	"conquistas",
	"zona",
	"save_version"
]

const TOTAL_CAMPOS_V5 := 23

# Tolerância do round-trip: a precisão de quantização do save (CRIT-01).
const TOLERANCIA_ROUND_TRIP := 0.000001

var testes_passaram: int = 0
var testes_falharam: int = 0

# Avisos emitidos pelo sinal `aviso_save` durante o teste em andamento.
var _avisos_capturados: Array[String] = []

func _initialize() -> void:
	print("=== INICIANDO TESTES DE PERSISTÊNCIA V5 ===")
	_testar_round_trip_v5()
	_testar_assinatura_diferente_entre_versoes()
	_testar_migracao_v4_sem_zona()
	_testar_zona_divergente_vence_derivada()
	_testar_zona_corrompida_saneada()
	_testar_reset_limpa_zona()
	_testar_migracao_v4_preserva_progresso()
	_testar_adulteracao_quebra_hmac_v5()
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

# --- Helpers ----------------------------------------------------------------
# Instância isolada do SaveSystem apontando para o arquivo de teste. O retorno
# é Variant: o acesso aos membros próprios do SaveSystem é dinâmico.
#
# A instância é criada com `load(...).new()` e NÃO pelo identificador global
# do autoload: um script carregado com `-s` é compilado antes de o motor
# registrar os autoloads, e referenciar "SaveSystem" quebraria a compilação.
func _novo_save(caminho: String) -> Variant:
	var save = load("res://scripts/autoload/SaveSystem.gd").new()
	save.caminho_save = caminho
	save.aviso_save.connect(_registrar_aviso)
	return save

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
	if arquivo == null:
		return {}
	var conteudo: String = arquivo.get_as_text()
	arquivo.close()
	var dados = JSON.parse_string(conteudo)
	return dados if dados is Dictionary else {}

# Recebe os avisos do sinal `aviso_save` do SaveSystem.
func _registrar_aviso(mensagem: String) -> void:
	_avisos_capturados.append(mensagem)

# Round-trip de JSON: o HMAC é assinado sobre os valores EXATAMENTE como o
# SaveSystem os lê do arquivo gravado.
func _round_trip_json(dados: Dictionary) -> Dictionary:
	var relido = JSON.parse_string(JSON.stringify(dados))
	var saida: Dictionary = {}
	for chave in relido:
		saida[chave] = relido[chave]
	return saida

func _como_dict(valor: Variant) -> Dictionary:
	return valor if valor is Dictionary else {}

func _como_array(valor: Variant) -> Array:
	return valor if valor is Array else []

# Lê um inteiro validando APENAS o tipo (sem clamp) — o mesmo comportamento do
# _ler_bruto_int do SaveSystem: um valor de tipo errado vira o default.
func _ler_int(lidos: Dictionary, chave: String, padrao: int) -> int:
	if not lidos.has(chave):
		return padrao
	var bruto = lidos[chave]
	if typeof(bruto) != TYPE_INT and typeof(bruto) != TYPE_FLOAT:
		return padrao
	return int(bruto)

# Normaliza um save v5 (23 campos) como o SaveSystem o LÊ do disco: inteiros
# via int(), floats via float() (e quantizados), eixo via String() e os painéis
# como dicionário.
#
# É este dicionário que o HMAC v5 assina — o teste usa a MESMA normalização
# para provar que a serialização canônica sobrevive ao round-trip do JSON.
func _normalizar_v5(dados: Dictionary, via_json: bool = true) -> Dictionary:
	var lidos: Dictionary = _round_trip_json(dados) if via_json else dados.duplicate(true)
	var normalizado: Dictionary = {
		"ouro": int(lidos.get("ouro", 0)),
		"nivel": int(lidos.get("nivel", 1)),
		"ouro_por_segundo": float(lidos.get("ouro_por_segundo", 1.0)),
		"timestamp_saida": int(lidos.get("timestamp_saida", 0)),
		"dano_clique": float(lidos.get("dano_clique", 1.0)),
		"nivel_ops": int(lidos.get("nivel_ops", 0)),
		"nivel_dano": int(lidos.get("nivel_dano", 0)),
		"nivel_auto": int(lidos.get("nivel_auto", 0)),
		"leitura_dps": float(lidos.get("leitura_dps", 0.0)),
		"leitura_cura": float(lidos.get("leitura_cura", 0.0)),
		"leitura_veneno": float(lidos.get("leitura_veneno", 0.0)),
		"olho_adaptacao": float(lidos.get("olho_adaptacao", 0.0)),
		"eixo_alvo": String(lidos.get("eixo_alvo", "")),
		"cooldown_troca": float(lidos.get("cooldown_troca", 0.0)),
		"inimigo_numero": int(lidos.get("inimigo_numero", 1)),
		"nivel_cura": int(lidos.get("nivel_cura", 0)),
		"nivel_veneno": int(lidos.get("nivel_veneno", 0)),
		"almas_totais": int(lidos.get("almas_totais", 0)),
		"prestigios": int(lidos.get("prestigios", 0)),
		"missoes": _como_dict(lidos.get("missoes", {})),
		"conquistas": _como_dict(lidos.get("conquistas", {})),
		"zona": _ler_int(lidos, "zona", 0),
		"save_version": int(lidos.get("save_version", 5))
	}
	return SaveIntegrity.quantizar_bruto(normalizado)

# Normaliza um save v4 (22 campos, sem "zona") como o SaveSystem o lê do disco.
# O esquema v4 está CONGELADO: a assinatura é sempre a da v4.
func _normalizar_v4(dados: Dictionary, via_json: bool = true) -> Dictionary:
	var lidos: Dictionary = _round_trip_json(dados) if via_json else dados.duplicate(true)
	var normalizado: Dictionary = {
		"ouro": int(lidos.get("ouro", 0)),
		"nivel": int(lidos.get("nivel", 1)),
		"ouro_por_segundo": float(lidos.get("ouro_por_segundo", 1.0)),
		"timestamp_saida": int(lidos.get("timestamp_saida", 0)),
		"dano_clique": float(lidos.get("dano_clique", 1.0)),
		"nivel_ops": int(lidos.get("nivel_ops", 0)),
		"nivel_dano": int(lidos.get("nivel_dano", 0)),
		"nivel_auto": int(lidos.get("nivel_auto", 0)),
		"leitura_dps": float(lidos.get("leitura_dps", 0.0)),
		"leitura_cura": float(lidos.get("leitura_cura", 0.0)),
		"leitura_veneno": float(lidos.get("leitura_veneno", 0.0)),
		"olho_adaptacao": float(lidos.get("olho_adaptacao", 0.0)),
		"eixo_alvo": String(lidos.get("eixo_alvo", "")),
		"cooldown_troca": float(lidos.get("cooldown_troca", 0.0)),
		"inimigo_numero": int(lidos.get("inimigo_numero", 1)),
		"nivel_cura": int(lidos.get("nivel_cura", 0)),
		"nivel_veneno": int(lidos.get("nivel_veneno", 0)),
		"almas_totais": int(lidos.get("almas_totais", 0)),
		"prestigios": int(lidos.get("prestigios", 0)),
		"missoes": _como_dict(lidos.get("missoes", {})),
		"conquistas": _como_dict(lidos.get("conquistas", {})),
		"save_version": 4
	}
	return SaveIntegrity.quantizar_bruto(normalizado)

# Grava um save v4 LEGÍTIMO em disco (esquema congelado: 22 campos, a semente
# v4 e a ordem de campos da v4).
func _escrever_save_v4(campos: Dictionary) -> void:
	var em_disco: Dictionary = campos.duplicate(true)
	em_disco["save_version"] = 4
	em_disco["hmac"] = SaveIntegrity.calcular_hmac_v4(_normalizar_v4(em_disco))
	_escrever_save_bruto(em_disco)

# Grava um save v5 LEGÍTIMO em disco (esquema vivo: 23 campos).
#
# A assinatura pode ser passada de fora para montar o teste de "payload v4
# assinado com o HMAC v5" (e vice-versa).
func _escrever_save_v5(campos: Dictionary, assinatura: String = "") -> void:
	var em_disco: Dictionary = campos.duplicate(true)
	em_disco["save_version"] = 5
	var hmac_final: String = assinatura
	if hmac_final == "":
		hmac_final = SaveIntegrity.calcular_hmac_v5(_normalizar_v5(em_disco))
	em_disco["hmac"] = hmac_final
	_escrever_save_bruto(em_disco)

# --- Payloads de exemplo (formato real dos gerenciadores) -------------------
# Payload do MissionManager.to_dict(): painel de 3 missões + streak.
func _payload_missoes() -> Dictionary:
	return {
		"versao": 1,
		"missoes": [
			{"id": "clique-0-4242", "tipo": "clique", "alvo": 25, "progresso": 10,
				"concluida": false, "recompensa_ouro": 40},
			{"id": "cura-1-4242", "tipo": "cura", "alvo": 3, "progresso": 1,
				"concluida": true, "recompensa_ouro": 60},
			{"id": "veneno-2-4242", "tipo": "veneno", "alvo": 5, "progresso": 0,
				"concluida": false, "recompensa_ouro": 50}
		],
		"streak": 2,
		"missoes_concluidas": 7,
		"semente": 4242
	}

# Payload do AchievementManager.to_dict(): contadores + desbloqueadas + nível.
func _payload_conquistas() -> Dictionary:
	return {
		"versao": 1,
		"contadores": {"clique": 120, "cura": 3, "veneno": 40, "inimigo": 15},
		"desbloqueadas": ["primeiro-clique", "mestre-cura"],
		"nivel": 2
	}

# Os 22 campos do esquema v4 (sem "zona"). O inimigo 20 está na zona 1 do
# mapa: a zona derivada NÃO é zero, o que prova que a derivação acontece de
# verdade (e não por coincidência do default).
func _fixture_v4() -> Dictionary:
	return {
		"ouro": 1500,
		"nivel": 16,
		"ouro_por_segundo": 5.5,
		"timestamp_saida": 1700000000,
		"dano_clique": 8.25,
		"nivel_ops": 3,
		"nivel_dano": 2,
		"nivel_auto": 4,
		"leitura_dps": 0.42,
		"leitura_cura": 0.15,
		"leitura_veneno": 0.03,
		"olho_adaptacao": 61.5,
		"eixo_alvo": "dps",
		"cooldown_troca": 12.5,
		"inimigo_numero": 20,
		"nivel_cura": 2,
		"nivel_veneno": 1,
		"almas_totais": 3,
		"prestigios": 1,
		"missoes": _payload_missoes(),
		"conquistas": _payload_conquistas(),
		"save_version": 4
	}

# Os 23 campos do esquema v5: o fixture v4 mais a zona.
func _fixture_v5() -> Dictionary:
	var campos: Dictionary = _fixture_v4()
	campos["save_version"] = 5
	campos["zona"] = ZoneCurves.zona_do_indice(20)
	return campos

# --- Teste 1: round-trip do schema v5 ---------------------------------------
# Grava o estado completo (23 campos) e exige que tudo volte.
func _testar_round_trip_v5() -> void:
	print("\n--- Teste 1: round-trip do schema v5 ---")
	_limpar_arquivos_de_teste()
	_avisos_capturados.clear()
	var save = _novo_save(CAMINHO_TESTE)
	save.ouro = 1500
	save.nivel = 16
	save.ouro_por_segundo = 5.5
	save.timestamp_saida = 1700000000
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
	save.inimigo_numero = 32
	save.nivel_cura = 2
	save.nivel_veneno = 1
	save.almas_totais = 3
	save.prestigios = 1
	save.missoes = _payload_missoes()
	save.conquistas = _payload_conquistas()
	save.zona = ZoneCurves.zona_do_indice(32)
	save.salvar()

	var em_disco: Dictionary = _ler_save_bruto()
	assert_equal(em_disco.size(), TOTAL_CAMPOS_V5 + 1,
		"o arquivo v5 tem os 23 campos de dados mais o hmac")
	for campo in CAMPOS_V5:
		assert_true(em_disco.has(campo), "o campo '%s' está gravado no arquivo v5" % campo)
	assert_equal(int(em_disco.get("save_version", -1)), 5, "o arquivo gravado é do schema v5")
	assert_equal(int(em_disco.get("zona", -1)), 2, "a zona 2 está gravada no arquivo")
	assert_equal(int(em_disco.get("inimigo_numero", -1)), 32, "o inimigo 32 está gravado no arquivo")

	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()
	assert_equal(save2.ouro, 1500, "o ouro sobrevive ao ciclo salvar/carregar")
	assert_equal(save2.nivel, 16, "o nível sobrevive ao ciclo salvar/carregar")
	assert_almost_equal(save2.ouro_por_segundo, 5.5, "ouro_por_segundo sobrevive ao ciclo")
	assert_equal(save2.timestamp_saida, 1700000000, "o timestamp sobrevive ao ciclo")
	assert_almost_equal(save2.dano_clique, 8.25, "o dano por clique sobrevive ao ciclo")
	assert_equal(save2.nivel_ops, 3, "nivel_ops sobrevive ao ciclo")
	assert_equal(save2.nivel_dano, 2, "nivel_dano sobrevive ao ciclo")
	assert_equal(save2.nivel_auto, 4, "nivel_auto sobrevive ao ciclo")
	assert_almost_equal(save2.leitura_dps, 0.42, "leitura_dps sobrevive ao ciclo")
	assert_almost_equal(save2.leitura_cura, 0.15, "leitura_cura sobrevive ao ciclo")
	assert_almost_equal(save2.leitura_veneno, 0.03, "leitura_veneno sobrevive ao ciclo")
	assert_almost_equal(save2.olho_adaptacao, 61.5, "olho_adaptacao sobrevive ao ciclo")
	assert_equal(save2.eixo_alvo, "dps", "eixo_alvo sobrevive ao ciclo")
	assert_almost_equal(save2.cooldown_troca, 12.5, "cooldown_troca sobrevive ao ciclo")
	assert_equal(save2.inimigo_numero, 32, "inimigo_numero sobrevive ao ciclo")
	assert_equal(save2.nivel_cura, 2, "nivel_cura sobrevive ao ciclo")
	assert_equal(save2.nivel_veneno, 1, "nivel_veneno sobrevive ao ciclo")
	assert_equal(save2.almas_totais, 3, "almas_totais sobrevive ao ciclo")
	assert_equal(save2.prestigios, 1, "prestigios sobrevive ao ciclo")
	assert_equal(save2.missoes.get("streak", -1), 2, "o painel de missões sobrevive")
	assert_equal(save2.conquistas.get("nivel", -1), 2, "o painel de conquistas sobrevive")
	assert_equal(save2.zona, 2, "a zona volta do arquivo")
	assert_equal(save2.save_version, 5, "o save recarregado é do schema v5")
	assert_equal(_avisos_capturados.size(), 0, "o save v5 legítimo não gera nenhum aviso")
	print("Teste 1: PASSOU")

# --- Teste 2: a assinatura muda entre versões -------------------------------
# Um esquema legado é conferido com a SUA chave e a SUA ordem de campos:
# rebaixar o save_version nunca desliga a verificação de integridade.
func _testar_assinatura_diferente_entre_versoes() -> void:
	print("\n--- Teste 2: a assinatura muda entre versões ---")
	var payload_v4: Dictionary = _normalizar_v4(_fixture_v4())
	var payload_v5: Dictionary = _normalizar_v5(_fixture_v5())
	assert_false(SaveIntegrity.calcular_hmac_v5(payload_v5) == SaveIntegrity.calcular_hmac_v4(payload_v4),
		"os esquemas v4 e v5 assinam o mesmo payload de formas diferentes")

	# (a) arquivo com save_version 4 assinado com o esquema v5
	_limpar_arquivos_de_teste()
	_avisos_capturados.clear()
	var campos_v4: Dictionary = _fixture_v4()
	var assinatura_v5: String = SaveIntegrity.calcular_hmac_v5(_normalizar_v5(campos_v4))
	_escrever_save_bruto({"save_version": 4, "hmac": assinatura_v5})
	var save = _novo_save(CAMINHO_TESTE)
	save.carregar()
	assert_equal(save.ouro, 0, "um save v4 assinado com o HMAC v5 é rejeitado")
	assert_true(_avisos_capturados.size() > 0, "o jogador é avisado da rejeição do save v4 mal assinado")

	# (b) arquivo com save_version 5 assinado com o esquema v4
	_limpar_arquivos_de_teste()
	_avisos_capturados.clear()
	var campos_v5: Dictionary = _fixture_v5()
	var assinatura_v4: String = SaveIntegrity.calcular_hmac_v4(_normalizar_v4(campos_v5))
	_escrever_save_v5(campos_v5, assinatura_v4)
	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()
	assert_equal(save2.ouro, 0, "um save v5 assinado com o HMAC v4 é rejeitado")
	assert_true(_avisos_capturados.size() > 0, "o jogador é avisado da rejeição do save v5 mal assinado")
	print("Teste 2: PASSOU")

# --- Teste 3: save v4 antigo (sem "zona") migra para o v5 -------------------
# Um save v4 não tem o campo "zona": ele carrega normalmente, migra para o v5
# e a zona passa a ser DERIVADA do número do inimigo.
func _testar_migracao_v4_sem_zona() -> void:
	print("\n--- Teste 3: migração v4 -> v5 sem o campo zona ---")
	_limpar_arquivos_de_teste()
	_avisos_capturados.clear()
	var campos: Dictionary = _fixture_v4()
	_escrever_save_v4(campos)
	var em_disco: Dictionary = _ler_save_bruto()
	assert_false(em_disco.has("zona"), "o save v4 antigo não tem o campo zona")
	assert_equal(int(em_disco.get("save_version", 0)), 4, "o fixture em disco é do schema v4")

	var save = _novo_save(CAMINHO_TESTE)
	save.carregar()
	assert_equal(save.save_version, 5, "o save migrado assume a versão atual")
	assert_equal(save.inimigo_numero, 20, "o número do inimigo do save v4 sobrevive à migração")
	assert_equal(save.zona, ZoneCurves.zona_do_indice(20),
		"a zona migrada é derivada do inimigo_numero (e não o default)")
	assert_equal(_avisos_capturados.size(), 0,
		"a migração legítima não avisa o jogador (o campo zona nem existe no arquivo)")

	# Regrava em v5 e carrega de novo: o estado precisa estar estável.
	save.salvar()
	var regravado: Dictionary = _ler_save_bruto()
	assert_equal(int(regravado.get("save_version", 0)), 5, "o save migrado é regravado como v5")
	assert_equal(int(regravado.get("zona", -1)), ZoneCurves.zona_do_indice(20),
		"o save regravado carrega a zona derivada")
	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()
	assert_equal(save2.ouro, 1500, "o ouro continua intacto após regravar e recarregar")
	assert_equal(save2.zona, ZoneCurves.zona_do_indice(20), "a zona continua intacta após recarregar")
	assert_equal(_avisos_capturados.size(), 0, "o save v5 regravado é aceito sem aviso")
	print("Teste 3: PASSOU")

# --- Teste 4: zona divergente — o derivado vence ---------------------------
# O arquivo traz uma zona que NÃO corresponde ao progresso: o valor derivado
# do número do inimigo vence e o jogador é avisado (sem quebrar o load).
func _testar_zona_divergente_vence_derivada() -> void:
	print("\n--- Teste 4: zona divergente — a derivada vence ---")
	_limpar_arquivos_de_teste()
	_avisos_capturados.clear()
	var campos: Dictionary = _fixture_v5()
	campos["inimigo_numero"] = 20
	campos["zona"] = 3
	_escrever_save_v5(campos)

	var save = _novo_save(CAMINHO_TESTE)
	save.carregar()
	assert_equal(save.zona, ZoneCurves.zona_do_indice(20),
		"a zona derivada do inimigo_numero vence a zona gravada")
	assert_equal(save.inimigo_numero, 20, "o número do inimigo não foi alterado")
	assert_equal(save.ouro, 1500, "a divergência de zona não rejeita o save inteiro")
	assert_true(_avisos_capturados.size() > 0, "o jogador é avisado da divergência de zona")
	assert_true(_aviso_menciona("zona"), "o aviso fala da zona")
	print("Teste 4: PASSOU")

# --- Teste 5: zona corrompida é saneada ------------------------------------
# Uma zona negativa, enorme ou de tipo errado é saneada: o save continua
# íntegro (o HMAC foi calculado sobre o valor corrompido) e a zona final é a
# derivada do progresso.
func _testar_zona_corrompida_saneada() -> void:
	print("\n--- Teste 5: zona corrompida é saneada ---")
	var casos: Array = [
		{"rotulo": "negativa", "valor": -5},
		{"rotulo": "enorme", "valor": 999999},
		{"rotulo": "não-inteira", "valor": "lixo"}
	]
	for caso in casos:
		_limpar_arquivos_de_teste()
		_avisos_capturados.clear()
		var rotulo: String = String(caso["rotulo"])
		var campos: Dictionary = _fixture_v5()
		campos["inimigo_numero"] = 1
		campos["zona"] = caso["valor"]
		_escrever_save_v5(campos)

		var save = _novo_save(CAMINHO_TESTE)
		save.carregar()
		assert_equal(save.zona, 0, "a zona %s é saneada para a zona válida do progresso" % rotulo)
		assert_true(save.zona >= 0 and save.zona < ZoneCurves.ZONAS.size(),
			"a zona %s fica dentro da faixa do mapa" % rotulo)
		assert_equal(save.ouro, 1500, "o save com a zona %s não é rejeitado" % rotulo)
	print("Teste 5: PASSOU")

# --- Teste 6: resetar() limpa a zona ----------------------------------------
func _testar_reset_limpa_zona() -> void:
	print("\n--- Teste 6: reset limpa a zona ---")
	_limpar_arquivos_de_teste()
	var save = _novo_save(CAMINHO_TESTE)
	save.ouro = 1500
	save.inimigo_numero = 50
	save.zona = 3
	save.salvar()
	assert_true(FileAccess.file_exists(CAMINHO_TESTE), "o arquivo de save existe antes do reset")

	save.resetar()
	assert_equal(save.zona, 0, "o reset limpa a zona")
	assert_equal(save.inimigo_numero, 1, "o reset volta ao primeiro inimigo")
	assert_equal(save.ouro, 0, "o reset limpa o ouro")
	assert_false(FileAccess.file_exists(CAMINHO_TESTE), "o reset remove o arquivo de save")
	print("Teste 6: PASSOU")

# --- Teste 7: migração v4 -> v5 preserva o progresso ------------------------
# O prestígio, os dois painéis gerenciais e os três eixos de estilo (dps,
# cura e veneno) não podem se perder na migração.
func _testar_migracao_v4_preserva_progresso() -> void:
	print("\n--- Teste 7: migração v4 -> v5 preserva o progresso ---")
	_limpar_arquivos_de_teste()
	_avisos_capturados.clear()
	_escrever_save_v4(_fixture_v4())

	var save = _novo_save(CAMINHO_TESTE)
	save.carregar()
	assert_equal(save.prestigios, 1, "o contador de prestígios sobrevive à migração")
	assert_equal(save.almas_totais, 3, "as almas totais sobrevivem à migração")
	assert_equal(save.missoes.get("streak", -1), 2, "o streak do painel de missões sobrevive")
	assert_equal(save.missoes.get("missoes_concluidas", -1), 7,
		"o contador de missões concluídas sobrevive")
	assert_equal(_como_array(save.missoes.get("missoes", [])).size(), 3,
		"as 3 missões do painel sobrevivem")
	assert_equal(save.conquistas.get("nivel", -1), 2, "o nível de conquistas sobrevive")
	assert_equal(int(_como_dict(save.conquistas.get("contadores", {})).get("clique", -1)), 120,
		"os contadores de conquistas sobrevivem")
	assert_equal(_como_array(save.conquistas.get("desbloqueadas", [])).size(), 2,
		"as conquistas desbloqueadas sobrevivem")
	assert_almost_equal(save.leitura_dps, 0.42, "o eixo dps sobrevive à migração")
	assert_almost_equal(save.leitura_cura, 0.15, "o eixo cura sobrevive à migração")
	assert_almost_equal(save.leitura_veneno, 0.03, "o eixo veneno sobrevive à migração")
	assert_almost_equal(save.olho_adaptacao, 61.5, "o olho de adaptação sobrevive à migração")
	assert_equal(save.eixo_alvo, "dps", "o eixo alvo sobrevive à migração")
	assert_almost_equal(save.cooldown_troca, 12.5, "o cooldown de troca sobrevive à migração")
	assert_equal(save.nivel_cura, 2, "nivel_cura sobrevive à migração")
	assert_equal(save.nivel_veneno, 1, "nivel_veneno sobrevive à migração")
	assert_equal(_avisos_capturados.size(), 0, "a migração v4 -> v5 não avisa o jogador")

	# Round-trip v4 -> v5 -> v4: o save migrado volta ao esquema v4 (sem a
	# "zona") sem perder prestígio, painéis nem estilo.
	save.salvar()
	var regravado: Dictionary = _ler_save_bruto()
	assert_equal(int(regravado.get("save_version", 0)), 5, "o save migrado é regravado como v5")
	var de_volta_a_v4: Dictionary = regravado.duplicate(true)
	de_volta_a_v4.erase("zona")
	de_volta_a_v4["save_version"] = 4
	de_volta_a_v4["hmac"] = SaveIntegrity.calcular_hmac_v4(_normalizar_v4(de_volta_a_v4))
	_escrever_save_bruto(de_volta_a_v4)

	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()
	assert_equal(save2.prestigios, 1, "v4 -> v5 -> v4: o prestígio não se perde")
	assert_equal(save2.almas_totais, 3, "v4 -> v5 -> v4: as almas totais não se perdem")
	assert_equal(save2.missoes.get("streak", -1), 2, "v4 -> v5 -> v4: as missões não se perdem")
	assert_equal(save2.conquistas.get("nivel", -1), 2, "v4 -> v5 -> v4: as conquistas não se perdem")
	assert_almost_equal(save2.leitura_dps, 0.42, "v4 -> v5 -> v4: o eixo dps não se perde")
	assert_almost_equal(save2.leitura_cura, 0.15, "v4 -> v5 -> v4: o eixo cura não se perde")
	assert_almost_equal(save2.leitura_veneno, 0.03, "v4 -> v5 -> v4: o eixo veneno não se perde")
	assert_equal(save2.eixo_alvo, "dps", "v4 -> v5 -> v4: o eixo alvo não se perde")
	assert_equal(_avisos_capturados.size(), 0, "o round-trip v4 -> v5 -> v4 não avisa o jogador")
	print("Teste 7: PASSOU")

# --- Teste 8: a adulteração quebra o HMAC v5 -------------------------------
func _testar_adulteracao_quebra_hmac_v5() -> void:
	print("\n--- Teste 8: adulteração quebra o HMAC v5 ---")
	_limpar_arquivos_de_teste()
	_avisos_capturados.clear()
	var save = _novo_save(CAMINHO_TESTE)
	save.ouro = 1500
	save.inimigo_numero = 20
	save.zona = ZoneCurves.zona_do_indice(20)
	save.salvar()

	# Alguém edita o arquivo e aumenta o ouro — o HMAC do arquivo não muda.
	var em_disco: Dictionary = _ler_save_bruto()
	em_disco["ouro"] = 999999
	_escrever_save_bruto(em_disco)
	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()
	assert_equal(save2.ouro, 0, "o ouro adulterado não é aceito")
	assert_true(_avisos_capturados.size() > 0, "o jogador é avisado da rejeição")

	# A própria zona também é assinada: adulterá-la quebra a verificação.
	_limpar_arquivos_de_teste()
	_avisos_capturados.clear()
	var save3 = _novo_save(CAMINHO_TESTE)
	save3.inimigo_numero = 20
	save3.zona = ZoneCurves.zona_do_indice(20)
	save3.salvar()
	var em_disco2: Dictionary = _ler_save_bruto()
	em_disco2["zona"] = 3
	_escrever_save_bruto(em_disco2)
	var save4 = _novo_save(CAMINHO_TESTE)
	save4.carregar()
	assert_equal(save4.zona, 0, "a zona adulterada não é aceita: o save volta ao padrão")
	assert_equal(save4.inimigo_numero, 1, "o save adulterado volta ao inimigo padrão")
	assert_true(_avisos_capturados.size() > 0, "o jogador é avisado da rejeição da zona adulterada")
	print("Teste 8: PASSOU")

# --- Asserções --------------------------------------------------------------
# True se algum aviso capturado menciona o texto informado.
func _aviso_menciona(texto: String) -> bool:
	for aviso in _avisos_capturados:
		if aviso.to_lower().contains(texto):
			return true
	return false

func assert_equal(valor_obtido, valor_esperado, mensagem: String) -> void:
	if valor_obtido == valor_esperado:
		testes_passaram += 1
		print("  [OK] %s" % mensagem)
	else:
		testes_falharam += 1
		print("  [FALHOU] %s - Esperado: %s, Obtido: %s" % [mensagem, str(valor_esperado), str(valor_obtido)])

# A tolerância é a precisão de quantização do save (CRIT-01).
func assert_almost_equal(valor_obtido: float, valor_esperado: float, mensagem: String) -> void:
	if absf(valor_obtido - valor_esperado) <= TOLERANCIA_ROUND_TRIP:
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

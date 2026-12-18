extends SceneTree

# ==============================================================================
# TestePersistenciaV4 — suíte de testes do schema de save v4.
#
# Executar com:
#   tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --script res://scripts/test/TestePersistenciaV4.gd
#
# IMPORTANTE: arquivo de save SEPARADO ("user://save_teste_persistencia_v4.json").
# Esta suíte NÃO encosta no save real do jogador ("user://save.json").
# Estende SceneTree (e não Node) porque o script roda como MainLoop: quem
# encerra o processo é `quit(codigo)`, disponível só em SceneTree.
#
# O que o v4 acrescenta ao v3:
#   - nivel_cura e nivel_veneno (upgrades de estilo da Onda 2);
#   - almas_totais e prestigios (prestígio);
#   - missoes e conquistas (painéis gerenciais, DICIONÁRIOS).
#
# O ponto delicado do v4 são os dicionários aninhados: o JSON devolve FLOAT
# para todo número e o Dictionary do Godot não tem ordem garantida. A
# serialização canônica (SaveIntegrity.canonicalizar) resolve os dois casos —
# estes testes travam esse contrato.
# ==============================================================================

const CAMINHO_TESTE := "user://save_teste_persistencia_v4.json"

# O contrato de integridade (esquemas v1..v4, quantização, serialização
# canônica e HMAC) vive no SaveIntegrity: a suíte confere os saves com a MESMA
# implementação que o jogo usa (nenhum HMAC reimplementado dentro do teste).
const SaveIntegrity := preload("res://scripts/core/SaveIntegrity.gd")

var testes_passaram: int = 0
var testes_falharam: int = 0

# Avisos emitidos pelo sinal `aviso_save` durante o teste em andamento.
var _avisos_capturados: Array[String] = []

func _initialize() -> void:
	print("=== INICIANDO TESTES DE PERSISTÊNCIA V4 ===")
	_testar_round_trip_v4()
	_testar_canonica_estavel()
	_testar_adulteracao_aninhada()
	_testar_adulteracao_simples()
	_testar_migracao_v3_para_v4()
	_testar_payload_gigante_descartado()
	_testar_reset_limpa_campos_novos()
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

# Normaliza um save v4 como o SaveSystem o LÊ do disco: inteiros via int(),
# floats via float() (e quantizados), eixo via String() e os painéis como
# dicionário.
#
# É este dicionário que o HMAC v4 assina — o teste usa a MESMA normalização
# para provar que a serialização canônica sobrevive ao round-trip do JSON.
#
# `via_json` = false normaliza direto da memória (sem passar pelo JSON): é o
# que permite provar, separadamente, que a ordem das chaves não influence o
# hash e que o round-trip int -> float também não.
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
		"save_version": int(lidos.get("save_version", 4))
	}
	return SaveIntegrity.quantizar_bruto(normalizado)

# Normaliza um save v3 (16 campos) como o SaveSystem o lê do disco.
func _normalizar_v3(dados: Dictionary) -> Dictionary:
	var lidos: Dictionary = _round_trip_json(dados)
	return {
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
		"save_version": 3
	}

# Grava um save v3 LEGÍTIMO em disco (esquema congelado).
func _escrever_save_v3(campos: Dictionary) -> void:
	var em_disco: Dictionary = campos.duplicate(true)
	em_disco["save_version"] = 3
	em_disco["hmac"] = SaveIntegrity.calcular_hmac_v3(SaveIntegrity.quantizar_bruto(_normalizar_v3(campos)))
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

# --- Teste 1: round-trip do schema v4 ---------------------------------------
# Grava o estado completo (inclusive os dois painéis) e exige que tudo volte.
func _testar_round_trip_v4() -> void:
	print("\n--- Teste 1: round-trip do schema v4 ---")
	_limpar_arquivos_de_teste()
	_avisos_capturados.clear()
	var save = _novo_save(CAMINHO_TESTE)
	save.ouro = 1500
	save.nivel = 16
	save.nivel_cura = 2
	save.nivel_veneno = 1
	save.almas_totais = 3
	save.prestigios = 1
	save.missoes = _payload_missoes()
	save.conquistas = _payload_conquistas()
	save.salvar()

	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()
	assert_equal(save2.nivel_cura, 2, "nivel_cura sobrevive ao ciclo salvar/carregar")
	assert_equal(save2.nivel_veneno, 1, "nivel_veneno sobrevive ao ciclo salvar/carregar")
	assert_equal(save2.almas_totais, 3, "almas_totais sobrevive ao ciclo salvar/carregar")
	assert_equal(save2.prestigios, 1, "prestigios sobrevive ao ciclo salvar/carregar")
	assert_equal(save2.missoes.get("streak", -1), 2, "o streak do painel de missões sobrevive")
	assert_equal(save2.missoes.get("missoes_concluidas", -1), 7, "o contador de missões concluídas sobrevive")
	assert_equal(_como_array(save2.missoes.get("missoes", [])).size(), 3, "as 3 missões do painel sobrevivem")
	assert_equal(save2.conquistas.get("nivel", -1), 2, "o nível de conquistas sobrevive")
	assert_equal(int(_como_dict(save2.conquistas.get("contadores", {})).get("clique", -1)), 120,
		"os contadores de conquistas sobrevivem")
	assert_equal(_como_array(save2.conquistas.get("desbloqueadas", [])).size(), 2,
		"as conquistas desbloqueadas sobrevivem")
	assert_equal(save2.ouro, 1500, "o ouro não foi perdido no caminho v4")
	assert_equal(_avisos_capturados.size(), 0, "o save v4 legítimo não gera nenhum aviso")
	var em_disco: Dictionary = _ler_save_bruto()
	assert_equal(int(em_disco.get("save_version", -1)), SaveIntegrity.VERSAO_ATUAL,
		"o arquivo gravado usa o schema vivo (v5)")
	assert_equal(int(em_disco.get("almas_totais", -1)), 3, "almas_totais está gravado no arquivo")
	print("Teste 1: PASSOU")

# --- Teste 2: a serialização canônica é estável -----------------------------
# O HMAC v4 assina os dois painéis em forma canônica. Quatro propriedades:
#   a) a ordem de inserção das chaves NÃO muda o hash;
#   b) o round-trip do JSON (int -> float) NÃO muda o hash;
#   c) mudar um valor DENTRO do painel muda o hash (a detecção de adulteração
#      alcança as estruturas aninhadas);
#   d) a ordem dos itens do ARRAY do painel é informação (3 slots) e é preservada.
func _testar_canonica_estavel() -> void:
	print("\n--- Teste 2: serialização canônica estável ---")
	var base: Dictionary = {
		"ouro": 1500, "nivel": 16, "ouro_por_segundo": 5.5, "timestamp_saida": 1700000000,
		"dano_clique": 8.25, "nivel_ops": 3, "nivel_dano": 2, "nivel_auto": 4,
		"leitura_dps": 0.42, "leitura_cura": 0.15, "leitura_veneno": 0.03,
		"olho_adaptacao": 61.5, "eixo_alvo": "dps", "cooldown_troca": 12.5,
		"inimigo_numero": 7, "nivel_cura": 2, "nivel_veneno": 1,
		"almas_totais": 3, "prestigios": 1,
		"missoes": _payload_missoes(), "conquistas": _payload_conquistas(),
		"save_version": 4
	}
	var hmac_base: String = SaveIntegrity.calcular_hmac_v4(_normalizar_v4(base, false))

	# (a) mesma conteúdo, chaves inseridas em outra ordem
	var reordenado: Dictionary = {}
	var chaves: Array = base.keys()
	chaves.reverse()
	for chave in chaves:
		reordenado[chave] = base[chave]
	assert_equal(SaveIntegrity.calcular_hmac_v4(_normalizar_v4(reordenado, false)), hmac_base,
		"a ordem de inserção das chaves não altera o HMAC v4")

	# (b) o mesmo payload depois do round-trip do JSON (int -> float)
	var apos_json: Dictionary = _normalizar_v4(_round_trip_json(base), true)
	assert_equal(SaveIntegrity.calcular_hmac_v4(apos_json), hmac_base,
		"o round-trip do JSON (int -> float) não altera o HMAC v4")

	# (c) um valor alterado dentro do painel muda o hash
	var adulterado: Dictionary = base.duplicate(true)
	adulterado["missoes"]["streak"] = 99
	assert_false(SaveIntegrity.calcular_hmac_v4(_normalizar_v4(adulterado, false)) == hmac_base,
		"alterar o streak dentro do painel altera o HMAC v4")
	var adulterado2: Dictionary = base.duplicate(true)
	adulterado2["conquistas"]["contadores"]["clique"] = 121
	assert_false(SaveIntegrity.calcular_hmac_v4(_normalizar_v4(adulterado2, false)) == hmac_base,
		"alterar um contador dentro das conquistas altera o HMAC v4")

	# (d) a ordem dos itens do ARRAY do painel é informação e é preservada
	var painel_trocado: Dictionary = base.duplicate(true)
	painel_trocado["missoes"]["missoes"].reverse()
	assert_false(SaveIntegrity.calcular_hmac_v4(_normalizar_v4(painel_trocado, false)) == hmac_base,
		"a ordem das missões do painel é preservada no HMAC v4")
	print("Teste 2: PASSOU")

# --- Teste 3: adulteração dentro do painel é rejeitada -----------------------
func _testar_adulteracao_aninhada() -> void:
	print("\n--- Teste 3: adulteração aninhada rejeitada ---")
	_limpar_arquivos_de_teste()
	_avisos_capturados.clear()
	var save = _novo_save(CAMINHO_TESTE)
	save.ouro = 1500
	save.missoes = _payload_missoes()
	save.conquistas = _payload_conquistas()
	save.salvar()

	# Alguém edita o arquivo e aumenta o streak — o HMAC do arquivo não muda.
	var em_disco: Dictionary = _ler_save_bruto()
	em_disco["missoes"]["streak"] = 99
	_escrever_save_bruto(em_disco)

	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()
	assert_equal(save2.ouro, 0, "o save adulterado é rejeitado: o ouro volta ao padrão")
	assert_equal(save2.missoes.get("streak", -1), -1, "o painel adulterado é descartado")
	assert_true(_avisos_capturados.size() > 0, "o jogador é avisado de que o save foi reiniciado")
	print("Teste 3: PASSOU")

# --- Teste 4: adulteração de um campo simples é rejeitada --------------------
func _testar_adulteracao_simples() -> void:
	print("\n--- Teste 4: adulteração de campo simples rejeitada ---")
	_limpar_arquivos_de_teste()
	_avisos_capturados.clear()
	var save = _novo_save(CAMINHO_TESTE)
	save.almas_totais = 3
	save.prestigios = 1
	save.salvar()

	var em_disco: Dictionary = _ler_save_bruto()
	em_disco["almas_totais"] = 999999
	_escrever_save_bruto(em_disco)

	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()
	assert_equal(save2.almas_totais, 0, "as almas adulteradas não são aceitas")
	assert_equal(save2.prestigios, 0, "o contador de prestígios adulterado não é aceito")
	assert_true(_avisos_capturados.size() > 0, "o jogador é avisado de que o save foi reiniciado")
	print("Teste 4: PASSOU")

# --- Teste 5: migração v3 -> v4 ---------------------------------------------
# Um save v3 legítimo carrega, ganha os campos novos com default seguro e é
# regravado como v4 (com HMAC v4 válido) — o próximo carregamento é estável.
func _testar_migracao_v3_para_v4() -> void:
	print("\n--- Teste 5: migração v3 -> v4 ---")
	_limpar_arquivos_de_teste()
	_avisos_capturados.clear()
	_escrever_save_v3({
		"ouro": 1500, "nivel": 16, "ouro_por_segundo": 5.5, "timestamp_saida": 1700000000,
		"dano_clique": 8.25, "nivel_ops": 3, "nivel_dano": 2, "nivel_auto": 4,
		"leitura_dps": 0.42, "leitura_cura": 0.15, "leitura_veneno": 0.03,
		"olho_adaptacao": 61.5, "eixo_alvo": "dps", "cooldown_troca": 12.5,
		"inimigo_numero": 7
	})

	var save = _novo_save(CAMINHO_TESTE)
	save.carregar()
	assert_equal(save.ouro, 1500, "o ouro do save v3 sobrevive à migração")
	assert_equal(save.nivel, 16, "o nível do save v3 sobrevive à migração")
	assert_equal(save.inimigo_numero, 7, "o número do inimigo do save v3 sobrevive à migração")
	assert_equal(save.nivel_cura, 0, "nivel_cura entra com default seguro na migração")
	assert_equal(save.nivel_veneno, 0, "nivel_veneno entra com default seguro na migração")
	assert_equal(save.almas_totais, 0, "almas_totais entra com default seguro na migração")
	assert_equal(save.prestigios, 0, "prestigios entra com default seguro na migração")
	assert_equal(save.missoes.size(), 0, "o painel de missões entra vazio na migração")
	assert_equal(save.conquistas.size(), 0, "o painel de conquistas entra vazio na migração")
	assert_equal(_avisos_capturados.size(), 0, "a migração legítima não avisa o jogador")

	# Regrava em v4 e carrega de novo: o estado precisa estar estável.
	save.salvar()
	var em_disco: Dictionary = _ler_save_bruto()
	assert_equal(int(em_disco.get("save_version", -1)), SaveIntegrity.VERSAO_ATUAL,
		"o save migrado é regravado no schema vivo (v5)")
	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()
	assert_equal(save2.ouro, 1500, "o ouro continua intacto após regravar e recarregar")
	assert_equal(save2.inimigo_numero, 7, "o número do inimigo continua intacto")
	assert_equal(_avisos_capturados.size(), 0, "o save v4 regravado é aceito sem aviso")
	print("Teste 5: PASSOU")

# --- Teste 6: payload gerencial gigante é descartado ------------------------
# Um painel enorme (mas corretamente assinado) é truncado pelo limite de
# tamanho — o HMAC já provou o conteúdo, o limite protege a memória.
func _testar_payload_gigante_descartado() -> void:
	print("\n--- Teste 6: payload gigante descartado ---")
	_limpar_arquivos_de_teste()
	_avisos_capturados.clear()
	var painel: Dictionary = {"versao": 1, "missoes": [], "blobs": []}
	for i in range(200):
		painel["blobs"].append("x".repeat(100) + str(i))
	var save = _novo_save(CAMINHO_TESTE)
	save.missoes = painel
	save.salvar()

	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()
	assert_equal(save2.missoes.size(), 0, "o payload gigante do painel é descartado")
	assert_true(_avisos_capturados.size() > 0, "o jogador é avisado de que o painel foi reiniciado")
	print("Teste 6: PASSOU")

# --- Teste 7: resetar() limpa os campos novos -------------------------------
func _testar_reset_limpa_campos_novos() -> void:
	print("\n--- Teste 7: reset limpa os campos novos ---")
	_limpar_arquivos_de_teste()
	var save = _novo_save(CAMINHO_TESTE)
	save.ouro = 1500
	save.nivel_cura = 2
	save.nivel_veneno = 1
	save.almas_totais = 3
	save.prestigios = 1
	save.missoes = _payload_missoes()
	save.conquistas = _payload_conquistas()
	save.resetar()
	assert_equal(save.ouro, 0, "o reset limpa o ouro")
	assert_equal(save.nivel_cura, 0, "o reset limpa nivel_cura")
	assert_equal(save.nivel_veneno, 0, "o reset limpa nivel_veneno")
	assert_equal(save.almas_totais, 0, "o reset limpa almas_totais")
	assert_equal(save.prestigios, 0, "o reset limpa prestigios")
	assert_equal(save.missoes.size(), 0, "o reset limpa o painel de missões")
	assert_equal(save.conquistas.size(), 0, "o reset limpa o painel de conquistas")
	print("Teste 7: PASSOU")

# --- Asserções --------------------------------------------------------------
func assert_equal(valor_obtido, valor_esperado, mensagem: String) -> void:
	if valor_obtido == valor_esperado:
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

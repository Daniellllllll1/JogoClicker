extends SceneTree

# ==============================================================================
# TestePersistenciaV3 — suíte de testes do schema de save v3 (16 campos).
#
# Executar com:
#   tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . --script res://scripts/test/TestePersistenciaV3.gd
#
# IMPORTANTE: arquivo de save SEPARADO ("user://save_teste_persistencia_v3.json").
# Esta suíte NÃO encosta no save real do jogador ("user://save.json").
# Estende SceneTree (e não Node) porque o script roda como MainLoop: quem
# encerra o processo é `quit(codigo)`, disponível só em SceneTree.
# ==============================================================================

const CAMINHO_TESTE := "user://save_teste_persistencia_v3.json"

# O contrato de integridade (esquemas v1/v2/v3, quantização e HMAC) vive no
# SaveIntegrity: a suíte confere os saves legados com a MESMA implementação
# que o jogo usa (nenhum HMAC reimplementado dentro do teste).
const SaveIntegrity := preload("res://scripts/core/SaveIntegrity.gd")

# Semente fixa: o property test precisa ser REPRODUZÍVEL.
const SEMENTE_AMOSTRAS := 20261217

# Número de amostras do property test de round-trip.
const NUMERO_AMOSTRAS := 300

# Tolerância do round-trip: a precisão de quantização do save (CRIT-01).
const TOLERANCIA_ROUND_TRIP := 0.000001

# Tolerância padrão dos asserts de float (a mesma da suíte TestePersistencia).
const TOLERANCIA_PADRAO := 0.001

# Faixas REAIS em que o jogo produz cada float persistido.
const FAIXA_OPS := Vector2(1.0, 1_000_000.0)
const FAIXA_DANO := Vector2(1.0, 1_000_000.0)
const FAIXA_LEITURA := Vector2(0.0, 1.0)
const FAIXA_OLHO := Vector2(0.0, 100.0)
const FAIXA_COOLDOWN := Vector2(0.0, 600.0)

# Campos float do save v3 e a faixa em que o jogo os produz.
const CAMPOS_FLOAT_TESTE := [
	{"campo": "ouro_por_segundo", "faixa": FAIXA_OPS},
	{"campo": "dano_clique", "faixa": FAIXA_DANO},
	{"campo": "leitura_dps", "faixa": FAIXA_LEITURA},
	{"campo": "leitura_cura", "faixa": FAIXA_LEITURA},
	{"campo": "leitura_veneno", "faixa": FAIXA_LEITURA},
	{"campo": "olho_adaptacao", "faixa": FAIXA_OLHO},
	{"campo": "cooldown_troca", "faixa": FAIXA_COOLDOWN}
]

# Campos INTEIROS do esquema v2. O JSON não distingue int de float: o parser do
# Godot devolve FLOAT para todo número, e o SaveSystem normaliza os inteiros
# com int() antes de conferir o HMAC (ver _ler_bruto_int).
const CAMPOS_INT_V2 := ["ouro", "nivel", "nivel_ops", "nivel_dano", "nivel_auto", "timestamp_saida", "save_version"]

# Valores do fixture v2, campo a campo (é o que a migração tem de preservar).
const ESPERADOS_V2 := {
	"ouro": 1500, "nivel": 16, "nivel_ops": 3, "nivel_dano": 2, "nivel_auto": 4,
	"timestamp_saida": 1700000000, "eixo_alvo": "dps",
	"ouro_por_segundo": 5.5, "dano_clique": 8.25, "leitura_dps": 0.42,
	"leitura_cura": 0.15, "leitura_veneno": 0.03, "olho_adaptacao": 61.5,
	"cooldown_troca": 12.5
}

var testes_passaram: int = 0
var testes_falharam: int = 0

# Avisos emitidos pelo sinal `aviso_save` durante o teste em andamento.
var _avisos_capturados: Array[String] = []

func _initialize() -> void:
	print("=== INICIANDO TESTES DE PERSISTÊNCIA V3 ===")
	_testar_round_trip_floats()
	_testar_migracao_v2_para_v3()
	_testar_resgate_backup_sem_arquivo_principal()
	_testar_inimigo_numero_persistido()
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
	var conteudo = arquivo.get_as_text()
	arquivo.close()
	var dados = JSON.parse_string(conteudo)
	return dados if dados is Dictionary else {}

# Lê o conteúdo bruto (texto) de um arquivo qualquer de user://.
func _ler_texto(caminho: String) -> String:
	var arquivo = FileAccess.open(caminho, FileAccess.READ)
	if arquivo == null:
		return ""
	var conteudo = arquivo.get_as_text()
	arquivo.close()
	return conteudo

# Remove um arquivo de user://, ignorando a ausência dele.
func _remover_arquivo(caminho: String) -> void:
	var dir = DirAccess.open("user://")
	if dir and FileAccess.file_exists(caminho):
		dir.remove(caminho)

# Recebe os avisos do sinal `aviso_save` do SaveSystem.
func _registrar_aviso(mensagem: String) -> void:
	_avisos_capturados.append(mensagem)

# Round-trip de JSON: o HMAC v2 é assinado sobre os valores EXATAMENTE como o
# SaveSystem os lê do arquivo gravado.
func _round_trip_json(dados: Dictionary) -> Dictionary:
	var relido = JSON.parse_string(JSON.stringify(dados))
	var saida: Dictionary = {}
	for chave in relido:
		saida[chave] = relido[chave]
	return saida

# Normaliza os valores de um save v2 como o SaveSystem os LÊ do disco: floats
# como float, inteiros com int() e nivel_auto ausente com o default seguro 0
# (o mesmo default do _ler_bruto do SaveSystem).
func _valores_assinados_v2(dados: Dictionary) -> Dictionary:
	var assinado: Dictionary = dados.duplicate(true)
	assinado.erase("hmac")
	for chave in SaveIntegrity.CAMPOS_FLOAT:
		if assinado.has(chave):
			assinado[chave] = float(assinado[chave])
	for chave in CAMPOS_INT_V2:
		if assinado.has(chave):
			assinado[chave] = int(assinado[chave])
	if not assinado.has("nivel_auto"):
		assinado["nivel_auto"] = 0
	return assinado

# Grava um save v2 LEGÍTIMO em disco. O esquema v2 está CONGELADO: 15 campos,
# floats CRUS (sem quantizar) e a chave da semente v2. O HMAC é calculado com
# SaveIntegrity.calcular_hmac_v2 — a mesma função que o jogo usa para verificar
# saves v2 durante a migração.
func _escrever_save_v2(campos: Dictionary) -> void:
	var lidos: Dictionary = _round_trip_json(campos)
	var em_disco: Dictionary = campos.duplicate(true)
	for chave in SaveIntegrity.CAMPOS_FLOAT:
		if em_disco.has(chave):
			em_disco[chave] = lidos[chave]
	em_disco["hmac"] = SaveIntegrity.calcular_hmac_v2(_valores_assinados_v2(lidos))
	_escrever_save_bruto(em_disco)

# --- Teste 1: round-trip de floats (property test — CRIT-01) ----------------
# Gera valores float pseudoaleatórios dentro das faixas REAIS do jogo, grava,
# recarrega e exige que o valor lido seja o valor gravado.
#
# CRIT-01: antes da quantização, o round-trip do JSON devolvia um double
# vizinho em ~0,8% dos valores do range real — o HMAC do save legítimo deixava
# de conferir e o progresso do jogador era reiniciado sem culpa. A tolerância
# de 1e-6 é a própria precisão de quantização (PRECISAO_SAVE).
func _testar_round_trip_floats() -> void:
	print("\n--- Teste 1: round-trip de floats (property test, %d amostras) ---" % NUMERO_AMOSTRAS)
	_limpar_arquivos_de_teste()
	_avisos_capturados.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEMENTE_AMOSTRAS
	var save = _novo_save(CAMINHO_TESTE)
	var leitor = _novo_save(CAMINHO_TESTE)
	leitor.aviso_save.connect(_registrar_aviso)
	# Campos não-float fixos e NÃO triviais: se o save fosse rejeitado e
	# reiniciado no padrão, estes valores mudariam e a queda seria detectada.
	save.ouro = 0
	save.nivel = 1
	save.nivel_ops = 3
	save.nivel_dano = 2
	save.nivel_auto = 1
	save.eixo_alvo = ""
	save.timestamp_saida = 0
	# Pior desvio por campo e a primeira amostra que estourou a tolerância.
	var pior_desvio: Dictionary = {}
	var primeira_amostra: Dictionary = {}
	var detalhe: Dictionary = {}
	for definicao in CAMPOS_FLOAT_TESTE:
		var campo: String = definicao["campo"]
		pior_desvio[campo] = 0.0
		primeira_amostra[campo] = -1
		detalhe[campo] = ""
	var amostras_executadas: int = 0
	for amostra in range(NUMERO_AMOSTRAS):
		var gravados: Dictionary = {}
		for definicao in CAMPOS_FLOAT_TESTE:
			var campo: String = definicao["campo"]
			var faixa: Vector2 = definicao["faixa"]
			var valor: float = rng.randf_range(faixa.x, faixa.y)
			gravados[campo] = valor
			save.set(campo, valor)
		save.salvar()
		leitor.carregar()
		amostras_executadas += 1
		for definicao in CAMPOS_FLOAT_TESTE:
			var campo: String = definicao["campo"]
			var lido: float = float(leitor.get(campo))
			var desvio: float = absf(lido - float(gravados[campo]))
			if desvio > float(pior_desvio[campo]):
				pior_desvio[campo] = desvio
			if desvio > TOLERANCIA_ROUND_TRIP and int(primeira_amostra[campo]) < 0:
				primeira_amostra[campo] = amostra
				detalhe[campo] = "amostra %d: gravado %s, lido %s" % [amostra, str(gravados[campo]), str(lido)]
	assert_equal(amostras_executadas, NUMERO_AMOSTRAS, "todas as amostras do property test foram executadas")
	for definicao in CAMPOS_FLOAT_TESTE:
		var campo: String = definicao["campo"]
		var falhou: bool = int(primeira_amostra[campo]) >= 0
		var mensagem: String = "round-trip de %s: pior desvio %s em %d amostras (tolerância %s)" % [
			campo, str(pior_desvio[campo]), NUMERO_AMOSTRAS, str(TOLERANCIA_ROUND_TRIP)]
		if falhou:
			mensagem += " — FALHOU na %s" % detalhe[campo]
		assert_true(not falhou, mensagem)
	# Os campos inteiros também têm de sobreviver ao ciclo.
	assert_equal(leitor.nivel_ops, 3, "nivel_ops preservado no round-trip")
	assert_equal(leitor.nivel_dano, 2, "nivel_dano preservado no round-trip")
	assert_equal(leitor.nivel_auto, 1, "nivel_auto preservado no round-trip")
	# O sinal de aviso é o alarme do CRIT-01: um save legítimo NÃO pode ser
	# rejeitado por falha de integridade ao ser relido.
	var avisos: String = ", ".join(PackedStringArray(_avisos_capturados))
	assert_equal(_avisos_capturados.size(), 0, "nenhum save do round-trip foi rejeitado (CRIT-01) %s" % avisos)
	print("Teste 1: PASSOU")

# --- Teste 2: migração de save v2 para v3 -----------------------------------
# Um save v2 legítimo tem de carregar sem perder nada: o progresso antigo é
# preservado, os campos que só existem a partir do v3 entram com o default
# seguro e o save regravado passa a ser v3.
func _testar_migracao_v2_para_v3() -> void:
	print("\n--- Teste 2: migração de save v2 para v3 ---")
	_limpar_arquivos_de_teste()
	_avisos_capturados.clear()
	# Save v2 COMPLETO: os 15 campos do esquema v2 — sem o inimigo_numero, que
	# só existe a partir do v3.
	var campos_v2: Dictionary = ESPERADOS_V2.duplicate(true)
	campos_v2["save_version"] = 2
	_escrever_save_v2(campos_v2)
	# O fixture tem de ser um save v2 AUTÊNTICO: o HMAC v2 recalculado sobre os
	# valores lidos do disco precisa bater com o HMAC gravado (esquema v2
	# congelado, floats crus).
	var em_disco: Dictionary = _ler_save_bruto()
	var hmac_em_disco: String = String(em_disco.get("hmac", ""))
	var hmac_recalculado: String = SaveIntegrity.calcular_hmac_v2(_valores_assinados_v2(em_disco))
	assert_equal(hmac_recalculado, hmac_em_disco, "fixture v2 em disco tem HMAC v2 legítimo (floats crus)")
	assert_false(em_disco.has("inimigo_numero"), "fixture v2 não tem o campo inimigo_numero")
	assert_equal(int(em_disco.get("save_version", 0)), 2, "fixture v2 gravado com save_version 2")
	var save = _novo_save(CAMINHO_TESTE)
	save.aviso_save.connect(_registrar_aviso)
	save.carregar()
	# Progresso preservado pela migração (campos inteiros, float e texto).
	for campo in ESPERADOS_V2:
		var esperado = ESPERADOS_V2[campo]
		var obtido = save.get(campo)
		if typeof(esperado) == TYPE_FLOAT:
			assert_almost_equal(float(obtido), float(esperado), "v2: %s preservado na migração" % campo, TOLERANCIA_ROUND_TRIP)
		else:
			assert_equal(obtido, esperado, "v2: %s preservado na migração" % campo)
	# Campo que só existe no v3 entra com o default seguro.
	assert_equal(save.inimigo_numero, 1, "v2: inimigo_numero ausente assume 1")
	assert_equal(save.save_version, SaveIntegrity.VERSAO_ATUAL, "v2: save_version migrada para a atual")
	assert_equal(_avisos_capturados.size(), 0, "v2: migração sem aviso de ajuste de valor")
	# O save regravado é do esquema v3 e continua carregando.
	save.salvar()
	var regravado: Dictionary = _ler_save_bruto()
	assert_equal(int(regravado.get("save_version", 0)), SaveIntegrity.VERSAO_ATUAL,
		"v2: save regravado é o esquema vivo")
	assert_equal(int(regravado.get("inimigo_numero", -1)), 1, "v2: save regravado carrega o inimigo_numero")
	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()
	assert_equal(save2.ouro, 1500, "v2: save migrado sobrevive ao ciclo salvar/carregar")
	assert_equal(save2.inimigo_numero, 1, "v2: inimigo_numero preservado no save regravado")
	assert_almost_equal(save2.ouro_por_segundo, 5.5, "v2: ouro_por_segundo preservado no save regravado", TOLERANCIA_ROUND_TRIP)
	# Save v2 SEM o campo nivel_auto: o campo ausente entra com o default
	# seguro 0 — o mesmo caminho de default do inimigo_numero.
	var campos_v2_sem_auto: Dictionary = campos_v2.duplicate(true)
	campos_v2_sem_auto.erase("nivel_auto")
	_escrever_save_v2(campos_v2_sem_auto)
	var save3 = _novo_save(CAMINHO_TESTE)
	save3.carregar()
	assert_equal(save3.nivel_auto, 0, "v2: nivel_auto ausente assume 0")
	assert_equal(save3.ouro, 1500, "v2: ouro preservado no save sem nivel_auto")
	print("Teste 2: PASSOU")

# --- Teste 3: resgate pelo backup com o arquivo principal AUSENTE ------------
# A queda de energia entre os dois renomeios da gravação deixa o save principal
# ausente — mas o backup íntegro tem de salvar o progresso E voltar para o
# caminho principal.
func _testar_resgate_backup_sem_arquivo_principal() -> void:
	print("\n--- Teste 3: resgate pelo backup com o arquivo principal AUSENTE ---")
	_limpar_arquivos_de_teste()
	_avisos_capturados.clear()
	var save = _novo_save(CAMINHO_TESTE)
	save.ouro = 1111
	save.nivel = 7
	save.salvar()
	save.ouro = 2222
	save.nivel = 9
	save.salvar()
	assert_true(FileAccess.file_exists(CAMINHO_TESTE + ".bak"), "backup existe após a segunda gravação")
	# Conteúdo do backup antes do resgate (o byte a byte é conferido depois).
	var texto_backup: String = _ler_texto(CAMINHO_TESTE + ".bak")
	# Simula a queda de energia entre os dois renomeios: o save principal não
	# existe, mas o .bak está íntegro.
	_remover_arquivo(CAMINHO_TESTE)
	assert_false(FileAccess.file_exists(CAMINHO_TESTE), "arquivo principal removido antes do resgate")
	var save2 = _novo_save(CAMINHO_TESTE)
	save2.aviso_save.connect(_registrar_aviso)
	save2.carregar()
	assert_equal(save2.ouro, 1111, "arquivo principal ausente: progresso restaurado do backup")
	assert_equal(save2.nivel, 7, "arquivo principal ausente: nível restaurado do backup")
	assert_true(FileAccess.file_exists(CAMINHO_TESTE), "backup promovido de volta para o caminho principal")
	assert_equal(_ler_texto(CAMINHO_TESTE), texto_backup, "o arquivo principal é o backup promovido, byte a byte")
	assert_equal(_avisos_capturados.size(), 0, "resgate pelo backup não emite aviso de adulteração")
	# O backup promovido precisa continuar íntegro para o próximo ciclo.
	var save3 = _novo_save(CAMINHO_TESTE)
	save3.carregar()
	assert_equal(save3.ouro, 1111, "save restaurado continua íntegro")
	print("Teste 3: PASSOU")

# --- Teste 4: persistência do inimigo_numero (HIGH-03) ----------------------
# O número do inimigo é persistido para que as curvas exponenciais continuem
# acumulando entre sessões. (O default 1 de um save v2 sem o campo já é
# coberto pelo Teste 2.)
func _testar_inimigo_numero_persistido() -> void:
	print("\n--- Teste 4: inimigo_numero persistido ---")
	_limpar_arquivos_de_teste()
	var save = _novo_save(CAMINHO_TESTE)
	save.inimigo_numero = 7
	save.salvar()
	var save2 = _novo_save(CAMINHO_TESTE)
	save2.carregar()
	assert_equal(save2.inimigo_numero, 7, "inimigo_numero 7 sobrevive ao ciclo salvar/carregar")
	var em_disco: Dictionary = _ler_save_bruto()
	assert_equal(int(em_disco.get("inimigo_numero", -1)), 7, "inimigo_numero 7 está gravado no arquivo")
	print("Teste 4: PASSOU")

# --- Asserções --------------------------------------------------------------
func assert_equal(valor_obtido, valor_esperado, mensagem: String) -> void:
	if valor_obtido == valor_esperado:
		testes_passaram += 1
		print("  [OK] %s" % mensagem)
	else:
		testes_falharam += 1
		print("  [FALHOU] %s - Esperado: %s, Obtido: %s" % [mensagem, str(valor_esperado), str(valor_obtido)])

# A tolerância é um parâmetro opcional: o padrão é o mesmo da suíte
# TestePersistencia (0.001) e o round-trip usa a precisão de quantização (1e-6).
func assert_almost_equal(valor_obtido: float, valor_esperado: float, mensagem: String, tolerancia: float = TOLERANCIA_PADRAO) -> void:
	if absf(valor_obtido - valor_esperado) <= tolerancia:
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

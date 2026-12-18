extends SceneTree

# ==============================================================================
# TestePersistenciaSaida — integração do caminho de fechamento do jogo.
#
# Executar com:
#   tools/godot/Godot_v4.8-stable_win64_console.exe --headless --script res://scripts/test/TestePersistenciaSaida.gd
#
# Este teste sobe a cena principal de verdade (Main.tscn), joga uma partida
# simulada, dispara a gravação de saída e confere que o estado chegou ao disco.
#
# A cena Main encerra o jogo pela notificação NOTIFICATION_WM_CLOSE_REQUEST,
# que chama get_tree().quit() — o que mataria o processo de teste antes das
# asserções. Por isso o teste chama `Main._salvar_estado()` (o método extraído
# que a notificação invoca) e verifica o arquivo resultante. O wrapper de três
# linhas da notificação é o que está coberto indiretamente.
#
# IMPORTANTE: o autoload SaveSystem é redirecionado para um arquivo SEPARADO
# ("user://save_teste_saida.json"). O save real do jogador não é tocado.
# ==============================================================================

const CAMINHO_TESTE := "user://save_teste_saida.json"
const QUANTIDADE_FRAMES_ESPERA := 5

var _fase: int = 0
var _frames: int = 0
var _main: Node = null
var _save_autoload: Node = null
var testes_passaram: int = 0
var testes_falharam: int = 0

func _initialize() -> void:
	print("=== INICIANDO TESTE DE PERSISTÊNCIA NA SAÍDA ===")

func _process(_delta: float) -> bool:
	_frames += 1

	if _fase == 0:
		# Espera o primeiro frame para garantir que os autoloads já estão na
		# árvore — no _initialize() eles podem ainda não ter sido adicionados.
		if _frames < 2:
			return false
		if not _preparar():
			quit(1)
			return true
		_fase = 1
		return false

	if _fase == 1:
		# Deixa a cena principal rodar alguns frames (_ready, sinais, _process).
		if _frames < QUANTIDADE_FRAMES_ESPERA:
			return false
		_verificar()
		_limpar()
		quit(1 if testes_falharam > 0 else 0)
		return true

	return false

# Prepara o ambiente: redireciona o save e sobe a cena principal.
func _preparar() -> bool:
	_save_autoload = root.get_node_or_null("SaveSystem")
	if _save_autoload == null:
		print("  [FALHOU] autoload SaveSystem não encontrado na árvore")
		return false

	_save_autoload.caminho_save = CAMINHO_TESTE
	_save_autoload.resetar()

	var cena = load("res://scenes/Main.tscn")
	if cena == null:
		print("  [FALHOU] não foi possível carregar scenes/Main.tscn")
		return false

	_main = cena.instantiate()
	root.add_child(_main)
	return true

# Joga a partida simulada, dispara a gravação e confere o disco.
func _verificar() -> void:
	var economia = root.get_node_or_null("EconomyManager")
	if economia == null:
		print("  [FALHOU] autoload EconomyManager não encontrado na árvore")
		testes_falharam += 1
		return

	# Estado não-trivial: ouro ganho + um upgrade comprado (que muda o nível
	# e o dano por clique — é o que precisa sobreviver ao fechamento).
	economia.ganhar_ouro(1234)
	economia.comprar_upgrade_dano()
	economia.comprar_upgrade_ops()

	# Dispara a gravação de saída.
	_main._salvar_estado()

	assert_true(FileAccess.file_exists(CAMINHO_TESTE), "save gravado em disco na saída")
	assert_false(FileAccess.file_exists(CAMINHO_TESTE + ".tmp"), "sem temporário remanescente após a gravação")

	# Recarrega do disco e confere que o estado sobreviveu.
	var save2 = load("res://scripts/autoload/SaveSystem.gd").new()
	save2.caminho_save = CAMINHO_TESTE
	save2.carregar()

	# Os dois upgrades descontam ouro do saldo (15 + 10), então o valor
	# persistido é 1234 - 25 = 1209.
	assert_true(save2.ouro >= 1200, "ouro persistido na saída (obtido: %d)" % save2.ouro)
	assert_equal(save2.nivel_dano, 1, "upgrade de dano persistido na saída")
	assert_equal(save2.nivel_ops, 1, "upgrade de ouro/segundo persistido na saída")
	assert_true(save2.dano_clique > 1.0, "dano por clique do upgrade persistido (%.2f)" % save2.dano_clique)
	assert_true(save2.ouro_por_segundo > 1.0, "ouro por segundo do upgrade persistido (%.2f)" % save2.ouro_por_segundo)
	assert_equal(save2.save_version, load("res://scripts/core/SaveIntegrity.gd").VERSAO_ATUAL,
		"save gravado no schema atual")
	assert_true(save2.timestamp_saida > 0, "timestamp de saída gravado")

	print("\n=== RESULTADO FINAL ===")
	print("Testes passaram: %d" % testes_passaram)
	print("Testes falharam: %d" % testes_falharam)

# Remove os arquivos de teste e devolve o autoload ao caminho padrão.
func _limpar() -> void:
	var dir = DirAccess.open("user://")
	if dir != null:
		for caminho in [CAMINHO_TESTE, CAMINHO_TESTE + ".tmp", CAMINHO_TESTE + ".bak"]:
			if FileAccess.file_exists(caminho):
				dir.remove(caminho)
	if _save_autoload != null:
		_save_autoload.caminho_save = "user://save.json"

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

func assert_true(condicao: bool, mensagem: String) -> void:
	if condicao:
		testes_passaram += 1
		print("  [OK] %s" % mensagem)
	else:
		testes_falharam += 1
		print("  [FALHOU] %s" % mensagem)

func assert_false(condicao: bool, mensagem: String) -> void:
	if not condicao:
		testes_passaram += 1
		print("  [OK] %s" % mensagem)
	else:
		testes_falharam += 1
		print("  [FALHOU] %s - Condição verdadeira (esperava falso)" % mensagem)

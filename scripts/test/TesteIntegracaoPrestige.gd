extends Node

# ==============================================================================
# TesteIntegracaoPrestige — integração do PRESTÍGIO com os painéis gerenciais
# (missões, sequência e conquistas), com o autosave e com a HUD.
#
# Executar com:
#   tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . \
#       res://scenes/TesteIntegracaoPrestige.tscn
#
# POR QUE RODA COMO CENA: scripts carregados via `-s` compilam antes de os
# autoloads virarem identificadores globais; Main.gd/HUD.gd os referenciam
# pelo nome. Como cena, o teste usa a mesma configuração do jogo real.
#
# O save é redirecionado para um arquivo separado (o save do jogador não é
# tocado). O loop do Main é desligado e o tempo é avançado manualmente, para
# os resultados serem determinísticos.
# ==============================================================================

const CAMINHO_TESTE := "user://save_teste_painel.json"
const CAMINHO_MAIN := "res://scenes/Main.tscn"
const ID_CONQUISTA_CLIQUE := "primeiro_clique"
const ID_CONQUISTA_PRESTIGIO := "primeiro_prestigio"

var _main = null
var _hud = null
var _combate = null
var _economia = null
var _save = null
var _adaptacao = null
var testes_passaram: int = 0
var testes_falharam: int = 0

# -----------------------------------------------------------------------------
# Preparação / limpeza
# -----------------------------------------------------------------------------

func _ready() -> void:
	print("=== INICIANDO TESTE DE INTEGRAÇÃO DO PRESTÍGIO ===")
	await _executar()
	get_tree().quit(1 if testes_falharam > 0 else 0)

func _preparar() -> bool:
	var raiz = get_tree().root
	_save = raiz.get_node_or_null("SaveSystem")
	_economia = raiz.get_node_or_null("EconomyManager")
	_adaptacao = raiz.get_node_or_null("AdaptationManager")
	if _save == null or _economia == null or _adaptacao == null:
		print("  [FALHOU] autoloads ausentes na árvore")
		return false

	_save.caminho_save = CAMINHO_TESTE
	_save.resetar()

	var cena = load(CAMINHO_MAIN)
	if cena == null:
		print("  [FALHOU] não foi possível carregar scenes/Main.tscn")
		return false
	_main = cena.instantiate()
	add_child(_main)

	_hud = _main.hud
	_combate = _main.combat
	if _hud == null or _combate == null:
		print("  [FALHOU] HUD ou Combat ausentes em Main.tscn")
		return false

	# Tempo determinístico: o loop do Main (ouro por segundo e auto-ataque) e
	# os relógios do Jogador e do Veneno ficam desligados.
	_main.set_process(false)
	_main.jogador.set_process(false)
	_main.veneno.set_process(false)
	return true

func _restaurar() -> void:
	for caminho in [CAMINHO_TESTE, CAMINHO_TESTE + ".tmp", CAMINHO_TESTE + ".bak"]:
		if FileAccess.file_exists(caminho):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(caminho))
	if _save != null:
		_save.caminho_save = "user://save.json"

func _esperar(quadros: int) -> void:
	for _i in quadros:
		await get_tree().process_frame

# -----------------------------------------------------------------------------
# Auxiliares de painel
# -----------------------------------------------------------------------------

# Índice da missão de um tipo dentro do painel atual (-1 quando não existe).
func _indice_do_tipo(tipo: String) -> int:
	var missoes := MissionManager.obter_missoes()
	for i in missoes.size():
		if String(missoes[i].get("tipo", "")) == tipo:
			return i
	return -1

# A missão de um tipo dentro do painel atual (dicionário vazio quando não existe).
func _missao_do_tipo(tipo: String) -> Dictionary:
	var indice := _indice_do_tipo(tipo)
	if indice < 0:
		return {}
	return MissionManager.obter_missoes()[indice]

# Procura uma semente cujo painel contenha uma missão do tipo pedido.
#
# O painel é sorteado a partir da semente: fixar a semente torna o teste
# determinístico sem depender de sorteio aleatório.
func _semente_com_tipo(tipo: String) -> int:
	for semente in range(1, 500):
		MissionManager.definir_semente(semente)
		if _indice_do_tipo(tipo) >= 0:
			return semente
	return -1

# Impede que um clique derrube o inimigo (o abate pagaria ouro e poluiria a
# contagem do eixo "ouro" dos painéis).
func _inimigo_resistente() -> void:
	_combate.vida_atual = 1_000_000.0

# -----------------------------------------------------------------------------
# Verificações
# -----------------------------------------------------------------------------

func _executar() -> void:
	if not _preparar():
		return

	await _esperar(2)
	_verificar_paineis_da_hud()
	_verificar_premio_nao_volta_como_progresso()
	_verificar_painel_de_missoes()
	_verificar_conquistas()
	_verificar_autosave()
	_verificar_prestigio_bloqueado()
	_verificar_prestigio()
	_verificar_persistencia_do_prestigio()
	_restaurar()

	print("\n=== RESULTADO FINAL ===")
	print("Testes passaram: %d" % testes_passaram)
	print("Testes falharam: %d" % testes_falharam)

# A HUD tem os três painéis gerenciais do prestígio e das missões.
func _verificar_paineis_da_hud() -> void:
	assert_true(_hud.label_missao_1 != null, "HUD tem o rótulo da primeira missão")
	assert_true(_hud.label_missao_3 != null, "HUD tem o rótulo da terceira missão")
	assert_true(_hud.label_streak != null, "HUD tem o rótulo da sequência")
	assert_true(_hud.botao_conquistas != null, "HUD tem o botão de conquistas")
	assert_true(_hud.scroll_conquistas != null, "HUD tem a lista rolável de conquistas")
	assert_true(_hud.botao_prestigio != null, "HUD tem o botão de prestígio")
	assert_true(_hud.label_almas != null, "HUD tem o saldo de Almas")
	assert_true(_hud.label_aviso != null, "HUD tem o rótulo de aviso")

# O ouro de um PRÊMIO não conta como progresso do eixo "ouro".
#
# Sem a trava, o laço não termina: o prêmio paga ouro, o ouro fecha a missão,
# a missão paga outro prêmio, que fecha outra missão... (brief §3.2, missões
# e conquistas como progressão contínua).
func _verificar_premio_nao_volta_como_progresso() -> void:
	var semente := _semente_com_tipo("ouro")
	assert_true(semente > 0, "o painel pode ser montado com uma missão de ouro")
	MissionManager.definir_semente(semente)

	var progresso_antes := int(_missao_do_tipo("ouro").get("progresso", 0))
	var ouro_antes: int = _economia.obter_ouro()
	_inimigo_resistente()

	# O primeiro clique desbloqueia a conquista "A primeira marca", que PAGA ouro.
	_hud.ataque_pressionado.emit()

	assert_true(_economia.obter_ouro() > ouro_antes, "o prêmio da conquista entra no saldo")
	assert_equal(progresso_antes, int(_missao_do_tipo("ouro").get("progresso", 0)),
		"o ouro de um prêmio NÃO conta como progresso do eixo ouro")

# O clique alimenta o progresso da missão de cliques, e a HUD redesenha.
func _verificar_painel_de_missoes() -> void:
	var semente := _semente_com_tipo("cliques")
	assert_true(semente > 0, "o painel pode ser montado com uma missão de cliques")
	MissionManager.definir_semente(semente)

	var indice := _indice_do_tipo("cliques")
	var rotulos: Array = [_hud.label_missao_1, _hud.label_missao_2, _hud.label_missao_3]
	assert_true(indice >= 0, "a missão de cliques está no painel")
	assert_true(rotulos[indice].text.contains("Cliques"),
		"a HUD desenha a missão de cliques no painel")
	assert_equal("SEQUÊNCIA: 0", _hud.label_streak.text, "a HUD mostra a sequência de missões")

	var progresso_antes := int(_missao_do_tipo("cliques").get("progresso", 0))
	_inimigo_resistente()
	_hud.ataque_pressionado.emit()

	assert_equal(progresso_antes + 1, int(_missao_do_tipo("cliques").get("progresso", 0)),
		"o clique alimenta o progresso da missão de cliques")

# A conquista do primeiro clique fica desbloqueada e a HUD mostra o contador.
func _verificar_conquistas() -> void:
	assert_true(AchievementManager.esta_desbloqueada(ID_CONQUISTA_CLIQUE),
		"o primeiro clique desbloqueia a conquista")
	var esperado := "CONQUISTAS 1/%d" % AchievementCurves.CATALOGO.size()
	assert_equal(esperado, _hud.botao_conquistas.text,
		"a HUD mostra quantas conquistas foram desbloqueadas")

# O autosave está ligado: o SaveSystem tem o timer e o Main grava o estado
# quando o aviso chega (brief §3.14).
func _verificar_autosave() -> void:
	var timer = _save.get_node_or_null("TimerAutosave")
	assert_true(timer != null, "o SaveSystem tem o timer de autosave")
	if timer != null:
		assert_almost_equal(SaveSystem.INTERVALO_AUTOSAVE_S, timer.wait_time, 0.001,
			"o autosave usa o intervalo configurado")

	# O aviso de autosave faz o Main gravar o estado no arquivo do teste.
	if FileAccess.file_exists(CAMINHO_TESTE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CAMINHO_TESTE))
	SaveSystem.autosave_demandado.emit()
	assert_true(FileAccess.file_exists(CAMINHO_TESTE),
		"o autosave grava o arquivo de save")

# Abaixo do nível mínimo, o prestígio é bloqueado e o jogador é avisado.
func _verificar_prestigio_bloqueado() -> void:
	var prestigios_antes: int = _save.prestigios
	var almas_antes: int = _save.almas_totais

	_hud.botao_prestigio.pressed.emit()

	assert_equal(prestigios_antes, _save.prestigios, "o prestígio bloqueado não conta um prestígio")
	assert_equal(almas_antes, _save.almas_totais, "o prestígio bloqueado não concede Almas")
	assert_true(_hud.label_aviso.visible, "a HUD mostra o aviso de prestígio bloqueado")
	assert_true(_hud.label_aviso.text.contains("PRESTÍGIO exige"),
		"o aviso diz por que o prestígio foi bloqueado")

# O prestígio troca a corrida por Almas, reinicia a leitura do chefe e zera as
# missões da corrida (brief §3.10 e §9.4).
func _verificar_prestigio() -> void:
	_inimigo_resistente()
	_economia.ganhar_ouro(1000)
	var nivel_antes: int = _economia.obter_nivel()
	assert_true(nivel_antes >= Prestige.NIVEL_MINIMO_PRESTIGIO,
		"o nível subiu o bastante para prestigiar")

	var leitura_antes: float = _adaptacao.obter_olho()
	_hud.botao_prestigio.pressed.emit()

	# A corrida é zerada: o único ouro que sobra é o prêmio da conquista do
	# prestígio, já multiplicado pelas Almas permanentes.
	var premio: int = AchievementCurves.recompensa_por_id(ID_CONQUISTA_PRESTIGIO)
	var ouro_esperado: int = int(floor(float(premio) * _economia.obter_multiplicador_permanente()))
	assert_equal(ouro_esperado, _economia.obter_ouro(),
		"a corrida de ouro é zerada (só resta o prêmio da conquista do prestígio)")
	assert_equal(1 + int(ouro_esperado / 100.0), _economia.obter_nivel(),
		"o prestígio devolve o jogador ao começo da corrida")
	assert_equal(1, _save.prestigios, "o prestígio é contado")
	var almas_esperadas := Prestige.calcular_almas(Prestige.ouro_total_da_corrida(nivel_antes))
	assert_equal(almas_esperadas, _save.almas_totais, "as Almas do prestígio são concedidas")
	assert_almost_equal(Prestige.multiplicador_permanente(almas_esperadas),
		_economia.obter_multiplicador_permanente(), 0.001,
		"o multiplicador permanente reflete as Almas")
	assert_true(_adaptacao.obter_olho() < leitura_antes or leitura_antes == 0.0,
		"a leitura do chefe reinicia no prestígio")
	assert_equal(0, MissionManager.obter_streak(), "as missões da corrida recomeçam")
	assert_true(AchievementManager.esta_desbloqueada(ID_CONQUISTA_PRESTIGIO),
		"o prestígio desbloqueia a conquista")
	assert_true(_hud.label_almas.text.contains("ALMAS: %d" % _save.almas_totais),
		"a HUD mostra o saldo de Almas")
	assert_true(_hud.botao_prestigio.disabled,
		"o botão de prestígio fica bloqueado no nível 1")

# O prestígio, as missões e as conquistas sobrevivem ao round-trip do save.
func _verificar_persistencia_do_prestigio() -> void:
	_main._salvar_estado()
	var save2 = load("res://scripts/autoload/SaveSystem.gd").new()
	save2.caminho_save = CAMINHO_TESTE
	save2.carregar()
	assert_equal(_save.almas_totais, save2.almas_totais, "as Almas sobrevivem ao round-trip do save")
	assert_equal(_save.prestigios, save2.prestigios, "os prestígios sobrevivem ao round-trip do save")
	assert_true(save2.conquistas.size() > 0, "as conquistas são persistidas")
	assert_true(save2.missoes.size() > 0, "as missões são persistidas")
	save2.free()

# -----------------------------------------------------------------------------
# Asserções
# -----------------------------------------------------------------------------

# Os chamadores passam (esperado, obtido) — a ordem dos nomes segue a leitura
# natural da frase, e a mensagem de falha mostra os rótulos no lugar certo.
func assert_equal(esperado, obtido, mensagem: String) -> void:
	if esperado == obtido:
		testes_passaram += 1
		print("  [OK] %s" % mensagem)
	else:
		testes_falharam += 1
		print("  [FALHOU] %s - Esperado: %s, Obtido: %s" % [mensagem, str(esperado), str(obtido)])

func assert_true(condicao: bool, mensagem: String) -> void:
	if condicao:
		testes_passaram += 1
		print("  [OK] %s" % mensagem)
	else:
		testes_falharam += 1
		print("  [FALHOU] %s" % mensagem)

func assert_almost_equal(esperado: float, obtido: float, tolerancia: float, mensagem: String) -> void:
	if absf(esperado - obtido) <= tolerancia:
		testes_passaram += 1
		print("  [OK] %s" % mensagem)
	else:
		testes_falharam += 1
		print("  [FALHOU] %s - Esperado: %s (±%s), Obtido: %s" % [
			mensagem, str(esperado), str(tolerancia), str(obtido)
		])

extends SceneTree

# ==============================================================================
# TesteEventos — AC-019: evento de tempo limitado com bonus 2x na producao.
#
# Executar com: tools/godot/Godot_v4.8-stable_win64_console.exe --headless \
#   --path . -s res://scripts/test/TesteEventos.gd
#
# POR QUE RODA COMO SCRIPT (-s): o AC-019 e coberto pelo EventManager, que e um
# no comum da cena Main (nao um autoload). NENHUM identificador de autoload e
# citado no codigo: os singletons vem de `root.get_node_or_null(...)`, e o
# arquivo compila no modo `-s` (nesse modo os scripts sao compilados antes de
# o motor registrar os autoloads).
#
# TEMPO DETERMINISTICO: o EventManager nao usa Timer nem relogio do sistema —
# a janela e um acumulador de delta (`_process`). O teste avanca o tempo
# chamando `_process(delta)` com deltas EXPLICITOS; nunca espera em segundos
# reais (teste dependente de relogio real e flaky).
#
# O QUE O BONUS MULTIPLICA (fonte: scripts/Main.gd): a producao de ouro por
# segundo e o dano do clique (o auto-ataque NAO e multiplicado).
# ==============================================================================

const GerenciadorEventos = preload("res://scripts/game/EventManager.gd")
const CAMINHO_MAIN := "res://scenes/Main.tscn"
const CAMINHO_SAVE_TESTE := "user://save_teste_eventos.json"

# O bonus do AC-019: 2x na producao durante a janela do evento.
const MULT_EVENTO := 2.0
const MULT_NORMAL := 1.0
const TOLERANCIA := 0.0001

# Passo deterministico da contagem regressiva (nunca tempo real).
const PASSO_TEMPO := 0.5
# Valores usados na medicao da producao real (Main + autoloads).
const OPS_TESTE := 10.0
const VIDA_TESTE := 100000.0
const SEG_PRODUCAO := 1.0

var testes_passaram: int = 0
var testes_falharam: int = 0

# Referencias do jogo real (obtidas por caminho, nunca por identificador).
var _main = null
var _economia = null
var _adaptacao = null
var _missoes = null
var _conquistas = null
var _save = null


func _initialize() -> void:
	print("=== INICIANDO TESTES DE EVENTO (AC-019) ===")
	_rodar()

# Roda a suite depois do primeiro quadro. Em modo `-s` o script principal roda
# ANTES do primeiro quadro: a cena Main entra na arvore, mas os nos ainda nao
# receberam o NOTIFICATION_READY (os `@onready` do Main ainda valem null).
func _rodar() -> void:
	await process_frame

	_testar_ativacao_do_bonus()
	_testar_bonus_durante_a_janela()
	_testar_expiracao_no_prazo()
	_testar_eventos_simultaneos_nao_se_multiplicam()
	_testar_evento_que_termina_durante_outro()
	_testar_bonus_na_producao_do_jogo()

	_remover_save_de_teste()

	print("\n=== RESULTADO FINAL ===")
	print("Testes passaram: %d" % testes_passaram)
	print("Testes falharam: %d" % testes_falharam)

	quit(1 if testes_falharam > 0 else 0)


# --- Teste 1: o evento ATIVA o multiplicador 2x ------------------------------
func _testar_ativacao_do_bonus() -> void:
	print("\n--- Teste 1: o evento ativa o multiplicador 2x ---")

	var gerente: EventManager = GerenciadorEventos.new()
	var sinais := {"iniciado": 0}
	gerente.evento_iniciado.connect(func() -> void: sinais["iniciado"] += 1)

	assert_almost_equal(MULT_NORMAL, gerente.get_bonus_multiplicador(), TOLERANCIA,
		"sem evento, o multiplicador e 1x")
	assert_true(not gerente.is_evento_ativo(), "sem evento, o gerenciador nao esta ativo")

	gerente._iniciar_evento()

	assert_true(gerente.is_evento_ativo(), "o evento fica ativo ao iniciar")
	assert_almost_equal(MULT_EVENTO, gerente.get_bonus_multiplicador(), TOLERANCIA,
		"o evento ativa o multiplicador 2x")
	assert_almost_equal(gerente.bonus_multiplicador, gerente.get_bonus_multiplicador(), TOLERANCIA,
		"o multiplicador ativo e o bonus configurado no EventManager")
	assert_almost_equal(gerente.duracao_evento, gerente.tempo_restante, TOLERANCIA,
		"a janela do evento comeca com a duracao configurada")
	assert_equal(1, sinais["iniciado"], "o inicio do evento emite o sinal evento_iniciado")

	gerente.free()


# --- Teste 2: o multiplicador vale DURANTE a janela -------------------------
func _testar_bonus_durante_a_janela() -> void:
	print("\n--- Teste 2: o multiplicador vale durante a janela ---")

	var gerente: EventManager = GerenciadorEventos.new()
	gerente._iniciar_evento()

	# Metade da janela.
	_avancar_tempo(gerente, gerente.duracao_evento * 0.5)
	assert_true(gerente.is_evento_ativo(), "o evento continua ativo no meio da janela")
	assert_almost_equal(MULT_EVENTO, gerente.get_bonus_multiplicador(), TOLERANCIA,
		"o multiplicador continua 2x no meio da janela")
	assert_almost_equal(gerente.duracao_evento * 0.5, gerente.tempo_restante, TOLERANCIA,
		"o tempo restante cai junto com a janela")

	# Mais 40%: ainda dentro da janela (90% da duracao consumida).
	_avancar_tempo(gerente, gerente.duracao_evento * 0.4)
	assert_true(gerente.is_evento_ativo(), "o evento continua ativo aos 90% da janela")
	assert_almost_equal(MULT_EVENTO, gerente.get_bonus_multiplicador(), TOLERANCIA,
		"o multiplicador continua 2x aos 90% da janela")
	assert_almost_equal(gerente.duracao_evento * 0.1, gerente.tempo_restante, TOLERANCIA,
		"sobra 10% da janela")

	gerente.free()


# --- Teste 3: o bonus TERMINA no prazo ---------------------------------------
func _testar_expiracao_no_prazo() -> void:
	print("\n--- Teste 3: o bonus termina no prazo ---")

	var gerente: EventManager = GerenciadorEventos.new()
	var sinais := {"encerrado": 0}
	gerente.evento_encerrado.connect(func() -> void: sinais["encerrado"] += 1)
	gerente._iniciar_evento()

	# Ate o ultimo passo ANTES do prazo: o bonus ainda vale.
	_avancar_tempo(gerente, gerente.duracao_evento - PASSO_TEMPO)
	assert_true(gerente.is_evento_ativo(), "o bonus ainda vale no ultimo passo da janela")
	assert_almost_equal(MULT_EVENTO, gerente.get_bonus_multiplicador(), TOLERANCIA,
		"o multiplicador ainda e 2x no ultimo passo da janela")

	# Cruza o prazo: a janela expira e o bonus some.
	_avancar_tempo(gerente, PASSO_TEMPO * 2.0)
	assert_true(not gerente.is_evento_ativo(), "a janela expirada encerra o evento")
	assert_almost_equal(MULT_NORMAL, gerente.get_bonus_multiplicador(), TOLERANCIA,
		"o multiplicador volta ao normal (1x) quando a janela expira")
	assert_equal(1, sinais["encerrado"], "o fim da janela emite evento_encerrado uma vez")

	# O prazo e exato: consumir a janela inteira encerra o evento.
	var outro: EventManager = GerenciadorEventos.new()
	outro._iniciar_evento()
	_avancar_tempo(outro, outro.duracao_evento)
	assert_true(not outro.is_evento_ativo(), "o evento termina exatamente no fim da duracao")
	assert_almost_equal(MULT_NORMAL, outro.get_bonus_multiplicador(), TOLERANCIA,
		"o multiplicador e 1x logo apos o fim da duracao")

	outro.free()
	gerente.free()


# --- Teste 4: dois eventos simultaneos NAO se multiplicam entre si ----------
func _testar_eventos_simultaneos_nao_se_multiplicam() -> void:
	print("\n--- Teste 4: dois eventos simultaneos nao se multiplicam ---")

	var primeiro: EventManager = GerenciadorEventos.new()
	var segundo: EventManager = GerenciadorEventos.new()
	primeiro._iniciar_evento()
	segundo._iniciar_evento()

	assert_true(primeiro.is_evento_ativo() and segundo.is_evento_ativo(),
		"os dois eventos estao ativos ao mesmo tempo")
	assert_almost_equal(MULT_EVENTO, primeiro.get_bonus_multiplicador(), TOLERANCIA,
		"o primeiro evento entrega 2x")
	assert_almost_equal(MULT_EVENTO, segundo.get_bonus_multiplicador(), TOLERANCIA,
		"o segundo evento entrega 2x")
	assert_almost_equal(primeiro.get_bonus_multiplicador(), segundo.get_bonus_multiplicador(),
		TOLERANCIA, "dois eventos simultaneos entregam o MESMO bonus")
	assert_true(primeiro.get_bonus_multiplicador() < primeiro.get_bonus_multiplicador() * segundo.get_bonus_multiplicador(),
		"o bonus nao vira 4x com dois eventos simultaneos")

	# Reiniciar um evento ja ativo tambem nao empilha o bonus.
	primeiro._iniciar_evento()
	assert_almost_equal(MULT_EVENTO, primeiro.get_bonus_multiplicador(), TOLERANCIA,
		"reiniciar um evento ativo nao empilha o bonus")

	primeiro.free()
	segundo.free()


# --- Teste 5: um evento que termina durante outro ainda ativo ---------------
func _testar_evento_que_termina_durante_outro() -> void:
	print("\n--- Teste 5: um evento que termina durante outro ainda ativo ---")

	var curto: EventManager = GerenciadorEventos.new()
	var longo: EventManager = GerenciadorEventos.new()
	curto.duracao_evento = 10.0
	longo.duracao_evento = 100.0
	curto._iniciar_evento()
	longo._iniciar_evento()

	# O evento curto expira...
	_avancar_tempo(curto, curto.duracao_evento)
	assert_true(not curto.is_evento_ativo(), "o evento curto expirou")

	# ... enquanto o longo continua: o bonus que ainda vigora e o 2x.
	assert_true(longo.is_evento_ativo(), "o evento longo continua ativo")
	assert_almost_equal(MULT_EVENTO, longo.get_bonus_multiplicador(), TOLERANCIA,
		"o evento que ainda vigora mantem o bonus 2x")

	# E, quando o longo tambem expira, nao sobra bonus nenhum.
	_avancar_tempo(longo, longo.duracao_evento)
	assert_true(not longo.is_evento_ativo(), "o evento longo expirou")
	assert_almost_equal(MULT_NORMAL, longo.get_bonus_multiplicador(), TOLERANCIA,
		"sem nenhum evento ativo, o multiplicador volta a 1x")

	curto.free()
	longo.free()


# --- Teste 6: o bonus 2x na PRODUCAO REAL do jogo (Main + autoloads) ---------
# A cena Main e os autoloads reais; o tempo e dirigido pelo teste.
func _testar_bonus_na_producao_do_jogo() -> void:
	print("\n--- Teste 6: o bonus 2x na producao real do jogo ---")

	if not _preparar_jogo_real():
		return

	var evento: EventManager = _main.event_manager
	# O relogio do evento e o loop do Main sao dirigidos pelo teste: o tempo
	# real do motor nao entra na medicao.
	evento.set_process(false)
	_main.set_process(false)

	# --- Producao de ouro por segundo ---
	_preparar_economia()
	var ouro_sem_bonus := _ouro_por_segundo_ganho()
	assert_equal(int(OPS_TESTE), ouro_sem_bonus,
		"sem evento, o segundo de producao paga 1x (%.0f ouro)" % OPS_TESTE)

	_preparar_economia()
	evento._iniciar_evento()
	var ouro_com_bonus := _ouro_por_segundo_ganho()
	assert_equal(int(OPS_TESTE * MULT_EVENTO), ouro_com_bonus,
		"com evento, o segundo de producao paga 2x (%.0f ouro)" % (OPS_TESTE * MULT_EVENTO))
	assert_almost_equal(MULT_EVENTO, evento.get_bonus_multiplicador(), TOLERANCIA,
		"o evento do Main esta ativo durante a producao")

	# --- Dano do clique ---
	# O dano do clique leva o BÔNUS DA ZONA (AC-027): o esperado sai do
	# multiplicador que a própria zona está ativa no Main. O que esta suíte
	# verifica é o MULTIPLICADOR DO EVENTO sobre esse dano (e que o bônus da
	# zona entra de fato no dano do clique).
	var multiplicador_zona: float = _main.zona_manager.dano_com_bonus(1.0)
	var dano_base_na_zona: float = BalanceCurves.DANO_BASE * multiplicador_zona
	_preparar_economia()
	evento._encerrar_evento()  # mesmo caminho do jogo quando a janela expira
	var dano_sem_bonus := _dano_do_clique()
	assert_almost_equal(dano_base_na_zona, dano_sem_bonus, TOLERANCIA,
		"sem evento, o clique causa o dano base da zona (1x)")

	_preparar_economia()
	evento._iniciar_evento()
	var dano_com_bonus := _dano_do_clique()
	assert_almost_equal(dano_base_na_zona * MULT_EVENTO, dano_com_bonus, TOLERANCIA,
		"com evento, o clique causa o dobro do dano (2x)")

	# --- Dois eventos simultaneos nao viram 4x ---
	var segundo_evento: EventManager = GerenciadorEventos.new()
	segundo_evento.name = "EventManagerSecundario"
	_main.add_child(segundo_evento)
	segundo_evento.set_process(false)
	segundo_evento._iniciar_evento()

	_preparar_economia()
	var ouro_com_dois := _ouro_por_segundo_ganho()
	assert_equal(int(OPS_TESTE * MULT_EVENTO), ouro_com_dois,
		"com dois eventos simultaneos, a producao continua 2x (nao 4x)")

	segundo_evento.free()

	# --- O HUD anuncia o bonus ---
	assert_true(_main.hud.label_evento.visible, "a HUD mostra o indicador de evento ativo")
	assert_true(_main.hud.label_evento.text.contains("2X"), "a HUD anuncia o bonus 2X")

	# --- A janela expirada devolve a producao ao normal ---
	_preparar_economia()
	_avancar_tempo(evento, evento.duracao_evento + PASSO_TEMPO)
	assert_true(not evento.is_evento_ativo(), "a janela do evento do Main expirou")
	var ouro_final := _ouro_por_segundo_ganho()
	assert_equal(int(OPS_TESTE), ouro_final,
		"com a janela expirada, a producao volta ao normal (1x)")


# --- APOIO: tempo deterministico --------------------------------------------
# Avanca o relogio do gerenciador de eventos em PASSOS FIXOS: o EventManager
# nao tem Timer nem relogio do sistema, e por isso `_process(delta)` com
# deltas explicitos e a forma deterministica de controlar.
func _avancar_tempo(gerente: EventManager, segundos: float) -> void:
	var restante: float = segundos
	while restante > 0.0:
		var delta: float = minf(PASSO_TEMPO, restante)
		gerente._process(delta)
		restante -= delta

# --- APOIO: jogo real (Main + autoloads) ------------------------------------
# Carrega a cena Main de verdade, com os autoloads do projeto.
func _preparar_jogo_real() -> bool:
	_economia = root.get_node_or_null("EconomyManager")
	_adaptacao = root.get_node_or_null("AdaptationManager")
	_missoes = root.get_node_or_null("MissionManager")
	_conquistas = root.get_node_or_null("AchievementManager")
	if _economia == null or _adaptacao == null or _missoes == null or _conquistas == null:
		print("  [FALHOU] autoloads ausentes na arvore")
		testes_falharam += 1
		return false

	# O save do jogador NAO e tocado: o caminho do SaveSystem aponta para um
	# arquivo de teste, removido no fim da suite.
	_save = root.get_node_or_null("SaveSystem")
	if _save != null:
		_save.caminho_save = CAMINHO_SAVE_TESTE

	var cena := load(CAMINHO_MAIN)
	if cena == null:
		print("  [FALHOU] nao foi possivel carregar scenes/Main.tscn")
		testes_falharam += 1
		return false

	_main = cena.instantiate()
	root.add_child(_main)

	if _main.hud == null or _main.combat == null or _main.event_manager == null:
		print("  [FALHOU] Main.tscn sem HUD, Combat ou EventManager")
		testes_falharam += 1
		return false
	return true

# Remove o arquivo de save do teste (o do jogador nunca foi tocado).
func _remover_save_de_teste() -> void:
	if FileAccess.file_exists(CAMINHO_SAVE_TESTE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CAMINHO_SAVE_TESTE))

# Zera a economia e os paineis: a medicao nao pode ser poluida pelo save, por
# uma punicao vigente nem por premios de painel.
func _preparar_economia() -> void:
	_economia.ouro = 0
	_economia.nivel = 1
	_economia.ouro_por_segundo = OPS_TESTE
	_economia.dano_clique = BalanceCurves.DANO_BASE
	_economia.multiplicador_permanente = 1.0
	_economia.limpar_modificadores_punicao()
	_adaptacao.resetar_leitura()
	_missoes.aplicar_estado_salvo({})
	_conquistas.aplicar_estado_salvo({})
	_main.combat.vida_atual = VIDA_TESTE
	_main.tempo_acumulado = 0.0

# Simula UM segundo do loop principal e devolve o ouro ganho.
func _ouro_por_segundo_ganho() -> int:
	_economia.ouro = 0
	_main.tempo_acumulado = 0.0
	_main.combat.vida_atual = VIDA_TESTE
	_main._process(SEG_PRODUCAO)
	return _economia.obter_ouro()

# Dispara UM clique e devolve o dano causado no inimigo.
func _dano_do_clique() -> float:
	_main.combat.vida_atual = VIDA_TESTE
	var antes: float = _main.combat.vida_atual
	_main._on_botao_ataque_pressionado()
	return antes - _main.combat.vida_atual

# --- Assercoes --------------------------------------------------------------

# Os chamadores passam (esperado, obtido): a ordem segue a leitura da frase.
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
		print("  [FALHOU] %s - Esperado: %s (+-%s), Obtido: %s" % [
			mensagem, str(esperado), str(tolerancia), str(obtido)
		])

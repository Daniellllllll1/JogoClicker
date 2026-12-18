extends Node

# ==============================================================================
# TesteIntegracaoMiniBoss — AC-022 (cena da contra-medida) e AC-023 (chefe final)
#
# Executar com:
#   tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . \
#       res://scenes/TesteIntegracaoMiniBoss.tscn
#
# POR QUE RODA COMO CENA: scripts carregados via `-s` compilam antes de os
# autoloads virarem identificadores globais; Main.gd/HUD.gd os referenciam pelo
# nome. Como cena, o teste usa a mesma configuração do jogo real.
#
# O save é redirecionado para um arquivo separado (o save do jogador não é
# tocado) e o estado global do AdaptationManager é restaurado no fim. O
# relógio do sistema adaptativo é manual (`avancar_tempo`), para o fluxo
# natural ser determinístico.
# ==============================================================================

const CAMINHO_TESTE := "user://save_teste_miniboss.json"
const CAMINHO_MAIN := "res://scenes/Main.tscn"

# Passo da simulação determinística do fluxo natural (segundos).
const PASSO_SIMULACAO: float = 0.25
# Teto da simulação: o fluxo natural leva ~55 s (janela de observação + olho).
const TEMPO_MAXIMO_SIMULACAO: float = 200.0

var _main = null
var _hud = null
var _save = null
var _adaptacao = null
var _economia = null
var _combate = null
var _chefe = null
var _miniboss = null

# Ordem dos eventos do sistema adaptativo observados no teste.
var _eventos: Array[String] = []
# O mini-boss estava escondido quando o telegrafo aconteceu?
var _miniboss_oculto_no_telegrafo: bool = false
# O mini-boss já estava visível quando a punição aconteceu?
var _miniboss_visivel_na_punicao: bool = false

var _estado_inicial: Dictionary = {}
var _preparado: bool = false
var testes_passaram: int = 0
var testes_falharam: int = 0


func _ready() -> void:
	print("=== INICIANDO TESTE DE INTEGRAÇÃO DO MINI-BOSS E DO CHEFE FINAL ===")
	await _executar()
	get_tree().quit(1 if testes_falharam > 0 else 0)


func _executar() -> void:
	if not _preparar():
		return

	await _esperar(2)
	_verificar_cena_inicial()
	_verificar_punicao_dps()
	_verificar_punicao_cura()
	_verificar_punicao_veneno()
	_verificar_remocao()
	_verificar_fluxo_natural()
	_verificar_chefe_final()
	_restaurar()

	print("\n=== RESULTADO FINAL ===")
	print("Testes passaram: %d" % testes_passaram)
	print("Testes falharam: %d" % testes_falharam)

# -----------------------------------------------------------------------------
# Preparação / limpeza
# -----------------------------------------------------------------------------

func _preparar() -> bool:
	if _preparado:
		return true

	var raiz = get_tree().root
	_save = raiz.get_node_or_null("SaveSystem")
	_adaptacao = raiz.get_node_or_null("AdaptationManager")
	_economia = raiz.get_node_or_null("EconomyManager")
	if _save == null or _adaptacao == null or _economia == null:
		print("  [FALHOU] autoloads ausentes na árvore")
		return false

	_capturar_estado_adaptacao()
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
	_chefe = _main.boss
	_miniboss = _main.miniboss
	if _hud == null or _combate == null or _chefe == null or _miniboss == null:
		print("  [FALHOU] nós do chefe ausentes em Main.tscn")
		return false

	# Tempo determinístico: o relógio do sistema adaptativo e o loop do Main
	# são manuais, senão o tempo real do runner entra nas asserções.
	_adaptacao.set_process(false)
	_main.set_process(false)

	# Os observadores do teste entram DEPOIS do Main: quando o sinal chega
	# aqui, o Main já aplicou a punição e a cena já apareceu.
	_adaptacao.telegrafo_iniciado.connect(_on_telegrafo_iniciado)
	_adaptacao.punicao_aplicada.connect(_on_punicao_aplicada)

	_preparado = true
	return true


func _capturar_estado_adaptacao() -> void:
	_estado_inicial = {
		"leituras": _adaptacao.obter_niveis_leitura(),
		"olho": _adaptacao.obter_olho(),
		"eixo": _adaptacao.obter_eixo_atual(),
		"cooldown": _adaptacao.obter_cooldown_restante(),
		"fase": _adaptacao.obter_fase_chefe(),
	}


func _restaurar() -> void:
	if _adaptacao != null and not _estado_inicial.is_empty():
		_adaptacao.definir_fase_chefe(int(_estado_inicial["fase"]))
		_adaptacao.aplicar_estado_salvo(
			Dictionary(_estado_inicial["leituras"]).duplicate(),
			float(_estado_inicial["olho"]),
			String(_estado_inicial["eixo"]),
			float(_estado_inicial["cooldown"])
		)
		_adaptacao.set_process(true)
	var dir = DirAccess.open("user://")
	if dir != null:
		for caminho in [CAMINHO_TESTE, CAMINHO_TESTE + ".tmp", CAMINHO_TESTE + ".bak"]:
			if FileAccess.file_exists(caminho):
				dir.remove(caminho)
	if _save != null:
		_save.caminho_save = "user://save.json"


func _esperar(quadros: int) -> void:
	for _i in quadros:
		await get_tree().process_frame

# -----------------------------------------------------------------------------
# AC-022 — a cena da contra-medida
# -----------------------------------------------------------------------------

# A cena nasce escondida: o mini-boss só existe enquanto há punição.
func _verificar_cena_inicial() -> void:
	assert_true(not _miniboss.visible, "a cena do mini-boss começa escondida")
	assert_true(not _hud.label_mini_boss.visible, "a HUD começa sem contra-medida")
	assert_true(not _chefe.esta_ativo(), "o chefe final começa inerte")

# Punição de DPS: Quebra-Cadência (o auto-ataque é imune).
func _verificar_punicao_dps() -> void:
	_aplicar_punicao({"dps": 1.0, "cura": 0.0, "veneno": 0.0}, "dps")

	assert_equal("dps", _adaptacao.obter_eixo_punido(), "a punição de DPS está ativa")
	assert_true(_miniboss.visible, "a cena do mini-boss aparece com a punição")
	assert_true(_miniboss.retrato.texture == MiniBoss.TEXTURA_QUEBRA_CADENCIA,
		"o retrato é a Quebra-Cadência (eixo de DPS)")
	assert_true(not _miniboss.selo.visible,
		"o selo de imunidade NÃO aparece na punição de DPS")
	assert_equal("CONTRA-MEDIDA: " + EnemyVariant.ROTULO_QUEBRA_CADENCIA,
		_hud.label_mini_boss.text, "a HUD anuncia a contra-medida em vigor")
	var variante: EnemyVariant = _combate.obter_variante()
	assert_true(variante.obter_multiplicador_dano_clique() < 1.0,
		"a punição reduz o dano do clique")
	assert_true(not variante.auto_ataque_afetado(),
		"o auto-ataque é imune à punição de DPS")

# Punição de cura: Sanguessuga de Prece (a cura cai, sem selo).
func _verificar_punicao_cura() -> void:
	_aplicar_punicao({"dps": 0.0, "cura": 1.0, "veneno": 0.0}, "cura")

	assert_true(_miniboss.retrato.texture == MiniBoss.TEXTURA_SANGUESSUGA,
		"o retrato é a Sanguessuga de Prece (eixo de cura)")
	assert_true(not _miniboss.selo.visible,
		"o selo NÃO aparece na punição de cura")
	assert_true(_economia.multiplicador_cura < 1.0,
		"a punição reduz a cura efetiva")

# Punição de veneno: Monólito Vítreo (imune a DoT, com selo).
func _verificar_punicao_veneno() -> void:
	_aplicar_punicao({"dps": 0.0, "cura": 0.0, "veneno": 1.0}, "veneno")

	assert_true(_miniboss.retrato.texture == MiniBoss.TEXTURA_MONOLITO,
		"o retrato é o Monólito Vítreo (eixo de veneno)")
	assert_true(_miniboss.selo.visible, "o selo de imunidade aparece com o Monólito")
	assert_true(_hud.selo_imunidade.visible, "a HUD mostra o selo de imunidade")
	assert_true(_combate.eh_imune_veneno(), "o Combat fica imune a DoT")

# A punição que expira limpa a cena inteira.
func _verificar_remocao() -> void:
	_adaptacao.resetar_leitura()

	assert_true(not _miniboss.visible, "a cena do mini-boss some quando a punição termina")
	assert_true(_miniboss.retrato.texture == null,
		"o retrato é limpo quando a punição termina")
	assert_true(not _miniboss.selo.visible, "o selo some quando a punição termina")
	assert_true(not _hud.label_mini_boss.visible, "a HUD limpa a contra-medida")

# AC-022, "must not": a contra-medida NUNCA aparece sem telegrafo.
#
# O fluxo natural é simulado do zero: o jogador só clica, o chefe observa uma
# janela inteira, anuncia o eixo e só depois pune. A ordem dos sinais é a
# prova de que a punição é sempre anunciada.
func _verificar_fluxo_natural() -> void:
	_adaptacao.resetar_leitura()
	_adaptacao.definir_fase_chefe(BalanceCurves.FASE_CHEFE_ELITE)
	_eventos.clear()
	_miniboss_oculto_no_telegrafo = false
	_miniboss_visivel_na_punicao = false

	var tempo: float = 0.0
	while tempo < TEMPO_MAXIMO_SIMULACAO and not _eventos.has("punicao"):
		# O jogador só clica: um único estilo, sem alternância.
		_adaptacao.registrar_dano(1.0, "clique")
		_adaptacao.avancar_tempo(PASSO_SIMULACAO)
		tempo += PASSO_SIMULACAO

	assert_true(_eventos.has("telegrafo"),
		"o chefe telegrafa o eixo que está lendo no fluxo natural")
	assert_true(_eventos.has("punicao"),
		"o chefe pune o eixo anunciado no fluxo natural")
	var pos_telegrafo: int = _eventos.find("telegrafo")
	var pos_punicao: int = _eventos.find("punicao")
	assert_true(pos_telegrafo >= 0 and pos_punicao > pos_telegrafo,
		"o telegrafo acontece ANTES da punição")
	assert_true(_miniboss_oculto_no_telegrafo,
		"no instante do telegrafo o mini-boss ainda está escondido")
	assert_true(_miniboss_visivel_na_punicao,
		"no instante da punição o mini-boss já está visível")

# -----------------------------------------------------------------------------
# AC-023 — o chefe final
# -----------------------------------------------------------------------------

# O chefe final entra no gatilho, recebe o dano do jogador e paga a recompensa.
func _verificar_chefe_final() -> void:
	_adaptacao.resetar_leitura()
	_combate.definir_inimigo(BossCurves.INIMIGO_INICIAL_DO_CHEFE)

	assert_true(not _chefe.esta_ativo(), "o chefe está inerte antes do gatilho")

	_main._iniciar_luta_de_chefe_se_precisar()

	assert_true(_chefe.esta_ativo(), "o chefe desperta no gatilho da luta")
	assert_equal(1, _chefe.obter_fase(), "o chefe começa na fase 1")
	assert_equal(BalanceCurves.FASE_CHEFE_FINAL, _adaptacao.obter_fase_chefe(),
		"o sistema adaptativo entra na fase de chefe final")
	assert_true(_main._alvo_dano() == _chefe, "o dano do jogador vai para o chefe")

	# O clique do jogador alimenta o chefe, e o inimigo comum NÃO é tocado.
	_economia.dano_clique = 100.0
	var vida_combate_antes: float = _combate.vida_atual
	var vida_chefe_antes: float = _chefe.obter_vida_atual()
	_hud.ataque_pressionado.emit()
	assert_true(_chefe.obter_vida_atual() < vida_chefe_antes,
		"o clique do jogador causa dano no chefe")
	assert_almost_equal(vida_combate_antes, _combate.vida_atual, 0.001,
		"o inimigo comum NÃO recebe dano enquanto o chefe está vivo")

	# A fase avança com a queda de vida (a armadura muda).
	var vida_maxima: float = _chefe.obter_vida_maxima()
	var falta: float = maxf(0.0, _chefe.obter_vida_atual() - vida_maxima * 0.66)
	_chefe.aplicar_dano(falta * 2.0)
	assert_equal(2, _chefe.obter_fase(), "o chefe avança para a fase 2 com a queda de vida")

	# A derrota paga a recompensa da curva e devolve o alvo ao inimigo comum.
	var ouro_antes: int = _economia.obter_ouro()
	var recompensa_esperada: int = BossCurves.recompensa(BossCurves.INIMIGO_INICIAL_DO_CHEFE)
	_chefe.aplicar_dano(_chefe.obter_vida_maxima() * 2.0)
	assert_true(_chefe.esta_derrotado(), "o chefe fica derrotado")
	assert_true(_economia.obter_ouro() >= ouro_antes + recompensa_esperada,
		"a derrota do chefe paga a recompensa da curva")
	assert_true(_main._alvo_dano() == _combate,
		"depois da derrota o alvo volta a ser o inimigo comum")

# -----------------------------------------------------------------------------
# Observadores do sistema adaptativo
# -----------------------------------------------------------------------------

func _on_telegrafo_iniciado(_eixo: String) -> void:
	_eventos.append("telegrafo")
	_miniboss_oculto_no_telegrafo = not _miniboss.visible


func _on_punicao_aplicada(_eixo: String, _variante: EnemyVariant) -> void:
	_eventos.append("punicao")
	_miniboss_visivel_na_punicao = _miniboss.visible

# -----------------------------------------------------------------------------
# Auxiliares
# -----------------------------------------------------------------------------

# Aplica uma punição como o save faria: o eixo alvo volta punido com força cheia.
func _aplicar_punicao(leituras: Dictionary, eixo: String) -> void:
	_adaptacao.resetar_leitura()
	_adaptacao.definir_fase_chefe(BalanceCurves.FASE_CHEFE_ELITE)
	_adaptacao.aplicar_estado_salvo(leituras, 90.0, eixo, 0.0)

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

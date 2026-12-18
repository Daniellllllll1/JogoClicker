extends Node

# ==============================================================================
# TesteIntegracaoOnda2 — integração Main + HUD + Jogador + Veneno + EconomyManager
# + AdaptationManager, cobrindo os ACs da Onda 2.
#
# Executar com:
#   tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . \
#       res://scenes/TesteIntegracaoOnda2.tscn
#
# POR QUE RODA COMO CENA: scripts carregados via `-s` compilam antes de os
# autoloads virarem identificadores globais; Main.gd/HUD.gd os referenciam
# pelo nome. Como cena, o teste usa a mesma configuração do jogo real.
#
# O save é redirecionado para um arquivo separado (o save do jogador não é
# tocado) e o estado global do AdaptationManager/EconomyManager é restaurado no
# fim. Jogador e Veneno têm o `_process` desligado e o tempo é avançado
# manualmente, para os resultados serem determinísticos.
# ==============================================================================

const CAMINHO_TESTE := "user://save_teste_onda2.json"
const CAMINHO_MAIN := "res://scenes/Main.tscn"

var _main = null
var _hud = null
var _save = null
var _adaptacao = null
var _economia = null
var _jogador = null
var _veneno = null
var _combate = null
var _estado_inicial: Dictionary = {}
var _preparado: bool = false
var testes_passaram: int = 0
var testes_falharam: int = 0

func _ready() -> void:
	print("=== INICIANDO TESTE DE INTEGRAÇÃO DA ONDA 2 ===")
	await _executar()
	get_tree().quit(1 if testes_falharam > 0 else 0)

func _executar() -> void:
	if not _preparar():
		return

	await _esperar(2)
	_verificar_hud()
	_verificar_clique()
	_verificar_cura()
	_verificar_cura_limites()
	_verificar_veneno()
	_verificar_veneno_nao_atravessa()
	_verificar_imunidade()
	_verificar_punicao_cura()
	_verificar_queda()
	_verificar_ataque_inimigo()
	_verificar_persistencia_estilo()
	_verificar_save_vivo()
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
	_jogador = _main.jogador
	_veneno = _main.veneno
	_combate = _main.combat
	if _hud == null or _jogador == null or _veneno == null or _combate == null:
		print("  [FALHOU] nós da Onda 2 ausentes em Main.tscn")
		return false

	# Tempo determinístico: o motor não empurra os relógios entre dois asserts.
	_jogador.set_process(false)
	_veneno.set_process(false)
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
# ACs
# -----------------------------------------------------------------------------

# HUD da Onda 2: barra de vida, botão de cura e indicador de veneno, nas cores
# do brief (§3.2): Jade Espectral para cura e Violeta Tóxico para veneno.
func _verificar_hud() -> void:
	assert_true(_hud.barra_vida != null, "HUD tem a barra de vida do jogador")
	assert_true(_hud.botao_cura != null, "HUD tem o botão de cura")
	assert_true(_hud.label_stacks_veneno != null, "HUD tem o indicador de stacks de veneno")
	assert_almost_equal(_jogador.vida_atual, _hud.barra_vida.value, 0.001,
		"a barra de vida reflete o jogador")
	assert_true(_hud.botao_cura.modulate.is_equal_approx(HUD.COR_JADE),
		"botão de cura usa Jade Espectral (#38B27B)")
	assert_true(_hud.label_stacks_veneno.modulate.is_equal_approx(HUD.COR_VIOLETA),
		"indicador de veneno usa Violeta Tóxico (#8E44AD)")

# AC-7: clique e auto-ataque continuam funcionando (dano e ouro).
func _verificar_clique() -> void:
	_combate.vida_atual = 1000.0
	var vida_antes: float = _combate.vida_atual
	_hud.ataque_pressionado.emit()
	assert_true(_combate.vida_atual < vida_antes, "o clique continua causando dano")
	assert_true(_adaptacao.nivel_de_leitura("dps") > 0.0,
		"o clique continua alimentando a leitura de dps")

	var vida_auto: float = _combate.vida_atual
	_main._processar_auto_ataque(1.0)
	assert_true(_combate.vida_atual < vida_auto, "o auto-ataque continua funcionando")

	var ouro_antes: int = _economia.obter_ouro()
	_combate.vida_atual = 1.0
	_hud.ataque_pressionado.emit()
	assert_true(_economia.obter_ouro() > ouro_antes, "derrotar o inimigo continua rendendo ouro")

# AC-3 e AC-6: a cura aumenta a vida, custa ouro e alimenta registrar_cura().
func _verificar_cura() -> void:
	_economia.ganhar_ouro(1000)
	_jogador.receber_dano(60.0)
	var vida_antes: float = _jogador.vida_atual
	var ouro_antes: int = _economia.obter_ouro()
	var leitura_antes: float = _adaptacao.nivel_de_leitura("cura")
	# A PRIMEIRA cura da partida desbloqueia a conquista "Fôlego renovado", que
	# PAGA ouro: o saldo líquido é o custo da cura menos o prêmio recebido.
	var ja_desbloqueada: bool = AchievementManager.esta_desbloqueada("primeira_cura")

	_hud.botao_cura.pressed.emit()

	var premio: int = 0
	if not ja_desbloqueada:
		premio = AchievementCurves.recompensa_por_id("primeira_cura")

	assert_true(_jogador.vida_atual > vida_antes, "curar() aumenta a vida do jogador")
	assert_equal(ouro_antes - Onda2Curves.custo_cura(0) + premio, _economia.obter_ouro(),
		"a cura desconta o custo em ouro (o prêmio da conquista entra no saldo)")
	assert_true(_adaptacao.nivel_de_leitura("cura") > leitura_antes,
		"a cura alimenta a leitura do eixo cura (registrar_cura chamado)")

	var vida_depois: float = _jogador.vida_atual
	_hud.botao_cura.pressed.emit()
	assert_almost_equal(vida_depois, _jogador.vida_atual, 0.001,
		"o cooldown bloqueia uma segunda cura imediata")

# AC-1 e AC-6: aplicar veneno dá stacks, a HUD mostra e o tick causa dano
# determinístico.
func _verificar_veneno() -> void:
	_economia.ganhar_ouro(1000)
	_main._on_compra_estilo_solicitada("veneno")
	assert_equal(1, _main._nivel_veneno, "upgrade de veneno comprado")

	_combate.vida_atual = 1000.0
	_veneno.limpar()
	var leitura_antes: float = _adaptacao.nivel_de_leitura("veneno")

	_hud.ataque_pressionado.emit()

	assert_equal(1, _veneno.obter_stacks(), "o clique aplica 1 stack de veneno")
	assert_almost_equal(leitura_antes, _adaptacao.nivel_de_leitura("veneno"), 0.0001,
		"o clique NÃO alimenta a leitura de veneno (a leitura vem do tick efetivo)")
	assert_equal("VENENO NO INIMIGO: 1", _hud.label_stacks_veneno.text,
		"a HUD mostra os stacks de veneno")

	var vida_antes: float = _combate.vida_atual
	_veneno.avancar_tempo(Onda2Curves.VENENO_INTERVALO_TICK)
	assert_almost_equal(vida_antes - _veneno.obter_dano_por_stack(), _combate.vida_atual, 0.001,
		"o tick de veneno causa dano determinístico (stacks * dano por stack)")
	assert_true(_adaptacao.nivel_de_leitura("veneno") > leitura_antes,
		"o tick de veneno alimenta a leitura do eixo veneno (dano efetivo)")

# AC-2: com o Monólito Vítreo ativo, o veneno não causa dano e a HUD mostra o
# selo de imunidade.
func _verificar_imunidade() -> void:
	_adaptacao.definir_fase_chefe(BalanceCurves.FASE_CHEFE_ELITE)
	_adaptacao.aplicar_estado_salvo({"dps": 0.0, "cura": 0.0, "veneno": 1.0}, 90.0, "veneno", 0.0)

	assert_equal("veneno", _adaptacao.obter_eixo_punido(), "a punição de veneno está ativa")
	assert_true(_combate.eh_imune_veneno(), "o Combat fica imune a DoT com o Monólito")
	assert_true(_hud.selo_imunidade.visible, "a HUD mostra o selo de imunidade")

	var leitura_antes: float = _adaptacao.nivel_de_leitura("veneno")
	_veneno.aplicar_stacks(2)
	var vida_antes: float = _combate.vida_atual
	_veneno.avancar_tempo(Onda2Curves.VENENO_INTERVALO_TICK)
	assert_almost_equal(vida_antes, _combate.vida_atual, 0.001,
		"o veneno NÃO causa dano durante a imunidade")
	assert_almost_equal(leitura_antes, _adaptacao.nivel_de_leitura("veneno"), 0.0001,
		"o tick bloqueado NÃO alimenta a leitura do eixo veneno")

	_adaptacao.resetar_leitura()
	assert_true(not _hud.selo_imunidade.visible, "o selo some quando a punição termina")

# AC-4: com a Sanguessuga de Prece ativa, a cura efetiva cai ~50% e nunca fica
# abaixo do piso de 25%.
func _verificar_punicao_cura() -> void:
	_main._cooldown_cura = 0.0
	_adaptacao.definir_fase_chefe(BalanceCurves.FASE_CHEFE_ELITE)
	_adaptacao.aplicar_estado_salvo({"dps": 0.0, "cura": 1.0, "veneno": 0.0}, 90.0, "cura", 0.0)

	assert_true(_economia.multiplicador_cura < 1.0, "a punição de cura reduz o multiplicador")

	_jogador.receber_dano(50.0)
	_economia.ganhar_ouro(1000)
	var vida_antes: float = _jogador.vida_atual
	_hud.botao_cura.pressed.emit()
	var curada: float = _jogador.vida_atual - vida_antes

	assert_almost_equal(Onda2Curves.cura_quantidade(0) * _economia.multiplicador_cura, curada, 0.001,
		"a cura efetiva leva em conta a punição")
	assert_true(curada < Onda2Curves.cura_quantidade(0), "a cura punida é menor que a base")
	assert_true(_economia.multiplicador_cura >= Onda2Curves.PISO_CURA,
		"a cura nunca fica abaixo do piso de 25%")

	_adaptacao.resetar_leitura()
	assert_almost_equal(1.0, _economia.multiplicador_cura, 0.001, "a punição é removida")

# AC-5: o jogador cai, volta sozinho e não perde ouro/upgrades/nível (sem game
# over clássico, brief §3.14).
func _verificar_queda() -> void:
	var ouro_antes: int = _economia.obter_ouro()
	var nivel_antes: int = _economia.obter_nivel()
	var upgrades_antes := [
		_economia.obter_nivel_ops(), _economia.obter_nivel_dano(), _economia.obter_nivel_auto()
	]

	_jogador.receber_dano(1_000_000.0)
	assert_true(_jogador.esta_caido(), "o jogador cai ao zerar a vida")
	assert_almost_equal(0.0, _hud.barra_vida.value, 0.001, "a barra de vida mostra zero")

	_jogador.avancar_tempo(Onda2Curves.TEMPO_RENASCIMENTO + 0.1)
	assert_true(not _jogador.esta_caido(), "o jogador volta sozinho")
	assert_almost_equal(_jogador.vida_maxima, _jogador.vida_atual, 0.001, "volta com a vida cheia")

	assert_equal(ouro_antes, _economia.obter_ouro(), "não perde ouro")
	assert_equal(nivel_antes, _economia.obter_nivel(), "não perde nível")
	assert_equal(upgrades_antes, [
		_economia.obter_nivel_ops(), _economia.obter_nivel_dano(), _economia.obter_nivel_auto()
	], "não perde upgrades")

# A cura NÃO gasta ouro quando a vida já está cheia, e o cooldown EXPIRA: a
# cura volta a ficar disponível depois de COOLDOWN_CURA segundos.
func _verificar_cura_limites() -> void:
	_main._cooldown_cura = 0.0
	_jogador.reiniciar()
	_economia.ganhar_ouro(1000)
	var ouro_antes: int = _economia.obter_ouro()

	_hud.botao_cura.pressed.emit()
	assert_equal(ouro_antes, _economia.obter_ouro(),
		"a cura com a vida cheia não gasta ouro")

	_jogador.receber_dano(30.0)
	var vida_antes: float = _jogador.vida_atual
	_hud.botao_cura.pressed.emit()
	assert_true(_jogador.vida_atual > vida_antes, "a cura aplica o efeito")
	assert_true(_main._cooldown_cura > 0.0, "a cura entra em cooldown")

	_main._processar_relogio_hud(Onda2Curves.COOLDOWN_CURA + 0.01)
	assert_almost_equal(0.0, _main._cooldown_cura, 0.001, "o cooldown da cura expira")

# O veneno NÃO atravessa para o próximo inimigo: a derrota limpa os stacks.
func _verificar_veneno_nao_atravessa() -> void:
	_veneno.limpar()
	_veneno.aplicar_stacks(3)
	assert_equal(3, _veneno.obter_stacks(), "os stacks de veneno foram empilhados")

	_combate.vida_atual = 0.1
	_hud.ataque_pressionado.emit()

	assert_equal(0, _veneno.obter_stacks(),
		"o veneno não atravessa para o próximo inimigo")

# MEDIUM-03: uma pausa longa (app suspenso, lag) NÃO vira um burst de golpes.
# O backlog do ataque do inimigo é limitado a UM intervalo: no máximo um golpe
# por quadro. O jogador caído não recebe dano.
func _verificar_ataque_inimigo() -> void:
	_jogador.reiniciar()
	var vida_maxima: float = _jogador.vida_maxima
	var dano_esperado: float = Onda2Curves.dano_inimigo(_combate.inimigo_numero)

	_main._processar_ataque_inimigo(Onda2Curves.CADENCIA_ATAQUE_INIMIGO * 10.0)
	assert_almost_equal(vida_maxima - dano_esperado, _jogador.vida_atual, 0.001,
		"um delta grande cobra exatamente UM golpe (backlog limitado)")

	_jogador.receber_dano(1_000_000.0)
	assert_true(_jogador.esta_caido(), "o jogador está caído")
	var vida_caido: float = _jogador.vida_atual
	_main._processar_ataque_inimigo(Onda2Curves.CADENCIA_ATAQUE_INIMIGO * 5.0)
	assert_almost_equal(vida_caido, _jogador.vida_atual, 0.001,
		"o jogador caído não recebe dano do inimigo")
	_jogador.avancar_tempo(Onda2Curves.TEMPO_RENASCIMENTO + 0.1)

# HIGH-01: os níveis dos upgrades de estilo (cura e veneno) são PERSISTIDOS no
# schema v4. Antes eles eram campos do Main e se perdiam a cada reinício: o
# ouro gasto no upgrade sumia sem aviso.
func _verificar_persistencia_estilo() -> void:
	_main._salvar_estado()
	var save2 = load("res://scripts/autoload/SaveSystem.gd").new()
	save2.caminho_save = CAMINHO_TESTE
	save2.carregar()
	assert_equal(save2.nivel_veneno, _main._nivel_veneno,
		"o nível de veneno sobrevive ao round-trip do save")
	assert_equal(save2.nivel_cura, _main._nivel_cura,
		"o nível de cura sobrevive ao round-trip do save")
	save2.free()

	# O Main aplica os níveis salvos no Jogador e no Veneno.
	_save.nivel_cura = 2
	_save.nivel_veneno = 3
	_main._aplicar_niveis_de_estilo()
	assert_almost_equal(Onda2Curves.vida_maxima_jogador(2), _jogador.vida_maxima, 0.001,
		"o nível de cura salvo define a vida máxima do jogador")
	assert_almost_equal(Onda2Curves.veneno_por_stack(3), _veneno.obter_dano_por_stack(), 0.001,
		"o nível de veneno salvo define o dano por stack do veneno")

# AC-8: o schema do save continua íntegro e no esquema vivo (v4).
#
# A asserção usa VERSAO_ATUAL em vez de um literal: o número da versão muda
# quando o schema evolui, e um literal congelado quebraria o teste sem que
# nada estivesse errado. O que NÃO pode mudar é o save gravado estar no
# esquema vivo e a leitura devolver o progresso.
func _verificar_save_vivo() -> void:
	_main._salvar_estado()
	var save2 = load("res://scripts/autoload/SaveSystem.gd").new()
	save2.caminho_save = CAMINHO_TESTE
	save2.carregar()
	var versao_atual: int = load("res://scripts/core/SaveIntegrity.gd").VERSAO_ATUAL
	assert_equal(save2.save_version, versao_atual, "o save continua no schema vivo")
	assert_true(versao_atual >= 4, "SaveIntegrity está na versão 4 ou superior")
	assert_true(save2.inimigo_numero >= 1, "o progresso do inimigo continua salvo")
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

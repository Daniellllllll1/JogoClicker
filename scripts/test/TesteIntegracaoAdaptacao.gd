extends Node

# ==============================================================================
# TesteIntegracaoAdaptacao — integração Main + HUD + AdaptationManager.
#
# Executar com:
#   tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . res://scenes/TesteIntegracaoAdaptacao.tscn
#
# POR QUE ESTE TESTE RODA COMO CENA E NÃO COM `-s script.gd`:
# scripts carregados via `-s` são compilados ANTES de o motor registrar os
# autoloads como identificadores globais do GDScript. Qualquer script do jogo
# que referencie `SaveSystem` / `EconomyManager` / `AdaptationManager` por nome
# (HUD.gd, Main.gd) não compila nesse modo. Rodando como cena, o teste usa a
# MESMA configuração do jogo de verdade — autoloads registrados, Main.tscn
# carregado do jeito que o jogador carrega.
#
# O que este teste confere (a FIÇÃO / cabling entre as três peças):
#   1. Main registra a telemetria do clique no AdaptationManager.
#   2. A HUD reage aos sinais do AdaptationManager (anel do eixo, telegrafo).
#   3. A punição reidratada troca a silhueta do inimigo no Combat e reduz o
#      dano de clique na economia.
#   4. Main._salvar_estado() persiste os 6 campos adaptativos (brief §9.3).
#
# HIGIENE DA SUÍTE (itens LOW-03/LOW-04 da revisão de qualidade da suíte —
# distintos dos LOW-03/LOW-04 do relatório de segurança, que tratam do teto de
# ouro do EconomyManager e do dano negativo do Combat):
#   HIGIENE-01 — `_preparar()` é idempotente: uma segunda chamada não repete o
#     trabalho caro (reset do save, instanciação da cena) nem duplica efeitos
#     colaterais (cena Main duplicada na árvore).
#   HIGIENE-02 — o estado global do autoload AdaptationManager (leituras, olho,
#     eixo alvo, cooldown) volta ao ponto de partida no fim da suíte: o
#     autoload é global, então o que a suíte escreve nele não pode vazar para
#     fora dela nem para o teste seguinte.
#
# IMPORTANTE: o autoload SaveSystem é redirecionado para um arquivo SEPARADO
# ("user://save_teste_integracao.json"). O save real do jogador não é tocado.
# ==============================================================================

const CAMINHO_TESTE := "user://save_teste_integracao.json"
const CAMINHO_MAIN := "res://scenes/Main.tscn"
const FRAMES_ESPERA := 3
const CLIQUES_DE_TESTE := 5

var _main = null
var _hud = null
var _save_autoload = null
var _adaptacao = null
var _economia = null
var _preparado: bool = false
var _estado_inicial: Dictionary = {}
var testes_passaram: int = 0
var testes_falharam: int = 0

func _ready() -> void:
	print("=== INICIANDO TESTE DE INTEGRAÇÃO DO SISTEMA ADAPTATIVO ===")
	await _executar()
	get_tree().quit(1 if testes_falharam > 0 else 0)

# Sequência do teste: cada bloco espera alguns quadros para que os sinais e o
# _process do AdaptationManager tenham chance de rodar.
func _executar() -> void:
	if not _preparar():
		return

	await _esperar(FRAMES_ESPERA)
	await _verificar_telemetria()

	await _esperar(FRAMES_ESPERA)
	await _verificar_telegrafo()

	await _esperar(FRAMES_ESPERA)
	_verificar_punicao()

	await _esperar(FRAMES_ESPERA)
	_verificar_save()

	# HIGIENE-02: o estado global do autoload é restaurado e conferido.
	_restaurar_estado_adaptacao()
	_verificar_estado_restaurado()

	# HIGIENE-01: a idempotência de `_preparar()` é conferida DEPOIS da
	# restauração de propósito — sem o early-return, a segunda chamada
	# recriaria a cena Main, e a cena nova reidrata o AdaptationManager
	# zerando o estado; a checagem de restauração precisa ter rodado antes
	# para provar que a restauração aconteceu de fato.
	_verificar_preparacao_idempotente()

	print("\n=== RESULTADO FINAL ===")
	print("Testes passaram: %d" % testes_passaram)
	print("Testes falharam: %d" % testes_falharam)

	_limpar()

# Prepara o ambiente: redireciona o save e sobe a cena principal.
#
# HIGIENE-01 — é IDEMPOTENTE: se o ambiente já está preparado, a chamada
# retorna de imediato. Sem este early-return, preparar de novo repete o
# trabalho caro (reset do save, instanciação da cena Main) e duplica efeitos
# colaterais (uma segunda cena Main na árvore, com os seus próprios
# ouvintes de sinal). A flag só é ligada quando a preparação termina sem
# erro — uma preparação falha pode ser tentada de novo.
func _preparar() -> bool:
	if _preparado:
		return true

	var raiz = get_tree().root
	_save_autoload = raiz.get_node_or_null("SaveSystem")
	_adaptacao = raiz.get_node_or_null("AdaptationManager")
	_economia = raiz.get_node_or_null("EconomyManager")
	if _save_autoload == null or _adaptacao == null or _economia == null:
		print("  [FALHOU] autoloads ausentes na árvore")
		return false

	# Retrato do estado global do autoload ANTES de qualquer escrita da suíte:
	# é o ponto de retorno do teardown (HIGIENE-02).
	_capturar_estado_inicial()

	_save_autoload.caminho_save = CAMINHO_TESTE
	_save_autoload.resetar()

	var cena = load(CAMINHO_MAIN)
	if cena == null:
		print("  [FALHOU] não foi possível carregar scenes/Main.tscn")
		return false

	_main = cena.instantiate()
	add_child(_main)
	_hud = _main.get_node_or_null("HUD")
	if _hud == null:
		print("  [FALHOU] HUD não encontrada dentro de Main.tscn")
		return false

	_preparado = true
	return true

# Fotografa o estado global do AdaptationManager antes de a suíte escrever
# nele. O autoload é global: sem este retrato, o que os testes escrevem
# (leituras, olho, eixo alvo, cooldown) sobrevive à suíte.
func _capturar_estado_inicial() -> void:
	_estado_inicial = {
		"leituras": _adaptacao.obter_niveis_leitura(),
		"olho": _adaptacao.obter_olho(),
		"eixo": _adaptacao.obter_eixo_atual(),
		"cooldown": _adaptacao.obter_cooldown_restante(),
		"fase": _adaptacao.obter_fase_chefe(),
	}

# Devolve o AdaptationManager ao estado do início da suíte.
# `aplicar_estado_salvo` reidrata o estado completo (leituras, olho, eixo
# alvo, cooldown) e limpa a punição — inclusive o multiplicador que ela
# injeta no EconomyManager.
func _restaurar_estado_adaptacao() -> void:
	if _adaptacao == null or _estado_inicial.is_empty():
		return
	# A fase ANTES da reidratação: é ela que decide se a punição volta ativa.
	_adaptacao.definir_fase_chefe(int(_estado_inicial["fase"]))
	var leituras: Dictionary = _estado_inicial["leituras"]
	_adaptacao.aplicar_estado_salvo(
		leituras.duplicate(),
		float(_estado_inicial["olho"]),
		String(_estado_inicial["eixo"]),
		float(_estado_inicial["cooldown"])
	)

# Prova que o estado global voltou ao ponto de partida: sem isto, a
# restauração seria só uma afirmação sem evidência.
func _verificar_estado_restaurado() -> void:
	if _estado_inicial.is_empty():
		return
	var leituras: Dictionary = _adaptacao.obter_niveis_leitura()
	var iniciais: Dictionary = _estado_inicial["leituras"]
	for eixo in AdaptationManager.EIXOS:
		var inicial: float = float(iniciais.get(eixo, 0.0))
		var atual: float = float(leituras.get(eixo, 0.0))
		assert_true(
			is_equal_approx(atual, inicial),
			"a leitura de %s volta ao valor inicial (%.3f)" % [eixo, atual]
		)
	assert_true(
		is_equal_approx(_adaptacao.obter_olho(), float(_estado_inicial["olho"])),
		"o olho de adaptação volta ao valor inicial (%.1f)" % _adaptacao.obter_olho()
	)
	assert_equal(
		_adaptacao.obter_eixo_atual(),
		String(_estado_inicial["eixo"]),
		"o eixo alvo volta ao valor inicial"
	)
	assert_true(
		is_equal_approx(_adaptacao.obter_cooldown_restante(), float(_estado_inicial["cooldown"])),
		"o cooldown de troca volta ao valor inicial (%.1f)" % _adaptacao.obter_cooldown_restante()
	)
	assert_equal(
		_adaptacao.obter_fase_chefe(),
		int(_estado_inicial["fase"]),
		"a fase do chefe volta ao valor inicial"
	)
	assert_equal(
		_adaptacao.obter_eixo_punido(),
		"",
		"nenhuma punição fica pendurada no AdaptationManager"
	)
	assert_true(
		is_equal_approx(_economia.obter_dano_clique_efetivo(), _economia.obter_dano_clique()),
		"a punição não vaza para o multiplicador de dano da economia"
	)

# Prova que `_preparar()` é idempotente: a segunda chamada não recria a cena
# Main, não troca a HUD em uso e não duplica nada na árvore.
func _verificar_preparacao_idempotente() -> void:
	var main_esperado = _main
	var hud_esperado = _hud
	var filhos_antes: int = get_child_count()

	var preparou: bool = _preparar()

	assert_true(preparou, "a segunda chamada de _preparar() continua reportando sucesso")
	assert_true(_main == main_esperado, "a segunda chamada de _preparar() não troca a cena Main em uso")
	assert_true(_hud == hud_esperado, "a segunda chamada de _preparar() não troca a HUD em uso")
	assert_equal(
		get_child_count(),
		filhos_antes,
		"a segunda chamada de _preparar() não duplica cenas na árvore"
	)

# Espera N quadros do processo (deixa sinais e _process rodarem).
func _esperar(quadros: int) -> void:
	for _i in quadros:
		await get_tree().process_frame

# (1) O clique do jogador vira telemetria no AdaptationManager e (2) a HUD
# reage ao sinal de leitura (o anel do eixo DPS sai do estado "vazio").
func _verificar_telemetria() -> void:
	for _i in CLIQUES_DE_TESTE:
		_hud.ataque_pressionado.emit()

	# A leitura só é recalculada no _process do AdaptationManager: o sinal que
	# a HUD escuta chega no quadro seguinte ao clique.
	await _esperar(2)

	var leitura_dps: float = _adaptacao.nivel_de_leitura("dps")
	assert_true(leitura_dps > 0.0, "o clique registra telemetria no eixo dps (%.3f)" % leitura_dps)
	assert_true(leitura_dps <= 1.0, "a leitura do eixo dps fica normalizada (%.3f)" % leitura_dps)

	assert_true(_hud.anel_dps.texture != HUD.TEXTURA_ANEL_VAZIO, "o anel de dps sai do estado vazio")
	assert_true(_hud.anel_dps.modulate.is_equal_approx(HUD.COR_AMBAR), "o anel de dps usa a cor âmbar do eixo")

# (2) O telegrafo do chefe chega à HUD: banner de aviso, mira e cor do olho.
func _verificar_telegrafo() -> void:
	# Estado salvo simulado: olho em 72 (>= 60, limiar de telegrafo) e o eixo
	# dps lido — é o mesmo caminho que Main usa ao carregar o save.
	_adaptacao.aplicar_estado_salvo(
		{"dps": 0.9, "cura": 0.0, "veneno": 0.0},
		72.0,
		"dps",
		0.0
	)

	# A máquina de estados precisa de quadros: OBSERVA -> LE -> TELEGRAFA.
	await _esperar(4)

	assert_true(_hud.label_telegrafo.visible, "a HUD mostra o banner de telegrafo")
	assert_true(_hud.label_telegrafo.text.contains("DPS"), "o banner de telegrafo nomeia o eixo lido")
	assert_true(_hud.linha_mira.visible, "a HUD mostra a mira do alvo lido")

# (3) Na fase elite (fase 2), a punição reidratada troca a silhueta do inimigo
# no Combat e derruba o dano de clique na economia.
func _verificar_punicao() -> void:
	# Três inimigos derrotados: a partir do quarto o chefe é elite e pode
	# punir (brief §4.5).
	for _i in BalanceCurves.INIMIGOS_FASE_COMUM:
		_main._on_inimigo_derrotado(0)

	assert_equal(_main._fase_do_chefe(), BalanceCurves.FASE_CHEFE_ELITE, "fase do chefe vira elite após os inimigos comuns")

	_adaptacao.aplicar_estado_salvo(
		{"dps": 0.9, "cura": 0.0, "veneno": 0.0},
		72.0,
		"dps",
		0.0
	)

	var variante = _main.combat.obter_variante()
	assert_equal(variante.obter_eixo_punido(), "dps", "a punição reidratada fica no eixo salvo")
	assert_true(
		_main.combat.sprite_inimigo.texture == Combat.TEXTURA_QUEBRA_CADENCIA,
		"o Combat troca a silhueta do inimigo para Quebra-Cadência"
	)
	assert_true(
		_economia.obter_dano_clique_efetivo() < _economia.obter_dano_clique(),
		"a punição reduz o dano de clique na economia"
	)
	assert_true(
		_economia.obter_dano_auto_efetivo() >= _economia.obter_dano_auto(),
		"a punição de dps NÃO reduz o auto-ataque (auto-ataque imune)"
	)

# (4) Main._salvar_estado() persiste os 6 campos adaptativos no save v2.
func _verificar_save() -> void:
	_main._salvar_estado()

	var save2 = load("res://scripts/autoload/SaveSystem.gd").new()
	save2.caminho_save = CAMINHO_TESTE
	save2.carregar()

	assert_equal(save2.save_version, load("res://scripts/core/SaveIntegrity.gd").VERSAO_ATUAL,
		"save gravado no schema atual")
	assert_true(save2.leitura_dps > 0.0, "leitura de dps persistida (%.3f)" % save2.leitura_dps)
	assert_true(save2.olho_adaptacao > 0.0, "olho de adaptação persistido (%.1f)" % save2.olho_adaptacao)
	assert_equal(save2.eixo_alvo, "dps", "eixo alvo persistido")
	assert_true(save2.cooldown_troca >= 0.0, "cooldown de troca persistido (%.1f)" % save2.cooldown_troca)

	save2.free()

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

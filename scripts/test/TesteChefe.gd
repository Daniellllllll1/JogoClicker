extends SceneTree

# ==============================================================================
# TesteChefe — o chefe final "O Arquivista de Cicatrizes" (AC-023).
#
# Executar com:
#   tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . \
#       --script res://scripts/test/TesteChefe.gd
#
# Testa a logica pura do chefe: fases, armadura, alternancia do eixo sugerido,
# imunidade a veneno e derrota. O Boss nao conhece autoload — e exatamente por
# isso que esta suite roda no modo `-s`.
# ==============================================================================

var _passou: int = 0
var _falhou: int = 0

# Fases observadas pelo chefe durante o teste.
var _fases_observadas: Array[int] = []
# Recompensas dos chefes derrotados.
var _recompensas_derrotadas: Array[int] = []


func _initialize() -> void:
	print("=== INICIANDO TESTES DO CHEFE FINAL ===")

	_testar_curvas()
	_testar_fases()
	_testar_armadura()
	_testar_alternancia_eixo()
	_testar_imunidade_veneno()
	_testar_derrota()

	print("")
	print("=== RESULTADO FINAL ===")
	print("Testes passaram: %d" % _passou)
	print("Testes falharam: %d" % _falhou)

	if _falhou > 0:
		print("FALHA: Alguns testes nao passaram!")
		quit(1)
	else:
		print("SUCESSO: Todos os testes passaram!")
		quit(0)

# -----------------------------------------------------------------------------
# Testes
# -----------------------------------------------------------------------------

# As curvas do chefe vivem em data/boss_curves.gd (fonte unica, brief §9.5).
func _testar_curvas() -> void:
	print("\n--- Teste 1: curvas do chefe ---")
	_ok(BossCurves.total_fases() == 3, "o chefe tem tres fases")
	_ok(BossCurves.vida_inimigo(31) > BossCurves.vida_inimigo(1),
		"a vida do chefe escala com o indice do inimigo")
	_ok(BossCurves.recompensa(31) > BossCurves.recompensa(1),
		"a recompensa do chefe escala com o indice do inimigo")
	_ok(BossCurves.vida_inimigo(0) > 0.0, "a vida do chefe e positiva")
	# O gatilho do chefe e o PRIMEIRO INIMIGO DA ULTIMA ZONA do mapa (AC-027):
	# se o indice do gatilho divergir do mapa de zonas, o chefe aparece na
	# zona errada (ou nunca aparece).
	var ultima_zona: int = ZoneCurves.ZONAS.size() - 1
	_ok(
		BossCurves.INIMIGO_INICIAL_DO_CHEFE == ZoneCurves.indice_global(ultima_zona, 1),
		"o gatilho do chefe e o primeiro inimigo da ultima zona do mapa"
	)
	# A configuracao devolvida e uma COPIA: reescrever nao muda a curva.
	var configuracao: Dictionary = BossCurves.configuracao_da_fase(1)
	configuracao["nome"] = " adulterado "
	_ok(BossCurves.nome_da_fase(1) != " adulterado ",
		"a configuracao da fase e uma copia (imutabilidade)")
	# Fase fora do intervalo e presa nas bordas.
	_ok(BossCurves.nome_da_fase(0) == BossCurves.nome_da_fase(1),
		"fase 0 e presa na primeira fase")
	_ok(BossCurves.nome_da_fase(99) == BossCurves.nome_da_fase(3),
		"fase 99 e presa na ultima fase")

# As tres fases: o chefe avanca de fase conforme a vida cai.
func _testar_fases() -> void:
	print("\n--- Teste 2: avanco de fase ---")
	_fases_observadas.clear()
	var boss: Boss = _novo_chefe()
	boss.ativar(31)
	_ok(boss.esta_ativo(), "o chefe fica ativo apos ativar")
	_ok(boss.obter_fase() == 1, "o chefe comeca na fase 1")
	_aprox(boss.obter_vida_atual(), boss.obter_vida_maxima(), 0.001,
		"o chefe comeca com a vida cheia")

	_aplicar_dano_ate(boss, 0.66)
	_ok(boss.obter_fase() == 2, "o chefe avanca para a fase 2")
	_aplicar_dano_ate(boss, 0.33)
	_ok(boss.obter_fase() == 3, "o chefe avanca para a fase 3")
	# A fase NUNCA volta: um golpe pequeno nao regride a luta.
	boss.aplicar_dano(1.0)
	_ok(boss.obter_fase() == 3, "a fase do chefe nunca regride")

	_ok(_fases_observadas.size() == 3, "o chefe emitiu tres mudancas de fase")
	_ok(_fases_observadas[0] == 1, "a primeira fase observada e a 1")
	_ok(_fases_observadas[1] == 2, "a segunda fase observada e a 2")
	_ok(_fases_observadas[2] == 3, "a terceira fase observada e a 3")
	boss.queue_free()

# A armadura: o dano passa pelo multiplicador da fase.
func _testar_armadura() -> void:
	print("\n--- Teste 3: armadura por fase ---")
	var boss: Boss = _novo_chefe()
	boss.ativar(31)
	var vida_antes: float = boss.obter_vida_atual()
	boss.aplicar_dano(100.0)
	var perdido: float = vida_antes - boss.obter_vida_atual()
	_aprox(perdido, 100.0 * BossCurves.multiplicador_dano_da_fase(1), 0.001,
		"a fase 1 reduz o dano recebido")
	_aprox(BossCurves.multiplicador_dano_da_fase(1), 0.55, 0.001,
		"a armadura da fase 1 e 55%")

	_aplicar_dano_ate(boss, 0.33)
	_ok(boss.obter_fase() == 3, "o chefe chegou a fase 3")
	vida_antes = boss.obter_vida_atual()
	boss.aplicar_dano(100.0)
	perdido = vida_antes - boss.obter_vida_atual()
	_aprox(perdido, 100.0, 0.001, "a fase 3 nao reduz o dano recebido")
	boss.queue_free()

# O eixo mirado alterna entre as fases: um eixo diferente por fase.
func _testar_alternancia_eixo() -> void:
	print("\n--- Teste 4: alternancia do eixo mirado ---")
	_ok(BossCurves.eixo_da_fase(1) == "dps", "a fase 1 mira o DPS")
	_ok(BossCurves.eixo_da_fase(2) == "cura", "a fase 2 mira a cura")
	_ok(BossCurves.eixo_da_fase(3) == "veneno", "a fase 3 mira o veneno")
	var eixos: Array[String] = [
		BossCurves.eixo_da_fase(1),
		BossCurves.eixo_da_fase(2),
		BossCurves.eixo_da_fase(3),
	]
	_ok(eixos[0] != eixos[1] and eixos[1] != eixos[2] and eixos[0] != eixos[2],
		"cada fase mira um eixo diferente")
	var eixos_validos: Array[String] = ["dps", "cura", "veneno"]
	for eixo in eixos:
		_ok(eixos_validos.has(eixo), "o eixo mirado %s e valido" % eixo)

# O Monolito Vitreo tambem protege o chefe final do DoT.
func _testar_imunidade_veneno() -> void:
	print("\n--- Teste 5: imunidade a veneno ---")
	var boss: Boss = _novo_chefe()
	boss.ativar(31)
	var vida_antes: float = boss.obter_vida_atual()
	_ok(boss.aplicar_dano_veneno(50.0), "o chefe recebe dano de veneno sem imunidade")
	_ok(boss.obter_vida_atual() < vida_antes, "a vida do chefe cai com o veneno")

	boss.definir_imune_veneno(true)
	vida_antes = boss.obter_vida_atual()
	_ok(not boss.aplicar_dano_veneno(50.0), "o chefe imune recusa o veneno")
	_aprox(boss.obter_vida_atual(), vida_antes, 0.001,
		"o chefe imune nao perde vida com veneno")
	boss.queue_free()

# A derrota do chefe emite o sinal com a recompensa da curva.
func _testar_derrota() -> void:
	print("\n--- Teste 6: derrota ---")
	_recompensas_derrotadas.clear()
	var boss: Boss = _novo_chefe()
	boss.ativar(31)
	var recompensa_esperada: int = BossCurves.recompensa(31)
	boss.aplicar_dano(boss.obter_vida_maxima() * 2.0)
	_ok(boss.esta_derrotado(), "o chefe fica derrotado")
	_ok(not boss.esta_ativo(), "o chefe nao fica ativo depois de derrotado")
	_ok(_recompensas_derrotadas.size() == 1, "o chefe emitiu o sinal de derrota")
	_ok(_recompensas_derrotadas[0] == recompensa_esperada,
		"a derrota paga a recompensa da curva")
	boss.queue_free()

# -----------------------------------------------------------------------------
# Auxiliares
# -----------------------------------------------------------------------------

# Cria um chefe pronto para o teste (na cena, para os @onready resolverem).
func _novo_chefe() -> Boss:
	var boss: Boss = Boss.new()
	boss.fase_alterada.connect(_on_fase_alterada)
	boss.derrotado.connect(_on_derrotado)
	get_root().add_child(boss)
	return boss

# Aplica dano suficiente para o chefe cair abaixo de uma fracao de vida.
#
# O dano passa pela armadura da fase, que o reduz: a folga de 2x garante que
# a fracao alvo e alcancada mesmo na fase 1 (armadura de 55%).
func _aplicar_dano_ate(boss: Boss, fracao_alvo: float) -> void:
	var vida_maxima: float = boss.obter_vida_maxima()
	var vida_atual: float = boss.obter_vida_atual()
	var falta: float = maxf(0.0, vida_atual - vida_maxima * fracao_alvo)
	boss.aplicar_dano(falta * 2.0)

func _on_fase_alterada(fase: int, _configuracao: Dictionary) -> void:
	_fases_observadas.append(fase)

func _on_derrotado(recompensa: int) -> void:
	_recompensas_derrotadas.append(recompensa)

func _ok(condicao: bool, mensagem: String) -> void:
	if condicao:
		_passou += 1
		print("  [OK] %s" % mensagem)
	else:
		_falhou += 1
		print("  [FALHOU] %s" % mensagem)

func _aprox(valor: float, esperado: float, tolerancia: float, mensagem: String) -> void:
	if absf(valor - esperado) <= tolerancia:
		_passou += 1
		print("  [OK] %s" % mensagem)
	else:
		_falhou += 1
		print("  [FALHOU] %s (obtido %s, esperado %s)" % [mensagem, str(valor), str(esperado)])

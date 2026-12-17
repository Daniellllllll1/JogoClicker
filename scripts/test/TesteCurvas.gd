extends SceneTree

# ==============================================================================
# TesteCurvas — trava o balanceamento do §4.6 do brief.
#
# Executar com:
#   tools/godot/Godot_v4.8-stable_win64_console.exe --headless --script res://scripts/test/TesteCurvas.gd
#
# Este é o teste que PROTEGE o jogo do desvio mais comum de incremental: o
# upgrade ficar mais fraco a cada compra. Ele reproduz em GDScript o mesmo
# modelo de progressão usado por `tools/simular_balanceamento.py` e confere
# que o número de cliques para matar (CTK) cai de forma controlada ao longo
# das quatro faixas do brief.
#
# O número de cliques por segundo (CLICK_RATE) e a política de compra são as
# duas únicas coisas que ligam a curva de vida do inimigo à curva de recompensa.
# ==============================================================================

# --- Estado do jogador simulado ---
var ouro: float = 0.0
var nivel_ops: int = 0
var nivel_dano: int = 0
var nivel_auto: int = 0

var testes_passaram: int = 0
var testes_falharam: int = 0

func _initialize() -> void:
	print("=== INICIANDO TESTES DE CURVAS E BALANCEAMENTO (§4.6) ===")

	_testar_invariantes_algebraicas()
	_testar_monotonicidade()
	_testar_faixas_ctk()
	_testar_especializacao_e_punida()

	print("\n=== RESULTADO FINAL ===")
	print("Testes passaram: %d" % testes_passaram)
	print("Testes falharam: %d" % testes_falharam)

	if testes_falharam > 0:
		print("FALHA: Alguns testes não passaram!")
		quit(1)
	else:
		print("SUCESSO: Todos os testes passaram!")
		quit(0)

# -----------------------------------------------------------------------------
# Teste 1: as relações algébricas que sustentam o balanceamento
# -----------------------------------------------------------------------------

func _testar_invariantes_algebraicas() -> void:
	print("\n--- Teste 1: invariantes algébricas das curvas ---")

	# O custo de TODO upgrade tem de crescer mais rápido que o efeito.
	# Se o efeito crescesse igual ou mais rápido que o custo, o retorno de cada
	# compra cairia a cada nível e o jogo viraria uma parede (brief §4.6).
	assert_true(BalanceCurves.DANO_CUSTO_FATOR > BalanceCurves.DANO_FATOR,
		"custo do dano cresce mais rápido que o efeito (%.2f > %.2f)" % [BalanceCurves.DANO_CUSTO_FATOR, BalanceCurves.DANO_FATOR])
	assert_true(BalanceCurves.OPS_CUSTO_FATOR > BalanceCurves.OPS_FATOR,
		"custo de ouro/segundo cresce mais rápido que o efeito (%.2f > %.2f)" % [BalanceCurves.OPS_CUSTO_FATOR, BalanceCurves.OPS_FATOR])
	assert_true(BalanceCurves.AUTO_CUSTO_FATOR > BalanceCurves.AUTO_FATOR,
		"custo do auto-ataque cresce mais rápido que o efeito (%.2f > %.2f)" % [BalanceCurves.AUTO_CUSTO_FATOR, BalanceCurves.AUTO_FATOR])

	# A recompensa cresce mais rápido que a vida: é isso que faz o CTK cair de
	# forma controlada (12,65 -> 5,89) em vez de explodir.
	assert_true(BalanceCurves.RECOMPENSA_FATOR > BalanceCurves.VIDA_FATOR,
		"recompensa cresce mais rápido que a vida (%.2f > %.2f)" % [BalanceCurves.RECOMPENSA_FATOR, BalanceCurves.VIDA_FATOR])

	# Relação de ajuste que mantém o CTK aproximadamente constante:
	#   VIDA_FATOR ≈ RECOMPENSA_FATOR^(log(DANO_FATOR)/log(DANO_CUSTO_FATOR))
	var expoente: float = log(BalanceCurves.DANO_FATOR) / log(BalanceCurves.DANO_CUSTO_FATOR)
	var vida_implicita: float = pow(BalanceCurves.RECOMPENSA_FATOR, expoente)
	assert_almost_equal(vida_implicita, BalanceCurves.VIDA_FATOR, 0.02,
		"relação de ajuste do CTK (VIDA_FATOR ≈ %.4f)" % vida_implicita)

	# Piso de punição: punir ESCALA, nunca tranca (brief §4.4).
	assert_true(BalanceCurves.PISO_EFICIENCIA_PUNICAO > 0.0,
		"piso de eficiência da punição é positivo (%.2f)" % BalanceCurves.PISO_EFICIENCIA_PUNICAO)
	assert_true(BalanceCurves.MAX_EIXOS_PUNIDOS <= 1,
		"no máximo 1 eixo punido por vez")
	assert_true(BalanceCurves.LIMIAR_TELEGRAFIA < BalanceCurves.LIMIAR_PUNICAO,
		"telegrama vem antes da punição (%.0f%% < %.0f%%)" % [BalanceCurves.LIMIAR_TELEGRAFIA, BalanceCurves.LIMIAR_PUNICAO])
	assert_true(BalanceCurves.SATURACAO_MINIMA > 0.0,
		"saturação mínima positiva (chefe ignora estilo não usado)")

	print("Teste 1: PASSOU")

# -----------------------------------------------------------------------------
# Teste 2: nenhuma curva pode decrescer
# -----------------------------------------------------------------------------

func _testar_monotonicidade() -> void:
	print("\n--- Teste 2: monotonicidade das curvas ---")

	for i in range(1, 60):
		assert_true(BalanceCurves.vida_inimigo(i + 1) > BalanceCurves.vida_inimigo(i),
			"vida do inimigo %d > %d" % [i + 1, i])
		assert_true(BalanceCurves.recompensa_inimigo(i + 1) > BalanceCurves.recompensa_inimigo(i),
			"recompensa do inimigo %d > %d" % [i + 1, i])

	for nivel in range(0, 40):
		assert_true(BalanceCurves.dano_clique(nivel + 1) > BalanceCurves.dano_clique(nivel),
			"dano por clique no nível %d > %d" % [nivel + 1, nivel])
		assert_true(BalanceCurves.ouro_por_segundo(nivel + 1) > BalanceCurves.ouro_por_segundo(nivel),
			"ouro por segundo no nível %d > %d" % [nivel + 1, nivel])
		assert_true(BalanceCurves.dano_auto(nivel + 1) > BalanceCurves.dano_auto(nivel),
			"dano do auto-ataque no nível %d > %d" % [nivel + 1, nivel])
		assert_true(BalanceCurves.custo_dano(nivel + 1) > BalanceCurves.custo_dano(nivel),
			"custo do dano no nível %d > %d" % [nivel + 1, nivel])
		assert_true(BalanceCurves.custo_ops(nivel + 1) > BalanceCurves.custo_ops(nivel),
			"custo de ouro/segundo no nível %d > %d" % [nivel + 1, nivel])
		assert_true(BalanceCurves.custo_auto(nivel + 1) > BalanceCurves.custo_auto(nivel),
			"custo do auto-ataque no nível %d > %d" % [nivel + 1, nivel])

	# Níveis negativos não podem gerar valores negativos (multiplicadores).
	assert_almost_equal(BalanceCurves.dano_clique(-5), BalanceCurves.DANO_BASE, 0.0001,
		"nível negativo de dano devolve o valor base")
	assert_almost_equal(BalanceCurves.vida_inimigo(0), BalanceCurves.VIDA_BASE, 0.0001,
		"índice 0 de inimigo devolve a vida base")

	print("Teste 2: PASSOU")

# -----------------------------------------------------------------------------
# Teste 3: as quatro faixas de cliques-para-matar do §4.6
# -----------------------------------------------------------------------------

func _testar_faixas_ctk() -> void:
	print("\n--- Teste 3: faixas de cliques-para-matar (§4.6) ---")

	var ctks: Array[float] = _simular(100, "equilibrado")

	# Faixas do brief (§4.6): o CTK deve cair de forma controlada.
	var faixa_1 := _media(ctks, 1, 5)
	var faixa_2 := _media(ctks, 6, 20)
	var faixa_3 := _media(ctks, 21, 50)
	var faixa_4 := _media(ctks, 51, 100)

	print("  CTK médio 1-5:     %.2f" % faixa_1)
	print("  CTK médio 6-20:    %.2f" % faixa_2)
	print("  CTK médio 21-50:   %.2f" % faixa_3)
	print("  CTK médio 51-100:  %.2f" % faixa_4)

	assert_true(faixa_1 >= 10.0 and faixa_1 <= 60.0, "faixa 1-5 dentro de [10, 60]")
	assert_true(faixa_2 >= 8.0 and faixa_2 <= 30.0, "faixa 6-20 dentro de [8, 30]")
	assert_true(faixa_3 >= 4.0 and faixa_3 <= 20.0, "faixa 21-50 dentro de [4, 20]")
	assert_true(faixa_4 >= 2.0 and faixa_4 <= 12.0, "faixa 51-100 dentro de [2, 12]")

	# O CTK nunca pode crescer de uma faixa para a seguinte: a progressão tem
	# de ficar mais rápida, nunca mais lenta.
	assert_true(faixa_2 < faixa_1, "faixa 6-20 é mais rápida que 1-5")
	assert_true(faixa_3 < faixa_2, "faixa 21-50 é mais rápida que 6-20")
	assert_true(faixa_4 < faixa_3, "faixa 51-100 é mais rápida que 21-50")

	# Confere os valores registrados na evidência do simulador.
	# Tolerância de 0,10 absorve differences de arredondamento entre
	# float de 64 bits e a serialização do JSON.
	assert_almost_equal(faixa_1, 12.65, 0.10, "faixa 1-5 bate com a evidência (12,65)")
	assert_almost_equal(faixa_2, 9.62, 0.10, "faixa 6-20 bate com a evidência (9,62)")
	assert_almost_equal(faixa_3, 8.52, 0.10, "faixa 21-50 bate com a evidência (8,52)")
	assert_almost_equal(faixa_4, 5.89, 0.10, "faixa 51-100 bate com a evidência (5,89)")

	print("Teste 3: PASSOU")

# -----------------------------------------------------------------------------
# Teste 4: especialização é punida pela curva
#
# Este é o pressuposto de design do inimigo adaptativo: se o jogador se
# especializa, a curva o pune. O inimigo adaptativo existe para explorar
# essa fraqueza — mas a fraqueza precisa ser real primeiro.
# -----------------------------------------------------------------------------

func _testar_especializacao_e_punida() -> void:
	print("\n--- Teste 4: especialização é punida ---")

	var equilibrado := _media(_simular(100, "equilibrado"), 51, 100)
	var especialista_dano := _media(_simular(100, "dano_primeiro"), 51, 100)
	var especialista_auto := _media(_simular(100, "auto_primeiro"), 51, 100)

	print("  CTK 51-100 equilibrado:       %.4f" % equilibrado)
	print("  CTK 51-100 especialista dano: %.4f" % especialista_dano)
	print("  CTK 51-100 especialista auto: %.4f" % especialista_auto)

	# Quem se apoia SÓ no auto-ataque fica drasticamente mais lento: as curvas
	# não recompensam estilo passivo. É a fraqueza real que o inimigo
	# adaptativo vai explorar.
	assert_true(especialista_auto > equilibrado * 5.0,
		"especialista de auto-ataque é >5x mais lento que o equilibrado (%.2f vs %.2f)" % [especialista_auto, equilibrado])

	# Quem se apoia SÓ no clique não ganha nada em relação ao jogo equilibrado:
	# especializar nunca é uma estratégia superior. Comparação com tolerância
	# porque as duas políticas empatam dentro de décimos.
	assert_true(especialista_dano >= equilibrado * 0.99,
		"especialista de dano não é melhor que o equilibrado (%.4f vs %.4f)" % [especialista_dano, equilibrado])

	print("Teste 4: PASSOU")

# ==============================================================================
# Modelo de progressão (espelha tools/simular_balanceamento.py)
# ==============================================================================

# Simula a progressão e devolve o CTK de cada inimigo derrotado.
func _simular(n_inimigos: int, politica: String) -> Array[float]:
	ouro = 0.0
	nivel_ops = 0
	nivel_dano = 0
	nivel_auto = 0

	var registros: Array[float] = []
	for indice in range(1, n_inimigos + 1):
		var vida := BalanceCurves.vida_inimigo(indice)
		var ctk := vida / (BalanceCurves.dano_clique(nivel_dano) + BalanceCurves.dano_auto(nivel_auto) / BalanceCurves.CLICK_RATE)
		registros.append(ctk)

		var dano_por_segundo := BalanceCurves.dano_clique(nivel_dano) * BalanceCurves.CLICK_RATE + BalanceCurves.dano_auto(nivel_auto)
		var tempo_kill := maxf(vida / dano_por_segundo, 1.0 / BalanceCurves.CLICK_RATE)
		ouro += BalanceCurves.recompensa_inimigo(indice) + BalanceCurves.ouro_por_segundo(nivel_ops) * tempo_kill

		_comprar_upgrades(indice, politica)

	return registros

# Gasta o ouro disponível nos upgrades conforme a política.
#
#   "equilibrado"   - compra o de menor payback (jogador paciente e ótimo)
#   "dano_primeiro" - prioriza dano por clique (especialista agressivo)
#   "auto_primeiro" - prioriza auto-ataque (especialista passivo)
func _comprar_upgrades(indice: int, politica: String) -> void:
	while true:
		var ordem: Array[String] = []
		if politica == "dano_primeiro":
			ordem = ["dano", "auto", "ops"]
		elif politica == "auto_primeiro":
			ordem = ["auto", "dano", "ops"]
		else:
			ordem = ["ops", "dano", "auto"]
			ordem.sort_custom(func(a: String, b: String) -> bool: return _payback(a, indice) < _payback(b, indice))

		var tipo: String = ordem[0]
		var custo := _custo(tipo)
		if custo > ouro:
			return  # economiza para a melhor compra; não gasta em compra pior
		ouro -= custo
		if tipo == "ops":
			nivel_ops += 1
		elif tipo == "dano":
			nivel_dano += 1
		else:
			nivel_auto += 1

# Segundos para o upgrade se pagar (custo / ganho de ouro por segundo).
func _payback(tipo: String, indice: int) -> float:
	var vida := BalanceCurves.vida_inimigo(indice)
	var custo := _custo(tipo)

	if tipo == "ops":
		var ganho := BalanceCurves.ouro_por_segundo(nivel_ops) * (BalanceCurves.OPS_FATOR - 1.0)
		return custo / ganho if ganho > 0.0 else INF

	if tipo == "dano":
		var delta_dps := BalanceCurves.dano_clique(nivel_dano) * (BalanceCurves.DANO_FATOR - 1.0)
		var ganho_gold_s := (BalanceCurves.CLICK_RATE * delta_dps / vida) * BalanceCurves.recompensa_inimigo(indice)
		return custo / ganho_gold_s if ganho_gold_s > 0.0 else INF

	var delta_auto := BalanceCurves.dano_auto(nivel_auto) * (BalanceCurves.AUTO_FATOR - 1.0)
	var ganho_gold_s := (delta_auto / vida) * BalanceCurves.recompensa_inimigo(indice)
	return custo / ganho_gold_s if ganho_gold_s > 0.0 else INF

# Custo do próximo upgrade do tipo informado (float, sem truncar).
func _custo(tipo: String) -> float:
	if tipo == "ops":
		return BalanceCurves.OPS_CUSTO_BASE * pow(BalanceCurves.OPS_CUSTO_FATOR, nivel_ops)
	if tipo == "dano":
		return BalanceCurves.DANO_CUSTO_BASE * pow(BalanceCurves.DANO_CUSTO_FATOR, nivel_dano)
	return BalanceCurves.AUTO_CUSTO_BASE * pow(BalanceCurves.AUTO_CUSTO_FATOR, nivel_auto)

# Média do CTK no intervalo [inicio, fim] (1-based, inclusivo).
func _media(ctks: Array[float], inicio: int, fim: int) -> float:
	var soma := 0.0
	var quantidade := 0
	for indice in range(inicio, fim + 1):
		soma += ctks[indice - 1]
		quantidade += 1
	return soma / float(quantidade)

# -----------------------------------------------------------------------------
# Asserções
# -----------------------------------------------------------------------------

func assert_true(condicao: bool, mensagem: String) -> void:
	if condicao:
		testes_passaram += 1
		print("  [OK] %s" % mensagem)
	else:
		testes_falharam += 1
		print("  [FALHOU] %s" % mensagem)

func assert_almost_equal(valor_obtido: float, valor_esperado: float, tolerancia: float, mensagem: String) -> void:
	if absf(valor_obtido - valor_esperado) <= tolerancia:
		testes_passaram += 1
		print("  [OK] %s" % mensagem)
	else:
		testes_falharam += 1
		print("  [FALHOU] %s - Esperado: %s (±%s), Obtido: %s" % [mensagem, str(valor_esperado), str(tolerancia), str(valor_obtido)])

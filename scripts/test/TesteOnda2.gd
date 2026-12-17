extends SceneTree

# ==============================================================================
# TesteOnda2 — os tres eixos de estilo jogaveis (vida, cura e veneno).
#
# Executar com:
#   tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . \
#       --script res://scripts/test/TesteOnda2.gd
#
# Testa os modulos isolados (sem depender de cena): data/onda2_curves.gd,
# scripts/game/Jogador.gd e scripts/game/Veneno.gd. O Combat real e usado como
# alvo do veneno (a imunidade do Monolito Vitreo vive la). O tempo e avancado
# manualmente (avancar_tempo) para os resultados serem deterministicos.
# ==============================================================================

var _passou: int = 0
var _falhou: int = 0


func _initialize() -> void:
	print("=== INICIANDO TESTES DA ONDA 2 (VIDA, CURA E VENENO) ===")

	_testar_curvas()
	_testar_jogador_dano()
	_testar_jogador_cura()
	_testar_punicao_cura()
	_testar_queda_e_renascimento()
	_testar_veneno_stacks()
	_testar_veneno_ticks()
	_testar_veneno_imunidade()
	_testar_veneno_sem_alvo()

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

func _testar_curvas() -> void:
	print("\n--- Teste 1: curvas da onda 2 (fonte unica) ---")
	_aprox(Onda2Curves.VIDA_BASE_JOGADOR, Onda2Curves.vida_maxima_jogador(0), 0.001,
		"vida base do jogador")
	_ok(Onda2Curves.vida_maxima_jogador(1) > Onda2Curves.vida_maxima_jogador(0),
		"upgrade de cura aumenta a vida maxima")
	_aprox(Onda2Curves.DANO_INIMIGO_BASE, Onda2Curves.dano_inimigo(1), 0.001,
		"dano do inimigo #1 e o base")
	_ok(Onda2Curves.dano_inimigo(20) > Onda2Curves.dano_inimigo(1),
		"dano do inimigo escala com o numero do inimigo")
	_aprox(Onda2Curves.dano_inimigo(0), Onda2Curves.DANO_INIMIGO_BASE, 0.001,
		"indice invalido devolve o base")
	_ok(Onda2Curves.cura_quantidade(1) > Onda2Curves.cura_quantidade(0),
		"cura escala com o nivel do upgrade")
	_ok(Onda2Curves.custo_cura(1) > Onda2Curves.custo_cura(0),
		"custo da cura escala")
	_ok(Onda2Curves.veneno_por_stack(1) > Onda2Curves.veneno_por_stack(0),
		"dano por stack escala com o upgrade")
	_ok(Onda2Curves.custo_veneno(1) > Onda2Curves.custo_veneno(0),
		"custo do veneno escala")
	_ok(Onda2Curves.VENENO_STACKS_MAX >= 1, "limite de stacks positivo")
	_ok(Onda2Curves.VENENO_INTERVALO_TICK > 0.0, "intervalo de tick positivo")
	_ok(Onda2Curves.CADENCIA_ATAQUE_INIMIGO > 0.0, "cadencia do ataque positiva")
	_ok(Onda2Curves.TEMPO_RENASCIMENTO > 0.0, "tempo de renascimento positivo")
	_ok(Onda2Curves.COOLDOWN_CURA > 0.0, "cooldown da cura positivo")

func _testar_jogador_dano() -> void:
	print("\n--- Teste 2: Jogador recebe dano ---")
	var jogador := _novo_jogador()
	var sinais: Array = [0]
	jogador.vida_alterada.connect(func(_a: float, _m: float) -> void: sinais[0] += 1)

	_aprox(jogador.vida_maxima, jogador.vida_atual, 0.001, "comeca com a vida cheia")
	jogador.receber_dano(30.0)
	_aprox(jogador.vida_maxima - 30.0, jogador.vida_atual, 0.001, "dano reduz a vida")
	_igual(1, sinais[0], "sinal de vida emitido")

	jogador.receber_dano(0.0)
	jogador.receber_dano(-5.0)
	jogador.receber_dano(INF)
	_aprox(jogador.vida_maxima - 30.0, jogador.vida_atual, 0.001, "dano invalido e ignorado")
	_igual(1, sinais[0], "dano invalido nao emite sinal")

	jogador.receber_dano(100000.0)
	_aprox(0.0, jogador.vida_atual, 0.001, "a vida nao fica negativa")
	_ok(jogador.esta_caido(), "chegar a zero derruba o jogador")
	jogador.receber_dano(10.0)
	_aprox(0.0, jogador.vida_atual, 0.001, "dano extra durante a queda e ignorado")
	jogador.free()

func _testar_jogador_cura() -> void:
	print("\n--- Teste 3: Jogador cura ---")
	var jogador := _novo_jogador()
	jogador.receber_dano(50.0)
	var vida_antes: float = jogador.vida_atual

	var curada: float = jogador.curar(20.0)
	_aprox(20.0, curada, 0.001, "cura retorna o valor aplicado")
	_aprox(vida_antes + 20.0, jogador.vida_atual, 0.001, "cura aumenta a vida")

	_aprox(0.0, jogador.curar(0.0), 0.001, "cura zero e ignorada")
	_aprox(0.0, jogador.curar(-10.0), 0.001, "cura negativa e ignorada")

	var faltante: float = jogador.vida_maxima - jogador.vida_atual
	var curada_teto: float = jogador.curar(100000.0)
	_aprox(faltante, curada_teto, 0.001, "a cura nao passa da vida maxima")
	_aprox(jogador.vida_maxima, jogador.vida_atual, 0.001, "vida no teto")

	jogador.receber_dano(100000.0)
	_aprox(0.0, jogador.curar(50.0), 0.001, "caido nao pode curar")
	jogador.free()

func _testar_punicao_cura() -> void:
	print("\n--- Teste 4: punicao de cura (Sanguessuga) e piso de 25% ---")
	var economia: Node = get_root().get_node_or_null("EconomyManager")
	if economia == null:
		_ok(false, "o autoload EconomyManager deveria existir no ambiente de teste")
		return
	var original: float = economia.multiplicador_cura
	var jogador := _novo_jogador()

	economia.multiplicador_cura = 1.0
	jogador.receber_dano(80.0)
	_aprox(20.0, jogador.curar(20.0), 0.001, "sem punicao a cura e integral")

	economia.multiplicador_cura = 0.5
	jogador.receber_dano(10.0)
	_aprox(10.0, jogador.curar(20.0), 0.001, "punicao de cura reduz a cura efetiva a 50%")

	# Piso: mesmo com um multiplicador corrompido, a cura nunca desaba a zero.
	economia.multiplicador_cura = 0.01
	jogador.receber_dano(10.0)
	_aprox(20.0 * Onda2Curves.PISO_CURA, jogador.curar(20.0), 0.001,
		"a cura efetiva respeita o piso de 25%")

	economia.multiplicador_cura = original
	jogador.free()

func _testar_queda_e_renascimento() -> void:
	print("\n--- Teste 5: queda e renascimento (sem game over) ---")
	var economia: Node = get_root().get_node_or_null("EconomyManager")
	var jogador := _novo_jogador()
	var quedas: Array = [0]
	var nascimentos: Array = [0]
	jogador.caiu.connect(func() -> void: quedas[0] += 1)
	jogador.renasceu.connect(func() -> void: nascimentos[0] += 1)

	var ouro_antes: int = economia.obter_ouro()
	var nivel_antes: int = economia.obter_nivel()
	var dano_upgrade_antes: int = economia.obter_nivel_dano()

	jogador.receber_dano(100000.0)
	_ok(jogador.esta_caido(), "jogador cai ao zerar a vida")
	_igual(1, quedas[0], "sinal de queda emitido uma vez")

	jogador.avancar_tempo(Onda2Curves.TEMPO_RENASCIMENTO * 0.5)
	_ok(jogador.esta_caido(), "continua caido antes do tempo")

	jogador.avancar_tempo(Onda2Curves.TEMPO_RENASCIMENTO)
	_ok(not jogador.esta_caido(), "renasce sozinho depois do tempo")
	_igual(1, nascimentos[0], "sinal de renascimento emitido")
	_aprox(jogador.vida_maxima, jogador.vida_atual, 0.001, "renasce com a vida cheia")

	_igual(ouro_antes, economia.obter_ouro(), "nao perde ouro")
	_igual(nivel_antes, economia.obter_nivel(), "nao perde nivel")
	_igual(dano_upgrade_antes, economia.obter_nivel_dano(), "nao perde upgrades")

	# Sem softlock: depois de renascer o jogador volta a receber dano normalmente.
	jogador.receber_dano(10.0)
	_aprox(jogador.vida_maxima - 10.0, jogador.vida_atual, 0.001, "volta a jogar apos renascer")
	jogador.free()

func _testar_veneno_stacks() -> void:
	print("\n--- Teste 6: stacks de veneno ---")
	var combat := _novo_combat()
	var veneno := _novo_veneno()
	veneno.definir_alvo(combat)
	var sinais: Array = [0]
	veneno.stacks_alteradas.connect(func(_s: int) -> void: sinais[0] += 1)

	_igual(0, veneno.aplicar_stacks(0), "zero stacks e ignorado")
	_igual(0, veneno.aplicar_stacks(-3), "stacks negativos ignorados")
	_igual(0, veneno.obter_stacks(), "nada foi aplicado")
	_igual(0, sinais[0], "entrada invalida nao emite sinal")

	_igual(3, veneno.aplicar_stacks(3), "aplica 3 stacks")
	_igual(1, sinais[0], "sinal emitido")
	_igual(2, veneno.aplicar_stacks(1000), "o excedente e cortado no limite")
	_igual(Onda2Curves.VENENO_STACKS_MAX, veneno.obter_stacks(), "limite de stacks respeitado")
	_igual(0, veneno.aplicar_stacks(1), "no limite nao adiciona nem transborda")

	veneno.limpar()
	_igual(0, veneno.obter_stacks(), "limpar zera as stacks")
	_igual(3, sinais[0], "limpar emite sinal")
	combat.free()
	veneno.free()

func _testar_veneno_ticks() -> void:
	print("\n--- Teste 7: ticks de veneno deterministicos ---")
	var combat := _novo_combat()
	var veneno := _novo_veneno()
	veneno.definir_alvo(combat)
	var ticks: Array = []
	veneno.tick_aplicado.connect(func(dano: float, bloqueado: bool) -> void:
		ticks.append([dano, bloqueado])
	)

	veneno.definir_dano_por_stack(3.0)
	veneno.aplicar_stacks(2)
	combat.vida_atual = 1000.0
	var vida_inicial: float = combat.vida_atual

	veneno.avancar_tempo(Onda2Curves.VENENO_INTERVALO_TICK * 0.5)
	_igual(0, ticks.size(), "nao ticka antes do intervalo")
	veneno.avancar_tempo(Onda2Curves.VENENO_INTERVALO_TICK * 0.5)
	_igual(1, ticks.size(), "um tick por intervalo")
	_aprox(vida_inicial - 6.0, combat.vida_atual, 0.001, "dano do tick = stacks * dano por stack")

	veneno.avancar_tempo(Onda2Curves.VENENO_INTERVALO_TICK * 2.0)
	_igual(3, ticks.size(), "dois intervalos completos = dois ticks")
	_aprox(vida_inicial - 18.0, combat.vida_atual, 0.001, "dano acumulado deterministico")

	# Inimigo derrotado: o veneno para de tickar (sem reemitir a derrota).
	var derrotas: Array = [0]
	combat.inimigo_derrotado.connect(func(_r: int) -> void: derrotas[0] += 1)
	combat.vida_atual = 1.0
	veneno.avancar_tempo(Onda2Curves.VENENO_INTERVALO_TICK)
	_igual(1, derrotas[0], "a derrota e anunciada uma vez")
	veneno.avancar_tempo(Onda2Curves.VENENO_INTERVALO_TICK * 3.0)
	_igual(1, derrotas[0], "o veneno nao repete a derrota")

	combat.free()
	veneno.free()

func _testar_veneno_imunidade() -> void:
	print("\n--- Teste 8: Monolito Vitreo torna o veneno ineficaz ---")
	var combat := _novo_combat()
	var veneno := _novo_veneno()
	veneno.definir_alvo(combat)
	var bloqueados: Array = [0]
	var aplicados: Array = [0]
	veneno.tick_aplicado.connect(func(_dano: float, bloqueado: bool) -> void:
		if bloqueado:
			bloqueados[0] += 1
		else:
			aplicados[0] += 1
	)

	var variante: Variant = load("res://scripts/game/EnemyVariant.gd")
	combat.aplicar_variante(variante.criar("veneno"))
	_ok(combat.eh_imune_veneno(), "o Combat fica imune a DoT com o Monolito")

	veneno.definir_dano_por_stack(5.0)
	veneno.aplicar_stacks(3)
	var vida_antes: float = combat.vida_atual
	veneno.avancar_tempo(Onda2Curves.VENENO_INTERVALO_TICK)
	_aprox(vida_antes, combat.vida_atual, 0.001, "o veneno NAO causa dano durante a imunidade")
	_igual(1, bloqueados[0], "o tick e reportado como bloqueado")
	_igual(0, aplicados[0], "nenhum tick aplicado")
	_igual(3, veneno.obter_stacks(), "as stacks continuam contadas")

	combat.remover_variante()
	veneno.avancar_tempo(Onda2Curves.VENENO_INTERVALO_TICK)
	_ok(combat.vida_atual < vida_antes, "sem a imunidade o veneno volta a causar dano")
	combat.free()
	veneno.free()

func _testar_veneno_sem_alvo() -> void:
	print("\n--- Teste 9: veneno sem alvo nao quebra ---")
	var veneno := _novo_veneno()
	veneno.aplicar_stacks(2)
	veneno.avancar_tempo(Onda2Curves.VENENO_INTERVALO_TICK * 3.0)
	_igual(2, veneno.obter_stacks(), "as stacks permanecem sem alvo")
	veneno.free()

# -----------------------------------------------------------------------------
# Auxiliares
# -----------------------------------------------------------------------------

func _novo_jogador() -> Node:
	var jogador: Node = load("res://scripts/game/Jogador.gd").new()
	get_root().add_child(jogador)
	jogador.set_process(false)
	return jogador

func _novo_veneno() -> Node:
	var veneno: Node = load("res://scripts/game/Veneno.gd").new()
	get_root().add_child(veneno)
	veneno.set_process(false)
	return veneno

func _novo_combat() -> Node:
	var combat: Node = load("res://scripts/game/Combat.gd").new()
	get_root().add_child(combat)
	combat.vida_atual = combat.vida_maxima
	return combat

# -----------------------------------------------------------------------------
# Asserções
# -----------------------------------------------------------------------------

func _ok(condicao: bool, mensagem: String) -> void:
	if condicao:
		_passou += 1
		print("  [OK] %s" % mensagem)
	else:
		_falhou += 1
		print("  [FALHOU] %s" % mensagem)

func _igual(esperado, obtido, mensagem: String) -> void:
	if esperado == obtido:
		_passou += 1
		print("  [OK] %s" % mensagem)
	else:
		_falhou += 1
		print("  [FALHOU] %s - Esperado: %s, Obtido: %s" % [mensagem, str(esperado), str(obtido)])

func _aprox(esperado: float, obtido: float, tolerancia: float, mensagem: String) -> void:
	if absf(esperado - obtido) <= tolerancia:
		_passou += 1
		print("  [OK] %s" % mensagem)
	else:
		_falhou += 1
		print("  [FALHOU] %s - Esperado: %s (+/- %s), Obtido: %s" % [mensagem, str(esperado), str(tolerancia), str(obtido)])

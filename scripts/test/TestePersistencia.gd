extends Node

# Testes automatizados de persistência e recompensa offline (M2)
# Execute com: Godot.exe --headless -s scripts/test/TestePersistencia.gd

var testes_passaram: int = 0
var testes_falharam: int = 0

func _ready() -> void:
	print("=== INICIANDO TESTES DE PERSISTÊNCIA E OFFLINE (M2) ===")
	
	# Teste 1: SaveSystem.salvar() e carregar()
	testar_salvar_carregar()
	
	# Teste 2: OfflineReward com ouro_por_segundo do jogador
	testar_recompensa_offline()
	
	# Teste 3: Combat recompensa linear e nível inteiro
	testar_combat_e_nivel()
	
	# Teste 4: Validação de sanidade do SaveSystem
	testar_validacao_sanidade()
	
	# Teste 5: resetar() remove o arquivo
	testar_resetar()
	
	print("=== RESULTADO FINAL ===")
	print("Testes passaram: %d" % testes_passaram)
	print("Testes falharam: %d" % testes_falharam)
	
	if testes_falharam > 0:
		print("FALHA: Alguns testes não passaram!")
		quit(1)
	else:
		print("SUCESSO: Todos os testes passaram!")
		quit(0)

func testar_salvar_carregar() -> void:
	print("\n--- Teste 1: SaveSystem.salvar() e carregar() ---")
	
	var save = SaveSystem
	
	# Define valores conhecidos
	save.ouro = 1500
	save.nivel = 16
	save.ouro_por_segundo = 5.5
	save.dano_clique = 8
	save.nivel_ops = 3
	save.nivel_dano = 2
	save.timestamp_saida = 0
	save.salvar()
	
	# Cria nova instância para testar carregamento
	var save2 = SaveSystem.new()
	save2.carregar()
	
	assert_equal(save2.ouro, 1500, "ouro salvo/carregado")
	assert_equal(save2.nivel, 16, "nivel salvo/carregado")
	assert_equal(save2.ouro_por_segundo, 5.5, "ouro_por_segundo salvo/carregado")
	assert_equal(save2.dano_clique, 8, "dano_clique salvo/carregado (B-01)")
	assert_equal(save2.nivel_ops, 3, "nivel_ops salvo/carregado (B-04)")
	assert_equal(save2.nivel_dano, 2, "nivel_dano salvo/carregado (B-04)")
	assert_equal(save2.save_version, 1, "save_version presente (B-07)")
	
	print("Teste 1: PASSOU")

func testar_recompensa_offline() -> void:
	print("\n--- Teste 2: OfflineReward com ouro_por_segundo do jogador ---")
	
	var recompensa = OfflineReward.new()
	
	# Teste B-02: recompensa usa ouro_por_segundo do jogador (não hardcoded 1.0)
	var com_upgrades = recompensa.calcular_recompensa(0, 5.0, 3600)  # 5.0 ouro/s, 1 hora offline
	var sem_upgrades = recompensa.calcular_recompensa(0, 1.0, 3600)  # 1.0 ouro/s, 1 hora offline
	
	assert_equal(com_upgrades, 14400, "recompensa com 5.0 ouro/s = 5*3600*0.8 = 14400 (B-02)")
	assert_equal(sem_upgrades, 2880, "recompensa com 1.0 ouro/s = 1*3600*0.8 = 2880 (B-02)")
	assert_true(com_upgrades > sem_upgrades, "recompensa com upgrades deve ser maior que sem upgrades (B-02)")
	
	# Teste B-06: tempo injetável para testes determinísticos
	var tempo_injetado = recompensa.calcular_recompensa(0, 2.0, 1800)  # 30 min
	var tempo_sistema = recompensa.calcular_recompensa(0, 2.0)  # usa tempo real (não determinístico, apenas não deve travar)
	assert_equal(tempo_injetado, 2880, "recompensa com tempo injetado = 2*1800*0.8 = 2880 (B-06)")
	
	# Teste: timestamp futuro retorna 0
	var futuro = recompensa.calcular_recompensa(Time.get_unix_time_from_system() + 86400, 5.0)
	assert_equal(futuro, 0, "timestamp futuro retorna 0")
	
	# Teste: teto de 24h
	var limite = recompensa.calcular_recompensa(0, 10.0, 200000)  # mais de 24h
	assert_equal(limite, 69120, "teto 24h: 10*86400*0.8 = 69120")
	
	print("Teste 2: PASSOU")

func testar_combat_e_nivel() -> void:
	print("\n--- Teste 3: Combat recompensa linear e nível inteiro ---")
	
	var combat = Combat.new()
	combat._ready()
	
	# Teste B-09: recompensa linear (não quadrática)
	combat.inimigo_numero = 10
	combat.reiniciar_inimigo()
	var recompensa = combat.obter_recompensa()
	assert_equal(recompensa, 35, "inimigo 10: recompensa linear = 5 + 10*3 = 35 (B-09)")
	
	# Teste B-03: nível retorna int
	var nivel_100 = combat.calcular_nivel(100)
	var nivel_150 = combat.calcular_nivel(150)
	var nivel_99 = combat.calcular_nivel(99)
	assert_equal(nivel_100, 2, "ouro 100 -> nível 2 (int)")
	assert_equal(nivel_150, 2, "ouro 150 -> nível 2 (int)")
	assert_equal(nivel_99, 1, "ouro 99 -> nível 1 (int)")
	assert_true(is_instance_of(nivel_150, int), "calcular_nivel retorna int, não float (B-03)")
	
	# Teste: vida não fica negativa
	combat.vida_atual = 5
	combat.aplicar_dano(100)
	assert_equal(combat.vida_atual, 0, "vida não fica negativa após dano excessivo")
	assert_true(combat.inimigo_derrotado(), "inimigo derrotado quando vida <= 0")
	
	print("Teste 3: PASSOU")

func testar_validacao_sanidade() -> void:
	print("\n--- Teste 4: Validação de sanidade do SaveSystem ---")
	
	var save = SaveSystem
	
	# Teste B-07: valores inválidos são corrigidos ao carregar
	save.ouro = -100
	save.nivel = 0
	save.ouro_por_segundo = -5.0
	save.dano_clique = 0
	save.timestamp_saida = -500
	save.salvar()
	
	var save2 = SaveSystem.new()
	save2.carregar()
	
	assert_equal(save2.ouro, 0, "ouro negativo corrigido para 0 (B-07)")
	assert_equal(save2.nivel, 1, "nivel < 1 corrigido para 1 (B-07)")
	assert_equal(save2.ouro_por_segundo, 1.0, "ouro_por_segundo <= 0 corrigido para 1.0 (B-07)")
	assert_equal(save2.dano_clique, 1, "dano_clique < 1 corrigido para 1 (B-07)")
	assert_equal(save2.timestamp_saida, 0, "timestamp_saida < 0 corrigido para 0 (B-07)")
	
	print("Teste 4: PASSOU")

func testar_resetar() -> void:
	print("\n--- Teste 5: resetar() remove o arquivo ---")
	
	var save = SaveSystem
	save.ouro = 999
	save.salvar()
	
	assert_true(FileAccess.exists("user://save.json"), "arquivo existe antes do resetar")
	
	save.resetar()
	
	assert_false(FileAccess.exists("user://save.json"), "arquivo removido após resetar() (B-08)")
	
	print("Teste 5: PASSOU")

func assert_equal(valor_esperado, valor_atual, mensagem: String) -> void:
	if valor_esperado == valor_atual:
		testes_passaram += 1
		print("  ✓ %s" % mensagem)
	else:
		testes_falharam += 1
		print("  ✗ %s - Esperado: %s, Obtido: %s" % [mensagem, str(valor_esperado), str(valor_atual)])

func assert_true(condicao: bool, mensagem: String) -> void:
	if condicao:
		testes_passaram += 1
		print("  ✓ %s" % mensagem)
	else:
		testes_falharam += 1
		print("  ✗ %s - Condição falsa" % mensagem)

func assert_false(condicao: bool, mensagem: String) -> void:
	if not condicao:
		testes_passaram += 1
		print("  ✓ %s" % mensagem)
	else:
		testes_falharam += 1
		print("  ✗ %s - Condição verdadeira (esperava falso)" % mensagem)

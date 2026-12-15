extends Node

var resultado: String = ""
var testes_passaram: int = 0
var testes_falharam: int = 0

func _ready() -> void:
	resultado += "=== TESTES DE PERSISTÊNCIA E OFFLINE (M2) ===\n"
	
	testar_salvar_carregar()
	testar_recompensa_offline()
	testar_combat_e_nivel()
	testar_validacao_sanidade()
	testar_resetar()
	
	resultado += "\n=== RESULTADO ===\n"
	resultado += "Passaram: %d\n" % testes_passaram
	resultado += "Falharam: %d\n" % testes_falharam
	
	var caminho_resultado = "C:/Users/Júlia Boelter/Documents/Projeto Padrão/Jogo cliker/test_resultado.txt"
	var arquivo = FileAccess.open(caminho_resultado, FileAccess.WRITE)
	if arquivo:
		arquivo.store_string(resultado)
		arquivo.close()
	
	print(resultado)
	
	if testes_falharam > 0:
		quit(1)
	else:
		quit(0)

func testar_salvar_carregar() -> void:
	resultado += "\n--- Teste 1: SaveSystem.salvar() e carregar() ---\n"
	var save = SaveSystem
	save.ouro = 1500
	save.nivel = 16
	save.ouro_por_segundo = 5.5
	save.dano_clique = 8
	save.nivel_ops = 3
	save.nivel_dano = 2
	save.timestamp_saida = 0
	save.salvar()
	
	var save2 = SaveSystem.new()
	save2.carregar()
	
	assert_equal(save2.ouro, 1500, "ouro salvo/carregado")
	assert_equal(save2.nivel, 16, "nivel salvo/carregado")
	assert_equal(save2.ouro_por_segundo, 5.5, "ouro_por_segundo salvo/carregado")
	assert_equal(save2.dano_clique, 8, "dano_clique salvo/carregado (B-01)")
	assert_equal(save2.nivel_ops, 3, "nivel_ops salvo/carregado (B-04)")
	assert_equal(save2.nivel_dano, 2, "nivel_dano salvo/carregado (B-04)")
	assert_equal(save2.save_version, 1, "save_version presente (B-07)")
	resultado += "Teste 1: PASSOU\n"

func testar_recompensa_offline() -> void:
	resultado += "\n--- Teste 2: OfflineReward com ouro_por_segundo do jogador ---\n"
	var recompensa = OfflineReward.new()
	
	var com_upgrades = recompensa.calcular_recompensa(0, 5.0, 3600)
	var sem_upgrades = recompensa.calcular_recompensa(0, 1.0, 3600)
	
	assert_equal(com_upgrades, 14400, "recompensa com 5.0 ouro/s = 14400 (B-02)")
	assert_equal(sem_upgrades, 2880, "recompensa com 1.0 ouro/s = 2880 (B-02)")
	assert_true(com_upgrades > sem_upgrades, "recompensa com upgrades > sem upgrades (B-02)")
	
	var tempo_injetado = recompensa.calcular_recompensa(0, 2.0, 1800)
	assert_equal(tempo_injetado, 2880, "recompensa com tempo injetado = 2880 (B-06)")
	
	var futuro = recompensa.calcular_recompensa(Time.get_unix_time_from_system() + 86400, 5.0)
	assert_equal(futuro, 0, "timestamp futuro retorna 0")
	
	var limite = recompensa.calcular_recompensa(0, 10.0, 200000)
	assert_equal(limite, 69120, "teto 24h = 69120")
	
	resultado += "Teste 2: PASSOU\n"

func testar_combat_e_nivel() -> void:
	resultado += "\n--- Teste 3: Combat recompensa linear e nível inteiro ---\n"
	var combat = Combat.new()
	combat._ready()
	
	combat.inimigo_numero = 10
	combat.reiniciar_inimigo()
	var recompensa = combat.obter_recompensa()
	assert_equal(recompensa, 35, "inimigo 10: recompensa linear = 35 (B-09)")
	
	assert_equal(combat.calcular_nivel(100), 2, "ouro 100 -> nível 2")
	assert_equal(combat.calcular_nivel(150), 2, "ouro 150 -> nível 2")
	assert_equal(combat.calcular_nivel(99), 1, "ouro 99 -> nível 1")
	assert_true(is_instance_of(combat.calcular_nivel(150), int), "calcular_nivel retorna int (B-03)")
	
	combat.vida_atual = 5
	combat.aplicar_dano(100)
	assert_equal(combat.vida_atual, 0, "vida não fica negativa")
	assert_true(combat.inimigo_derrotado(), "inimigo derrotado quando vida <= 0")
	
	resultado += "Teste 3: PASSOU\n"

func testar_validacao_sanidade() -> void:
	resultado += "\n--- Teste 4: Validação de sanidade do SaveSystem ---\n"
	var save = SaveSystem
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
	
	resultado += "Teste 4: PASSOU\n"

func testar_resetar() -> void:
	resultado += "\n--- Teste 5: resetar() remove o arquivo ---\n"
	var save = SaveSystem
	save.ouro = 999
	save.salvar()
	assert_true(FileAccess.exists("user://save.json"), "arquivo existe antes do resetar")
	save.resetar()
	assert_false(FileAccess.exists("user://save.json"), "arquivo removido após resetar() (B-08)")
	resultado += "Teste 5: PASSOU\n"

func assert_equal(valor_esperado, valor_atual, mensagem: String) -> void:
	if valor_esperado == valor_atual:
		testes_passaram += 1
		resultado += "  ✓ %s\n" % mensagem
	else:
		testes_falharam += 1
		resultado += "  ✗ %s - Esperado: %s, Obtido: %s\n" % [mensagem, str(valor_esperado), str(valor_atual)]

func assert_true(condicao: bool, mensagem: String) -> void:
	if condicao:
		testes_passaram += 1
		resultado += "  ✓ %s\n" % mensagem
	else:
		testes_falharam += 1
		resultado += "  ✗ %s\n" % mensagem

func assert_false(condicao: bool, mensagem: String) -> void:
	if not condicao:
		testes_passaram += 1
		resultado += "  ✓ %s\n" % mensagem
	else:
		testes_falharam += 1
		resultado += "  ✗ %s\n" % mensagem

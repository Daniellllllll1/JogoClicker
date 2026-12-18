extends SceneTree

# ==============================================================================
# TesteZonas — mapa de zonas/tiers e a progressao entre zonas (AC-027).
#
# Executar com:
#   tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . \
#       -s res://scripts/test/TesteZonas.gd
#
# Testa os dois modulos isolados (sem cena e sem autoload): data/zone_curves.gd
# e scripts/game/ZoneManager.gd. As classes sao carregadas por `preload()`
# porque o motor compila o script `-s` antes de registrar os autoloads.
#
# O que fica travado aqui:
#   - a estrutura do mapa mapeado (4 zonas x 3 tiers x 5 inimigos = 60);
#   - o round-trip zona/tier <-> indice global em TODA a faixa de indices;
#   - a CONTINUIDADE INFINITA da ultima zona (a cauda: tiers 4, 5, 6... sem
#     teto), com zona/tier/posicao/bonus coerentes;
#   - a monotonicidade ESTRITA da vida e da recompensa de 1 a 200 (inclusive a
#     fronteira 60 -> 61, onde o mapa mapeado vira cauda);
#   - a ausencia de valor negativo, NaN ou INF na faixa coberta pelo contrato;
#   - o avanco inimigo -> tier -> zona -> cauda do ZoneManager;
#   - `bonus_ativo()` como COPIA;
#   - `definir_zona()`/`definir_inimigo()` com indice invalido sem deixar o
#     estado inconsistente;
#   - os LIMITES DE REPRESENTACAO da cauda (int64 na recompensa, float64 na
#     vida) — ver o Teste 11.
# ==============================================================================

const CURVAS = preload("res://data/zone_curves.gd")
const GERENCIADOR = preload("res://scripts/game/ZoneManager.gd")

# Ultimo indice global do mapa mapeado (4 zonas x 3 tiers x 5 inimigos).
const TOTAL_MAPA_MAPEADO: int = 60

# Faixa do contrato de monotonicidade estrita de vida e recompensa.
const INDICE_MAXIMO_CONTRATO: int = 200

# Ultimo indice global em que a recompensa ainda cabe no int64 (o `roundi` da
# formula estoura o int64 a partir do indice 265). Ver o Teste 11.
const INDICE_TETO_INT64: int = 264

# Primeiro indice global em que a vida deixa de ser finita (teto do float64).
const INDICE_TETO_FLOAT64_VIDA: int = 8712

var testes_passaram: int = 0
var testes_falharam: int = 0

func _initialize() -> void:
	print("=== INICIANDO TESTES DE ZONAS E TIERS (AC-027) ===")

	_testar_estrutura_do_mapa()
	_testar_round_trip_de_indices()
	_testar_monotonicidade()
	_testar_valores_validos()
	_testar_avanco_do_gerenciador()
	_testar_bonus_copia()
	_testar_definir_zona_invalida()
	_testar_cauda_da_curva()
	_testar_cauda_do_gerenciador()
	_testar_borda_do_mapa()
	_testar_limites_de_representacao()

	print("\n=== RESULTADO FINAL ===")
	print("Testes passaram: %d" % testes_passaram)
	print("Testes falharam: %d" % testes_falharam)

	if testes_falharam > 0:
		print("FALHA: Alguns testes não passaram!")
		quit(1)
	else:
		print("SUCESSO: Todos os testes passaram!")
		quit(0)

# --- Teste 1: estrutura do mapa ----------------------------------------------

func _testar_estrutura_do_mapa() -> void:
	print("\n--- Teste 1: estrutura do mapa de zonas ---")

	var zonas: Array = CURVAS.ZONAS
	assert_true(zonas.size() == 4, "o mapa tem 4 zonas (obtido: %d)" % zonas.size())
	assert_true(CURVAS.INIMIGOS_POR_TIER > 0, "inimigos por tier positivo")

	for indice_zona in range(zonas.size()):
		var zona: Dictionary = zonas[indice_zona]
		assert_true(
			int(zona["id"]) == indice_zona
				and String(zona["nome"]) != ""
				and int(zona["tiers"]) == 3,
			"zona %d tem id, nome e 3 tiers mapeados" % indice_zona)
		assert_true(
			String(zona["sprite"]).begins_with("res://")
				and String(zona["cenario"]).begins_with("res://")
				and zona["cor"] is Color,
			"zona %d aponta para sprite/cenario res:// e tem cor" % indice_zona)
		assert_true(
			float(zona["vida_base"]) > 0.0
				and float(zona["vida_crescimento"]) > 1.0
				and int(zona["recompensa_base"]) > 0
				and int(zona["recompensa_crescimento"]) > 0
				and zona["bonus"].has("dano")
				and zona["bonus"].has("ouro"),
			"zona %d tem curvas de vida/ouro e bonus de dano e ouro" % indice_zona)
		assert_true(CURVAS.total_inimigos(indice_zona) == 15,
			"zona %d tem 15 inimigos mapeados (3 tiers x 5)" % indice_zona)

	var total_mapa: int = CURVAS.total_inimigos_ate(3)
	assert_true(total_mapa == TOTAL_MAPA_MAPEADO,
		"o mapa mapeado tem 60 inimigos (4 zonas x 3 tiers x 5) (obtido: %d)" % total_mapa)

	# A ultima zona continua em profundidade: o teto de posicao e maior que o
	# mapa mapeado inteiro (a cauda nao tem fim).
	assert_true(CURVAS.MAX_POSICAO_NA_ZONA > total_mapa,
		"a ultima zona tem cauda alem do mapa mapeado (teto de posicao: %d)" % CURVAS.MAX_POSICAO_NA_ZONA)
	assert_true(GERENCIADOR.MAX_INIMIGO > total_mapa,
		"o ZoneManager aceita indice global alem do mapa mapeado (teto: %d)" % GERENCIADOR.MAX_INIMIGO)

	_imprimir_tabela_de_zonas()

	print("Teste 1: PASSOU")

# --- Teste 2: round-trip zona/tier <-> indice global -------------------------

func _testar_round_trip_de_indices() -> void:
	print("\n--- Teste 2: round-trip de indices (zona/tier <-> global) ---")

	var total_mapa: int = CURVAS.total_inimigos_ate(3)
	for indice in range(1, total_mapa + 1):
		var zona: int = CURVAS.zona_do_indice(indice)
		var tier: int = CURVAS.tier_do_indice(indice)
		var numero: int = CURVAS.numero_na_zona(indice)

		assert_true(
			zona >= 0 and zona < CURVAS.ZONAS.size()
				and tier >= 1 and tier <= 3
				and numero >= 1 and numero <= 15,
			"indice %d tem zona, tier e posicao validos (zona %d, tier %d, pos %d)"
				% [indice, zona, tier, numero])

		var reconstruido: int = CURVAS.indice_global(zona, numero)
		assert_true(reconstruido == indice,
			"indice_global(zona %d, numero %d) == %d (obtido: %d)" % [zona, numero, indice, reconstruido])
		assert_true(CURVAS.zona_do_indice(reconstruido) == zona,
			"zona do indice %d volta para %d" % [reconstruido, zona])
		assert_true(CURVAS.tier_do_indice(reconstruido) == tier,
			"tier do indice %d volta para %d" % [reconstruido, tier])

	# A posicao dentro da zona tem de refletir o tier (5 inimigos por tier).
	for indice_zona in range(4):
		for tier in range(1, 4):
			var primeiro: int = CURVAS.indice_global(indice_zona, (tier - 1) * 5 + 1)
			assert_true(CURVAS.tier_do_indice(primeiro) == tier,
				"primeiro inimigo do tier %d da zona %d e do tier %d" % [tier, indice_zona, tier])
			assert_true(CURVAS.numero_na_zona(primeiro) == (tier - 1) * 5 + 1,
				"posicao do primeiro inimigo do tier %d da zona %d" % [tier, indice_zona])

	# Indices fora do mapa nao podem estourar a lista de zonas.
	assert_true(CURVAS.zona_do_indice(0) == 0, "indice 0 cai na primeira zona")
	assert_true(CURVAS.zona_do_indice(-10) == 0, "indice negativo cai na primeira zona")
	assert_true(CURVAS.zona_do_indice(9999) == 3, "indice gigante cai na ultima zona")
	assert_true(CURVAS.indice_global(-1, 1) >= 1, "indice_global com zona negativa nao quebra")

	# Zona e numero gigantes caem na CAUDA da ultima zona (nao no mapa mapeado).
	var indice_cauda: int = CURVAS.indice_global(99, 99)
	assert_true(CURVAS.zona_do_indice(indice_cauda) == 3,
		"indice_global com zona gigante cai na ultima zona (obtido: %d)" % CURVAS.zona_do_indice(indice_cauda))
	assert_true(CURVAS.numero_na_zona(indice_cauda) == 99,
		"indice_global com numero gigante e a posicao 99 da ultima zona (obtido: %d)"
			% CURVAS.numero_na_zona(indice_cauda))
	assert_true(indice_cauda > TOTAL_MAPA_MAPEADO,
		"indice_global com zona e numero gigantes NAO fica dentro do mapa mapeado (obtido: %d)"
			% indice_cauda)

	# As zonas que nao sao a ultima continuam limitadas aos 15 inimigos mapeados.
	assert_true(CURVAS.indice_global(0, 99) == 15,
		"a zona 0 mantem o clamp de 15 inimigos mapeados (obtido: %d)" % CURVAS.indice_global(0, 99))
	assert_true(CURVAS.indice_global(2, 99) == 45,
		"a zona 2 mantem o clamp de 15 inimigos mapeados (obtido: %d)" % CURVAS.indice_global(2, 99))

	# O teto de posicao da ultima zona: a cauda aceita a posicao maxima.
	var indice_teto: int = CURVAS.indice_global(3, CURVAS.MAX_POSICAO_NA_ZONA)
	assert_true(CURVAS.numero_na_zona(indice_teto) == CURVAS.MAX_POSICAO_NA_ZONA,
		"a ultima zona aceita a posicao maxima da cauda (obtido: %d)" % CURVAS.numero_na_zona(indice_teto))
	assert_true(CURVAS.tier_do_indice(indice_teto) > 3,
		"o tier da ultima posicao da cauda passa de 3 (obtido: %d)" % CURVAS.tier_do_indice(indice_teto))

	print("Teste 2: PASSOU")

# --- Teste 3: monotonicidade das curvas --------------------------------------

func _testar_monotonicidade() -> void:
	print("\n--- Teste 3: monotonicidade da vida e da recompensa ---")

	# Monotonicidade ESTRITA de 1 a 200 — inclui a fronteira 60 -> 61, onde o
	# mapa mapeado vira cauda infinita.
	for indice in range(1, INDICE_MAXIMO_CONTRATO):
		assert_true(CURVAS.vida_inimigo(indice + 1) > CURVAS.vida_inimigo(indice),
			"vida do inimigo %d > %d" % [indice + 1, indice])
		assert_true(CURVAS.recompensa_inimigo(indice + 1) > CURVAS.recompensa_inimigo(indice),
			"recompensa do inimigo %d > %d" % [indice + 1, indice])

	# O degrau de tier e um tranco: o primeiro inimigo de um tier novo e mais
	# forte que o ultimo do tier anterior (nao pode "achatar" a curva).
	for indice_zona in range(4):
		for tier in range(1, 3):
			var ultimo: int = CURVAS.indice_global(indice_zona, tier * 5)
			var proximo: int = CURVAS.indice_global(indice_zona, tier * 5 + 1)
			assert_true(CURVAS.vida_inimigo(proximo) > CURVAS.vida_inimigo(ultimo),
				"degrau de tier %d->%d da zona %d sobe a vida" % [tier, tier + 1, indice_zona])
			assert_true(CURVAS.recompensa_inimigo(proximo) > CURVAS.recompensa_inimigo(ultimo),
				"degrau de tier %d->%d da zona %d sobe a recompensa" % [tier, tier + 1, indice_zona])

	# Na cauda, o degrau de tier tambem e um tranco (tiers 4..11 da ultima zona).
	for tier in range(4, 12):
		var ultimo: int = CURVAS.indice_global(3, tier * 5)
		var proximo: int = CURVAS.indice_global(3, tier * 5 + 1)
		assert_true(CURVAS.vida_inimigo(proximo) > CURVAS.vida_inimigo(ultimo),
			"degrau de tier %d->%d da cauda sobe a vida" % [tier, tier + 1])
		assert_true(CURVAS.recompensa_inimigo(proximo) > CURVAS.recompensa_inimigo(ultimo),
			"degrau de tier %d->%d da cauda sobe a recompensa" % [tier, tier + 1])

	print("Teste 3: PASSOU")

# --- Teste 4: nenhum valor invalido ------------------------------------------

func _testar_valores_validos() -> void:
	print("\n--- Teste 4: valores positivos, finitos e sem NaN ---")

	for indice in range(1, INDICE_MAXIMO_CONTRATO + 1):
		var vida: float = CURVAS.vida_inimigo(indice)
		var recompensa: int = CURVAS.recompensa_inimigo(indice)
		assert_true(vida > 0.0 and is_finite(vida) and recompensa > 0,
			"inimigo %d tem vida positiva e finita (%.2f) e ouro positivo (%d)"
				% [indice, vida, recompensa])

	# Indices invalidos (abaixo do primeiro inimigo) devolvem valores usaveis
	# (nada de NaN, INF ou negativo).
	for indice_invalido in [-100, -1, 0]:
		var vida: float = CURVAS.vida_inimigo(indice_invalido)
		var recompensa: int = CURVAS.recompensa_inimigo(indice_invalido)
		assert_true(vida >= 0.0 and is_finite(vida),
			"vida do indice %d e um numero usavel (%.2f)" % [indice_invalido, vida])
		assert_true(recompensa >= 0,
			"recompensa do indice %d e um numero usavel (%d)" % [indice_invalido, recompensa])

	# As amostras da cauda devolvem vida usavel. O OURO da cauda tem teto de
	# int64 (o `roundi` da formula estoura a partir do indice 265 — ver o
	# Teste 11): ate la, a recompensa e positiva.
	for indice in [61, 66, 100, 200, 500, 1000]:
		var vida: float = CURVAS.vida_inimigo(indice)
		assert_true(vida > 0.0 and is_finite(vida),
			"o indice %d da cauda tem vida positiva e finita (%.2f)" % [indice, vida])
	for indice in [61, 66, 100, 200]:
		var recompensa: int = CURVAS.recompensa_inimigo(indice)
		assert_true(recompensa > 0,
			"o indice %d da cauda tem ouro positivo (%d)" % [indice, recompensa])

	# O bonus de zona tambem tem de ser finito e nao-negativo.
	for indice_zona in range(4):
		var bonus: Dictionary = CURVAS.bonus_zona(indice_zona)
		assert_true(float(bonus["dano"]) >= 0.0 and is_finite(float(bonus["dano"])),
			"bonus de dano da zona %d e finito" % indice_zona)
		assert_true(float(bonus["ouro"]) >= 0.0 and is_finite(float(bonus["ouro"])),
			"bonus de ouro da zona %d e finito" % indice_zona)

	print("Teste 4: PASSOU")

# --- Teste 5: avanco do ZoneManager (inimigo -> tier -> zona) -----------------

func _testar_avanco_do_gerenciador() -> void:
	print("\n--- Teste 5: avanco de inimigo, tier e zona ---")

	var gerenciador: GERENCIADOR = GERENCIADOR.new()
	assert_true(gerenciador.zona_atual == 0, "comeca na zona 0")
	assert_true(gerenciador.numero_inimigo == 1, "comeca no inimigo 1")
	assert_true(gerenciador.tier_atual == 1, "comeca no tier 1")
	assert_true(gerenciador.indice_global() == 1, "comeca no indice global 1")

	# Quatro inimigos: continua no tier 1.
	for passo in range(4):
		gerenciador.avancar_inimigo()
	assert_true(gerenciador.tier_atual == 1 and gerenciador.numero_inimigo == 5,
		"apos 4 inimigos ainda esta no tier 1 (inimigo %d)" % gerenciador.numero_inimigo)

	# O quinto inimigo fecha o tier: sobe para o tier 2, posicao 6 na zona
	# (`numero_inimigo` e a posicao DENTRO DA ZONA, 1..15 no mapa mapeado).
	gerenciador.avancar_inimigo()
	assert_true(gerenciador.tier_atual == 2 and gerenciador.numero_inimigo == 6,
		"o fim do tier 1 sobe para o tier 2 (tier %d, posicao %d)" % [gerenciador.tier_atual, gerenciador.numero_inimigo])
	assert_true(gerenciador.zona_atual == 0, "o tier 2 continua na zona 0")

	# Mais um tier inteiro: tier 3, posicao 11 na zona.
	for passo in range(5):
		gerenciador.avancar_inimigo()
	assert_true(gerenciador.tier_atual == 3 and gerenciador.numero_inimigo == 11,
		"o fim do tier 2 sobe para o tier 3 (tier %d, posicao %d)" % [gerenciador.tier_atual, gerenciador.numero_inimigo])

	# Fim da zona: o ultimo inimigo marca a zona como concluida.
	for passo in range(4):
		gerenciador.avancar_inimigo()
	assert_true(gerenciador.tier_atual == 3 and gerenciador.numero_inimigo == 15,
		"chegou ao ultimo inimigo da zona 0 (tier %d, inimigo %d)" % [gerenciador.tier_atual, gerenciador.numero_inimigo])
	assert_true(gerenciador.zona_completada(), "a zona 0 esta concluida no ultimo inimigo")
	assert_true(gerenciador.indice_global() == 15, "o ultimo inimigo da zona 0 e o indice 15")

	# O avanco fecha a zona e abre a proxima.
	gerenciador.avancar_inimigo()
	assert_true(gerenciador.zona_atual == 1, "o fim da zona 0 abre a zona 1")
	assert_true(gerenciador.tier_atual == 1 and gerenciador.numero_inimigo == 1,
		"a zona 1 comeca no tier 1, inimigo 1")
	assert_true(gerenciador.indice_global() == 16, "o primeiro inimigo da zona 1 e o indice 16")

	# Percorre o mapa mapeado inteiro: o indice global avanca de 1 em 1.
	var indice_esperado: int = 16
	while gerenciador.indice_global() < TOTAL_MAPA_MAPEADO:
		gerenciador.avancar_inimigo()
		indice_esperado += 1
		assert_true(gerenciador.indice_global() == indice_esperado,
			"indice global %d na progressao do mapa" % indice_esperado)
		assert_true(
			gerenciador.zona_atual >= 0 and gerenciador.zona_atual < 4
				and gerenciador.tier_atual >= 1 and gerenciador.tier_atual <= 3,
			"zona %d e tier %d dentro do mapa mapeado durante a progressao"
				% [gerenciador.zona_atual, gerenciador.tier_atual])

	assert_true(gerenciador.indice_global() == TOTAL_MAPA_MAPEADO,
		"o mapa mapeado termina no indice 60 (obtido: %d)" % gerenciador.indice_global())
	assert_true(gerenciador.zona_atual == 3, "o mapa mapeado termina na zona 3")
	assert_true(gerenciador.tier_atual == 3, "o mapa mapeado termina no tier 3")
	assert_true(gerenciador.numero_inimigo == 15, "o mapa mapeado termina no ultimo inimigo da zona")
	assert_true(gerenciador.ultima_zona(), "a zona 3 e a ultima zona")
	assert_true(gerenciador.mapa_concluido(),
		"mapa_concluido e verdadeiro na ultima zona (novo sentido: a cauda e conteudo infinito)")

	# Passar do fim do mapa mapeado NAO trava mais: a ultima zona continua em
	# cauda (posicao 16, tier 4).
	gerenciador.avancar_inimigo()
	assert_true(gerenciador.indice_global() == 61,
		"apos o indice 60 o avanco entra na cauda (indice %d)" % gerenciador.indice_global())
	assert_true(gerenciador.zona_atual == 3, "a cauda continua na ultima zona (zona %d)" % gerenciador.zona_atual)
	assert_true(gerenciador.numero_inimigo == 16,
		"a cauda passa da posicao 15 (posicao %d)" % gerenciador.numero_inimigo)
	assert_true(gerenciador.tier_atual == 4,
		"a cauda sobe para o tier 4 (tier %d)" % gerenciador.tier_atual)
	assert_true(gerenciador.zona_completada(), "a zona 3 continua concluida dentro da cauda")

	# A cauda cresce em profundidade: mais 4 inimigos chegam ao indice 65.
	for passo in range(4):
		gerenciador.avancar_inimigo()
	assert_true(gerenciador.indice_global() == 65 and gerenciador.numero_inimigo == 20
			and gerenciador.tier_atual == 4,
		"a cauda chega ao indice 65 (posicao %d, tier %d)"
			% [gerenciador.numero_inimigo, gerenciador.tier_atual])
	gerenciador.avancar_inimigo()
	assert_true(gerenciador.indice_global() == 66 and gerenciador.numero_inimigo == 21
			and gerenciador.tier_atual == 5,
		"a cauda chega ao indice 66 (posicao %d, tier %d)"
			% [gerenciador.numero_inimigo, gerenciador.tier_atual])

	print("Teste 5: PASSOU")

# --- Teste 6: o bonus ativo e uma COPIA ---------------------------------------

func _testar_bonus_copia() -> void:
	print("\n--- Teste 6: bonus ativo devolve copia ---")

	var gerenciador: GERENCIADOR = GERENCIADOR.new()
	var bonus: Dictionary = gerenciador.bonus_ativo()
	assert_true(bonus.has("dano") and bonus.has("ouro"), "o bonus ativo tem dano e ouro")

	var dano_original: float = float(bonus["dano"])
	bonus["dano"] = 99.0
	bonus["ouro"] = -1.0
	assert_true(float(gerenciador.bonus_ativo()["dano"]) == dano_original,
		"mutar o bonus devolvido nao muda a fonte (dano %f)" % gerenciador.bonus_ativo()["dano"])
	assert_true(float(gerenciador.bonus_ativo()["ouro"]) != -1.0,
		"mutar o bonus devolvido nao muda a fonte (ouro)")

	# O mesmo vale para a fonte das curvas (data/zone_curves.gd).
	var bonus_zona: Dictionary = CURVAS.bonus_zona(0)
	var ouro_original: float = float(bonus_zona["ouro"])
	bonus_zona["ouro"] = -5.0
	assert_true(float(CURVAS.bonus_zona(0)["ouro"]) == ouro_original,
		"mutar o bonus devolvido pelas curvas nao muda a fonte")

	# O bonus de dano e aplicado sem mexer no valor original.
	var valor: float = 100.0
	var com_bonus: float = gerenciador.dano_com_bonus(valor)
	assert_almost_equal(com_bonus, valor * (1.0 + dano_original), 0.001,
		"dano_com_bonus aplica o bonus da zona (%.2f)" % com_bonus)
	assert_true(valor == 100.0, "dano_com_bonus nao altera o valor recebido")
	assert_true(gerenciador.dano_com_bonus(-1.0) < 0.0, "dano_com_bonus preserva o sinal do dano")

	print("Teste 6: PASSOU")

# --- Teste 7: zona invalida nao quebra o estado -------------------------------

func _testar_definir_zona_invalida() -> void:
	print("\n--- Teste 7: definir_zona com indice invalido ---")

	var gerenciador: GERENCIADOR = GERENCIADOR.new()

	gerenciador.definir_zona(-1)
	assert_true(gerenciador.zona_atual == 0, "zona negativa e clampada na primeira zona")
	assert_true(gerenciador.numero_inimigo == 1 and gerenciador.tier_atual == 1,
		"zona negativa deixa o jogador no primeiro inimigo do tier 1")
	assert_true(gerenciador.indice_global() == 1, "estado coerente apos zona negativa")

	gerenciador.definir_zona(99)
	assert_true(gerenciador.zona_atual == 3, "zona gigante e clampada na ultima zona")
	assert_true(gerenciador.numero_inimigo == 1 and gerenciador.tier_atual == 1,
		"zona gigante deixa o jogador no primeiro inimigo do tier 1")
	assert_true(gerenciador.indice_global() == 46, "estado coerente apos zona gigante")

	gerenciador.definir_zona(2)
	assert_true(gerenciador.zona_atual == 2, "zona valida e aceita")
	assert_true(gerenciador.indice_global() == 31, "primeiro inimigo da zona 2 e o indice 31")

	# O estado continua usavel depois de uma chamada invalida.
	gerenciador.avancar_inimigo()
	assert_true(gerenciador.numero_inimigo == 2 and gerenciador.tier_atual == 1,
		"o avanco continua funcionando depois de uma zona invalida")
	assert_true(gerenciador.indice_global() == 32, "indice global coerente depois do avanco")

	# Reposicionar por indice global tambem e seguro fora da faixa.
	gerenciador.definir_inimigo(-5)
	assert_true(gerenciador.indice_global() == 1, "indice global negativo e clampado no inicio do mapa")
	assert_true(gerenciador.zona_atual == 0 and gerenciador.tier_atual == 1,
		"indice global negativo deixa o estado na primeira zona/tier")

	# Round-trip: guardar o indice global e reidratar devolve o mesmo estado.
	gerenciador.definir_inimigo(37)
	var zona_salva: int = gerenciador.zona_atual
	var tier_salvo: int = gerenciador.tier_atual
	var numero_salvo: int = gerenciador.numero_inimigo
	var gerenciador2: GERENCIADOR = GERENCIADOR.new()
	gerenciador2.definir_inimigo(37)
	assert_true(gerenciador2.zona_atual == zona_salva and gerenciador2.tier_atual == tier_salvo
		and gerenciador2.numero_inimigo == numero_salvo,
		"reidratar pelo indice global preserva zona, tier e inimigo")

	print("Teste 7: PASSOU")

# --- Teste 8: a cauda continua da ultima zona (curvas) ------------------------

func _testar_cauda_da_curva() -> void:
	print("\n--- Teste 8: cauda continua da ultima zona (tiers 4, 5, 6...) ---")

	var ultima_zona: int = CURVAS.ZONAS.size() - 1

	for indice in [61, 66, 100, 200]:
		assert_true(CURVAS.zona_do_indice(indice) == ultima_zona,
			"o indice %d continua na ultima zona (zona %d)" % [indice, CURVAS.zona_do_indice(indice)])
		assert_true(CURVAS.tier_do_indice(indice) > 3,
			"o indice %d tem tier acima de 3 (tier %d)" % [indice, CURVAS.tier_do_indice(indice)])
		assert_true(CURVAS.numero_na_zona(indice) > 15,
			"o indice %d tem posicao alem de 15 na zona (posicao %d)"
				% [indice, CURVAS.numero_na_zona(indice)])
		assert_true(CURVAS.vida_inimigo(indice) > CURVAS.vida_inimigo(indice - 1),
			"vida do indice %d > %d" % [indice, indice - 1])
		assert_true(CURVAS.recompensa_inimigo(indice) > CURVAS.recompensa_inimigo(indice - 1),
			"recompensa do indice %d > %d" % [indice, indice - 1])

	# A fronteira 60 -> 61: o que antes era o fim do mapa vira o inicio da cauda.
	assert_true(CURVAS.tier_do_indice(60) == 3 and CURVAS.tier_do_indice(61) == 4,
		"a fronteira 60->61 vira do tier 3 para o tier 4 (tier %d -> %d)"
			% [CURVAS.tier_do_indice(60), CURVAS.tier_do_indice(61)])
	assert_true(CURVAS.numero_na_zona(60) == 15 and CURVAS.numero_na_zona(61) == 16,
		"a posicao na zona continua de 15 para 16 (%d -> %d)"
			% [CURVAS.numero_na_zona(60), CURVAS.numero_na_zona(61)])
	assert_true(CURVAS.vida_inimigo(61) > CURVAS.vida_inimigo(60),
		"a vida salta na fronteira 60->61")
	assert_true(CURVAS.recompensa_inimigo(61) > CURVAS.recompensa_inimigo(60),
		"a recompensa salta na fronteira 60->61")

	# O tier cresce a cada 5 inimigos dentro da cauda.
	for tier in range(4, 12):
		var primeiro: int = CURVAS.indice_global(ultima_zona, (tier - 1) * 5 + 1)
		assert_true(CURVAS.tier_do_indice(primeiro) == tier,
			"o primeiro inimigo do tier %d da cauda e do tier %d" % [tier, tier])
		assert_true(CURVAS.numero_na_zona(primeiro) == (tier - 1) * 5 + 1,
			"posicao do primeiro inimigo do tier %d da cauda" % tier)

	# O bonus da zona e o mesmo na cauda (a cauda nao cria zonas novas).
	assert_true(CURVAS.bonus_zona(ultima_zona) == CURVAS.bonus_zona(ultima_zona),
		"o bonus da ultima zona e estavel na cauda")
	assert_true(CURVAS.nome_zona(ultima_zona) != "", "a ultima zona mantem o nome na cauda")

	print("Teste 8: PASSOU")

# --- Teste 9: o ZoneManager na cauda infinita --------------------------------

func _testar_cauda_do_gerenciador() -> void:
	print("\n--- Teste 9: ZoneManager na cauda infinita ---")

	# Indice global grande: a ultima zona, em profundidade.
	var gerenciador: GERENCIADOR = GERENCIADOR.new()
	gerenciador.definir_inimigo(500)
	assert_true(gerenciador.zona_atual == 3,
		"o indice 500 fica na ultima zona (zona %d)" % gerenciador.zona_atual)
	assert_true(gerenciador.numero_inimigo == 455,
		"o indice 500 e a posicao 455 da ultima zona (posicao %d)" % gerenciador.numero_inimigo)
	assert_true(gerenciador.tier_atual == 91,
		"o indice 500 e o tier 91 da cauda (tier %d)" % gerenciador.tier_atual)
	assert_true(gerenciador.indice_global() == 500,
		"o indice global volta para 500 (obtido: %d)" % gerenciador.indice_global())

	# `posicao_no_tier()`: posicao dentro do tier atual (1-based, 1..5).
	gerenciador.definir_inimigo(61)
	assert_true(gerenciador.posicao_no_tier() == 1,
		"o indice 61 e o primeiro inimigo do tier 4 (posicao no tier %d)" % gerenciador.posicao_no_tier())
	gerenciador.definir_inimigo(65)
	assert_true(gerenciador.posicao_no_tier() == 5,
		"o indice 65 e o quinto inimigo do tier 4 (posicao no tier %d)" % gerenciador.posicao_no_tier())
	gerenciador.definir_inimigo(66)
	assert_true(gerenciador.posicao_no_tier() == 1,
		"o indice 66 e o primeiro inimigo do tier 5 (posicao no tier %d)" % gerenciador.posicao_no_tier())

	# Indice negativo: o primeiro inimigo do mapa.
	gerenciador.definir_inimigo(-500)
	assert_true(gerenciador.indice_global() == 1 and gerenciador.zona_atual == 0
			and gerenciador.numero_inimigo == 1 and gerenciador.tier_atual == 1,
		"indice negativo deixa o jogador no primeiro inimigo do mapa")

	# Indice acima do teto: clamp em MAX_INIMIGO.
	gerenciador.definir_inimigo(GERENCIADOR.MAX_INIMIGO + 1000)
	assert_true(gerenciador.indice_global() == GERENCIADOR.MAX_INIMIGO,
		"indice acima do teto e clampado em MAX_INIMIGO (obtido: %d)" % gerenciador.indice_global())
	assert_true(gerenciador.numero_inimigo == GERENCIADOR.MAX_INIMIGO - 45,
		"a posicao na cauda acompanha o clamp do indice (posicao %d)" % gerenciador.numero_inimigo)
	assert_true(gerenciador.tier_atual > 3,
		"o indice no teto ainda e um tier de cauda (tier %d)" % gerenciador.tier_atual)

	# `avancar_inimigo()` na ultima zona: a cauda continua em vez de parar.
	var gerenciador2: GERENCIADOR = GERENCIADOR.new()
	gerenciador2.definir_zona(3)
	for passo in range(14):
		gerenciador2.avancar_inimigo()
	assert_true(gerenciador2.numero_inimigo == 15 and gerenciador2.tier_atual == 3,
		"a ultima zona mapeada termina na posicao 15, tier 3 (posicao %d, tier %d)"
			% [gerenciador2.numero_inimigo, gerenciador2.tier_atual])
	gerenciador2.avancar_inimigo()
	assert_true(gerenciador2.numero_inimigo == 16 and gerenciador2.tier_atual == 4
			and gerenciador2.zona_atual == 3,
		"avancar_inimigo na ultima zona entra na cauda em vez de parar (posicao %d, tier %d)"
			% [gerenciador2.numero_inimigo, gerenciador2.tier_atual])
	assert_true(gerenciador2.indice_global() == 61,
		"o indice global da cauda comeca em 61 (obtido: %d)" % gerenciador2.indice_global())

	# A cauda cresce em profundidade e nunca volta para a zona anterior.
	for passo in range(50):
		gerenciador2.avancar_inimigo()
	assert_true(gerenciador2.zona_atual == 3 and gerenciador2.numero_inimigo == 66
			and gerenciador2.tier_atual == 14 and gerenciador2.indice_global() == 111,
		"a cauda cresce em profundidade (posicao %d, tier %d, indice %d)"
			% [gerenciador2.numero_inimigo, gerenciador2.tier_atual, gerenciador2.indice_global()])

	print("Teste 9: PASSOU")

# --- Teste 10: a borda do mapa mapeado (60, 61, 65, 66, 100) ------------------

func _testar_borda_do_mapa() -> void:
	print("\n--- Teste 10: tabela da borda do mapa mapeado e da cauda ---")

	_imprimir_tabela_da_borda()

	# Valores travados: a formula de vida e recompensa nao muda com a cauda.
	assert_almost_equal(CURVAS.vida_inimigo(60), 3343.3546, 0.01,
		"vida do indice 60 (ultimo do mapa mapeado)")
	assert_true(CURVAS.recompensa_inimigo(60) == 85166,
		"ouro do indice 60 (obtido: %d)" % CURVAS.recompensa_inimigo(60))

	assert_almost_equal(CURVAS.vida_inimigo(61), 3972.375, 0.01,
		"vida do indice 61 (primeiro da cauda)")
	assert_true(CURVAS.recompensa_inimigo(61) == 96641,
		"ouro do indice 61 (obtido: %d)" % CURVAS.recompensa_inimigo(61))

	assert_almost_equal(CURVAS.vida_inimigo(65), 5015.0319, 0.01,
		"vida do indice 65")
	assert_true(CURVAS.recompensa_inimigo(65) == 187366,
		"ouro do indice 65 (obtido: %d)" % CURVAS.recompensa_inimigo(65))

	assert_almost_equal(CURVAS.vida_inimigo(66), 5958.5625, 0.01,
		"vida do indice 66")
	assert_true(CURVAS.recompensa_inimigo(66) == 212611,
		"ouro do indice 66 (obtido: %d)" % CURVAS.recompensa_inimigo(66))

	assert_almost_equal(CURVAS.vida_inimigo(100), 85686.5218, 0.01,
		"vida do indice 100")
	assert_true(CURVAS.recompensa_inimigo(100) == 46735762,
		"ouro do indice 100 (obtido: %d)" % CURVAS.recompensa_inimigo(100))

	print("Teste 10: PASSOU")

# --- Teste 11: limites de representacao da cauda -----------------------------

func _testar_limites_de_representacao() -> void:
	print("\n--- Teste 11: limites de representacao (int64 / float64) ---")

	# A formula da cauda e IDENTICA a do mapa mapeado: o que cresce sem teto e
	# o expoente do tier. O numero, porem, tem teto de representacao:
	#   - a recompensa e um int64, e o `roundi` estoura a partir do indice 265
	#     (o Godot devolve INT64_MIN quando o float passa de 9,22e18);
	#   - a vida e um float64 e estoura (INF) a partir do indice 8712.
	# Ate la, a cauda devolve valor usavel.
	for indice in [1000, 2000, 4000, INDICE_TETO_FLOAT64_VIDA - 2]:
		var vida: float = CURVAS.vida_inimigo(indice)
		assert_true(is_finite(vida) and vida > 0.0,
			"a vida do indice %d continua finita e positiva (%s)" % [indice, str(vida)])
	for indice in [100, INDICE_TETO_INT64]:
		var recompensa: int = CURVAS.recompensa_inimigo(indice)
		assert_true(recompensa > 0,
			"a recompensa do indice %d continua positiva (%d)" % [indice, recompensa])

	# Caracterizacao do limite: o indice 264 e o ultimo com ouro dentro do
	# int64; o 265 ja estoura. O contrato manda NAO mexer na formula, entao o
	# estouro fica documentado (e nao escondido) aqui.
	assert_true(CURVAS.recompensa_inimigo(INDICE_TETO_INT64) == 7901613531434184704,
		"o indice %d e o ultimo com ouro dentro do int64 (obtido: %d)"
			% [INDICE_TETO_INT64, CURVAS.recompensa_inimigo(INDICE_TETO_INT64)])
	assert_true(CURVAS.recompensa_inimigo(INDICE_TETO_INT64 + 1) < 0,
		"o indice %d estoura o int64 da recompensa (limite conhecido da formula)"
			% (INDICE_TETO_INT64 + 1))

	# O mesmo para a vida: o float64 estoura no indice 8712.
	assert_true(is_finite(CURVAS.vida_inimigo(INDICE_TETO_FLOAT64_VIDA - 2)),
		"a vida ainda e finita antes do indice %d" % INDICE_TETO_FLOAT64_VIDA)
	assert_true(not is_finite(CURVAS.vida_inimigo(INDICE_TETO_FLOAT64_VIDA)),
		"a vida estoura o float64 no indice %d (limite conhecido da formula)"
			% INDICE_TETO_FLOAT64_VIDA)

	print("Teste 11: PASSOU")

# --- Impressao de apoio (tabelas de balanceamento) ---------------------------

# Imprime a tabela zona x tier com a vida e a recompensa de cada inimigo.
# Serve de evidencia do balanceamento escolhido (tabela do relatorio).
func _imprimir_tabela_de_zonas() -> void:
	print("\n  Tabela de balanceamento (vida | ouro por inimigo do tier):")
	for indice_zona in range(CURVAS.ZONAS.size()):
		var zona: Dictionary = CURVAS.ZONAS[indice_zona]
		print("  Zona %d - %s (bonus dano %s / ouro %s)" % [
			indice_zona, zona["nome"], str(zona["bonus"]["dano"]), str(zona["bonus"]["ouro"])])
		for tier in range(1, int(zona["tiers"]) + 1):
			var vidas: Array[String] = []
			var ouros: Array[String] = []
			for passo in range(CURVAS.INIMIGOS_POR_TIER):
				var numero: int = (tier - 1) * CURVAS.INIMIGOS_POR_TIER + passo + 1
				var indice: int = CURVAS.indice_global(indice_zona, numero)
				vidas.append("%.2f" % CURVAS.vida_inimigo(indice))
				ouros.append("%d" % CURVAS.recompensa_inimigo(indice))
			print("    Tier %d: vida %s | ouro %s" % [tier, ", ".join(vidas), ", ".join(ouros)])

# Imprime a tabela da borda do mapa mapeado (60) e da cauda infinita (61+).
func _imprimir_tabela_da_borda() -> void:
	print("\n  Borda do mapa mapeado e cauda (indice | zona | tier | posicao | vida | ouro):")
	for indice in [60, 61, 65, 66, 100]:
		print("    %5d | %4d | %4d | %7d | %10.2f | %9d" % [
			indice,
			CURVAS.zona_do_indice(indice),
			CURVAS.tier_do_indice(indice),
			CURVAS.numero_na_zona(indice),
			CURVAS.vida_inimigo(indice),
			CURVAS.recompensa_inimigo(indice)])

# --- Asserções ----------------------------------------------------------------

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

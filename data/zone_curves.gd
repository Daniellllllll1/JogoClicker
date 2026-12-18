class_name ZoneCurves
extends RefCounted

# ==============================================================================
# ZoneCurves — mapa de zonas/tiers e as curvas de vida e recompensa (AC-027).
#
# Vive em `data/` pelo mesmo motivo de BalanceCurves (brief §9.5): o mapa de
# zonas e o balanceamento de cada tier NAO podem exigir editar a logica de
# Combat/ZoneManager/HUD. Ajustar o balanceamento e mexer aqui.
#
# --- ESTRUTURA DO MAPA --------------------------------------------------------
#   - 4 zonas (constante `ZONAS`), cada uma com 3 TIERS MAPEADOS.
#   - Cada tier tem 5 inimigos.
#   - O indice global do inimigo e 1-based e CONTINUO: 1..60 no mapa MAPEADO.
#     O indice global e o que o Combat usa (substitui o `inimigo_numero` cru).
#
# --- CONTINUIDADE INFINITA (a cauda da ultima zona) ---------------------------
#   O mapa tem 60 inimigos MAPEADOS (4 zonas x 3 tiers x 5). A ULTIMA zona nao
#   acaba nisso: ela continua em PROFUNDIDADE, sem teto. Passado o inimigo 60
#   a posicao dentro da zona passa de 15 e o tier continua crescendo (4, 5, 6,
#   ...), um degrau a cada 5 inimigos. A zona, o nome e o bonus permanecem os
#   mesmos; so a dificuldade e a recompensa crescem.
#
#   O tier NAO e mais limitado a 3: `tier_do_indice` devolve o piso 1 SEM
#   teto. Como o tier (e nao a posicao) e o que multiplica vida e recompensa,
#   as formulas de vida e recompensa NAO mudaram: sem o clamp do tier elas
#   simplesmente continuam crescendo depois do inimigo 60.
#
# --- FORMULA DA VIDA ----------------------------------------------------------
#   vida(indice) = zona.vida_base
#                * pow(zona.vida_crescimento, posicao_no_tier)
#                * pow(FATOR_VIDA_TIER, tier - 1)
#
#   `posicao_no_tier` e 0-based (0..4) e `tier` e 1-based (1..3 no mapa
#   mapeado; na cauda da ultima zona o tier continua crescendo sem teto).
#   Dentro de um tier o inimigo cresce DEPOIS (pouco: +6% por inimigo) e cada
#   degrau de tier multiplica o valor (×1,5). O degrau de tier e o tranco de
#   dificuldade; o passo dentro do tier e o chao de acerto.
#
#   O mesmo formato vale para a recompensa, com o crescimento em PORCENTAGEM:
#   recompensa(indice) = zona.recompensa_base
#                      * pow(1 + zona.recompensa_crescimento/100, posicao_no_tier)
#                      * pow(FATOR_RECOMPENSA_TIER, tier - 1)
#
#   A recompensa cresce MAIS rápido que a vida (18% contra 6% por inimigo, e
#   ×2,2 contra ×1,5 por tier). E o mesmo principio de BalanceCurves: o ouro
#   corre na frente da vida, e o numero de cliques para matar cai ao longo da
#   progressao em vez de o jogo virar uma parede.
#
# --- POR QUE OS NUMEROS SAO ESTES --------------------------------------------
#   As bases de cada zona sao a continuacao da curva global de BalanceCurves
#   (vida 12·1,10^(n-1), ouro 5·1,18^(n-1)), quebrada em degraus de tier.
#   Comparando o ULTIMO inimigo de cada zona com o que BalanceCurves daria no
#   mesmo indice global:
#     - zona 1 (inimigo 15): vida 34,09 (BalanceCurves 45,57) | ouro 47 (50,74)
#     - zona 2 (inimigo 30): vida 161,91 (BalanceCurves 190,36) | ouro 572 (607)
#     - zona 3 (inimigo 45): vida 735,71 (BalanceCurves 795,17) | ouro 6.981 (7.274)
#     - zona 4 (inimigo 60): vida 3.343,35 (BalanceCurves 3.321,62) | ouro 85.166 (87.098)
#   Ou seja: o tier endireita a curva no MEIO do caminho (platô + tranco) e
#   devolve praticamente o MESMO total de crescimento no fim do mapa mapeado
#   (+0,7% na vida, -2,2% no ouro). A porta entre uma zona e a seguinte e um
#   salto de ~1,6x na vida e ~1,3x no ouro. Depois do inimigo 60 nao ha porta:
#   a ultima zona continua na cauda, com o tier como unico degrau de tranco.
# ==============================================================================

# --- LIMITES DE REPRESENTACAO DA CAUDA (limite CONHECIDO do balanceamento) ----
#   A formula da cauda e IDENTICA a do mapa mapeado: o que cresce sem teto e o
#   EXPOENTE do tier. O numero, porem, tem teto de representacao:
#     - a recompensa e um int64: o `roundi` estoura a partir do indice 265
#       (o Godot devolve INT64_MIN quando o float passa de 9,22e18);
#     - a vida e um float64 e estoura (INF) a partir do indice 8712.
#   Ate la, a cauda devolve valor usavel e a monotonicidade e estrita. Nao ha
#   clamp nesses dois pontos porque o contrato de balanceamento manda nao mexer
#   na formula; o limite fica documentado (e testado) em TesteZonas.gd.
# ==============================================================================

# --- Geometria do mapa --------------------------------------------------------
# Inimigos por tier (constante global: todos os tiers do mapa tem o mesmo
# tamanho; cada zona pode ter um numero diferente de TIERS).
const INIMIGOS_POR_TIER: int = 5
# Tiers por zona (padrao; o valor de cada zona esta em `ZONAS["tiers"]`).
const TIERS_POR_ZONA: int = 3

# Teto da posicao dentro de uma zona (1-based).
# No mapa mapeado a posicao vai de 1..15; na ULTIMA zona ela passa de 15 (a
# cauda infinita) e este e o unico limite. 1.000.000 de posicoes nao estouram
# nenhum int64 (o indice global correspondente fica em ~1,000.045).
const MAX_POSICAO_NA_ZONA: int = 1_000_000

# --- Multiplicadores de tier --------------------------------------------------
# Tranco de dificuldade ao subir um degrau de tier dentro da zona.
const FATOR_VIDA_TIER: float = 1.5
const FATOR_RECOMPENSA_TIER: float = 2.2

# --- O mapa -------------------------------------------------------------------
# Cada zona:
#   id                  identificador da zona (0-based, igual a sua posicao)
#   nome                nome exibido na HUD
#   tiers               quantos tiers a zona tem MAPEADOS (a ultima zona
#                       continua em cauda, com tiers 4, 5, 6...)
#   sprite              sprite do inimigo da zona (caminho res://)
#   cenario             tile de cenario da zona (caminho res://)
#   vida_base           vida do primeiro inimigo do primeiro tier da zona
#   vida_crescimento    multiplicador de vida POR INIMIGO dentro do tier
#   recompensa_base     ouro do primeiro inimigo do primeiro tier da zona
#   recompensa_crescimento  crescimento do ouro POR INIMIGO dentro do tier,
#                           em PORCENTAGEM (18 = +18% por inimigo)
#   bonus               bonus passivo da zona (fracoes: 0,25 = +25%)
#   cor                 cor principal da zona (brief §6.1)
#   cor_secundaria      cor de apoio da zona (brief §6.1)
const ZONAS: Array[Dictionary] = [
	{
		"id": 0,
		"nome": "Cripta de Ardósia",
		"tiers": 3,
		"sprite": "res://assets/inimigos/blob.png",
		"cenario": "res://assets/cenario/chao_ardosia.png",
		"vida_base": 12.0,
		"vida_crescimento": 1.06,
		"recompensa_base": 5,
		"recompensa_crescimento": 18,
		"bonus": {"dano": 0.25, "ouro": 0.10},
		"cor": Color("#121417"),
		"cor_secundaria": Color("#2A2E35"),
	},
	{
		"id": 1,
		"nome": "Forja de Ferro",
		"tiers": 3,
		"sprite": "res://assets/inimigos/brutamontes.png",
		"cenario": "res://assets/cenario/parede_ferro.png",
		"vida_base": 57.0,
		"vida_crescimento": 1.06,
		"recompensa_base": 61,
		"recompensa_crescimento": 18,
		"bonus": {"dano": 0.40, "ouro": 0.20},
		"cor": Color("#2A2E35"),
		"cor_secundaria": Color("#E68A2E"),
	},
	{
		"id": 2,
		"nome": "Biblioteca Corrompida",
		"tiers": 3,
		"sprite": "res://assets/inimigos/elite.png",
		"cenario": "res://assets/cenario/chao_ardosia_var2.png",
		"vida_base": 259.0,
		"vida_crescimento": 1.06,
		"recompensa_base": 744,
		"recompensa_crescimento": 18,
		"bonus": {"dano": 0.55, "ouro": 0.35},
		"cor": Color("#E4DEC8"),
		"cor_secundaria": Color("#8E44AD"),
	},
	{
		"id": 3,
		"nome": "Câmara do Arquivista",
		"tiers": 3,
		"sprite": "res://assets/chefes/arquivista_de_cicatrizes.png",
		"cenario": "res://assets/cenario/parede_ferro.png",
		"vida_base": 1177.0,
		"vida_crescimento": 1.06,
		"recompensa_base": 9076,
		"recompensa_crescimento": 18,
		"bonus": {"dano": 0.75, "ouro": 0.50},
		"cor": Color("#D9383A"),
		"cor_secundaria": Color("#8FA3B0"),
	},
]

# ==============================================================================
# FUNCOES DERIVADAS
# ==============================================================================

# Quantos inimigos tem a zona informada no mapa MAPEADO (tiers x inimigos por
# tier). A ultima zona continua em CAUDA alem desse total (ver
# `MAX_POSICAO_NA_ZONA`): este numero e o do mapa mapeado, e nao um teto da
# progressao.
static func total_inimigos(zona: int) -> int:
	return tiers_de_zona(zona) * INIMIGOS_POR_TIER

# Quantos inimigos o mapa tem ate o fim da zona informada (INCLUSIVE).
# E o offset do indice global: a zona `z` comeca no indice
# `total_inimigos_ate(z - 1) + 1`.
static func total_inimigos_ate(zona: int) -> int:
	var total: int = 0
	for indice in range(clampi(zona, 0, ZONAS.size() - 1) + 1):
		total += total_inimigos(indice)
	return total

# Quantos tiers a zona informada tem.
static func tiers_de_zona(zona: int) -> int:
	return int(_dados(zona).get("tiers", TIERS_POR_ZONA))

# True se o indice informado e uma zona existente do mapa.
static func zona_existe(zona: int) -> bool:
	return zona >= 0 and zona < ZONAS.size()

# Zona (0-based) do inimigo de indice global (1-based).
# Indice menor que 1 cai na primeira zona; indice alem do mapa mapeado cai na
# ULTIMA zona (a cauda infinita) — nunca crasha.
static func zona_do_indice(indice_global: int) -> int:
	var indice: int = maxi(indice_global, 1)
	var acumulado: int = 0
	for indice_zona in range(ZONAS.size()):
		acumulado += total_inimigos(indice_zona)
		if indice <= acumulado:
			return indice_zona
	return ZONAS.size() - 1

# Tier (1-based) do inimigo de indice global (1-based).
#
# SEM teto: no mapa mapeado vai de 1..3 e, na cauda da ultima zona, continua
# crescendo (4, 5, 6, ...), um degrau a cada `INIMIGOS_POR_TIER` inimigos. E o
# tier (e nao a posicao) que multiplica vida e recompensa, entao a curva
# continua crescendo depois do inimigo 60.
static func tier_do_indice(indice_global: int) -> int:
	var posicao: int = numero_na_zona(indice_global) - 1
	return floori(float(posicao) / float(INIMIGOS_POR_TIER)) + 1

# Posicao do inimigo dentro da zona (1-based).
#
# No mapa mapeado vai de 1..15. Na ULTIMA zona a posicao CONTINUA alem de 15
# (a cauda infinita) e e ela que faz o tier crescer junto: a cada 5 inimigos o
# tier sobe um degrau.
static func numero_na_zona(indice_global: int) -> int:
	var zona: int = zona_do_indice(indice_global)
	return maxi(indice_global, 1) - _inicio_da_zona(zona) + 1

# Indice global do inimigo `numero` (1-based DENTRO DA ZONA) da zona `zona`.
#
# Nas zonas mapeadas o numero e limitado aos 15 inimigos da zona. Na ULTIMA
# zona o limite e `MAX_POSICAO_NA_ZONA`: e a cauda infinita, onde a posicao
# passa de 15 e o tier continua crescendo.
static func indice_global(zona: int, numero: int) -> int:
	var zona_valida: int = clampi(zona, 0, ZONAS.size() - 1)
	var numero_valido: int = clampi(numero, 1, _limite_de_posicao(zona_valida))
	return _inicio_da_zona(zona_valida) + numero_valido - 1

# Vida do inimigo de indice global (1-based).
static func vida_inimigo(indice_global: int) -> float:
	var dados: Dictionary = _dados(zona_do_indice(indice_global))
	var posicao_no_tier: int = (numero_na_zona(indice_global) - 1) % INIMIGOS_POR_TIER
	var tier: int = tier_do_indice(indice_global)
	var vida: float = float(dados["vida_base"])
	vida *= pow(float(dados["vida_crescimento"]), posicao_no_tier)
	vida *= pow(FATOR_VIDA_TIER, tier - 1)
	return vida

# Ouro dropado pelo inimigo de indice global (1-based).
static func recompensa_inimigo(indice_global: int) -> int:
	var dados: Dictionary = _dados(zona_do_indice(indice_global))
	var posicao_no_tier: int = (numero_na_zona(indice_global) - 1) % INIMIGOS_POR_TIER
	var tier: int = tier_do_indice(indice_global)
	var crescimento: float = 1.0 + float(dados["recompensa_crescimento"]) / 100.0
	var recompensa: float = float(dados["recompensa_base"])
	recompensa *= pow(crescimento, posicao_no_tier)
	recompensa *= pow(FATOR_RECOMPENSA_TIER, tier - 1)
	return roundi(recompensa)

# Bonus passivo da zona (COPIA: o chamador nunca altera a fonte).
static func bonus_zona(zona: int) -> Dictionary:
	var bonus: Dictionary = _dados(zona).get("bonus", {})
	return bonus.duplicate()

# Nome da zona (texto de interface).
static func nome_zona(zona: int) -> String:
	return String(_dados(zona).get("nome", ""))

# Cor principal da zona (brief §6.1).
static func cor_zona(zona: int) -> Color:
	return _dados(zona).get("cor", Color.WHITE)

# Cor de apoio da zona (brief §6.1).
static func cor_secundaria_zona(zona: int) -> Color:
	return _dados(zona).get("cor_secundaria", Color.WHITE)

# Caminho do sprite do inimigo da zona.
static func sprite_zona(zona: int) -> String:
	return String(_dados(zona).get("sprite", ""))

# Caminho do tile de cenario da zona.
static func cenario_zona(zona: int) -> String:
	return String(_dados(zona).get("cenario", ""))

# --- Internos -----------------------------------------------------------------

# Dados da zona, com o indice CLAMPADO (nenhum chamador consegue indexar fora
# da lista de zonas).
static func _dados(zona: int) -> Dictionary:
	return ZONAS[clampi(zona, 0, ZONAS.size() - 1)]

# Indice global do primeiro inimigo da zona (1-based).
static func _inicio_da_zona(zona: int) -> int:
	if zona <= 0:
		return 1
	return total_inimigos_ate(zona - 1) + 1

# Quantos inimigos a zona aceita: os 15 do mapa mapeado ou, na ultima zona, a
# cauda infinita (ate `MAX_POSICAO_NA_ZONA`).
static func _limite_de_posicao(zona: int) -> int:
	if zona >= ZONAS.size() - 1:
		return MAX_POSICAO_NA_ZONA
	return total_inimigos(zona)

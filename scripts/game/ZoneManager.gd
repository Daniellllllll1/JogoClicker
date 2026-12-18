class_name ZoneManager
extends RefCounted

# ==============================================================================
# ZoneManager — dono do estado de zona/tier/progresso do jogador (AC-027).
#
# Nao e autoload: e um objeto de estado puro, instanciado por quem precisar
# (Main, o save ao reidratar o progresso, os testes). Nao guarda numero de
# balanceamento proprio — tudo vem de `data/zone_curves.gd` (brief §9.5).
#
# --- O QUE ESTE OBJETO DONA ---------------------------------------------------
#   - a zona atual e o tier atual;
#   - a posicao do inimigo dentro da zona (1..15 no mapa mapeado; na cauda da
#     ultima zona passa de 15, sem teto);
#   - o indice global do inimigo, que e o que o Combat usa para as curvas.
#
# --- INVARIANTES (sempre validas, mesmo depois de uma chamada invalida) -----
#   1. `zona_atual` esta sempre dentro de [0, ultima zona do mapa].
#   2. `numero_inimigo` esta sempre dentro de [1, MAX_POSICAO_NA_ZONA].
#   3. `tier_atual` e DERIVADO de `numero_inimigo`:
#          tier_atual = (numero_inimigo - 1) / INIMIGOS_POR_TIER + 1
#      e e re-sincronizado por todo metodo que mexe no estado. Nao escreva
#      `tier_atual` diretamente: escreva `numero_inimigo` (ou chame
#      `definir_zona`/`definir_inimigo`). O tier NAO tem teto: na cauda da
#      ultima zona ele passa de 3 (4, 5, 6, ...).
#   4. O indice global nunca sai de [1, MAX_INIMIGO].
#
# --- REGRA DE AVANCO ---------------------------------------------------------
#   `avancar_inimigo()` anda um inimigo. Ao fim de um tier sobe o tier; ao fim
#   dos 3 tiers mapeados sobe a zona. Na ULTIMA zona nao ha fim: a posicao
#   continua subindo (a cauda) e o tier cresce a cada 5 inimigos.
# ==============================================================================

# --- Teto do indice global ---------------------------------------------------
# Indice global maximo aceito por `definir_inimigo`. Acima do ultimo inimigo
# mapeado (60) o indice ainda e valido: ele cai na cauda da ultima zona.
const MAX_INIMIGO: int = 1_000_000

# --- Estado ------------------------------------------------------------------
# Zona atual (0-based, a ordem do mapa em `ZoneCurves.ZONAS`).
var zona_atual: int = 0
# Posicao do inimigo dentro da zona (1-based, 1..15 no mapa mapeado; na cauda
# da ultima zona passa de 15).
var numero_inimigo: int = 1
# Tier atual dentro da zona (1-based, 1..3 no mapa mapeado; sem teto na cauda).
# Derivado de `numero_inimigo`.
var tier_atual: int = 1

func _init() -> void:
	_sincronizar_tier()

# ==============================================================================
# CONSULTAS
# ==============================================================================

# Indice global do inimigo atual (1-based, continuo no mapa inteiro).
# E o valor que o Combat deve usar para vida e recompensa.
# Reflete a cauda: na ultima zona a posicao pode passar de 15.
func indice_global() -> int:
	return ZoneCurves.indice_global(zona_atual, numero_inimigo)

# Nome da zona atual (texto de interface).
func nome_zona() -> String:
	return ZoneCurves.nome_zona(zona_atual)

# Bonus passivo da zona atual (COPIA — o chamador nunca altera a fonte).
func bonus_ativo() -> Dictionary:
	return ZoneCurves.bonus_zona(zona_atual)

# Posicao do inimigo dentro do TIER atual (1-based, 1..INIMIGOS_POR_TIER).
# Util para a HUD mostrar "inimigo 3/5 do tier 2".
func posicao_no_tier() -> int:
	var posicao: int = maxi(numero_inimigo, 1)
	return (posicao - 1) % ZoneCurves.INIMIGOS_POR_TIER + 1

# True quando o inimigo atual e o ULTIMO da zona mapeada: a zona esta zerada.
#
# Na cauda da ultima zona a posicao passa de 15, entao a zona continua
# reportando como concluida (a zona nao tem mais inimigos mapeados).
#
# Consulte ANTES de `avancar_inimigo()` para disparar o marco de zona
# concluida; depois do avanco, a zona atual ja e a seguinte.
func zona_completada() -> bool:
	return numero_inimigo >= ZoneCurves.total_inimigos(zona_atual)

# True quando a zona atual e a ultima do mapa.
func ultima_zona() -> bool:
	return zona_atual >= ZoneCurves.ZONAS.size() - 1

# True quando o jogador esta na ULTIMA zona do mapa.
#
# SENTIDO NOVO (cauda infinita): antes isto valia so no ULTIMO inimigo do
# mapa inteiro (indice 60) e o avanco parava ali. Agora a ultima zona continua
# em profundidade (tiers 4, 5, 6...), entao "o mapa acabar" nao existe mais:
# o que marca o fim do jogo e ESTAR na ultima zona.
func mapa_concluido() -> bool:
	return ultima_zona()

# Aplica o bonus de dano da zona atual sobre um valor de dano.
# Valor nao-finito devolve 0 (nada de NaN ou INF se propagando no combate).
func dano_com_bonus(valor: float) -> float:
	if not is_finite(valor):
		return 0.0
	var bonus: Dictionary = bonus_ativo()
	return valor * (1.0 + float(bonus.get("dano", 0.0)))

# ==============================================================================
# MUDANCA DE ESTADO
# ==============================================================================

# Define a zona atual (0-based) e volta ao primeiro inimigo do primeiro tier.
#
# Zona invalida e CLAMPADA na faixa valida (nunca crasha, nunca deixa o estado
# inconsistente): -1 vira a primeira zona, 99 vira a ultima.
func definir_zona(zona: int) -> void:
	zona_atual = clampi(zona, 0, ZoneCurves.ZONAS.size() - 1)
	numero_inimigo = 1
	tier_atual = 1

# Reposiciona o jogador em um indice global do mapa (1-based).
# Usado para reidratar o progresso salvo: o round-trip do save precisa
# preservar o indice do inimigo E a zona (AC-027).
#
# O indice e a FONTE UNICA DE VERDADE: a zona, a posicao e o tier sao derivados
# dele. Indice abaixo de 1 e CLAMPADO no primeiro inimigo; indice acima de
# `MAX_INIMIGO` e CLAMPADO no teto (a cauda da ultima zona).
func definir_inimigo(indice_global: int) -> void:
	var indice: int = clampi(indice_global, 1, MAX_INIMIGO)
	zona_atual = ZoneCurves.zona_do_indice(indice)
	numero_inimigo = ZoneCurves.numero_na_zona(indice)
	_sincronizar_tier()

# Avanca para o proximo inimigo.
#
# Ao fim dos inimigos de um tier sobe o tier; ao fim dos 3 tiers mapeados da
# zona sobe a zona (reiniciando em tier 1, inimigo 1). Na ULTIMA zona nao ha
# fim: a posicao continua subindo (a cauda) e o tier cresce a cada 5 inimigos.
func avancar_inimigo() -> void:
	if numero_inimigo >= ZoneCurves.MAX_POSICAO_NA_ZONA:
		return
	numero_inimigo += 1
	if numero_inimigo > ZoneCurves.total_inimigos(zona_atual) and not ultima_zona():
		numero_inimigo = 1
		zona_atual += 1
	_sincronizar_tier()

# ==============================================================================
# INTERNOS
# ==============================================================================

# Re-deriva o tier a partir da posicao do inimigo dentro da zona.
#
# SEM teto de tiers: na cauda da ultima zona o tier passa de 3 (4, 5, 6, ...),
# um degrau a cada `INIMIGOS_POR_TIER` inimigos.
func _sincronizar_tier() -> void:
	var posicao: int = clampi(numero_inimigo, 1, ZoneCurves.MAX_POSICAO_NA_ZONA)
	var tier: int = floori(float(posicao - 1) / float(ZoneCurves.INIMIGOS_POR_TIER)) + 1
	tier_atual = maxi(tier, 1)

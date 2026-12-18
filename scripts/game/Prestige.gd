class_name Prestige
extends RefCounted

# ==============================================================================
# Prestige — o reset de corrida que troca progresso por Almas permanentes.
#
# O prestígio (brief §3.10) faz três coisas ao mesmo tempo:
#   1. ZERA a corrida: ouro, nível, upgrades e o inimigo voltam ao começo.
#   2. APAGA a leitura do inimigo adaptativo: o chefe "esquece" o estilo do
#      jogador (requisito novo do brief §3.10) — é a opportunity de jogador
#      limpo que faz o prestígio valer a pena.
#   3. CONCEDE Almas permanentes, que viram multiplicador para sempre.
#
# O que PERSISTE: Almas totais, prestígios e conquistas. As missões da corrida
# são reiniciadas à parte (MissionManager.resetar_apos_prestigio()).
# ==============================================================================

const NIVEL_MINIMO_PRESTIGIO: int = 10
const DIVISOR_OURO: float = 100.0
const MULTIPLICADOR_POR_ALMA: float = 0.05

# Estado da corrida que o prestígio zera.
#
# A lista espelha o estado REAL do jogo (EconomyManager + SaveSystem v4): o
# jogo não tem "upgrades" nem "ouro_total" — tem nivel_ops/nivel_dano/
# nivel_auto, e o ouro total da corrida é derivado do nível (que é monotônico).
static func campos_resetados() -> Array[String]:
	return [
		"ouro", "nivel", "ouro_por_segundo", "dano_clique", "dano_auto",
		"nivel_ops", "nivel_dano", "nivel_auto",
		"nivel_cura", "nivel_veneno", "inimigo_numero",
		"olho_adaptacao", "leitura_dps", "leitura_cura", "leitura_veneno",
		"eixo_alvo", "cooldown_troca",
	]


static func pode_prestigiar(nivel: int) -> bool:
	return nivel >= NIVEL_MINIMO_PRESTIGIO


# Ouro total da corrida, derivado do nível.
#
# O nível é 1 + int(ouro/100) e é MONOTÔNICO (nunca desce quando o jogador
# gasta ouro), então ele é o proxy fiel do ouro acumulado na corrida — sem
# exigir um campo novo no save.
static func ouro_total_da_corrida(nivel: int) -> float:
	return float(maxi(nivel - 1, 0)) * 100.0


static func calcular_almas(ouro_total: float) -> int:
	if not is_finite(ouro_total):
		return 0
	return int(sqrt(clampf(ouro_total, 0.0, INF) / DIVISOR_OURO))


## Delta para duas leituras da mesma corrida, sem descontar Almas de corridas anteriores.
static func calcular_almas_ganhas(ouro_total: float, almas_atuais: int) -> int:
	return maxi(0, calcular_almas(ouro_total) - maxi(0, almas_atuais))


static func multiplicador_permanente(almas_totais: int) -> float:
	return 1.0 + MULTIPLICADOR_POR_ALMA * maxi(0, almas_totais)


# Aplica o prestígio ao estado e devolve o NOVO estado.
#
# O estado recebido NÃO é alterado (imutabilidade): a função devolve uma
# cópia profunda com a corrida zerada, as Almas somadas e o contador de
# prestígios incrementado. Quem chama é responsável por aplicar o resultado
# nos singletons (EconomyManager, AdaptationManager, SaveSystem).
static func aplicar_prestigio(estado: Dictionary) -> Dictionary:
	var novo := estado.duplicate(true)
	novo.almas_ganhas = 0
	var nivel := int(estado.get("nivel", 0))
	if not pode_prestigiar(nivel):
		return novo

	var almas := maxi(1, calcular_almas(ouro_total_da_corrida(nivel)))
	novo.almas_ganhas = almas
	novo.almas_totais = int(estado.get("almas_totais", 0)) + almas
	novo.prestigios = int(estado.get("prestigios", 0)) + 1
	for campo in campos_resetados():
		novo[campo] = _valor_resetado(campo)
	return novo


# Valor de cada campo depois do reset.
#
# Nem todo campo volta a zero: nível e inimigo voltam a 1 (zero tiraria a
# vida do jogador e o alvo do chefe), o eixo lido volta a vazio e as curvas
# de produção voltam à BASE do jogo (zero significaria produção nenhuma).
static func _valor_resetado(campo: String) -> Variant:
	match campo:
		"nivel":
			return 1
		"inimigo_numero":
			return 1
		"eixo_alvo":
			return ""
		"ouro_por_segundo":
			return BalanceCurves.OPS_BASE
		"dano_clique":
			return BalanceCurves.DANO_BASE
		"dano_auto":
			return BalanceCurves.AUTO_BASE
		_:
			return 0

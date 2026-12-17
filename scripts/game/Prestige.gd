class_name Prestige
extends RefCounted

const NIVEL_MINIMO_PRESTIGIO: int = 10
const DIVISOR_OURO: float = 100.0
const MULTIPLICADOR_POR_ALMA: float = 0.05


static func pode_prestigiar(nivel: int) -> bool:
	return nivel >= NIVEL_MINIMO_PRESTIGIO


static func calcular_almas(ouro_total: float) -> int:
	if not is_finite(ouro_total):
		return 0
	return int(sqrt(clampf(ouro_total, 0.0, INF) / DIVISOR_OURO))


## Delta para duas leituras da mesma corrida, sem descontar Almas de corridas anteriores.
static func calcular_almas_ganhas(ouro_total: float, almas_atuais: int) -> int:
	return maxi(0, calcular_almas(ouro_total) - maxi(0, almas_atuais))


static func multiplicador_permanente(almas_totais: int) -> float:
	return 1.0 + MULTIPLICADOR_POR_ALMA * maxi(0, almas_totais)


static func campos_resetados() -> Array[String]:
	return [
		"ouro", "ouro_total", "nivel", "inimigo_numero", "upgrades",
		"olho_adaptacao", "leitura_dps", "leitura_cura", "leitura_veneno",
		"eixo_alvo", "cooldown_troca"
	]


static func aplicar_prestigio(estado: Dictionary) -> Dictionary:
	var novo := estado.duplicate(true)
	novo.almas_ganhas = 0
	var ouro := float(estado.get("ouro_total", 0.0))
	if not is_finite(ouro) or ouro <= 0.0 or not pode_prestigiar(int(estado.get("nivel", 0))):
		return novo

	novo.almas_ganhas = maxi(1, calcular_almas(ouro))
	novo.almas_totais = int(estado.get("almas_totais", 0)) + novo.almas_ganhas
	novo.prestigios = int(estado.get("prestigios", 0)) + 1
	for campo in campos_resetados():
		if campo == "upgrades":
			novo[campo] = {}
		else:
			novo[campo] = 0
	return novo

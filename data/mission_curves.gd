class_name MissionCurves
extends RefCounted

const MISSOES_POR_PAINEL: int = 3
const VERSAO: int = 1
const OURO_POR_NIVEL: float = 100.0
const NIVEIS_POR_FAIXA: float = 5.0
const TETO_ALVO: int = 10
const BONUS_POR_MISSAO: float = 0.05
const TETO_BONUS: float = 2.0
const BASES := {
	"cliques": {"alvo": 25, "ouro": 40},
	"abates": {"alvo": 10, "ouro": 60},
	"ouro": {"alvo": 150, "ouro": 120},
	"curas": {"alvo": 15, "ouro": 70},
	"veneno": {"alvo": 10, "ouro": 70},
	"chefe": {"alvo": 1, "ouro": 250},
}


static func nivel(ouro_total: float) -> int:
	return 1 + int(maxf(ouro_total, 0.0) / OURO_POR_NIVEL)


static func _fator(nivel_atual: int) -> int:
	return 1 + int(maxi(0, nivel_atual) / NIVEIS_POR_FAIXA)


static func alvo(tipo: String, nivel_atual: int) -> int:
	if not BASES.has(tipo):
		return 0
	return BASES[tipo].alvo * mini(_fator(nivel_atual), TETO_ALVO)


static func bonus_streak(streak: int) -> float:
	return minf(1.0 + BONUS_POR_MISSAO * maxi(0, streak), TETO_BONUS)


static func recompensa(tipo: String, nivel_atual: int, streak: int = 0) -> int:
	if not BASES.has(tipo):
		return 0
	return roundi(BASES[tipo].ouro * _fator(nivel_atual) * bonus_streak(streak))

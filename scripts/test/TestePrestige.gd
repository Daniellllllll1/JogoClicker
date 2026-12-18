extends SceneTree

const P = preload("res://scripts/game/Prestige.gd")

var testes_passaram := 0
var testes_falharam := 0


func _initialize() -> void:
	_testar_limites()
	_testar_economia()
	_testar_transicao()
	print("=== RESULTADO FINAL ===")
	print("PASS: %d | FAIL: %d | TOTAL: %d" % [
		testes_passaros(), testes_falharam, testes_passaros() + testes_falharam
	])
	quit(1 if testes_falharam > 0 else 0)


func testes_passaros() -> int:
	return testes_passaram


func _testar_limites() -> void:
	_ok(not P.pode_prestigiar(9), "Nivel 9 bloqueado")
	_ok(P.pode_prestigiar(10), "Nivel 10 liberado")
	_ok(P.pode_prestigiar(11), "Nivel 11 liberado")
	# Abaixo do nivel minimo nada e consumido: o estado volta intacto.
	for nivel in [-1, 0, 9]:
		var entrada := {"nivel": nivel, "ouro": 7, "almas_ganhas": 3}
		var esperado := entrada.duplicate(true)
		esperado.almas_ganhas = 0
		var saida := P.aplicar_prestigio(entrada)
		_ok(saida == esperado and not is_same(entrada, saida) and entrada.almas_ganhas == 3,
			"Bloqueio sem consumo no nivel %d" % nivel)


func _testar_economia() -> void:
	var curva := {-1: 0, 0: 0, 100: 1, 1000: 3, 10000: 10, 100000: 31, 1000000: 100}
	for ouro in curva:
		_igual(P.calcular_almas(ouro), curva[ouro], "%d ouro -> %d Almas" % [ouro, curva[ouro]])
	var bonus := {0: 1.0, 1: 1.05, 10: 1.5, 100: 6.0}
	for almas in bonus:
		_aprox(P.multiplicador_permanente(almas), bonus[almas], "Multiplicador com %d Almas" % almas)
	_igual(P.calcular_almas_ganhas(1000, 3), 0, "Delta sem ouro novo")
	_igual(P.calcular_almas_ganhas(1000, 4), 0, "Delta nunca negativo")
	_igual(P.calcular_almas_ganhas(1600, 3), 1, "Delta no marco seguinte")
	# O ouro total da corrida vem do nivel (1 + ouro/100).
	_aprox(P.ouro_total_da_corrida(10), 900.0, "Nivel 10 equivale a 900 de ouro total")
	_aprox(P.ouro_total_da_corrida(1), 0.0, "Nivel 1 nao tem ouro acumulado")
	_igual(P.calcular_almas(P.ouro_total_da_corrida(10)), 3, "Nivel 10 rende 3 Almas")


func _testar_transicao() -> void:
	# O estado espelha o jogo REAL: nao existe "upgrades" nem "ouro_total".
	var entrada := {
		"ouro": 123, "nivel": 11, "ouro_por_segundo": 12.0, "dano_clique": 7.0,
		"dano_auto": 4.0, "nivel_ops": 3, "nivel_dano": 2, "nivel_auto": 1,
		"nivel_cura": 2, "nivel_veneno": 1, "inimigo_numero": 7,
		"olho_adaptacao": 0.8, "leitura_dps": 0.5, "leitura_cura": 0.3,
		"leitura_veneno": 0.2, "eixo_alvo": "dps", "cooldown_troca": 5,
		"almas_totais": 10, "prestigios": 2, "conquistas": [{"id": 1}]
	}
	var original := entrada.duplicate(true)
	var saida := P.aplicar_prestigio(entrada)
	var campos := P.campos_resetados()
	var leitura := ["olho_adaptacao", "leitura_dps", "leitura_cura", "leitura_veneno",
		"eixo_alvo", "cooldown_troca"]
	_ok(leitura.all(campos.has), "A leitura do chefe esta na matriz de reset")
	_ok(campos.has("nivel_ops") and campos.has("nivel_cura") and campos.has("nivel_veneno"),
		"Upgrades de estilo estao na matriz de reset")
	_ok(not campos.has("upgrades") and not campos.has("ouro_total"),
		"A matriz nao usa chaves ficticias")

	# A corrida volta ao começo: ouro e upgrades a zero, nivel e inimigo a 1,
	# curvas de producao na BASE (zero seria producao nenhuma).
	_ok(saida.ouro == 0 and saida.nivel == 1 and saida.inimigo_numero == 1,
		"Reset da corrida")
	_ok(saida.nivel_ops == 0 and saida.nivel_dano == 0 and saida.nivel_auto == 0
		and saida.nivel_cura == 0 and saida.nivel_veneno == 0, "Upgrades zerados")
	_aprox(saida.ouro_por_segundo, BalanceCurves.OPS_BASE, "Producao passiva na base")
	_aprox(saida.dano_clique, BalanceCurves.DANO_BASE, "Dano do clique na base")
	_aprox(saida.dano_auto, BalanceCurves.AUTO_BASE, "Dano automatico na base")

	# O chefe esquece o estilo do jogador (brief §3.10).
	var leitura_zerada := true
	for campo in leitura:
		if not _esta_zerado(saida.get(campo)):
			leitura_zerada = false
	_ok(leitura_zerada, "Chefe esquece a leitura do jogador")

	# As Almas somam ao saldo historico e o contador de prestigios sobe.
	_ok(saida.almas_ganhas == 3 and saida.almas_totais == 13, "Saldo historico mais ganho")
	_igual(saida.prestigios, 3, "Contador de prestigios")
	_igual(saida.conquistas, original.conquistas, "Conquistas preservadas")

	# Repetir o prestígio no estado já resetado nao duplica premio.
	var repeticao := P.aplicar_prestigio(saida)
	_ok(repeticao.almas_ganhas == 0 and repeticao.almas_totais == 13
		and repeticao.prestigios == 3, "Repeticao nao duplica premio")

	# A entrada nunca e alterada (imutabilidade).
	saida.conquistas[0].id = 2
	_igual(entrada, original, "Entrada imutavel e copia profunda")


func _ok(condicao: bool, mensagem: String) -> void:
	if condicao:
		testes_passaram += 1
		print("PASS ", mensagem)
	else:
		testes_falharam += 1
		print("FAIL ", mensagem)


func _igual(atual: Variant, esperado: Variant, mensagem: String) -> void:
	_ok(atual == esperado, mensagem)


func _aprox(atual: float, esperado: float, mensagem: String) -> void:
	_ok(is_equal_approx(atual, esperado), mensagem)


# O reset zera numeros e limpa o eixo lido (String vazia).
#
# GDScript 4 nao compara String com int: o teste precisa olhar o tipo antes
# de comparar, senao o `==` lanca erro em vez de devolver falso.
func _esta_zerado(valor: Variant) -> bool:
	if valor is String:
		return valor == ""
	if valor is float or valor is int:
		return is_zero_approx(float(valor))
	return valor == null

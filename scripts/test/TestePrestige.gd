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
		testes_passaram, testes_falharam, testes_passaram + testes_falharam
	])
	quit(1 if testes_falharam > 0 else 0)


func _testar_limites() -> void:
	_ok(not P.pode_prestigiar(9), "Nivel 9 bloqueado")
	_ok(P.pode_prestigiar(10), "Nivel 10 liberado")
	_ok(P.pode_prestigiar(11), "Nivel 11 liberado")
	for nivel in [-1, 0, 9]:
		var entrada := {"nivel": nivel, "ouro_total": 900, "almas_ganhas": 3, "ouro": 7}
		var esperado := entrada.duplicate(true)
		esperado.almas_ganhas = 0
		var saida := P.aplicar_prestigio(entrada)
		_ok(saida == esperado and not is_same(entrada, saida) and entrada.almas_ganhas == 3,
			"Bloqueio sem consumo no nivel %d" % nivel)
	for ouro in [-100, 0]:
		var entrada := {"nivel": 10, "ouro_total": ouro, "prestigios": 2}
		var saida := P.aplicar_prestigio(entrada)
		_ok(saida.almas_ganhas == 0 and saida.prestigios == 2, "Sem premio com ouro %d" % ouro)
	_igual(P.aplicar_prestigio({"nivel": 10, "ouro_total": 900}).almas_ganhas, 3, "Limiar de 900")
	_igual(P.aplicar_prestigio({"nivel": 10, "ouro_total": 1}).almas_ganhas, 1, "Minimo de 1 Alma")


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


func _testar_transicao() -> void:
	var entrada := {
		"ouro": 123, "ouro_total": 1000, "nivel": 11, "inimigo_numero": 7,
		"upgrades": {"dano": 4}, "olho_adaptacao": 0.8, "leitura_dps": 0.5,
		"leitura_cura": 0.3, "leitura_veneno": 0.2, "eixo_alvo": 2, "cooldown_troca": 5,
		"almas_totais": 10, "prestigios": 2, "conquistas": [{"id": 1}]
	}
	var original := entrada.duplicate(true)
	var saida := P.aplicar_prestigio(entrada)
	var campos := P.campos_resetados()
	var reset := ["ouro", "ouro_total", "nivel", "inimigo_numero", "upgrades"]
	var leitura := ["olho_adaptacao", "leitura_dps", "leitura_cura", "leitura_veneno",
		"eixo_alvo", "cooldown_troca"]
	_ok(campos.size() == 11 and (reset + leitura).all(campos.has), "Matriz dos 11 campos")
	_ok(saida.ouro == 0 and saida.ouro_total == 0 and saida.nivel == 0
		and saida.inimigo_numero == 0 and saida.upgrades == {}, "Reset da corrida")
	_ok(leitura.all(func(campo): return saida.get(campo) == 0), "Chefe esquece os seis campos")
	_ok(saida.almas_ganhas == 3 and saida.almas_totais == 13, "Saldo historico mais ganho")
	_igual(saida.prestigios, 3, "Contador de prestigios")
	_igual(saida.conquistas, original.conquistas, "Conquistas preservadas")
	var repeticao := P.aplicar_prestigio(saida)
	_ok(repeticao.almas_ganhas == 0 and repeticao.almas_totais == 13
		and repeticao.prestigios == 3, "Repeticao nao duplica premio")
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

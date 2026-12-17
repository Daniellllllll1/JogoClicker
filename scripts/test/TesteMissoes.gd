extends SceneTree

const Curvas = preload("res://data/mission_curves.gd")
const Gerente = preload("res://scripts/autoload/MissionManager.gd")

var _pass := 0
var _fail := 0
var _avisos := 0
var _premios := []


func _initialize() -> void:
	_testar_curvas()
	_testar_eventos()
	_testar_save()
	_testar_corrupcao()
	print("PASS: %d | FAIL: %d | TOTAL: %d" % [_pass, _fail, _pass + _fail])
	quit(1 if _fail else 0)


func _testar_curvas() -> void:
	_igual(1, Curvas.nivel(99), "Nivel inicial")
	_igual(2, Curvas.nivel(100), "Nivel derivado do ouro")
	var bases := {"cliques": [25, 40], "abates": [10, 60], "ouro": [150, 120],
		"curas": [15, 70], "veneno": [10, 70], "chefe": [1, 250]}
	for tipo in bases:
		_igual(bases[tipo], [Curvas.alvo(tipo, 1), Curvas.recompensa(tipo, 1)], tipo)
	_igual(25, Curvas.alvo("cliques", 4), "Antes da faixa")
	_igual(50, Curvas.alvo("cliques", 5), "Alvo na faixa")
	_igual(250, Curvas.alvo("cliques", 100), "Teto do alvo")
	_igual(80, Curvas.recompensa("cliques", 5), "Recompensa por nivel")
	_igual(840, Curvas.recompensa("cliques", 100), "Premio sem teto do alvo")
	_igual(74, Curvas.recompensa("curas", 1, 1), "Arredondamento")
	_aprox(1.0, Curvas.bonus_streak(0), 0.00001, "Bonus inicial")
	_aprox(1.95, Curvas.bonus_streak(19), 0.00001, "Antes do teto")
	_aprox(2.0, Curvas.bonus_streak(20), 0.00001, "Teto")
	_aprox(2.0, Curvas.bonus_streak(100), 0.00001, "Bonus limitado")


func _testar_eventos() -> void:
	var g := Gerente.new()
	_igual(3, g.obter_missoes().size(), "Tres slots iniciais")
	g.definir_semente(42)
	var outro := Gerente.new()
	outro.definir_semente(42)
	var painel := g.obter_missoes()
	_igual(painel, outro.obter_missoes(), "Mesmo painel com mesma semente")
	_igual(painel[0], g.missao_atual(), "Primeiro slot")
	var m: Dictionary = painel[0] if painel[0].alvo > 1 else painel[1]
	var indice := painel.find(m)
	g.painel_alterado.connect(func(): _avisos += 1)
	g.missao_concluida.connect(func(id, ouro, streak): _premios.append([id, ouro, streak]))
	g.registrar_evento(m.tipo, 0)
	g.registrar_evento(m.tipo, -1)
	g.registrar_evento("invalido", 100)
	_igual(painel, g.obter_missoes(), "Ignora valores nao positivos e tipo desconhecido")
	_igual(0, _avisos, "Evento ignorado nao sinaliza")
	g.registrar_evento(m.tipo, 1)
	var esperado := painel.duplicate(true)
	esperado[indice].progresso = 1
	_igual(esperado, g.obter_missoes(), "Somente tipo correspondente avanca")
	_igual(1, _avisos, "Avisa progresso")
	_igual(0, _premios.size(), "Sem premio parcial")
	g.registrar_evento(m.tipo, 9223372036854775807)
	_igual([[m.id, m.recompensa_ouro, 1]], _premios, "Uma emissao com ID, ouro e streak")
	_igual(2, _avisos, "Uma notificacao por evento efetivo")
	_igual(1, g.obter_streak(), "Incrementa streak")
	var depois := g.obter_missoes()
	_igual(3, depois.size(), "Reposicao imediata")
	_ok(depois[indice].id != m.id and depois[indice].tipo != m.tipo, "Novo slot")
	_ok(depois.all(func(x): return x.progresso == 0 and not x.concluida), "Sem excesso transferido")
	g.definir_ouro_total(400)
	_igual(Curvas.recompensa(depois[0].tipo, 5, 2), g.missao_atual().recompensa_ouro,
		"Atualiza previa com nivel e streak")
	g.registrar_evento(depois[0].tipo, depois[0].alvo)
	_igual(2, g.obter_streak(), "Segunda conclusao")
	_igual(Curvas.recompensa(depois[0].tipo, 5, 2), _premios[1][1], "Premio escalado emitido")
	_igual(Curvas.alvo(g.missao_atual().tipo, 5), g.missao_atual().alvo, "Sorteio no nivel atual")
	var anterior := g.obter_missoes()
	g.registrar_evento(anterior[0].tipo, 1)
	g.resetar_apos_prestigio()
	_igual(0, g.obter_streak(), "Prestigio zera streak")
	_igual(0, g.to_dict().missoes_concluidas, "Prestigio zera contador")
	_ok(g.obter_missoes().all(func(x): return x.progresso == 0 and x.alvo == Curvas.alvo(x.tipo, 1)),
		"Prestigio limpa progresso e nivel")
	_igual(3, g.obter_missoes().size(), "Prestigio restaura painel")
	_igual(2, _premios.size(), "Reset nao paga")
	outro.free()
	g.free()


func _testar_save() -> void:
	_premios.clear()
	var g := Gerente.new()
	var copia := Gerente.new()
	g.definir_semente(77)
	g.registrar_evento(g.missao_atual().tipo, g.missao_atual().alvo)
	var parcial: Dictionary = g.obter_missoes().filter(func(x): return x.alvo > 1).front()
	g.registrar_evento(parcial.tipo, 1)
	var estado := g.to_dict()
	var entrada := estado.duplicate(true)
	entrada["extra"] = true
	entrada.missoes[0]["extra"] = true
	var controle := entrada.duplicate(true)
	copia.missao_concluida.connect(func(id, ouro, streak): _premios.append([id, ouro, streak]))
	copia.aplicar_estado_salvo(entrada)
	_igual(controle, entrada, "Nao altera entrada")
	_igual(estado, copia.to_dict(), "Round-trip ignora campos desconhecidos")
	_igual(0, _premios.size(), "Restauracao sem premio")
	entrada.missoes[0].tipo = "invalido"
	copia.obter_missoes()[0].id = "modificado"
	copia.missao_atual().alvo = -1
	copia.to_dict().missoes.clear()
	_igual(estado, copia.to_dict(), "Copias independentes")
	copia.aplicar_estado_salvo(JSON.parse_string(JSON.stringify(estado)))
	_igual(estado, copia.to_dict(), "Round-trip JSON")
	for gerente in [g, copia]:
		gerente.registrar_evento(parcial.tipo, parcial.alvo)
	_igual(g.to_dict(), copia.to_dict(), "Proximo sorteio reproduzivel")
	g.free()
	copia.free()


func _testar_corrupcao() -> void:
	var g := Gerente.new()
	g.aplicar_estado_salvo({})
	_igual(3, g.obter_missoes().size(), "Save vazio")
	g.aplicar_estado_salvo({"versao": 1, "missoes": "erro", "semente": [], "streak": -2,
		"missoes_concluidas": {}})
	_ok(g.obter_streak() == 0 and g.obter_missoes().size() == 3, "Tipos corrompidos")
	var dados := g.to_dict()
	var valido: Dictionary = dados.missoes[1]
	dados.missoes[0].tipo = "desconhecido"
	dados.missoes[2].progresso = dados.missoes[2].alvo
	var mistos: Array = [null, [], {}, valido, {"concluida": "nao"}]
	mistos.append_array(dados.missoes)
	dados.missoes = mistos
	g.aplicar_estado_salvo(dados)
	var painel := g.obter_missoes()
	_igual(3, painel.size(), "Recompoe vagas")
	_ok(painel.has(valido) and painel.count(valido) == 1, "Preserva valido sem duplicar")
	_ok(painel.all(func(x): return Curvas.BASES.has(x.tipo) and x.progresso < x.alvo),
		"Descarta tipo invalido e progresso completo")
	var adulterado := g.to_dict()
	var missao := g.missao_atual()
	adulterado.missoes[0].recompensa_ouro = 999999
	g.aplicar_estado_salvo(adulterado)
	_premios.clear()
	g.missao_concluida.connect(func(id, ouro, streak): _premios.append([id, ouro, streak]))
	g.registrar_evento(missao.tipo, missao.alvo)
	_igual([[missao.id, missao.recompensa_ouro, 1]], _premios, "Save nao define o valor pago")
	g.free()


func _ok(condicao: bool, msg: String) -> void:
	if condicao:
		_pass += 1
		print("PASS ", msg)
	else:
		_fail += 1
		print("FAIL ", msg)


func _igual(esperado: Variant, obtido: Variant, msg: String) -> void:
	_ok(esperado == obtido, msg)


func _aprox(esperado: float, obtido: float, tolerancia: float, msg: String) -> void:
	_ok(absf(esperado - obtido) <= tolerancia, msg)

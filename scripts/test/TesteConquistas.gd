extends SceneTree

const Gerente = preload("res://scripts/autoload/AchievementManager.gd")
const Curvas = preload("res://data/achievement_curves.gd")

var _pass := 0
var _fail := 0


func _initialize() -> void:
	_testar_catalogo()
	_testar_eventos()
	_testar_reentrada()
	_testar_carreira()
	_testar_save()
	_testar_validacao()
	print("PASS: %d | FAIL: %d | TOTAL: %d" % [_pass, _fail, _pass + _fail])
	quit(1 if _fail > 0 else 0)


func _observar(g: Gerente) -> Array:
	var sinais := []
	g.conquista_desbloqueada.connect(func(id, titulo, ouro): sinais.append([id, titulo, ouro]))
	return sinais


func _progresso(g: Gerente, id: String) -> int:
	for item in g.obter_conquistas():
		if item.id == id:
			return item.progresso
	return -1


func _testar_catalogo() -> void:
	var g := Gerente.new()
	var lista := g.obter_conquistas()
	var ids := {}
	for item in lista:
		ids[item.id] = true
	_igual(20, lista.size(), "Catalogo completo")
	_igual(20, ids.size(), "IDs unicos")
	_ok(lista.all(func(x):
		return (x.titulo != "" and x.descricao != "" and x.alvo > 0
			and x.recompensa_ouro > 0 and not x.desbloqueada)
	), "Metadados e estado inicial")
	_igual([], g.para_steam(), "Steam vazio no inicio")
	_ok(not g.esta_desbloqueada("ausente"), "ID desconhecido")
	lista[0].titulo = "Editado"
	lista.clear()
	_igual(Curvas.CATALOGO[0].titulo, g.obter_conquistas()[0].titulo, "Catalogo independente")
	var sinais := _observar(g)
	for tipo in g.to_dict().contadores:
		g.registrar_evento(tipo, Curvas.MAX_CONTADOR)
	g.definir_nivel(Curvas.MAX_CONTADOR)
	_igual(ids.keys(), g.obter_desbloqueadas(), "Todos os tipos atingem seus marcos")
	_igual(20, sinais.size(), "Um premio por conquista")
	g.registrar_evento("ouro", 1)
	_igual(Curvas.MAX_CONTADOR, g.to_dict().contadores.ouro, "Sem estouro do contador")
	g.free()


func _testar_eventos() -> void:
	var g := Gerente.new()
	var sinais := _observar(g)
	var inicial := g.to_dict()
	g.registrar_evento("cliques", 0)
	g.registrar_evento("abates", -1)
	g.registrar_evento("desconhecido", 100)
	g.registrar_evento("nivel", 50)
	_igual(inicial, g.to_dict(), "Ignora valor nao positivo, tipo desconhecido e evento nivel")
	_igual([], sinais, "Eventos ignorados nao emitem sinais")
	g.registrar_evento("cliques", 99)
	_igual(99, g.to_dict().contadores.cliques, "Soma cliques")
	_igual(0, g.to_dict().contadores.abates, "Outro contador intacto")
	_igual(1, _progresso(g, "primeiro_clique"), "Progresso limitado ao alvo")
	_igual(99, _progresso(g, "cem_cliques"), "Progresso abaixo do alvo")
	_igual([["primeiro_clique", g.obter_conquistas()[0].titulo, 25]], sinais, "Payload do sinal")
	_ok(not g.esta_desbloqueada("cem_cliques"), "Nao antecipa marco")
	g.registrar_evento("cliques", 1)
	_ok(g.esta_desbloqueada("cem_cliques"), "Desbloqueia no limite")
	g.registrar_evento("cliques", 20)
	_igual(2, sinais.size(), "Nao reemite premios")
	_igual(100, _progresso(g, "cem_cliques"), "Progresso travado")
	_igual(120, _progresso(g, "mil_cliques"), "Excedente conta para proximo alvo")
	g.free()


func _testar_reentrada() -> void:
	var g := Gerente.new()
	var sinais := _observar(g)
	g.conquista_desbloqueada.connect(func(_id, _titulo, ouro):
		g.registrar_evento("ouro", ouro)
	)
	g.registrar_evento("ouro", 100000)
	_igual(2, sinais.size(), "Dois marcos simultaneos sem repeticao no retorno de ouro")
	_igual(100310, g.to_dict().contadores.ouro, "Ouro adicional apenas pelo consumidor")
	g.free()


func _testar_carreira() -> void:
	var g := Gerente.new()
	var sinais := _observar(g)
	g.definir_nivel(10)
	g.registrar_evento("cliques", 40)
	g.registrar_evento("prestigio", 1)
	g.definir_nivel(1)
	_ok(g.esta_desbloqueada("nivel_dez"), "Prestigio preserva conquista de nivel")
	_igual(10, _progresso(g, "nivel_cinquenta"), "Preserva maior nivel")
	_igual(40, _progresso(g, "cem_cliques"), "Prestigio preserva progresso parcial")
	g.definir_nivel(10)
	_igual(3, sinais.size(), "Voltar ao mesmo nivel nao premia novamente")
	_igual(["ACH_PRIMEIRO_CLIQUE", "ACH_NIVEL_DEZ", "ACH_PRIMEIRO_PRESTIGIO"],
		g.para_steam(), "Steam em ordem de catalogo e somente desbloqueadas")
	g.registrar_evento("cliques", 60)
	_ok(g.esta_desbloqueada("cem_cliques"), "Soma entre corridas")
	g.registrar_evento("prestigio", 4)
	_ok(g.esta_desbloqueada("cinco_prestigios"), "Prestigios acumulados")
	g.free()


func _testar_save() -> void:
	var g := Gerente.new()
	g.definir_nivel(17)
	g.registrar_evento("curas", 42)
	g.registrar_evento("almas", 7)
	var original := g.to_dict()
	var entrada := original.duplicate(true)
	var copia := Gerente.new()
	var sinais := _observar(copia)
	copia.aplicar_estado_salvo(entrada)
	_igual(original, entrada, "Carga nao altera entrada")
	_igual(original, copia.to_dict(), "Round-trip identico")
	copia.aplicar_estado_salvo(JSON.parse_string(JSON.stringify(original)))
	_igual(original, copia.to_dict(), "Round-trip JSON")
	_igual([], sinais, "Restauracao nao premia")
	entrada.contadores.curas = 0
	entrada.desbloqueadas.clear()
	copia.to_dict().contadores.clear()
	copia.obter_desbloqueadas().clear()
	copia.para_steam().clear()
	_igual(original, copia.to_dict(), "Estado isolado das copias")
	copia.aplicar_estado_salvo({"versao": 1, "contadores": {"abates": 101}, "nivel": 50})
	_igual(["primeiro_abate", "cem_abates", "nivel_dez", "nivel_cinquenta"],
		copia.obter_desbloqueadas(), "Recupera marcos de contador e nivel sem IDs")
	_igual([], sinais, "Contador acima do alvo nao paga no carregamento")
	copia.registrar_evento("abates", 1)
	_igual([], sinais, "Primeiro evento apos carga nao repete premios")
	copia.registrar_evento("abates", 898)
	_igual(1, sinais.size(), "Novo marco apos carga premia uma vez")
	copia.free()
	g.free()


func _testar_validacao() -> void:
	var g := Gerente.new()
	var inicial := g.to_dict()
	g.aplicar_estado_salvo({})
	_igual(inicial, g.to_dict(), "Save vazio")
	g.aplicar_estado_salvo({"contadores": [], "desbloqueadas": {}, "nivel": "alto"})
	_igual(inicial, g.to_dict(), "Tipos de campos invalidos")
	g.aplicar_estado_salvo({"versao": -1, "nivel": 50})
	_igual(inicial, g.to_dict(), "Versao invalida")
	g.aplicar_estado_salvo({
		"extra": true, "nivel": -2,
		"contadores": {"abates": -1, "ouro": INF, "curas": 2.5, "almas": [], "fora": 99},
		"desbloqueadas": [null, 3, {}, "fora", "primeiro_chefe", "primeiro_chefe"]
	})
	var salvo := g.to_dict()
	_ok(not salvo.has("extra") and not salvo.contadores.has("fora"), "Ignora chaves desconhecidas")
	_igual(0, salvo.contadores.abates, "Contador negativo vira zero")
	_igual(inicial.contadores, salvo.contadores, "Descarta valores corrompidos")
	_igual(["primeiro_chefe"], salvo.desbloqueadas, "Filtra IDs invalidos e repetidos")
	_igual(1, _progresso(g, "primeiro_chefe"), "ID permanente sem contador")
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

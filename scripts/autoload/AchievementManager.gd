extends Node

signal conquista_desbloqueada(id: String, titulo: String, recompensa_ouro: int)

const Curvas = preload("res://data/achievement_curves.gd")

var _contadores := _contadores_iniciais()
var _desbloqueadas := {}
var _nivel := Curvas.NIVEL_INICIAL


func _contadores_iniciais() -> Dictionary:
	var contadores := {}
	for meta in Curvas.CATALOGO:
		if meta.tipo != "nivel":
			contadores[meta.tipo] = 0
	return contadores


func registrar_evento(tipo: String, valor: int) -> void:
	if valor <= 0 or not _contadores.has(tipo):
		return
	var anterior: int = _contadores[tipo]
	var total := anterior + mini(valor, Curvas.MAX_CONTADOR - anterior)
	_contadores = _contadores.merged({tipo: total}, true)
	_verificar_marcos(tipo, total)


func definir_nivel(nivel: int) -> void:
	if nivel > _nivel:
		_nivel = nivel
		_verificar_marcos("nivel", _nivel)


func _verificar_marcos(tipo: String, total: int) -> void:
	var novas := {}
	for meta in Curvas.CATALOGO:
		if meta.tipo == tipo and total >= meta.alvo and not _desbloqueadas.has(meta.id):
			novas[meta.id] = meta
	if novas.is_empty():
		return
	# O pagamento de um prêmio pode disparar outro evento durante o sinal.
	_desbloqueadas = _desbloqueadas.merged(novas)
	for id in novas:
		var meta: Dictionary = novas[id]
		conquista_desbloqueada.emit(id, meta.titulo, meta.recompensa_ouro)


func _total(tipo: String) -> int:
	return _nivel if tipo == "nivel" else _contadores[tipo]


func obter_conquistas() -> Array:
	var lista := []
	for meta in Curvas.CATALOGO:
		var obtida := esta_desbloqueada(meta.id)
		lista.append(meta.merged({
			"desbloqueada": obtida,
			"progresso": meta.alvo if obtida else mini(meta.alvo, _total(meta.tipo))
		}))
	return lista


func obter_desbloqueadas() -> Array:
	var ids := []
	for meta in Curvas.CATALOGO:
		if esta_desbloqueada(meta.id):
			ids.append(meta.id)
	return ids


func esta_desbloqueada(id: String) -> bool:
	return _desbloqueadas.has(id)


func para_steam() -> Array:
	var ids := []
	for id in obter_desbloqueadas():
		ids.append(Curvas.PREFIXO_STEAM + id.to_upper().replace(" ", "_"))
	return ids


func to_dict() -> Dictionary:
	return {
		"versao": Curvas.VERSAO,
		"contadores": _contadores.duplicate(),
		"desbloqueadas": obter_desbloqueadas(),
		"nivel": _nivel
	}


func _inteiro_salvo(valor: Variant) -> int:
	if valor is int:
		return maxi(0, valor)
	# O decodificador JSON do Godot também representa inteiros como float.
	if valor is float and is_finite(valor) and valor > 0 and valor == floor(valor):
		return Curvas.MAX_CONTADOR if valor >= Curvas.MAX_CONTADOR else int(valor)
	return 0


func aplicar_estado_salvo(dados: Dictionary) -> void:
	var versao := _inteiro_salvo(dados.get("versao", Curvas.VERSAO))
	var salvo := dados if versao == Curvas.VERSAO else {}
	var contadores := _contadores_iniciais()
	var valores: Variant = salvo.get("contadores")
	if valores is Dictionary:
		for tipo in contadores:
			contadores[tipo] = _inteiro_salvo(valores.get(tipo))
	_contadores = contadores
	_nivel = maxi(Curvas.NIVEL_INICIAL, _inteiro_salvo(salvo.get("nivel")))

	# Reconciliação silenciosa: IDs permanentes e marcos já atingidos.
	var ids: Variant = salvo.get("desbloqueadas")
	var recuperadas := {}
	for meta in Curvas.CATALOGO:
		if _total(meta.tipo) >= meta.alvo or (ids is Array and ids.has(meta.id)):
			recuperadas[meta.id] = meta
	_desbloqueadas = recuperadas

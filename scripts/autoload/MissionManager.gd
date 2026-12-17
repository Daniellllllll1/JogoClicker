extends Node

signal painel_alterado()
signal missao_concluida(id: String, recompensa_ouro: int, streak: int)

const Curvas = preload("res://data/mission_curves.gd")

var _rng := RandomNumberGenerator.new()
var _semente: int = _rng.randi()
var _painel: Array[Dictionary] = []
var _nivel := Curvas.nivel(0)
var _streak := 0
var _concluidas := 0


func definir_ouro_total(total: float) -> void:
	var novo_nivel := Curvas.nivel(total)
	if novo_nivel != _nivel:
		_nivel = novo_nivel
		if not _painel.is_empty():
			_atualizar_premios()
			painel_alterado.emit()


func definir_semente(s: int) -> void:
	_semente = s
	_novo_painel()


func _novo_painel() -> void:
	_painel = []
	_completar_painel()
	painel_alterado.emit()


func _completar_painel() -> void:
	while _painel.size() < Curvas.MISSOES_POR_PAINEL:
		_painel.append(_sortear())


func _sortear() -> Dictionary:
	var tipos := Curvas.BASES.keys()
	for missao in _painel:
		tipos.erase(missao.tipo)
	# Cada sorteio parte de uma semente independente, inclusive após carregar JSON.
	_rng.seed = _semente
	var tipo: String = tipos[_rng.randi_range(0, tipos.size() - 1)]
	_semente = _rng.randi()
	return {
		"id": "%s-%d-%d" % [tipo, _concluidas, _semente],
		"tipo": tipo, "alvo": Curvas.alvo(tipo, _nivel), "progresso": 0,
		"concluida": false, "recompensa_ouro": _premio(tipo)
	}


func _premio(tipo: String) -> int:
	return Curvas.recompensa(tipo, _nivel, _streak + 1)


func _atualizar_premios() -> void:
	for i in _painel.size():
		_painel[i] = _painel[i].merged({"recompensa_ouro": _premio(_painel[i].tipo)}, true)


func registrar_evento(tipo: String, valor: int) -> void:
	if valor <= 0 or not Curvas.BASES.has(tipo):
		return
	_completar_painel()
	for i in _painel.size():
		var atual := _painel[i]
		if atual.tipo != tipo:
			continue
		var progresso: int = atual.progresso + mini(valor, atual.alvo - atual.progresso)
		var concluida: bool = progresso == atual.alvo
		var nova := atual.merged({"progresso": progresso, "concluida": concluida}, true)
		if concluida:
			# A prévia gravada no save não autoriza o pagamento.
			var recompensa := _premio(tipo)
			_streak += 1
			_concluidas += 1
			_painel[i] = _sortear()
			_atualizar_premios()
			missao_concluida.emit(nova.id, recompensa, _streak)
		else:
			_painel[i] = nova
		painel_alterado.emit()
		return


func obter_missoes() -> Array:
	_completar_painel()
	return _painel.duplicate(true)


func obter_streak() -> int:
	return _streak


func missao_atual() -> Dictionary:
	_completar_painel()
	return _painel.front().duplicate(true)


func resetar_apos_prestigio() -> void:
	_nivel = Curvas.nivel(0)
	_streak = 0
	_concluidas = 0
	_novo_painel()


func to_dict() -> Dictionary:
	return {
		"versao": Curvas.VERSAO, "missoes": obter_missoes(), "streak": _streak,
		"missoes_concluidas": _concluidas, "semente": _semente
	}


# JSON converte inteiros em floats. Nunca converter objetos, strings ou frações.
func _inteiro(valor: Variant, padrao: int = 0) -> int:
	if valor is int:
		return valor
	if valor is float and is_finite(valor) and valor == floor(valor) and int(valor) == valor:
		return int(valor)
	return padrao


func _restaurar_missao(item: Variant) -> void:
	if not item is Dictionary or not item.get("concluida") is bool or item.concluida:
		return
	var tipo: Variant = item.get("tipo")
	var id: Variant = item.get("id")
	if not tipo is String or not Curvas.BASES.has(tipo) or not id is String or id.is_empty():
		return
	for ativa in _painel:
		if ativa.tipo == tipo or ativa.id == id:
			return
	var alvo := _inteiro(item.get("alvo"))
	var progresso := _inteiro(item.get("progresso"), -1)
	var premio := _inteiro(item.get("recompensa_ouro"))
	var base: int = Curvas.BASES[tipo].alvo
	if alvo <= 0 or alvo > base * Curvas.TETO_ALVO or alvo % base != 0:
		return
	if progresso < 0 or progresso >= alvo or premio <= 0:
		return
	_painel.append({
		"id": id, "tipo": tipo, "alvo": alvo, "progresso": progresso,
		"concluida": false, "recompensa_ouro": premio
	})


func aplicar_estado_salvo(dados: Dictionary) -> void:
	var salvo := dados if _inteiro(dados.get("versao")) == Curvas.VERSAO else {}
	_semente = _inteiro(salvo.get("semente"), _rng.randi())
	_concluidas = maxi(0, _inteiro(salvo.get("missoes_concluidas")))
	_streak = clampi(_inteiro(salvo.get("streak")), 0, _concluidas)
	_painel = []
	var itens: Variant = salvo.get("missoes")
	if itens is Array:
		for item in itens:
			_restaurar_missao(item)
			if _painel.size() == Curvas.MISSOES_POR_PAINEL:
				break
	_completar_painel()
	painel_alterado.emit()

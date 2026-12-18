extends Node

# ==============================================================================
# Veneno — stacks de DoT no INIMIGO, com tick deterministico.
#
# O alvo e o Combat da cena: o dano por tick passa por `aplicar_dano_veneno()`,
# que ja respeita a imunidade do Monolito Vitreo (brief §4.4/§8.5). Este script
# nao decide imunidade: ele apenas reporta, no sinal `tick_aplicado`, se o dano
# foi bloqueado.
#
# O tempo anda por `avancar_tempo()` (deterministico em testes) e o `_process`
# so repassa o delta do motor. Sem alvo valido, as stacks ficam guardadas e
# nenhum dano acontece.
# ==============================================================================

signal stacks_alteradas(stacks: int)
signal tick_aplicado(dano: float, bloqueado: bool)

var _stacks: int = 0
var _dano_por_stack: float = Onda2Curves.VENENO_DANO_POR_STACK
var _acumulado: float = 0.0
var _alvo: Node = null

func _process(delta: float) -> void:
	avancar_tempo(delta)

# Define o inimigo alvo do veneno (o Combat da cena).
func definir_alvo(alvo: Node) -> void:
	_alvo = alvo

# Dano aplicado por stack a cada tick (vem do upgrade de veneno via curvas).
func definir_dano_por_stack(valor: float) -> void:
	if valor <= 0.0 or not is_finite(valor):
		return
	_dano_por_stack = valor

func obter_dano_por_stack() -> float:
	return _dano_por_stack

# Adiciona stacks (limitado a Onda2Curves.VENENO_STACKS_MAX).
# Devolve quantas stacks foram realmente adicionadas (0 no limite ou em
# entrada invalida, sem emitir sinal).
func aplicar_stacks(quantidade: int) -> int:
	if quantidade <= 0:
		return 0
	var antes: int = _stacks
	var novo: int = mini(_stacks + quantidade, Onda2Curves.VENENO_STACKS_MAX)
	if novo == _stacks:
		return 0
	_stacks = novo
	stacks_alteradas.emit(_stacks)
	return _stacks - antes

func obter_stacks() -> int:
	return _stacks

# Remove todo o veneno (novo inimigo, prestigio, derrota do alvo).
func limpar() -> void:
	if _stacks == 0 and _acumulado == 0.0:
		return
	_stacks = 0
	_acumulado = 0.0
	stacks_alteradas.emit(_stacks)

# Avanca o relogio do veneno `delta` segundos, aplicando um tick a cada
# Onda2Curves.VENENO_INTERVALO_TICK. O primeiro tick so acontece depois de um
# intervalo completo.
func avancar_tempo(delta: float) -> void:
	if delta <= 0.0 or _stacks <= 0:
		return
	_acumulado += delta
	# while em vez de if: um delta grande (lag/teste) aplica todos os ticks.
	var ticks: int = 0
	while _acumulado >= Onda2Curves.VENENO_INTERVALO_TICK and ticks < Onda2Curves.MAX_TICKS_POR_FRAME:
		_acumulado -= Onda2Curves.VENENO_INTERVALO_TICK
		ticks += 1
		_aplicar_tick()

# Um tick de veneno: chama o Combat (que trata a imunidade) e reporta.
func _aplicar_tick() -> void:
	if _alvo == null or not is_instance_valid(_alvo):
		return
	if _alvo.has_method("esta_derrotado") and _alvo.esta_derrotado():
		return
	var dano: float = _stacks * _dano_por_stack
	var aplicado: bool = false
	if _alvo.has_method("aplicar_dano_veneno"):
		aplicado = bool(_alvo.aplicar_dano_veneno(dano))
	tick_aplicado.emit(dano, not aplicado)

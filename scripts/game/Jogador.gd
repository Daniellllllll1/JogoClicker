extends Node

# ==============================================================================
# Jogador — vida, dano recebido, cura e renascimento.
#
# Brief §3.14: incremental nao tem game over classico. Ao chegar a zero o
# jogador CAI e volta sozinho depois de TEMPO_RENASCIMENTO, sem perder ouro,
# upgrades ou progresso (este script nem conhece esses recursos) e sem
# softlock: o renascimento e sempre agendado.
#
# A cura efetiva passa pelo multiplicador de punicao do EconomyManager
# (Sanguessuga de Prece, brief §4.4) com piso Onda2Curves.PISO_CURA. O acesso a
# economia e por NOME em tempo de execucao (como no AdaptationManager): este
# script nao depende de autoload para compilar, entao roda tambem em testes
# isolados.
#
# A HUD escuta `vida_alterada` e redesenha a barra; nada aqui guarda copia de
# estado da economia.
# ==============================================================================

signal vida_alterada(vida_atual: float, vida_maxima: float)
signal caiu()
signal renasceu()

const NOME_ECONOMIA: String = "EconomyManager"

# Vida do jogador (a maxima cresce com o upgrade de cura).
var vida_maxima: float = Onda2Curves.vida_maxima_jogador(0)
var vida_atual: float = Onda2Curves.vida_maxima_jogador(0)

# Tempo restante caido (s) e estado da queda.
var _tempo_renascimento: float = 0.0
var _caido: bool = false

func _process(delta: float) -> void:
	avancar_tempo(delta)

# Passo deterministico de tempo (testes e loop principal). Durante a queda o
# relogio corre ate o renascimento; fora dela nao ha nada a atualizar.
func avancar_tempo(delta: float) -> void:
	if delta <= 0.0 or not _caido:
		return
	_tempo_renascimento = maxf(0.0, _tempo_renascimento - delta)
	if _tempo_renascimento <= 0.0:
		_reviver()

# ------------------------------------------------------------------------------
# Vida
# ------------------------------------------------------------------------------

# Aplica dano. Devolve o dano efetivamente recebido.
# Ignora dano invalido (<= 0 ou nao finito) e dano enquanto caido.
func receber_dano(dano: float) -> float:
	if dano <= 0.0 or not is_finite(dano) or _caido:
		return 0.0
	var antes: float = vida_atual
	vida_atual = maxf(0.0, vida_atual - dano)
	vida_alterada.emit(vida_atual, vida_maxima)
	if vida_atual <= 0.0:
		_cair()
	return antes - vida_atual

# Cura o jogador e devolve o quanto foi realmente aplicado (ja com a punicao e
# limitado pela vida maxima). Ignora cura invalida e cura enquanto caido.
func curar(valor: float) -> float:
	if valor <= 0.0 or not is_finite(valor) or _caido:
		return 0.0
	var efetiva: float = valor * obter_multiplicador_cura()
	var antes: float = vida_atual
	vida_atual = minf(vida_maxima, vida_atual + efetiva)
	var aplicada: float = vida_atual - antes
	if aplicada > 0.0:
		vida_alterada.emit(vida_atual, vida_maxima)
	return aplicada

# Multiplicador de cura vigente (punicao do chefe), nunca abaixo do piso.
# Sem o autoload da economia (testes isolados), vale 1.0.
func obter_multiplicador_cura() -> float:
	var economia: Node = _obter_economia()
	var multiplicador: float = 1.0
	if economia != null:
		multiplicador = float(economia.get("multiplicador_cura"))
	return maxf(multiplicador, Onda2Curves.PISO_CURA)

# Vida maxima para um novo nivel do upgrade de cura. A vida atual acompanha o
# ganho (comprar vida nao pode deixar o jogador preso no valor antigo).
func definir_vida_maxima(nova_maxima: float) -> void:
	var maxima: float = maxf(1.0, nova_maxima)
	if is_equal_approx(maxima, vida_maxima):
		return
	var ganho: float = maxima - vida_maxima
	vida_maxima = maxima
	if not _caido:
		vida_atual = clampf(vida_atual + maxf(ganho, 0.0), 0.0, vida_maxima)
	vida_alterada.emit(vida_atual, vida_maxima)

# Volta ao estado inicial (novo jogo): vida cheia e de pe.
func reiniciar() -> void:
	_caido = false
	_tempo_renascimento = 0.0
	vida_atual = vida_maxima
	vida_alterada.emit(vida_atual, vida_maxima)

func esta_caido() -> bool:
	return _caido

func obter_tempo_renascimento_restante() -> float:
	return _tempo_renascimento if _caido else 0.0

# ------------------------------------------------------------------------------
# Queda e renascimento
# ------------------------------------------------------------------------------

func _cair() -> void:
	if _caido:
		return
	_caido = true
	_tempo_renascimento = Onda2Curves.TEMPO_RENASCIMENTO
	caiu.emit()

func _reviver() -> void:
	_caido = false
	_tempo_renascimento = 0.0
	vida_atual = vida_maxima * clampf(Onda2Curves.FRACAO_VIDA_RENASCIMENTO, 0.0, 1.0)
	vida_alterada.emit(vida_atual, vida_maxima)
	renasceu.emit()

# Localiza o autoload da economia pela raiz da arvore (sem dependencia de
# compilacao no identificador do autoload).
func _obter_economia() -> Node:
	var laco: MainLoop = Engine.get_main_loop()
	if laco == null or not laco is SceneTree:
		return null
	var raiz: Node = (laco as SceneTree).root
	if raiz == null:
		return null
	return raiz.get_node_or_null(NOME_ECONOMIA)

extends Node

# Este script não exige nós obrigatórios na cena, mas pode ser ligado a um
# Node2D/Sprite que represente o inimigo visualmente, se desejado.

# Vida do inimigo atual
var vida_atual: int = 10
# Vida máxima do inimigo atual (escala com o número do inimigo)
var vida_maxima: int = 10
# Recompensa base em ouro por derrotar um inimigo
var recompensa_base: int = 5
# Número sequencial do inimigo (aumenta a cada derrota)
var inimigo_numero: int = 1

func _ready() -> void:
	reiniciar_inimigo()

# Aplica dano ao inimigo. O dano não pode reduzir a vida abaixo de zero.
func aplicar_dano(dano: int) -> void:
	vida_atual -= dano
	if vida_atual < 0:
		vida_atual = 0

# Retorna true se o inimigo foi derrotado (vida zerada)
func inimigo_derrotado() -> bool:
	return vida_atual <= 0

# Retorna a recompensa em ouro pelo inimigo atual.
# CORREÇÃO B-09: retorna apenas recompensa_base (linear), sem multiplicar por
# inimigo_numero novamente, evitando crescimento quadrático da recompensa.
func obter_recompensa() -> int:
	var recompensa = recompensa_base
	return recompensa

# Reinicia o inimigo para o próximo (vida maior, recompensa maior)
func reiniciar_inimigo() -> void:
	inimigo_numero += 1
	vida_maxima = 10 + (inimigo_numero * 5)
	vida_atual = vida_maxima
	# CORREÇÃO B-09: recompensa base escala de forma linear (moderada) com o
	# número do inimigo, sem duplicar a escala em obter_recompensa().
	recompensa_base = 5 + (inimigo_numero * 3)

# Calcula o nível do jogador com base no ouro total acumulado
# (a cada 100 de ouro, sobe um nível)
# CORREÇÃO B-03: divisão inteira (//) para retornar int (ex: 150 → 2, nunca 2.5),
# compatível com formatação %d no HUD.
func calcular_nivel(ouro_total: int) -> int:
	return 1 + (ouro_total // 100)

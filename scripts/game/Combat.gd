extends Node2D

class_name Combat

# ==============================================================================
# Combat — vida, dano, recompensa e VARIANTE ADAPTATIVA do inimigo atual.
#
# Este script não exige nós obrigatórios na cena, mas pode ser ligado a um
# Node2D/Sprite que represente o inimigo visualmente, se desejado.
#
# As curvas vêm de `data/balance_curves.gd` (brief §4.6 e §9.5):
#   vida(n)        = 12 * 1.10^(n-1)
#   recompensa(n)  = 5  * 1.18^(n-1)
# A vida cresce MAIS DEVAGAR que a recompensa: é o que mantém o número de
# cliques para matar estável ao longo da progressão (12,6 → 9,6 → 8,5 → 5,9
# nas quatro faixas de 1–5, 6–20, 21–50, 51–100 inimigos).
#
# Nenhum número mágico aqui: tudo vem das curvas.
#
# --- Variante adaptativa (brief §4.4) ----------------------------------------
# O `AdaptationManager` é o DONO da punição. O Combat só CONSULTA a variante
# vigente para trocar a silhueta do inimigo e mostrar o selo de imunidade:
#   dps    -> Quebra-Cadência    (assets/chefes/quebra_cadencia.png)
#   cura   -> Sanguessuga de Prece(assets/chefes/sanguessuga_de_prece.png)
#   veneno -> Monólito Vítreo    (assets/chefes/monolito_vitreo.png) + selo
# O selo de imunidade é Prata Vítrea (#8FA3B0) sobre o corpo (brief §6.3).
# ==============================================================================

# --- Texturas da variante (brief §4.4 + inventário de assets) ----------------
const TEXTURA_BASE: Texture2D = preload("res://assets/inimigos/blob.png")
const TEXTURA_QUEBRA_CADENCIA: Texture2D = preload("res://assets/chefes/quebra_cadencia.png")
const TEXTURA_SANGUESSUGA: Texture2D = preload("res://assets/chefes/sanguessuga_de_prece.png")
const TEXTURA_MONOLITO: Texture2D = preload("res://assets/chefes/monolito_vitreo.png")

# Vida do inimigo atual
var vida_atual: float = BalanceCurves.VIDA_BASE
# Vida máxima do inimigo atual (escala com o número do inimigo)
var vida_maxima: float = BalanceCurves.VIDA_BASE
# Recompensa base em ouro por derrotar um inimigo
var recompensa_base: int = int(BalanceCurves.RECOMPENSA_BASE)
# Número sequencial do inimigo (aumenta a cada derrota)
var inimigo_numero: int = 1

# Variante adaptativa vigente (imutável; trocada por inteiro, nunca mutada).
var _variante_atual: EnemyVariant = EnemyVariant.neutro()

# Sinal emitido quando o inimigo é derrotado, passando a recompensa em ouro.
# Substitui o polling de inimigo_derrotado() feito anteriormente pelo Main.
signal inimigo_derrotado(recompensa: int)

@onready var sprite_inimigo: Sprite2D = get_node_or_null("SpriteInimigo")
@onready var selo_imunidade: TextureRect = get_node_or_null("SpriteInimigo/SeloImunidade")

func _ready() -> void:
	_configurar_inimigo(inimigo_numero)

# Aplica dano ao inimigo. O dano não pode reduzir a vida abaixo de zero.
# Quando a vida chega a 0, emite o sinal inimigo_derrotado com a recompensa
# calculada, para que o Main reaja sem fazer polling.
#
# Dano não-positivo é IGNORADO (LOW-04): um valor negativo "curaria" o inimigo
# e um valor zero reemitiria o sinal de derrota. Nenhuma entrada do jogador ou
# de um upgrade pode chegar aqui com valor inválido.
func aplicar_dano(dano: float) -> void:
	if dano <= 0.0 or not is_finite(dano):
		return

	vida_atual -= dano
	if vida_atual < 0.0:
		vida_atual = 0.0

	if vida_atual <= 0.0:
		var recompensa = obter_recompensa()
		inimigo_derrotado.emit(recompensa)

# Aplica dano CONTÍNUO (veneno / DoT).
#
# O Monólito Vítreo (punição do eixo veneno) torna o inimigo IMUNE a DoT: o
# dano é ignorado por inteiro. Esse é o caminho pronto para a Onda 2 (cura e
# veneno no gameplay) — hoje nada chama este método, mas a regra já vale.
func aplicar_dano_veneno(dano: float) -> bool:
	if dano <= 0.0 or not is_finite(dano):
		return false
	if _variante_atual.eh_imune_veneno():
		return false
	aplicar_dano(dano)
	return true

# Aplica a variante adaptativa vigente: troca a silhueta do inimigo e liga o
# selo de imunidade quando a variante for imune a veneno.
#
# IMUTABILIDADE: a variante entra inteira e nunca é reescrita aqui — o Combat
# só a consulta. Remover a punição devolve a silhueta base.
func aplicar_variante(variante: EnemyVariant) -> void:
	_variante_atual = variante
	_atualizar_visual()

# Remove a variante vigente (punição expirou ou o jogador trocou de eixo):
# volta à silhueta base e esconde o selo de imunidade.
func remover_variante() -> void:
	_variante_atual = EnemyVariant.neutro()
	_atualizar_visual()

# Variante adaptativa vigente (para consultas externas).
func obter_variante() -> EnemyVariant:
	return _variante_atual

# True se o inimigo atual é imune a dano contínuo (veneno).
func eh_imune_veneno() -> bool:
	return _variante_atual.eh_imune_veneno()

# Retorna true se o inimigo foi derrotado (vida zerada).
# Renomeado de inimigo_derrotado() para evitar colisão de nome com o sinal
# de mesmo nome (sinal e função não podem compartilhar identificador no GDScript).
func esta_derrotado() -> bool:
	return vida_atual <= 0.0

# Retorna a recompensa em ouro pelo inimigo atual.
# A recompensa NÃO é multiplicada de novo aqui: `recompensa_base` já carrega a
# curva completa. Multiplicar duas vezes causava crescimento quadrático (B-09).
func obter_recompensa() -> int:
	return recompensa_base

# Avança para o próximo inimigo (usado quando o atual é derrotado).
func reiniciar_inimigo() -> void:
	inimigo_numero += 1
	_configurar_inimigo(inimigo_numero)

# Define o número do inimigo e reconfigura vida e recompensa.
#
# Usado para reidratar o progresso salvo (HIGH-03): sem isso, cada boot
# recomeçaria no inimigo #1 e as curvas exponenciais de vida e recompensa
# nunca acumulariam entre sessões.
func definir_inimigo(indice: int) -> void:
	inimigo_numero = maxi(1, indice)
	_configurar_inimigo(inimigo_numero)

# Configura vida e recompensa do inimigo de índice informado (1-based).
func _configurar_inimigo(indice: int) -> void:
	vida_maxima = BalanceCurves.vida_inimigo(indice)
	vida_atual = vida_maxima
	recompensa_base = int(BalanceCurves.recompensa_inimigo(indice))

# Redesenha a silhueta do inimigo conforme a variante vigente.
func _atualizar_visual() -> void:
	# Os nós visuais são opcionais: o teste de persistência instancia o
	# Combat sem a cena, e um caminho nulo aqui derrubaria o teste inteiro.
	if sprite_inimigo != null:
		sprite_inimigo.texture = _textura_da_variante()
	if selo_imunidade != null:
		selo_imunidade.visible = _variante_atual.eh_imune_veneno()

# Textura correspondente ao eixo punido pela variante vigente.
func _textura_da_variante() -> Texture2D:
	match _variante_atual.obter_eixo_punido():
		EnemyVariant.EIXO_DPS:
			return TEXTURA_QUEBRA_CADENCIA
		EnemyVariant.EIXO_CURA:
			return TEXTURA_SANGUESSUGA
		EnemyVariant.EIXO_VENENO:
			return TEXTURA_MONOLITO
	return TEXTURA_BASE

# Calcula o nível do jogador com base no ouro total acumulado
# (a cada 100 de ouro, sobe um nível)
# CORREÇÃO B-03: divisão inteira via int(a / b) para retornar int (ex: 150 → 2,
# nunca 2.5), compatível com formatação %d no HUD.
# Godot 4 não possui o operador "//" de divisão inteira.
func calcular_nivel(ouro_total: int) -> int:
	return 1 + int(ouro_total / 100)

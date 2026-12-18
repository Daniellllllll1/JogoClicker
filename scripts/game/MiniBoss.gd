class_name MiniBoss
extends Control

# ==============================================================================
# MiniBoss — a cena da contra-medida (brief §4.4, AC-022).
#
# Quando o chefe adaptativo pune um eixo, a punição vira um mini-boss visível:
# o retrato é o sprite do inimigo que representa aquele eixo, e o selo de
# imunidade aparece só quando a variante bloqueia o veneno (Monólito Vítreo).
#
# A cena NÃO decide quando aparece: quem sabe é o Main, que a mostra quando a
# punição entra em vigor e a esconde quando a punição expira.
#
# Como o Combat e o Boss, o MiniBoss não conhece autoloads — ele é testável
# no modo `-s` e não decide nada sozinho.
# ==============================================================================

const EIXO_DPS: String = "dps"
const EIXO_CURA: String = "cura"
const EIXO_VENENO: String = "veneno"

const TEXTURA_QUEBRA_CADENCIA: Texture2D = preload("res://assets/chefes/quebra_cadencia.png")
const TEXTURA_SANGUESSUGA: Texture2D = preload("res://assets/chefes/sanguessuga_de_prece.png")
const TEXTURA_MONOLITO: Texture2D = preload("res://assets/chefes/monolito_vitreo.png")

@onready var retrato: TextureRect = get_node_or_null("Retrato")
@onready var selo: TextureRect = get_node_or_null("Selo")

# Mostra a contra-medida correspondente ao eixo punido.
func aplicar_variante(variante: EnemyVariant) -> void:
	if variante == null:
		apagar()
		return
	if retrato != null:
		retrato.texture = _textura_do_eixo(variante.obter_eixo_punido())
	if selo != null:
		selo.visible = variante.eh_imune_veneno()

# Limpa a cena da contra-medida (retrato vazio, selo escondido).
func apagar() -> void:
	if retrato != null:
		retrato.texture = null
	if selo != null:
		selo.visible = false

# Textura do retrato a partir do eixo punido.
#
# Devolve null para um eixo desconhecido: o retrato some em vez de mostrar a
# silhueta de outro eixo.
func _textura_do_eixo(eixo: String) -> Texture2D:
	match eixo:
		EIXO_DPS:
			return TEXTURA_QUEBRA_CADENCIA
		EIXO_CURA:
			return TEXTURA_SANGUESSUGA
		EIXO_VENENO:
			return TEXTURA_MONOLITO
	return null

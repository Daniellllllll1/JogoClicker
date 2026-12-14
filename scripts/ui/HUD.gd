extends Control

# Nós esperados na cena da HUD:
# - LabelOuro      (Label)  -> exibe a quantidade de ouro
# - LabelNivel     (Label)  -> exibe o nível atual
# - LabelOuroPS    (Label)  -> exibe o ouro por segundo
# - BotaoAtaque    (Button) -> botão para atacar o inimigo

@onready var label_ouro: Label = $LabelOuro
@onready var label_nivel: Label = $LabelNivel
@onready var label_ouro_por_segundo: Label = $LabelOuroPS
@onready var botao_ataque: Button = $BotaoAtaque

# Sinal emitido quando o jogador pressiona o botão de ataque
signal ataque_pressionado

func _ready() -> void:
	# Conecta o sinal do botão de ataque. NÃO inicializa os labels com valores
	# zerados hardcoded aqui: o _ready do filho (HUD) roda antes do _ready do pai
	# (Main), o que faria a HUD piscar (0, 1, 0.0) por 1 frame antes de Main
	# carregar o save e aplicar a recompensa offline.
	# Main é responsável por chamar atualizar_display(ouro, nivel, ouro_por_segundo)
	# APÓS carregar o save e aplicar recompensas offline.
	botao_ataque.pressed.connect(_on_botao_ataque_pressionado)

# Atualiza todos os textos da HUD em tempo real
func atualizar_display(ouro: int, nivel: int, ouro_por_segundo: float) -> void:
	label_ouro.text = "Ouro: %d" % ouro
	label_nivel.text = "Nível: %d" % nivel
	label_ouro_por_segundo.text = "Ouro por segundo: %.1f" % ouro_por_segundo

func _on_botao_ataque_pressionado() -> void:
	ataque_pressionado.emit()

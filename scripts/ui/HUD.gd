extends Control

# Nós esperados na cena da HUD:
# - LabelOuro              (Label)  -> exibe a quantidade de ouro
# - LabelNivel             (Label)  -> exibe o nível atual
# - LabelOuroPS            (Label)  -> exibe o ouro por segundo
# - LabelEvento            (Label)  -> exibe aviso quando evento de bônus está ativo
# - BotaoAtaque            (Button) -> botão para atacar o inimigo

@onready var label_ouro: Label = $LabelOuro
@onready var label_nivel: Label = $LabelNivel
@onready var label_ouro_por_segundo: Label = $LabelOuroPS
@onready var label_evento: Label = $LabelEvento
@onready var botao_ataque: Button = $BotaoAtaque

# Sinal emitido quando o jogador pressiona o botão de ataque
signal ataque_pressionado

# Limite acima do qual o ouro é formatado com sufixo K ou M (ex: 1500 -> "1.5K")
@export var limite_formatacao_k: int = 1000

func _ready() -> void:
	# Conecta o sinal do botão de ataque. NÃO inicializa os labels com valores
	# zerados hardcoded aqui: o _ready do filho (HUD) roda antes do _ready do pai
	# (Main), o que faria a HUD piscar (0, 1, 0.0) por 1 frame antes de Main
	# carregar o save e aplicar a recompensa offline.
	# Main é responsável por chamar atualizar_display(ouro, nivel, ouro_por_segundo)
	# APÓS carregar o save e aplicar recompensas offline.
	botao_ataque.pressed.connect(_on_botao_ataque_pressionado)

# Formata um valor de ouro usando sufixos K/M quando atinge o limite configurado.
# Preserva casas decimais quando relevante (ex: 1500 -> "1.5K", 1000000 -> "1M").
func formatar_ouro(valor: int) -> String:
	if valor >= 1_000_000:
		var milhoes = valor / 1_000_000.0
		if milhoes == floor(milhoes):
			return "%dM" % int(milhoes)
		return "%.1fM" % milhoes
	if valor >= limite_formatacao_k:
		var milhares = valor / 1000.0
		if milhares == floor(milhares):
			return "%dK" % int(milhares)
		return "%.1fK" % milhares
	return "%d" % valor

# Atualiza todos os textos da HUD em tempo real (usado na inicialização)
func atualizar_display(ouro: int, nivel: int, ouro_por_segundo: float) -> void:
	label_ouro.text = "Ouro: " + formatar_ouro(ouro)
	label_nivel.text = "Nível: %d" % nivel
	label_ouro_por_segundo.text = "Ouro por segundo: %.1f" % ouro_por_segundo

# Atualiza individualmente o label de ouro, aplicando formatação K/M.
func atualizar_ouro(valor: int) -> void:
	label_ouro.text = "Ouro: " + formatar_ouro(valor)

# Atualiza individualmente o label de nível.
func atualizar_nivel(valor: int) -> void:
	label_nivel.text = "Nível: %d" % valor

# Atualiza individualmente o label de ouro por segundo.
func atualizar_ouro_por_segundo(valor: float) -> void:
	label_ouro_por_segundo.text = "Ouro por segundo: %.1f" % valor

func _on_botao_ataque_pressionado() -> void:
	ataque_pressionado.emit()

# Mostra o indicador de evento ativo na HUD.
func mostrar_evento_ativo() -> void:
	label_evento.text = "EVENTO ATIVO 2X"
	label_evento.modulate = Color("#9B5DE5")  # roxo = evento/prestígio

# Esconde o indicador de evento quando o bônus termina.
func esconder_evento_ativo() -> void:
	label_evento.text = ""

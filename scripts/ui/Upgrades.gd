extends Control

# Nós esperados na cena de upgrades:
# - LabelCustoOuroPS     (Label) -> custo do upgrade de ouro por segundo
# - LabelCustoDanoClique (Label) -> custo do upgrade de dano do clique
# - BotaoComprarOuroPS   (Button) -> botão para comprar ouro por segundo
# - BotaoComprarDanoClique (Button) -> botão para comprar dano do clique
# - LabelNivelOuroPS     (Label) -> nível atual do upgrade de ouro por segundo
# - LabelNivelDanoClique (Label) -> nível atual do upgrade de dano do clique

@onready var label_custo_ops: Label = $LabelCustoOuroPS
@onready var label_custo_dano: Label = $LabelCustoDanoClique
@onready var botao_ops: Button = $BotaoComprarOuroPS
@onready var botao_dano: Button = $BotaoComprarDanoClique
@onready var label_nivel_ops: Label = $LabelNivelOuroPS
@onready var label_nivel_dano: Label = $LabelNivelDanoClique

# Custos base (crescem exponencialmente com o nível)
var custo_ops_base: int = 10
var custo_dano_base: int = 15

# Níveis comprados de cada upgrade
var nivel_ops: int = 0
var nivel_dano: int = 0

# Valores refletidos no jogo (sincronizados com Main.gd e SaveSystem)
var ouro_por_segundo: float = 1.0
var dano_clique: int = 1

# Sinal emitido quando qualquer upgrade é comprado
signal upgrade_comprado

func _ready() -> void:
	botao_ops.pressed.connect(_on_comprar_ops)
	botao_dano.pressed.connect(_on_comprar_dano)
	atualizar_display()

# Carrega os níveis salvos de upgrades e recalcula os valores do jogo.
# Define nivel_ops e nivel_dano a partir dos valores salvos e recalcula
# ouro_por_segundo (1.0 + nivel_ops) e dano_clique (1 + nivel_dano)
# baseados nestes níveis, mantendo a consistência com o SaveSystem.
func carregar_niveis(nivel_ops_salvo: int, nivel_dano_salvo: int) -> void:
	nivel_ops = nivel_ops_salvo
	nivel_dano = nivel_dano_salvo
	ouro_por_segundo = 1.0 + nivel_ops
	dano_clique = 1 + nivel_dano
	SaveSystem.ouro_por_segundo = ouro_por_segundo
	atualizar_display()

# Retorna um dicionário com os níveis atuais dos upgrades para salvamento.
func obter_niveis() -> Dictionary:
	var niveis: Dictionary = {}
	niveis["nivel_ops"] = nivel_ops
	niveis["nivel_dano"] = nivel_dano
	return niveis

# Compra um nível de ouro por segundo (custo crescente)
func _on_comprar_ops() -> void:
	var custo = int(custo_ops_base * pow(1.5, nivel_ops))
	if SaveSystem.ouro >= custo:
		SaveSystem.ouro -= custo
		nivel_ops += 1
		ouro_por_segundo += 1.0
		SaveSystem.ouro_por_segundo = ouro_por_segundo
		atualizar_display()
		upgrade_comprado.emit()

# Compra um nível de dano por clique (custo crescente)
func _on_comprar_dano() -> void:
	var custo = int(custo_dano_base * pow(1.5, nivel_dano))
	if SaveSystem.ouro >= custo:
		SaveSystem.ouro -= custo
		nivel_dano += 1
		dano_clique += 1
		atualizar_display()
		upgrade_comprado.emit()

# Atualiza os textos e habilita/desabilita os botões conforme o ouro disponível
func atualizar_display() -> void:
	var custo_ops = int(custo_ops_base * pow(1.5, nivel_ops))
	var custo_dano = int(custo_dano_base * pow(1.5, nivel_dano))

	label_custo_ops.text = "Custo: %d ouro" % custo_ops
	label_custo_dano.text = "Custo: %d ouro" % custo_dano
	label_nivel_ops.text = "Nível: %d" % nivel_ops
	label_nivel_dano.text = "Nível: %d" % nivel_dano

	botao_ops.disabled = SaveSystem.ouro < custo_ops
	botao_dano.disabled = SaveSystem.ouro < custo_dano

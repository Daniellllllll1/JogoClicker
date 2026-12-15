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

# Sinal emitido quando qualquer upgrade é comprado (assinatura preservada)
signal upgrade_comprado

func _ready() -> void:
	botao_ops.pressed.connect(_on_comprar_ops)
	botao_dano.pressed.connect(_on_comprar_dano)
	# Mantém os botões sincronizados com o ouro do EconomyManager
	EconomyManager.ouro_alterado.connect(atualizar_display)
	atualizar_display()

# Retorna o custo atual do upgrade de ouro por segundo com base no nível salvo
func obter_custo_ops() -> int:
	return int(EconomyManager.obter_custo_ops_base() * pow(1.5, EconomyManager.obter_nivel_ops()))

# Retorna o custo atual do upgrade de dano por clique com base no nível salvo
func obter_custo_dano() -> int:
	return int(EconomyManager.obter_custo_dano_base() * pow(1.5, EconomyManager.obter_nivel_dano()))

# Compra um nível de ouro por segundo (custo crescente, pago via EconomyManager)
func _on_comprar_ops() -> void:
	EconomyManager.comprar_upgrade_ops()
	atualizar_display()
	upgrade_comprado.emit()

# Compra um nível de dano por clique (custo crescente, pago via EconomyManager)
func _on_comprar_dano() -> void:
	EconomyManager.comprar_upgrade_dano()
	atualizar_display()
	upgrade_comprado.emit()

# Atualiza os textos e habilita/desabilita os botões conforme o ouro disponível.
# Toda leitura de estado é feita via EconomyManager (fonte única de verdade).
func atualizar_display() -> void:
	var custo_ops: int = obter_custo_ops()
	var custo_dano: int = obter_custo_dano()

	label_custo_ops.text = "Custo: %d ouro" % custo_ops
	label_custo_dano.text = "Custo: %d ouro" % custo_dano
	label_nivel_ops.text = "Nível: %d" % EconomyManager.obter_nivel_ops()
	label_nivel_dano.text = "Nível: %d" % EconomyManager.obter_nivel_dano()

	botao_ops.disabled = EconomyManager.obter_ouro() < custo_ops
	botao_dano.disabled = EconomyManager.obter_ouro() < custo_dano

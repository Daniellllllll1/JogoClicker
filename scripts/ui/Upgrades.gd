extends Control

class_name Upgrades

# ==============================================================================
# Upgrades — tela de compra de upgrades.
#
# Nós esperados na cena de upgrades (Upgrades.tscn):
# - PanelPrincipal/VBoxContainer/CardOps/LabelNivelOuroPS | LabelCustoOuroPS | BotaoComprarOuroPS
# - PanelPrincipal/VBoxContainer/CardDano/LabelNivelDanoClique | LabelCustoDanoClique | BotaoComprarDanoClique
# - PanelPrincipal/VBoxContainer/CardAuto/LabelNivelAuto | LabelCustoAuto | BotaoComprarAuto
#
# Os custos vêm do EconomyManager, que por sua vez lê `data/balance_curves.gd`.
# Esta tela NÃO guarda custo nenhum: é apenas apresentação.
# ==============================================================================

@onready var _label_nivel_ops: Label = $PanelPrincipal/VBoxContainer/CardOps/LabelNivelOuroPS
@onready var _label_custo_ops: Label = $PanelPrincipal/VBoxContainer/CardOps/LabelCustoOuroPS
@onready var _botao_ops: Button = $PanelPrincipal/VBoxContainer/CardOps/BotaoComprarOuroPS

@onready var _label_nivel_dano: Label = $PanelPrincipal/VBoxContainer/CardDano/LabelNivelDanoClique
@onready var _label_custo_dano: Label = $PanelPrincipal/VBoxContainer/CardDano/LabelCustoDanoClique
@onready var _botao_dano: Button = $PanelPrincipal/VBoxContainer/CardDano/BotaoComprarDanoClique

@onready var _label_nivel_auto: Label = $PanelPrincipal/VBoxContainer/CardAuto/LabelNivelAuto
@onready var _label_custo_auto: Label = $PanelPrincipal/VBoxContainer/CardAuto/LabelCustoAuto
@onready var _botao_auto: Button = $PanelPrincipal/VBoxContainer/CardAuto/BotaoComprarAuto

@onready var _label_nivel_cura: Label = $PanelPrincipal/VBoxContainer/CardCura/LabelNivelCura
@onready var _label_custo_cura: Label = $PanelPrincipal/VBoxContainer/CardCura/LabelCustoCura
@onready var _botao_cura: Button = $PanelPrincipal/VBoxContainer/CardCura/BotaoComprarCura

@onready var _label_nivel_veneno: Label = $PanelPrincipal/VBoxContainer/CardVeneno/LabelNivelVeneno
@onready var _label_custo_veneno: Label = $PanelPrincipal/VBoxContainer/CardVeneno/LabelCustoVeneno
@onready var _botao_veneno: Button = $PanelPrincipal/VBoxContainer/CardVeneno/BotaoComprarVeneno

# Sinal emitido quando qualquer upgrade é comprado (assinatura preservada)
signal upgrade_comprado
# Pedido de compra dos upgrades de estilo da Onda 2 (quem paga é o Main).
signal compra_estilo_solicitada(tipo: String)

func _ready() -> void:
	_botao_ops.pressed.connect(_on_comprar_ops)
	_botao_dano.pressed.connect(_on_comprar_dano)
	_botao_auto.pressed.connect(_on_comprar_auto)
	_botao_cura.pressed.connect(_on_comprar_cura)
	_botao_veneno.pressed.connect(_on_comprar_veneno)
	# Mantém os botões sincronizados com o ouro do EconomyManager.
	# O sinal ouro_alterado emite um int, mas atualizar_display() não recebe
	# argumentos; o wrapper descarta o valor e só redesenha.
	EconomyManager.ouro_alterado.connect(_on_ouro_alterado)
	atualizar_display()

# Handler do sinal ouro_alterado(int): ignora o valor e redesenha a tela
func _on_ouro_alterado(_novo_ouro: int) -> void:
	atualizar_display()

# --- Retornos de custo (delegados ao EconomyManager) ---

# Retorna o custo atual do upgrade de ouro por segundo.
func obter_custo_ops() -> int:
	return EconomyManager.obter_custo_ops()

# Retorna o custo atual do upgrade de dano por clique.
func obter_custo_dano() -> int:
	return EconomyManager.obter_custo_dano()

# Retorna o custo atual do upgrade de auto-ataque.
func obter_custo_auto() -> int:
	return EconomyManager.obter_custo_auto()

# --- Compras ---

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

# Compra um nível de auto-ataque (custo crescente, pago via EconomyManager)
func _on_comprar_auto() -> void:
	EconomyManager.comprar_upgrade_auto()
	atualizar_display()
	upgrade_comprado.emit()

# --- Upgrades de estilo da Onda 2 (cura e veneno) -----------------------------
# O custo e o estado vêm do Main (que guarda os níveis); esta tela só desenha
# e avisa o pedido de compra.

func _on_comprar_cura() -> void:
	compra_estilo_solicitada.emit("cura")

func _on_comprar_veneno() -> void:
	compra_estilo_solicitada.emit("veneno")

# Atualiza um card da Onda 2: nível, custo e disponibilidade pelo ouro atual.
func atualizar_card_onda2(tipo: String, nivel: int, custo: int, ouro: int) -> void:
	match tipo:
		"cura":
			_label_nivel_cura.text = "Nível: %d" % nivel
			_label_custo_cura.text = "Custo: %d ouro" % custo
			_botao_cura.disabled = ouro < custo
		"veneno":
			_label_nivel_veneno.text = "Nível: %d" % nivel
			_label_custo_veneno.text = "Custo: %d ouro" % custo
			_botao_veneno.disabled = ouro < custo

# Atualiza os textos e habilita/desabilita os botões conforme o ouro disponível.
# Toda leitura de estado é feita via EconomyManager (fonte única de verdade).
func atualizar_display() -> void:
	_atualizar_card(
		_label_nivel_ops, _label_custo_ops, _botao_ops,
		EconomyManager.obter_nivel_ops(), EconomyManager.obter_custo_ops()
	)
	_atualizar_card(
		_label_nivel_dano, _label_custo_dano, _botao_dano,
		EconomyManager.obter_nivel_dano(), EconomyManager.obter_custo_dano()
	)
	_atualizar_card(
		_label_nivel_auto, _label_custo_auto, _botao_auto,
		EconomyManager.obter_nivel_auto(), EconomyManager.obter_custo_auto()
	)

# Desenha um card de upgrade: nível, custo e estado do botão.
func _atualizar_card(
	label_nivel: Label,
	label_custo: Label,
	botao: Button,
	nivel: int,
	custo: int
) -> void:
	label_nivel.text = "Nível: %d" % nivel
	label_custo.text = "Custo: %d ouro" % custo
	botao.disabled = EconomyManager.obter_ouro() < custo

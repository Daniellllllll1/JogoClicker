extends Node2D

# Nós esperados na cena principal:
# - HUD (tipo HUD)         -> exibe ouro, nível, ouro por segundo e botão de ataque
# - Combat (tipo Combat)   -> gerencia vida do inimigo, dano por clique e recompensa
# - OfflineReward (tipo OfflineReward) -> calcula recompensa baseada no tempo offline
# - EventManager (tipo EventManager)   -> gerencia evento de tempo limitado com bônus
# - Upgrades (tipo Upgrades)           -> tela de upgrades (custo crescente, ouro_por_segundo e dano do clique)

@onready var hud: HUD = $HUD
@onready var combat: Combat = $Combat
@onready var offline_reward: OfflineReward = $OfflineReward
@onready var event_manager: EventManager = $EventManager
@onready var upgrades: Upgrades = $Upgrades

# Estado do jogo (sincronizado com SaveSystem)
var ouro: int = 0
var nivel: int = 1
var ouro_por_segundo: float = 1.0
var dano_clique: int = 1
var tempo_acumulado: float = 0.0

func _ready() -> void:
	# Carrega progresso salvo
	var save = SaveSystem
	ouro = save.ouro
	nivel = save.nivel
	ouro_por_segundo = save.ouro_por_segundo

	# B-01 / B-04: restaura dano por clique e níveis de upgrade salvos
	dano_clique = save.dano_clique
	upgrades.nivel_ops = save.nivel_ops
	upgrades.nivel_dano = save.nivel_dano
	upgrades.dano_clique = save.dano_clique

	# Aplica bônus/recompensa do tempo offline
	var recompensa_offline = offline_reward.calcular_recompensa(save.timestamp_saida)
	ouro += int(recompensa_offline)

	# Conecta sinais
	hud.ataque_pressionado.connect(_on_botao_ataque_pressionado)
	upgrades.upgrade_comprado.connect(_on_upgrade_comprado)

	# Atualiza o HUD inicialmente. Esta chamada ocorre APÓS carregar o save
	# (linhas 26-28) e APÓS aplicar a recompensa offline (linhas 31-32),
	# garantindo que a HUD exiba os valores reais do jogo e nunca os valores
	# zerados hardcoded (0, 1, 0.0) que eram definidos no _ready da HUD.
	hud.atualizar_display(ouro, nivel, ouro_por_segundo)

# Loop principal do jogo: acumula ouro por segundo e atualiza a UI
func _process(delta: float) -> void:
	tempo_acumulado += delta

	# A cada segundo completo, concede ouro_por_segundo (com bônus do evento, se ativo)
	if tempo_acumulado >= 1.0:
		var multiplicador = event_manager.get_bonus_multiplicador()
		var ouro_ganho = ouro_por_segundo * multiplicador
		ouro += int(ouro_ganho)
		tempo_acumulado = 0.0
		hud.atualizar_display(ouro, nivel, ouro_por_segundo)

# Chamado quando o jogador clica no botão de ataque (combate por clique)
func _on_botao_ataque_pressionado() -> void:
	var multiplicador = event_manager.get_bonus_multiplicador()
	var dano_total = int(dano_clique * multiplicador)
	combat.aplicar_dano(dano_total)

	if combat.inimigo_derrotado():
		var recompensa = combat.obter_recompensa()
		ouro += recompensa
		nivel = combat.calcular_nivel(ouro)
		hud.atualizar_display(ouro, nivel, ouro_por_segundo)
		combat.reiniciar_inimigo()

# Chamado quando um upgrade é comprado na tela de Upgrades
func _on_upgrade_comprado() -> void:
	# Sincroniza valores atualizados pelo Upgrades.gd
	ouro_por_segundo = SaveSystem.ouro_por_segundo
	dano_clique = upgrades.dano_clique
	hud.atualizar_display(ouro, nivel, ouro_por_segundo)

# Salva o jogo quando a janela é fechada
func _notification(what: int) -> void:
	if what == NotificationWMCloseRequest:
		var save = SaveSystem
		save.ouro = ouro
		save.nivel = nivel
		save.ouro_por_segundo = ouro_por_segundo
		# B-01 / B-04: persiste dano por clique e níveis de upgrade
		save.dano_clique = dano_clique
		save.nivel_ops = upgrades.nivel_ops
		save.nivel_dano = upgrades.nivel_dano
		save.timestamp_saida = Time.get_unix_time_from_system()
		save.salvar()
		get_tree().quit()

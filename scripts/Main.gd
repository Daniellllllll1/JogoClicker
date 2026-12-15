extends Node2D

# Nós esperados na cena principal:
# - HUD (tipo HUD)         -> exibe ouro, nível, ouro por segundo e botão de ataque
# - Combat (tipo Combat)   -> gerencia vida do inimigo, dano por clique e recompensa
# - OfflineReward (tipo OfflineReward) -> calcula recompensa baseada no tempo offline
# - EventManager (tipo EventManager)   -> gerencia evento de tempo limitado com bônus
# - Upgrades (tipo Upgrades)           -> tela de upgrades (custo crescente, ouro por segundo e dano do clique)

@onready var hud: HUD = $HUD
@onready var combat: Combat = $Combat
@onready var offline_reward: OfflineReward = $OfflineReward
@onready var event_manager: EventManager = $EventManager
@onready var upgrades: Upgrades = $Upgrades

# Acumulador do loop principal (pertence ao Main, não é estado de economia)
var tempo_acumulado: float = 0.0

func _ready() -> void:
	# Carrega o progresso salvo no EconomyManager (fonte única de verdade).
	# O EconomyManager não acessa o disco; o SaveSystem já está carregado.
	var save = SaveSystem
	EconomyManager.carregar_do_salve(
		save.ouro,
		save.nivel,
		save.ouro_por_segundo,
		save.dano_clique,
		save.nivel_ops,
		save.nivel_dano
	)

	# Sincroniza o display de Upgrades com os níveis carregados do save
	upgrades.atualizar_display()

	# Aplica bônus/recompensa do tempo offline (usa ouro_por_segundo real do jogador)
	var recompensa_offline = offline_reward.calcular_recompensa(
		save.timestamp_saida,
		EconomyManager.obter_ouro_por_segundo()
	)
	EconomyManager.ganhar_ouro(int(recompensa_offline))

	# Conecta sinais do EconomyManager para manter a HUD atualizada
	EconomyManager.ouro_alterado.connect(_atualizar_hud)
	EconomyManager.nivel_alterado.connect(_atualizar_hud)
	EconomyManager.ouro_por_segundo_alterado.connect(_atualizar_hud)

	# Conecta sinais existentes (assinaturas preservadas)
	hud.ataque_pressionado.connect(_on_botao_ataque_pressionado)
	upgrades.upgrade_comprado.connect(_on_upgrade_comprado)

	# Conecta sinal de combate (sem polling): quando o inimigo é derrotado,
	// recebe a recompensa diretamente pelo sinal
	combat.inimigo_derrotado.connect(_on_inimigo_derrotado)

	# Conecta sinais do EventManager para indicador visual de evento ativo
	event_manager.evento_iniciado.connect(hud.mostrar_evento_ativo)
	event_manager.evento_encerrado.connect(hud.esconder_evento_ativo)

	# Exibe os valores reais após carregar o save e aplicar recompensas offline
	_atualizar_hud()

# Loop principal do jogo: acumula ouro por segundo; a UI é atualizada via sinais
func _process(delta: float) -> void:
	tempo_acumulado += delta

	# A cada segundo completo, concede ouro_por_segundo (com bônus do evento, se ativo)
	if tempo_acumulado >= 1.0:
		var multiplicador: float = event_manager.get_bonus_multiplicador()
		var ouro_ganho: float = EconomyManager.obter_ouro_por_segundo() * multiplicador
		EconomyManager.ganhar_ouro(int(ouro_ganho))
		tempo_acumulado = 0.0

# Chamado quando o jogador clica no botão de ataque (combate por clique)
func _on_botao_ataque_pressionado() -> void:
	var multiplicador: float = event_manager.get_bonus_multiplicador()
	var dano_total: int = int(EconomyManager.obter_dano_clique() * multiplicador)
	combat.aplicar_dano(dano_total)
	# Se o inimigo for derrotado, o sinal inimigo_derrotado é emitido por combat.aplicar_dano()
	// e tratado em _on_inimigo_derrotado() abaixo.

# Chamado quando o sinal combat.inimigo_derrotado é emitido (sem polling)
func _on_inimigo_derrotado(recompensa: int) -> void:
	EconomyManager.ganhar_ouro(recompensa)
	# O nível é recalculado automaticamente pelo EconomyManager em ganhar_ouro()
	combat.reiniciar_inimigo()

# Chamado quando um upgrade é comprado na tela de Upgrades
func _on_upgrade_comprado() -> void:
	# O EconomyManager já emitiu os sinais de ouro/atributos alterados.
	# Garante que a HUD reflita o estado mais recente.
	_atualizar_hud()

# Atualiza a HUD lendo o estado atual do EconomyManager (fonte única de verdade)
func _atualizar_hud() -> void:
	hud.atualizar_display(
		EconomyManager.obter_ouro(),
		EconomyManager.obter_nivel(),
		EconomyManager.obter_ouro_por_segundo()
	)

# Salva o jogo quando a janela é fechada
func _notification(what: int) -> void:
	if what == NotificationWMCloseRequest:
		var save = SaveSystem
		save.ouro = EconomyManager.obter_ouro()
		save.nivel = EconomyManager.obter_nivel()
		save.ouro_por_segundo = EconomyManager.obter_ouro_por_segundo()
		save.dano_clique = EconomyManager.obter_dano_clique()
		save.nivel_ops = EconomyManager.obter_nivel_ops()
		save.nivel_dano = EconomyManager.obter_nivel_dano()
		save.timestamp_saida = Time.get_unix_time_from_system()
		save.salvar()
		get_tree().quit()

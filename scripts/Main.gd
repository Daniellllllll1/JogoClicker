extends Node2D

# Nós esperados na cena principal:
# - HUD (tipo HUD)         -> exibe ouro, nível, ouro por segundo, vida, cura e veneno
# - Combat (tipo Combat)   -> gerencia vida do inimigo, dano por clique e recompensa
# - OfflineReward (tipo OfflineReward) -> calcula recompensa baseada no tempo offline
# - EventManager (tipo EventManager)   -> gerencia evento de tempo limitado com bônus
# - Upgrades (tipo Upgrades)           -> tela de upgrades (custo crescente, ouro por segundo e dano do clique)
# - Jogador (tipo Jogador)             -> vida do jogador, cura e renascimento
# - Veneno (tipo Veneno)               -> stacks de veneno no inimigo

@onready var hud: HUD = $HUD
@onready var combat: Combat = $Combat
@onready var offline_reward: OfflineReward = $OfflineReward
@onready var event_manager: EventManager = $EventManager
@onready var upgrades: Upgrades = $Upgrades
@onready var jogador: Node = $Jogador
@onready var veneno: Node = $Veneno

# Acumulador do loop principal (pertence ao Main, não é estado de economia)
var tempo_acumulado: float = 0.0

# Onda 2: níveis dos upgrades de estilo (não persistem no schema v3) e o
# relógio da cura (cooldown) e do ataque do inimigo.
var _nivel_cura: int = 0
var _nivel_veneno: int = 0
var _cooldown_cura: float = 0.0
var _ataque_acumulado: float = 0.0
var _hud_acumulado: float = 0.0

# Acumulador do auto-ataque. O auto-ataque é um fluxo contínuo de dano por
# segundo, distribuído em ticks na cadência de BalanceCurves.CLICK_RATE.
# O dano do auto-ataque é independente do clique manual do jogador.
var auto_acumulado: float = 0.0

# True quando o save carregado tinha um eixo-alvo com leitura viva.
#
# HIGH-01: é o que separa "o chefe JÁ leu o jogador" (fase 2, elite) de "o
# chefe está começando a ler" (fase 1, comum). O eixo lido AO VIVO não pode
# decidir a fase: o primeiro clique já satura o eixo de DPS, o que colocava o
# chefe na fase 2 no primeiro inimigo e tornava a fase 1 inalcançável.
var _leitura_reidratada: bool = false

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
		save.nivel_dano,
		save.nivel_auto
	)

	# Sincroniza o display de Upgrades com os níveis carregados do save
	upgrades.atualizar_display()

	# Aplica bônus/recompensa do tempo offline (usa ouro_por_segundo real do jogador)
	var recompensa_offline = offline_reward.calcular_recompensa(
		save.timestamp_saida,
		EconomyManager.obter_ouro_por_segundo()
	)
	EconomyManager.ganhar_ouro(int(recompensa_offline))

	# Conecta sinais do EconomyManager para manter a HUD atualizada.
	# Cada sinal carrega o novo valor; os wrappers abaixo descartam o
	# argumento e delegam para _atualizar_hud(), que relê o estado atual
	# (fonte única de verdade: EconomyManager).
	EconomyManager.ouro_alterado.connect(_on_ouro_alterado)
	EconomyManager.nivel_alterado.connect(_on_nivel_alterado)
	EconomyManager.ouro_por_segundo_alterado.connect(_on_ouro_por_segundo_alterado)

	# Conecta sinais existentes (assinaturas preservadas)
	hud.ataque_pressionado.connect(_on_botao_ataque_pressionado)
	upgrades.upgrade_comprado.connect(_on_upgrade_comprado)

	# Conecta sinal de combate (sem polling): quando o inimigo é derrotado,
	# recebe a recompensa diretamente pelo sinal
	combat.inimigo_derrotado.connect(_on_inimigo_derrotado)

	# Onda 2: vida do jogador, cura e veneno no inimigo.
	# O Jogador lê a punição de cura do EconomyManager e o Veneno entrega o
	# dano ao Combat (que trata a imunidade do Monólito Vítreo).
	jogador.vida_alterada.connect(_on_vida_alterada)
	jogador.caiu.connect(_on_jogador_caiu)
	jogador.renasceu.connect(_on_jogador_renasceu)
	veneno.stacks_alteradas.connect(_on_stacks_alteradas)
	veneno.definir_alvo(combat)
	hud.cura_pressionada.connect(_on_botao_cura_pressionado)
	upgrades.compra_estilo_solicitada.connect(_on_compra_estilo_solicitada)
	jogador.reiniciar()
	_atualizar_upgrades_onda2()
	_atualizar_hud_onda2()

	# Conecta sinais do EventManager para indicador visual de evento ativo
	event_manager.evento_iniciado.connect(hud.mostrar_evento_ativo)
	event_manager.evento_encerrado.connect(hud.esconder_evento_ativo)

	# Conecta o sistema adaptativo: o chefe lê o estilo do jogador e pune o
	# eixo que leu (brief §4.1-§4.4).
	AdaptationManager.punicao_aplicada.connect(_on_punicao_aplicada)
	AdaptationManager.punicao_removida.connect(_on_punicao_removida)

	# HIGH-03: reidrata o inimigo salvo antes de decidir a fase — as curvas
	# exponenciais de vida e recompensa continuam acumulando entre sessões.
	combat.definir_inimigo(save.inimigo_numero)

	# Reidrata a leitura do chefe a partir do save: ele "continua sabendo de
	# onde o jogador parou" (brief §4.1). A fase do chefe é definida ANTES da
	# reidratação porque é ela que decide se a punição salva volta ativa — na
	# fase 1 (comum) o chefe só telegrafa e não pune (brief §4.5).
	#
	# HIGH-01: a fase NÃO depende do eixo lido AO VIVO. O primeiro clique já
	# satura o eixo de DPS, o que colocava o chefe na fase 2 (elite) no primeiro
	# inimigo — e a fase 1 (só telegrafa) ficava inalcançável. A fase 2 só
	# entra quando o chefe já leu o jogador num save anterior (leitura
	# reidratada) ou depois dos primeiros inimigos comuns.
	var leituras: Dictionary = save.obter_niveis_leitura()
	_leitura_reidratada = _leitura_reidratada_viva(save.eixo_alvo, leituras)
	AdaptationManager.definir_fase_chefe(_fase_do_chefe())
	AdaptationManager.aplicar_estado_salvo(
		leituras,
		save.olho_adaptacao,
		save.eixo_alvo,
		save.cooldown_troca
	)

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

	_processar_auto_ataque(delta)
	_processar_ataque_inimigo(delta)
	_processar_relogio_hud(delta)

# Aplica o auto-ataque na cadência de BalanceCurves.CLICK_RATE.
#
# O auto-ataque é o contraponto ao estilo "só clique": ele rende dano por
# segundo mesmo com o jogador parado, mas dilui a leitura de DPS do inimigo
# adaptativo (brief §4.1/§4.4) porque o esforço total do jogador deixa de
# estar concentrado em cliques.
func _processar_auto_ataque(delta: float) -> void:
	var intervalo: float = 1.0 / BalanceCurves.CLICK_RATE
	auto_acumulado += delta

	# while em vez de if: em um frame perdido (lag) podem bater vários ticks.
	# O limite evita espiral de morte se delta for enorme.
	var ticks: int = 0
	while auto_acumulado >= intervalo and ticks < 60:
		auto_acumulado -= intervalo
		ticks += 1
		var dano_por_tick: float = EconomyManager.obter_dano_auto_efetivo() / BalanceCurves.CLICK_RATE
		if dano_por_tick > 0.0:
			combat.aplicar_dano(dano_por_tick)
			# O auto-ataque DILUI a leitura de todos os eixos: ele entra no total
			# de esforço do chefe, mas nunca é lido nem punido (brief §4.1/§4.4).
			# É o estilo de fuga garantido do jogador.
			AdaptationManager.registrar_dano(dano_por_tick, "auto")

# Chamado quando o jogador clica no botão de ataque (combate por clique)
func _on_botao_ataque_pressionado() -> void:
	var multiplicador: float = event_manager.get_bonus_multiplicador()
	# Dano é float: o efeito do upgrade é multiplicativo e a punição do inimigo
	# adaptativo pode reduzir o clique sem zerar a produção (piso de 25%).
	var dano_total: float = EconomyManager.obter_dano_clique_efetivo() * multiplicador
	# Onda 2: o clique aplica veneno (se o upgrade existir) ANTES do dano direto.
	# Assim um golpe fatal não transfere stacks para o próximo inimigo.
	if _nivel_veneno > 0:
		var adicionadas: int = veneno.aplicar_stacks(1)
		if adicionadas > 0:
			# Telemetria do eixo veneno: o chefe lê o valor por stack aplicado.
			AdaptationManager.registrar_veneno(veneno.obter_dano_por_stack())
	combat.aplicar_dano(dano_total)
	# Telemetria: o clique manual é o esforço do eixo DPS — o estilo que o
	# chefe adaptativo lê. O auto-ataque dilui (ver _processar_auto_ataque).
	AdaptationManager.registrar_dano(dano_total, "clique")
	# Se o inimigo for derrotado, o sinal inimigo_derrotado é emitido por combat.aplicar_dano()
	# e tratado em _on_inimigo_derrotado() abaixo.

# Chamado quando o sinal combat.inimigo_derrotado é emitido (sem polling)
func _on_inimigo_derrotado(recompensa: int) -> void:
	EconomyManager.ganhar_ouro(recompensa)
	# O veneno não atravessa para o próximo inimigo.
	veneno.limpar()
	# O nível é recalculado automaticamente pelo EconomyManager em ganhar_ouro()
	combat.reiniciar_inimigo()
	# O próximo inimigo pode ser de outra fase: a fase 1 (comum) só telegrafa
	# e a punição entra a partir do elite (brief §4.5).
	AdaptationManager.definir_fase_chefe(_fase_do_chefe())

# Chamado quando o chefe aplica a punição: o Combat troca a silhueta do
# inimigo e mostra o selo de imunidade quando a variante for imune a veneno
# (brief §4.4).
func _on_punicao_aplicada(_eixo: String, variante: EnemyVariant) -> void:
	combat.aplicar_variante(variante)

# Chamado quando a punição expira ou é levantada: volta a silhueta base.
func _on_punicao_removida(_eixo: String) -> void:
	combat.remover_variante()

# ==============================================================================
# ONDA 2 — VIDA, CURA E VENENO
# ==============================================================================

# Ataque do inimigo em cadência fixa, com dano escalado pelo número do inimigo.
# O jogador caído não recebe dano: ele já está no ciclo de renascimento.
func _processar_ataque_inimigo(delta: float) -> void:
	_ataque_acumulado += delta
	var intervalo: float = Onda2Curves.CADENCIA_ATAQUE_INIMIGO
	var golpes: int = 0
	# while (e não if): um frame perdido pode acumular vários golpes.
	while _ataque_acumulado >= intervalo and golpes < 10:
		_ataque_acumulado -= intervalo
		golpes += 1
		if jogador.esta_caido():
			continue
		jogador.receber_dano(Onda2Curves.dano_inimigo(combat.inimigo_numero))

# Atualiza o relógio da cura e os textos da HUD a ~10 Hz (não a cada quadro).
func _processar_relogio_hud(delta: float) -> void:
	if _cooldown_cura > 0.0:
		_cooldown_cura = maxf(0.0, _cooldown_cura - delta)
	_hud_acumulado += delta
	if _hud_acumulado < 0.1:
		return
	_hud_acumulado = 0.0
	if jogador.esta_caido():
		hud.mostrar_recuperacao(jogador.obter_tempo_renascimento_restante())
	else:
		hud.atualizar_botao_cura(
			Onda2Curves.custo_cura(_nivel_cura),
			EconomyManager.obter_ouro(),
			_cooldown_cura
		)

# Botão CURAR: paga o custo, aplica a cura (com a punição vigente), alimenta a
# leitura de cura do chefe e liga o cooldown. Sem ouro ou em cooldown, não faz nada.
func _on_botao_cura_pressionado() -> void:
	if _cooldown_cura > 0.0 or jogador.esta_caido():
		return
	if jogador.vida_atual >= jogador.vida_maxima:
		return
	var custo: int = Onda2Curves.custo_cura(_nivel_cura)
	if not EconomyManager.gastar_ouro(custo):
		return
	var aplicada: float = jogador.curar(Onda2Curves.cura_quantidade(_nivel_cura))
	if aplicada > 0.0:
		# Telemetria do eixo cura: Main registra o VALOR EFETIVO (já punido).
		AdaptationManager.registrar_cura(aplicada)
	_cooldown_cura = Onda2Curves.COOLDOWN_CURA
	_atualizar_hud_onda2()

# Compra de upgrade de estilo da Onda 2 (cura ou veneno). O dinheiro sai do
# EconomyManager; a tela de Upgrades só emite o pedido.
func _on_compra_estilo_solicitada(tipo: String) -> void:
	var custo: int = 0
	if tipo == "cura":
		custo = Onda2Curves.custo_cura(_nivel_cura)
	elif tipo == "veneno":
		custo = Onda2Curves.custo_veneno(_nivel_veneno)
	else:
		return
	if not EconomyManager.gastar_ouro(custo):
		return
	if tipo == "cura":
		_nivel_cura += 1
		jogador.definir_vida_maxima(Onda2Curves.vida_maxima_jogador(_nivel_cura))
	else:
		_nivel_veneno += 1
		veneno.definir_dano_por_stack(Onda2Curves.veneno_por_stack(_nivel_veneno))
	_atualizar_upgrades_onda2()
	_atualizar_hud_onda2()

func _on_vida_alterada(atual: float, maxima: float) -> void:
	hud.atualizar_vida_jogador(atual, maxima)

func _on_jogador_caiu() -> void:
	hud.mostrar_recuperacao(jogador.obter_tempo_renascimento_restante())

func _on_jogador_renasceu() -> void:
	hud.atualizar_vida_jogador(jogador.vida_atual, jogador.vida_maxima)

func _on_stacks_alteradas(stacks: int) -> void:
	hud.atualizar_stacks_veneno(stacks)

func _atualizar_hud_onda2() -> void:
	hud.atualizar_vida_jogador(jogador.vida_atual, jogador.vida_maxima)
	hud.atualizar_botao_cura(
		Onda2Curves.custo_cura(_nivel_cura),
		EconomyManager.obter_ouro(),
		_cooldown_cura
	)
	hud.atualizar_stacks_veneno(veneno.obter_stacks())

func _atualizar_upgrades_onda2() -> void:
	var ouro: int = EconomyManager.obter_ouro()
	upgrades.atualizar_card_onda2("cura", _nivel_cura, Onda2Curves.custo_cura(_nivel_cura), ouro)
	upgrades.atualizar_card_onda2("veneno", _nivel_veneno, Onda2Curves.custo_veneno(_nivel_veneno), ouro)

# Fase do chefe conforme o inimigo atual e a leitura já registrada.
#
# Fase 1 (comum) só TELEGRAFA — é a janela de aprendizado do jogador, em que
# o chefe anuncia o eixo que leu sem punir. A fase 2 (elite) telegrafa E
# pune: entra depois dos primeiros inimigos comuns, ou assim que o chefe já
# tiver lido o jogador num save anterior (leitura reidratada).
func _fase_do_chefe() -> int:
	if _leitura_reidratada:
		return BalanceCurves.FASE_CHEFE_ELITE
	if combat.inimigo_numero > BalanceCurves.INIMIGOS_FASE_COMUM:
		return BalanceCurves.FASE_CHEFE_ELITE
	return BalanceCurves.FASE_CHEFE_COMUM

# True quando o eixo salvo ainda tem leitura viva (>= saturação mínima).
#
# Um eixo salvo SEM leitura viva (o jogador parou de jogar naquele estilo)
# não reidrata punição: o chefe não pune um eixo que não está lendo
# (HIGH-02, no AdaptationManager) e o jogador não entra na fase 2 por causa
# de um estilo que já não usa.
func _leitura_reidratada_viva(eixo_alvo: String, leituras: Dictionary) -> bool:
	if eixo_alvo == "":
		return false
	return float(leituras.get(eixo_alvo, 0.0)) >= BalanceCurves.SATURACAO_MINIMA

# Chamado quando um upgrade é comprado na tela de Upgrades
func _on_upgrade_comprado() -> void:
	# O EconomyManager já emitiu os sinais de ouro/atributos alterados.
	# Garante que a HUD reflita o estado mais recente.
	_atualizar_hud()

# Wrappers dos sinais do EconomyManager.
#
# Os sinais emitem um argumento (o novo valor), mas _atualizar_hud() não
# recebe argumentos: ele relê o estado atual do EconomyManager. Conectar o
# sinal direto causaria erro de assinatura em runtime ("Method expected 0
# argument(s), but called with 1"), então cada sinal tem seu próprio wrapper.

func _on_ouro_alterado(_novo_valor: int) -> void:
	_atualizar_hud()
	_atualizar_upgrades_onda2()
	_atualizar_hud_onda2()

func _on_nivel_alterado(_novo_nivel: int) -> void:
	_atualizar_hud()

func _on_ouro_por_segundo_alterado(_novo_valor: float) -> void:
	_atualizar_hud()

# Atualiza a HUD lendo o estado atual do EconomyManager (fonte única de verdade)
func _atualizar_hud() -> void:
	hud.atualizar_display(
		EconomyManager.obter_ouro(),
		EconomyManager.obter_nivel(),
		EconomyManager.obter_ouro_por_segundo()
	)

# Grava o estado atual da economia no SaveSystem e persiste em disco.
#
# Extraído de _notification() para poder ser exercitado por teste sem
# encerrar a árvore de cena (a notificação de fechamento chama quit()).
func _salvar_estado() -> void:
	var save = SaveSystem
	save.ouro = EconomyManager.obter_ouro()
	save.nivel = EconomyManager.obter_nivel()
	save.ouro_por_segundo = EconomyManager.obter_ouro_por_segundo()
	save.dano_clique = EconomyManager.obter_dano_clique()
	save.nivel_ops = EconomyManager.obter_nivel_ops()
	save.nivel_dano = EconomyManager.obter_nivel_dano()
	save.nivel_auto = EconomyManager.obter_nivel_auto()
	# Estado do sistema adaptativo (brief §9.3): o chefe continua lendo o
	# jogador de onde ele parou — o olho e o eixo lido voltam no próximo boot.
	var leituras: Dictionary = AdaptationManager.obter_niveis_leitura()
	save.leitura_dps = float(leituras.get("dps", 0.0))
	save.leitura_cura = float(leituras.get("cura", 0.0))
	save.leitura_veneno = float(leituras.get("veneno", 0.0))
	save.olho_adaptacao = AdaptationManager.obter_olho()
	save.eixo_alvo = AdaptationManager.obter_eixo_atual()
	save.cooldown_troca = AdaptationManager.obter_cooldown_restante()
	# HIGH-03: o inimigo é persistido para que as curvas exponenciais
	# continuem acumulando entre sessões.
	save.inimigo_numero = combat.inimigo_numero
	save.timestamp_saida = Time.get_unix_time_from_system()
	save.salvar()

# Salva o jogo quando a janela é fechada
func _notification(what: int) -> void:
	# Godot 4 renomeou as constantes de notificação para SCREAMING_SNAKE_CASE.
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_salvar_estado()
		get_tree().quit()

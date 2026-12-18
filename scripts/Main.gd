extends Node2D

# Nós esperados na cena principal:
# - HUD (tipo HUD)         -> exibe ouro, nível, ouro por segundo, vida, cura e veneno
# - Combat (tipo Combat)   -> gerencia vida do inimigo, dano por clique e recompensa
# - OfflineReward (tipo OfflineReward) -> calcula recompensa baseada no tempo offline
# - EventManager (tipo EventManager)   -> gerencia evento de tempo limitado com bônus
# - Upgrades (tipo Upgrades)           -> tela de upgrades (custo crescente, ouro por segundo e dano do clique)
# - Jogador (tipo Jogador)             -> vida do jogador, cura e renascimento
# - Veneno (tipo Veneno)               -> stacks de veneno no inimigo
# - Boss (tipo Boss)                   -> chefe final "O Arquivista de Cicatrizes"
# - MiniBoss (tipo MiniBoss)           -> cena da contra-medida (eixo punido)

@onready var hud: HUD = $HUD
@onready var combat: Combat = $Combat
@onready var offline_reward: OfflineReward = $OfflineReward
@onready var event_manager: EventManager = $EventManager
@onready var upgrades: Upgrades = $Upgrades
@onready var jogador: Node = $Jogador
@onready var veneno: Node = $Veneno
@onready var boss: Boss = $Boss
@onready var miniboss: MiniBoss = $MiniBoss

# Dono do estado da zona atual (AC-027).
#
# O índice do inimigo é a FONTE ÚNICA DE VERDADE da progressão: o ZoneManager
# só deriva zona, tier e bônus dele. É por isso que a zona não pode
# dessincronizar do save — o save guarda o índice, e a zona sai dele.
var zona_manager: ZoneManager = ZoneManager.new()

# Acumulador do loop principal (pertence ao Main, não é estado de economia)
var tempo_acumulado: float = 0.0

# Onda 2: níveis dos upgrades de estilo e o relógio da cura e do ataque.
#
# Os níveis de estilo são PERSISTIDOS (schema v4): a fonte única de verdade é
# o SaveSystem e estas propriedades são só a vista do Main. Antes eles eram
# campos do Main e se perdiam a cada reinício — o ouro pago no upgrade sumia
# sem aviso (HIGH-01).
var _nivel_cura: int:
	get:
		return SaveSystem.nivel_cura
	set(valor):
		SaveSystem.nivel_cura = valor

var _nivel_veneno: int:
	get:
		return SaveSystem.nivel_veneno
	set(valor):
		SaveSystem.nivel_veneno = valor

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

# --- Painéis gerenciais (missões, conquistas) e prestígio ---
#
# O Main é o DESPACHANTE de eventos do jogo: cada ação do jogador (clique,
# abate, cura, veneno, ouro, nível, punição) vira um evento que o
# MissionManager e o AchievementManager consomem. Os gerenciadores sabem
# apenas o que contar; só o Main sabe o que aconteceu.
#
# O ouro de um PRÊMIO não conta como progresso do eixo "ouro": o prêmio paga
# ouro, o ouro fecha a missão, a missão paga ouro — um laço que nunca termina
# quando o prêmio é maior que o alvo da missão.
var _pagando_recompensa: bool = false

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
	# O tick do veneno é o que realmente causa dano no inimigo: é ele que
	# alimenta a leitura do eixo veneno, com o valor EFETIVO (MEDIUM-02).
	veneno.tick_aplicado.connect(_on_tick_veneno)
	veneno.definir_alvo(combat)
	hud.cura_pressionada.connect(_on_botao_cura_pressionado)
	hud.prestigio_solicitado.connect(_prestigiar)
	upgrades.compra_estilo_solicitada.connect(_on_compra_estilo_solicitada)
	# Aplica os níveis de estilo vindos do save (schema v4) ANTES do reinício
	# do jogador: assim ele já começa de pé com a vida máxima comprada.
	_aplicar_niveis_de_estilo()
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

	# Chefe final: a luta tem tres fases e reconfigure a armadura a cada uma
	# (AC-023). O Boss nao conhece autoload: ele e um alvo de dano, como o
	# Combat, e quem decide a politica da luta e o Main.
	boss.fase_alterada.connect(_on_boss_fase_alterada)
	boss.derrotado.connect(_on_boss_derrotado)

	# --- Progressão permanente e painéis gerenciais (missões/conquistas) ---
	#
	# O save guarda as ALMAS, não o multiplicador: o multiplicador é recalculado
	# no boot a partir delas (Prestige.multiplicador_permanente).
	EconomyManager.definir_multiplicador_permanente(
		Prestige.multiplicador_permanente(save.almas_totais)
	)

	# O Main despacha os eventos do jogo para os dois painéis.
	EconomyManager.ouro_ganho.connect(_on_ouro_ganho)
	MissionManager.painel_alterado.connect(_on_painel_missoes_alterado)
	MissionManager.missao_concluida.connect(_on_missao_concluida)
	AchievementManager.conquista_desbloqueada.connect(_on_conquista_desbloqueada)

	# Autosave (brief §3.14): o SaveSystem avisa que é hora de salvar; quem
	# junta o estado vivo do jogo é o Main.
	SaveSystem.autosave_demandado.connect(_salvar_estado)

	# Os painéis voltam do save (missões, sequência e conquistas são
	# persistidos no schema v4).
	MissionManager.aplicar_estado_salvo(save.missoes)
	AchievementManager.aplicar_estado_salvo(save.conquistas)
	MissionManager.definir_ouro_total(Prestige.ouro_total_da_corrida(save.nivel))
	hud.atualizar_conquistas(AchievementManager.obter_conquistas())

	# HIGH-03: reidrata o inimigo salvo antes de decidir a fase — as curvas
	# exponenciais de vida e recompensa continuam acumulando entre sessões.
	combat.definir_inimigo(save.inimigo_numero)

	# A zona atual é derivada do índice do inimigo (AC-027): nome, tier e bônus
	# na HUD, e a silhueta do inimigo trocada pelo sprite da zona.
	_sincronizar_zona()
	# O chefe final acorda quando a corrida entra na última zona.
	_iniciar_luta_de_chefe_se_precisar()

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
	while auto_acumulado >= intervalo and ticks < Onda2Curves.MAX_TICKS_POR_FRAME:
		auto_acumulado -= intervalo
		ticks += 1
		var dano_por_tick: float = EconomyManager.obter_dano_auto_efetivo() / BalanceCurves.CLICK_RATE
		if dano_por_tick > 0.0:
			_alvo_dano().aplicar_dano(dano_por_tick * _multiplicador_dano_da_zona())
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
		# O clique só empilha o veneno: a leitura do eixo vem do TICK, que
		# registra o dano EFETIVO (MEDIUM-02). Registrar o valor nominal aqui
		# faria o chefe ler um estilo que não produz nenhum dano quando o
		# Monólito Vítreo bloqueia o DoT.
		veneno.aplicar_stacks(1)
		# Evento "veneno": UMA aplicação de veneno (não o dano do tick).
		_registrar_evento("veneno", 1)
	_alvo_dano().aplicar_dano(dano_total * _multiplicador_dano_da_zona())
	# Telemetria: o clique manual é o esforço do eixo DPS — o estilo que o
	# chefe adaptativo lê. O auto-ataque dilui (ver _processar_auto_ataque).
	# O bônus da zona NÃO entra na telemetria: um buff de mapa não é um
	# "estilo" do jogador (ver _multiplicador_dano_da_zona).
	AdaptationManager.registrar_dano(dano_total, "clique")
	# Evento "cliques": o ritmo manual do jogador.
	_registrar_evento("cliques", 1)
	# Se o inimigo for derrotado, o sinal inimigo_derrotado é emitido por combat.aplicar_dano()
	# e tratado em _on_inimigo_derrotado() abaixo.

# Chamado quando o sinal combat.inimigo_derrotado é emitido (sem polling)
func _on_inimigo_derrotado(recompensa: int) -> void:
	# A fase vigente ANTES da troca de inimigo decide se este abate contou
	# como "chefe". Hoje a fase elite É o chefe do jogo (brief §3.12 ainda não
	# tem o inimigo-chefe de mundo).
	var fase: int = AdaptationManager.obter_fase_chefe()
	EconomyManager.ganhar_ouro(_recompensa_com_bonus_de_zona(recompensa))
	_registrar_evento("abates", 1)
	if fase == BalanceCurves.FASE_CHEFE_ELITE:
		_registrar_evento("chefe", 1)
	# O veneno não atravessa para o próximo inimigo.
	veneno.limpar()
	# O nível é recalculado automaticamente pelo EconomyManager em ganhar_ouro()
	combat.reiniciar_inimigo()
	# A zona acompanha o inimigo novo (AC-027).
	_sincronizar_zona()
	# O próximo inimigo pode ser de outra fase: a fase 1 (comum) só telegrafa
	# e a punição entra a partir do elite (brief §4.5).
	AdaptationManager.definir_fase_chefe(_fase_do_chefe())
	# O chefe final entra quando a corrida chega ao gatilho dele.
	_iniciar_luta_de_chefe_se_precisar()

# Chamado quando o chefe aplica a punição: o Combat troca a silhueta do
# inimigo e mostra o selo de imunidade quando a variante for imune a veneno
# (brief §4.4).
func _on_punicao_aplicada(_eixo: String, variante: EnemyVariant) -> void:
	combat.aplicar_variante(variante)
	# AC-022: a cena do mini-boss mostra o retrato do eixo punido e o selo de
	# imunidade. A punição NUNCA aparece sem telegrafo — quem garante isso é o
	# AdaptationManager, que só a aplica depois do aviso.
	miniboss.aplicar_variante(variante)
	miniboss.visible = true
	# O chefe final também pode receber a imunidade do Monólito Vítreo.
	if boss != null and boss.esta_ativo():
		boss.definir_imune_veneno(variante.eh_imune_veneno())
	# Evento "punicao": o jogador sofreu a contra-medida do chefe.
	_registrar_evento("punicao", 1)

# Chamado quando a punição expira ou é levantada: volta a silhueta base.
func _on_punicao_removida(_eixo: String) -> void:
	combat.remover_variante()
	miniboss.visible = false
	miniboss.apagar()
	if boss != null and boss.esta_ativo():
		boss.definir_imune_veneno(false)

# ==============================================================================
# CHEFE FINAL — "O ARQUIVISTA DE CICATRIZES" (AC-023)
# ==============================================================================

# Alvo do dano do jogador: o chefe final quando a luta está valendo, o inimigo
# comum caso contrário.
func _alvo_dano() -> Node:
	if boss != null and boss.esta_ativo():
		return boss
	return combat

# Entra na luta contra o chefe final.
#
# O gatilho é o número do inimigo (BossCurves.INIMIGO_INICIAL_DO_CHEFE), que é
# o primeiro inimigo da ÚLTIMA zona do mapa (AC-027/AC-023). O teste é
# EXATO, e não ">=": o número do inimigo só cresce, então um ">=" faria o
# chefe ressurgir a cada abate seguinte. A luta começa DEPOIS do abate que
# abriu a porta — o chefe final não aparece por cima de um inimigo ainda vivo.
func _iniciar_luta_de_chefe_se_precisar() -> void:
	if boss == null or boss.esta_ativo():
		return
	if combat.inimigo_numero != BossCurves.INIMIGO_INICIAL_DO_CHEFE:
		return
	AdaptationManager.definir_fase_chefe(BalanceCurves.FASE_CHEFE_FINAL)
	boss.ativar(combat.inimigo_numero)
	# O veneno passa a queimar o chefe (a imunidade do Monólito Vítreo
	# continua valendo: quem decide é a variante vigente).
	veneno.limpar()
	veneno.definir_alvo(boss)
	hud.mostrar_aviso("O ARQUIVISTA DE CICATRIZES DESPERTA")

# Troca de fase do chefe: a armadura muda e o chefe sugere um eixo novo.
#
# O AdaptationManager decide se a troca é possível (o eixo novo precisa de
# leitura viva e o cooldown precisa ter passado): a recusa é uma decisão do
# sistema adaptativo, não um bug.
func _on_boss_fase_alterada(fase: int, configuracao: Dictionary) -> void:
	var eixo: String = String(configuracao.get("eixo_mirado", ""))
	if not eixo.is_empty():
		AdaptationManager.trocar_eixo(eixo)
	hud.mostrar_aviso("FASE %d — %s" % [fase, String(configuracao.get("nome", ""))])

# O chefe final foi derrotado.
func _on_boss_derrotado(recompensa: int) -> void:
	EconomyManager.ganhar_ouro(_recompensa_com_bonus_de_zona(recompensa))
	_registrar_evento("chefe", 1)
	_registrar_evento("abates", 1)
	veneno.limpar()
	veneno.definir_alvo(combat)
	AdaptationManager.definir_fase_chefe(_fase_do_chefe())
	hud.mostrar_aviso("O ARQUIVISTA FOI ARQUIVADO")

# ==============================================================================
# MAPA DE ZONAS (AC-027)
# ==============================================================================

# Sincroniza a zona atual com o índice do inimigo.
#
# O índice do inimigo é a fonte única de verdade: a zona NÃO é um estado
# paralelo (ela não pode dessincronizar do save, porque o save guarda o
# índice). Aqui o ZoneManager deriva zona, tier e bônus, e o Main propaga
# isso para a HUD (nome/tier/bônus) e para a silhueta do inimigo.
func _sincronizar_zona() -> void:
	if combat == null:
		return
	zona_manager.definir_inimigo(combat.inimigo_numero)
	var bonus: Dictionary = zona_manager.bonus_ativo()
	hud.atualizar_zona(
		zona_manager.nome_zona(),
		zona_manager.tier_atual,
		float(bonus.get("dano", 0.0)),
		float(bonus.get("ouro", 0.0))
	)
	combat.definir_textura_base(_textura_da_zona(zona_manager.zona_atual))

# Multiplicador de dano da zona atual (1.0 na primeira zona, 1.25 na última).
#
# O bônus da zona é um buff de MAPA: ele muda o dano que o jogador causa,
# mas nunca entra na telemetria do chefe — um buff não é um "estilo" do
# jogador, e o chefe adaptativo não pode ser enganado por ele.
func _multiplicador_dano_da_zona() -> float:
	return zona_manager.dano_com_bonus(1.0)

# Recompensa de abate com o bônus de ouro da zona.
func _recompensa_com_bonus_de_zona(recompensa: int) -> int:
	if recompensa <= 0:
		return recompensa
	var bonus: Dictionary = zona_manager.bonus_ativo()
	var fracao_ouro: float = float(bonus.get("ouro", 0.0))
	if fracao_ouro <= 0.0:
		return recompensa
	return int(round(float(recompensa) * (1.0 + fracao_ouro)))

# Sprite (silhueta) da zona. Silhuetas em estilo greyscale; a cor da zona
# entra pelo cenário.
func _textura_da_zona(zona: int) -> Texture2D:
	var caminho: String = ZoneCurves.sprite_zona(zona)
	if caminho.is_empty() or not ResourceLoader.exists(caminho):
		return null
	return load(caminho) as Texture2D

# ==============================================================================
# ONDA 2 — VIDA, CURA E VENENO
# ==============================================================================

# Ataque do inimigo em cadência fixa, com dano escalado pelo número do inimigo.
# O jogador caído não recebe dano: ele já está no ciclo de renascimento.
func _processar_ataque_inimigo(delta: float) -> void:
	var intervalo: float = Onda2Curves.CADENCIA_ATAQUE_INIMIGO
	# O backlog é LIMITADO a um intervalo: uma pausa longa (app suspenso,
	# debugger) cobra no máximo UM golpe, em vez de virar um burst que mata o
	# jogador no primeiro quadro (MEDIUM-03).
	_ataque_acumulado = minf(_ataque_acumulado + delta, intervalo)
	while _ataque_acumulado >= intervalo:
		_ataque_acumulado -= intervalo
		if jogador.esta_caido():
			continue
		jogador.receber_dano(Onda2Curves.dano_inimigo(combat.inimigo_numero))

# Atualiza o relógio da cura e os textos da HUD a ~10 Hz (não a cada quadro).
func _processar_relogio_hud(delta: float) -> void:
	if _cooldown_cura > 0.0:
		_cooldown_cura = maxf(0.0, _cooldown_cura - delta)
	_hud_acumulado += delta
	if _hud_acumulado < Onda2Curves.INTERVALO_ATUALIZACAO_HUD:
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
		# Evento "curas": só a cura que healou de fato conta.
		_registrar_evento("curas", 1)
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

# Aplica os níveis de estilo salvos no Jogador e no Veneno.
#
# O SaveSystem é a fonte única de verdade (schema v4): os níveis são
# persistidos e recarregados; aqui eles só viram efeito no jogo.
func _aplicar_niveis_de_estilo() -> void:
	jogador.definir_vida_maxima(Onda2Curves.vida_maxima_jogador(SaveSystem.nivel_cura))
	veneno.definir_dano_por_stack(Onda2Curves.veneno_por_stack(SaveSystem.nivel_veneno))

func _on_vida_alterada(atual: float, maxima: float) -> void:
	hud.atualizar_vida_jogador(atual, maxima)

func _on_jogador_caiu() -> void:
	hud.mostrar_recuperacao(jogador.obter_tempo_renascimento_restante())

func _on_jogador_renasceu() -> void:
	hud.atualizar_vida_jogador(jogador.vida_atual, jogador.vida_maxima)

func _on_stacks_alteradas(stacks: int) -> void:
	hud.atualizar_stacks_veneno(stacks)

# Telemetria do eixo veneno: registra o DANO EFETIVO do tick — o mesmo valor
# que o inimigo sofreu. Sob a imunidade do Monólito Vítreo o dano é 0 e o
# jogador NÃO ganha leitura no eixo: registrar o valor nominal faria o chefe
# ler um estilo que não produz nenhum dano (MEDIUM-02).
func _on_tick_veneno(dano: float, bloqueado: bool) -> void:
	if bloqueado or dano <= 0.0:
		return
	AdaptationManager.registrar_veneno(dano)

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
	if boss != null and boss.esta_ativo():
		return BalanceCurves.FASE_CHEFE_FINAL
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
	# Evento "nivel": as conquistas de nível olham o nível alcançado.
	AchievementManager.definir_nivel(EconomyManager.obter_nivel())
	_atualizar_hud()

func _on_ouro_por_segundo_alterado(_novo_valor: float) -> void:
	_atualizar_hud()

# Atualiza a HUD lendo o estado atual do EconomyManager (fonte única de verdade)
func _atualizar_hud() -> void:
	hud.atualizar_display(
		EconomyManager.obter_ouro(),
		EconomyManager.obter_nivel(),
		EconomyManager.obter_ouro_por_segundo_efetivo()
	)
	hud.atualizar_prestigio(
		EconomyManager.obter_nivel(),
		SaveSystem.almas_totais,
		EconomyManager.obter_multiplicador_permanente(),
		Prestige.pode_prestigiar(EconomyManager.obter_nivel())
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
	# A zona é DERIVADA do índice do inimigo (AC-027): ela é persistida para
	# diagnóstico e para validar o save, mas o índice sempre manda.
	if "zona" in save:
		save.zona = zona_manager.zona_atual
	# Painéis gerenciais: missões (com a sequência) e conquistas (schema v4).
	save.missoes = MissionManager.to_dict()
	save.conquistas = AchievementManager.to_dict()
	save.timestamp_saida = Time.get_unix_time_from_system()
	save.salvar()

# Salva o jogo quando a janela é fechada
func _notification(what: int) -> void:
	# Godot 4 renomeou as constantes de notificação para SCREAMING_SNAKE_CASE.
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_salvar_estado()
		get_tree().quit()
	# Autosave quando o jogo é suspenso ou perde o foco (Android, alt-tab,
	# bloqueio de tela). Sem isso, o jogador perde a partida ao trocar de app.
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_salvar_estado()

# ==============================================================================
# PAINÉIS GERENCIAIS — MISSÕES, CONQUISTAS E PRESTÍGIO
# ==============================================================================

# Despacha um evento do jogo para os dois painéis.
#
# O Main é o ÚNICO lugar que conhece a ação do jogador; os gerenciadores sabem
# apenas o que contar. Um evento desconhecido é ignorado pelos dois.
func _registrar_evento(tipo: String, valor: int) -> void:
	if valor <= 0:
		return
	MissionManager.registrar_evento(tipo, valor)
	AchievementManager.registrar_evento(tipo, valor)

# Ouro entrou no jogo (sinais do EconomyManager).
func _on_ouro_ganho(valor: int) -> void:
	if valor <= 0:
		return
	# O ouro de um PRÊMIO não volta para o eixo "ouro" dos painéis: o prêmio
	# paga ouro, o ouro fecha a missão, a missão paga ouro — um laço que nunca
	# termina quando o prêmio é maior que o alvo da missão.
	if _pagando_recompensa:
		return
	_registrar_evento("ouro", valor)

# O painel de missões mudou: a HUD redesenha.
func _on_painel_missoes_alterado() -> void:
	hud.atualizar_missoes(MissionManager.obter_missoes(), MissionManager.obter_streak())

# Missão concluída: paga o prêmio em ouro.
func _on_missao_concluida(_id: String, recompensa: int, _streak: int) -> void:
	_pagar_recompensa(recompensa)
	hud.mostrar_aviso("MISSÃO CONCLUÍDA (+%d ouro)" % recompensa)
	_on_painel_missoes_alterado()

# Conquista desbloqueada: paga o prêmio em ouro e atualiza a lista.
func _on_conquista_desbloqueada(_id: String, titulo: String, recompensa: int) -> void:
	_pagar_recompensa(recompensa)
	hud.mostrar_aviso("CONQUISTA: %s (+%d ouro)" % [titulo, recompensa])
	hud.atualizar_conquistas(AchievementManager.obter_conquistas())

# Paga um prêmio de painel.
#
# A trava `_pagando_recompensa` impede que o ouro do prêmio volte a contar
# como progresso do eixo "ouro" (ver _on_ouro_ganho).
func _pagar_recompensa(valor: int) -> void:
	if valor <= 0:
		return
	_pagando_recompensa = true
	EconomyManager.ganhar_ouro(valor)
	_pagando_recompensa = false

# ==============================================================================
# PRESTÍGIO (brief §3.10 / §9.4)
# ==============================================================================

# Estado da corrida, do jeito que o Prestige entende.
#
# Reúne economia, upgrades de estilo, leitura do chefe e saldo de Almas. É o
# único contrato entre o Main (estado vivo) e o Prestige (regras do reset).
func _estado_da_corrida() -> Dictionary:
	var leituras: Dictionary = AdaptationManager.obter_niveis_leitura()
	return {
		"ouro": EconomyManager.obter_ouro(),
		"nivel": EconomyManager.obter_nivel(),
		"ouro_por_segundo": EconomyManager.obter_ouro_por_segundo(),
		"dano_clique": EconomyManager.obter_dano_clique(),
		"dano_auto": EconomyManager.obter_dano_auto(),
		"nivel_ops": EconomyManager.obter_nivel_ops(),
		"nivel_dano": EconomyManager.obter_nivel_dano(),
		"nivel_auto": EconomyManager.obter_nivel_auto(),
		"nivel_cura": SaveSystem.nivel_cura,
		"nivel_veneno": SaveSystem.nivel_veneno,
		"inimigo_numero": combat.inimigo_numero,
		"olho_adaptacao": AdaptationManager.obter_olho(),
		"leitura_dps": float(leituras.get("dps", 0.0)),
		"leitura_cura": float(leituras.get("cura", 0.0)),
		"leitura_veneno": float(leituras.get("veneno", 0.0)),
		"eixo_alvo": AdaptationManager.obter_eixo_atual(),
		"cooldown_troca": AdaptationManager.obter_cooldown_restante(),
		"almas_totais": SaveSystem.almas_totais,
		"prestigios": SaveSystem.prestigios,
	}

# Aplica o estado de corrida nos singletons.
#
# Os valores do reset vêm do Prestige (fonte única de verdade); aqui eles só
# viram estado vivo. O SaveSystem é atualizado ANTES da economia para que a
# HUD já leia o novo saldo de Almas quando a economia emitir seus sinais.
func _aplicar_estado_de_corrida(estado: Dictionary) -> void:
	SaveSystem.nivel_cura = int(estado.get("nivel_cura", 0))
	SaveSystem.nivel_veneno = int(estado.get("nivel_veneno", 0))
	SaveSystem.almas_totais = int(estado.get("almas_totais", 0))
	SaveSystem.prestigios = int(estado.get("prestigios", 0))
	EconomyManager.restaurar_corrida(estado)

# Botão de prestígio: zera a corrida e troca o progresso por Almas.
#
# O prestígio faz três coisas ao mesmo tempo (brief §3.10): zera a corrida,
# APAGA a leitura do chefe e concede Almas permanentes que multiplicam todo
# o ouro ganho daqui em diante.
func _prestigiar() -> void:
	var nivel := EconomyManager.obter_nivel()
	if not Prestige.pode_prestigiar(nivel):
		hud.mostrar_aviso("PRESTÍGIO exige nível %d" % Prestige.NIVEL_MINIMO_PRESTIGIO)
		return
	var estado := Prestige.aplicar_prestigio(_estado_da_corrida())
	var almas := int(estado.get("almas_ganhas", 0))
	_aplicar_estado_de_corrida(estado)

	# O chefe ESQUECE o estilo do jogador: a leitura reinicia a cada prestígio
	# (brief §3.10). É a recompensa que faz o prestígio valer a pena.
	AdaptationManager.resetar_leitura()
	_leitura_reidratada = false
	AdaptationManager.definir_fase_chefe(_fase_do_chefe())

	# As missões da corrida recomeçam; as conquistas permanecem.
	MissionManager.resetar_apos_prestigio()

	# Progressão permanente: as Almas multiplicam todo o ouro ganho.
	EconomyManager.definir_multiplicador_permanente(
		Prestige.multiplicador_permanente(int(estado.get("almas_totais", 0)))
	)

	# O jogo volta ao estado inicial: jogador de pé, inimigo #1, sem veneno.
	_aplicar_niveis_de_estilo()
	jogador.reiniciar()
	veneno.limpar()
	veneno.definir_alvo(combat)
	combat.definir_inimigo(1)
	# O chefe final também volta a dormir: a corrida recomeça do primeiro
	# inimigo, e a luta contra ele só reabre na última zona.
	boss.desativar()
	_sincronizar_zona()

	# Eventos: o prestígio e as Almas coletadas contam nas conquistas.
	_registrar_evento("prestigio", 1)
	_registrar_evento("almas", almas)

	_atualizar_hud()
	_atualizar_hud_onda2()
	_atualizar_upgrades_onda2()
	_salvar_estado()
	hud.mostrar_aviso("PRESTÍGIO! +%d Almas (ouro x%.2f)" % [
		almas, EconomyManager.obter_multiplicador_permanente()
	])

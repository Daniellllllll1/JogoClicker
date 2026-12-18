extends Control

class_name HUD

# ==============================================================================
# HUD — painel de informação, painel de adaptação e telegrafo do chefe
# ==============================================================================
#
# A HUD é APRESENTACIONAL: ela não guarda cópia do estado do sistema
# adaptativo. Lê os valores pelos sinais e getters do `AdaptationManager`
# (brief §4.2, plano adaptativo Step 7) e aplica cada valor assim que chega.
#
# Nós esperados na cena da HUD (HUD.tscn):
# - InfoPanel/VBoxContainer/LabelOuro          (Label)  -> quantidade de ouro
# - InfoPanel/VBoxContainer/LabelNivel         (Label)  -> nível atual
# - InfoPanel/VBoxContainer/LabelOuroPS        (Label)  -> ouro por segundo
# - InfoPanel/VBoxContainer/LabelZona          (Label)  -> zona, tier e bônus
# - LabelEvento                                (Label)  -> evento de bônus ativo
# - BotaoAtaque                                (Button) -> botão de ataque
# - PainelAdaptacao/OlhoAdaptacao             (TextureRect) -> olho do chefe
# - PainelAdaptacao/BarraOlho                 (ProgressBar) -> 0-100% de leitura
# - PainelAdaptacao/Icones/IconeDps/AnelDps   (TextureRect) -> anel do eixo dps
# - PainelAdaptacao/Icones/IconeCura/AnelCura (TextureRect) -> anel do eixo cura
# - PainelAdaptacao/Icones/IconeVeneno/AnelVeneno (TextureRect) -> anel do eixo veneno
# - PainelAdaptacao/SeloImunidade             (TextureRect) -> selo de imunidade
# - LabelTelegrafo                             (Label)  -> aviso do telegrafo
# - LabelMiniBoss                              (Label)  -> contra-medida em acao
# - LinhaMira                                  (TextureRect) -> mira do alvo lido
# - LabelAvisoSave                             (Label)  -> aviso de save degradado
# - PainelVida/VBoxVida/LabelVida              (Label)  -> vida do jogador
# - PainelVida/VBoxVida/BarraVidaJogador       (ProgressBar) -> barra de vida
# - PainelVida/VBoxVida/BotaoCura              (Button) -> cura com custo
# - PainelVida/VBoxVida/LabelCooldownCura      (Label)  -> cooldown da cura
# - PainelVida/VBoxVida/LabelStacksVeneno      (Label)  -> stacks no inimigo
# - AudioStreamPlayerTelegrafo                 (AudioStreamPlayer)
# - AudioStreamPlayerMiniBoss                  (AudioStreamPlayer)
# - TimerAvisoSave                             (Timer)

@onready var label_ouro: Label = $InfoPanel/VBoxContainer/LabelOuro
@onready var label_nivel: Label = $InfoPanel/VBoxContainer/LabelNivel
@onready var label_ouro_por_segundo: Label = $InfoPanel/VBoxContainer/LabelOuroPS
@onready var label_zona: Label = $InfoPanel/VBoxContainer/LabelZona
@onready var label_evento: Label = $LabelEvento
@onready var botao_ataque: Button = $BotaoAtaque
@onready var olho_adaptacao: TextureRect = $PainelAdaptacao/OlhoAdaptacao
@onready var barra_olho: ProgressBar = $PainelAdaptacao/BarraOlho
@onready var icone_dps: TextureRect = $PainelAdaptacao/Icones/IconeDps
@onready var icone_cura: TextureRect = $PainelAdaptacao/Icones/IconeCura
@onready var icone_veneno: TextureRect = $PainelAdaptacao/Icones/IconeVeneno
@onready var anel_dps: TextureRect = $PainelAdaptacao/Icones/IconeDps/AnelDps
@onready var anel_cura: TextureRect = $PainelAdaptacao/Icones/IconeCura/AnelCura
@onready var anel_veneno: TextureRect = $PainelAdaptacao/Icones/IconeVeneno/AnelVeneno
@onready var selo_imunidade: TextureRect = $PainelAdaptacao/SeloImunidade
@onready var label_telegrafo: Label = $LabelTelegrafo
@onready var label_mini_boss: Label = $LabelMiniBoss
@onready var linha_mira: TextureRect = $LinhaMira
@onready var label_aviso_save: Label = $LabelAvisoSave
@onready var label_vida: Label = $PainelVida/VBoxVida/LabelVida
@onready var barra_vida: ProgressBar = $PainelVida/VBoxVida/BarraVidaJogador
@onready var botao_cura: Button = $PainelVida/VBoxVida/BotaoCura
@onready var label_cooldown_cura: Label = $PainelVida/VBoxVida/LabelCooldownCura
@onready var label_stacks_veneno: Label = $PainelVida/VBoxVida/LabelStacksVeneno
@onready var audio_telegrafo: AudioStreamPlayer = $AudioStreamPlayerTelegrafo
@onready var audio_mini_boss: AudioStreamPlayer = $AudioStreamPlayerMiniBoss
@onready var timer_aviso_save: Timer = $TimerAvisoSave
@onready var label_missao_1: Label = $PainelMissoes/VBoxMissoes/LabelMissao1
@onready var label_missao_2: Label = $PainelMissoes/VBoxMissoes/LabelMissao2
@onready var label_missao_3: Label = $PainelMissoes/VBoxMissoes/LabelMissao3
@onready var label_streak: Label = $PainelMissoes/VBoxMissoes/LabelStreak
@onready var botao_conquistas: Button = $PainelConquistas/VBoxConquistas/BotaoConquistas
@onready var scroll_conquistas: ScrollContainer = $PainelConquistas/VBoxConquistas/ScrollConquistas
@onready var vbox_lista_conquistas: VBoxContainer = $PainelConquistas/VBoxConquistas/ScrollConquistas/VBoxLista
@onready var label_almas: Label = $PainelPrestigio/VBoxPrestigio/LabelAlmas
@onready var botao_prestigio: Button = $PainelPrestigio/VBoxPrestigio/BotaoPrestigio
@onready var label_aviso: Label = $LabelAviso
@onready var timer_aviso: Timer = $TimerAviso

# Sinal emitido quando o jogador pressiona o botão de ataque
signal ataque_pressionado
# Sinal emitido quando o jogador pede para se curar (custo/cooldown em Main)
signal cura_pressionada
# Sinal emitido quando o jogador pede para prestigiar (as regras ficam no Main)
signal prestigio_solicitado

# Limite acima do qual o ouro é formatado com sufixo K ou M (ex: 1500 -> "1.5K")
@export var limite_formatacao_k: int = 1000

# Cópia de VISTA da lista de conquistas (só para redesenhar a lista quando o
# jogador a abre; o AchievementManager continua sendo a fonte de verdade).
var _conquistas: Array = []
var _lista_conquistas_aberta: bool = false

# --- Paleta (brief §6.2 "Grimório Vivo & Aço Sombrio") ---
const COR_OLHO_NEUTRO: Color = Color("#6E7479")
const COR_AMBAR: Color = Color("#E68A2E")
const COR_JADE: Color = Color("#38B27B")
const COR_VIOLETA: Color = Color("#8E44AD")
const COR_CARMESIM: Color = Color("#D9383A")
const COR_PRATA: Color = Color("#8FA3B0")
const COR_ICONE_APAGADO: Color = Color("#7C8288")

# --- Texturas dos anéis de saturação (assets/ui) ---
const TEXTURA_ANEL_VAZIO = preload("res://assets/ui/anel_saturacao_vazio.png")
const TEXTURA_ANEL_60 = preload("res://assets/ui/anel_saturacao_60.png")
const TEXTURA_ANEL_CHEIO = preload("res://assets/ui/anel_saturacao_cheio.png")

# --- Sons opcionais: o jogo funciona normalmente sem eles ---
const CAMINHO_SFX_TELEGRAFO: String = "res://assets/audio/sfx/telegrafo_chefe.ogg"
const CAMINHO_SFX_MINIBOSS: String = "res://assets/audio/sfx/miniboss_invocado.ogg"

# --- Eixos estilísticos lidos pelo chefe (brief §4.1) ---
const EIXO_DPS: String = "dps"
const EIXO_CURA: String = "cura"
const EIXO_VENENO: String = "veneno"

const ROTULO_DPS: String = "DPS"
const ROTULO_CURA: String = "CURA"
const ROTULO_VENENO: String = "VENENO"

# Rótulos dos tipos de missão (o painel é apresentacional: ele não conhece as
# regras de sorteio, só mostra o que o MissionManager entregou).
const ROTULOS_MISSAO := {
	"cliques": "Cliques", "abates": "Abates", "ouro": "Ouro",
	"curas": "Curas", "veneno": "Veneno", "chefe": "Chefe",
}

func _ready() -> void:
	# Conecta o sinal do botão de ataque. NÃO inicializa os labels com valores
	# zerados hardcoded aqui: o _ready do filho (HUD) roda antes do _ready do pai
	# (Main), o que faria a HUD piscar (0, 1, 0.0) por 1 frame antes de Main
	# carregar o save e aplicar a recompensa offline.
	# Main é responsável por chamar atualizar_display(ouro, nivel, ouro_por_segundo)
	# APÓS carregar o save e aplicar recompensas offline.
	botao_ataque.pressed.connect(_on_botao_ataque_pressionado)
	botao_cura.pressed.connect(_on_botao_cura_pressionado)
	botao_prestigio.pressed.connect(_on_botao_prestigio_pressionado)
	botao_conquistas.pressed.connect(_on_botao_conquistas_pressionado)
	timer_aviso_save.timeout.connect(_esconder_aviso_save)
	timer_aviso.timeout.connect(_esconder_aviso)
	_conectar_adaptacao()
	_conectar_save()
	_carregar_sons()
	aplicar_estado_inicial_adaptacao()

# ==============================================================================
# OURO / NÍVEL
# ==============================================================================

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

# ==============================================================================
# ZONA (AC-027)
# ==============================================================================

# Atualiza o rótulo da zona atual: nome da zona, tier e o bônus passivo dela.
#
# A HUD é apresentacional: ela não sabe de onde vem a zona, só mostra o que o
# Main entregou (mesma política do resto do painel).
func atualizar_zona(nome_zona: String, tier: int, bonus_dano: float, bonus_ouro: float) -> void:
	label_zona.text = "Zona: %s — T%d (+%d%% dano / +%d%% ouro)" % [
		nome_zona, tier, _percentual(bonus_dano), _percentual(bonus_ouro)
	]

# Converte uma fração de bônus em percentual inteiro (0,25 -> 25).
func _percentual(fracao: float) -> int:
	return int(round(fracao * 100.0))

func _on_botao_ataque_pressionado() -> void:
	ataque_pressionado.emit()

func _on_botao_cura_pressionado() -> void:
	cura_pressionada.emit()

# ==============================================================================
# VIDA DO JOGADOR, CURA E VENENO (Onda 2)
# ==============================================================================

# Atualiza a barra e o texto de vida do jogador.
func atualizar_vida_jogador(atual: float, maxima: float) -> void:
	barra_vida.max_value = maxf(maxima, 1.0)
	barra_vida.value = clampf(atual, 0.0, maxima)
	label_vida.text = "Vida: %d/%d" % [roundi(atual), roundi(maxima)]
	label_vida.modulate = COR_CARMESIM if atual <= maxima * Onda2Curves.FRACAO_VIDA_BAIXA else Color.WHITE

# Mostra a contagem da recuperação enquanto o jogador está caído
# (brief §3.14: cai e volta sozinho, sem game over).
func mostrar_recuperacao(restante: float) -> void:
	label_vida.text = "CAÍDO — volta em %.1fs" % maxf(restante, 0.0)
	label_vida.modulate = COR_CARMESIM

# Atualiza o botão de cura: custo em ouro, cooldown e disponibilidade.
func atualizar_botao_cura(custo: int, ouro: int, cooldown_restante: float) -> void:
	botao_cura.text = "CURAR (%d ouro)" % custo
	botao_cura.disabled = cooldown_restante > 0.0 or ouro < custo
	if cooldown_restante > 0.0:
		label_cooldown_cura.text = "Recarga: %.1fs" % cooldown_restante
	else:
		label_cooldown_cura.text = "Pronto"

# Indicador de stacks de veneno no inimigo (Violeta Tóxico, brief §3.2).
func atualizar_stacks_veneno(stacks: int) -> void:
	label_stacks_veneno.text = "VENENO NO INIMIGO: %d" % stacks

# Mostra o indicador de evento ativo na HUD.
# Âmbar #E68A2E — cor de informação tática na paleta do brief (seção 6.2).
func mostrar_evento_ativo() -> void:
	label_evento.text = "EVENTO ATIVO 2X"
	label_evento.modulate = COR_AMBAR
	label_evento.visible = true

# Esconde o indicador de evento quando o bônus termina.
func esconder_evento_ativo() -> void:
	label_evento.text = ""
	label_evento.visible = false

# ==============================================================================
# SISTEMA ADAPTATIVO — painel de leitura (brief §4.2)
# ==============================================================================

# Renderiza o estado atual do chefe uma única vez, no arranque.
# Depois disso, a HUD só reage aos sinais: não guarda cópia do estado.
func aplicar_estado_inicial_adaptacao() -> void:
	atualizar_adaptacao(AdaptationManager.obter_olho(), AdaptationManager.obter_niveis_leitura())

# Aplica o quadro completo de leitura (olho + os três medidores).
func atualizar_adaptacao(olho: float, leituras: Dictionary) -> void:
	atualizar_olho(olho)
	atualizar_leitura(EIXO_DPS, float(leituras.get(EIXO_DPS, 0.0)))
	atualizar_leitura(EIXO_CURA, float(leituras.get(EIXO_CURA, 0.0)))
	atualizar_leitura(EIXO_VENENO, float(leituras.get(EIXO_VENENO, 0.0)))

# Atualiza a barra e a cor do olho do chefe.
# Cinza (neutro) -> âmbar (lendo) -> carmesim (prestes a punir).
func atualizar_olho(valor: float) -> void:
	var olho: float = clampf(valor, 0.0, 100.0)
	barra_olho.value = olho
	olho_adaptacao.modulate = _cor_do_olho(olho)

# Atualiza o anel de saturação de um eixo (0.0-1.0).
func atualizar_leitura(eixo: String, nivel: float) -> void:
	var anel: TextureRect = _anel_do_eixo(eixo)
	if anel == null:
		return
	var textura: Texture2D = TEXTURA_ANEL_VAZIO
	var cor: Color = COR_OLHO_NEUTRO
	if nivel >= _limiar_punicao_normalizado():
		textura = TEXTURA_ANEL_CHEIO
		cor = _cor_do_eixo(eixo)
	elif nivel >= BalanceCurves.SATURACAO_MINIMA:
		textura = TEXTURA_ANEL_60
		cor = _cor_do_eixo(eixo)
	anel.texture = textura
	anel.modulate = cor

# Destaca o ícone do eixo que o chefe está lendo neste momento.
func atualizar_eixo_alvo(eixo: String) -> void:
	icone_dps.modulate = _cor_do_icone(eixo == EIXO_DPS)
	icone_cura.modulate = _cor_do_icone(eixo == EIXO_CURA)
	icone_veneno.modulate = _cor_do_icone(eixo == EIXO_VENENO)

# ==============================================================================
# TELEGRAFO E CONTRA-MEDIDA (brief §4.3 / §4.4)
# ==============================================================================

# Mostra o aviso de telegrafo: o chefe anuncia o eixo que está lendo.
func mostrar_telegrafo(eixo: String) -> void:
	label_telegrafo.text = "ELE ESTÁ LENDO: " + _rotulo_do_eixo(eixo)
	label_telegrafo.visible = true
	linha_mira.visible = true
	tocar_telegrafo()

# Esconde o aviso de telegrafo (o jogador corrigiu o estilo ou a janela fechou).
func esconder_telegrafo() -> void:
	label_telegrafo.text = ""
	label_telegrafo.visible = false
	linha_mira.visible = false

# Mostra a contra-medida em vigor (mini-boss / punição do eixo anunciado).
func mostrar_mini_boss(eixo: String, rotulo: String = "") -> void:
	var nome: String = rotulo if not rotulo.is_empty() else _rotulo_do_eixo(eixo)
	label_mini_boss.text = "CONTRA-MEDIDA: " + nome
	label_mini_boss.visible = true

# Esconde a contra-medida quando a punição expira.
func esconder_mini_boss() -> void:
	label_mini_boss.text = ""
	label_mini_boss.visible = false

# Mostra ou esconde o selo de imunidade a veneno.
func mostrar_selo_imunidade(visivel: bool) -> void:
	selo_imunidade.visible = visivel

# Toca o som do telegrafo, se o arquivo de áudio existir.
func tocar_telegrafo() -> void:
	if audio_telegrafo.stream == null:
		return
	audio_telegrafo.play()

# ==============================================================================
# AVISO DE SAVE
# ==============================================================================

# Mostra um aviso de save degradado (integridade falha ou valor ajustado).
func mostrar_aviso_save(mensagem: String) -> void:
	if mensagem.is_empty():
		return
	label_aviso_save.text = mensagem
	label_aviso_save.visible = true
	timer_aviso_save.start()

func _esconder_aviso_save() -> void:
	label_aviso_save.text = ""
	label_aviso_save.visible = false

# ==============================================================================
# PAINÉIS GERENCIAIS — MISSÕES, CONQUISTAS E PRESTÍGIO
# ==============================================================================

# Atualiza o painel de missões com a lista entregue pelo MissionManager.
#
# A HUD não guarda cópia do painel: ela redesenha o que o gerenciador entregou.
func atualizar_missoes(missoes: Array, streak: int) -> void:
	var labels: Array[Label] = [label_missao_1, label_missao_2, label_missao_3]
	for i in labels.size():
		var label: Label = labels[i]
		if i >= missoes.size():
			label.text = ""
			continue
		var missao: Dictionary = missoes[i]
		label.text = "%s  %d/%d" % [
			_rotulo_do_tipo(str(missao.get("tipo", ""))),
			int(missao.get("progresso", 0)),
			int(missao.get("alvo", 0)),
		]
	label_streak.text = "SEQUÊNCIA: %d" % streak

# Atualiza o contador de conquistas e, se a lista estiver aberta, a lista.
func atualizar_conquistas(conquistas: Array) -> void:
	_conquistas = conquistas
	var obtidas := 0
	for c in conquistas:
		if bool(c.get("desbloqueada", false)):
			obtidas += 1
	botao_conquistas.text = "CONQUISTAS %d/%d" % [obtidas, conquistas.size()]
	if _lista_conquistas_aberta:
		_preencher_lista_conquistas()

# Abre ou fecha a lista de conquistas.
func _on_botao_conquistas_pressionado() -> void:
	_lista_conquistas_aberta = not _lista_conquistas_aberta
	scroll_conquistas.visible = _lista_conquistas_aberta
	if _lista_conquistas_aberta:
		_preencher_lista_conquistas()

# Reconstrói a lista de conquistas: um label por conquista.
#
# Os filhos antigos são removidos do árbol ANTES do queue_free: sem isso, um
# redesenho no mesmo quadro poderia liberar os labels recém-criados.
func _preencher_lista_conquistas() -> void:
	for filho in vbox_lista_conquistas.get_children():
		vbox_lista_conquistas.remove_child(filho)
		filho.queue_free()
	for c in _conquistas:
		var label := Label.new()
		var obtida := bool(c.get("desbloqueada", false))
		label.text = "%s %s — %s" % [
			"[x]" if obtida else "[ ]",
			str(c.get("titulo", "")),
			str(c.get("descricao", "")),
		]
		label.modulate = COR_JADE if obtida else COR_ICONE_APAGADO
		vbox_lista_conquistas.add_child(label)

# Atualiza o painel de prestígio: saldo de Almas, multiplicador e botão.
func atualizar_prestigio(nivel: int, almas: int, multiplicador: float, disponivel: bool) -> void:
	label_almas.text = "ALMAS: %d  (ouro x%.2f)" % [almas, multiplicador]
	botao_prestigio.text = "PRESTIGIAR (nível %d)" % nivel
	botao_prestigio.disabled = not disponivel

func _on_botao_prestigio_pressionado() -> void:
	prestigio_solicitado.emit()

# Rótulo legível do tipo de missão.
func _rotulo_do_tipo(tipo: String) -> String:
	return str(ROTULOS_MISSAO.get(tipo, tipo.to_upper()))

# ==============================================================================
# AVISO DE JOGO
# ==============================================================================

# Mostra um aviso de jogo (prêmio, prestígio, bloqueio) por alguns segundos.
func mostrar_aviso(mensagem: String) -> void:
	if mensagem.is_empty():
		return
	label_aviso.text = mensagem
	label_aviso.visible = true
	timer_aviso.start()

func _esconder_aviso() -> void:
	label_aviso.text = ""
	label_aviso.visible = false

# ==============================================================================
# CONEXÕES E HELPERS
# ==============================================================================

func _conectar_adaptacao() -> void:
	# Sinais do AdaptationManager: a HUD não guarda cópia do estado, apenas
	# reage ao que o chefe anuncia (plano adaptativo Step 7).
	_conectar_sinal(AdaptationManager.leitura_alterada, _on_leitura_alterada)
	_conectar_sinal(AdaptationManager.olho_alterado, _on_olho_alterado)
	_conectar_sinal(AdaptationManager.eixo_alterado, _on_eixo_alterado)
	_conectar_sinal(AdaptationManager.telegrafo_iniciado, _on_telegrafo_iniciado)
	_conectar_sinal(AdaptationManager.punicao_aplicada, _on_punicao_aplicada)
	_conectar_sinal(AdaptationManager.punicao_removida, _on_punicao_removida)
	_conectar_sinal(AdaptationManager.estado_alterado, _on_estado_alterado)

func _conectar_save() -> void:
	# O aviso de save pode ter sido emitido durante o carregamento (antes de a
	# HUD existir): por isso o último aviso fica guardado no SaveSystem.
	_conectar_sinal(SaveSystem.aviso_save, mostrar_aviso_save)
	mostrar_aviso_save(SaveSystem.ultimo_aviso)

func _conectar_sinal(sinal: Signal, callback: Callable) -> void:
	if not sinal.is_connected(callback):
		sinal.connect(callback)

func _carregar_sons() -> void:
	# Os sons são placeholders do plano: se o arquivo não existir, o jogo
	# continua funcionando em silêncio (Step 8 do plano adaptativo).
	if ResourceLoader.exists(CAMINHO_SFX_TELEGRAFO):
		audio_telegrafo.stream = load(CAMINHO_SFX_TELEGRAFO)
	if ResourceLoader.exists(CAMINHO_SFX_MINIBOSS):
		audio_mini_boss.stream = load(CAMINHO_SFX_MINIBOSS)

func _on_leitura_alterada(eixo: String, nivel: float) -> void:
	atualizar_leitura(eixo, nivel)

func _on_olho_alterado(novo_valor: float) -> void:
	atualizar_olho(novo_valor)

func _on_eixo_alterado(novo_eixo: String) -> void:
	atualizar_eixo_alvo(novo_eixo)

func _on_telegrafo_iniciado(eixo: String) -> void:
	mostrar_telegrafo(eixo)

func _on_punicao_aplicada(eixo: String, variante: EnemyVariant) -> void:
	mostrar_mini_boss(eixo, variante.obter_rotulo())
	mostrar_selo_imunidade(variante.eh_imune_veneno())
	if audio_mini_boss.stream != null:
		audio_mini_boss.play()

func _on_punicao_removida(_eixo: String) -> void:
	esconder_mini_boss()
	mostrar_selo_imunidade(false)

func _on_estado_alterado(estado: int) -> void:
	# O telegrafo só vale enquanto o chefe está no estado TELEGRAFA.
	if estado != AdaptationManager.Estado.TELEGRAFA:
		esconder_telegrafo()

func _anel_do_eixo(eixo: String) -> TextureRect:
	match eixo:
		EIXO_DPS:
			return anel_dps
		EIXO_CURA:
			return anel_cura
		EIXO_VENENO:
			return anel_veneno
	return null

func _rotulo_do_eixo(eixo: String) -> String:
	match eixo:
		EIXO_DPS:
			return ROTULO_DPS
		EIXO_CURA:
			return ROTULO_CURA
		EIXO_VENENO:
			return ROTULO_VENENO
	return eixo.to_upper()

func _cor_do_eixo(eixo: String) -> Color:
	match eixo:
		EIXO_DPS:
			return COR_AMBAR
		EIXO_CURA:
			return COR_JADE
		EIXO_VENENO:
			return COR_VIOLETA
	return COR_OLHO_NEUTRO

func _cor_do_icone(destacado: bool) -> Color:
	return Color.WHITE if destacado else COR_ICONE_APAGADO

func _cor_do_olho(valor: float) -> Color:
	if valor <= BalanceCurves.LIMIAR_TELEGRAFIA:
		var t: float = clampf(valor / maxf(BalanceCurves.LIMIAR_TELEGRAFIA, 0.001), 0.0, 1.0)
		return COR_OLHO_NEUTRO.lerp(COR_AMBAR, t)
	var faixa: float = maxf(BalanceCurves.LIMIAR_PUNICAO - BalanceCurves.LIMIAR_TELEGRAFIA, 0.001)
	var t2: float = clampf((valor - BalanceCurves.LIMIAR_TELEGRAFIA) / faixa, 0.0, 1.0)
	return COR_AMBAR.lerp(COR_CARMESIM, t2)

func _limiar_punicao_normalizado() -> float:
	return BalanceCurves.LIMIAR_PUNICAO / 100.0

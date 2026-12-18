class_name Boss
extends Node2D

# ==============================================================================
# Boss — "O Arquivista de Cicatrizes", o chefe final (brief §3.12).
#
# O chefe é um INIMIGO com três fases. A cada fase:
#   1. a armadura muda (o multiplicador de dioxide recebido muda e a silhueta
#      muda de cor);
#   2. o chefe sugere um eixo para a contra-medida — quem decide é o
#      AdaptationManager, que pode recusar a troca (eixo sem leitura viva,
#      cooldown em andamento ou estilo único viável).
#
# O Boss NÃO conhece nenhum autoload: ele é um alvo de dano, como o Combat.
# Isso o mantém testável no modo `-s` (scripts soltos não enxergam autoload)
# e deixa o Main como único ponto que decide a política da luta.
# ==============================================================================

signal ativado()
signal desativado()
signal vida_alterada(atual: float, maxima: float)
signal fase_alterada(fase: int, configuracao: Dictionary)
signal derrotado(recompensa: int)

@onready var sprite_chefe: Sprite2D = get_node_or_null("SpriteChefe")
@onready var barra_vida: ProgressBar = get_node_or_null("BarraVida")
@onready var label_nome: Label = get_node_or_null("LabelNome")
@onready var label_fase: Label = get_node_or_null("LabelFase")

var _ativo: bool = false
var _derrotado: bool = false
var _vida_atual: float = 0.0
var _vida_maxima: float = 0.0
var _fase: int = 1
var _recompensa: int = 0
var _imune_veneno: bool = false
var _indice_inimigo: int = 0

# ==============================================================================
# CICLO DE VIDA DA LUTA
# ==============================================================================

# Ativa a luta contra o chefe.
#
# `indice_inimigo` é o número do inimigo que o jogador enfrentava: a vida e a
# recompensa do chefe escalam com ele (BossCurves).
func ativar(indice_inimigo: int) -> void:
	_indice_inimigo = maxi(indice_inimigo, 0)
	_vida_maxima = BossCurves.vida_inimigo(_indice_inimigo)
	_vida_atual = _vida_maxima
	_recompensa = BossCurves.recompensa(_indice_inimigo)
	_fase = 1
	_ativo = true
	_derrotado = false
	_imune_veneno = false
	_atualizar_visual()
	vida_alterada.emit(_vida_atual, _vida_maxima)
	fase_alterada.emit(_fase, BossCurves.configuracao_da_fase(_fase))
	ativado.emit()

# Encerra a luta (vitória ou recuo) e devolve o chefe ao estado inerte.
func desativar() -> void:
	if not _ativo:
		return
	_ativo = false
	_atualizar_visual()
	desativado.emit()

# ==============================================================================
# DANO
# ==============================================================================

# Aplica dano direto (clique e auto-ataque).
#
# O dano passa pela armadura da fase: na fase 1 o chefe recebe 55% do dano,
# na fase 3 recebe tudo.
func aplicar_dano(dano: float) -> void:
	if not _ativo:
		return
	if dano <= 0.0 or not is_finite(dano):
		return
	var recebido: float = dano * BossCurves.multiplicador_dano_da_fase(_fase)
	_vida_atual = maxf(0.0, _vida_atual - recebido)
	vida_alterada.emit(_vida_atual, _vida_maxima)
	if _vida_atual <= 0.0:
		_derrotar()
		return
	_verificar_fase()

# Aplica dano de veneno (DoT).
#
# Devolve false quando o chefe NÃO recebeu o dano — a imunidade do Monólito
# Vítreo vale para o chefe final também.
func aplicar_dano_veneno(dano: float) -> bool:
	if not _ativo:
		return false
	if dano <= 0.0 or not is_finite(dano):
		return false
	if _imune_veneno:
		return false
	aplicar_dano(dano)
	return true

# ==============================================================================
# CONSULTAS
# ==============================================================================

func esta_ativo() -> bool:
	return _ativo

func esta_derrotado() -> bool:
	return _derrotado

func obter_fase() -> int:
	return _fase

func obter_configuracao() -> Dictionary:
	return BossCurves.configuracao_da_fase(_fase)

func obter_vida_atual() -> float:
	return _vida_atual

func obter_vida_maxima() -> float:
	return _vida_maxima

func obter_recompensa() -> int:
	return _recompensa

# Define se o chefe está imune a veneno (o Monólito Vítreo do mini-boss).
func definir_imune_veneno(imune: bool) -> void:
	_imune_veneno = imune

func eh_imune_veneno() -> bool:
	return _imune_veneno

# ==============================================================================
# INTERNOS
# ==============================================================================

func _derrotar() -> void:
	_ativo = false
	_derrotado = true
	_atualizar_visual()
	derrotado.emit(_recompensa)

# Verifica se a queda de vida mudou a fase do chefe.
#
# A fase só AVANÇA: um golpe pequeno nunca devolve o jogador para a fase
# anterior (o progresso da luta não pode voltar).
func _verificar_fase() -> void:
	var nova_fase: int = BossCurves.fase_por_vida(_vida_atual, _vida_maxima)
	if nova_fase <= _fase:
		return
	_fase = nova_fase
	_atualizar_visual()
	fase_alterada.emit(_fase, BossCurves.configuracao_da_fase(_fase))

# Atualiza a cena do chefe.
#
# Os nós visuais são OPCIONAIS: o teste unitário instancia o Boss sem cena, e
# um caminho nulo aqui derrubaria o teste inteiro.
func _atualizar_visual() -> void:
	if sprite_chefe != null:
		sprite_chefe.visible = _ativo
		sprite_chefe.modulate = BossCurves.cor_da_fase(_fase) if _ativo else Color.WHITE
	if barra_vida != null:
		barra_vida.max_value = maxf(_vida_maxima, 1.0)
		barra_vida.value = _vida_atual
		barra_vida.visible = _ativo
	if label_nome != null:
		label_nome.text = BossCurves.NOME_CHEFE
	if label_fase != null:
		label_fase.text = BossCurves.nome_da_fase(_fase)
		label_fase.visible = _ativo

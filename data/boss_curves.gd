class_name BossCurves
extends RefCounted

# ==============================================================================
# BossCurves — o chefe final "O Arquivista de Cicatrizes" (brief §3.12).
#
# O chefe tem TRÊS fases. Cada fase reconfigura a armadura (as placas mudam a
# silhueta) e o eixo que ele mira: a luta é a prova de que o jogador entendeu
# o sistema adaptativo — o Arquivista não é um "inimigo com mais vida", é um
# leitor de estilo que alterna a própria contra-medida.
#
# Todos os números vivem aqui (brief §9.5): `scripts/game/Boss.gd` não guarda
# nenhum valor de balanceamento.
# ==============================================================================

const NOME_CHEFE: String = "O ARQUIVISTA DE CICATRIZES"

# Vida inicial do chefe: cresce com o número de inimigos vencidos, para que a
# luta do chefe final escale com a corrida do jogador.
const VIDA_BASE: float = 4_000.0
const VIDA_POR_INIMIGO: float = 120.0

# Ouro dropado pelo chefe.
const RECOMPENSA_BASE: int = 2_500
const RECOMPENSA_POR_INIMIGO: int = 90

# Índice do inimigo a partir do qual o jogador encontra o chefe.
#
# É o PRIMEIRO INIMIGO DA ÚLTIMA ZONA do mapa (AC-027/AC-023): a zona 3,
# "Câmara do Arquivista" — o nome da zona já é o nome do chefe. O mapa tem
# 4 zonas x 3 tiers x 5 inimigos, então a última zona começa no índice 46.
#
# O gatilho é EXATO (ver Main._iniciar_luta_de_chefe_se_precisar): o número
# do inimigo só cresce, então um ">=" faria o chefe ressurgir a cada abate.
const INIMIGO_INICIAL_DO_CHEFE: int = 46

# A fração da vida máxima em que cada fase COMEÇA (descendo).
# Fase 1: de 100% até 66% · Fase 2: de 66% até 33% · Fase 3: de 33% até 0%.
const LIMIARES: Array[float] = [0.66, 0.33]

# As três fases do chefe.
#
# `multiplicador_dano_recebido` É a armadura: quanto menor, mais o jogador
# precisa investir em cada golpe. `eixo_mirado` é a SUGESTÃO de contra-medida —
# quem decide de fato é o AdaptationManager, que pode recusar a troca (eixo
# sem leitura viva, cooldown em andamento ou estilo único viável).
const FASES: Array[Dictionary] = [
	{
		"id": 1,
		"nome": "Guarda-Cicatrizes",
		"multiplicador_dano_recebido": 0.55,
		"eixo_mirado": "dps",
		"cor": "E68A2E",
		"descricao": "A armadura cobre o núcleo: o Arquivista lê o golpe antes de devolver.",
	},
	{
		"id": 2,
		"nome": "Livro Aberto",
		"multiplicador_dano_recebido": 0.80,
		"eixo_mirado": "cura",
		"cor": "8E44AD",
		"descricao": "Uma placa da armadura se abre: o Arquivista agora mede o quanto você se cura.",
	},
	{
		"id": 3,
		"nome": "Cicatriz Aberta",
		"multiplicador_dano_recebido": 1.0,
		"eixo_mirado": "veneno",
		"cor": "D9383A",
		"descricao": "Sem armadura: o Arquivista alterna a contra-medida a cada fase.",
	},
]

# ==============================================================================
# CONSULTAS
# ==============================================================================

# Quantidade de fases do chefe.
static func total_fases() -> int:
	return FASES.size()

# Configuração de uma fase.
#
# Devolve uma CÓPIA: quem recebe não pode reescrever a curva compartilhada
# (imutabilidade).
static func configuracao_da_fase(fase: int) -> Dictionary:
	var indice: int = clampi(fase - 1, 0, FASES.size() - 1)
	var configuracao: Dictionary = FASES[indice]
	return configuracao.duplicate(true)

# Nome da fase (exibido no HUD da luta).
static func nome_da_fase(fase: int) -> String:
	var configuracao: Dictionary = configuracao_da_fase(fase)
	return String(configuracao["nome"])

# Cor da armadura da fase (a silhueta muda de cor a cada fase).
static func cor_da_fase(fase: int) -> Color:
	var configuracao: Dictionary = configuracao_da_fase(fase)
	return Color(String(configuracao["cor"]))

# Eixo que a fase sugere mirar.
static func eixo_da_fase(fase: int) -> String:
	var configuracao: Dictionary = configuracao_da_fase(fase)
	return String(configuracao["eixo_mirado"])

# Multiplicador de dano recebido (a armadura).
static func multiplicador_dano_da_fase(fase: int) -> float:
	var configuracao: Dictionary = configuracao_da_fase(fase)
	return float(configuracao["multiplicador_dano_recebido"])

# Descrição da fase (usada no aviso de troca de fase).
static func descricao_da_fase(fase: int) -> String:
	var configuracao: Dictionary = configuracao_da_fase(fase)
	return String(configuracao["descricao"])

# Fase correspondente a uma fração de vida.
#
# A fase só AVANÇA: uma fase mais fraca nunca substitui a atual (o jogador
# não pode perder o progresso da luta por causa de um golpe pequeno).
static func fase_por_vida(vida_atual: float, vida_maxima: float) -> int:
	if vida_maxima <= 0.0:
		return 1
	var fracao: float = clampf(vida_atual / vida_maxima, 0.0, 1.0)
	var fase: int = 1
	for indice in range(LIMIARES.size()):
		if fracao <= LIMIARES[indice]:
			fase = maxi(fase, indice + 2)
	return fase

# ==============================================================================
# CURVAS DE VIDA E RECOMPENSA
# ==============================================================================

# Vida do chefe para um determinado índice de inimigo.
static func vida_inimigo(indice_inimigo: int) -> float:
	var indice: int = maxi(indice_inimigo, 0)
	return VIDA_BASE + VIDA_POR_INIMIGO * float(indice)

# Recompensa do chefe para um determinado índice de inimigo.
static func recompensa(indice_inimigo: int) -> int:
	var indice: int = maxi(indice_inimigo, 0)
	return RECOMPENSA_BASE + RECOMPENSA_POR_INIMIGO * indice

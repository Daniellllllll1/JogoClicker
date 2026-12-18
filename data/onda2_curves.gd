class_name Onda2Curves
extends RefCounted

# ==============================================================================
# Onda2Curves — fonte unica das constantes da Onda 2 (vida, cura e veneno).
#
# Vive em `data/` pelo mesmo motivo de BalanceCurves (brief §9.5): ajustar o
# balanceamento nao pode exigir editar a logica de Jogador/Veneno/Main.
#
# O nivel do jogador NAO e um eixo desta onda: ele continua derivado do ouro
# (1 + int(ouro / 100)). Os eixos de estilo sao vida, cura e veneno.
# ==============================================================================

# --- Jogador ------------------------------------------------------------------
# Vida base e ganho de vida maxima por nivel do upgrade de cura.
const VIDA_BASE_JOGADOR: float = 100.0
const VIDA_POR_NIVEL_CURA: float = 10.0

# Tempo caido antes de voltar sozinho (brief §3.14: sem game over classico;
# o jogador nunca perde ouro, upgrades ou progresso).
const TEMPO_RENASCIMENTO: float = 3.0
const FRACAO_VIDA_RENASCIMENTO: float = 1.0

# Piso da cura efetiva (brief §4.4: punicao escala, nunca tranca).
#
# O valor NAO e copiado aqui: vem do BalanceCurves, que e a fonte unica do
# piso de eficiencia da punicao no jogo inteiro. Duas constantes com o mesmo
# numero divergem em silencio (LOW-06).
const PISO_CURA: float = BalanceCurves.PISO_EFICIENCIA_PUNICAO

# --- Inimigo ------------------------------------------------------------------
# Dano que o inimigo causa no jogador, escalado pelo numero do inimigo.
const DANO_INIMIGO_BASE: float = 4.0
const DANO_INIMIGO_FATOR: float = 1.05
# Segundos entre dois ataques do inimigo.
const CADENCIA_ATAQUE_INIMIGO: float = 2.0

# --- Cura (consumivel e upgrade) ----------------------------------------------
const CURA_BASE: float = 20.0
const CURA_FATOR: float = 1.25
const CUSTO_CURA_BASE: int = 12
const CUSTO_CURA_FATOR: float = 1.5
const COOLDOWN_CURA: float = 4.0

# --- Veneno (stacks no inimigo e upgrade) --------------------------------------
const VENENO_STACKS_MAX: int = 5
const VENENO_DANO_POR_STACK: float = 2.0
const VENENO_FATOR: float = 1.30
const VENENO_INTERVALO_TICK: float = 1.0
const CUSTO_VENENO_BASE: int = 15
const CUSTO_VENENO_FATOR: float = 1.5

# --- Loop e interface ---------------------------------------------------------
# Intervalo (em segundos) entre as atualizacoes de texto da HUD.
const INTERVALO_ATUALIZACAO_HUD: float = 0.1

# Teto de ticks processados por quadro (veneno e auto-ataque): protege contra
# a espiral de morte quando um frame leva muito tempo.
const MAX_TICKS_POR_FRAME: int = 60

# Fracao da vida maxima abaixo da qual a HUD mostra a vida em carmesim.
const FRACAO_VIDA_BAIXA: float = 0.25

# ==============================================================================
# FUNCOES DERIVADAS
# ==============================================================================

# Vida maxima do jogador para um dado nivel do upgrade de cura.
static func vida_maxima_jogador(nivel_cura: int) -> float:
	return VIDA_BASE_JOGADOR + VIDA_POR_NIVEL_CURA * maxi(nivel_cura, 0)

# Dano do inimigo de indice n (1-based).
static func dano_inimigo(inimigo_numero: int) -> float:
	return DANO_INIMIGO_BASE * pow(DANO_INIMIGO_FATOR, maxi(inimigo_numero - 1, 0))

# Cura aplicada por um dado nivel do upgrade de cura (antes da punicao).
static func cura_quantidade(nivel_cura: int) -> float:
	return CURA_BASE * pow(CURA_FATOR, maxi(nivel_cura, 0))

# Custo em ouro do proximo nivel do upgrade de cura.
static func custo_cura(nivel_cura: int) -> int:
	return int(CUSTO_CURA_BASE * pow(CUSTO_CURA_FATOR, maxi(nivel_cura, 0)))

# Dano por stack de veneno para um dado nivel do upgrade de veneno.
static func veneno_por_stack(nivel_veneno: int) -> float:
	return VENENO_DANO_POR_STACK * pow(VENENO_FATOR, maxi(nivel_veneno, 0))

# Custo em ouro do proximo nivel do upgrade de veneno.
static func custo_veneno(nivel_veneno: int) -> int:
	return int(CUSTO_VENENO_BASE * pow(CUSTO_VENENO_FATOR, maxi(nivel_veneno, 0)))

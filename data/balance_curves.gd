class_name BalanceCurves
extends RefCounted

# ==============================================================================
# BalanceCurves — fonte única de verdade das curvas e limiares do jogo.
#
# Todas as constantes de balanceamento vivem aqui (brief §9.5): editar o
# balanceamento nunca deve exigir mexer na lógica de Combat/EconomyManager.
#
# Os valores abaixo NAO sao chutados — foram obtidos por varredura de parametros
# em `tools/simular_balanceamento.py` (ver `docs/plans/evidencia-balanceamento.txt`
# e `docs/plans/2026-12-14-curvas-de-balanceamento.md`).
#
# Objetivo alcancado (numero de cliques para matar, ver §4.6 do brief):
#   inimigos   1- 5  -> 12,65 cliques (faixa 10-60) OK
#   inimigos   6-20  ->  9,62 cliques (faixa  8-30) OK
#   inimigos  21-50  ->  8,52 cliques (faixa  4-20) OK
#   inimigos  51-100 ->  5,89 cliques (faixa  2-12) OK
# ==============================================================================

# --- Curva de vida do inimigo -------------------------------------------------
# vida(n) = VIDA_BASE * VIDA_FATOR^(n-1)
const VIDA_BASE: float = 12.0
const VIDA_FATOR: float = 1.10

# --- Curva de recompensa do inimigo ------------------------------------------
# recompensa(n) = RECOMPENSA_BASE * RECOMPENSA_FATOR^(n-1)
# Relacao que mantem o numero de cliques estavel (brief §4.6):
#   VIDA_FATOR ≈ RECOMPENSA_FATOR^(log(DANO_FATOR)/log(DANO_CUSTO_FATOR))
const RECOMPENSA_BASE: float = 5.0
const RECOMPENSA_FATOR: float = 1.18

# --- Upgrades: dano por clique ------------------------------------------------
# Efeito multiplicativo (1.40^nivel). O custo cresce MAIS rapido que o efeito
# (1.70^nivel) — sem isso o retorno do upgrade cai e o jogo vira uma parede.
const DANO_BASE: float = 1.0
const DANO_FATOR: float = 1.40
const DANO_CUSTO_BASE: int = 15
const DANO_CUSTO_FATOR: float = 1.70

# --- Upgrades: ouro por segundo -----------------------------------------------
const OPS_BASE: float = 1.0
const OPS_FATOR: float = 1.45
const OPS_CUSTO_BASE: int = 10
const OPS_CUSTO_FATOR: float = 1.70

# --- Upgrades: auto-ataque (dano por segundo automatico) ----------------------
const AUTO_BASE: float = 0.25
const AUTO_FATOR: float = 1.40
const AUTO_CUSTO_BASE: int = 40
const AUTO_CUSTO_FATOR: float = 1.70

# --- Ritmo de referencia do jogador --------------------------------------------
# Cliques por segundo usados para converter DPS em "dano por clique equivalente".
const CLICK_RATE: float = 3.0

# --- Ritmo de progressao ------------------------------------------------------
# Inimigos derrotados para cada marco de zona (usado por HUD/EventManager).
const INIMIGOS_POR_ZONA: int = 20

# --- Teto de progresso (derivado da curva de nivel) ---------------------------
# O nivel do jogador e 1 + int(ouro / OURO_POR_NIVEL). O teto de ouro e o teto
# de nivel sao derivados um do outro para que NENHUM save legitimo seja
# truncado pelo clamp de sanidade: um save autenticado com 2 bilhoes de ouro
# seria cortado a 1 bilhao a cada carga (achado MED-04 da auditoria).
#
# O teto de ouro tambem e aplicado em memoria pelo EconomyManager, para que o
# jogo nunca produza um valor que o proprio save rejeitaria.
const OURO_POR_NIVEL: int = 100
const OURO_MAXIMO: int = 1_000_000_000          # 10^9
const NIVEL_MAXIMO: int = 10_000_001            # 1 + int(OURO_MAXIMO / OURO_POR_NIVEL)

# ==============================================================================
# SISTEMA ADAPTATIVO (brief §4) — limiares e taxas
# ==============================================================================

# --- Janela de observacao -----------------------------------------------------
# A leitura usa uma janela deslizante em segundos. Janelas curtas demais
# reagem a um espasmo; janelas longas demais nao respondem a mudanca de estilo.
const JANELA_OBSERVACAO_S: float = 30.0

# --- Decaimento ----------------------------------------------------------------
# Fracao da leitura perdida por segundo quando o jogador NAO repete o estilo.
# E a contra-jogada: diversificar faz a leitura cair.
const TAXA_DECAIMENTO_LEITURA: float = 0.05

# --- Normalizacao --------------------------------------------------------------
# Peso de cada eixo na soma do "esforco estilistico" da janela.
const PESO_DPS: float = 1.0
const PESO_CURA: float = 1.0
const PESO_VENENO: float = 1.0
# Peso do balde de auto-ataque (fora dos tres eixos: so dilui a leitura).
const PESO_AUTO: float = 1.0

# Saturacao minima (fracao do esforco total) para o eixo contar como "lido".
# Abaixo disso o chefe ignora o eixo — evita punir o jogador por um estilo
# que ele praticamente nao usou.
const SATURACAO_MINIMA: float = 0.25

# --- Olho de Adaptacao (medidor 0-100%) ---------------------------------------
# Sobe enquanto o eixo dominante esta saturado; cai quando o jogador alterna.
const TAXA_SUBIDA_OLHO: float = 4.0        # pontos de olho por segundo
const TAXA_DESCIDA_OLHO: float = 6.0       # pontos de olho por segundo
const LIMIAR_TELEGRAFIA: float = 60.0      # >= 60% -> o chefe anuncia a punicao
const LIMIAR_PUNICAO: float = 85.0         # >= 85% -> a punicao e aplicada

# --- Janela de reacao e cooldown ---------------------------------------------
# Tempo entre o telegrafo e a punicao: e a janela em que o jogador pode corrigir.
const JANELA_REACAO_S: float = 3.0
# Tempo minimo entre duas trocas de eixo. Evita troca spam e frustracao.
const COOLDOWN_TROCA_EIXO_S: float = 25.0

# --- Punicoes (brief §4.4) ----------------------------------------------------
# Cada punicao ESCALA, nao tranca: o multiplicador tem piso e nunca zera a
# producao do jogador (regra "punicao escala, nao tranca").
const PUNICAO_DPS_REDUCAO_CLIQUE: float = 0.40  # -40% no dano por clique
const PUNICAO_DPS_IMUNE_AUTOMATICO: bool = true  # auto-ataque NAO e afetado
const PUNICAO_CURA_DRENAGEM: float = 0.50        # -50% na cura aplicada
const PUNICAO_VENENO_IMUNE: bool = true          # immune a dano continuo

# Sombra minima de eficiencia sob punicao (piso). Nunca chega a zero.
const PISO_EFICIENCIA_PUNICAO: float = 0.25

# --- Vida e decaimento da punicao ---------------------------------------------
# Tempo maximo que a punicao sobrevive SEM leitura viva no eixo punido.
# Passada uma janela de observacao inteira sem leitura, o chefe para de
# acreditar no estilo anunciado e a punicao expira sozinha: o jogador AFK
# (e o periodo offline, que nao tem TTL no save) nao fica preso numa
# penalidade eterna.
const TTL_PUNICAO_S: float = 60.0

# Quantos degraus a punicao usa enquanto decai. O grau e quantizado para
# nao recriar a EnemyVariant a cada quadro (so muda quando o degrau muda).
const PASSOS_DECAIMENTO_PUNICAO: int = 4

# --- Timeout do estado ADAPTA ------------------------------------------------
# Tempo maximo que o chefe fica no estado ADAPTA esperando a punicao.
# Estourado, o chefe volta a OBSERVA sem punir: o jogador que alterna estilos
# em ciclo curto nao fica preso no estado (o estado ADAPTA nao e um beco sem
# saida).
const TIMEOUT_ADAPTA_S: float = 15.0

# --- Regras globais do sistema adaptativo -------------------------------------
# No maximo 1 eixo punido por vez (2 no chefe final, em fases distintas).
const MAX_EIXOS_PUNIDOS: int = 1

# --- Escalada por fase do chefe (brief §4.5) ----------------------------------
# FASE 1 (comum): o chefe SO telegrafa — avisa, mas nao pune. O jogador aprende
#   o sistema antes de sofrer a contra-medida.
# FASE 2 (elite): o chefe telegrafa E pune (invoca o mini-boss da contra-medida).
# FASE 3 (chefe final — Arquivista de Cicatrizes): telegrafa, pune e alterna o
#   eixo punido ao longo da luta (em fases distintas, nunca dois ao mesmo tempo).
const FASE_CHEFE_COMUM: int = 1
const FASE_CHEFE_ELITE: int = 2
const FASE_CHEFE_FINAL: int = 3

# Quantos inimigos o jogador enfrenta na fase 1 (so telegrafo) antes de a
# punicao entrar. 3 inimigos = o jogador ve o telegrafo (que exige ~15 s de
# leitura) e aprende o sistema sem deixar a mecanica invisivel na 1a sessao.
const INIMIGOS_FASE_COMUM: int = 3

# ==============================================================================
# FUNCOES DERIVADAS
# ==============================================================================

# Vida do inimigo de indice n (1-based).
static func vida_inimigo(indice: int) -> float:
	return VIDA_BASE * pow(VIDA_FATOR, maxi(indice - 1, 0))

# Ouro dropado pelo inimigo de indice n (1-based).
static func recompensa_inimigo(indice: int) -> float:
	return RECOMPENSA_BASE * pow(RECOMPENSA_FATOR, maxi(indice - 1, 0))

# Dano por clique para um dado nivel de upgrade.
static func dano_clique(nivel: int) -> float:
	return DANO_BASE * pow(DANO_FATOR, maxi(nivel, 0))

# Ouro por segundo para um dado nivel de upgrade.
static func ouro_por_segundo(nivel: int) -> float:
	return OPS_BASE * pow(OPS_FATOR, maxi(nivel, 0))

# Dano por segundo do auto-ataque para um dado nivel de upgrade.
static func dano_auto(nivel: int) -> float:
	return AUTO_BASE * pow(AUTO_FATOR, maxi(nivel, 0))

# Custo do upgrade de dano por clique no nivel informado.
static func custo_dano(nivel: int) -> int:
	return int(DANO_CUSTO_BASE * pow(DANO_CUSTO_FATOR, maxi(nivel, 0)))

# Custo do upgrade de ouro por segundo no nivel informado.
static func custo_ops(nivel: int) -> int:
	return int(OPS_CUSTO_BASE * pow(OPS_CUSTO_FATOR, maxi(nivel, 0)))

# Custo do upgrade de auto-ataque no nivel informado.
static func custo_auto(nivel: int) -> int:
	return int(AUTO_CUSTO_BASE * pow(AUTO_CUSTO_FATOR, maxi(nivel, 0)))

# Nivel do jogador para uma quantidade de ouro acumulado.
static func nivel_por_ouro(ouro_total: int) -> int:
	return 1 + int(ouro_total / OURO_POR_NIVEL)

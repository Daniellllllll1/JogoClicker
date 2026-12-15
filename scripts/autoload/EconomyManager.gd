extends Node

class_name EconomyManager

# ==============================================================================
# EconomyManager — Fonte única de verdade para a economia do jogo.
#
# Gerencia ouro, ouro por segundo, dano por clique, nível e custos de upgrade.
# Não persiste dados em disco: o SaveSystem é responsável por salvar/carregar.
# Este autoload apenas gerencia o estado em memória e emite sinais de mudança.
# ==============================================================================

# --- Sinais públicos ---

signal ouro_alterado(novo_valor: int)
signal nivel_alterado(novo_nivel: int)
signal ouro_por_segundo_alterado(novo_valor: float)
signal dano_clique_alterado(novo_valor: int)

# --- Estado interno da economia (acesso somente-leitura via getters) ---

var ouro: int = 0
var nivel: int = 1
var ouro_por_segundo: float = 1.0
var dano_clique: int = 1

# Custos base de upgrade (crescem exponencialmente com o nível)
var custo_ops_base: int = 10
var custo_dano_base: int = 15

# Níveis comprados de cada upgrade
var nivel_ops: int = 0
var nivel_dano: int = 0

func _ready() -> void:
	# EconomyManager não carrega o save sozinho. O estado inicial é injetado
	# por Main.gd via carregar_do_salve() após o SaveSystem estar carregado.
	pass

# -----------------------------------------------------------------------------
# Getters (acesso somente-leitura ao estado)
# -----------------------------------------------------------------------------

func obter_ouro() -> int:
	return ouro

func obter_nivel() -> int:
	return nivel

func obter_ouro_por_segundo() -> float:
	return ouro_por_segundo

func obter_dano_clique() -> int:
	return dano_clique

func obter_custo_ops_base() -> int:
	return custo_ops_base

func obter_custo_dano_base() -> int:
	return custo_dano_base

func obter_nivel_ops() -> int:
	return nivel_ops

func obter_nivel_dano() -> int:
	return nivel_dano

# -----------------------------------------------------------------------------
# Inicialização a partir do save
# -----------------------------------------------------------------------------

### Carrega o estado salvo no EconomyManager.
### Chamado por Main.gd após SaveSystem.carregar().
func carregar_do_salve(
	ouro_salvo: int,
	nivel_salvo: int,
	ouro_por_segundo_salvo: float,
	dano_clique_salvo: int,
	nivel_ops_salvo: int,
	nivel_dano_salvo: int
) -> void:
	ouro = ouro_salvo
	nivel = nivel_salvo
	ouro_por_segundo = ouro_por_segundo_salvo
	dano_clique = dano_clique_salvo
	nivel_ops = nivel_ops_salvo
	nivel_dano = nivel_dano_salvo

# -----------------------------------------------------------------------------
# Métodos de economia
# -----------------------------------------------------------------------------

### Adiciona ouro ao saldo e emite o sinal ouro_alterado.
### Recalcula o nível (sobe um nível a cada 100 de ouro acumulado).
func ganhar_ouro(valor: int) -> void:
	if valor < 0:
		return
	ouro += valor
	ouro_alterado.emit(ouro)

	# Recalcula nível (a cada 100 de ouro, sobe um nível)
	var novo_nivel: int = 1 + (ouro // 100)
	if novo_nivel != nivel:
		nivel = novo_nivel
		nivel_alterado.emit(nivel)

### Tenta gastar ouro.
### Retorna true se conseguiu descontar, false se o saldo for insuficiente.
func gastar_ouro(valor: int) -> bool:
	if valor < 0:
		return false
	if ouro < valor:
		return false
	ouro -= valor
	ouro_alterado.emit(ouro)
	return true

### Compra um nível de ouro por segundo (custo crescente, desconta ouro).
func comprar_upgrade_ops() -> void:
	var custo: int = int(custo_ops_base * pow(1.5, nivel_ops))
	if not gastar_ouro(custo):
		return
	nivel_ops += 1
	ouro_por_segundo += 1.0
	ouro_por_segundo_alterado.emit(ouro_por_segundo)

### Compra um nível de dano por clique (custo crescente, desconta ouro).
func comprar_upgrade_dano() -> void:
	var custo: int = int(custo_dano_base * pow(1.5, nivel_dano))
	if not gastar_ouro(custo):
		return
	nivel_dano += 1
	dano_clique += 1
	dano_clique_alterado.emit(dano_clique)

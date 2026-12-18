extends Node

# ==============================================================================
# EconomyManager — fonte única de verdade para a economia do jogo.
#
# Gerencia ouro, ouro por segundo, dano por clique, dano do auto-ataque, nível
# e custos de upgrade. Não persiste dados em disco: o SaveSystem é responsável
# por salvar/carregar. Este autoload apenas gerencia o estado em memória e
# emite sinais de mudança.
#
# NÃO declara `class_name`: o nome global já vem do autoload registrado em
# project.godot. Declarar os dois cria colisão de identificador e faz o
# compilador resolver `EconomyManager.metodo()` como chamada estática da classe
# (erro: "Cannot call non-static function ... on the class ... directly").
#
# TODAS as curvas e custos vêm de `data/balance_curves.gd` (brief §9.5): este
# arquivo não guarda nenhum número mágico de balanceamento.
#
# Efeitos dos upgrades são MULTIPLICATIVOS (base * fator^nivel). A versão
# anterior somava +1 enquanto o custo crescia geometricamente — o retorno do
# upgrade caía a cada compra e o jogo virava uma parede (brief §4.6).
# ==============================================================================

# --- Sinais públicos ---

signal ouro_alterado(novo_valor: int)
signal nivel_alterado(novo_nivel: int)
signal ouro_por_segundo_alterado(novo_valor: float)
signal dano_clique_alterado(novo_valor: float)
signal dano_auto_alterado(novo_valor: float)

# Emitido quando o saldo CRESCE por ganho de ouro (e não por gasto).
#
# É o funil observável de todo ouro que entra no jogo: recompensa de inimigo,
# ouro por segundo, prêmios de missão e de conquista. Os painéis de missões e
# conquistas escutam este sinal para contar o progresso do eixo "ouro".
signal ouro_ganho(valor: int)

# --- Estado interno da economia (acesso somente-leitura via getters) ---

var ouro: int = 0
var nivel: int = 1
var ouro_por_segundo: float = BalanceCurves.OPS_BASE
var dano_clique: float = BalanceCurves.DANO_BASE
var dano_auto: float = BalanceCurves.AUTO_BASE

# Níveis comprados de cada upgrade
var nivel_ops: int = 0
var nivel_dano: int = 0
var nivel_auto: int = 0

# --- Modificadores de punição do sistema adaptativo ---
# O AdaptationManager/EneyVariant injeta aqui os multiplicadores vigentes.
# O piso PISO_EFICIENCIA_PUNICAO garante que punir NUNCA zera a produção.
var multiplicador_dano_clique: float = 1.0
var multiplicador_dano_auto: float = 1.0
var multiplicador_cura: float = 1.0
var imune_veneno: bool = false

# --- Multiplicador permanente (Almas do prestígio) ---
#
# As Almas são a progressão permanente do jogo: elas multiplicam TODO o ouro
# ganho pelo jogador (brief §3.10). O valor é DERIVADO das Almas totais por
# `Prestige.multiplicador_permanente()` e não é salvo: o save guarda as Almas,
# o multiplicador é recalculado no boot.
var multiplicador_permanente: float = 1.0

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

func obter_dano_clique() -> float:
	return dano_clique

func obter_dano_auto() -> float:
	return dano_auto

func obter_nivel_ops() -> int:
	return nivel_ops

func obter_nivel_dano() -> int:
	return nivel_dano

func obter_nivel_auto() -> int:
	return nivel_auto

# -----------------------------------------------------------------------------
# Custos (delegados às curvas — fonte única de verdade)
# -----------------------------------------------------------------------------

func obter_custo_ops() -> int:
	return BalanceCurves.custo_ops(nivel_ops)

func obter_custo_dano() -> int:
	return BalanceCurves.custo_dano(nivel_dano)

func obter_custo_auto() -> int:
	return BalanceCurves.custo_auto(nivel_auto)

# -----------------------------------------------------------------------------
# Inicialização a partir do save
# -----------------------------------------------------------------------------

### Carrega o estado salvo no EconomyManager.
### Chamado por Main.gd após SaveSystem.carregar().
### `nivel_auto_salvo` tem default 0 para que saves antigos (schema v1) funcionem.
func carregar_do_salve(
	ouro_salvo: int,
	nivel_salvo: int,
	ouro_por_segundo_salvo: float,
	dano_clique_salvo: float,
	nivel_ops_salvo: int,
	nivel_dano_salvo: int,
	nivel_auto_salvo: int = 0
) -> void:
	# Teto e piso vêm de BalanceCurves — os MESMOS números usados pelo
	# SaveSystem na validação de sanidade (MED-04). Assim o jogo nunca produz
	# um valor que o próprio save rejeitaria.
	ouro = mini(ouro_salvo, BalanceCurves.OURO_MAXIMO)
	nivel = clampi(nivel_salvo, 1, BalanceCurves.NIVEL_MAXIMO)
	ouro_por_segundo = ouro_por_segundo_salvo
	dano_clique = dano_clique_salvo
	nivel_ops = nivel_ops_salvo
	nivel_dano = nivel_dano_salvo
	nivel_auto = nivel_auto_salvo
	# O auto-ataque não existia no schema v1; deriva o valor do nível salvo.
	dano_auto = BalanceCurves.dano_auto(nivel_auto)

# -----------------------------------------------------------------------------
# Métodos de economia
# -----------------------------------------------------------------------------

### Adiciona ouro ao saldo e emite o sinal ouro_alterado.
### Recalcula o nível (sobe um nível a cada 100 de ouro acumulado).
###
### O saldo tem TETO (LOW-03): BalanceCurves.OURO_MAXIMO é o mesmo limite
### aplicado pelo SaveSystem ao ler o save. Sem teto em memória, o jogo poderia
### produzir um valor que o próprio save rejeitaria na carga seguinte, e o
### jogador veria o progresso ser truncado sem aviso.
func ganhar_ouro(valor: int) -> void:
	if valor <= 0:
		return
	# O multiplicador permanente das Almas entra AQUI, no funil único de todo
	# ouro: recompensa de inimigo, ouro por segundo, prêmio de missão e prêmio
	# de conquista passam todos por este ponto. Aplicar o bônus em cada
	# chamada em vez disso espalharia a regra por todo o jogo.
	var efetivo: int = int(floor(float(valor) * multiplicador_permanente))
	if efetivo <= 0:
		return
	ouro = mini(ouro + efetivo, BalanceCurves.OURO_MAXIMO)
	ouro_alterado.emit(ouro)
	ouro_ganho.emit(efetivo)
	_recalcular_nivel()

# Recalcula o nível do jogador a partir do ouro.
#
# O nível é MONOTÔNICO: nunca desce. O brief (§4.6) define o nível como
# "1 + ouro_total // 100" — ou seja, sobre o ouro TOTAL acumulado, não sobre o
# saldo atual. Gastar ouro em upgrades reduz o saldo, mas não pode fazer o
# jogador PERDER nível. O total acumulado é aproximado pelo "maior nível já
# alcançado", que coincide com a fórmula enquanto o jogador não gastar mais do
# que o limiar do nível.
func _recalcular_nivel() -> void:
	var novo_nivel: int = clampi(BalanceCurves.nivel_por_ouro(ouro), 1, BalanceCurves.NIVEL_MAXIMO)
	if novo_nivel > nivel:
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
	_recalcular_nivel()
	return true

### Compra um nível de ouro por segundo (custo crescente, desconta ouro).
func comprar_upgrade_ops() -> void:
	var custo: int = obter_custo_ops()
	if not gastar_ouro(custo):
		return
	nivel_ops += 1
	ouro_por_segundo = BalanceCurves.ouro_por_segundo(nivel_ops)
	ouro_por_segundo_alterado.emit(ouro_por_segundo)

### Compra um nível de dano por clique (custo crescente, desconta ouro).
func comprar_upgrade_dano() -> void:
	var custo: int = obter_custo_dano()
	if not gastar_ouro(custo):
		return
	nivel_dano += 1
	dano_clique = BalanceCurves.dano_clique(nivel_dano)
	dano_clique_alterado.emit(dano_clique)

### Compra um nível de auto-ataque (custo crescente, desconta ouro).
func comprar_upgrade_auto() -> void:
	var custo: int = obter_custo_auto()
	if not gastar_ouro(custo):
		return
	nivel_auto += 1
	dano_auto = BalanceCurves.dano_auto(nivel_auto)
	dano_auto_alterado.emit(dano_auto)

# -----------------------------------------------------------------------------
# Modificadores de punição (sistema adaptativo)
# -----------------------------------------------------------------------------

### Aplica os multiplicadores de punição vigentes.
### O piso PISO_EFICIENCIA_PUNICAO é garantido aqui: punir escala, nunca tranca.
func definir_modificadores_punicao(
	mult_dano_clique: float,
	mult_dano_auto: float,
	mult_cura: float,
	imune_veneno: bool
) -> void:
	multiplicador_dano_clique = maxf(mult_dano_clique, BalanceCurves.PISO_EFICIENCIA_PUNICAO)
	multiplicador_dano_auto = maxf(mult_dano_auto, BalanceCurves.PISO_EFICIENCIA_PUNICAO)
	multiplicador_cura = maxf(mult_cura, BalanceCurves.PISO_EFICIENCIA_PUNICAO)
	self.imune_veneno = imune_veneno

### Remove qualquer punição vigente (volta ao estado neutro).
func limpar_modificadores_punicao() -> void:
	multiplicador_dano_clique = 1.0
	multiplicador_dano_auto = 1.0
	multiplicador_cura = 1.0
	imune_veneno = false

### Dano por clique efetivo, já com a punição vigente aplicada.
func obter_dano_clique_efetivo() -> float:
	return dano_clique * multiplicador_dano_clique

### Dano por segundo do auto-ataque efetivo, já com a punição vigente aplicada.
func obter_dano_auto_efetivo() -> float:
	return dano_auto * multiplicador_dano_auto

# -----------------------------------------------------------------------------
# Progressão permanente (Almas do prestígio)
# -----------------------------------------------------------------------------

### Define o multiplicador permanente das Almas.
### O valor vem de `Prestige.multiplicador_permanente(almas_totais)`.
func definir_multiplicador_permanente(multiplicador: float) -> void:
	multiplicador_permanente = maxf(multiplicador, 1.0)


func obter_multiplicador_permanente() -> float:
	return multiplicador_permanente


### Ouro por segundo EFETIVO, já com as Almas aplicadas.
### É o valor mostrado na HUD; `obter_ouro_por_segundo()` continua sendo a
### curva BASE (a que o save persiste), para o multiplicador não ser aplicado
### duas vezes.
func obter_ouro_por_segundo_efetivo() -> float:
	return ouro_por_segundo * multiplicador_permanente

# -----------------------------------------------------------------------------
# Reset da corrida (prestígio)
# -----------------------------------------------------------------------------

### Aplica um estado de corrida completo ao EconomyManager.
###
### Usado pelo prestígio: quem decide os VALORES do reset é o `Prestige`
### (fonte única de verdade); aqui eles só viram estado vivo, com os sinais
### emitidos para a HUD refletir a troca na hora.
func restaurar_corrida(estado: Dictionary) -> void:
	ouro = int(estado.get("ouro", 0))
	nivel = clampi(int(estado.get("nivel", 1)), 1, BalanceCurves.NIVEL_MAXIMO)
	ouro_por_segundo = float(estado.get("ouro_por_segundo", BalanceCurves.OPS_BASE))
	dano_clique = float(estado.get("dano_clique", BalanceCurves.DANO_BASE))
	dano_auto = float(estado.get("dano_auto", BalanceCurves.AUTO_BASE))
	nivel_ops = int(estado.get("nivel_ops", 0))
	nivel_dano = int(estado.get("nivel_dano", 0))
	nivel_auto = int(estado.get("nivel_auto", 0))
	ouro_alterado.emit(ouro)
	nivel_alterado.emit(nivel)
	ouro_por_segundo_alterado.emit(ouro_por_segundo)
	dano_clique_alterado.emit(dano_clique)
	dano_auto_alterado.emit(dano_auto)

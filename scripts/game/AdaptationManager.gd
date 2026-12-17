extends Node

# ==============================================================================
# AdaptationManager — o sistema adaptativo do chefe (brief §4.1 a §4.4).
#
# Este script e um AUTOLOAD (registrado em project.godot como `AdaptationManager`).
# Por isso NAO declara `class_name`: o identificador global ja vem do autoload e
# declarar os dois colide (o compilador resolve como chamada estatica da classe).
#
# -----------------------------------------------------------------------------
# COMO O INIMIGO LE O JOGADOR (brief §4.1)
# -----------------------------------------------------------------------------
# A leitura e alimentada pela PROPORCAO do esforco na janela de observacao, e
# nunca pelo valor absoluto: um jogador com 10x mais recursos nao satura a
# leitura trivialmente. Cada eixo recebe amostras com timestamp; o que sai da
# janela deslizante (JANELA_OBSERVACAO_S) e descartado. A leitura tambem perde
# FORCA com o tempo sem atividade (TAXA_DECAIMENTO_LEITURA) — e essa queda que
# transforma "diversificar" na contra-jogada do jogador.
#
# -----------------------------------------------------------------------------
# OLHO DE ADAPTACAO (brief §4.2)
# -----------------------------------------------------------------------------
# Medidor 0-100%. Sobe (TAXA_SUBIDA_OLHO) enquanto o chefe le um estilo
# consistente e saturado; desce (TAXA_DESCIDA_OLHO) quando o jogador alterna ou
# diversifica. Cruzar LIMIAR_TELEGRAFIA dispara o telegrafo; cruzar
# LIMIAR_PUNICAO aplica a punicao.
#
# O chefe so COMECA a ler depois de observar o jogador por uma janela completa
# (JANELA_OBSERVACAO_S de atividade continua no eixo): uma rajada de poucos
# segundos nao e um estilo. Depois que a leitura comecou, o Olho acompanha o
# estilo em tempo real.
#
# -----------------------------------------------------------------------------
# MAQUINA DE ESTADOS (brief §4.3)
# -----------------------------------------------------------------------------
#   OBSERVA -> LE -> TELEGRAFA -> ADAPTA -> PUNE -> RETARGET -> OBSERVA
# A JANELA_REACAO_S entre TELEGRAFA e ADAPTA e a janela em que o jogador pode
# corrigir o estilo: se o Olho cair abaixo de LIMIAR_TELEGRAFIA nesse intervalo,
# o telegrafo e cancelado. O mesmo vale dentro de ADAPTA (queda do Olho) e,
# como rede de seguranca, o TIMEOUT_ADAPTA_S devolve o chefe a OBSERVA — o
# estado ADAPTA nunca e um beco sem saida. COOLDOWN_TROCA_EIXO_S trava trocas
# de eixo E segura o telegrafo seguinte: tanto uma troca de eixo quanto uma
# punicao abrem o cooldown (o jogador precisa de uma janela para reagir).
#
# -----------------------------------------------------------------------------
# PUNICOES (brief §4.4)
# -----------------------------------------------------------------------------
# No maximo MAX_EIXOS_PUNIDOS (1) eixo punido por vez, via EnemyVariant. A
# punicao ESCALA, nao tranca: todo multiplicador respeita PISO_EFICIENCIA_PUNICAO
# e o auto-ataque nunca e afetado pela Quebra-Cadência.
#
# O TELEGRAFO TRAVA O EIXO PUNIDO: quando o telegrafo comeca, o eixo lido e
# guardado em `_eixo_telegrafado` e a punicao incide sobre ELE — mesmo que o
# alvo atual do chefe migre no meio do caminho (o jogador trocou de estilo
# depois de ver o telegrafo). A punicao nunca migra para outro eixo: se o eixo
# anunciado morre, ela DEcai (grau menor) e expira depois de TTL_PUNICAO_S.
#
# -----------------------------------------------------------------------------
# API PUBLICA
# -----------------------------------------------------------------------------
# Telemetria (chame a cada acao do jogador):
#   registrar_dano(valor: float, tipo: String = "clique") -> void
#       tipo "clique" e "auto" alimentam o eixo DPS; "veneno" encaminha para
#       registrar_veneno() (porta unica do eixo de veneno).
#   registrar_cura(valor: float) -> void
#   registrar_veneno(valor: float) -> void
#
# Leitura:
#   nivel_de_leitura(eixo: String) -> float     # 0.0-1.0 ("dps", "cura", "veneno")
#   obter_niveis_leitura() -> Dictionary         # {"dps": f, "cura": f, "veneno": f}
#   obter_olho() -> float                        # 0.0-100.0
#   obter_eixo_atual() -> String                 # eixo que o chefe esta lendo ("" se nenhum)
#
# Eixo e punicao:
#   pode_trocar_eixo() -> bool
#   trocar_eixo(novo_eixo: String) -> bool
#   obter_eixo_punido() -> String
#   obter_variante() -> EnemyVariant
#   obter_multiplicadores_punicao() -> Dictionary
#   obter_forca_punicao() -> float               # 0.0-1.0 (1.0 = punicao cheia)
#   obter_cooldown_restante() -> float
#
# Estado do chefe:
#   obter_estado() -> int                        # valores de enum Estado
#   obter_estado_nome() -> String                # "OBSERVA", "LE", ...
#   em_telegrafo() -> bool
#
# Ciclo de vida e persistencia:
#   resetar_leitura() -> void                    # usado no prestigio
#   avancar_tempo(delta: float) -> void          # passo deterministico de tempo
#   aplicar_estado_salvo(leituras, olho, eixo_alvo, cooldown) -> void
#
# Sinais:
#   leitura_alterada(eixo: String, nivel: float)
#   olho_alterado(novo_valor: float)
#   eixo_alterado(novo_eixo: String)
#   telegrafo_iniciado(eixo: String)
#   punicao_aplicada(eixo: String, variante: EnemyVariant)
#   estado_alterado(estado: int)
#
# Todos os limiares e taxas vem de `data/balance_curves.gd` (brief §9.5): este
# arquivo nao guarda nenhum numero magico de balanceamento.
# ==============================================================================

# --- Estados do chefe adaptativo (brief §4.3) ---

enum Estado { OBSERVA, LE, TELEGRAFA, ADAPTA, PUNE, RETARGET }

# --- Eixos estilisticos ---

const EIXO_DPS: String = "dps"
const EIXO_CURA: String = "cura"
const EIXO_VENENO: String = "veneno"
const EIXOS: Array = [EIXO_DPS, EIXO_CURA, EIXO_VENENO]

# O auto-ataque NAO e um eixo lido nem punido: e o 4o balde de esforco.
# Ele ENTRA no total (e dilui a leitura de todos os eixos) mas fica FORA de
# EIXOS — por isso nunca aparece na HUD e nunca pode ser alvo de punicao.
# E o estilo de fuga garantido do jogador (brief §4.4).
const EIXO_AUTO: String = "auto"
const BALDES: Array = [EIXO_DPS, EIXO_CURA, EIXO_VENENO, EIXO_AUTO]

# Caminho do autoload da economia (para injetar os modificadores de punicao).
const NOME_ECONOMIA: String = "EconomyManager"

# Quantidade de amostras guardadas antes de compactar a lista da janela.
const LIMITE_COMPACTACAO: int = 256

# Guarda tecnica (nao e balanceamento): o decaimento nunca pode ser zero,
# senao o vigor restaurado do save seria uma divisao por zero.
const TAXA_DECAIMENTO_MINIMA: float = 0.001

# Tolerancia de comparacao de tempo (segundos). A janela deslizante poda as
# amostras por tempo e o erro de ponto flutuante nao pode virar "meio segundo a
# menos" na checagem da janela de observacao.
const EPSILON_TEMPO: float = 0.001

# --- Sinais publicos ---

signal leitura_alterada(eixo: String, nivel: float)
signal olho_alterado(novo_valor: float)
signal eixo_alterado(novo_eixo: String)
signal telegrafo_iniciado(eixo: String)
signal punicao_aplicada(eixo: String, variante: EnemyVariant)
signal punicao_removida(eixo: String)
signal estado_alterado(estado: int)

# --- Estado interno ---

# Relogio interno monotono (acumulado por delta). Determinista: permite
# testes, recalculo offline e recomposicao de save.
var _tempo: float = 0.0
# Olho de Adaptacao (0-100).
var _olho: float = 0.0
# Eixo que o chefe esta lendo ("" quando nao ha leitura).
var _eixo_alvo: String = ""
# Ultimo eixo alimentado pelo jogador (detecta alternancia de estilo).
var _eixo_recente: String = ""
# Estado atual da maquina de estados.
var _estado: Estado = Estado.OBSERVA
# Tempo restante de releitura (o chefe precisa reler apos o jogador alternar).
var _tempo_releitura: float = 0.0
# Tempo decorrido no estado de telegrafo.
var _tempo_telegrafa: float = 0.0
# Tempo decorrido no estado ADAPTA (timeout devolve o chefe a OBSERVA).
var _tempo_adapta: float = 0.0
# Eixo ANUNCIADO pelo telegrafo (a promessa do chefe). Travado no momento do
# telegrafo: a punicao incide sobre este eixo, nunca sobre outro.
var _eixo_telegrafado: String = ""
# Cooldown restante de troca de eixo.
var _cooldown: float = 0.0
# Esforco acumulado na janela, por eixo (ponderado por PESO_*).
var _esforco: Dictionary = {}
# Timestamp do ultimo esforco, por eixo (base do decaimento).
var _ultimo_esforco: Dictionary = {}
# Amostras da janela, por eixo: pares [tempo, valor].
var _amostras: Dictionary = {}
# Momento em que a janela de observacao do balde ABRIU (primeira amostra
# depois que as amostras anteriores sairam da janela deslizante). -1.0 = janela
# fechada. E o que separa "o chefe esta lendo um estilo" de "o chefe so viu
# uma rajada": o Olho so comeca a subir depois de uma janela completa
# (MEDIUM-01).
var _inicio_janela: Dictionary = {}
# Indice da primeira amostra valida (evita remover do comeco a cada quadro).
var _inicio: Dictionary = {}
# Ultima leitura emitida, por eixo (evita sinais repetidos).
var _leitura: Dictionary = {}
# Variacao de inimigo vigente (punicao).
var _variante: EnemyVariant = EnemyVariant.neutro()
# Eixo punido no momento.
var _eixo_punido: String = ""
# Grau da punicao vigente (0.0-1.0). Cai enquanto o eixo punido nao tem
# leitura viva (o jogador abandonou o estilo anunciado); 0.0 = expirou.
var _forca_punicao: float = 1.0
# Tempo acumulado sem leitura viva no eixo punido (base do decaimento/TTL).
var _tempo_punicao_sem_leitura: float = 0.0
# Fase do chefe (brief §4.5): 1 = comum (so telegrafa), 2 = elite (telegrafa e
# pune), 3 = chefe final (alterna o eixo punido ao longo da luta).
var _fase_chefe: int = BalanceCurves.FASE_CHEFE_ELITE
# Ultimo eixo efetivamente punido (a fase 3 alterna para um eixo diferente).
var _ultimo_eixo_punido: String = ""

func _init() -> void:
	for balde in BALDES:
		_esforco[balde] = 0.0
		# Sem esforco recente o vigor comeca zerado (nada lido ainda).
		_ultimo_esforco[balde] = -BalanceCurves.JANELA_OBSERVACAO_S
		_amostras[balde] = []
		_inicio[balde] = 0
		_inicio_janela[balde] = -1.0
	for eixo in EIXOS:
		_leitura[eixo] = 0.0

# -----------------------------------------------------------------------------
# Telemetria — entrada do sistema (brief §4.1)
# -----------------------------------------------------------------------------

### Registra dano bruto. `tipo` "clique" alimenta o eixo DPS; "auto" alimenta
### o balde de auto-ataque (fora dos tres eixos: dilui a leitura sem virar
### alvo de punicao); "veneno" encaminha para `registrar_veneno()` — a porta
### unica do eixo de veneno (as duas chamadas alimentam o mesmo eixo).
func registrar_dano(valor: float, tipo: String = "clique") -> void:
	if valor <= 0.0:
		return
	if tipo == EIXO_VENENO:
		registrar_veneno(valor)
		return
	if tipo == EIXO_AUTO:
		_registrar_esforco(EIXO_AUTO, valor, false)
		return
	_registrar_esforco(EIXO_DPS, valor)

### Registra cura aplicada.
func registrar_cura(valor: float) -> void:
	_registrar_esforco(EIXO_CURA, valor)

### Registra acumulo/dano de veneno (porta unica do eixo de veneno).
func registrar_veneno(valor: float) -> void:
	_registrar_esforco(EIXO_VENENO, valor)

### Registra esforco ponderado no balde e atualiza a janela de observacao.
### `conta_estilo` = false para o balde "auto": o auto-ataque roda a cada
### quadro e nao pode contar como troca de estilo (senao o chefe nunca
### terminaria de reler o jogador).
func _registrar_esforco(eixo: String, valor: float, conta_estilo: bool = true) -> void:
	if valor <= 0.0:
		return
	var peso: float = _peso_de(eixo)
	var amostras: Array = _amostras[eixo]
	amostras.append(_tempo)
	amostras.append(valor * peso)
	_esforco[eixo] = float(_esforco[eixo]) + valor * peso
	_ultimo_esforco[eixo] = _tempo
	# A janela de observacao do balde abre com a primeira amostra depois que as
	# amostras anteriores sairam da janela deslizante (MEDIUM-01).
	if float(_inicio_janela.get(eixo, -1.0)) < 0.0:
		_inicio_janela[eixo] = _tempo
	if not conta_estilo:
		return
	# O jogador trocou de estilo: o chefe perde o fio da leitura e precisa reler.
	if _eixo_recente != "" and _eixo_recente != eixo:
		_tempo_releitura = BalanceCurves.JANELA_REACAO_S
	_eixo_recente = eixo

# -----------------------------------------------------------------------------
# Leitura — consulta (brief §4.1)
# -----------------------------------------------------------------------------

### Nivel de leitura do eixo (0.0-1.0). Eixo desconhecido devolve 0.0.
###
### Normalizacao: a leitura e a PROPORCAO do esforco do eixo sobre o total VIVO
### (a soma do esforco dos eixos que ainda tem leitura), vezes o vigor do eixo.
### Eixos sem vigor (vigor 0) ficam FORA do denominador: um eixo morto nao
### dilui a leitura do eixo vivo — sem isso, quem trocava 100% DPS por 100%
### cura ficava com leitura ~0,2 e o chefe nunca passava a ler o estilo novo.
### O decaimento continua valendo: um eixo vivo sozinho tem leitura = vigor.
func nivel_de_leitura(eixo: String) -> float:
	if not _eixo_valido(eixo):
		return 0.0
	var total_vivo: float = _total_esforco_vivo()
	if total_vivo <= 0.0:
		return 0.0
	return clampf((float(_esforco[eixo]) / total_vivo) * _vigor_de(eixo), 0.0, 1.0)

### Soma do esforco dos eixos que ainda tem leitura viva (vigor > 0).
func _total_esforco_vivo() -> float:
	var total: float = 0.0
	for balde in BALDES:
		if _vigor_de(balde) > 0.0:
			total += float(_esforco[balde])
	return total

### Os tres niveis de leitura de uma vez (para a HUD e para o save).
func obter_niveis_leitura() -> Dictionary:
	return {
		EIXO_DPS: nivel_de_leitura(EIXO_DPS),
		EIXO_CURA: nivel_de_leitura(EIXO_CURA),
		EIXO_VENENO: nivel_de_leitura(EIXO_VENENO),
	}

### Vigor do eixo: cai linearmente desde o ultimo esforco (decaimento).
func _vigor_de(eixo: String) -> float:
	var ocioso: float = _tempo - float(_ultimo_esforco[eixo])
	return clampf(1.0 - BalanceCurves.TAXA_DECAIMENTO_LEITURA * ocioso, 0.0, 1.0)

### Peso de balanceamento do eixo.
func _peso_de(eixo: String) -> float:
	match eixo:
		EIXO_DPS:
			return BalanceCurves.PESO_DPS
		EIXO_CURA:
			return BalanceCurves.PESO_CURA
		EIXO_VENENO:
			return BalanceCurves.PESO_VENENO
		EIXO_AUTO:
			return BalanceCurves.PESO_AUTO
	return 1.0

### True se o eixo e um dos tres estilos conhecidos.
func _eixo_valido(eixo: String) -> bool:
	return EIXOS.has(eixo)

# -----------------------------------------------------------------------------
# Troca de eixo (brief §4.3)
# -----------------------------------------------------------------------------

### True se o chefe pode mudar o eixo alvo agora.
### Bloqueia durante o cooldown, antes do limiar de telegrafo e quando o jogador
### nao tem nenhum estilo viavel (regra "nunca travar o jogador").
func pode_trocar_eixo() -> bool:
	if _cooldown > 0.0:
		return false
	if _olho < BalanceCurves.LIMIAR_TELEGRAFIA:
		return false
	return not _estilos_viaveis().is_empty()

### Troca o eixo alvo do chefe. Reinicia o cooldown e o Olho (o chefe precisa
### reler o novo estilo). Devolve false se a troca for bloqueada.
###
### Regras:
###   - o novo eixo precisa ter LEITURA VIVA (acima de SATURACAO_MINIMA): mirar
###     um eixo que o jogador nunca usa derrubaria a punicao de graca;
###   - trocar para o eixo que o chefe ja le nao faz nada (devolve false, sem
###     zerar o Olho e sem cancelar o telegrafo em curso);
###   - a punicao vigente so e levantada quando o novo alvo e uma leitura viva.
func trocar_eixo(novo_eixo: String) -> bool:
	if not _eixo_valido(novo_eixo):
		return false
	if novo_eixo == _eixo_alvo:
		return false
	# A viabilidade do novo eixo e uma propriedade do pedido: ela e checada
	# antes do cooldown para que o motivo da recusa seja sempre o mesmo.
	if not _eixo_vivo(novo_eixo):
		return false
	if not pode_trocar_eixo():
		return false
	# O chefe nunca pode mirar o unico estilo viavel do jogador.
	var viaveis: Array = _estilos_viaveis()
	if viaveis.size() == 1 and viaveis[0] == novo_eixo:
		return false
	_definir_eixo_alvo(novo_eixo)
	# O novo alvo e uma leitura viva: a punicao anterior (que incidia sobre o
	# eixo abandonado) e levantada.
	_limpar_punicao()
	_cooldown = BalanceCurves.COOLDOWN_TROCA_EIXO_S
	_tempo_releitura = BalanceCurves.JANELA_REACAO_S
	_tempo_telegrafa = 0.0
	_tempo_adapta = 0.0
	# A promessa do telegrafo foi revogada: o novo eixo ainda vai ser
	# anunciado antes de ser punido.
	_eixo_telegrafado = ""
	_definir_olho(0.0)
	return true

### True se o eixo tem leitura viva (o jogador realmente usa esse estilo).
func _eixo_vivo(eixo: String) -> bool:
	if not _eixo_valido(eixo):
		return false
	return nivel_de_leitura(eixo) >= BalanceCurves.SATURACAO_MINIMA

### Eixos que o jogador usa de fato (saturados) e, em falta deles, os eixos
### com algum esforco registrado na janela.
func _estilos_viaveis() -> Array:
	var viaveis: Array = []
	for eixo in EIXOS:
		if nivel_de_leitura(eixo) >= BalanceCurves.SATURACAO_MINIMA:
			viaveis.append(eixo)
	if viaveis.is_empty():
		for eixo in EIXOS:
			if float(_esforco[eixo]) > 0.0:
				viaveis.append(eixo)
	return viaveis

# -----------------------------------------------------------------------------
# Consultas para a HUD e para o save
# -----------------------------------------------------------------------------

### Olho de Adaptacao (0.0-100.0).
func obter_olho() -> float:
	return _olho

### Eixo que o chefe esta lendo ("" quando nao ha leitura).
func obter_eixo_atual() -> String:
	return _eixo_alvo

### Eixo punido no momento ("" quando nao ha punicao).
func obter_eixo_punido() -> String:
	return _eixo_punido

### Estado da maquina de estados (valores de `enum Estado`).
func obter_estado() -> int:
	return int(_estado)

### Nome do estado atual ("OBSERVA", "LE", "TELEGRAFA", "ADAPTA", "PUNE",
### "RETARGET") — pronto para texto de interface.
func obter_estado_nome() -> String:
	match _estado:
		Estado.OBSERVA:
			return "OBSERVA"
		Estado.LE:
			return "LE"
		Estado.TELEGRAFA:
			return "TELEGRAFA"
		Estado.ADAPTA:
			return "ADAPTA"
		Estado.PUNE:
			return "PUNE"
		Estado.RETARGET:
			return "RETARGET"
	return "OBSERVA"

### True enquanto o chefe anuncia a punicao.
func em_telegrafo() -> bool:
	return _estado == Estado.TELEGRAFA

### Variacao de inimigo vigente (a punicao aplicada).
func obter_variante() -> EnemyVariant:
	return _variante

### Modificadores de punicao vigentes, no formato do EconomyManager.
func obter_multiplicadores_punicao() -> Dictionary:
	var dados: Dictionary = _variante.obter_modificadores()
	dados["eixo_punido"] = _eixo_punido
	return dados

### Grau da punicao vigente (0.0-1.0). 1.0 = punicao cheia; cai enquanto o
### eixo punido nao tem leitura viva (a punicao decai no eixo anunciado, sem
### migrar para outro eixo). Devolve 0.0 quando nao ha punicao vigente.
func obter_forca_punicao() -> float:
	if _eixo_punido == "":
		return 0.0
	return _forca_punicao

### Cooldown restante de troca de eixo (segundos).
func obter_cooldown_restante() -> float:
	return _cooldown

### Define a fase do chefe (brief §4.5): 1 = comum (SO telegrafa), 2 = elite
### (telegrafa e pune), 3 = chefe final (alterna o eixo punido ao longo da
### luta). Valores fora da faixa sao fixados no limite mais proximo.
func definir_fase_chefe(fase: int) -> void:
	_fase_chefe = clampi(fase, BalanceCurves.FASE_CHEFE_COMUM, BalanceCurves.FASE_CHEFE_FINAL)

### Fase atual do chefe.
func obter_fase_chefe() -> int:
	return _fase_chefe

### True quando a fase atual autoriza punir (fases 2 e 3).
### A fase 1 (chefe comum) SO telegrafa: avisa e nao pune, para o jogador
### aprender a ler o aviso antes de sofrer a contra-medida (brief §4.5).
func _fase_permite_punicao() -> bool:
	return _fase_chefe >= BalanceCurves.FASE_CHEFE_ELITE

### Fase 1: o aviso foi dado, mas o chefe nao pune. O Olho volta a zero e o
### ciclo recomeca — o jogador aprende o telegrafo sem sair penalizado.
func _adiar_punicao() -> void:
	_tempo_telegrafa = 0.0
	_tempo_adapta = 0.0
	_eixo_telegrafado = ""
	_definir_olho(0.0)
	_tempo_releitura = BalanceCurves.JANELA_REACAO_S
	_definir_estado(Estado.LE)

# -----------------------------------------------------------------------------
# Ciclo de vida (prestigio / save)
# -----------------------------------------------------------------------------

### Zera os tres medidores, o Olho, o eixo alvo, a punicao e o cooldown.
### Usado no prestigio: "a leitura reinicia a cada prestigio" (brief §9.4).
func resetar_leitura() -> void:
	for balde in BALDES:
		_amostras[balde] = []
		_inicio[balde] = 0
		_esforco[balde] = 0.0
		_ultimo_esforco[balde] = _tempo - BalanceCurves.JANELA_OBSERVACAO_S
		_inicio_janela[balde] = -1.0
	for eixo in EIXOS:
		_leitura[eixo] = 0.0
	_olho = 0.0
	_eixo_alvo = ""
	_eixo_recente = ""
	_eixo_telegrafado = ""
	_limpar_punicao()
	_cooldown = 0.0
	_tempo_releitura = 0.0
	_tempo_telegrafa = 0.0
	_tempo_adapta = 0.0
	_estado = Estado.OBSERVA
	for eixo in EIXOS:
		leitura_alterada.emit(eixo, 0.0)
	olho_alterado.emit(_olho)
	eixo_alterado.emit(_eixo_alvo)
	estado_alterado.emit(int(_estado))

### Repoe o estado salvo (usado pelo SaveSystem ao carregar o jogo).
###
### CONTRATO DE `leituras`: o dicionario traz NIVEIS (0.0-1.0), no mesmo
### formato de `obter_niveis_leitura()`. O SaveSystem persiste os niveis — nao
### o esforco bruto nem o vigor — entao o nivel precisa ser convertido de volta
### em esforco ponderado antes de virar amostra da janela:
###
###   nivel = (esforco_ponderado / total) * vigor
###   1. esforco_ponderado_x = nivel_x   (preserva a proporcao entre os eixos)
###   2. total = soma dos niveis = S     (as shares ficam nivel_x / S)
###   3. vigor = S                       (nivel_x / S * S = nivel_x)
###
### O vigor e recuperado recuando o timestamp do ultimo esforco em
### (1 - S) / TAXA_DECAIMENTO_LEITURA segundos. Sem essa conversao, o nivel
### salvo voltaria normalizado (nivel / soma) e a leitura distorceria.
###
### PUNICAO REIDRATADA: o SaveSystem persiste o `eixo_alvo` (o eixo que o
### chefe estava lendo) e nao o eixo punido nem o multiplicador. Ao carregar,
### o eixo alvo salvo volta punido com forca cheia — desde que a fase atual
### do chefe permita punir (a fase 1 so telegrafa, brief §4.5).
func aplicar_estado_salvo(
	leituras: Dictionary,
	olho: float,
	eixo_alvo: String,
	cooldown: float
) -> void:
	resetar_leitura()
	_restaurar_leituras_salvas(leituras)
	_definir_olho(olho)
	if _eixo_valido(eixo_alvo):
		_definir_eixo_alvo(eixo_alvo)
	_cooldown = maxf(0.0, cooldown)
	for eixo in EIXOS:
		var nivel: float = nivel_de_leitura(eixo)
		_leitura[eixo] = nivel
		leitura_alterada.emit(eixo, nivel)
	olho_alterado.emit(_olho)
	_reidratar_punicao(eixo_alvo)

### Converte os niveis salvos (0.0-1.0) em esforco ponderado na janela atual.
func _restaurar_leituras_salvas(leituras: Dictionary) -> void:
	var soma: float = 0.0
	for eixo in EIXOS:
		soma += clampf(float(leituras.get(eixo, 0.0)), 0.0, 1.0)
	var vigor_restaurado: float = clampf(soma, 0.0, 1.0)
	var ocioso: float = (1.0 - vigor_restaurado) / maxf(BalanceCurves.TAXA_DECAIMENTO_LEITURA, TAXA_DECAIMENTO_MINIMA)
	for eixo in EIXOS:
		var nivel: float = clampf(float(leituras.get(eixo, 0.0)), 0.0, 1.0)
		if nivel <= 0.0:
			continue
		var amostras: Array = _amostras[eixo]
		amostras.append(_tempo)
		amostras.append(nivel)
		_esforco[eixo] = nivel
		_ultimo_esforco[eixo] = _tempo - ocioso

### Reidrata a punicao salva (Step 10.4 do plano adaptativo): o eixo alvo salvo
### volta punido com forca cheia. A punicao nao e um campo do save — ela e
### derivada do `eixo_alvo`, que o SaveSystem ja persiste.
### Nao reidrata quando a fase atual do chefe nao autoriza punir (fase 1).
func _reidratar_punicao(eixo_alvo: String) -> void:
	if not _fase_permite_punicao():
		return
	if not _eixo_valido(eixo_alvo):
		return
	# HIGH-02: a punicao so volta se o eixo anunciado AINDA tem leitura viva.
	# O jogador pode ter trocado de estilo antes de fechar o jogo: reidratar a
	# punicao num eixo que ele ja abandonou seria uma penalidade de graca — e
	# sem o aviso do telegrafo (que nao existe nesta sessao) o jogador nem
	# teria como reagir.
	if not _eixo_vivo(eixo_alvo):
		return
	_eixo_punido = eixo_alvo
	_ultimo_eixo_punido = eixo_alvo
	_eixo_telegrafado = eixo_alvo
	_forca_punicao = 1.0
	_tempo_punicao_sem_leitura = 0.0
	_variante = EnemyVariant.criar(_eixo_punido, _forca_punicao)
	_aplicar_modificadores_economia(_variante)
	punicao_aplicada.emit(_eixo_punido, _variante)

# -----------------------------------------------------------------------------
# Atualizacao por quadro
# -----------------------------------------------------------------------------

### Hook de frame do motor.
func _process(delta: float) -> void:
	avancar_tempo(delta)

### Avanca a simulacao em `delta` segundos. Ponto de entrada deterministico:
### testes, recalculo offline e carga de save usam este metodo.
func avancar_tempo(delta: float) -> void:
	if delta <= 0.0:
		return
	_tempo += delta
	_cooldown = maxf(0.0, _cooldown - delta)
	_tempo_releitura = maxf(0.0, _tempo_releitura - delta)
	_podar_amostras()
	_atualizar_leituras()
	_atualizar_eixo_alvo()
	_atualizar_olho(delta)
	_atualizar_estado(delta)
	_atualizar_punicao(delta)

### Descarta o esforco que saiu da janela deslizante de observacao.
func _podar_amostras() -> void:
	var limite: float = _tempo - BalanceCurves.JANELA_OBSERVACAO_S
	for balde in BALDES:
		var amostras: Array = _amostras[balde]
		var inicio: int = int(_inicio[balde])
		while inicio + 1 < amostras.size() and float(amostras[inicio]) < limite:
			_esforco[balde] = float(_esforco[balde]) - float(amostras[inicio + 1])
			inicio += 2
		if inicio >= amostras.size():
			# So reatribui o array quando ha conteudo: reatribuir um array
			# vazio a cada quadro alocaria 180 arrays/s a 60 fps.
			if amostras.size() > 0:
				_amostras[balde] = []
			_inicio[balde] = 0
			_esforco[balde] = 0.0
			# A janela fechou: o balde ficou sem atividade dentro da janela
			# deslizante. A proxima amostra abre uma janela nova (MEDIUM-01).
			if float(_inicio_janela.get(balde, -1.0)) >= 0.0:
				_inicio_janela[balde] = -1.0
		else:
			_inicio[balde] = inicio
			if inicio >= LIMITE_COMPACTACAO:
				_amostras[balde] = amostras.slice(inicio)
				_inicio[balde] = 0

### Emite os sinais de leitura quando algum medidor muda.
func _atualizar_leituras() -> void:
	for eixo in EIXOS:
		var nivel: float = nivel_de_leitura(eixo)
		if not is_equal_approx(nivel, float(_leitura[eixo])):
			_leitura[eixo] = nivel
			leitura_alterada.emit(eixo, nivel)

### Mantem o eixo alvo coerente: o chefe solta o eixo que o jogador abandonou e
### mira o novo estilo quando o jogador se estabilizou.
func _atualizar_eixo_alvo() -> void:
	if _eixo_alvo != "" and nivel_de_leitura(_eixo_alvo) < BalanceCurves.SATURACAO_MINIMA:
		if _eixo_dominante() != "":
			_definir_eixo_alvo("")
			_tempo_releitura = maxf(_tempo_releitura, BalanceCurves.JANELA_REACAO_S)
	if _eixo_alvo == "" and _tempo_releitura <= 0.0:
		var dominante: String = _eixo_dominante()
		if dominante != "":
			_definir_eixo_alvo(dominante)

### Eixo saturado com maior leitura ("" quando nenhum satura).
###
### Na fase 3 (chefe final) o chefe ALTERNA o eixo punido ao longo da luta:
### com um segundo estilo saturado, ele prefere mirar um eixo diferente do
### ultimo punido — nunca dois ao mesmo tempo (no maximo 1 eixo punido por
### vez, brief §4.4). Sem um estilo alternativo, repete o mesmo eixo.
func _eixo_dominante() -> String:
	var dominante: String = ""
	var melhor: float = 0.0
	var alternativo: String = ""
	var melhor_alternativo: float = 0.0
	for eixo in EIXOS:
		var nivel: float = nivel_de_leitura(eixo)
		if nivel < BalanceCurves.SATURACAO_MINIMA:
			continue
		if dominante == "" or nivel > melhor:
			dominante = eixo
			melhor = nivel
		if _fase_chefe >= BalanceCurves.FASE_CHEFE_FINAL and eixo != _ultimo_eixo_punido:
			if alternativo == "" or nivel > melhor_alternativo:
				alternativo = eixo
				melhor_alternativo = nivel
	if alternativo != "":
		return alternativo
	return dominante

### Define o eixo alvo e emite o sinal.
### A punicao vigente NAO e levantada aqui: ela esta amarrada ao eixo
### anunciado no telegrafo e decai sozinha (TTL) quando esse eixo morre. A
### punicao so e levantada por `trocar_eixo()` (retarget deliberado para um
### eixo com leitura viva), por uma nova punicao ou por `resetar_leitura()`.
func _definir_eixo_alvo(novo_eixo: String) -> void:
	if novo_eixo == _eixo_alvo:
		return
	_eixo_alvo = novo_eixo
	eixo_alterado.emit(_eixo_alvo)

# -----------------------------------------------------------------------------
# Olho de Adaptacao (brief §4.2)
# -----------------------------------------------------------------------------

### Atualiza o Olho: sobe com estilo consistente e saturado, desce quando o
### jogador alterna ou diversifica.
func _atualizar_olho(delta: float) -> void:
	var ativo: bool = _eixo_alvo != "" and nivel_de_leitura(_eixo_alvo) >= BalanceCurves.SATURACAO_MINIMA
	var novo: float = _olho
	if ativo and _jogador_consistente() and _pode_subir_olho():
		novo = _olho + BalanceCurves.TAXA_SUBIDA_OLHO * delta
	else:
		novo = _olho - BalanceCurves.TAXA_DESCIDA_OLHO * delta
	_definir_olho(novo)

### O Olho pode subir agora?
###
### MEDIUM-01: o chefe so pode COMECAR a ler um estilo depois de observar o
### jogador por uma janela completa (JANELA_OBSERVACAO_S). Sem isso, uma rajada
### de 5-10 s ja produzia um Olho alto e o chefe "conhecia" o jogador antes de
### ter visto um estilo de verdade.
###
### Depois que a leitura comecou, o Olho acompanha o estilo em tempo real: a
### janela ja foi cumprida uma vez e a leitura passa a ser continua (e o
### timeout do estado ADAPTA continua alcancavel — o jogador que alterna
### estilos ainda consegue segurar o Olho na faixa entre os limiares).
func _pode_subir_olho() -> bool:
	if _olho > 0.0:
		return true
	return _janela_cheia(_eixo_alvo)

### True quando o chefe ja observou o eixo por uma janela completa
### (JANELA_OBSERVACAO_S de atividade do eixo dentro da janela deslizante).
###
### A janela do balde abre com a primeira amostra depois que as amostras
### anteriores sairam da janela deslizante e fecha quando o balde fica sem
### atividade. A observacao e medida entre a abertura da janela e a ultima
### amostra do eixo.
func _janela_cheia(eixo: String) -> bool:
	if not _eixo_valido(eixo):
		return false
	var inicio: float = float(_inicio_janela.get(eixo, -1.0))
	if inicio < 0.0:
		return false
	var observado: float = float(_ultimo_esforco[eixo]) - inicio
	return observado >= BalanceCurves.JANELA_OBSERVACAO_S - EPSILON_TEMPO

### True quando nenhum outro eixo esta saturado: o chefe consegue ler um estilo
### so. Dois estilos saturados = jogador diversificando = leitura confusa.
func _jogador_consistente() -> bool:
	for eixo in EIXOS:
		if eixo == _eixo_alvo:
			continue
		if nivel_de_leitura(eixo) >= BalanceCurves.SATURACAO_MINIMA:
			return false
	return true

### Define o Olho (0-100) e emite o sinal.
func _definir_olho(valor: float) -> void:
	var novo: float = clampf(valor, 0.0, 100.0)
	if is_equal_approx(novo, _olho):
		return
	_olho = novo
	olho_alterado.emit(_olho)

# -----------------------------------------------------------------------------
# Maquina de estados do chefe (brief §4.3)
# -----------------------------------------------------------------------------

### Avanca a maquina de estados do chefe.
func _atualizar_estado(delta: float) -> void:
	match _estado:
		Estado.OBSERVA:
			if _eixo_alvo != "":
				_definir_estado(Estado.LE)
		Estado.LE:
			if _olho >= BalanceCurves.LIMIAR_TELEGRAFIA:
				_iniciar_telegrafo()
		Estado.TELEGRAFA:
			_tempo_telegrafa += delta
			if _olho < BalanceCurves.LIMIAR_TELEGRAFIA:
				_cancelar_telegrafo()
			elif _tempo_telegrafa >= BalanceCurves.JANELA_REACAO_S:
				_definir_estado(Estado.ADAPTA)
		Estado.ADAPTA:
			_tempo_adapta += delta
			if _olho < BalanceCurves.LIMIAR_TELEGRAFIA:
				_cancelar_adaptacao()
			elif _olho >= BalanceCurves.LIMIAR_PUNICAO:
				if _fase_permite_punicao():
					_definir_estado(Estado.PUNE)
				else:
					_adiar_punicao()
			elif _tempo_adapta >= BalanceCurves.TIMEOUT_ADAPTA_S:
				_timeout_adaptacao()
		Estado.PUNE:
			_aplicar_punicao()
			_definir_estado(Estado.RETARGET)
		Estado.RETARGET:
			_reavaliar()
			_definir_estado(Estado.OBSERVA)

### Troca de estado e emite o sinal.
func _definir_estado(novo_estado: Estado) -> void:
	if novo_estado == _estado:
		return
	_estado = novo_estado
	estado_alterado.emit(int(_estado))

### O chefe anuncia a punicao: trava o eixo anunciado e abre a janela de reacao
### do jogador. O eixo travado e o UNICO que pode ser punido depois — o
### telegrafo e uma promessa, nao uma intencao que muda de alvo.
###
### MEDIUM-02: o cooldown segura o novo telegrafo. A punicao (ou a troca de
### eixo) abre um cooldown: sem ele o chefe podia anunciar e punir outro eixo
### em seguida, sem dar tempo de o jogador reagir ao contra-ataque.
func _iniciar_telegrafo() -> void:
	if _cooldown > 0.0:
		return
	_tempo_telegrafa = 0.0
	_tempo_adapta = 0.0
	_eixo_telegrafado = _eixo_alvo
	_definir_estado(Estado.TELEGRAFA)
	telegrafo_iniciado.emit(_eixo_telegrafado)

### O jogador corrigiu o estilo dentro da janela de reacao: o telegrafo e
### cancelado e o chefe volta a ler.
func _cancelar_telegrafo() -> void:
	_tempo_telegrafa = 0.0
	_eixo_telegrafado = ""
	_definir_estado(Estado.LE)

### O jogador corrigiu o estilo DEPOIS da janela de reacao: a promessa do
### telegrafo e cancelada e o chefe volta a ler. Sem isso, o estado ADAPTA
### seria um beco sem saida (so o limiar de punicao o tirava de la).
func _cancelar_adaptacao() -> void:
	_tempo_telegrafa = 0.0
	_tempo_adapta = 0.0
	_eixo_telegrafado = ""
	_definir_estado(Estado.LE)

### O chefe esperou demais no estado ADAPTA: volta a OBSERVA sem punir.
func _timeout_adaptacao() -> void:
	_tempo_telegrafa = 0.0
	_tempo_adapta = 0.0
	_eixo_telegrafado = ""
	_definir_olho(0.0)
	_tempo_releitura = BalanceCurves.JANELA_REACAO_S
	_definir_estado(Estado.OBSERVA)

### Aplica a contra-medida do eixo ANUNCIADO (no maximo um eixo punido por
### vez). O eixo foi travado no telegrafo: a punicao nunca migra para outro
### eixo. Se o eixo anunciado morreu, a punicao decai (e nao migra).
###
### MEDIUM-02: a punicao abre um cooldown de troca de eixo. O jogador precisa
### de uma janela para reagir ao contra-ataque antes de o chefe mirar (e
### punir) outro estilo.
func _aplicar_punicao() -> void:
	if not _eixo_valido(_eixo_telegrafado):
		return
	_eixo_punido = _eixo_telegrafado
	_ultimo_eixo_punido = _eixo_punido
	_forca_punicao = 1.0
	_tempo_punicao_sem_leitura = 0.0
	_variante = EnemyVariant.criar(_eixo_punido, _forca_punicao)
	_aplicar_modificadores_economia(_variante)
	_cooldown = BalanceCurves.COOLDOWN_TROCA_EIXO_S
	punicao_aplicada.emit(_eixo_punido, _variante)

### Mantem a punicao viva: enquanto o eixo punido tem leitura viva a punicao
### mantem a forca cheia; sem leitura viva ela decai e, passado o
### TTL_PUNICAO_S, expira (o jogador AFK nao fica preso numa penalidade
### eterna — nem no periodo offline, que nao tem TTL no save).
func _atualizar_punicao(delta: float) -> void:
	if _eixo_punido == "":
		return
	if _eixo_vivo(_eixo_punido):
		_tempo_punicao_sem_leitura = 0.0
		_definir_forca_punicao(1.0)
		return
	_tempo_punicao_sem_leitura += delta
	var razao: float = clampf(_tempo_punicao_sem_leitura / BalanceCurves.TTL_PUNICAO_S, 0.0, 1.0)
	if razao >= 1.0:
		_limpar_punicao()
		return
	_definir_forca_punicao(1.0 - razao)

### Aplica o grau da punicao. O grau e quantizado em PASSOS_DECAIMENTO_PUNICAO
### para nao recriar a EnemyVariant a cada quadro (so muda quando o degrau muda).
func _definir_forca_punicao(forca: float) -> void:
	var degraus: int = maxi(1, BalanceCurves.PASSOS_DECAIMENTO_PUNICAO)
	var passo: float = ceil(clampf(forca, 0.0, 1.0) * degraus) / float(degraus)
	if is_equal_approx(passo, _forca_punicao):
		return
	_forca_punicao = passo
	_variante = EnemyVariant.criar(_eixo_punido, _forca_punicao)
	_aplicar_modificadores_economia(_variante)

### Levanta a punicao vigente (o chefe passou a mirar outro eixo vivo, a
### punicao expirou ou o jogador reiniciou a leitura).
func _limpar_punicao() -> void:
	var eixo_removido: String = _eixo_punido
	_eixo_punido = ""
	_forca_punicao = 1.0
	_tempo_punicao_sem_leitura = 0.0
	_variante = EnemyVariant.neutro()
	_aplicar_modificadores_economia(_variante)
	if eixo_removido != "":
		punicao_removida.emit(eixo_removido)

### O chefe reavalia: gastou a leitura e volta a observar do zero.
func _reavaliar() -> void:
	_definir_olho(0.0)
	_tempo_releitura = BalanceCurves.JANELA_REACAO_S
	_definir_eixo_alvo("")

### Injeta os modificadores da punicao no EconomyManager (quando existe).
### Falha explicita: sem o autoload (ou sem o metodo) o jogador nao sentiria a
### punicao — o aviso deixa o problema visivel em vez de sumir em silencio.
func _aplicar_modificadores_economia(variante: EnemyVariant) -> void:
	var economia: Node = _obter_economia()
	if economia == null:
		push_warning(
			("AdaptationManager: o autoload '%s' nao foi encontrado — os modificadores "
			+ "de punicao NAO foram aplicados no EconomyManager.") % NOME_ECONOMIA
		)
		return
	if not economia.has_method("definir_modificadores_punicao"):
		push_warning(
			("AdaptationManager: '%s' nao possui o metodo definir_modificadores_punicao() "
			+ "— os modificadores de punicao NAO foram aplicados.") % NOME_ECONOMIA
		)
		return
	economia.definir_modificadores_punicao(
		variante.obter_multiplicador_dano_clique(),
		variante.obter_multiplicador_dano_auto(),
		variante.obter_multiplicador_cura(),
		variante.eh_imune_veneno()
	)

### Localiza o autoload da economia pela raiz da arvore principal.
### Nao usa caminho absoluto: o gerenciador pode rodar fora da arvore (testes).
func _obter_economia() -> Node:
	var laco: MainLoop = Engine.get_main_loop()
	if laco == null or not laco is SceneTree:
		return null
	var raiz: Node = (laco as SceneTree).root
	if raiz == null:
		return null
	return raiz.get_node_or_null(NOME_ECONOMIA)

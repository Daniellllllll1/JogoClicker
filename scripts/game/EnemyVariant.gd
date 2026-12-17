class_name EnemyVariant
extends RefCounted

# ==============================================================================
# EnemyVariant — a variacao adaptativa do inimigo (brief §4.4).
#
# Representa QUAL eixo o chefe leu e, como consequencia, quais modificadores
# sao aplicados ao jogador:
#
#   dps    -> Quebra-Cadência    : -PUNICAO_DPS_REDUCAO_CLIQUE no dano por clique.
#                                    O auto-ataque NAO e afetado (a contra-jogada).
#   cura   -> Sanguessuga de Prece: -PUNICAO_CURA_DRENAGEM na cura aplicada.
#   veneno -> Monólito Vítreo    : imunidade a dano continuo (DoT).
#
# REGRA OBRIGATORIA (brief §4.4): punicao ESCALA, nao tranca. Todo multiplicador
# respeita o piso PISO_EFICIENCIA_PUNICAO — a producao do jogador nunca zera.
#
# IMUTABILIDADE: a variante nasce com os valores finais. Os campos sao privados
# e a leitura passa pelos getters — ninguem reescreve o multiplicador depois da
# construcao (senao a punicao poderia trancar a producao do jogador).
#
# Todos os numeros vem de `data/balance_curves.gd` (brief §9.5): este arquivo
# nao guarda nenhum numero magico de balanceamento.
#
# Este script PODE declarar `class_name` (nao e autoload): o identificador
# global e o proprio tipo da variacao.
# ==============================================================================

const EIXO_DPS: String = "dps"
const EIXO_CURA: String = "cura"
const EIXO_VENENO: String = "veneno"

const ROTULO_QUEBRA_CADENCIA: String = "Quebra-Cadência"
const ROTULO_SANGUESSUGA: String = "Sanguessuga de Prece"
const ROTULO_MONOLITO: String = "Monólito Vítreo"
const ROTULO_NEUTRO: String = "Sem Variação"

# Eixo punido por esta variacao ("" quando a variacao e neutra).
var _eixo_punido: String = ""
# Multiplicadores aplicados ao jogador (sempre >= PISO_EFICIENCIA_PUNICAO).
var _multiplicador_dano_clique: float = 1.0
var _multiplicador_dano_auto: float = 1.0
var _multiplicador_cura: float = 1.0
var _imune_veneno: bool = false
# Se o auto-ataque e afetado pela punicao vigente.
var _auto_afetado: bool = false
# Rotulo em portugues para a interface.
var _rotulo: String = ROTULO_NEUTRO

# -----------------------------------------------------------------------------
# Fabricas
# -----------------------------------------------------------------------------

### Cria a variacao que pune o eixo informado.
### `forca` (0.0-1.0) e o GRAU da punicao: 1.0 = punicao cheia, 0.0 = punicao
### sem efeito (usado enquanto a punicao decai). A forca escala a REDUCAO
### aplicada — ela nunca zera a producao (o piso PISO_EFICIENCIA_PUNICAO e
### garantido em `_com_piso`).
### Eixo desconhecido (ou vazio) devolve a variacao neutra.
static func criar(eixo_punido: String, forca: float = 1.0) -> EnemyVariant:
	var variante: EnemyVariant = EnemyVariant.new()
	variante._aplicar_eixo(eixo_punido, clampf(forca, 0.0, 1.0))
	return variante

### Variacao neutra: nenhuma punicao vigente.
static func neutro() -> EnemyVariant:
	return EnemyVariant.new()

# -----------------------------------------------------------------------------
# Consultas
# -----------------------------------------------------------------------------

### Eixo punido por esta variacao ("" se neutra).
func obter_eixo_punido() -> String:
	return _eixo_punido

### Multiplicador do dano por clique.
func obter_multiplicador_dano_clique() -> float:
	return _multiplicador_dano_clique

### Multiplicador do dano do auto-ataque.
func obter_multiplicador_dano_auto() -> float:
	return _multiplicador_dano_auto

### Multiplicador da cura aplicada.
func obter_multiplicador_cura() -> float:
	return _multiplicador_cura

### True se o inimigo e imune a dano continuo (DoT).
func eh_imune_veneno() -> bool:
	return _imune_veneno

### True se a punicao vigente atinge o auto-ataque.
func auto_ataque_afetado() -> bool:
	return _auto_afetado

### Rotulo descritivo da contra-medida (texto de interface, em portugues).
func obter_rotulo() -> String:
	return _rotulo

### Dicionario com os modificadores, no formato aceito pelo EconomyManager.
func obter_modificadores() -> Dictionary:
	return {
		"dano_clique": _multiplicador_dano_clique,
		"dano_auto": _multiplicador_dano_auto,
		"cura": _multiplicador_cura,
		"imune_veneno": _imune_veneno,
	}

# -----------------------------------------------------------------------------
# Internos
# -----------------------------------------------------------------------------

### Monta os modificadores do eixo informado, respeitando o piso de eficiencia.
### `forca` (0.0-1.0) escala a reducao aplicada pela punicao.
func _aplicar_eixo(novo_eixo: String, forca: float) -> void:
	match novo_eixo:
		EIXO_DPS:
			_eixo_punido = EIXO_DPS
			_rotulo = ROTULO_QUEBRA_CADENCIA
			_multiplicador_dano_clique = _com_piso(1.0 - forca * BalanceCurves.PUNICAO_DPS_REDUCAO_CLIQUE)
			_multiplicador_dano_auto = _com_piso(1.0) if BalanceCurves.PUNICAO_DPS_IMUNE_AUTOMATICO else _com_piso(1.0 - forca * BalanceCurves.PUNICAO_DPS_REDUCAO_CLIQUE)
			_auto_afetado = not BalanceCurves.PUNICAO_DPS_IMUNE_AUTOMATICO
			_multiplicador_cura = _com_piso(1.0)
			_imune_veneno = false
		EIXO_CURA:
			_eixo_punido = EIXO_CURA
			_rotulo = ROTULO_SANGUESSUGA
			_multiplicador_dano_clique = _com_piso(1.0)
			_multiplicador_dano_auto = _com_piso(1.0)
			_multiplicador_cura = _com_piso(1.0 - forca * BalanceCurves.PUNICAO_CURA_DRENAGEM)
			_auto_afetado = false
			_imune_veneno = false
		EIXO_VENENO:
			_eixo_punido = EIXO_VENENO
			_rotulo = ROTULO_MONOLITO
			_multiplicador_dano_clique = _com_piso(1.0)
			_multiplicador_dano_auto = _com_piso(1.0)
			_multiplicador_cura = _com_piso(1.0)
			_auto_afetado = false
			# A imunidade a DoT e binaria: ela so vale enquanto a punicao
			# ainda tem forca (a punicao decai e expira no AdaptationManager).
			_imune_veneno = BalanceCurves.PUNICAO_VENENO_IMUNE and forca > 0.0
		_:
			_aplicar_neutro()

func _aplicar_neutro() -> void:
	_eixo_punido = ""
	_rotulo = ROTULO_NEUTRO
	_multiplicador_dano_clique = _com_piso(1.0)
	_multiplicador_dano_auto = _com_piso(1.0)
	_multiplicador_cura = _com_piso(1.0)
	_auto_afetado = false
	_imune_veneno = false

### Garante o piso de eficiencia: punicao escala, nunca tranca a producao.
func _com_piso(valor: float) -> float:
	return maxf(valor, BalanceCurves.PISO_EFICIENCIA_PUNICAO)

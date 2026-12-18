extends Node

# ==============================================================================
# TestePerformance — AC-026: 60 FPS no loop principal.
#
# Executar com: tools/godot/Godot_v4.8-stable_win64_console.exe --headless \
#   --path . res://scenes/TestePerformance.tscn
#
# POR QUE RODA COMO CENA: o teste precisa da cena real (Main + HUD +
# autoloads). Scripts carregados via `-s` compilam antes de os autoloads
# virarem identificadores globais; como cena, o teste usa a mesma configuracao
# do jogo real — e o mesmo cuidado do TesteIntegracaoPrestige: o save e
# redirecionado para um arquivo separado e apagado no final.
#
# O QUE E MEDIDO: o CUSTO DE LOGICA POR QUADRO, nao o FPS de renderizacao.
# Em headless nao ha display: medir "FPS" ali seria falso e inutil. O que
# limita os 60 FPS e o tempo de CPU que o loop consome por quadro — e isso que
# o teste mede.
#
# DUAS MEDICOES (3600 quadros cada):
#   A) QUADROS REAIS do motor: a arvore inteira rodando; o periodo de cada
#      quadro medido no relogio monotonico (custo de logica + custo do motor).
#      O motor headless roda sem vsync, o mais rapido possivel: por isso o
#      teste CALIBRA a escala de tempo para que cada quadro simule o delta de
#      um quadro de 60 FPS. Sem isso o jogo ficaria ocioso durante a medicao e
#      o custo por quadro seria irreal. O delta realmente simulado e
#      conferido pelo proprio jogo (quantos segundos de tempo de jogo
#      passaram) e sai no relatorio.
#   B) QUADROS DO LOOP DO MAIN com delta FIXO de 1/60 s: o custo isolado da
#      logica do Main na cadencia de 60 FPS.
#
# O QUE E VERIFICADO SOBRE ALOCACAO NO CAMINHO QUENTE:
#   - o numero de nos processados pelo motor nao muda durante os 3600 quadros
#     (nenhum no nasce ou morre no caminho quente);
#   - o numero de objetos vivos, medido DEPOIS do aquecimento, nao cresce
#     (nenhuma alocacao de objeto por quadro). A memoria estatica e apenas
#     REPORTADA: ela mede o pico do pool do motor, que nao devolve as paginas
#     quando um objeto e liberado, e por isso nao serve de criterio.
# ==============================================================================


const CAMINHO_TESTE := "user://save_teste_performance.json"
const CAMINHO_MAIN := "res://scenes/Main.tscn"

const QUADROS_MEDIDOS := 3600
const ORCAMENTO_60_FPS_MS := 16.6
const DELTA_60_FPS := 1.0 / 60.0

# Aquecimento antes da medicao: as primeiras frames carregam recursos e criam
# objetos de uso unico (nao e alocacao do caminho quente).
const QUADROS_AQUECIMENTO := 120
# Ajustes da escala de tempo: a cada N quadros o controlador recalcula a
# escala para manter o delta simulado em 1/60 s.
const AJUSTE_CADA_QUADROS := 30
const ESCALA_TEMPO_MAXIMA := 100000.0

# Tolerancia de objetos vivos no regime permanente (o motor cria alguns
# objetos internos por frame; o que nao pode e' crescer sem limite).
const TOLERANCIA_OBJETOS := 8

var testes_passaram: int = 0
var testes_falharam: int = 0

var _main = null
var _save = null


# -----------------------------------------------------------------------------
# Preparacao / limpeza
# -----------------------------------------------------------------------------

func _ready() -> void:
	print("=== INICIANDO TESTE DE PERFORMANCE (AC-026) ===")
	await _executar()
	get_tree().quit(1 if testes_falharam > 0 else 0)

# Instancia a cena Main de verdade, com os autoloads do projeto.
#
# O save do jogador NAO e tocado: o caminho do SaveSystem e redirecionado
# para um arquivo de teste, que e removido no fim.
func _preparar() -> bool:
	var raiz = get_tree().root
	_save = raiz.get_node_or_null("SaveSystem")
	if _save == null:
		print("  [FALHOU] autoloads ausentes na arvore")
		return false

	_save.caminho_save = CAMINHO_TESTE
	_save.resetar()

	var cena = load(CAMINHO_MAIN)
	if cena == null:
		print("  [FALHOU] nao foi possivel carregar scenes/Main.tscn")
		return false

	_main = cena.instantiate()
	add_child(_main)

	if _main.hud == null or _main.combat == null or _main.event_manager == null:
		print("  [FALHOU] HUD, Combat ou EventManager ausentes em Main.tscn")
		return false
	return true

# Remove os arquivos de teste e devolve o caminho original do save.
func _restaurar() -> void:
	for caminho in [CAMINHO_TESTE, CAMINHO_TESTE + ".tmp", CAMINHO_TESTE + ".bak"]:
		if FileAccess.file_exists(caminho):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(caminho))
	if _save != null:
		_save.caminho_save = "user://save.json"


# -----------------------------------------------------------------------------
# Execucao
# -----------------------------------------------------------------------------

func _executar() -> void:
	if not _preparar():
		return

	var nos_antes := _contar_nos_processados()
	var memoria_antes := int(Performance.get_monitor(Performance.MEMORY_STATIC))

	# Aquecimento: carrega recursos e deixa o jogo entrar em regime.
	await _aquecer()
	var objetos_regime := int(Performance.get_monitor(Performance.OBJECT_COUNT))

	var quadro_real := await _medir_quadros_reais()
	var objetos_pos_real := int(Performance.get_monitor(Performance.OBJECT_COUNT))

	var quadro_logica := _medir_quadros_logica()
	var objetos_pos_logica := int(Performance.get_monitor(Performance.OBJECT_COUNT))

	var nos_depois := _contar_nos_processados()
	var memoria_depois := int(Performance.get_monitor(Performance.MEMORY_STATIC))

	_relatorio(quadro_real, quadro_logica, nos_antes, nos_depois,
		objetos_regime, objetos_pos_real, objetos_pos_logica,
		memoria_antes, memoria_depois)

	_restaurar()

	print("\n=== RESULTADO FINAL ===")
	print("Testes passaram: %d" % testes_passaram)
	print("Testes falharam: %d" % testes_falharam)


# -----------------------------------------------------------------------------
# Medicao A: 3600 quadros REAIS do motor, com delta de 60 FPS
# -----------------------------------------------------------------------------

# Aquecimento: roda alguns quadros do motor para carregar os recursos do
# primeiro uso (texturas, sons, shaders) antes de medir.
func _aquecer() -> void:
	for _i in QUADROS_AQUECIMENTO:
		await get_tree().process_frame


func _medir_quadros_reais() -> Dictionary:
	var duracoes := PackedFloat64Array()
	duracoes.resize(QUADROS_MEDIDOS)
	var monitor_processo := PackedFloat64Array()
	monitor_processo.resize(QUADROS_MEDIDOS)

	var escala_original := Engine.time_scale
	var escala: float = 1.0
	Engine.time_scale = escala

	# Contador de segundos de TEMPO DE JOGO: o Main zera o acumulador a cada
	# segundo completo, entao cada queda do acumulador e um segundo de jogo.
	var segundos_de_jogo: int = 0
	var acumulador_anterior: float = _main.tempo_acumulado

	var inicio_total := Time.get_ticks_usec()
	for i in QUADROS_MEDIDOS:
		var inicio := Time.get_ticks_usec()
		await get_tree().process_frame
		duracoes[i] = float(Time.get_ticks_usec() - inicio) / 1000.0
		# Performance.TIME_PROCESS vem em segundos; o relatorio usa milissegundos.
		monitor_processo[i] = float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0

		var acumulador_atual: float = _main.tempo_acumulado
		if acumulador_atual < acumulador_anterior:
			segundos_de_jogo += 1
		acumulador_anterior = acumulador_atual

		# Controlador da escala de tempo: mantem o delta simulado em 1/60 s.
		# O delta simulado e o periodo real do quadro vezes a escala.
		if (i + 1) % AJUSTE_CADA_QUADROS == 0:
			var periodo_medio := _media_entre(duracoes, i - AJUSTE_CADA_QUADROS + 1, i)
			var delta_atual := periodo_medio * escala
			escala = clampf(escala * (DELTA_60_FPS * 1000.0 / maxf(delta_atual, 0.0001)),
				1.0, ESCALA_TEMPO_MAXIMA)
			Engine.time_scale = escala
	var fim_total := Time.get_ticks_usec()

	Engine.time_scale = escala_original

	# Tempo de jogo simulado (medido pelo proprio jogo) convertido em delta
	# medio por quadro.
	var tempo_de_jogo_ms: float = (float(segundos_de_jogo) + float(_main.tempo_acumulado)) * 1000.0

	return {
		"media": _media(duracoes),
		"pior": _pior(duracoes),
		"total_ms": float(fim_total - inicio_total) / 1000.0,
		"delta_medio_ms": tempo_de_jogo_ms / float(QUADROS_MEDIDOS),
		"segundos_de_jogo": segundos_de_jogo,
		"monitor_processo": _media(monitor_processo),
	}


# -----------------------------------------------------------------------------
# Medicao B: 3600 quadros do loop do jogo com delta FIXO de 1/60 s
#
# O teste dirige o `_process` de TODOS os nos que o motor processa por
# quadro (Main, EventManager, AdaptationManager, Veneno, Jogador), na ordem
# da arvore e com o mesmo delta de 60 FPS. Assim o custo por quadro e' o
# custo REAL da logica do jogo, sem o overhead do motor, e o custo de cada no
# sai separado no relatorio.
# -----------------------------------------------------------------------------
func _medir_quadros_logica() -> Dictionary:
	var nos := _nos_processados()
	for no in nos:
		no.set_process(false)

	var duracoes := PackedFloat64Array()
	duracoes.resize(QUADROS_MEDIDOS)
	var por_no := {}

	for i in QUADROS_MEDIDOS:
		var inicio := Time.get_ticks_usec()
		for no in nos:
			var inicio_no := Time.get_ticks_usec()
			no._process(DELTA_60_FPS)
			var decorrido := float(Time.get_ticks_usec() - inicio_no) / 1000.0
			var chave: String = str(no.name)
			por_no[chave] = float(por_no.get(chave, 0.0)) + decorrido
		duracoes[i] = float(Time.get_ticks_usec() - inicio) / 1000.0

	for no in nos:
		no.set_process(true)

	return {
		"media": _media(duracoes),
		"pior": _pior(duracoes),
		"total_ms": _soma(duracoes),
		"por_no": por_no,
	}


# -----------------------------------------------------------------------------
# Relatorio e verificacoes
# -----------------------------------------------------------------------------

func _relatorio(
	quadro_real: Dictionary,
	quadro_logica: Dictionary,
	nos_antes: int,
	nos_depois: int,
	objetos_regime: int,
	objetos_pos_real: int,
	objetos_pos_logica: int,
	memoria_antes: int,
	memoria_depois: int
) -> void:
	print("\n--- Relatorio de performance (AC-026) ---")
	print("  Quadros reais do motor: %d quadros em %.1f ms de tempo real" % [
		QUADROS_MEDIDOS, float(quadro_real["total_ms"])
	])
	print("    tempo medio de quadro: %.4f ms" % float(quadro_real["media"]))
	print("    pior quadro:           %.4f ms" % float(quadro_real["pior"]))
	print("    tempo de jogo simulado: %d s em %d quadros (delta medio %.4f ms, alvo %.4f ms)" % [
		int(quadro_real["segundos_de_jogo"]), QUADROS_MEDIDOS,
		float(quadro_real["delta_medio_ms"]), DELTA_60_FPS * 1000.0
	])
	print("    tempo de processo do motor (Performance.TIME_PROCESS): media %.4f ms" % [
		float(quadro_real["monitor_processo"])
	])
	print("  Quadros do loop do jogo (delta fixo de 1/60 s): %d quadros" % QUADROS_MEDIDOS)
	print("    tempo medio de quadro: %.4f ms" % float(quadro_logica["media"]))
	print("    pior quadro:           %.4f ms" % float(quadro_logica["pior"]))
	print("    custo por no (ms por quadro):")
	var por_no: Dictionary = quadro_logica["por_no"]
	for nome in _nomes_ordenados_por_custo(por_no):
		print("      %-22s %.4f ms" % [nome, float(por_no[nome]) / float(QUADROS_MEDIDOS)])
	print("  Nos processados por quadro: %d (antes) / %d (depois)" % [nos_antes, nos_depois])
	print("  Objetos vivos: %d (regime) / %d (apos quadros reais) / %d (apos loop do Main)" % [
		objetos_regime, objetos_pos_real, objetos_pos_logica
	])
	print("  Memoria estatica: %d bytes (antes) / %d bytes (depois) [apenas informativo]" % [
		memoria_antes, memoria_depois
	])

	print("\n--- Verificacoes ---")

	# O orcamento de 60 FPS: 16,6 ms por quadro.
	assert_true(float(quadro_real["media"]) < ORCAMENTO_60_FPS_MS,
		"o quadro real do motor fica dentro do orcamento de 60 FPS (%.4f ms < %.1f ms)" % [
			float(quadro_real["media"]), ORCAMENTO_60_FPS_MS
		])
	assert_true(float(quadro_logica["media"]) < ORCAMENTO_60_FPS_MS,
		"o loop do Main na cadencia de 60 FPS cabe no orcamento (%.4f ms < %.1f ms)" % [
			float(quadro_logica["media"]), ORCAMENTO_60_FPS_MS
		])

	# O caminho quente nao cria nem destroi nos.
	assert_true(nos_antes > 0, "a medicao tem nos processados para contar (%d)" % nos_antes)
	assert_equal(nos_antes, nos_depois,
		"o numero de nos processados nao muda durante os %d quadros" % QUADROS_MEDIDOS)

	# O caminho quente nao aloca objetos por quadro (regime permanente).
	var crescimento: int = objetos_pos_logica - objetos_regime
	assert_true(crescimento <= TOLERANCIA_OBJETOS,
		"o numero de objetos vivos nao cresce no caminho quente (%d -> %d, tolerancia %d)" % [
			objetos_regime, objetos_pos_logica, TOLERANCIA_OBJETOS
		])


# -----------------------------------------------------------------------------
# Auxiliares de medicao
# -----------------------------------------------------------------------------

# Nomes dos nos ordenados do mais caro para o mais barato (custo acumulado).
func _nomes_ordenados_por_custo(por_no: Dictionary) -> Array:
	var nomes: Array = por_no.keys()
	nomes.sort_custom(func(a, b): return float(por_no[a]) > float(por_no[b]))
	return nomes

# Media das duracoes medidas, em milissegundos.
func _media(duracoes: PackedFloat64Array) -> float:
	if duracoes.is_empty():
		return 0.0
	return _soma(duracoes) / float(duracoes.size())

# Media das duracoes no intervalo [inicio, fim] (inclusivo), em milissegundos.
func _media_entre(duracoes: PackedFloat64Array, inicio: int, fim: int) -> float:
	var total: float = 0.0
	var quantidade: int = 0
	for i in range(inicio, fim + 1):
		total += duracoes[i]
		quantidade += 1
	if quantidade == 0:
		return 0.0
	return total / float(quantidade)

# Soma das duracoes medidas, em milissegundos.
func _soma(duracoes: PackedFloat64Array) -> float:
	var total: float = 0.0
	for duracao in duracoes:
		total += duracao
	return total

# Maior duracao medida, em milissegundos.
func _pior(duracoes: PackedFloat64Array) -> float:
	var pior: float = 0.0
	for duracao in duracoes:
		pior = maxf(pior, duracao)
	return pior

# Conta os nos que o motor processa a cada quadro (os que tem _process ativo).
func _contar_nos_processados() -> int:
	return _nos_processados().size()

# Lista os nos que o motor processa a cada quadro (os que tem _process ativo),
# na ordem da arvore.
func _nos_processados() -> Array:
	var lista: Array = []
	var pilha: Array = [get_tree().root]
	while not pilha.is_empty():
		var no = pilha.pop_back()
		if no.is_processing() and no.has_method("_process"):
			lista.append(no)
		for filho in no.get_children():
			pilha.append(filho)
	return lista


# -----------------------------------------------------------------------------
# Assercoes
# -----------------------------------------------------------------------------

# Os chamadores passam (esperado, obtido): a ordem segue a leitura da frase.
func assert_equal(esperado, obtido, mensagem: String) -> void:
	if esperado == obtido:
		testes_passaram += 1
		print("  [OK] %s" % mensagem)
	else:
		testes_falharam += 1
		print("  [FALHOU] %s - Esperado: %s, Obtido: %s" % [mensagem, str(esperado), str(obtido)])

func assert_true(condicao: bool, mensagem: String) -> void:
	if condicao:
		testes_passaram += 1
		print("  [OK] %s" % mensagem)
	else:
		testes_falharam += 1
		print("  [FALHOU] %s" % mensagem)

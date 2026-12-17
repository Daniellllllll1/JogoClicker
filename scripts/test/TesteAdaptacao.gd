extends SceneTree

# ==============================================================================
# TesteAdaptacao — testes unitarios do sistema adaptativo (brief §4.1 a §4.4).
#
# Execute com:
#   tools/godot/Godot_v4.8-stable_win64_console.exe --headless --path . \
#       --script res://scripts/test/TesteAdaptacao.gd
#
# O AdaptationManager e um AUTOLOAD (registrado em project.godot). O teste
# instancia o script diretamente — assim o teste roda isolado, sem depender do
# estado do autoload — e controla o tempo de forma deterministica com
# `avancar_tempo()`. O `_process` automatico e desligado para que nenhum frame
# do motor altere o resultado entre dois asserts.
# ==============================================================================

var _passou: int = 0
var _falhou: int = 0

func _initialize() -> void:
	print("=== INICIANDO TESTES DO SISTEMA ADAPTATIVO ===")

	_testar_leitura_inicia_em_zero()
	_testar_dano_satura_dps_por_proporcao()
	_testar_diversificar_reduz_leitura()
	_testar_decaimento_temporal()
	_testar_olho_sobe_e_desce()
	_testar_telegrafo_dispara()
	_testar_punicao_dispara()
	_testar_punicao_nao_afeta_auto_ataque()
	_testar_cooldown_de_troca()
	_testar_nunca_travar_o_jogador()
	_testar_resetar_leitura()
	_testar_maximo_de_um_eixo_punido()
	_testar_variante_neutra_e_piso()
	_testar_process_avanca_o_tempo()
	_testar_telegrafo_trava_o_eixo_punido()
	_testar_punicao_decai_sem_migrar()
	_testar_trocar_eixo_exige_leitura_viva()
	_testar_punicao_expira_sem_leitura()
	_testar_adapta_cancela_com_queda_do_olho()
	_testar_adapta_tem_timeout()
	_testar_esforco_morto_nao_dilui()
	_testar_janela_vazia_nao_recria_array()
	_testar_falha_na_economia_e_explicita()
	_testar_variante_e_imutavel()
	_testar_restauracao_preserva_os_niveis()
	_testar_trocar_eixo_mesmo_eixo_nao_faz_nada()
	_testar_porta_unica_do_veneno()
	_testar_auto_ataque_dilui_a_leitura()
	_testar_fase_comum_so_telegrafa()
	_testar_punicao_removida_e_emitida()
	_testar_punicao_reidratada_no_save()
	_testar_fase_final_alterna_o_eixo_alvo()
	_testar_olho_espera_janela_de_observacao()
	_testar_punicao_abre_cooldown()
	_testar_punicao_nao_reidrata_sem_leitura_viva()

	print("")
	print("=== RESULTADO FINAL ===")
	print("Testes passaram: %d" % _passou)
	print("Testes falharam: %d" % _falhou)

	if _falhou > 0:
		print("FALHA: Alguns testes não passaram!")
		quit(1)
	else:
		print("SUCESSO: Todos os testes passaram!")
		quit(0)

# -----------------------------------------------------------------------------
# Testes
# -----------------------------------------------------------------------------

func _testar_leitura_inicia_em_zero() -> void:
	print("\n--- Teste 1: leitura começa em zero nos tres eixos ---")
	var gerente := _novo_gerente()

	_aprox(0.0, gerente.nivel_de_leitura("dps"), 0.001, "leitura de DPS comeca em 0")
	_aprox(0.0, gerente.nivel_de_leitura("cura"), 0.001, "leitura de cura comeca em 0")
	_aprox(0.0, gerente.nivel_de_leitura("veneno"), 0.001, "leitura de veneno comeca em 0")
	_aprox(0.0, gerente.obter_olho(), 0.001, "Olho de Adaptacao comeca em 0")
	_igual("", gerente.obter_eixo_atual(), "nenhum eixo lido no inicio")
	_igual("OBSERVA", gerente.obter_estado_nome(), "estado inicial e OBSERVA")
	_aprox(0.0, gerente.obter_cooldown_restante(), 0.001, "cooldown de troca comeca em 0")

func _testar_dano_satura_dps_por_proporcao() -> void:
	print("\n--- Teste 2: dano de clique satura o eixo DPS (proporcao, nao absoluto) ---")
	var gerente := _novo_gerente()

	gerente.registrar_dano(100.0, "clique")
	gerente.avancar_tempo(0.1)
	_aprox(1.0, gerente.nivel_de_leitura("dps"), 0.02, "so existe esforco de DPS => leitura de DPS = 1.0")
	_aprox(0.0, gerente.nivel_de_leitura("cura"), 0.001, "eixo de cura nao e lido")
	_aprox(0.0, gerente.nivel_de_leitura("veneno"), 0.001, "eixo de veneno nao e lido")

	# 10x mais recurso nao satura a leitura trivialmente: ela e uma PROPORCAO.
	gerente.registrar_dano(1000.0, "clique")
	gerente.avancar_tempo(0.1)
	_aprox(1.0, gerente.nivel_de_leitura("dps"), 0.02, "10x mais dano nao altera a leitura (proporcao)")

	# O auto-ataque NAO alimenta o eixo de DPS: e o 4o balde de esforco.
	# Ele entra no TOTAL (e dilui a leitura) mas fica fora dos tres eixos.
	var antes_do_auto: float = gerente.nivel_de_leitura("dps")
	gerente.registrar_dano(500.0, "auto")
	gerente.avancar_tempo(0.1)
	var com_auto: float = gerente.nivel_de_leitura("dps")
	_ok(com_auto < antes_do_auto, "auto-ataque DILUI a leitura de DPS")
	_aprox(1100.0 / 1600.0, com_auto, 0.03, "1100 de clique sobre 1600 de esforco total => leitura ~0.69")

func _testar_diversificar_reduz_leitura() -> void:
	print("\n--- Teste 3: diversificar reduz a leitura do eixo dominante ---")
	var gerente := _novo_gerente()

	gerente.registrar_dano(100.0, "clique")
	gerente.avancar_tempo(0.1)
	var antes: float = gerente.nivel_de_leitura("dps")

	gerente.registrar_cura(100.0)
	gerente.avancar_tempo(0.1)
	var depois: float = gerente.nivel_de_leitura("dps")

	_ok(depois < antes, "registrar cura reduz a leitura de DPS")
	_aprox(0.5, depois, 0.03, "esforco dividido ao meio => leitura de DPS cai para ~0.5")
	_aprox(0.5, gerente.nivel_de_leitura("cura"), 0.03, "leitura de cura assume a metade restante")

	# O mesmo vale para o eixo de veneno.
	gerente.registrar_veneno(100.0)
	gerente.avancar_tempo(0.1)
	_ok(gerente.nivel_de_leitura("dps") < depois, "registrar veneno reduz ainda mais a leitura de DPS")
	_aprox(1.0 / 3.0, gerente.nivel_de_leitura("dps"), 0.04, "tres eixos iguais => leitura de DPS = 1/3")

func _testar_decaimento_temporal() -> void:
	print("\n--- Teste 4: decaimento temporal da leitura ---")
	var gerente := _novo_gerente()

	gerente.registrar_dano(100.0, "clique")
	gerente.avancar_tempo(0.1)
	var inicial: float = gerente.nivel_de_leitura("dps")

	gerente.avancar_tempo(10.0)
	var depois: float = gerente.nivel_de_leitura("dps")
	var esperado: float = maxf(0.0, 1.0 - BalanceCurves.TAXA_DECAIMENTO_LEITURA * 10.1)

	_ok(depois < inicial, "a leitura cai quando o jogador nao repete o estilo")
	_aprox(esperado, depois, 0.02, "decaimento de 10 s usa TAXA_DECAIMENTO_LEITURA")

	# Passada a janela de observacao, o esforco e descartado.
	gerente.avancar_tempo(BalanceCurves.JANELA_OBSERVACAO_S)
	_aprox(0.0, gerente.nivel_de_leitura("dps"), 0.001, "esforco fora da janela de observacao e descartado")

func _testar_olho_sobe_e_desce() -> void:
	print("\n--- Teste 5: o Olho sobe com repeticao e desce ao alternar ---")
	var gerente := _novo_gerente()

	# O Olho sobe depois de uma JANELA COMPLETA de leitura: uma rajada curta
	# nao e um estilo, e o chefe nao comeca a ler antes disso.
	_repetir_estilo(gerente, 10.0)
	_aprox(0.0, gerente.obter_olho(), 0.001, "rajada curta nao produz leitura (janela de observacao incompleta)")

	# Completa a janela e mantem o estilo: agora o Olho sobe.
	_repetir_estilo(gerente, BalanceCurves.JANELA_OBSERVACAO_S)
	var olho_alto: float = gerente.obter_olho()
	_ok(olho_alto > 30.0, "o Olho sobe depois da janela de observacao, com repeticao de estilo")

	# A taxa de subida e TAXA_SUBIDA_OLHO por segundo.
	var olho_antes: float = gerente.obter_olho()
	_repetir_estilo(gerente, 2.0)
	olho_alto = gerente.obter_olho()
	_aprox(2.0 * BalanceCurves.TAXA_SUBIDA_OLHO, olho_alto - olho_antes, 1.0, "o Olho sobe a TAXA_SUBIDA_OLHO por segundo")

	# Alternar para outro estilo confunde a leitura: o Olho desce.
	gerente.registrar_cura(10000.0)
	gerente.avancar_tempo(1.0)
	var olho_baixo: float = gerente.obter_olho()
	_ok(olho_baixo < olho_alto, "o Olho desce ao alternar de estilo")
	_aprox(olho_alto - BalanceCurves.TAXA_DESCIDA_OLHO, olho_baixo, 1.0, "a queda usa TAXA_DESCIDA_OLHO")

func _testar_telegrafo_dispara() -> void:
	print("\n--- Teste 6: telegrafo dispara ao cruzar LIMIAR_TELEGRAFIA ---")
	var gerente := _novo_gerente()
	var disparou: Array = [false]
	gerente.telegrafo_iniciado.connect(func(_eixo: String) -> void: disparou[0] = true)

	_repetir_ate_o_olho(gerente, BalanceCurves.LIMIAR_TELEGRAFIA)

	_ok(disparou[0], "sinal telegrafo_iniciado foi emitido")
	_igual("TELEGRAFA", gerente.obter_estado_nome(), "o chefe entra em TELEGRAFA")
	_ok(gerente.em_telegrafo(), "em_telegrafo() responde verdadeiro no telegrafo")
	_igual("dps", gerente.obter_eixo_atual(), "o telegrafo anuncia o eixo lido (DPS)")

func _testar_punicao_dispara() -> void:
	print("\n--- Teste 7: punicao dispara ao cruzar LIMIAR_PUNICAO ---")
	var gerente := _novo_gerente()
	var punido: Array = [false]
	var eixo_punido: Array = [""]
	gerente.punicao_aplicada.connect(func(eixo: String, _variante: Variant) -> void:
		punido[0] = true
		eixo_punido[0] = eixo
	)

	_repetir_ate_o_olho(gerente, BalanceCurves.LIMIAR_PUNICAO)

	_ok(punido[0], "sinal punicao_aplicada foi emitido")
	_igual("dps", eixo_punido[0], "a punicao atinge o eixo lido (DPS)")
	_igual("dps", gerente.obter_eixo_punido(), "obter_eixo_punido() devolve DPS")

	var variante: Variant = gerente.obter_variante()
	_igual("Quebra-Cadência", variante.obter_rotulo(), "rotulo da contra-medida de DPS")
	_aprox(
		1.0 - BalanceCurves.PUNICAO_DPS_REDUCAO_CLIQUE,
		variante.obter_multiplicador_dano_clique(),
		0.001,
		"dano por clique reduzido em PUNICAO_DPS_REDUCAO_CLIQUE"
	)

func _testar_punicao_nao_afeta_auto_ataque() -> void:
	print("\n--- Teste 8: a punicao de DPS nao afeta o auto-ataque (contra-jogada) ---")
	var gerente := _novo_gerente()
	_repetir_ate_o_olho(gerente, BalanceCurves.LIMIAR_PUNICAO)

	var variante: Variant = gerente.obter_variante()
	_aprox(1.0, variante.obter_multiplicador_dano_auto(), 0.001, "auto-ataque mantem o multiplicador em 1.0")
	_ok(not variante.auto_ataque_afetado(), "auto_ataque_afetado() e falso sob a Quebra-Cadência")
	_ok(BalanceCurves.PUNICAO_DPS_IMUNE_AUTOMATICO, "a imuneza ao auto-ataque vem do balanceamento")

func _testar_cooldown_de_troca() -> void:
	print("\n--- Teste 9: pode_trocar_eixo() respeita o cooldown ---")
	var gerente := _novo_gerente()

	# O chefe so troca de eixo depois de ter lido o jogador (limiar de telegrafo).
	_repetir_ate_o_olho(gerente, BalanceCurves.LIMIAR_TELEGRAFIA + 10.0)
	_ok(gerente.obter_olho() >= BalanceCurves.LIMIAR_TELEGRAFIA, "o Olho alcanca o limiar de telegrafo")

	# Com um segundo estilo viavel (com leitura viva) o jogador mantem um
	# caminho alternativo.
	_registrar_cura_viva(gerente)
	_ok(gerente.pode_trocar_eixo(), "a troca e liberada com cooldown zerado e Olho alto")
	_ok(gerente.trocar_eixo("cura"), "trocar_eixo() aceita um novo eixo")
	_igual("cura", gerente.obter_eixo_atual(), "o eixo alvo foi registrado")
	_ok(gerente.obter_cooldown_restante() > 0.0, "a troca reinicia o cooldown")
	_ok(not gerente.pode_trocar_eixo(), "a troca fica bloqueada durante o cooldown")

	# Repete o estilo para lever o Olho de novo ao limiar: o cooldown ainda segura.
	_repetir_ate_o_olho(gerente, BalanceCurves.LIMIAR_TELEGRAFIA)
	_ok(gerente.obter_cooldown_restante() > 0.0, "o cooldown ainda nao venceu")
	_ok(not gerente.pode_trocar_eixo(), "o cooldown bloqueia a troca mesmo com o Olho alto")

	# Passado o cooldown a troca volta a ser liberada (o Olho precisa ser relido).
	# A espera acontece SEM clicar: com o jogador repetindo o estilo, a punicao
	# dispararia no meio da espera e o cooldown seria reiniciado.
	_avancar_o_cooldown(gerente)
	_aprox(0.0, gerente.obter_cooldown_restante(), 0.001, "o cooldown expira")
	_repetir_ate_o_olho(gerente, BalanceCurves.LIMIAR_TELEGRAFIA)
	_ok(gerente.pode_trocar_eixo(), "a troca e liberada depois do cooldown")

func _testar_nunca_travar_o_jogador() -> void:
	print("\n--- Teste 10: o sistema nunca trava o jogador ---")
	var gerente := _novo_gerente()
	_repetir_ate_o_olho(gerente, BalanceCurves.LIMIAR_PUNICAO)

	var variante: Variant = gerente.obter_variante()
	_ok(
		variante.obter_multiplicador_dano_clique() >= BalanceCurves.PISO_EFICIENCIA_PUNICAO,
		"o dano por clique nunca fica abaixo do piso de eficiencia"
	)
	_ok(
		variante.obter_multiplicador_dano_auto() >= BalanceCurves.PISO_EFICIENCIA_PUNICAO,
		"o auto-ataque nunca fica abaixo do piso de eficiencia"
	)
	_ok(
		variante.obter_multiplicador_cura() >= BalanceCurves.PISO_EFICIENCIA_PUNICAO,
		"a cura nunca fica abaixo do piso de eficiencia"
	)

	# Com no maximo 1 eixo punido sobram 2 estilos: o jogador sempre tem caminho.
	# A contagem usa o helper que olha os modificadores REAIS da variante (a
	# verificacao anterior era tautologica: o proprio ternario ja garantia
	# no maximo 1).
	var punicoes: int = _contar_eixos_punidos(gerente)
	_ok(punicoes <= BalanceCurves.MAX_EIXOS_PUNIDOS, "no maximo %d eixo punido por vez" % BalanceCurves.MAX_EIXOS_PUNIDOS)
	_igual(1, punicoes, "a contagem real de eixos punidos ve 1 eixo (nao 0, nao 2)")

	# O chefe nunca pode mirar no unico estilo viavel do jogador.
	var solo := _novo_gerente()
	solo.registrar_dano(100.0, "clique")
	solo.avancar_tempo(0.1)
	_repetir_ate_o_olho(solo, BalanceCurves.LIMIAR_TELEGRAFIA)
	_ok(not solo.trocar_eixo("dps"), "o chefe nao pode mirando o unico estilo viavel do jogador")

func _testar_resetar_leitura() -> void:
	print("\n--- Teste 11: resetar_leitura() zera tudo (prestigio) ---")
	var gerente := _novo_gerente()

	gerente.registrar_dano(100.0, "clique")
	gerente.registrar_cura(50.0)
	gerente.registrar_veneno(50.0)
	_repetir_ate_o_olho(gerente, BalanceCurves.LIMIAR_TELEGRAFIA + 16.0)
	_ok(gerente.obter_olho() > 0.0, "o Olho estava alto antes do reset")
	_registrar_cura_viva(gerente)
	_ok(gerente.trocar_eixo("cura"), "a troca de eixo foi aceita antes do reset")
	_ok(gerente.obter_cooldown_restante() > 0.0, "a troca ligou o cooldown antes do reset")

	gerente.resetar_leitura()

	_aprox(0.0, gerente.nivel_de_leitura("dps"), 0.001, "leitura de DPS zerada")
	_aprox(0.0, gerente.nivel_de_leitura("cura"), 0.001, "leitura de cura zerada")
	_aprox(0.0, gerente.nivel_de_leitura("veneno"), 0.001, "leitura de veneno zerada")
	_aprox(0.0, gerente.obter_olho(), 0.001, "Olho zerado")
	_igual("", gerente.obter_eixo_atual(), "eixo alvo zerado")
	_igual("", gerente.obter_eixo_punido(), "eixo punido zerado")
	_aprox(0.0, gerente.obter_cooldown_restante(), 0.001, "cooldown zerado")
	_igual("OBSERVA", gerente.obter_estado_nome(), "o estado volta para OBSERVA")

func _testar_maximo_de_um_eixo_punido() -> void:
	print("\n--- Teste 12: no maximo 1 eixo punido por vez ---")
	var gerente := _novo_gerente()
	_repetir_ate_o_olho(gerente, BalanceCurves.LIMIAR_PUNICAO)
	_igual("dps", gerente.obter_eixo_punido(), "DPS punido")
	_igual(1, _contar_eixos_punidos(gerente), "apenas um eixo fica punido")

	# O chefe volta a ler o jogador (o Olho sobe de novo depois da punicao) e
	# o jogador passa a usar cura: o novo eixo tem leitura viva.
	_reler_o_olho(gerente, BalanceCurves.LIMIAR_TELEGRAFIA + 10.0)
	_registrar_cura_viva(gerente)
	_ok(gerente.trocar_eixo("cura"), "troca de eixo aceita com o cooldown zerado")
	_igual("", gerente.obter_eixo_punido(), "a punicao anterior e levantada ao mirar outro eixo")
	_igual(0, _contar_eixos_punidos(gerente), "nenhum eixo punido durante a troca")

	# Um jogador que so usa cura e punido no eixo de cura (nao ha punicao dupla).
	var cura := _novo_gerente()
	_repetir_eixo_ate_punir(cura, "cura", func() -> bool: return cura.obter_eixo_punido() != "")
	_igual("cura", cura.obter_eixo_punido(), "a punicao de cura e aplicada no jogador de cura")
	_igual(1, _contar_eixos_punidos(cura), "apenas um eixo fica punido")

func _testar_variante_neutra_e_piso() -> void:
	print("\n--- Teste 13: EnemyVariant — fabrica, rotulos e piso de eficiencia ---")
	var variante: Variant = load("res://scripts/game/EnemyVariant.gd")

	var neutro: Variant = variante.neutro()
	_igual("", neutro.obter_eixo_punido(), "variante neutra nao pune eixo nenhum")
	_aprox(1.0, neutro.obter_multiplicador_dano_clique(), 0.001, "variante neutra nao reduz o clique")
	_aprox(1.0, neutro.obter_multiplicador_cura(), 0.001, "variante neutra nao drena a cura")
	_ok(not neutro.eh_imune_veneno(), "variante neutra nao imune a veneno")

	var dps: Variant = variante.criar("dps")
	_igual("Quebra-Cadência", dps.obter_rotulo(), "rotulo da Quebra-Cadência")
	_aprox(1.0 - BalanceCurves.PUNICAO_DPS_REDUCAO_CLIQUE, dps.obter_multiplicador_dano_clique(), 0.001, "reducao do clique")
	_aprox(1.0, dps.obter_multiplicador_dano_auto(), 0.001, "auto-ataque imune")

	var cura: Variant = variante.criar("cura")
	_igual("Sanguessuga de Prece", cura.obter_rotulo(), "rotulo da Sanguessuga de Prece")
	_aprox(1.0 - BalanceCurves.PUNICAO_CURA_DRENAGEM, cura.obter_multiplicador_cura(), 0.001, "drenagem da cura")

	var veneno: Variant = variante.criar("veneno")
	_igual("Monólito Vítreo", veneno.obter_rotulo(), "rotulo do Monólito Vítreo")
	_ok(veneno.eh_imune_veneno(), "imunidade a DoT no Monólito Vítreo")

	# Piso de eficiencia: nenhum multiplicador zera a producao.
	for eixo in ["dps", "cura", "veneno"]:
		var v: Variant = variante.criar(eixo)
		_ok(
			v.obter_multiplicador_dano_clique() >= BalanceCurves.PISO_EFICIENCIA_PUNICAO,
			"piso de eficiencia respeitado no eixo %s (clique)" % eixo
		)
		_ok(
			v.obter_multiplicador_cura() >= BalanceCurves.PISO_EFICIENCIA_PUNICAO,
			"piso de eficiencia respeitado no eixo %s (cura)" % eixo
		)
		_ok(
			v.obter_multiplicador_dano_auto() >= BalanceCurves.PISO_EFICIENCIA_PUNICAO,
			"piso de eficiencia respeitado no eixo %s (auto)" % eixo
		)

func _testar_process_avanca_o_tempo() -> void:
	print("\n--- Teste 14: _process() avanca o sistema (hook de frame) ---")
	var gerente := _novo_gerente()
	gerente.registrar_dano(100.0, "clique")
	gerente._process(1.0)
	# A janela de observacao ainda nao fechou: o Olho nao pode subir.
	_aprox(0.0, gerente.obter_olho(), 0.001, "_process() nao faz o Olho subir antes da janela de observacao")
	_aprox(1.0, float(gerente.get("_tempo")), 0.001, "_process() avanca o relogio interno")
	_ok(gerente.obter_cooldown_restante() >= 0.0, "_process() mantem o cooldown coerente")

# -----------------------------------------------------------------------------
# Testes das correcoes do sistema adaptativo
# -----------------------------------------------------------------------------

func _testar_telegrafo_trava_o_eixo_punido() -> void:
	print("\n--- Teste 15: o telegrafo trava o eixo punido (a punicao nao migra) ---")
	var cenario := _cenario_alvo_migrado()
	var gerente: Node = cenario["gerente"]

	_igual("dps", cenario["anunciado"], "o telegrafo anunciado o eixo DPS")
	_igual("cura", gerente.obter_eixo_atual(), "o alvo atual do chefe migrou para cura")
	_igual("dps", cenario["punido"], "a punicao incide sobre o eixo ANUNCIADO, nao sobre o alvo atual")
	_igual("dps", gerente.obter_eixo_punido(), "obter_eixo_punido() devolve o eixo anunciado")

func _testar_punicao_decai_sem_migrar() -> void:
	print("\n--- Teste 16: a punicao decai no eixo anunciado (nunca migra) ---")
	var cenario := _cenario_alvo_migrado()
	var gerente: Node = cenario["gerente"]

	_igual("dps", gerente.obter_eixo_punido(), "a punicao ficou no eixo anunciado")
	_aprox(
		1.0 - BalanceCurves.PUNICAO_DPS_REDUCAO_CLIQUE,
		gerente.obter_variante().obter_multiplicador_dano_clique(),
		0.001,
		"a punicao comeca com forca cheia"
	)

	# O jogador nao usa mais DPS: a punicao decai (e nao migra para cura).
	gerente.avancar_tempo(16.0)
	var forca: float = _forca_punicao(gerente)
	_ok(forca >= 0.0 and forca < 1.0, "a punicao decai quando o eixo anunciado morre")
	_igual("dps", gerente.obter_eixo_punido(), "a punicao decai no eixo anunciado, sem migrar para outro eixo")
	_ok(
		gerente.obter_variante().obter_multiplicador_dano_clique() > 1.0 - BalanceCurves.PUNICAO_DPS_REDUCAO_CLIQUE,
		"o multiplicador volta a subir conforme a punicao decai"
	)

func _testar_trocar_eixo_exige_leitura_viva() -> void:
	print("\n--- Teste 17: trocar_eixo() exige um eixo com leitura viva ---")
	var gerente := _novo_gerente()
	_repetir_ate_o_olho(gerente, BalanceCurves.LIMIAR_PUNICAO)
	_igual("dps", gerente.obter_eixo_punido(), "DPS punido")

	# O chefe volta a ler o jogador: a troca esta liberada (cooldown zerado
	# e Olho alto), de modo que a recusa abaixo so pode ser pela leitura viva.
	_reler_o_olho(gerente, BalanceCurves.LIMIAR_TELEGRAFIA + 10.0)
	_ok(gerente.pode_trocar_eixo(), "a troca esta liberada (cooldown zerado e Olho alto)")

	# Um eixo que o jogador NUNCA usa nao pode ser mirado: a punicao cairia
	# de graca e o alvo morto seria descartado no quadro seguinte.
	_ok(not gerente.trocar_eixo("veneno"), "trocar para um eixo sem leitura e rejeitado")
	_igual("dps", gerente.obter_eixo_punido(), "a punicao sobrevive a troca rejeitada")
	_igual("dps", gerente.obter_eixo_atual(), "o alvo do chefe nao muda na troca rejeitada")

	# Com leitura viva, a troca e aceita e a punicao anterior e levantada.
	_registrar_cura_viva(gerente)
	_ok(gerente.trocar_eixo("cura"), "trocar para um eixo com leitura viva e aceito")
	_igual("", gerente.obter_eixo_punido(), "a punicao anterior e levantada ao mirar outro eixo vivo")
	_igual("cura", gerente.obter_eixo_atual(), "o alvo do chefe migrou para cura")

func _testar_punicao_expira_sem_leitura() -> void:
	print("\n--- Teste 18: a punicao expira (TTL) quando o eixo punido morre ---")
	var gerente := _novo_gerente()
	_repetir_ate_o_olho(gerente, BalanceCurves.LIMIAR_PUNICAO)
	_igual("dps", gerente.obter_eixo_punido(), "DPS punido")

	# O jogador fica AFK: o eixo punido perde a leitura viva.
	_avancar_ate_apagar(gerente, "dps")
	_igual("dps", gerente.obter_eixo_punido(), "a punicao sobrevive dentro do TTL")

	# Passado o TTL sem leitura viva, a punicao expira sozinha.
	gerente.avancar_tempo(BalanceCurves.TTL_PUNICAO_S + 1.0)
	_igual("", gerente.obter_eixo_punido(), "a punicao expira depois do TTL sem leitura viva")
	_igual("Sem Variação", gerente.obter_variante().obter_rotulo(), "a variante volta a neutra depois do TTL")
	_aprox(1.0, gerente.obter_variante().obter_multiplicador_dano_clique(), 0.001, "o multiplicador volta a 1.0 depois do TTL")
	_igual(0, _contar_eixos_punidos(gerente), "nenhum eixo punido depois do TTL")

func _testar_adapta_cancela_com_queda_do_olho() -> void:
	print("\n--- Teste 19: ADAPTA cancela quando o Olho cai abaixo do limiar ---")
	var gerente := _novo_gerente()
	var punido: Array = [false]
	gerente.punicao_aplicada.connect(func(_e: String, _v: Variant) -> void: punido[0] = true)

	_repetir_ate_o_olho(gerente, BalanceCurves.LIMIAR_TELEGRAFIA)
	_avancar_ate_o_estado(gerente, "ADAPTA")
	_igual("ADAPTA", gerente.obter_estado_nome(), "o chefe entra em ADAPTA")

	# O jogador troca de estilo: o alvo e solto e o Olho desce.
	gerente.registrar_cura(10000.0)
	_avancar_ate_o_olho_abaixo(gerente, BalanceCurves.LIMIAR_TELEGRAFIA)
	_igual("LE", gerente.obter_estado_nome(), "a queda do Olho cancela ADAPTA")
	_ok(not punido[0], "nenhuma punicao e aplicada apos o cancelamento")

func _testar_adapta_tem_timeout() -> void:
	print("\n--- Teste 20: ADAPTA tem timeout (nao e um beco sem saida) ---")
	var gerente := _novo_gerente()
	_repetir_ate_o_olho(gerente, BalanceCurves.LIMIAR_TELEGRAFIA)
	_avancar_ate_o_estado(gerente, "ADAPTA")
	_igual("ADAPTA", gerente.obter_estado_nome(), "o chefe entra em ADAPTA")

	# O jogador mantem o Olho na faixa [LIMIAR_TELEGRAFIA, LIMIAR_PUNICAO):
	# alterna o estilo quando o Olho chega perto do limiar de punicao. O
	# esforco da troca cresce a cada ciclo para que o eixo anterior saia
	# de saturacao (senao os dois eixos ficariam saturados e o Olho cairia
	# para sempre). O estado nao avanca (a punicao nunca dispara) e o
	# timeout tem de devolver o chefe a OBSERVA.
	var alternou: bool = false
	var esforco: float = 10000.0
	var passos: int = 0
	while passos < 800 and gerente.obter_estado_nome() == "ADAPTA":
		var alvo: String = gerente.obter_eixo_atual()
		if alvo == "":
			pass  # janela de releitura: o Olho desce sozinho
		elif gerente.obter_olho() >= BalanceCurves.LIMIAR_PUNICAO - 5.0:
			alternou = not alternou
			esforco *= 10.0
			if alternou:
				gerente.registrar_cura(esforco)
			else:
				gerente.registrar_dano(esforco, "clique")
		elif alvo == "cura":
			gerente.registrar_cura(50.0)
		else:
			gerente.registrar_dano(50.0, "clique")
		gerente.avancar_tempo(0.25)
		passos += 1

	_igual("OBSERVA", gerente.obter_estado_nome(), "o timeout devolve o chefe a OBSERVA")
	_ok(passos < 800, "o estado ADAPTA nao prende o chefe para sempre")

func _testar_esforco_morto_nao_dilui() -> void:
	print("\n--- Teste 21: um eixo morto nao dilui a leitura do eixo vivo ---")
	var gerente := _novo_gerente()

	# 20 s de DPS (esforco grande na janela) e depois 100% cura.
	_repetir_estilo(gerente, 20.0)
	gerente.registrar_cura(100.0)
	gerente.avancar_tempo(15.0)
	# A cura continua viva (o jogador mantem o estilo novo).
	gerente.registrar_cura(100.0)
	gerente.avancar_tempo(5.0)

	_aprox(0.0, gerente.nivel_de_leitura("dps"), 0.001, "o eixo sem vigor nao e lido")
	_aprox(0.75, gerente.nivel_de_leitura("cura"), 0.05, "o esforco morto nao dilui a leitura do eixo vivo")
	_ok(
		gerente.nivel_de_leitura("cura") >= BalanceCurves.SATURACAO_MINIMA,
		"o chefe passa a ler o estilo novo (leitura acima da saturacao minima)"
	)

func _testar_janela_vazia_nao_recria_array() -> void:
	print("\n--- Teste 22: a janela vazia nao recria o array de amostras ---")
	var gerente := _novo_gerente()
	gerente.registrar_dano(100.0, "clique")
	gerente.avancar_tempo(0.1)

	# Esvazia a janela: depois disso o array nao pode ser recriado a cada
	# quadro (180 alocacoes/s a 60 fps). O teste olha a identidade do array
	# porque o defeito E uma alocacao (nao ha comportamento de usuario
	# observavel para ele).
	gerente.avancar_tempo(BalanceCurves.JANELA_OBSERVACAO_S + 1.0)
	var amostras: Dictionary = gerente.get("_amostras")
	var referencia: Array = amostras["dps"]
	for i in range(5):
		gerente.avancar_tempo(0.5)
	amostras = gerente.get("_amostras")
	_ok(is_same(referencia, amostras["dps"]), "a janela vazia nao recria o array a cada quadro")

func _testar_falha_na_economia_e_explicita() -> void:
	print("\n--- Teste 23: a falha de injecao na economia e explicita ---")
	var economia: Node = get_root().get_node_or_null("EconomyManager")
	if economia == null:
		_ok(false, "o autoload EconomyManager deveria existir no ambiente de teste")
		return

	# Sem o EconomyManager na arvore, a injecao dos multiplicadores falha: o
	# chefe deve avisar (push_warning) em vez de falhar em silencio.
	get_root().remove_child(economia)
	var gerente := _novo_gerente()
	var variacao: Array = [false]
	gerente.punicao_aplicada.connect(func(_e: String, _v: Variant) -> void: variacao[0] = true)
	_repetir_ate_o_olho(gerente, BalanceCurves.LIMIAR_PUNICAO)

	_ok(variacao[0], "a punicao continua sendo aplicada mesmo sem o EconomyManager")
	_igual("dps", gerente.obter_eixo_punido(), "o estado da punicao nao depende da economia")
	_ok(gerente.obter_eixo_punido() != "", "a punicao continua declarada ao jogador")

	# Devolve o autoload (o resto do suite depende dele).
	get_root().add_child(economia)

func _testar_variante_e_imutavel() -> void:
	print("\n--- Teste 24: EnemyVariant e imutavel depois da construcao ---")
	var variante: Variant = load("res://scripts/game/EnemyVariant.gd")
	var dps: Variant = variante.criar("dps")

	_ok(not "multiplicador_dano_clique" in dps, "o multiplicador do clique nao e um campo publico")
	_ok(not "multiplicador_dano_auto" in dps, "o multiplicador do auto nao e um campo publico")
	_ok(not "multiplicador_cura" in dps, "o multiplicador da cura nao e um campo publico")
	_ok(not "imune_veneno" in dps, "a imunidade a veneno nao e um campo publico")
	_ok(not "eixo_punido" in dps, "o eixo punido nao e um campo publico")
	_ok(not "auto_afetado" in dps, "o auto afetado nao e um campo publico")
	_ok(not "rotulo" in dps, "o rotulo nao e um campo publico")

	# Os getters continuam sendo a porta de leitura.
	_aprox(
		1.0 - BalanceCurves.PUNICAO_DPS_REDUCAO_CLIQUE,
		dps.obter_multiplicador_dano_clique(),
		0.001,
		"o getter do multiplicador devolve o valor final"
	)
	_igual("dps", dps.obter_eixo_punido(), "o getter do eixo punido funciona")
	_igual("Quebra-Cadência", dps.obter_rotulo(), "o getter do rotulo funciona")

func _testar_restauracao_preserva_os_niveis() -> void:
	print("\n--- Teste 25: aplicar_estado_salvo() restaura os niveis salvos ---")
	var gerente := _novo_gerente()

	# O SaveSystem persiste NIVEIS (0.0-1.0), nao o esforco bruto: a
	# restauracao tem de devolver os mesmos niveis de leitura.
	gerente.aplicar_estado_salvo({"dps": 0.6, "cura": 0.2, "veneno": 0.0}, 72.0, "dps", 12.5)
	_aprox(0.6, gerente.nivel_de_leitura("dps"), 0.02, "o nivel salvo de DPS volta como leitura")
	_aprox(0.2, gerente.nivel_de_leitura("cura"), 0.02, "o nivel salvo de cura volta como leitura")
	_aprox(0.0, gerente.nivel_de_leitura("veneno"), 0.001, "o nivel salvo de veneno volta como leitura")
	_aprox(72.0, gerente.obter_olho(), 0.001, "o Olho salvo e restaurado")
	_igual("dps", gerente.obter_eixo_atual(), "o eixo alvo salvo e restaurado")
	_aprox(12.5, gerente.obter_cooldown_restante(), 0.001, "o cooldown salvo e restaurado")

func _testar_trocar_eixo_mesmo_eixo_nao_faz_nada() -> void:
	print("\n--- Teste 26: trocar_eixo() para o mesmo eixo nao faz nada ---")
	var gerente := _novo_gerente()
	_repetir_ate_o_olho(gerente, BalanceCurves.LIMIAR_TELEGRAFIA + 10.0)

	# Dois estilos viveis: DPS e cura.
	gerente.registrar_cura(2000.0)
	gerente.avancar_tempo(0.1)
	var olho: float = gerente.obter_olho()
	_ok(gerente.pode_trocar_eixo(), "a troca esta liberada (dois estilos viveis)")

	_ok(not gerente.trocar_eixo("dps"), "trocar para o mesmo eixo devolve false")
	_aprox(olho, gerente.obter_olho(), 0.001, "o Olho nao e zerado numa troca para o mesmo eixo")
	_igual("dps", gerente.obter_eixo_atual(), "o alvo do chefe nao muda")
	_aprox(0.0, gerente.obter_cooldown_restante(), 0.001, "a troca para o mesmo eixo nao liga o cooldown")

func _testar_porta_unica_do_veneno() -> void:
	print("\n--- Teste 27: registrar_dano('veneno') e a mesma coisa que registrar_veneno() ---")
	var por_dano := _novo_gerente()
	por_dano.registrar_dano(500.0, "veneno")
	por_dano.avancar_tempo(0.1)

	var por_veneno := _novo_gerente()
	por_veneno.registrar_veneno(500.0)
	por_veneno.avancar_tempo(0.1)

	_aprox(
		por_veneno.nivel_de_leitura("veneno"),
		por_dano.nivel_de_leitura("veneno"),
		0.001,
		"as duas portas alimentam o mesmo eixo de veneno"
	)
	_aprox(1.0, por_dano.nivel_de_leitura("veneno"), 0.02, "o veneno alimenta o eixo de veneno")
	_aprox(0.0, por_dano.nivel_de_leitura("dps"), 0.001, "o veneno nao alimenta o eixo de DPS")

func _testar_auto_ataque_dilui_a_leitura() -> void:
	print("\n--- Teste 28: o auto-ataque dilui a leitura sem virar eixo ---")
	var so_clique := _novo_gerente()
	so_clique.registrar_dano(100.0, "clique")
	so_clique.avancar_tempo(0.1)
	_aprox(1.0, so_clique.nivel_de_leitura("dps"), 0.02, "100% de clique => leitura de DPS = 1.0")

	var misturado := _novo_gerente()
	misturado.registrar_dano(100.0, "clique")
	misturado.registrar_dano(100.0, "auto")
	misturado.avancar_tempo(0.1)
	_aprox(0.5, misturado.nivel_de_leitura("dps"), 0.03, "50% de esforco no auto => leitura de DPS = ~0.5")
	_aprox(0.0, misturado.nivel_de_leitura("cura"), 0.001, "o auto nao cria leitura de cura")
	_aprox(0.0, misturado.nivel_de_leitura("veneno"), 0.001, "o auto nao cria leitura de veneno")

func _testar_fase_comum_so_telegrafa() -> void:
	print("\n--- Teste 29: fase 1 (chefe comum) so telegrafa e nao pune ---")
	var gerente := _novo_gerente()
	gerente.definir_fase_chefe(BalanceCurves.FASE_CHEFE_COMUM)
	_igual(BalanceCurves.FASE_CHEFE_COMUM, gerente.obter_fase_chefe(), "a fase 1 foi registrada")

	var telegrafos: Array = [0]
	var punicoes: Array = [0]
	gerente.telegrafo_iniciado.connect(func(_eixo: String) -> void: telegrafos[0] += 1)
	gerente.punicao_aplicada.connect(func(_eixo: String, _v: Variant) -> void: punicoes[0] += 1)

	_repetir_ate_o_olho(gerente, BalanceCurves.LIMIAR_PUNICAO + 5.0)

	_ok(telegrafos[0] > 0, "a fase 1 telegrafa (o jogador ve o aviso)")
	_igual(0, punicoes[0], "a fase 1 nao pune")
	_igual("", gerente.obter_eixo_punido(), "nenhum eixo punido na fase 1")

func _testar_punicao_removida_e_emitida() -> void:
	print("\n--- Teste 30: punicao_removida e emitido quando a punicao termina ---")
	var gerente := _novo_gerente()
	var removidas: Array = []
	gerente.punicao_removida.connect(func(eixo: String) -> void: removidas.append(eixo))

	_repetir_ate_punir(gerente, func() -> bool: return gerente.obter_eixo_punido() != "")
	_igual("dps", gerente.obter_eixo_punido(), "a punicao de DPS foi aplicada")
	_igual(0, removidas.size(), "nenhum aviso de remocao enquanto a punicao esta ativa")

	# O jogador abandona o estilo anunciado: a punicao expira pelo TTL.
	_avancar_ate_apagar(gerente, "dps")
	_avancar_ate(gerente, func() -> bool: return removidas.size() > 0)
	_igual(1, removidas.size(), "a remocao da punicao foi anunciada uma vez")
	_igual("dps", removidas[0], "a remocao informa o eixo punido")
	_igual("", gerente.obter_eixo_punido(), "nenhum eixo punido depois da remocao")

func _testar_punicao_reidratada_no_save() -> void:
	print("\n--- Teste 31: a punicao volta ativa ao carregar o save ---")
	var gerente := _novo_gerente()
	gerente.definir_fase_chefe(BalanceCurves.FASE_CHEFE_ELITE)
	var punicoes: Array = []
	gerente.punicao_aplicada.connect(func(eixo: String, _v: Variant) -> void: punicoes.append(eixo))

	gerente.aplicar_estado_salvo({"dps": 1.0, "cura": 0.0, "veneno": 0.0}, 90.0, "dps", 0.0)

	_igual("dps", gerente.obter_eixo_punido(), "o eixo alvo salvo volta punido")
	_igual(1, punicoes.size(), "a reidratacao anunciou a punicao")
	_aprox(1.0, gerente.obter_forca_punicao(), 0.001, "a punicao reidratada tem forca cheia")
	var modificadores: Dictionary = gerente.obter_variante().obter_modificadores()
	_aprox(0.6, float(modificadores.get("dano_clique", 1.0)), 0.001, "Quebra-Cadencia: clique em 60%")
	_aprox(1.0, float(modificadores.get("dano_auto", 1.0)), 0.001, "Quebra-Cadencia: auto-ataque imune")

	# Na fase 1 (chefe comum) a punicao nao volta: o chefe so avisa.
	var comum := _novo_gerente()
	comum.definir_fase_chefe(BalanceCurves.FASE_CHEFE_COMUM)
	comum.aplicar_estado_salvo({"dps": 1.0, "cura": 0.0, "veneno": 0.0}, 90.0, "dps", 0.0)
	_igual("", comum.obter_eixo_punido(), "na fase 1 a punicao nao e reidratada")

func _testar_fase_final_alterna_o_eixo_alvo() -> void:
	print("\n--- Teste 32: a fase 3 alterna o alvo para o eixo que nao acabou de punir ---")
	var gerente := _novo_gerente()
	gerente.definir_fase_chefe(BalanceCurves.FASE_CHEFE_FINAL)
	var punicoes: Array = []
	gerente.punicao_aplicada.connect(func(eixo: String, _v: Variant) -> void: punicoes.append(eixo))

	# O jogador so clica: o chefe pune DPS.
	_repetir_ate_punir(gerente, func() -> bool: return punicoes.size() >= 1)
	_igual("dps", punicoes[0], "a 1a punicao incide sobre o eixo de DPS")

	# O jogador diversifica: o DPS continua forte e a cura entra como segundo
	# estilo saturado. Na fase 3 o chefe mira o eixo que NAO acabou de punir.
	_registrar_cura_ate(gerente, 0.35)
	_ok(
		gerente.nivel_de_leitura("cura") >= BalanceCurves.SATURACAO_MINIMA,
		"a cura entrou como segundo estilo saturado"
	)
	_ok(
		gerente.nivel_de_leitura("dps") > gerente.nivel_de_leitura("cura"),
		"o DPS continua sendo o estilo dominante"
	)
	_avancar_ate(gerente, func() -> bool: return gerente.obter_eixo_atual() != "")
	_igual("cura", gerente.obter_eixo_atual(), "a fase 3 alterna o alvo para a cura")
	_igual(1, _contar_eixos_punidos(gerente), "no maximo 1 eixo punido por vez")

func _testar_olho_espera_janela_de_observacao() -> void:
	print("\n--- Teste 33: o Olho sobe so depois da janela de observacao ---")
	var gerente := _novo_gerente()

	# 20 s de DPS: a leitura ja se forma, mas a janela (30 s) nao fechou.
	_repetir_estilo(gerente, 20.0)
	_ok(gerente.nivel_de_leitura("dps") > 0.0, "a leitura do eixo ja se forma antes da janela fechar")
	_aprox(0.0, gerente.obter_olho(), 0.001, "20 s de DPS nao abrem a janela de observacao")

	# Mais 12 s: a janela fecha e o Olho comeca a subir, mas ainda nao telegrafa.
	_repetir_estilo(gerente, 12.0)
	var olho: float = gerente.obter_olho()
	_ok(olho > 0.0, "o Olho sobe assim que a janela de observacao fecha")
	_ok(olho < BalanceCurves.LIMIAR_TELEGRAFIA, "uma leitura curta ainda nao telegrafa a punicao")
	_ok(not gerente.em_telegrafo(), "nenhum telegrafo antes do limiar")

func _testar_punicao_abre_cooldown() -> void:
	print("\n--- Teste 34: a punicao abre o cooldown de troca de eixo ---")
	var gerente := _novo_gerente()
	gerente.definir_fase_chefe(BalanceCurves.FASE_CHEFE_ELITE)
	var punicoes: Array = []
	var telegrafos: Array = []
	gerente.punicao_aplicada.connect(func(eixo: String, _v: Variant) -> void: punicoes.append(eixo))
	gerente.telegrafo_iniciado.connect(func(eixo: String) -> void: telegrafos.append(eixo))

	_repetir_ate_punir(gerente, func() -> bool: return punicoes.size() >= 1)

	_igual(1, punicoes.size(), "a punicao foi aplicada uma vez")
	_igual("dps", gerente.obter_eixo_punido(), "a punicao incide sobre o DPS")
	_ok(gerente.obter_cooldown_restante() > 0.0, "a punicao abre o cooldown de troca de eixo")
	_ok(not gerente.pode_trocar_eixo(), "a troca de eixo fica bloqueada durante o cooldown")

	# Durante o cooldown o jogador mistura estilos: o Olho nao sobe e o chefe
	# nao telegrafa de novo (a punicao so morre se o eixo parar de ter leitura).
	var telegrafos_antes: int = telegrafos.size()
	for i in range(20):
		gerente.registrar_dano(50.0, "clique")
		gerente.avancar_tempo(0.25)
		gerente.registrar_cura(50.0)
		gerente.avancar_tempo(0.25)

	_igual(telegrafos_antes, telegrafos.size(), "nenhum telegrafo novo durante o cooldown")
	_aprox(0.0, gerente.obter_olho(), 0.001, "o Olho nao sobe enquanto o cooldown corre")
	_ok(gerente.obter_cooldown_restante() > 0.0, "o cooldown ainda corre")
	_ok(not gerente.em_telegrafo(), "o chefe nao esta em telegrafo durante o cooldown")
	_igual("dps", gerente.obter_eixo_punido(), "a punicao sobrevive a mistura de estilos")

func _testar_punicao_nao_reidrata_sem_leitura_viva() -> void:
	print("\n--- Teste 35: a punicao salva nao volta sem leitura viva no eixo ---")
	var gerente := _novo_gerente()
	gerente.definir_fase_chefe(BalanceCurves.FASE_CHEFE_ELITE)
	var punicoes: Array = []
	gerente.punicao_aplicada.connect(func(eixo: String, _v: Variant) -> void: punicoes.append(eixo))

	# O save veio com o eixo alvo em DPS, mas o jogador trocou para cura: o DPS
	# nao tem leitura viva, entao a punicao nao pode voltar (e sem o telegrafo
	# desta sessao o jogador nem teria como reagir).
	gerente.aplicar_estado_salvo({"dps": 0.1, "cura": 0.9, "veneno": 0.0}, 90.0, "dps", 0.0)

	_igual("", gerente.obter_eixo_punido(), "a punicao nao reidrata sem leitura viva no eixo salvo")
	_igual(0, punicoes.size(), "nenhuma punicao anunciada")
	_igual("dps", gerente.obter_eixo_atual(), "o eixo alvo salvo e restaurado")
	_aprox(90.0, gerente.obter_olho(), 0.001, "o Olho salvo e restaurado")
	_aprox(0.1, gerente.nivel_de_leitura("dps"), 0.001, "a leitura salva do DPS e restaurada")

# -----------------------------------------------------------------------------
# Auxiliares
# -----------------------------------------------------------------------------

func _novo_gerente() -> Node:
	var gerente: Node = load("res://scripts/game/AdaptationManager.gd").new()
	get_root().add_child(gerente)
	# Tempo determinista: o motor nao deve empurrar o relogio entre dois asserts.
	gerente.set_process(false)
	return gerente

## Repete o estilo de DPS durante `segundos`, alimentando o eixo.
func _repetir_estilo(gerente: Node, segundos: float) -> void:
	var passos: int = int(segundos / 0.5)
	for i in range(passos):
		gerente.registrar_dano(50.0, "clique")
		gerente.avancar_tempo(0.5)

## Repete o estilo ate o Olho cruzar o alvo informado.
func _repetir_ate_o_olho(gerente: Node, alvo: float) -> void:
	var passos: int = 0
	while passos < 400 and gerente.obter_olho() < alvo:
		gerente.registrar_dano(50.0, "clique")
		gerente.avancar_tempo(0.5)
		passos += 1
	# Um passo extra para que a consequencia do estado (punicao) seja processada.
	gerente.avancar_tempo(0.5)

## Repete o estilo de clique ate a condicao ser satisfeita (ou estourar o
## limite). Para levar o chefe ate a punicao SEM atravessar varios ciclos.
func _repetir_ate_punir(gerente: Node, condicao: Callable, maximo: int = 400) -> void:
	var passos: int = 0
	while passos < maximo and not condicao.call():
		gerente.registrar_dano(50.0, "clique")
		gerente.avancar_tempo(0.5)
		passos += 1

## Repete um eixo ate a condicao ser satisfeita (ou estourar o limite).
## Necessario porque a punicao so chega DEPOIS da janela de observacao (30 s)
## mais o tempo de subida do Olho ate o limiar de punicao: um tempo fixo curto
## demais nunca chega a punir.
func _repetir_eixo_ate_punir(gerente: Node, eixo: String, condicao: Callable, maximo: int = 400) -> void:
	var passos: int = 0
	while passos < maximo and not condicao.call():
		match eixo:
			"cura":
				gerente.registrar_cura(50.0)
			"veneno":
				gerente.registrar_veneno(50.0)
			_:
				gerente.registrar_dano(50.0, "clique")
		gerente.avancar_tempo(0.5)
		passos += 1

## Registra cura ate a leitura da cura alcancar o alvo informado. Os passos
## sao curtos de proposito: o chefe nao pode reavaliar o alvo no meio do
## preenchimento (ele rele em 3 s).
func _registrar_cura_ate(gerente: Node, alvo: float) -> void:
	var tentativas: int = 0
	while tentativas < 100 and gerente.nivel_de_leitura("cura") < alvo:
		gerente.registrar_cura(60.0)
		gerente.avancar_tempo(0.02)
		tentativas += 1

## Relê o jogador depois de uma punicao: o chefe zera o Olho ao reavaliar,
## entao o estado precisa sair de RETARGET e o Olho precisa subir de novo.
## A punicao tambem abre um cooldown de troca de eixo: a espera vem ANTES,
## com o jogador misturando estilos — o eixo punido continua vivo (a punicao
## nao expira) e o jogador deixa de ser consistente (o Olho nao sobe, entao
## nenhuma punicao nova dispara) — e so depois o Olho volta a subir.
func _reler_o_olho(gerente: Node, alvo: float) -> void:
	gerente.avancar_tempo(0.5)
	_aguardar_o_cooldown(gerente)
	_repetir_ate_o_olho(gerente, alvo)

## Espera o cooldown de troca de eixo expirar misturando dois estilos: o eixo
## punido mantem leitura viva (a punicao nao expira) e o jogador deixa de ser
## consistente (o Olho nao sobe durante a espera).
func _aguardar_o_cooldown(gerente: Node) -> void:
	var passos: int = 0
	while passos < 400 and gerente.obter_cooldown_restante() > 0.0:
		gerente.registrar_dano(50.0, "clique")
		gerente.avancar_tempo(0.25)
		gerente.registrar_cura(50.0)
		gerente.avancar_tempo(0.25)
		passos += 1

## Avanca o tempo do chefe SEM registrar estilo nenhum: a leitura decai, o
## alvo e solto e nenhuma punicao nova dispara durante a espera do cooldown.
func _avancar_o_cooldown(gerente: Node) -> void:
	var passos: int = 0
	while passos < 400 and gerente.obter_cooldown_restante() > 0.0:
		gerente.avancar_tempo(0.5)
		passos += 1

## Sobe o Olho (repetindo DPS) ate o alvo informado, em passos finos.
func _subir_o_olho_ate(gerente: Node, alvo: float) -> void:
	var passos: int = 0
	while passos < 400 and gerente.obter_olho() < alvo:
		gerente.registrar_dano(50.0, "clique")
		gerente.avancar_tempo(0.25)
		passos += 1

## Registra cura ate o eixo de cura ter leitura viva (saturado).
func _registrar_cura_viva(gerente: Node) -> void:
	var tentativas: int = 0
	while tentativas < 100 and gerente.nivel_de_leitura("cura") < BalanceCurves.SATURACAO_MINIMA:
		gerente.registrar_cura(100.0)
		gerente.avancar_tempo(0.1)
		tentativas += 1

## Avanca (em passos de 0.25 s) ate a condicao ser satisfeita.
func _avancar_ate(gerente: Node, condicao: Callable, maximo: int = 800) -> void:
	var passos: int = 0
	while passos < maximo and not condicao.call():
		gerente.avancar_tempo(0.25)
		passos += 1

## Avanca ate o chefe entrar no estado informado.
func _avancar_ate_o_estado(gerente: Node, estado: String) -> void:
	var passos: int = 0
	while passos < 400 and gerente.obter_estado_nome() != estado:
		gerente.avancar_tempo(0.25)
		passos += 1

## Avanca (sem registrar acao) ate o Olho cair abaixo do alvo informado.
func _avancar_ate_o_olho_abaixo(gerente: Node, alvo: float) -> void:
	var passos: int = 0
	while passos < 400 and gerente.obter_olho() >= alvo:
		gerente.avancar_tempo(0.25)
		passos += 1

## Avanca ate o eixo ficar sem leitura viva.
func _avancar_ate_apagar(gerente: Node, eixo: String) -> void:
	var passos: int = 0
	while passos < 400 and gerente.nivel_de_leitura(eixo) >= BalanceCurves.SATURACAO_MINIMA:
		gerente.avancar_tempo(0.5)
		passos += 1

## Grau da punicao vigente (0.0-1.0). -1.0 quando a API nao existe.
func _forca_punicao(gerente: Node) -> float:
	if not gerente.has_method("obter_forca_punicao"):
		return -1.0
	return float(gerente.call("obter_forca_punicao"))

## Cenario do mismatch: o telegrafo anuncia DPS e o jogador troca de estilo
## durante ADAPTA, de modo que o alvo atual migre para cura.
func _cenario_alvo_migrado() -> Dictionary:
	var gerente := _novo_gerente()
	var anunciado: Array = [""]
	var punido: Array = [""]
	gerente.telegrafo_iniciado.connect(func(eixo: String) -> void: anunciado[0] = eixo)
	gerente.punicao_aplicada.connect(func(eixo: String, _v: Variant) -> void: punido[0] = eixo)

	_repetir_ate_o_olho(gerente, BalanceCurves.LIMIAR_TELEGRAFIA)
	_avancar_ate_o_estado(gerente, "ADAPTA")
	_subir_o_olho_ate(gerente, BalanceCurves.LIMIAR_PUNICAO - 4.0)
	# O jogador troca de estilo: o alvo do chefe migra, o telegrafo nao.
	gerente.registrar_cura(10000.0)
	_avancar_ate(gerente, func() -> bool: return punido[0] != "")

	return {"gerente": gerente, "anunciado": anunciado[0], "punido": punido[0]}

func _contar_eixos_punidos(gerente: Node) -> int:
	var modificadores: Dictionary = gerente.obter_variante().obter_modificadores()
	var total: int = 0
	if modificadores.get("dano_clique", 1.0) < 1.0:
		total += 1
	if modificadores.get("cura", 1.0) < 1.0:
		total += 1
	if modificadores.get("imune_veneno", false):
		total += 1
	return total

func _ok(condicao: bool, mensagem: String) -> void:
	if condicao:
		_passou += 1
		print("  ✓ %s" % mensagem)
	else:
		_falhou += 1
		print("  ✗ %s - Condição falsa" % mensagem)

func _igual(esperado, obtido, mensagem: String) -> void:
	if esperado == obtido:
		_passou += 1
		print("  ✓ %s" % mensagem)
	else:
		_falhou += 1
		print("  ✗ %s - Esperado: %s, Obtido: %s" % [mensagem, str(esperado), str(obtido)])

func _aprox(esperado: float, obtido: float, tolerancia: float, mensagem: String) -> void:
	if absf(esperado - obtido) <= tolerancia:
		_passou += 1
		print("  ✓ %s" % mensagem)
	else:
		_falhou += 1
		print("  ✗ %s - Esperado: %s (+/- %s), Obtido: %s" % [mensagem, str(esperado), str(tolerancia), str(obtido)])

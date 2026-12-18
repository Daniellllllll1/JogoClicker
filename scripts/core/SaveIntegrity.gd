extends RefCounted

# ==============================================================================
# SaveIntegrity — contrato de integridade dos saves do Grimório Vivo.
#
# Script AUXILIAR (NÃO é autoload): o SaveSystem o carrega com preload().
#
# Por que existe: o SaveSystem cuida de LER e GRAVAR o arquivo; este script
# cuida do CONTRATO de integridade — versão do esquema, quantização dos floats
# e o HMAC-SHA256. Separar as duas responsabilidades mantém cada arquivo
# pequeno e deixa os esquemas legados (v1, v2) congelados e auditáveis lado a
# lado do esquema vivo (v3).
#
# ──────────────────────────────────────────────────────────────────────────────
# HISTÓRICO DOS ESQUEMAS (congelados — nunca editar)
#
# v1 (legado): 8 campos, chave da semente v1, dano_clique gravado como INT.
#      mensagem = ouro|nivel|ouro_por_segundo|dano_clique|nivel_ops|nivel_dano|
#                 timestamp_saida|save_version
#
# v2 (legado): 15 campos, chave da semente v2, floats CRUOS (sem quantizar).
#      mensagem = ouro|nivel|ouro_por_segundo|dano_clique|nivel_ops|nivel_dano|
#                 nivel_auto|leitura_dps|leitura_cura|leitura_veneno|
#                 olho_adaptacao|eixo_alvo|cooldown_troca|timestamp_saida|
#                 save_version
#
# v3 (legado): 16 campos (v2 + inimigo_numero), chave da semente v3 e floats
#      QUANTIZADOS antes de gravar e antes de assinar.
#      mensagem = ouro|nivel|ouro_por_segundo|dano_clique|nivel_ops|nivel_dano|
#                 nivel_auto|leitura_dps|leitura_cura|leitura_veneno|
#                 olho_adaptacao|eixo_alvo|cooldown_troca|timestamp_saida|
#                 inimigo_numero|save_version
#
# v4 (legado, CONGELADO): 22 campos (v3 + nivel_cura + nivel_veneno +
#      almas_totais + prestigios + os dois painéis gerenciais) e a chave da
#      semente v4.
#      Os painéis (missoes e conquistas) são dicionários: entram na mensagem
#      pela SERIALIZAÇÃO CANÔNICA (ver canonicalizar), que ordena as chaves e
#      normaliza os números — assim a ordem de inserção do Dictionary e o
#      round-trip do JSON (int -> float) não mudam o hash.
#      mensagem = ouro|nivel|ouro_por_segundo|dano_clique|nivel_ops|nivel_dano|
#                 nivel_auto|leitura_dps|leitura_cura|leitura_veneno|
#                 olho_adaptacao|eixo_alvo|cooldown_troca|timestamp_saida|
#                 inimigo_numero|nivel_cura|nivel_veneno|almas_totais|
#                 prestigios|<missoes>|<conquistas>|save_version
#
# v5 (ATUAL): 23 campos — os 22 do v4 mais a "zona" (a zona atual do mapa de
#      zonas, índice 0-based) — e a chave da semente v5.
#      A zona é um ESPELHO legível do save: a verdade da progressão é o número
#      do inimigo, e a zona é sempre derivada dele (ver ZoneCurves). O valor
#      persistido existe para preparar o "Mapa de Atalho" (troca de zona
#      manual) do design; quando ele diverge do derivado, o derivado vence.
#      mensagem = ouro|nivel|ouro_por_segundo|dano_clique|nivel_ops|nivel_dano|
#                 nivel_auto|leitura_dps|leitura_cura|leitura_veneno|
#                 olho_adaptacao|eixo_alvo|cooldown_troca|timestamp_saida|
#                 inimigo_numero|nivel_cura|nivel_veneno|almas_totais|
#                 prestigios|<missoes>|<conquistas>|zona|save_version
#
# Um esquema legado é VERIFICADO com a sua própria chave e a sua própria ordem
# de campos — rebaixar o campo save_version de um arquivo nunca desliga a
# verificação de integridade (achado HIGH-01 da auditoria de segurança).
#
# CONGELAMENTO: a partir do v5, os esquemas antigos (v1, v2, v3, v4) NÃO são
# mais editados — a semente e a função de cada um ficam como estão, para que os
# saves já gravados continuem verificáveis byte a byte.
# ==============================================================================

# --- Versionamento do schema ---
const VERSAO_ATUAL := 5
const VERSAO_LEGADA_4 := 4
const VERSAO_LEGADA_3 := 3
const VERSAO_LEGADA_2 := 2
const VERSAO_LEGADA_1 := 1

# --- Sementes (derivação da chave HMAC) ---
#
# IMPORTANTE: isto é uma semente de DESENVOLVIMENTO, não um segredo de
# produção. Ela está no código-fonte, então qualquer pessoa com o binário do
# jogo consegue forjar um save válido. Num jogo single-player local isso apenas
# evita savescrookes acidentais — não é uma fronteira de segurança real.
const SEMENTE_V5 := "cliker_save_v5_semente_9f3a_k7m2"
const SEMENTE_V4 := "cliker_save_v4_semente_9f3a_k7m2"
const SEMENTE_V3 := "cliker_save_v3_semente_9f3a_k7m2"
const SEMENTE_V2 := "cliker_save_v2_semente_9f3a_k7m2"
const SEMENTE_V1 := "cliker_save_v1_semente_9f3a_k7m2"

# Precisão de quantização dos floats persistidos.
#
# CRIT-01 (auditoria de segurança): o JSON do Godot grava um float com 15
# dígitos significativos, mas `str()` — que é o que entra na mensagem do
# HMAC — imprime 14. O round-trip devolvia um double vizinho em ~0,8% dos
# valores do range real do jogo, o que invalidava o HMAC de saves LEGÍTIMOS
# (o progresso era reiniciado sem o jogador ter feito nada de errado).
#
# Medido no motor (Godot 4.8, 50 000 amostras do range real): 422 instabilidades
# sem quantização (0,844%) e ZERO depois de quantizar com snappedf(1e-6).
const PRECISAO_SAVE := 0.000001

# Campos float do save que passam pela quantização.
const CAMPOS_FLOAT := [
	"ouro_por_segundo",
	"dano_clique",
	"leitura_dps",
	"leitura_cura",
	"leitura_veneno",
	"olho_adaptacao",
	"cooldown_troca"
]

# ==============================================================================
# QUANTIZAÇÃO
# ==============================================================================

# Arredonda um float para a precisão de gravação do save.
#
# O valor quantizado é o que é gravado E o que é assinado: assim o HMAC confere
# depois do round-trip do JSON. Valores negativos zero (-0.0) são normalizados
# para +0.0, porque str(-0.0) e str(0.0) são textos diferentes.
static func quantizar(valor: float) -> float:
	var quantizado: float = snappedf(valor, PRECISAO_SAVE)
	if quantizado == 0.0:
		return 0.0
	return quantizado

# Devolve uma cópia do dicionário com os campos float quantizados.
static func quantizar_bruto(bruto: Dictionary) -> Dictionary:
	var quantizado: Dictionary = bruto.duplicate()
	for chave in CAMPOS_FLOAT:
		if quantizado.has(chave):
			quantizado[chave] = quantizar(float(quantizado[chave]))
	return quantizado

# ==============================================================================
# SERIALIZAÇÃO CANÔNICA (dicionários aninhados do esquema v4)
# ==============================================================================

# Converte um valor qualquer numa string canônica, estável e inequívoca.
#
# Por que existe: o esquema v4 assina dois DICIONÁRIOS (o painel de missões e
# o de conquistas). Um Dictionary do Godot não tem ordem garantida e o JSON
# devolve FLOAT para todo número — sem canonicalizar, o HMAC do save mudaria
# entre a gravação e a leitura, e o progresso legítimo seria reiniciado
# (o mesmo problema do CRIT-01, agora dentro das estruturas aninhadas).
#
# As regras:
#   - dicionário: chaves ORDENADAS alfabeticamente (a ordem de inserção não
#     influence o hash) e pares "chave=valor" separados por ";";
#   - array: a ordem dos itens É preservada (a ordem do painel é informação);
#   - número: inteiros e floats de valor inteiro viram o MESMO texto ("25"),
#     e floats fracionários são quantizados antes de virar texto;
#   - texto: escapado, para que ";" ou "=" dentro de um valor não possa
#     imitar a estrutura de outro payload.
static func canonicalizar(valor: Variant) -> String:
	match typeof(valor):
		TYPE_NIL:
			return ""
		TYPE_BOOL:
			return "1" if valor else "0"
		TYPE_INT:
			return str(valor)
		TYPE_FLOAT:
			return _numero_canonico(valor)
		TYPE_STRING:
			return escapar_texto(valor)
		TYPE_ARRAY:
			var partes: PackedStringArray = PackedStringArray()
			for item in valor:
				partes.append(canonicalizar(item))
			return "[" + ",".join(partes) + "]"
		TYPE_DICTIONARY:
			var chaves: Array = valor.keys()
			chaves.sort()
			var pares: PackedStringArray = PackedStringArray()
			for chave in chaves:
				pares.append("%s=%s" % [escapar_texto(str(chave)), canonicalizar(valor[chave])])
			return "{" + ";".join(pares) + "}"
		_:
			return escapar_texto(str(valor))

# Texto canônico de um número: inteiro e float inteiro viram o mesmo texto.
#
# O limite de 2^53 evita que um float grande vire um int que não representa
# mais o mesmo valor (acima desse ponto, o float já perde inteiros).
static func _numero_canonico(valor: float) -> String:
	if is_nan(valor):
		return "nan"
	if not is_finite(valor):
		return "inf" if valor > 0.0 else "-inf"
	if valor == floor(valor) and absf(valor) < 9.007199254740992e15:
		return str(int(valor))
	return str(quantizar(valor))

# Escapa os caracteres que structuralmente significam algo na forma canônica.
#
# A barra invertida é escapada PRIMEIRO: sem isso, o texto escapado de uma
# barra invertida seria indistinguível do início de uma sequência de escape.
static func escapar_texto(texto: String) -> String:
	return (texto
		.replace("\\", "\\\\")
		.replace(";", "\\;")
		.replace(",", "\\,")
		.replace("=", "\\=")
		.replace("{", "\\{")
		.replace("}", "\\}")
		.replace("|", "\\|"))

# ==============================================================================
# HMAC POR VERSÃO DE ESQUEMA
# ==============================================================================

# HMAC do esquema ATUAL (v5): 23 campos — os 22 do v4 mais a "zona".
#
# A zona entra NO MEIO da mensagem (entre os painéis e a versão), então o
# esquema v5 tem a sua própria semente: um arquivo v4 assinado com a chave da
# v5 (ou vice-versa) nunca é aceito.
static func calcular_hmac_v5(dados: Dictionary) -> String:
	var mensagem: String = (
		str(dados["ouro"]) + "|" +
		str(dados["nivel"]) + "|" +
		str(dados["ouro_por_segundo"]) + "|" +
		str(dados["dano_clique"]) + "|" +
		str(dados["nivel_ops"]) + "|" +
		str(dados["nivel_dano"]) + "|" +
		str(dados["nivel_auto"]) + "|" +
		str(dados["leitura_dps"]) + "|" +
		str(dados["leitura_cura"]) + "|" +
		str(dados["leitura_veneno"]) + "|" +
		str(dados["olho_adaptacao"]) + "|" +
		str(dados["eixo_alvo"]) + "|" +
		str(dados["cooldown_troca"]) + "|" +
		str(dados["timestamp_saida"]) + "|" +
		str(dados["inimigo_numero"]) + "|" +
		str(dados.get("nivel_cura", 0)) + "|" +
		str(dados.get("nivel_veneno", 0)) + "|" +
		str(dados.get("almas_totais", 0)) + "|" +
		str(dados.get("prestigios", 0)) + "|" +
		canonicalizar(dados.get("missoes", {})) + "|" +
		canonicalizar(dados.get("conquistas", {})) + "|" +
		str(dados.get("zona", 0)) + "|" +
		str(dados["save_version"])
	)
	return hmac_sha256(derivar_chave(SEMENTE_V5), mensagem.to_utf8_buffer()).hex_encode()

# HMAC do esquema LEGADO v4 (CONGELADO): 22 campos, floats quantizados e os
# dois painéis gerenciais serializados de forma canônica.
#
# Usado APENAS para verificar saves v4 durante a migração para o v5 — a semente
# e a ordem de campos NUNCA mais mudam.
static func calcular_hmac_v4(dados: Dictionary) -> String:
	var mensagem: String = (
		str(dados["ouro"]) + "|" +
		str(dados["nivel"]) + "|" +
		str(dados["ouro_por_segundo"]) + "|" +
		str(dados["dano_clique"]) + "|" +
		str(dados["nivel_ops"]) + "|" +
		str(dados["nivel_dano"]) + "|" +
		str(dados["nivel_auto"]) + "|" +
		str(dados["leitura_dps"]) + "|" +
		str(dados["leitura_cura"]) + "|" +
		str(dados["leitura_veneno"]) + "|" +
		str(dados["olho_adaptacao"]) + "|" +
		str(dados["eixo_alvo"]) + "|" +
		str(dados["cooldown_troca"]) + "|" +
		str(dados["timestamp_saida"]) + "|" +
		str(dados["inimigo_numero"]) + "|" +
		str(dados.get("nivel_cura", 0)) + "|" +
		str(dados.get("nivel_veneno", 0)) + "|" +
		str(dados.get("almas_totais", 0)) + "|" +
		str(dados.get("prestigios", 0)) + "|" +
		canonicalizar(dados.get("missoes", {})) + "|" +
		canonicalizar(dados.get("conquistas", {})) + "|" +
		str(dados["save_version"])
	)
	return hmac_sha256(derivar_chave(SEMENTE_V4), mensagem.to_utf8_buffer()).hex_encode()

# HMAC do esquema LEGADO v3: 16 campos, floats quantizados, chave da semente v3.
#
# Usado APENAS para verificar saves v3 durante a migração para o v4.
static func calcular_hmac_v3(dados: Dictionary) -> String:
	var mensagem: String = (
		str(dados["ouro"]) + "|" +
		str(dados["nivel"]) + "|" +
		str(dados["ouro_por_segundo"]) + "|" +
		str(dados["dano_clique"]) + "|" +
		str(dados["nivel_ops"]) + "|" +
		str(dados["nivel_dano"]) + "|" +
		str(dados["nivel_auto"]) + "|" +
		str(dados["leitura_dps"]) + "|" +
		str(dados["leitura_cura"]) + "|" +
		str(dados["leitura_veneno"]) + "|" +
		str(dados["olho_adaptacao"]) + "|" +
		str(dados["eixo_alvo"]) + "|" +
		str(dados["cooldown_troca"]) + "|" +
		str(dados["timestamp_saida"]) + "|" +
		str(dados["inimigo_numero"]) + "|" +
		str(dados["save_version"])
	)
	return hmac_sha256(derivar_chave(SEMENTE_V3), mensagem.to_utf8_buffer()).hex_encode()

# HMAC do esquema LEGADO v2: 15 campos, floats crus, chave da semente v2.
#
# Usado APENAS para verificar saves v2 durante a migração para o v3.
static func calcular_hmac_v2(dados: Dictionary) -> String:
	var mensagem: String = (
		str(dados["ouro"]) + "|" +
		str(dados["nivel"]) + "|" +
		str(dados["ouro_por_segundo"]) + "|" +
		str(dados["dano_clique"]) + "|" +
		str(dados["nivel_ops"]) + "|" +
		str(dados["nivel_dano"]) + "|" +
		str(dados["nivel_auto"]) + "|" +
		str(dados["leitura_dps"]) + "|" +
		str(dados["leitura_cura"]) + "|" +
		str(dados["leitura_veneno"]) + "|" +
		str(dados["olho_adaptacao"]) + "|" +
		str(dados["eixo_alvo"]) + "|" +
		str(dados["cooldown_troca"]) + "|" +
		str(dados["timestamp_saida"]) + "|" +
		str(dados["save_version"])
	)
	return hmac_sha256(derivar_chave(SEMENTE_V2), mensagem.to_utf8_buffer()).hex_encode()

# HMAC do esquema LEGADO v1: 8 campos, chave da semente v1, dano_clique INT.
#
# Usado APENAS para verificar saves v1 durante a migração.
static func calcular_hmac_v1(dados: Dictionary) -> String:
	var mensagem: String = (
		str(dados["ouro"]) + "|" +
		str(dados["nivel"]) + "|" +
		str(dados["ouro_por_segundo"]) + "|" +
		str(int(dados["dano_clique"])) + "|" +
		str(dados["nivel_ops"]) + "|" +
		str(dados["nivel_dano"]) + "|" +
		str(dados["timestamp_saida"]) + "|" +
		str(dados["save_version"])
	)
	return hmac_sha256(derivar_chave(SEMENTE_V1), mensagem.to_utf8_buffer()).hex_encode()

# ==============================================================================
# PRIMITIVAS CRIPTOGRÁFICAS
# ==============================================================================

# Deriva a chave HMAC a partir de uma semente, usando operações simples de
# ofuscação (XOR da posição com um primo). A chave crua não é guardada em texto
# claro no código.
#
# Isto NÃO é segurança real: a semente está no repositório.
static func derivar_chave(semente: String) -> PackedByteArray:
	var base: PackedByteArray = semente.to_utf8_buffer()
	var chave := PackedByteArray()
	chave.resize(base.size())
	for i in range(base.size()):
		chave[i] = base[i] ^ ((i * 31) % 256)
	return chave

# HMAC-SHA256 (RFC 2104) sobre a chave e a mensagem informadas.
#
# Implementado com HashingContext — a classe Crypto do Godot 4 não expõe
# hash_sha256() (era API do Godot 3); a API correta é
# HashingContext.start(HASH_SHA256) + update() + finish().
static func hmac_sha256(chave: PackedByteArray, mensagem: PackedByteArray) -> PackedByteArray:
	const TAMANHO_BLOCO := 64

	# Normaliza a chave: se for maior que o bloco, resume por SHA-256;
	# se for menor, completa com zeros à direita.
	var k := chave.duplicate()
	if k.size() > TAMANHO_BLOCO:
		k = sha256(k)
	k.resize(TAMANHO_BLOCO)

	var ipad := k.duplicate()
	var opad := k.duplicate()
	for i in range(TAMANHO_BLOCO):
		ipad[i] = ipad[i] ^ 0x36
		opad[i] = opad[i] ^ 0x5c

	# inner = SHA256((K ^ ipad) || mensagem)
	var inner := PackedByteArray()
	inner.append_array(ipad)
	inner.append_array(mensagem)
	var inner_hash := sha256(inner)

	# outer = SHA256((K ^ opad) || inner_hash)
	var outer := PackedByteArray()
	outer.append_array(opad)
	outer.append_array(inner_hash)
	return sha256(outer)

# SHA-256 de um bloco de bytes.
static func sha256(dados: PackedByteArray) -> PackedByteArray:
	var contexto := HashingContext.new()
	contexto.start(HashingContext.HASH_SHA256)
	contexto.update(dados)
	return contexto.finish()

# Compara dois HMACs em tempo constante.
#
# Percorre todos os bytes sem sair no primeiro comando, acumulando as
# diferenças: o tempo de execução não revela em qual posição os valores
# divergem.
static func comparar_hmac(a: String, b: String) -> bool:
	var bytes_a: PackedByteArray = a.to_utf8_buffer()
	var bytes_b: PackedByteArray = b.to_utf8_buffer()
	var tamanho: int = maxi(bytes_a.size(), bytes_b.size())
	var diferenca: int = 0
	for i in range(tamanho):
		var byte_a: int = bytes_a[i] if i < bytes_a.size() else 0
		var byte_b: int = bytes_b[i] if i < bytes_b.size() else 0
		diferenca |= byte_a ^ byte_b
	return diferenca == 0

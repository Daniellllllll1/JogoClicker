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
# v3 (atual): 16 campos (v2 + inimigo_numero), chave da semente v3 e floats
#      QUANTIZADOS antes de gravar e antes de assinar.
#      mensagem = ouro|nivel|ouro_por_segundo|dano_clique|nivel_ops|nivel_dano|
#                 nivel_auto|leitura_dps|leitura_cura|leitura_veneno|
#                 olho_adaptacao|eixo_alvo|cooldown_troca|timestamp_saida|
#                 inimigo_numero|save_version
#
# Um esquema legado é VERIFICADO com a sua própria chave e a sua própria ordem
# de campos — rebaixar o campo save_version de um arquivo nunca desliga a
# verificação de integridade (achado HIGH-01 da auditoria de segurança).
# ==============================================================================

# --- Versionamento do schema ---
const VERSAO_ATUAL := 3
const VERSAO_LEGADA_2 := 2
const VERSAO_LEGADA_1 := 1

# --- Sementes (derivação da chave HMAC) ---
#
# IMPORTANTE: isto é uma semente de DESENVOLVIMENTO, não um segredo de
# produção. Ela está no código-fonte, então qualquer pessoa com o binário do
# jogo consegue forjar um save válido. Num jogo single-player local isso apenas
# evita savescrookes acidentais — não é uma fronteira de segurança real.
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
# HMAC POR VERSÃO DE ESQUEMA
# ==============================================================================

# HMAC do esquema ATUAL (v3): 16 campos, floats quantizados.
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

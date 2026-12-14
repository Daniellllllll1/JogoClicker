extends Node

class_name SaveSystem

# Caminho do arquivo de save no diretório de dados do usuário (Windows: %APPDATA%)
const SAVE_PATH := "user://save.json"

# Estado persistente do jogo
var ouro: int = 0
var nivel: int = 1
var ouro_por_segundo: float = 1.0
var timestamp_saida: int = 0

# B-01: dano por clique persistido para não resetar para 1 ao recarregar
var dano_clique: int = 1

# B-04: níveis de upgrade persistidos entre sessões
var nivel_ops: int = 0
var nivel_dano: int = 0

# B-07: versionamento do save para validação de integridade
var save_version: int = 1

# Carrega o save automaticamente quando o singleton é instanciado pelo Godot
func _ready() -> void:
	carregar()

# Salva o estado atual em user://save.json
func salvar() -> void:
	var dados = {
		"ouro": ouro,
		"nivel": nivel,
		"ouro_por_segundo": ouro_por_segundo,
		"timestamp_saida": timestamp_saida,
		# B-01
		"dano_clique": dano_clique,
		# B-04
		"nivel_ops": nivel_ops,
		"nivel_dano": nivel_dano,
		# B-07
		"save_version": save_version
	}
	var arquivo = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if arquivo:
		arquivo.store_string(JSON.stringify(dados))
		arquivo.close()

# Carrega o estado salvo. Se não houver arquivo, mantém os valores padrão.
func carregar() -> void:
	var arquivo = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if arquivo:
		var conteudo = arquivo.get_as_text()
		arquivo.close()
		var dados = JSON.parse_string(conteudo)
		if dados:
			ouro = int(dados.get("ouro", 0))
			nivel = int(dados.get("nivel", 1))
			ouro_por_segundo = float(dados.get("ouro_por_segundo", 1.0))
			timestamp_saida = int(dados.get("timestamp_saida", 0))
			# B-01
			dano_clique = int(dados.get("dano_clique", 1))
			# B-04
			nivel_ops = int(dados.get("nivel_ops", 0))
			nivel_dano = int(dados.get("nivel_dano", 0))
			# B-07
			var versao = int(dados.get("save_version", 0))

			# B-07: validação de sanidade dos dados carregados
			var dados_validos: bool = true
			if ouro < 0:
				dados_validos = false
				ouro = 0
				push_warning("SaveSystem: ouro negativo detectado, corrigido para 0")
			if nivel < 1:
				dados_validos = false
				nivel = 1
				push_warning("SaveSystem: nivel invalido detectado, corrigido para 1")
			if ouro_por_segundo <= 0:
				dados_validos = false
				ouro_por_segundo = 1.0
				push_warning("SaveSystem: ouro_por_segundo invalido detectado, corrigido para 1.0")
			if dano_clique < 1:
				dano_clique = 1
				push_warning("SaveSystem: dano_clique invalido detectado, corrigido para 1")
			if timestamp_saida < 0:
				dados_validos = false
				timestamp_saida = 0
				push_warning("SaveSystem: timestamp_saida invalido detectado, corrigido para 0")

			if versao != save_version:
				push_warning("SaveSystem: versao do save nao confere (salvo: %d, atual: %d)" % [versao, save_version])

			if not dados_validos:
				push_warning("SaveSystem: dados invalidos detectados, valores padrao aplicados aos campos corrompidos")

# Reseta todo o progresso e remove o arquivo de save (B-08)
func resetar() -> void:
	ouro = 0
	nivel = 1
	ouro_por_segundo = 1.0
	timestamp_saida = 0
	# B-01 / B-04
	dano_clique = 1
	nivel_ops = 0
	nivel_dano = 0
	# B-07
	save_version = 1

	# B-08: remove o arquivo completamente em vez de apenas truncar
	var dir = DirAccess.open("user://")
	if dir:
		dir.remove(SAVE_PATH)

	# Recria o arquivo com valores padrao
	salvar()

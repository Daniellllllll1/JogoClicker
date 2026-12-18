class_name AchievementCurves
extends RefCounted

const VERSAO: int = 1
const NIVEL_INICIAL: int = 1
const MAX_CONTADOR: int = 9223372036854775807
const PREFIXO_STEAM: String = "ACH_"

const CATALOGO := [
	{
		"id": "primeiro_clique", "titulo": "A primeira marca",
		"descricao": "Faça seu primeiro clique.",
		"tipo": "cliques", "alvo": 1, "recompensa_ouro": 25
	},
	{
		"id": "cem_cliques", "titulo": "Ritmo de combate",
		"descricao": "Faça 100 cliques.",
		"tipo": "cliques", "alvo": 100, "recompensa_ouro": 60
	},
	{
		"id": "mil_cliques", "titulo": "Punho de ferro",
		"descricao": "Faça 1.000 cliques.",
		"tipo": "cliques", "alvo": 1000, "recompensa_ouro": 150
	},
	{
		"id": "dez_milhares_cliques", "titulo": "Dez mil cicatrizes",
		"descricao": "Faça 10.000 cliques.",
		"tipo": "cliques", "alvo": 10000, "recompensa_ouro": 400
	},
	{
		"id": "primeiro_abate", "titulo": "Primeiro sangue",
		"descricao": "Derrote seu primeiro inimigo.",
		"tipo": "abates", "alvo": 1, "recompensa_ouro": 25
	},
	{
		"id": "cem_abates", "titulo": "Caçador de sombras",
		"descricao": "Derrote 100 inimigos.",
		"tipo": "abates", "alvo": 100, "recompensa_ouro": 80
	},
	{
		"id": "mil_abates", "titulo": "O milésimo nome",
		"descricao": "Derrote 1.000 inimigos.",
		"tipo": "abates", "alvo": 1000, "recompensa_ouro": 200
	},
	{
		"id": "ouro_mil", "titulo": "Bolsa cheia",
		"descricao": "Ganhe 1.000 de ouro ao longo da carreira.",
		"tipo": "ouro", "alvo": 1000, "recompensa_ouro": 60
	},
	{
		"id": "ouro_cem_mil", "titulo": "Tesouro do grimório",
		"descricao": "Ganhe 100.000 de ouro ao longo da carreira.",
		"tipo": "ouro", "alvo": 100000, "recompensa_ouro": 250
	},
	{
		"id": "nivel_dez", "titulo": "Aprendiz das runas",
		"descricao": "Alcance o nível 10.",
		"tipo": "nivel", "alvo": 10, "recompensa_ouro": 80
	},
	{
		"id": "nivel_cinquenta", "titulo": "Mestre das runas",
		"descricao": "Alcance o nível 50.",
		"tipo": "nivel", "alvo": 50, "recompensa_ouro": 250
	},
	{
		"id": "primeiro_chefe", "titulo": "Queda do guardião",
		"descricao": "Derrote seu primeiro chefe.",
		"tipo": "chefe", "alvo": 1, "recompensa_ouro": 120
	},
	{
		"id": "dez_chefes", "titulo": "Quebra-coroas",
		"descricao": "Derrote 10 chefes.",
		"tipo": "chefe", "alvo": 10, "recompensa_ouro": 300
	},
	{
		"id": "primeira_cura", "titulo": "Fôlego renovado",
		"descricao": "Use uma cura.",
		"tipo": "curas", "alvo": 1, "recompensa_ouro": 25
	},
	{
		"id": "cem_curas", "titulo": "Cem preces",
		"descricao": "Use 100 curas.",
		"tipo": "curas", "alvo": 100, "recompensa_ouro": 80
	},
	{
		"id": "primeiro_veneno", "titulo": "Gota amarga",
		"descricao": "Aplique veneno pela primeira vez.",
		"tipo": "veneno", "alvo": 1, "recompensa_ouro": 25
	},
	{
		"id": "primeiro_prestigio", "titulo": "Página virada",
		"descricao": "Faça seu primeiro prestígio.",
		"tipo": "prestigio", "alvo": 1, "recompensa_ouro": 200
	},
	{
		"id": "cinco_prestigios", "titulo": "Cinco vidas",
		"descricao": "Faça 5 prestígios.",
		"tipo": "prestigio", "alvo": 5, "recompensa_ouro": 500
	},
	{
		"id": "almas_dez", "titulo": "Coro das almas",
		"descricao": "Colete 10 Almas.",
		"tipo": "almas", "alvo": 10, "recompensa_ouro": 150
	},
	{
		"id": "punicao_primeira", "titulo": "O olho desperta",
		"descricao": "Receba a primeira punição do inimigo adaptativo.",
		"tipo": "punicao", "alvo": 1, "recompensa_ouro": 100
	},
]

# Recompensa em ouro de uma conquista pelo id (0 quando o id não existe).
#
# Existe para que chamadores (HUD, testes, tela de conquistas) não repitam o
# número do prêmio: o catálogo é a fonte única de verdade.
static func recompensa_por_id(id: String) -> int:
	for item in CATALOGO:
		if String(item.get("id", "")) == id:
			return int(item.get("recompensa_ouro", 0))
	return 0

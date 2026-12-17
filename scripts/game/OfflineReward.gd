extends Node

class_name OfflineReward

# Este script não exige nós específicos na cena.
# Calcula a recompensa obtida enquanto o jogo esteve fechado.

# Limite máximo de tempo offline considerado para recompensa (24 horas em segundos)
const SEGUNDOS_MAXIMOS_OFFLINE: int = 86400
# Fator de eficiência da produção offline (80% da produção normal)
const FATOR_EFICIENCIA_OFFLINE: float = 0.8

# Calcula a recompensa em ouro baseada no timestamp de saída vs tempo atual
# B-02: ouro_por_segundo recebe o valor real do jogador (inclui upgrades comprados), default 1.0 para compatibilidade.
# B-06: agora permite injeção de tempo para testes determinísticos; quando 0, usa o tempo do sistema.
func calcular_recompensa(timestamp_saida: int, ouro_por_segundo: float = 1.0, agora: int = 0) -> int:
	# Se agora não foi injetado (0), obtém o tempo real do sistema.
	var tempo_atual: int = agora if agora != 0 else Time.get_unix_time_from_system()

	# Se o timestamp for inválido ou futuro, não há recompensa
	if tempo_atual <= timestamp_saida:
		return 0

	var segundos_offline: int = tempo_atual - timestamp_saida

	# Limita o tempo offline ao máximo configurado
	if segundos_offline > SEGUNDOS_MAXIMOS_OFFLINE:
		segundos_offline = SEGUNDOS_MAXIMOS_OFFLINE

	# Fórmula: ouro_por_segundo (real, com upgrades) * segundos_offline * fator_de_eficiência
	var recompensa: float = ouro_por_segundo * segundos_offline * FATOR_EFICIENCIA_OFFLINE

	return int(recompensa)

# Retorna o tempo offline formatado em string legível (ex: "2h 30m 15s")
func obter_tempo_offline_formatado(timestamp_saida: int) -> String:
	var agora: int = Time.get_unix_time_from_system()
	if agora <= timestamp_saida:
		return "0s"

	var segundos: int = agora - timestamp_saida
	var horas: int = segundos / 3600
	var minutos: int = (segundos % 3600) / 60
	var resto_segundos: int = segundos % 60

	if horas > 0:
		return "%dh %dm %ds" % [horas, minutos, resto_segundos]
	elif minutos > 0:
		return "%dm %ds" % [minutos, resto_segundos]
	else:
		return "%ds" % [resto_segundos]

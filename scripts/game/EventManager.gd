extends Node

class_name EventManager

# Este script não exige nós específicos na cena.
# Gerencia um evento recorrente de tempo limitado que concede bônus temporário.

# Estado do evento
var evento_ativo: bool = false
var tempo_restante: float = 0.0

# Configuração do evento
var duracao_evento: float = 300.0          # 5 minutos de evento ativo
var intervalo_entre_eventos: float = 1800.0 # 30 minutos entre eventos
var tempo_desde_ultimo_evento: float = 0.0
var bonus_multiplicador: float = 2.0       # 2x de produção durante o evento

# Sinais
signal evento_iniciado
signal evento_encerrado
signal tempo_evento_atualizado(tempo_restante: float)

func _process(delta: float) -> void:
	if evento_ativo:
		# Contagem regressiva do evento ativo
		tempo_restante -= delta
		tempo_evento_atualizado.emit(tempo_restante)

		if tempo_restante <= 0:
			_encerrar_evento()
	else:
		# Aguarda o intervalo até o próximo evento
		tempo_desde_ultimo_evento += delta
		if tempo_desde_ultimo_evento >= intervalo_entre_eventos:
			_iniciar_evento()

# Inicia um novo evento de tempo limitado
func _iniciar_evento() -> void:
	evento_ativo = true
	tempo_restante = duracao_evento
	tempo_desde_ultimo_evento = 0.0
	evento_iniciado.emit()

# Encerra o evento atual e volta ao bônus normal (1x)
func _encerrar_evento() -> void:
	evento_ativo = false
	tempo_restante = 0.0
	evento_encerrado.emit()

# Retorna o multiplicador atual (2.0 se evento ativo, 1.0 caso contrário)
func get_bonus_multiplicador() -> float:
	if evento_ativo:
		return bonus_multiplicador
	return 1.0

# Retorna se há um evento ativo no momento
func is_evento_ativo() -> bool:
	return evento_ativo

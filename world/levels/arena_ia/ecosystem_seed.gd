class_name EcosystemSeed extends Resource
## Una fila de la siembra inicial del escenario Ecosistema de la arena de IA (ver boveda: Escena
## Prueba IA): cuantos individuos de un nivel nacen en una zona y con que cordura y personalidad.
## Los -1 son "al azar" en cada individuo.

## Zona donde nacen (`EcosystemZone.zone_id`).
@export var zone_id: StringName = &""
## Nivel de los individuos (1-5).
@export_range(1, 5) var level := 1
## Cuantos individuos de esta fila.
@export_range(1, 16) var count := 1
## Cordura inicial (0-1). -1 = al azar. En nivel 4+ no cuenta: ya estan locos.
@export_range(-1.0, 1.0, 0.05) var sanity := -1.0
## Personalidad base (0-1, de Rain World). -1 = al azar.
@export_range(-1.0, 1.0, 0.05) var sympathy := -1.0
@export_range(-1.0, 1.0, 0.05) var energy := -1.0
@export_range(-1.0, 1.0, 0.05) var courage := -1.0

## El valor de la fila o, si es -1, uno al azar entre 0 y 1.
static func pick(value: float) -> float:
	return randf() if value < 0.0 else value

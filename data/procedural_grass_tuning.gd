class_name ProceduralGrassTuning extends Resource
## Presupuesto y forma de las briznas procedurales del campo; distancias en metros.

## Distancias de cambio a media y baja calidad, medidas desde la camara al sector.
@export var lod_distances: Vector2 = Vector2(28.0, 48.0):
	set(value):
		lod_distances = value
		emit_changed()
## Fraccion de las briznas cercanas que se envia en cada LOD (1, 1/2, 1/4).
@export var lod_density: Vector3 = Vector3(1.0, 0.5, 0.25):
	set(value):
		lod_density = value
		emit_changed()
## Segmentos de la curva por LOD: cada segmento agrega dos triangulos.
@export var lod_segments: Vector3i = Vector3i(2, 1, 1):
	set(value):
		lod_segments = value
		emit_changed()
## Metros en que se achican las briznas que desaparecen antes de bajar de LOD.
@export_range(0.1, 20.0, 0.1) var lod_transition: float = 8.0:
	set(value):
		lod_transition = value
		emit_changed()
## Multiplicador del ancho del mechon original. 1 conserva su proporcion y su atlas.
@export_range(0.01, 1.0, 0.01) var width_ratio: float = 1.0:
	set(value):
		width_ratio = value
		emit_changed()
## Curvatura extra en reposo. 0 conserva las tarjetas verticales originales.
@export_range(0.0, 1.0, 0.01) var lean: float = 0.0:
	set(value):
		lean = value
		emit_changed()
## Proyeccion bajo la que el mechon doblado se ensancha. De frente conserva su ancho.
@export_range(0.0, 1.0, 0.01) var edge_width: float = 0.45:
	set(value):
		edge_width = value
		emit_changed()
## Tope del ensanchamiento cuando viento/jugador dejan la tarjeta de canto.
@export_range(1.0, 5.0, 0.1) var max_width: float = 2.5:
	set(value):
		max_width = value
		emit_changed()
## Compensacion de ancho del LOD lejano (1 = no compensa).
@export_range(1.0, 2.0, 0.05) var distant_width: float = 1.3:
	set(value):
		distant_width = value
		emit_changed()
## Balanceo individual en metros, ademas de las rafagas compartidas.
@export_range(0.0, 0.3, 0.01) var bob_strength: float = 0.04:
	set(value):
		bob_strength = value
		emit_changed()
## Velocidad del balanceo individual en radianes por segundo.
@export_range(0.0, 10.0, 0.1) var bob_speed: float = 2.0:
	set(value):
		bob_speed = value
		emit_changed()
## Potencia del ruido: alto concentra el viento en rafagas mas separadas.
@export_range(0.25, 4.0, 0.05) var gust_power: float = 1.7:
	set(value):
		gust_power = value
		emit_changed()
## Resolucion por sector de la mascara de claros/colisiones, independiente de las briznas.
@export_range(4, 32, 4) var mask_resolution: int = 16:
	set(value):
		mask_resolution = value
		emit_changed()

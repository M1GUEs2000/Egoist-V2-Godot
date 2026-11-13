class_name TerrainGrassTuning extends ProceduralGrassTuning
## Cobertura del terreno; hereda forma, viento y LOD del cesped del campo.

## Distancia maxima desde la camara, en metros. El presupuesto no depende del mapa completo.
@export_range(16.0, 160.0, 8.0) var coverage_radius: float = 88.0:
	set(value):
		coverage_radius = value
		emit_changed()
## Candidatos por metro cuadrado antes de LOD, huecos, obstaculos y pendientes.
@export_range(0.1, 20.0, 0.1) var density: float = 8.3:
	set(value):
		density = value
		emit_changed()
## Ancho/alto originales del mechon, en metros.
@export var tuft_size: Vector2 = Vector2(0.9, 0.9):
	set(value):
		tuft_size = value
		emit_changed()
## Pendiente maxima en grados. Evita sembrar sobre paredes verticales del terreno.
@export_range(0.0, 85.0, 1.0) var maximum_slope: float = 65.0:
	set(value):
		maximum_slope = value
		emit_changed()
## Hundimiento ligero de la raiz para que la tarjeta no flote en la triangulacion del suelo.
@export_range(-0.2, 0.2, 0.005) var root_offset: float = -0.025:
	set(value):
		root_offset = value
		emit_changed()
## Metros anteriores al corte en que se achican los mechones lejanos.
@export_range(0.1, 40.0, 1.0) var end_transition: float = 16.0:
	set(value):
		end_transition = value
		emit_changed()

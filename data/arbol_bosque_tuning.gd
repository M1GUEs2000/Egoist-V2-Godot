@tool
class_name ArbolBosqueTuning extends Resource
## Parametros de agrupacion por sectores, visibilidad y sombras de ArbolBosque.

@export_group("Sectores")
## Lado de cada sector en metros para agrupar arboles cercanos en un mismo MultiMesh.
@export_range(8.0, 128.0, 2.0, "suffix:m") var sector_size := 32.0:
	set(v):
		sector_size = maxf(v, 1.0)
		emit_changed()
## Distancia maxima de visibilidad de cada sector (se suma medio AABB del sector). 0 = sin limite.
## Respeta el `visibility_range_end` menor de cada superficie (p. ej. raices a 60 m vs hojas/tronco a 125 m).
@export_range(0.0, 300.0, 1.0, "suffix:m") var view_distance := 125.0:
	set(v):
		view_distance = maxf(v, 0.0)
		emit_changed()
## Margen extra al AABB del sector para cubrir billboard de hojas (~0.6 * 1.3 m) e inclinacion al sol (~1.8 m).
@export_range(0.0, 10.0, 0.1, "suffix:m") var aabb_margin := 3.0:
	set(v):
		aabb_margin = maxf(v, 0.0)
		emit_changed()

@export_group("Sombras")
## Si las superficies del bosque proyectan sombra (respeta el cast_shadow de cada malla).
@export var cast_shadows := true:
	set(v):
		cast_shadows = v
		emit_changed()
## Distancia a la camara desde la que un sector deja de proyectar sombra. 0 = siempre hasta view_distance.
@export_range(0.0, 200.0, 1.0, "suffix:m") var shadow_distance := 45.0:
	set(v):
		shadow_distance = maxf(v, 0.0)
		emit_changed()
## Intervalo en segundos entre revisiones de distancia para encender/apagar sombras por sector.
@export_range(0.05, 1.0, 0.05, "suffix:s") var shadow_update_interval := 0.15:
	set(v):
		shadow_update_interval = maxf(v, 0.05)
		emit_changed()

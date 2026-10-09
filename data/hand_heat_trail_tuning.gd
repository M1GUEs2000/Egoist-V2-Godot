class_name HandHeatTrailTuning extends Resource
## Trail de calor de las manos (visual/hand_heat_trail.gd): cuando sale, cuanto dura y la forma de
## las cintas. El LOOK de cada capa (color, ruido, dither, fuerza de la distorsion) vive en su
## ShaderMaterial (visual/hand_heat_trail_{estela,calor}.tres), igual que el dash de humo.

@export_group("Disparo")
## Huesos que dejan estela. Uno por mano.
@export var bones: Array[StringName] = [&"hand_l", &"hand_r"]
## Segundos que las manos dejan estela despues del salto que la dispara.
@export_range(0.05, 2.0, 0.01, "suffix:s") var emit_time := 0.5
## Tocar suelo corta la emision, pero no antes de estos segundos (el salto sale pegado al piso).
@export_range(0.0, 0.5, 0.01, "suffix:s") var floor_grace := 0.1

@export_group("Estela")
## Medio ancho de la cinta blanca, en metros. Blender: 0.09 de ancho.
@export_range(0.005, 0.5, 0.005, "suffix:m") var estela_half_width := 0.045
## Segundos que vive cada muestra: el LARGO de la estela.
@export_range(0.02, 1.5, 0.01, "suffix:s") var estela_lifetime := 0.3

@export_group("Calor")
## Medio ancho de la cinta de distorsion. Blender: 0.38 de ancho.
@export_range(0.005, 1.0, 0.005, "suffix:m") var calor_half_width := 0.19
## Dura algo mas que la estela: el aire sigue temblando cuando el trazo ya se fue.
@export_range(0.02, 1.5, 0.01, "suffix:s") var calor_lifetime := 0.38

@export_group("Muestreo")
## Distancia minima entre muestras. Bajar = cinta mas suave y mas vertices.
@export_range(0.0, 0.3, 0.005, "suffix:m") var min_sample_distance := 0.03
## Salto entre frames que corta la cinta (teleports, respawn).
@export_range(0.1, 10.0, 0.1, "suffix:m") var max_segment_length := 2.0

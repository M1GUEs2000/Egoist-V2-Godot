class_name DashSmokeTuning extends Resource
## Dash de humo (visual/dash_smoke.gd): el cuerpo partido, las cintas y las escamas. Agrupado por
## decision. El LOOK fino de cada cinta (ruido, rampa de color, dither) vive en su ShaderMaterial
## (visual/dash_smoke_*.tres), igual que la estela de la hoja separa forma de color.

@export_group("Cuerpo")
## Peso del eje ATRAS en el corte. Sube = el corte se para (se va la espalda entera).
@export var cut_back_weight := 1.0
## Peso del eje ABAJO. Sube = el corte se acuesta (se van las piernas primero).
@export var cut_down_weight := 0.55
## Altura del centro del corte sobre los pies, en metros.
@export var cut_center_height := 0.85
## Nivel del corte con el dash activo. 0 = se pierde la mitad; negativo = sobrevive menos.
@export var cut_level := 0.0
## Segundos en que el cuerpo se parte al arrancar. Corto: el humo tiene que SALIR, no aparecer.
@export var cut_in_time := 0.05
## Segundos en que se rearma al terminar, de adelante hacia atras.
@export var cut_out_time := 0.18
## Rugosidad del filo del corte.
@export var cut_noise := 0.35
## Escala del ruido del filo (alto = grano fino).
@export var cut_noise_scale := 5.0
## Ancho del filo encendido, en las unidades del corte.
@export var cut_edge_width := 0.07
## Energia del filo. >1 entra en el bloom.
@export var cut_edge_energy := 5.0
## Color del filo. El verde de traversal (#C1FE1A); copia del valor, no lectura de World.
@export var cut_edge_color := Color(0.757, 0.996, 0.102)
## Celda del dither del corte, en pixeles.
@export var cut_dither_pixel_size := 3.0

@export_group("Estelas verdes")
@export var streak_count := 4
## Banda de alturas (metros sobre los pies) donde nacen las estelas.
@export var streak_height := Vector2(0.7, 1.45)
## Medio ancho de la cinta, en metros (el shader decide cuanto se ve).
@export var streak_half_width := Vector2(0.18, 0.32)
## Segundos de vida de cada muestra: es el LARGO de la estela.
@export var streak_lifetime := 0.55
## Cuanto serpentea en profundidad respecto de la camara: lo que la pasa por encima y por debajo
## del humo.
@export var streak_depth_swing := Vector2(0.3, 0.45)
## Ondulacion vertical (metros) y su frecuencia por metro recorrido.
@export var streak_wobble := 0.1
@export var streak_wobble_freq := 1.8
## Estelas finas casi blancas pegadas al cuerpo (la capa highlight).
@export var highlight_count := 2
@export var highlight_height := Vector2(0.8, 1.1)
@export var highlight_half_width := 0.13
@export var highlight_lifetime := 0.3

@export_group("Humo negro")
@export var smoke_count := 6
@export var smoke_height := Vector2(0.55, 1.35)
@export var smoke_half_width := Vector2(0.6, 0.85)
## Dura mas que el verde: el humo se queda cuando las estelas ya se fueron.
@export var smoke_lifetime := 0.9
## Profundidades de las capas, de la mas cercana a la camara a la mas lejana.
@export var smoke_depth := Vector2(-0.2, 0.55)
@export var smoke_wobble := 0.12
@export var smoke_wobble_freq := 1.2
## Cuanto sube el humo por segundo de vida.
@export var smoke_rise := 0.5

@export_group("Muestreo")
## Distancia minima entre muestras. Bajar = cintas mas suaves y mas vertices.
@export var min_sample_distance := 0.06
## Cuanto atras del centro del cuerpo nace el humo, en metros.
@export var head_back_offset := 0.1

@export_group("Aereo")
## El empujon aereo no tiene estado de dash: emite humo estos segundos desde que sale.
@export var air_emit_time := 0.22

@export_group("Golpe pagado")
## El dash de los golpes pagados (RT y cargados, nodo MeterDashSmoke) solo sale mientras el cuerpo
## vaya al menos a esta velocidad horizontal, en m/s: es lo que lo prende cuando el golpe te mueve y
## lo apaga cuando el golpe queda quieto.
@export var follow_min_speed := 3.0
## Si el cargado se solto en sweet spot: estelas verdes de mas (mismas reglas de altura y ancho).
@export var sweet_spot_extra_streaks := 3
## Si el cargado se solto en sweet spot: multiplica la cantidad de highlights (2 = el doble). Los
## de mas se intercalan entre los de siempre, dentro de `highlight_height`.
@export var sweet_spot_highlight_multiplier := 2

@export_group("Escamas")
## Verde de las escamas.
@export var flake_color := Color(0.757, 0.996, 0.102)
## Ceniza oscura de las escamas.
@export var flake_ash_color := Color(0.05, 0.05, 0.05)
## Fraccion de escamas que salen ceniza.
@export_range(0.0, 1.0, 0.01) var flake_ash_ratio := 0.45

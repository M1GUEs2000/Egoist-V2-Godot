class_name BodyEvapTrailTuning extends Resource
## Tuning del trail evaporativo en segmentos con dither Bayer 4x4 (visual/body_evap_trail.gd).
## Portado de la escena TrailDashVerde (tools/art_sources/slash_vfx_anatomy.blend): 6 cintas
## principales + 6 hebras finas continuas desde los huesos del Skeleton3D que nacen unidas sin
## costuras y se fracturan en segmentos escalonados en ladrillo que flotan hacia arriba (+Y)
## mientras se enfrían y se evaporan en puntos Bayer.
##
## Disenado para reusarse en dash terrestre/aereo, sweetspot y cargados cambiando solo el .tres y
## sus materiales de 5 paradas (visual/dash_trail_main.tres y visual/dash_trail_thread.tres).

@export_group("Activacion")
## Prende o apaga el efecto sin sacar el nodo de la escena.
@export var enabled := true
## Si esta prendido, reemplaza a DashSmoke en el dodge de suelo y en el airdash (MeterDashSmoke
## de combate queda intacto). Apagarlo permite superponer los dos.
@export var replace_dash_smoke := true
## Segundos que emite el trail al disparar el airdash / empujon aereo (burst sin duracion fija).
@export_range(0.05, 1.5, 0.01, "suffix:s") var air_burst_duration := 0.24
## Largo de cada segmento de ladrillo a lo largo del recorrido (m). Mas bajo = trozos mas cortos.
@export_range(0.08, 1.0, 0.01, "suffix:m") var segment_length := 0.28
## Salto entre frames (m) que corta la cinta (teleports, respawn).
@export_range(0.5, 12.0, 0.1, "suffix:m") var max_segment_length := 2.5

@export_group("Cintas principales")
## Ancho total (m) al nacer en el cuerpo (Blender: 0.32 m).
@export_range(0.02, 1.0, 0.005, "suffix:m") var main_head_width := 0.32
## Ancho total (m) en la punta (Blender: 0.045 m).
@export_range(0.005, 0.5, 0.005, "suffix:m") var main_tip_width := 0.045
## Curva de afinado `pow(1 - u, taper)` de cabeza a punta (Blender: 0.85).
@export_range(0.1, 3.0, 0.05) var main_taper_exponent := 0.85
## Metros por vuelta de torsion `main_twist_degrees`. El largo visible del trail cubre siempre el
## desplazamiento entero del dash (3 m, 10 m, etc.), sin recortarse por distancia.
@export_range(0.5, 12.0, 0.1, "suffix:m") var main_trail_length := 4.5
## Carriles transversales escalonados en ladrillo por cinta (Blender: 4).
@export_range(1, 6, 1) var main_lanes := 4
## Amplitud (m) de la ondulacion organica (Blender: 0.13 m).
@export_range(0.0, 0.5, 0.005, "suffix:m") var main_wobble_amplitude := 0.13
## Frecuencia (ciclos/m) de la ondulacion organica (Blender: 0.3).
@export_range(0.05, 3.0, 0.02) var main_wobble_frequency := 0.3
## Torsion suave (grados) a lo largo de la cinta (Blender: 28°).
@export_range(0.0, 120.0, 1.0, "suffix:deg") var main_twist_degrees := 28.0
## Tiempo (s) que cada segmento principal permanece pegado antes de empezar a evaporarse.
@export_range(0.0, 0.6, 0.01, "suffix:s") var main_hold_time := 0.08
## Duracion (s) de la evaporacion `evap_life: 0 -> 1` de cada segmento principal.
@export_range(0.1, 2.0, 0.01, "suffix:s") var main_evap_duration := 0.68
## Multiplicador de subida vertical de las cintas principales.
@export_range(0.1, 3.0, 0.02) var main_rise_mult := 1.0

@export_group("Hebras finas")
## Prende o apaga la segunda capa de 6 hebras finas brillantes acompañantes.
@export var threads_enabled := true
## Ancho total (m) de la hebra al nacer en el cuerpo (Blender: 0.068 m).
@export_range(0.005, 0.4, 0.002, "suffix:m") var thread_head_width := 0.068
## Ancho total (m) de la hebra en la punta (Blender: 0.014 m).
@export_range(0.002, 0.2, 0.002, "suffix:m") var thread_tip_width := 0.014
## Curva de afinado de las hebras (Blender: 0.80).
@export_range(0.1, 3.0, 0.05) var thread_taper_exponent := 0.80
## Metros por vuelta de torsion `thread_twist_degrees`. El largo visible cubre siempre el recorrido
## entero del dash.
@export_range(0.5, 12.0, 0.1, "suffix:m") var thread_trail_length := 4.8
## Carriles transversales escalonados por hebra (Blender: 2).
@export_range(1, 4, 1) var thread_lanes := 2
## Amplitud (m) de la ondulacion organica de las hebras (Blender: 0.16 m).
@export_range(0.0, 0.5, 0.005, "suffix:m") var thread_wobble_amplitude := 0.16
## Frecuencia (ciclos/m) de la ondulacion de las hebras (Blender: 0.38).
@export_range(0.05, 3.0, 0.02) var thread_wobble_frequency := 0.38
## Torsion (grados) a lo largo de las hebras (Blender: 65°).
@export_range(0.0, 180.0, 1.0, "suffix:deg") var thread_twist_degrees := 65.0
## Tiempo (s) de espera antes de empezar a evaporarse en las hebras.
@export_range(0.0, 0.6, 0.01, "suffix:s") var thread_hold_time := 0.10
## Duracion (s) de evaporacion de las hebras.
@export_range(0.1, 2.0, 0.01, "suffix:s") var thread_evap_duration := 0.74
## Las hebras suben un poco mas livianas (Blender: 1.22).
@export_range(0.1, 3.0, 0.02) var thread_rise_mult := 1.22

@export_group("Evaporacion hacia arriba")
## Tiempo (s) que tarda la ola de evaporacion en barrer desde donde EMPEZO el dash hasta donde
## TERMINO. Mas alto = mas marcado el barrido progresivo desde atras hacia adelante.
@export_range(0.0, 2.0, 0.02, "suffix:s") var evap_wave_duration := 0.45
## Jitter minimo (s) sumado al arranque de evaporacion por segmento (mantiene quiebre organico sin
## desordenar la ola de inicio a fin).
@export_range(-0.3, 0.3, 0.01, "suffix:s") var seg_delay_min := -0.04
## Jitter maximo (s) sumado al arranque de evaporacion por segmento.
@export_range(-0.3, 0.5, 0.01, "suffix:s") var seg_delay_max := 0.08
## Altura minima (m) que sube un segmento en +Y al evaporarse (Blender: 0.55 m).
@export_range(0.0, 5.0, 0.05, "suffix:m") var seg_rise_min := 0.55
## Altura maxima (m) que sube un segmento en +Y al evaporarse (Blender: 1.75 m).
@export_range(0.0, 5.0, 0.05, "suffix:m") var seg_rise_max := 1.75
## Exponente de la curva vertical `pow(evap_life, rise_power)` (Blender: 1.35).
@export_range(0.3, 3.0, 0.05) var seg_rise_power := 1.35
## Deriva lateral maxima (±m) al flotar (Blender: ±0.22 m).
@export_range(0.0, 1.5, 0.01, "suffix:m") var seg_lateral_max := 0.22
## Deriva minima hacia atras (m, en contra del rumbo del dash, nunca hacia el jugador; Blender: 0.05).
@export_range(0.0, 1.5, 0.01, "suffix:m") var seg_back_min := 0.05
## Deriva maxima hacia atras (m, en contra del rumbo del dash; Blender: 0.32).
@export_range(0.0, 1.5, 0.01, "suffix:m") var seg_back_max := 0.32

@export_group("Dither del cuerpo")
## Prende o apaga el dithering Bayer 4x4 en verde brillante sobre todo el personaje al dashear.
@export var body_dither_enabled := true
## Color del dithering sobre todo el personaje (#BEFF31, el verde mas brillante del trail).
@export var body_dither_color := Color(0.7451, 1.0, 0.1922, 1.0)
## Brillo emisivo del verde sobre el personaje (1.65 = calibrado igual que la cabeza del trail).
@export_range(0.0, 8.0, 0.05) var body_dither_energy := 1.65
## Densidad de puntos visibles durante el dash (0 = desaparece del todo, 0.45 = silueta dithered, 0.95 = denso).
@export_range(0.0, 0.95, 0.01) var body_dither_coverage := 0.45
## Variacion organica (ruido 3D animado) sobre la trama Bayer para que vibre como energia/aire.
@export_range(0.0, 0.5, 0.01) var body_dither_noise := 0.18
## Escala en mundo del ruido organico sobre el personaje.
@export_range(0.5, 16.0, 0.1) var body_dither_noise_scale := 4.5
## Tamano del grano Bayer 4x4 sobre el personaje (2.0 = igual que el trail).
@export_range(1.0, 6.0, 1.0) var body_dither_pixel_size := 2.0
## Segundos que tarda todo el cuerpo en entrar al dithering verde al arrancar el dash.
@export_range(0.0, 0.3, 0.005, "suffix:s") var body_dither_in_time := 0.04
## Segundos que tarda todo el cuerpo en volver a solido al terminar el dash.
@export_range(0.02, 1.0, 0.01, "suffix:s") var body_dither_out_time := 0.22

@export_group("Puntos del cuerpo")
## Los mismos 6 huesos del Skeleton3D que BodyWindTrail (EspaldaAlta_L/R, EspaldaBaja_L, Cadera_R,
## Muslo_L, Pantorrilla_R).
@export var socket_bones: Array[StringName] = [
	&"spine_03",
	&"spine_03",
	&"spine_01",
	&"pelvis",
	&"thigh_l",
	&"calf_r",
]
## Offset local dentro de cada hueso (en metros), calibrado contra el rig real del Player.
@export var socket_offsets := PackedVector3Array([
	Vector3(0.14, 0.26, -0.13),
	Vector3(-0.14, 0.24, -0.13),
	Vector3(0.11, 0.11, -0.14),
	Vector3(-0.12, -0.01, -0.13),
	Vector3(0.02, 0.23, 0.09),
	Vector3(-0.02, 0.16, 0.04),
])

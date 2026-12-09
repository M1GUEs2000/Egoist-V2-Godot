class_name BodyWindTrailTuning extends Resource
## Tuning de los trails de viento transparente luminoso del cuerpo del Player
## (visual/body_wind_trail.gd). Seis cintas desde espalda hasta piernas con ritmo 4 de 6 activas,
## gruesas al inicio y afinandose hacia la punta, que aclaran y desenfocan gaussianamente el fondo
## cuando el jugador alcanza las velocidades de landing roll.
##
## El LOOK optico (blur gaussiano, aclarado, refraccion, ruido de flujo) vive en su ShaderMaterial
## (visual/body_wind_trail.tres).

@export_group("Activacion")
## Prende o apaga los trails de viento del cuerpo sin sacar el nodo del Player.
@export var enabled := true
## Si esta activo, lee `landing_roll_min_speed` y `landing_roll_min_fall_speed` directo desde
## `PlayerTuning` para mantenerse siempre sincronizado con el landing roll real.
@export var use_landing_roll_thresholds := true
## Velocidad horizontal minima (m/s) cuando `use_landing_roll_thresholds` esta apagado.
@export_range(0.0, 60.0, 0.5, "suffix:m/s") var min_horizontal_speed := 15.0
## Velocidad de caida minima (m/s) cuando `use_landing_roll_thresholds` esta apagado.
@export_range(0.0, 60.0, 0.5, "suffix:m/s") var min_fall_speed := 25.0
## Si se prende, los trails solo emiten en el aire; apagado, emiten en cuanto llegas a la velocidad
## de rol (aire, sprint, rampa, wall run, etc.).
@export var only_while_airborne := false
## Si se prende, se apagan al superar `momentum_slide_enter_speed` (solo la franja exacta del rol);
## apagado, siguen activos a velocidades mayores.
@export var respect_slide_ceiling := false
## Segundos que tarda el efecto en encenderse suavemente al alcanzar la velocidad umbral.
@export_range(0.01, 1.0, 0.01, "suffix:s") var fade_in_time := 0.12
## Segundos que tarda el efecto en apagarse suavemente al bajar de la velocidad umbral.
@export_range(0.01, 1.0, 0.01, "suffix:s") var fade_out_time := 0.18

@export_group("Ritmo")
## Duracion de un ciclo completo de relevo de las 6 cintas, en segundos (Blender: 1.5 s).
@export_range(0.2, 6.0, 0.05, "suffix:s") var cycle_duration := 1.5
## Fraccion del ciclo que cada cinta permanece activa (4/6 = 0.6667 -> 4 activas y 2 en pausa).
@export_range(0.1, 1.0, 0.01) var active_fraction := 0.6667
## Fraccion inicial de la ventana activa en que la cinta nace suavemente (0 -> 1).
@export_range(0.0, 0.5, 0.01) var birth_fade_fraction := 0.18
## Fraccion final de la ventana activa en que la cinta suelta suavemente (1 -> 0) antes de pausar.
@export_range(0.0, 0.5, 0.01) var release_fade_fraction := 0.18
## Fases intercaladas (0..1) de las 6 cintas. Blender: [0, 3, 5, 1, 2, 4] / 6.
@export var strand_phases := PackedFloat32Array([
	0.0,
	0.5,
	0.8333333,
	0.1666667,
	0.3333333,
	0.6666667,
])

@export_group("Forma")
## Ancho total (m) al nacer en el cuerpo. Gruesas al inicio (Blender: 0.28-0.30 m).
@export_range(0.02, 1.0, 0.005, "suffix:m") var head_width := 0.29
## Ancho total (m) en la punta final. Finas al terminar (Blender: ~0.035 m).
@export_range(0.005, 0.5, 0.005, "suffix:m") var tip_width := 0.035
## Curva de afinado `pow(1 - u, taper_exponent)` de gruesa a fina (Blender: 0.85).
@export_range(0.1, 3.0, 0.05) var taper_exponent := 0.85
## Largo objetivo minimo (m) entre las 6 cintas (Blender: 2.85 m).
@export_range(0.5, 8.0, 0.05, "suffix:m") var trail_length_min := 2.85
## Largo objetivo maximo (m) entre las 6 cintas (Blender: 3.60 m).
@export_range(0.5, 8.0, 0.05, "suffix:m") var trail_length_max := 3.60
## Vida maxima (s) de cada muestra en mundo: disuelve la cola al frenar o entrar en pausa.
@export_range(0.05, 1.5, 0.01, "suffix:s") var sample_lifetime := 0.28
## Amplitud (m) de la ondulacion organica a lo largo de la cinta en mundo.
@export_range(0.0, 0.5, 0.005, "suffix:m") var wobble_amplitude := 0.08
## Frecuencia (ciclos/m) de la ondulacion organica a lo largo del recorrido.
@export_range(0.1, 4.0, 0.05) var wobble_frequency := 1.1
## Torsion suave (grados) a lo largo de la cinta para leerse bien desde varios angulos.
@export_range(0.0, 90.0, 1.0, "suffix:deg") var twist_degrees := 28.0

@export_group("Puntos del cuerpo")
## Los 6 sockets en espacio local del Player (-Z frente, +Z espalda, +Y altura, -X izq, +X der).
## Portados de TrailAire (EspaldaAlta_L/R, EspaldaBaja_L, Cadera_R, Muslo_L, Pantorrilla_R).
@export var socket_offsets := PackedVector3Array([
	Vector3(-0.14, 1.40, 0.13),
	Vector3(0.14, 1.38, 0.13),
	Vector3(-0.11, 1.10, 0.12),
	Vector3(0.12, 0.94, 0.12),
	Vector3(-0.12, 0.66, 0.08),
	Vector3(0.12, 0.32, 0.07),
])

@export_group("Muestreo")
## Distancia minima (m) entre muestras consecutivas. Mas bajo = cinta mas suave.
@export_range(0.005, 0.3, 0.005, "suffix:m") var min_sample_distance := 0.04
## Salto entre frames (m) que corta la cinta (teleports, respawn).
@export_range(0.2, 12.0, 0.1, "suffix:m") var max_segment_length := 2.5

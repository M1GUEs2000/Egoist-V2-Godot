class_name GreenJumpZoneTuning extends Resource
## Datos tuneables para GreenJumpZone (zona verde de impulso con wall jump).

@export_group("Salto Wall Jump")
## Potencia del impulso como porcentaje del wall jump pleno (100% = potencia máxima de wall jump del player).
## 120.0 = 120% de potencia.
@export_range(10.0, 300.0, 1.0, "suffix:%") var jump_power_percent := 120.0

## Ángulo de elevación de salida sobre el plano horizontal, en grados.
## 0 = rasante horizontal puro; 45 = diagonal equilibrada; 80 = casi vertical hacia arriba.
@export_range(0.0, 89.0, 1.0, "suffix:°") var jump_angle_deg := 45.0

## Tiempo mínimo en segundos antes de que la zona pueda volver a empujar al jugador.
## Evita disparos repetidos consecutivos mientras el cuerpo atraviesa el volumen.
@export_range(0.05, 2.0, 0.05, "suffix:s") var trigger_cooldown := 0.3

## Si al impulsarse se recargan los recursos aéreos del jugador (doble salto y airdash), igual que en una pared.
@export var restore_air_resources := true

@export_group("Cámara al Lanzar")
## Si la cámara se posiciona justo detrás del jugador al ser impulsado desde la zona verde.
@export var snap_camera_on_launch := true

## Duración en segundos de la transición de cámara (0.0 = instantáneo al salir, >0 = giro suave interpolado).
@export_range(0.0, 1.0, 0.05, "suffix:s") var camera_snap_seconds := 0.0

@export_group("Visual Zona")
## Color base de la zona verde. Default usa el verde lima de traversal (#C1FE1A).
@export var zone_color := Color(0.75686276, 0.99607843, 0.101960786)

## Color de emisión HDR del volumen de la zona.
@export var zone_emission := Color(0.5764706, 0.75686276, 0.078431375)

## Opacidad del volumen semitransparente (0 = invisible, 1 = completamente opaco).
@export_range(0.05, 1.0, 0.05) var zone_alpha := 0.3

## Si el volumen verde se dibuja en el juego (true) o solo como guía en el editor (false).
@export var show_zone_in_game := true

@export_group("Flecha de Dirección")
## Si la flecha direccional se muestra dentro del editor.
@export var show_arrow_in_editor := true

## Si la flecha direccional se muestra en tiempo de ejecución en el juego.
@export var show_arrow_in_game := true

## Largo de la vara de la flecha en metros.
@export_range(0.2, 5.0, 0.1, "suffix:m") var arrow_shaft_length := 1.2

## Radio de la vara de la flecha en metros.
@export_range(0.01, 0.5, 0.01, "suffix:m") var arrow_shaft_radius := 0.06

## Largo de la punta (cono) de la flecha en metros.
@export_range(0.1, 2.0, 0.05, "suffix:m") var arrow_head_length := 0.45

## Radio de la base del cono de la flecha en metros.
@export_range(0.05, 1.0, 0.01, "suffix:m") var arrow_head_radius := 0.18

## Opacidad de la flecha direccional (0 = transparente, 1 = sólida).
@export_range(0.1, 1.0, 0.05) var arrow_alpha := 0.85

@export_group("Búsqueda y Frustum (Helping Hand)")
## Si el sistema de búsqueda y Helping Hand (tether) hacia el jugador está activo.
@export var search_enabled := true

## Distancia máxima hacia adelante del volumen de búsqueda, en metros.
@export_range(5.0, 80.0, 1.0, "suffix:m") var search_distance := 30.0

## Ancho inicial del volumen de búsqueda en la zona verde, en metros (0 = usa el ancho de la zona).
@export_range(0.0, 30.0, 0.5, "suffix:m") var search_start_width := 4.0

## Ancho final del volumen de búsqueda a la distancia máxima, en metros.
@export_range(2.0, 60.0, 0.5, "suffix:m") var search_end_width := 16.0

## Alto inicial del volumen de búsqueda en la zona verde, en metros (0 = usa el alto de la zona).
@export_range(0.0, 20.0, 0.5, "suffix:m") var search_start_height := 4.0

## Alto final del volumen de búsqueda a la distancia máxima, en metros.
@export_range(2.0, 40.0, 0.5, "suffix:m") var search_end_height := 12.0

## Si el volumen de búsqueda es bidireccional (busca tanto hacia adelante como hacia atrás con dos áreas/hitboxes a cada lado).
@export var search_bidirectional := true

## Si se dibuja el frustum de búsqueda en el editor como guía visual.
@export var show_frustum_in_editor := true

## Si se dibuja el frustum de búsqueda en el juego (debug).
@export var show_frustum_in_game := false

@export_group("Helping Hand: Alcance y Visual")
## Largo máximo del tether de la Helping Hand que se extiende hacia el jugador, en metros.
@export_range(2.0, 30.0, 0.5, "suffix:m") var tether_max_length := 10.0

## Ancho visual de la cinta del tether, en metros.
@export_range(0.02, 0.5, 0.01, "suffix:m") var tether_width := 0.15

## Cantidad de subdivisiones de la cinta del tether.
@export_range(4, 32, 2) var tether_segments := 14

## Brillo / intensidad visual del shader de tether.
@export_range(0.5, 5.0, 0.1) var tether_brightness := 2.0

## Amplitud de onda / serpenteo del shader de tether.
@export_range(0.0, 1.0, 0.05) var tether_wave_amplitude := 0.15

## Si el tether corta su alcance cuando choca con geometría sólida (LAYER_WORLD).
@export var tether_blocked_by_walls := true

## Margen de despeje con respecto a la pared cuando el tether es bloqueado, en metros.
@export_range(0.01, 0.5, 0.01, "suffix:m") var tether_wall_margin := 0.1

@export_group("Helping Hand: Movimiento Idle y Búsqueda")
## Si el tether de la Helping Hand permanece visible siempre realizando movimientos orgánicos aleatorios en reposo.
@export var idle_tether_always_active := true

## Largo del tether en reposo (cuando no está siguiendo al jugador), en metros.
@export_range(1.0, 15.0, 0.5, "suffix:m") var idle_tether_length := 4.5

## Velocidad del movimiento orgánico aleatorio en reposo.
@export_range(0.1, 5.0, 0.1) var idle_wander_speed := 1.6

## Amplitud o dispersión lateral del movimiento aleatorio en reposo, en metros.
@export_range(0.1, 3.0, 0.1, "suffix:m") var idle_wander_amplitude := 1.2

## Tiempo en segundos que tarda la Helping Hand en pasar del movimiento aleatorio a buscar y fijarse al jugador.
@export_range(0.05, 1.0, 0.05, "suffix:s") var seek_transition_time := 0.2

## Tiempo en segundos que tarda en regresar al movimiento aleatorio cuando el jugador sale del área de búsqueda.
@export_range(0.05, 1.0, 0.05, "suffix:s") var return_transition_time := 0.35

@export_group("Helping Hand: Arrastre al Centro")
## Velocidad de arrastre del jugador hacia el centro de la zona al engancharse de la punta, en m/s.
@export_range(5.0, 100.0, 1.0, "suffix:m/s") var pull_speed := 35.0

## Duración mínima del viaje hacia el centro, en segundos (evita movimientos instantáneos a muy corta distancia).
@export_range(0.05, 1.0, 0.01, "suffix:s") var pull_min_duration := 0.12

## Duración máxima del viaje hacia el centro, en segundos.
@export_range(0.1, 2.0, 0.05, "suffix:s") var pull_max_duration := 0.35



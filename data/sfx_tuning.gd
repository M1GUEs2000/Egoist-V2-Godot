class_name SfxTuning extends Resource
## Que sonido suena en cada evento del juego y a que volumen. Instancia editable: data/sfx_tuning.tres.
## Lo lee `Sfx` (audio/sfx.gd); cambiar un sonido es arrastrar otro .wav al campo, sin tocar codigo.

@export_group("Combate")
## Suena en cada swing de arma (al prender la hoja), conecte o no. Player y enemigos.
@export var swing: AudioStream
## Volumen del swing, en dB (0 = el archivo tal cual).
@export_range(-40.0, 12.0, 0.5) var swing_volume_db := 0.0
## Suena cuando un golpe del arma conecta contra un Hurtbox.
@export var hit: AudioStream
## Volumen del impacto al conectar, en dB.
@export_range(-40.0, 12.0, 0.5) var hit_volume_db := 0.0
## Suena al hacer parry o deflect (choque de armas / clash).
@export var parry: AudioStream
## Volumen del parry / clash, en dB.
@export_range(-40.0, 12.0, 0.5) var parry_volume_db := 0.0
## Suena cuando un golpe empuja a alguien (push).
@export var push: AudioStream
## Volumen del push, en dB.
@export_range(-40.0, 12.0, 0.5) var push_volume_db := 0.0
## Suena al acertar el sweet spot de un cargado.
@export var sweet_spot: AudioStream
## Volumen del sweet spot, en dB.
@export_range(-40.0, 12.0, 0.5) var sweet_spot_volume_db := 0.0

@export_group("Movimiento")
## Suena en todo salto: piso, doble salto, wall jump, Wall Bounce, rol, dash jump, stab, Brazo, rebote en enemigo.
@export var jump: AudioStream
## Volumen del salto, en dB.
@export_range(-40.0, 12.0, 0.5) var jump_volume_db := 0.0
## Suena al arrancar cualquier dash (dodge, airdash, dash de ataque).
@export var dash: AudioStream
## Volumen del dash, en dB.
@export_range(-40.0, 12.0, 0.5) var dash_volume_db := 0.0

@export_group("Brazo")
## Suena cada vez que sale el Brazo: agarre, golpe, tap de empujon, interactuable y Brazo-link.
@export var arm_reach: AudioStream
## Volumen del Brazo al salir, en dB.
@export_range(-40.0, 12.0, 0.5) var arm_reach_volume_db := 0.0

@export_group("Pasos")
## Pasos sobre el cesped del Terrain3D. Cada paso elige uno al azar, sin repetir el anterior.
@export var footsteps_grass: Array[AudioStream] = []
## Pasos sobre cualquier otra cosa (ruinas, roca, plataformas) y en el wall run. Mismo sorteo.
@export var footsteps_concrete: Array[AudioStream] = []
## Volumen de los pasos, en dB. Los .wav de pasos son ~18 dB mas bajos que los de salto o espada.
@export_range(-40.0, 12.0, 0.5) var footstep_volume_db := 0.0
## Metros de avance entre un paso y el siguiente. Mas chico = pasos mas seguidos.
@export_range(0.2, 5.0, 0.05) var footstep_stride := 1.6
## Rapidez minima (m/s) en el piso para que suenen pasos. Por debajo el Player esta quieto.
@export_range(0.0, 10.0, 0.1) var footstep_min_speed := 1.0
## Normal minima del piso (componente Y) para que el Terrain3D cuente como cesped. Mas empinado es
## roca y suena a concreto. 0.665 = el corte entre cesped y roca de nivel_6.
@export_range(0.0, 1.0, 0.005) var grass_min_floor_normal_y := 0.665

@export_group("General")
## Variacion de pitch al azar (+/-) en cada sonido, para que repetirlo no suene a copia. 0 = fijo.
@export_range(0.0, 0.5, 0.01) var pitch_variation := 0.06
## Metros a los que un sonido conserva su volumen pleno (AudioStreamPlayer3D.unit_size).
@export_range(1.0, 100.0, 0.5) var unit_size := 12.0
## Metros desde los que un sonido ya no se escucha.
@export_range(5.0, 500.0, 1.0) var max_distance := 80.0

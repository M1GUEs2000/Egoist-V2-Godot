class_name GameTuning extends Resource
## Tuning global que no pertenece a un arma ni al jugador (regla v2: todo valor
## tuneable vive en un .tres). Instancia editable: data/game_tuning.tres.

@export_group("Combo global")
## Segundos entre hits para mantener el combo (ComboTracker).
@export var combo_window := 6.0

@export_group("Camara lenta")
## Velocidad del mundo durante la camara lenta (0.5 = la mitad). El Player no se frena.
@export_range(0.05, 1.0, 0.05) var slow_motion_scale := 0.5
## Cuanto dura, en segundos REALES (los del Player), rampa de salida incluida.
@export_range(0.0, 10.0, 0.05) var slow_motion_duration := 2.0
## Segundos finales en los que el mundo vuelve a velocidad normal con una rampa suave. 0 = corte seco.
@export_range(0.0, 2.0, 0.05) var slow_motion_ease_out := 0.3
## Cuanto se separan los canales de color en el borde de la pantalla durante la camara lenta
## (aberracion cromatica, ver SlowMotionFilter). 0 = sin filtro.
@export_range(0.0, 0.05, 0.001) var slow_motion_aberration_amount := 0.012
## Dispara la camara lenta cuando un Finisher mata (al liberar la muerte retenida).
@export var slow_motion_on_finisher_kill := true
## Dispara la camara lenta al parriar a un enemigo en su ventana.
@export var slow_motion_on_parry := true
## Dispara la camara lenta al devolver un proyectil (deflect).
@export var slow_motion_on_deflect := true

@export_group("Barrido de golpes")
## Anti-tunneling de las Hitbox (Player y enemigos): con la ventana de daño abierta, cada tick de
## fisica tambien prueba la hoja en poses intermedias entre el tick anterior y el actual, siguiendo
## el arco del giro. Sin esto, un golpe muy rapido puede saltar por encima de un enemigo sin tocarlo.
@export var hitbox_sweep_enabled := true
## Cuanto avanza la hoja entre una pose probada y la siguiente, como fraccion de su medida mas
## fina (el diametro de la capsula). Menos = mas fino y mas consultas de fisica. 0.5 = media hoja.
@export_range(0.1, 2.0, 0.05) var hitbox_sweep_step := 0.5
## Tope de poses intermedias por hitbox y por tick: acota el costo de un salto enorme (teleport).
@export_range(1, 32, 1) var hitbox_sweep_max_substeps := 8

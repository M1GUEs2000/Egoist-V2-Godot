class_name PlayerLandingRoll extends Node
## Rol al aterrizar rapido. Tocar el piso por encima de `landing_roll_min_speed` (mas que correr
## normal) pero por debajo del umbral del slide por exceso de velocidad rueda; caer por encima de
## `landing_roll_min_fall_speed` tambien rueda, aunque no traigas horizontal: un tramo corto en
## linea recta, de `landing_roll_min_distance` a `landing_roll_max_distance` segun cuanto se acerco
## la llegada al slide. Saltar durante el rol NO lo corta en el acto: el salto queda en cola y sale
## al llegar a `landing_roll_jump_release_point` (1 = rol entero). No es un salto de piso sino un
## rebote de wall jump (PlayerWallSlide.launch_from_support) a `landing_roll_jump_angle`, con potencia
## entre `landing_roll_jump_power_min/max_percent` (misma proporcion que la distancia).
##
## Modulo inyectable hermano de PlayerFloorSlide: mismo contrato setup(body) y mismas dos fases
## (apply_roll_velocity antes de move_and_slide, update_after_move despues). Mientras rueda es el
## dueño del horizontal y del encare del jugador. Por encima del umbral del slide no entra: ese
## rango es del regulador (PlayerFloorSlide), y una plataforma que desliza tambien le gana.

## Normal vertical maxima para considerar que la colision es una pared y no una pendiente/piso.
const WALL_NORMAL_Y := 0.3
## Componente maxima contra `_direction` para contar como choque frontal/diagonal y no un roce paralelo.
const WALL_HIT_OPPOSE_DOT := -0.35

var is_rolling := false

var _body: Player
var _direction := Vector3.ZERO
var _speed := 0.0
var _ends_at := -INF
## 0 = se aterrizo justo en landing_roll_min_speed, 1 = justo por debajo del slide. De aca salen la
## distancia del rol y la potencia del salto, asi las dos crecen juntas.
var _intensity := 0.0
## Salto pedido durante el rol, a la espera de que termine.
var _jump_queued := false
## El rol termino con un salto en cola: el Player lo dispara al frame siguiente (take_released_jump).
## Potencia y rumbo quedan guardados porque el rol ya se limpio.
var _jump_released := false
var _released_power_percent := 0.0
var _released_direction := Vector3.ZERO

func setup(body: Player) -> void:
	_body = body

## Lo llama el Player en el frame del aterrizaje (AIRBORNE -> suelo), despues de que el floor slide
## ya resolvio: si el slide engancho, el rol no entra. Rueda si el horizontal pasa
## `landing_roll_min_speed` o si la caida (`fall_speed`, positiva hacia abajo) pasa
## `landing_roll_min_fall_speed`; la intensidad es la mayor de las dos.
func try_start(landing_velocity: Vector3, fall_speed: float, input_dir: Vector3) -> bool:
	var tuning := _body.tuning
	if not tuning.landing_roll_enabled or _body.floor_slide.is_sliding:
		return false
	var planar := Vector3(landing_velocity.x, 0.0, landing_velocity.z)
	var speed := planar.length()
	var slide_speed := _body.floor_slide.momentum_enter_speed()
	if speed >= slide_speed:
		return false
	var by_speed := speed >= tuning.landing_roll_min_speed
	var by_fall := fall_speed >= tuning.landing_roll_min_fall_speed
	if not by_speed and not by_fall:
		return false
	var speed_intensity := 0.0
	if by_speed and is_finite(slide_speed):
		speed_intensity = clampf(inverse_lerp(tuning.landing_roll_min_speed, slide_speed, speed), 0.0, 1.0)
	var fall_intensity := 0.0
	if by_fall and tuning.landing_roll_max_fall_speed > tuning.landing_roll_min_fall_speed:
		fall_intensity = clampf(inverse_lerp(tuning.landing_roll_min_fall_speed,
				tuning.landing_roll_max_fall_speed, fall_speed), 0.0, 1.0)
	# Solo rueda quien lo pide: el stick tiene que apuntar hacia adelante del rumbo con el que cae.
	if not _stick_forward(planar, speed, input_dir):
		return false
	_intensity = maxf(speed_intensity, fall_intensity)
	var distance := lerpf(tuning.landing_roll_min_distance, tuning.landing_roll_max_distance, _intensity)
	var duration := maxf(0.01, tuning.landing_roll_duration)
	_direction = _roll_direction(planar, speed, input_dir)
	_speed = distance / duration
	_ends_at = World.real_now() + duration
	# El rol es dueño del horizontal: el exceso que traia bump_velocity se sumaria encima y lo
	# empujaria mas lejos de lo que dice su distancia (mismo motivo que en el floor slide).
	_body.bump_velocity = Vector3.ZERO
	is_rolling = true
	return true

## Antes de move_and_slide: mientras rueda reemplaza el horizontal por el del rol.
func apply_roll_velocity(horizontal_velocity: Vector3) -> Vector3:
	if not is_rolling:
		return horizontal_velocity
	return _direction * _speed

## Despues de move_and_slide: termina al cumplir su duracion. Rodar fuera de un borde conserva la
## velocidad del rol como momentum, para no frenar en seco en el aire.
func update_after_move() -> void:
	if not is_rolling:
		return
	if _hit_wall():
		_body.bump_velocity = Vector3.ZERO
		_body.locomotion.set_air_velocity(Vector3.ZERO)
		_body.velocity.x = 0.0
		_body.velocity.z = 0.0
		cancel()
		return
	if not _body.is_on_floor():
		_body.set_momentum(_direction * _speed)
		_finish()
		return
	# Con un salto en cola el rol puede cortarse antes, en landing_roll_jump_release_point.
	if World.real_now() >= _ends_at or (_jump_queued \
			and _progress() >= _body.tuning.landing_roll_jump_release_point):
		_finish()

## Pide el salto durante el rol: sale cuando el rol termina, no antes.
func queue_jump() -> void:
	if is_rolling:
		_jump_queued = true

## True una sola vez cuando el rol termino con un salto en cola. Despues de llamarlo, el
## potencia y el rumbo del salto se leen con released_jump_power_percent/direction.
func take_released_jump() -> bool:
	var released := _jump_released
	_jump_released = false
	return released

func released_jump_power_percent() -> float:
	return _released_power_percent

func released_jump_direction() -> Vector3:
	return _released_direction

## Rumbo del rol (horizontal, normalizado). Zero si no rueda.
func direction() -> Vector3:
	return _direction if is_rolling else Vector3.ZERO

## Rumbo del rol: el del horizontal con que se llego. Una caida casi a plomo (la que rueda solo por
## la vertical) no trae rumbo propio: rueda hacia el stick, y sin stick hacia donde encaras.
## El stick apunta hacia adelante: dentro de `landing_roll_stick_max_angle` del rumbo horizontal con el
## que se aterriza (cayendo casi vertical, del frente del personaje).
func _stick_forward(planar: Vector3, speed: float, input_dir: Vector3) -> bool:
	var stick := Vector3(input_dir.x, 0.0, input_dir.z)
	if stick.length_squared() < 0.0001:
		return false
	var forward := planar / speed if speed > 0.5 else _body.forward()
	return stick.normalized().dot(forward) >= cos(deg_to_rad(_body.tuning.landing_roll_stick_max_angle))

func _roll_direction(planar: Vector3, speed: float, input_dir: Vector3) -> Vector3:
	if speed > 0.5:
		return planar / speed
	var stick := Vector3(input_dir.x, 0.0, input_dir.z)
	if stick.length_squared() > 0.0001:
		return stick.normalized()
	return _body.forward()

## Potencia del rebote (% del wall jump pleno) segun que tan rapido se aterrizo.
func _jump_power_percent() -> float:
	var tuning := _body.tuning
	return lerpf(tuning.landing_roll_jump_power_min_percent,
			tuning.landing_roll_jump_power_max_percent, _intensity)

## 0 al tocar el piso, 1 al cumplir landing_roll_duration.
func _progress() -> float:
	var duration := maxf(0.01, _body.tuning.landing_roll_duration)
	return 1.0 - (_ends_at - World.real_now()) / duration

## Fin natural del rol (duracion cumplida, el punto de salida del salto en cola o se fue de un
## borde): libera el salto en cola. Los cortes externos (stun, dash...) van por cancel() y lo
## descartan.
##
## Sin salto en cola y en el piso, el rol que termina a la velocidad del slide por exceso
## (`momentum_slide_enter_speed`) le pasa su velocidad al regulador: salis patinando, no corriendo.
func _finish() -> void:
	var queued := _jump_queued
	var power := _jump_power_percent()
	var roll_direction := _direction
	var roll_speed := _speed
	cancel()
	if queued:
		_jump_released = true
		_released_power_percent = power
		_released_direction = roll_direction
	elif _body.is_on_floor():
		_body.floor_slide.engage_momentum(roll_direction * roll_speed)

func _hit_wall() -> bool:
	for index in range(_body.get_slide_collision_count()):
		var collision := _body.get_slide_collision(index)
		if collision == null:
			continue
		var normal := collision.get_normal()
		if absf(normal.y) > WALL_NORMAL_Y:
			continue
		var flat := Vector3(normal.x, 0.0, normal.z)
		if flat.length_squared() < 0.0001:
			continue
		if flat.normalized().dot(_direction) <= WALL_HIT_OPPOSE_DOT:
			return true
	return false

func cancel() -> void:
	is_rolling = false
	_jump_queued = false
	_direction = Vector3.ZERO
	_speed = 0.0
	_ends_at = -INF
	_intensity = 0.0

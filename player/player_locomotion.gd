class_name PlayerLocomotion extends Node
## Bloque (ex PlayerLocomotion.cs): movimiento por input relativo a cámara + attack lunge
## (avance corto en cada golpe). En el suelo el input manda directo; en el aire la velocidad
## de input se conserva (inercia) y el stick solo la empuja a tuning.air_acceleration.
## Expone los helpers de dirección (camera_relative / movement_direction) que reusan dash y
## swing. El snap hacia el target lockeado (LockOn) ajusta movimiento y encare del golpe;
## el reticle en sí lo dueña LockOn.

var last_move_dir := Vector3.ZERO

var _air_velocity := Vector3.ZERO

var _body: Player
var _cam: Camera3D
## Rig de la cámara, si la Camera3D cuelga de uno. Solo se usa para leer el marco de CONTROL, que no
## siempre es el de la cámara (ver camera_relative). Null en probes con una Camera3D suelta.
var _rig: CameraRig
var _lunge_velocity := Vector3.ZERO
var _lunge_start := 0.0
var _lunge_until := 0.0
## Bloqueo de orientacion sin bloquear el movimiento: lo usan ataques que no tienen lunge.
var _facing_lock_until := 0.0
## Bloqueo de movimiento para ataques que toman control de la trayectoria con un Mover.
var _movement_lock_until := 0.0

func setup(body: Player, cam: Camera3D) -> void:
	_body = body
	_cam = cam
	_rig = cam.get_parent() as CameraRig if cam != null else null

## Hay un golpe terrestre en curso (ventana de lunge activa) y qué tan avanzado está (0-1).
## Lo usa el glue para decidir si el dodge cancela el ataque o se buferea hasta que termine.
func is_attacking() -> bool:
	return World.real_now() < _lunge_until

func attack_progress() -> float:
	if _lunge_until <= _lunge_start:
		return 1.0
	return clampf((World.real_now() - _lunge_start) / (_lunge_until - _lunge_start), 0.0, 1.0)

func read_move_input() -> Vector2:
	return Input.get_vector("move_left", "move_right", "move_down", "move_up")

func has_move_input(input: Vector2) -> bool:
	var dz := _body.tuning.move_input_deadzone
	return input.length_squared() >= dz * dz

## Con lock-on, decide si el input apunta claramente al lado opuesto del objetivo (o de la
## direccion fija en `locked-on-targetless`). Usa el plano horizontal para que el mismo gesto sea
## valido en suelo y aire.
func input_is_away_from_locked_target(input: Vector2) -> bool:
	var to_target := _lock_reference_direction()
	if to_target == Vector3.ZERO or not has_move_input(input):
		return false
	var input_dir := camera_relative(input)
	if input_dir.length_squared() < 0.0001:
		return false
	return input_dir.normalized().dot(to_target) <= -0.7

## Equivalente hacia el objetivo (o hacia la direccion fija en `locked-on-targetless`): se usa
## para los gestos ofensivos relativos al lock-on.
func input_is_toward_locked_target(input: Vector2) -> bool:
	var to_target := _lock_reference_direction()
	if to_target == Vector3.ZERO or not has_move_input(input):
		return false
	var input_dir := camera_relative(input)
	if input_dir.length_squared() < 0.0001:
		return false
	return input_dir.normalized().dot(to_target) >= 0.7

## Dirección de input relativa a la cámara, proyectada al plano del suelo.
##
## El marco lo dicta el RIG y no la Camera3D: los desvíos puramente cinemáticos (hoy, el encuadre de
## pared corriéndose hacia un agarre del Brazo) mueven la cámara pero no el control. Si se leyera la
## basis real, mientras la cámara gira hacia el agarre el mismo stick significaría otra dirección de
## mundo, el jugador se iría girando solo y el cono del Brazo dejaría de mirar el filo que estabas
## por agarrar. Ver CameraRig.control_forward.
func camera_relative(input: Vector2) -> Vector3:
	if _cam == null:
		# ponytail: fallback a isométrico fijo 45° si no hay cámara
		return Vector3(input.x, 0.0, -input.y).rotated(Vector3.UP, deg_to_rad(-45.0))
	var fwd := _rig.control_forward() if _rig != null else -_cam.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := fwd.rotated(Vector3.UP, -PI * 0.5)
	return fwd * input.y + right * input.x

func movement_direction(input: Vector2, camera_dir: Vector3) -> Vector3:
	if not has_move_input(input):
		return Vector3.ZERO
	var to_target := _lock_reference_direction()
	if to_target == Vector3.ZERO:
		return camera_dir
	if rad_to_deg(camera_dir.angle_to(to_target)) <= _body.tuning.lock_move_snap_angle:
		return to_target
	return camera_dir

## Devuelve la velocidad horizontal del frame y maneja el facing. En el suelo el input tiene
## autoridad instantánea; en el aire manda la inercia: la velocidad se conserva y el input
## solo la empuja hacia su target a air_acceleration (ya no se invierte el rumbo en un frame).
func tick(delta: float, air_acceleration_scale := 1.0,
		air_idle_velocity := Vector3.ZERO) -> Vector3:
	var input := read_move_input()
	var camera_dir := camera_relative(input)
	var dir := movement_direction(input, camera_dir)
	if World.real_now() < _movement_lock_until:
		_air_velocity = Vector3.ZERO
		return Vector3.ZERO
	# Durante un ataque que fijó su mira, el input puede mover pero no cambia el facing. Y con un
	# estado a cargo del encare (wall slide, rebote) el stick tampoco gira: ese encare lo aplica el
	# glue con el rumbo real, acá solo hay que no pisarlo (ver Player._apply_state_facing).
	if dir != Vector3.ZERO and not _body.facing_is_locked() \
			and World.real_now() >= maxf(_lunge_until, _facing_lock_until):
		set_facing(dir)
	# El sprint escala la velocidad acá, en el consumidor, y nunca sobre el Resource: `move_speed`
	# tiene que seguir valiendo lo mismo para quien la usa como unidad de medida (ver PlayerSprint).
	var target := dir * _body.tuning.move_speed * _body.sprint_scale(PlayerSprint.MOVE_SPEED)
	if _body.is_on_floor():
		# En tierra, un golpe en curso bloquea el input de movimiento: solo manda el lunge del
		# ataque. La dirección ya quedó fijada al entrar (attack_step, hacia el lock/forward).
		if is_attacking():
			_air_velocity = Vector3.ZERO
			return Vector3.ZERO
		# Cargar un ataque obliga a caminar: pisa move_speed mientras dura la carga.
		if _body.combat != null and _body.combat.is_charging():
			target = dir * _body.tuning.ground_charge_move_speed
		target *= _body.ground_surface_move_speed_multiplier()
		_air_velocity = target  # despegar (salto o caída) arranca con la velocidad de carrera
		return target
	# En aire, un golpe en curso tampoco deja steerear con el input, pero preserva el momentum
	# aéreo tal cual (no lo frena a cero): el platforming depende de conservar esa inercia.
	if is_attacking():
		return _air_velocity
	if dir == Vector3.ZERO:
		target = air_idle_velocity
	_air_velocity = _air_velocity.move_toward(target,
			_body.tuning.air_acceleration * air_acceleration_scale * delta)
	return _air_velocity

## Reemplaza la inercia aérea del input (solo el plano horizontal). La llaman los módulos que
## toman el control del movimiento (dash, wall jump, rebote, stun): al devolver el input no
## debe reaparecer una velocidad vieja — el impulso real de esas mecánicas vive en bump_velocity.
func set_air_velocity(v: Vector3) -> void:
	_air_velocity = Vector3(v.x, 0.0, v.z)

## Come una fracción de la inercia aérea sin borrarla (air-hit-stall: cada golpe aéreo conectado
## frena el momentum horizontal). Distinto de set_air_velocity, que la reemplaza de cuajo.
## Si el jugador sigue apretando la dirección, move_toward la reconstruye a air_acceleration: esto
## mata el impulso que TRAÍA, no la capacidad de volver a moverse.
func scale_air_velocity(factor: float) -> void:
	_air_velocity *= clampf(factor, 0.0, 1.0)

## Lunge: el jugador encara la dirección de ataque (target lockeado si existe, si no su
## forward) y avanza un poco durante el golpe.
func attack_step(duration: float) -> void:
	var dir := _attack_direction()
	if dir.length_squared() < 0.0001:
		return
	dir = dir.normalized()
	set_facing(dir)
	_lunge_velocity = dir * (_body.tuning.attack_step_distance / maxf(0.01, duration))
	_lunge_start = World.real_now()
	_lunge_until = World.real_now() + duration

## Hard primero; sin hard, el soft usa el cono del stick de movimiento.
## Sin candidato conserva el frente actual y fija la direccion solo al iniciar el golpe.
func _attack_direction() -> Vector3:
	if _body.lock_on.is_targetless_locked:
		return _body.lock_on.locked_direction
	var target: Node3D = _body.lock_on.attack_target()
	if target != null:
		var to_target := _direction_to(_body.lock_on.aim_point(target))
		if to_target != Vector3.ZERO:
			return to_target
	var dir := _body.forward()
	dir.y = 0.0
	return dir

func lunge_velocity() -> Vector3:
	return _lunge_velocity if World.real_now() < _lunge_until else Vector3.ZERO

func cancel_lunge() -> void:
	_lunge_until = 0.0
	_facing_lock_until = 0.0
	_movement_lock_until = 0.0

## Fija solo el facing por `duration`; no agrega lunge ni altera la velocidad del Player.
func lock_facing(duration: float) -> void:
	_facing_lock_until = maxf(_facing_lock_until, World.real_now() + maxf(0.0, duration))

## Bloquea el input horizontal sin agregar un lunge. El ataque debe limpiar tambien cualquier
## bump si quiere una trayectoria completamente recta.
func lock_movement(duration: float) -> void:
	_movement_lock_until = maxf(_movement_lock_until, World.real_now() + maxf(0.0, duration))
	_air_velocity = Vector3.ZERO

## Suelta el bloqueo de `lock_movement` antes de tiempo. Lo llama el salto: el lock apaga el stick,
## no las acciones, y si sobreviviera al despegue le borraria el avance al salto mientras dure.
func release_movement_lock() -> void:
	_movement_lock_until = 0.0

func set_facing(dir: Vector3) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		return
	flat = flat.normalized()
	_body.look_at(_body.global_position + flat, Vector3.UP)
	last_move_dir = flat


func _lock_target() -> EnemyBase:
	if not _body.lock_on.has_visible_target():
		return null
	return _body.lock_on.current_target

## Eje de referencia del lock-on: hacia el enemigo marcado o, en `locked-on-targetless`, la
## direccion horizontal fijada al mantener R1.
func _lock_reference_direction() -> Vector3:
	var target := _lock_target()
	if target != null and is_instance_valid(target):
		return _direction_to(target.global_position)
	if _body != null and _body.lock_on != null and _body.lock_on.is_targetless_locked:
		return _body.lock_on.locked_direction
	return Vector3.ZERO

func _direction_to(world_position: Vector3) -> Vector3:
	var dir := world_position - _body.global_position
	dir.y = 0.0
	return dir.normalized() if dir.length_squared() > 0.0001 else Vector3.ZERO

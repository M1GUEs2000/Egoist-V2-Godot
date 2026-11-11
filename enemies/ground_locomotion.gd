class_name GroundLocomotion extends Node
## Locomocion reutilizable de agente de suelo (ex GroundLocomotion.cs): chase y roam.

@export var chase_range := 8.0
@export var chase_speed := 3.0
@export var roam_speed := 1.5
@export var roam_radius := 5.0
## Velocidad al buscar al target perdido: mas que pasear, menos que perseguir.
@export var search_speed := 2.2
## Velocidad del strafe: orbitar al target en combate o salir de la trayectoria de un golpe.
## Cuanto mas alta, mas se lee la orbita como intencion y menos como un paso al costado.
@export var strafe_speed := 3.2
## Velocidad a la que retrocede de cara al target al salir de un combo (ver `backpedal`).
@export var backpedal_speed := 2.8
## Cuanto abre la diagonal del esquive. El retroceso SIEMPRE esta (nunca esquiva de puro costado):
## esto es el componente lateral que se le suma cuando el sorteo cae en diagonal. 0 lo vuelve
## siempre retroceso recto; mas alto, diagonales mas abiertas.
@export_range(0.0, 1.5) var evade_diagonal_bias := 0.7
## Segundos sin recibir intent STRAFE tras los cuales el proximo strafe re-sortea el costado.
## Mientras el strafe es continuo el costado se sostiene — re-elegirlo por frame lo haria vibrar.
@export var strafe_side_memory := 0.4
@export var gravity := -25.0
## Segundos moliendo contra geometria antes de dar por trabado al agente y disparar el rodeo.
@export var stuck_time_threshold := 0.5
## Fraccion de la velocidad esperada por debajo de la cual el frame cuenta como trabado. Trabado
## no es "quieto": un cuerpo que resbala contra un muro en diagonal igual avanza un poco.
@export_range(0.0, 1.0) var stuck_speed_fraction := 0.25
## Segundos que dura el rodeo lateral una vez disparado el stuck-check.
@export var stuck_sidestep_time := 0.6

## Distancia a la que el punto de busqueda se da por alcanzado.
const SEARCH_ARRIVE_DISTANCE := 0.4
## Frenado del `arrive_at`: m/s por metro que le falta, con un piso para que termine de llegar.
const ARRIVE_GAIN := 2.0
const ARRIVE_MIN_SPEED := 0.4

var is_busy := false

var _body: CharacterBody3D
var _suspended: Callable
var _spawn_position := Vector3.ZERO
var _roam_target := Vector3.ZERO
var _roam_timer := 0.0
var _last_position := Vector3.ZERO
var _sidestep_until := -999.0
var _sidestep_dir := Vector3.ZERO
var _strafe_sign := 1.0
var _last_strafe_time := -999.0
var _evade_side := 0.0  # -1 diagonal izquierda, 0 retroceso recto, +1 diagonal derecha
var _attempted_move := false  # este frame el agente EMPUJO hacia algun lado (no llego y freno)
var _attack_lunge_direction := Vector3.ZERO
var _attack_lunge_speed := 0.0
var _attack_lunge_remaining := 0.0
var _attack_lunge_until := -999.0
## Metros que el lunge todavia puede recorrer (su `max_distance` menos lo andado): el seguimiento
## puede alargar el recorrido hasta este tope si el objetivo se aleja.
var _attack_lunge_budget := 0.0
## Objetivo que el lunge sigue en vuelo (`track_attack_lunge`); null = direccion fija.
var _attack_lunge_track: Node3D = null
var _attack_lunge_turn_rate := 0.0
var _attack_lunge_stop := 0.0
var _attack_lunge_passing := false
## Mascara de colision que tenia el cuerpo antes de un dash profundo (-1 = no hay uno en curso): el
## dash atraviesa al Player y a los enemigos, y al terminar se devuelve.
var _pass_through_mask := -1
## Velocidad que pidio el ultimo `arrive_at`: frena al llegar, asi que el stuck-check la necesita
## en vez de la del perfil (si no, el frenado se leeria como trabado).
var _arrive_speed := 0.0

func setup(body: CharacterBody3D, suspended: Callable) -> void:
	_body = body
	_suspended = suspended
	_spawn_position = body.global_position
	_roam_target = _spawn_position
	_last_position = _spawn_position

func home_position() -> Vector3:
	return _spawn_position

func run_jump_physics(_delta: float) -> void:
	pass

func execute_intent(blackboard: EnemyAIBlackboard, delta: float) -> void:
	if blackboard == null:
		return
	match blackboard.navigation_intent_kind:
		EnemyAIBlackboard.IntentKind.MOVE_TO:
			if blackboard.navigation_speed_profile == EnemyAIBlackboard.SpeedProfile.ROAM:
				roam(delta, blackboard.navigation_intent_point)
			else:
				move_to(blackboard.navigation_intent_point, delta, blackboard.navigation_stop_distance)
		EnemyAIBlackboard.IntentKind.SEARCH_AT:
			search_last_known(blackboard.navigation_intent_point, delta)
		EnemyAIBlackboard.IntentKind.FOLLOW:
			arrive_at(blackboard.navigation_intent_point, _profile_speed(blackboard.navigation_speed_profile),
					blackboard.navigation_stop_distance, delta)
		EnemyAIBlackboard.IntentKind.FLEE_FROM:
			flee_from(blackboard.navigation_intent_point, delta)
		EnemyAIBlackboard.IntentKind.STRAFE:
			strafe(blackboard.navigation_intent_point, blackboard.navigation_strafe_distance, delta)
		EnemyAIBlackboard.IntentKind.BACKPEDAL:
			backpedal(blackboard.navigation_intent_point, blackboard.navigation_strafe_distance, delta)
		EnemyAIBlackboard.IntentKind.EVADE:
			evade(blackboard.navigation_intent_point, blackboard.navigation_evade_speed, delta)
		EnemyAIBlackboard.IntentKind.HOLD:
			stop(delta)
		EnemyAIBlackboard.IntentKind.FACE:
			face_target(blackboard.navigation_intent_point)
			stop(delta)
		_:
			stop(delta)
	_update_stuck_timer(blackboard, delta)

## `stop_distance` es la distancia a la que se da por llegado: frena y encara, en vez de seguir
## empujando contra el cuerpo del target. Sin ella un melee termina siempre pegado al jugador.
func move_to(world_pos: Vector3, delta: float, stop_distance := 0.0) -> void:
	if _is_suspended() or _body == null:
		return
	var to := world_pos - _body.global_position
	to.y = 0.0
	if to.length() <= stop_distance:
		face_target(world_pos)
		_stop_horizontal(delta)
		return
	if to.length_squared() < 0.01:
		_stop_horizontal(delta)
		return
	_apply_move(to.normalized(), chase_speed, delta)

## Patrulla alrededor de `center` (el intent de roam: su spawn, o su lider en el ecosistema).
func roam(delta: float, center := Vector3.INF) -> void:
	if _is_suspended() or _body == null:
		return
	if center == Vector3.INF:
		center = _spawn_position
	_roam_timer -= delta
	if _roam_timer <= 0.0 or _body.global_position.distance_to(_roam_target) < 0.5:
		var angle := randf() * TAU
		var radius := randf() * roam_radius
		_roam_target = center + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		_roam_timer = randf_range(2.0, 5.0)
	var to := _roam_target - _body.global_position
	to.y = 0.0
	if to.length_squared() > 0.01:
		_apply_move(to.normalized(), roam_speed, delta)
	else:
		_stop_horizontal(delta)

## Va al punto de busqueda a `search_speed`, frenando al llegar (ver `arrive_at`).
func search_last_known(last_known: Vector3, delta: float) -> void:
	arrive_at(last_known, search_speed, SEARCH_ARRIVE_DISTANCE, delta)

## Va a `world_pos` y frena al llegar: la velocidad baja con la distancia que le queda, asi llega
## sin pasarse. Con `_stop_horizontal` a velocidad plena se pasaba medio metro, volvia, se volvia a
## pasar: el rebote de la busqueda. Lo usan la busqueda y la manada.
func arrive_at(world_pos: Vector3, speed: float, stop_distance: float, delta: float) -> void:
	_arrive_speed = 0.0
	if _is_suspended() or _body == null:
		return
	var to := world_pos - _body.global_position
	to.y = 0.0
	var remaining := to.length() - stop_distance
	if remaining <= 0.0 or to.length_squared() < 0.01:
		_stop_horizontal(delta)
		return
	_arrive_speed = minf(speed, ARRIVE_MIN_SPEED + remaining * ARRIVE_GAIN)
	_apply_move(to.normalized(), _arrive_speed, delta)

func flee_from(world_pos: Vector3, delta: float) -> void:
	if _is_suspended() or _body == null:
		return
	var away := _body.global_position - world_pos
	away.y = 0.0
	if away.length_squared() < 0.01:
		away = _body.global_basis.z
	_apply_move(away.normalized(), chase_speed, delta)

## Rodea `around` moviendose perpendicular a el, mirando siempre al punto (no hacia donde
## camina). Con `desired_distance` > 0 mezcla una correccion radial hacia ese ring: mas lejos
## que el ring se acerca, mas cerca retrocede. El costado se sortea al arrancar un strafe y se
## sostiene mientras el intent sea continuo (ver strafe_side_memory).
func strafe(around: Vector3, desired_distance: float, delta: float) -> void:
	if _is_suspended() or _body == null:
		return
	var to_center := around - _body.global_position
	to_center.y = 0.0
	if to_center.length_squared() < 0.01:
		_stop_horizontal(delta)
		return
	if World.now() - _last_strafe_time > strafe_side_memory:
		_strafe_sign = 1.0 if randf() < 0.5 else -1.0
	_last_strafe_time = World.now()
	var radial := to_center.normalized()
	var dir := Vector3.UP.cross(radial) * _strafe_sign
	if desired_distance > 0.0:
		var ring_error := clampf((to_center.length() - desired_distance) / desired_distance, -1.0, 1.0)
		dir = (dir + radial * ring_error).normalized()
	_apply_move(dir, strafe_speed, delta)
	face_target(around)

## Sortea la forma de ESTE esquive: retroceso recto, diagonal izquierda o diagonal derecha.
## Se sortea una vez al agendarlo y se sostiene toda la ventana — reelegirlo por frame lo dejaria
## temblando en el lugar en vez de salir del arco.
func begin_evade() -> void:
	_evade_side = [-1.0, 0.0, 1.0][randi() % 3]

## Compromete un avance de ataque contra la posicion ACTUAL del objetivo. La direccion se fija una
## sola vez: mover el target durante el lunge no curva el recorrido, salvo que despues se pida
## `track_attack_lunge`. `max_distance` es un tope; si
## el objetivo estaba mas cerca, el atacante frena a `stop_distance` de donde lo vio al salir.
## Con `pass_distance` >= 0 es un dash profundo: no frena, sigue de largo esos metros pasado el
## objetivo (con el mismo tope) y atraviesa al Player y a los enemigos mientras dura.
func begin_attack_lunge(target_position: Vector3, max_distance: float, stop_distance: float,
		duration: float, pass_distance := -1.0) -> void:
	if _is_suspended() or _body == null or max_distance <= 0.0 or duration <= 0.0:
		return
	var offset := target_position - _body.global_position
	offset.y = 0.0
	if offset.length_squared() < 0.01:
		return
	var reach := offset.length() + pass_distance if pass_distance >= 0.0 \
			else offset.length() - stop_distance
	var travel := minf(max_distance, maxf(0.0, reach))
	if travel <= 0.0:
		return
	if pass_distance >= 0.0:
		if _pass_through_mask < 0:
			_pass_through_mask = _body.collision_mask
		_body.collision_mask = _pass_through_mask & ~(World.LAYER_PLAYER | World.LAYER_ENEMY)
	_attack_lunge_direction = offset.normalized()
	_attack_lunge_speed = travel / duration
	_attack_lunge_remaining = travel
	_attack_lunge_until = World.now() + duration
	_attack_lunge_budget = max_distance
	_attack_lunge_track = null
	_attack_lunge_passing = pass_distance >= 0.0

## El lunge en curso corrige su direccion hacia `target` mientras vuela, a lo sumo
## `turn_rate_degrees` por segundo. Sin dash profundo, ademas recalcula cuanto le falta para frenar
## a `stop_distance` del objetivo (con el tope de su `max_distance`). Con dash profundo deja de
## seguirlo cuando ya lo paso. Lo usan los ataques enemigo contra enemigo (ver
## `EnemyMeleeAttackOption.lunge_track_turn_rate`).
func track_attack_lunge(target: Node3D, turn_rate_degrees: float, stop_distance: float) -> void:
	if _attack_lunge_remaining <= 0.0 or target == null or turn_rate_degrees <= 0.0:
		return
	_attack_lunge_track = target
	_attack_lunge_turn_rate = turn_rate_degrees
	_attack_lunge_stop = stop_distance

## Ejecuta el lunge activo y devuelve true mientras este tiene autoridad horizontal. No consulta
## de nuevo al target: tanto direccion como distancia quedaron comprometidas al terminar la carga.
func tick_attack_lunge(delta: float) -> bool:
	# Esto corre en TODO ataque, no solo en los que avanzan: sin lunge se sale sin tocar nada, para
	# no dejarle la velocidad del frame anterior en cero a `EnemyBase.attack_step`.
	if _attack_lunge_remaining <= 0.0:
		return false
	if World.now() >= _attack_lunge_until:
		cancel_attack_lunge()
		return false
	if _is_suspended() or _body == null:
		cancel_attack_lunge()
		return false
	_steer_attack_lunge(delta)
	var before := _body.global_position
	var frame_speed := minf(_attack_lunge_speed,
			_attack_lunge_remaining / maxf(0.001, delta))
	_attempted_move = true
	_body.velocity.x = _attack_lunge_direction.x * frame_speed
	_body.velocity.z = _attack_lunge_direction.z * frame_speed
	if World.on_solid_floor(_body):
		_body.velocity.y = -1.0
	else:
		_body.velocity.y += gravity * delta
	_body.move_and_slide()
	var traveled := _body.global_position - before
	traveled.y = 0.0
	_attack_lunge_remaining = maxf(0.0, _attack_lunge_remaining - traveled.length())
	_attack_lunge_budget = maxf(0.0, _attack_lunge_budget - traveled.length())
	face_target(_body.global_position + _attack_lunge_direction)
	if _attack_lunge_remaining <= 0.0:
		cancel_attack_lunge()
		return false
	return true

## Seguimiento en vuelo (`track_attack_lunge`): gira la direccion hacia el objetivo con el tope de
## giro y, sin dash profundo, ajusta lo que falta para frenar frente a el.
func _steer_attack_lunge(delta: float) -> void:
	if _attack_lunge_track == null:
		return
	if not is_instance_valid(_attack_lunge_track):
		_attack_lunge_track = null
		return
	var to_target := _attack_lunge_track.global_position - _body.global_position
	to_target.y = 0.0
	if to_target.length_squared() < 0.0001:
		return
	if _attack_lunge_passing:
		# Ya lo paso: sigue derecho los metros que le quedan, sin darse vuelta.
		if to_target.dot(_attack_lunge_direction) <= 0.0:
			_attack_lunge_track = null
			return
	else:
		_attack_lunge_remaining = minf(_attack_lunge_budget,
				maxf(0.0, to_target.length() - _attack_lunge_stop))
	var max_turn := deg_to_rad(_attack_lunge_turn_rate) * delta
	var angle := _attack_lunge_direction.signed_angle_to(to_target.normalized(), Vector3.UP)
	_attack_lunge_direction = _attack_lunge_direction.rotated(Vector3.UP,
			clampf(angle, -max_turn, max_turn)).normalized()

func cancel_attack_lunge() -> void:
	_attack_lunge_remaining = 0.0
	_attack_lunge_until = -999.0
	_attack_lunge_speed = 0.0
	_attack_lunge_direction = Vector3.ZERO
	_attack_lunge_track = null
	if _body != null and _pass_through_mask >= 0:
		_body.collision_mask = _pass_through_mask
	_pass_through_mask = -1
	if _body != null:
		_body.velocity.x = 0.0
		_body.velocity.z = 0.0

## Esquive reactivo: salta alejandose de `from_point` (el origen del golpe) a `speed` m/s, sin
## dejar de mirarlo. SIEMPRE tiene componente de retroceso; el sorteo solo decide si ademas abre
## en diagonal y hacia que lado. Nunca es un paso de puro costado, que contra un arco ancho no
## saca de la trayectoria.
func evade(from_point: Vector3, speed: float, delta: float) -> void:
	if _is_suspended() or _body == null:
		return
	var to_center := from_point - _body.global_position
	to_center.y = 0.0
	if to_center.length_squared() < 0.01:
		_stop_horizontal(delta)
		return
	var radial := to_center.normalized()
	var lateral := Vector3.UP.cross(radial) * _evade_side * evade_diagonal_bias
	var dir := (-radial + lateral).normalized()
	_attempted_move = true
	_body.velocity.x = dir.x * speed
	_body.velocity.z = dir.z * speed
	if World.on_solid_floor(_body):
		_body.velocity.y = -1.0
	else:
		_body.velocity.y += gravity * delta
	_body.move_and_slide()
	face_target(from_point)

## Retrocede de frente: se aleja de `around` en linea recta sin dejar de mirarlo, hasta ganar
## `desired_distance`. Al llegar frena y encara. Es la salida del combo — gana espacio de cara
## al target, no de espaldas.
func backpedal(around: Vector3, desired_distance: float, delta: float) -> void:
	if _is_suspended() or _body == null:
		return
	var to_center := around - _body.global_position
	to_center.y = 0.0
	if to_center.length() >= desired_distance or to_center.length_squared() < 0.01:
		face_target(around)
		_stop_horizontal(delta)
		return
	_attempted_move = true
	var away := _detour_direction(-to_center.normalized())
	_body.velocity.x = away.x * backpedal_speed
	_body.velocity.z = away.z * backpedal_speed
	if World.on_solid_floor(_body):
		_body.velocity.y = -1.0
	else:
		_body.velocity.y += gravity * delta
	_body.move_and_slide()
	face_target(around)

func stop(delta: float) -> void:
	if _body == null:
		return
	_stop_horizontal(delta)

func face_target(world_pos: Vector3) -> void:
	if _body == null:
		return
	var to := world_pos - _body.global_position
	to.y = 0.0
	if to.length_squared() > 0.01:
		_body.look_at(_body.global_position + to.normalized(), Vector3.UP)

## Encara girando a `max_degrees_per_second` como mucho, en vez de teletransportar la mirada.
## Es lo que compromete un ataque: durante el combo el enemigo ya no puede reorientarse a
## voluntad hacia donde el jugador esquivo.
func face_target_clamped(world_pos: Vector3, max_degrees_per_second: float, delta: float) -> void:
	if _body == null:
		return
	var to := world_pos - _body.global_position
	to.y = 0.0
	if to.length_squared() < 0.01:
		return
	var desired := atan2(-to.x, -to.z)
	var max_step := deg_to_rad(max_degrees_per_second) * delta
	var step := clampf(angle_difference(_body.rotation.y, desired), -max_step, max_step)
	_body.rotation.y += step

func _apply_move(dir: Vector3, speed: float, delta: float) -> void:
	_attempted_move = true
	dir = _detour_direction(dir)
	face_target(_body.global_position + dir)
	var unstack := World.character_unstack_velocity(_body, World.CHARACTER_UNSTACK_SPEED)
	_body.velocity.x = dir.x * speed + unstack.x
	_body.velocity.z = dir.z * speed + unstack.z
	if World.on_solid_floor(_body):
		_body.velocity.y = -1.0
	else:
		_body.velocity.y += gravity * delta
	_body.move_and_slide()

func _stop_horizontal(delta: float) -> void:
	var unstack := World.character_unstack_velocity(_body, World.CHARACTER_UNSTACK_SPEED)
	_body.velocity.x = _approach(_body.velocity.x, 0.0, chase_speed * delta) + unstack.x
	_body.velocity.z = _approach(_body.velocity.z, 0.0, chase_speed * delta) + unstack.z
	if World.on_solid_floor(_body):
		_body.velocity.y = -1.0
	else:
		_body.velocity.y += gravity * delta
	_body.move_and_slide()

func _is_suspended() -> bool:
	return _suspended.is_valid() and _suspended.call()

func _approach(value: float, target: float, amount: float) -> float:
	if value < target:
		return minf(value + amount, target)
	return maxf(value - amount, target)

## Stuck-check (no-negociable de H1, ver ai_spec/leaf_tasks.yaml#locomotion_contract): en linea
## recta, sin navmesh, un agente que empuja un muro del greybox lo empuja para siempre. Se compara
## lo que recorrio contra lo que ESPERABA recorrer; si se queda corto el tiempo suficiente, dispara
## el rodeo. El dia que entre navmesh, esto pasa a ser un repath sin tocar la decision.
func _update_stuck_timer(blackboard: EnemyAIBlackboard, delta: float) -> void:
	if _body == null:
		return
	var moved := _body.global_position.distance_to(_last_position)
	_last_position = _body.global_position
	var attempted := _attempted_move
	_attempted_move = false
	# Solo cuenta como trabado el que EMPUJA y no avanza. Mirar el intent no alcanza: los handlers
	# frenan solos al llegar a destino (cada uno con su umbral), y un agente parado sobre su punto
	# se leeria como trabado y haria un rodeo espurio. `_apply_move` es el unico movimiento real.
	if not attempted:
		blackboard.navigation_stuck_timer = 0.0
		return
	if moved < _intent_speed(blackboard) * delta * stuck_speed_fraction:
		blackboard.navigation_stuck_timer += delta
	else:
		blackboard.navigation_stuck_timer = 0.0
	if blackboard.navigation_stuck_timer >= stuck_time_threshold:
		# Orbitando, el rodeo es perpendicular a su frente: o empuja para el mismo lado del muro o
		# anula la orbita y lo deja parado. Trabado en el strafe, da vuelta la orbita.
		if blackboard.navigation_intent_kind == EnemyAIBlackboard.IntentKind.STRAFE:
			blackboard.navigation_stuck_timer = 0.0
			_strafe_sign = -_strafe_sign
		else:
			_begin_sidestep(blackboard)

## Rodeo: elige un costado y lo mantiene `stuck_sidestep_time`. El costado se sortea una vez y se
## sostiene — reelegirlo cada frame lo dejaria vibrando contra el muro en vez de bordearlo.
func _begin_sidestep(blackboard: EnemyAIBlackboard) -> void:
	blackboard.navigation_stuck_timer = 0.0
	var forward := -_body.global_basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD
	var side := Vector3.UP.cross(forward.normalized())
	_sidestep_dir = side if randf() < 0.5 else -side
	_sidestep_until = World.now() + stuck_sidestep_time

## Mientras dura el rodeo, la direccion deseada se mezcla con la perpendicular: el agente bordea
## el obstaculo sin dejar de progresar hacia su intent (una perpendicular pura lo haria orbitar).
func _detour_direction(dir: Vector3) -> Vector3:
	if World.now() >= _sidestep_until:
		return dir
	return (dir + _sidestep_dir).normalized()

func _profile_speed(profile: EnemyAIBlackboard.SpeedProfile) -> float:
	match profile:
		EnemyAIBlackboard.SpeedProfile.ROAM:
			return roam_speed
		EnemyAIBlackboard.SpeedProfile.SEARCH:
			return search_speed
	return chase_speed

func _intent_speed(blackboard: EnemyAIBlackboard) -> float:
	if blackboard.navigation_intent_kind == EnemyAIBlackboard.IntentKind.SEARCH_AT \
			or blackboard.navigation_intent_kind == EnemyAIBlackboard.IntentKind.FOLLOW:
		return _arrive_speed
	if blackboard.navigation_intent_kind == EnemyAIBlackboard.IntentKind.STRAFE:
		return strafe_speed
	if blackboard.navigation_intent_kind == EnemyAIBlackboard.IntentKind.BACKPEDAL:
		return backpedal_speed
	if blackboard.navigation_intent_kind == EnemyAIBlackboard.IntentKind.EVADE:
		return blackboard.navigation_evade_speed
	if blackboard.navigation_speed_profile == EnemyAIBlackboard.SpeedProfile.ROAM:
		return roam_speed
	return chase_speed

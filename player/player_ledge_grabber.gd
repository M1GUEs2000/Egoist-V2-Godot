class_name PlayerLedgeGrabber extends Node
## Agarre automático de cornisas: detecta una pared alcanzable y su superficie superior,
## suspende el Player fuera de la pared y, al pedir salto, lo trepa hasta arriba.

enum State { NONE, HANGING, CLIMBING }

var _body: Player
var _body_collision: CollisionShape3D
var _state: State = State.NONE
var _ledge_normal: Vector3 = Vector3.ZERO
var _hang_position: Vector3 = Vector3.ZERO
var _climb_start: Vector3 = Vector3.ZERO
var _climb_target: Vector3 = Vector3.ZERO
var _climb_exit_momentum: Vector3 = Vector3.ZERO
var _is_direct_climb := false
var _climb_started_at: float = -INF

func setup(body: Player) -> void:
	_body = body
	_body_collision = body.get_node_or_null("CollisionShape3D") as CollisionShape3D

func is_grabbing() -> bool:
	return _state != State.NONE

func try_grab(
		approach_velocity: Vector3,
		wall_slide_normal := Vector3.ZERO,
		force_direct_climb := false) -> bool:
	if _body == null or _state != State.NONE:
		return false
	var tuning: PlayerTuning = _body.tuning
	if not tuning.ledge_grab_enabled or _body.is_on_floor():
		return false
	var direction: Vector3 = Vector3(approach_velocity.x, 0.0, approach_velocity.z)
	var slide_normal: Vector3 = Vector3(wall_slide_normal.x, 0.0, wall_slide_normal.z)
	if slide_normal.length_squared() >= 0.0001:
		# La normal del wall slide apunta hacia afuera; para detectar la tapa raycasteamos al muro.
		direction = -slide_normal.normalized()
	elif direction.length_squared() < 0.0001:
		direction = _body.forward()
	if direction.length_squared() < 0.0001:
		return false
	direction = direction.normalized()

	var space: PhysicsDirectSpaceState3D = _body.get_world_3d().direct_space_state
	var hitbox_band: Vector2 = _get_hitbox_band()
	if hitbox_band.y <= hitbox_band.x:
		return false
	var hitbox_middle_y: float = (hitbox_band.x + hitbox_band.y) * 0.5
	# Se prueban raycasts en la mitad inferior y superior: la altura de la tapa
	# decide si el Player trepa directo o se queda colgado.
	var wall_origin: Vector3 = Vector3(
			_body.global_position.x, hitbox_band.x, _body.global_position.z)
	var wall_hit: Dictionary = _raycast(
			space, wall_origin, wall_origin + direction * tuning.ledge_grab_forward_probe_distance)
	if wall_hit.is_empty():
		wall_origin.y = hitbox_middle_y
		wall_hit = _raycast(
				space, wall_origin, wall_origin + direction * tuning.ledge_grab_forward_probe_distance)
	if wall_hit.is_empty():
		wall_origin.y = hitbox_band.y - tuning.ledge_grab_top_probe_margin
		wall_hit = _raycast(
				space, wall_origin, wall_origin + direction * tuning.ledge_grab_forward_probe_distance)
	if wall_hit.is_empty():
		return false
	var wall_normal: Vector3 = wall_hit.get("normal", Vector3.ZERO)
	if absf(wall_normal.y) > tuning.ledge_grab_max_wall_normal_y:
		return false
	wall_normal.y = 0.0
	if wall_normal.length_squared() < 0.0001:
		return false
	wall_normal = wall_normal.normalized()

	var wall_position: Vector3 = wall_hit.get("position", Vector3.ZERO)
	var top_from: Vector3 = (
			wall_position - wall_normal * tuning.ledge_grab_top_inset
			+ Vector3.UP * (hitbox_band.y - wall_position.y + tuning.ledge_grab_top_probe_margin))
	var top_hit: Dictionary = _raycast(
			space, top_from,
			top_from - Vector3.UP * (
					hitbox_band.y - hitbox_band.x
					+ tuning.ledge_grab_top_probe_margin * 2.0))
	if top_hit.is_empty():
		return false
	var top_normal: Vector3 = top_hit.get("normal", Vector3.ZERO)
	if top_normal.dot(Vector3.UP) < tuning.ledge_grab_min_top_normal_y:
		return false
	var top_position: Vector3 = top_hit.get("position", Vector3.ZERO)
	if top_position.y < hitbox_band.x or top_position.y > hitbox_band.y:
		return false
	# Desde el lado exterior de la pared se mide hacia abajo. Si hay suelo a
	# 1 m o menos bajo el borde, es un obstáculo bajo y no se puede agarrar.
	var ground_from: Vector3 = (
			top_position + wall_normal * tuning.ledge_grab_top_inset
			+ Vector3.UP * tuning.ledge_grab_ground_probe_start_offset)
	var ground_hit: Dictionary = _raycast(
			space, ground_from,
			ground_from - Vector3.UP * tuning.ledge_grab_ground_probe_depth)
	if not ground_hit.is_empty():
		var ground_position: Vector3 = ground_hit.get("position", Vector3.ZERO)
		if top_position.y - ground_position.y <= tuning.ledge_grab_min_height_from_ground:
			return false
	if force_direct_climb or top_position.y <= hitbox_middle_y:
		_start_direct_climb(top_position, wall_normal, approach_velocity)
		return true
	var hang_position: Vector3 = (
		top_position + wall_normal * tuning.ledge_grab_hang_wall_offset
		- Vector3.UP * tuning.ledge_grab_hang_body_offset)

	_ledge_normal = wall_normal
	_hang_position = hang_position
	_body.global_position = _hang_position
	_body.velocity = Vector3.ZERO
	_body.vertical_velocity = 0.0
	_face_ledge()
	_state = State.HANGING
	return true

## Pedido de salto colgado. Sin input (o input hacia la pared, dentro del cono
## `ledge_climb_forward_cone_angle`) trepa como siempre; hacia cualquier otro lado suelta la
## cornisa con un salto direccional (ver `_jump_away`).
func try_climb(raw_input := Vector2.ZERO) -> bool:
	if _body == null or _state != State.HANGING:
		return false
	if _wants_jump_away(raw_input):
		_jump_away(raw_input)
		return true
	_climb_start = _body.global_position
	_climb_target = (
			_hang_position
			- _ledge_normal * (
					_body.tuning.ledge_grab_hang_wall_offset
					+ _body.tuning.ledge_climb_forward_offset)
			+ Vector3.UP * (
					_body.tuning.ledge_grab_hang_body_offset
					+ _body.tuning.ledge_climb_body_height))
	_climb_exit_momentum = Vector3.ZERO
	_is_direct_climb = false
	_climb_started_at = World.now()
	_state = State.CLIMBING
	return true

## True si el input, medido contra encarar la pared, cae fuera del cono de trepada. Sin input
## nunca es true: colgarse sin tocar el stick siempre trepa.
func _wants_jump_away(raw_input: Vector2) -> bool:
	if _body == null or not _body.locomotion.has_move_input(raw_input):
		return false
	var input_dir: Vector3 = _body.locomotion.camera_relative(raw_input)
	var flat := Vector3(input_dir.x, 0.0, input_dir.z)
	if flat.length_squared() < 0.0001:
		return false
	# -_ledge_normal apunta hacia la pared: pedir eso significa "quiero trepar", igual que al
	# acercarse para agarrarse.
	var forward_alignment: float = (-_ledge_normal).dot(flat.normalized())
	var edge: float = cos(deg_to_rad(clampf(_body.tuning.ledge_climb_forward_cone_angle, 1.0, 179.0)))
	return forward_alignment < edge

## Suelta la cornisa y sale despedido en la direccion del stick, reusando el rebote del Brazo
## (PlayerWallSlide.launch_from_support) a una fraccion recortada de su potencia
## (`ledge_jump_away_power_percent`) en vez de la potencia plena que usa el agarre del Brazo.
func _jump_away(raw_input: Vector2) -> void:
	var normal := _ledge_normal
	var aim := _body.locomotion.camera_relative(raw_input)
	var power := _body.tuning.ledge_jump_away_power_percent
	release()
	_body.wall_slide.launch_from_support(normal, aim, power)

func _start_direct_climb(top_position: Vector3, wall_normal: Vector3, approach_velocity: Vector3) -> void:
	_ledge_normal = wall_normal
	_climb_start = _body.global_position
	_climb_target = (
			top_position - wall_normal * _body.tuning.ledge_climb_forward_offset
			+ Vector3.UP * _body.tuning.ledge_climb_body_height)
	_climb_exit_momentum = Vector3(
			approach_velocity.x, 0.0, approach_velocity.z) * _body.tuning.ledge_auto_climb_momentum_scale
	_is_direct_climb = true
	_climb_started_at = World.now()
	_state = State.CLIMBING

func tick(delta: float) -> void:
	if _body == null or _state == State.NONE:
		return
	if _state == State.HANGING:
		_shimmy(delta)
		_body.global_position = _hang_position
		_body.velocity = Vector3.ZERO
		_body.vertical_velocity = 0.0
		_face_ledge()
		return

	var duration: float = maxf(
			0.001,
			_body.tuning.ledge_auto_climb_duration if _is_direct_climb else _body.tuning.ledge_climb_duration)
	var progress: float = clampf((World.now() - _climb_started_at) / duration, 0.0, 1.0)
	var eased_progress: float = progress * progress * (3.0 - 2.0 * progress)
	var next_position: Vector3
	if _is_direct_climb:
		# Una única curva evita el frenazo entre subir y avanzar de la trepada baja.
		var crest_y: float = maxf(_climb_start.y, _climb_target.y) \
				+ _body.tuning.ledge_auto_climb_arc_height
		var first_control: Vector3 = Vector3(
				_climb_start.x, crest_y, _climb_start.z)
		var second_control: Vector3 = Vector3(
				_climb_target.x, crest_y, _climb_target.z)
		next_position = _climb_start.bezier_interpolate(
				first_control, second_control, _climb_target, eased_progress)
	else:
		var lift_target: Vector3 = Vector3(
				_climb_start.x, _climb_target.y, _climb_start.z)
		if progress < 0.55:
			var lift_progress: float = progress / 0.55
			var lift_eased: float = lift_progress * lift_progress * (3.0 - 2.0 * lift_progress)
			next_position = _climb_start.lerp(lift_target, lift_eased)
		else:
			var advance_progress: float = (progress - 0.55) / 0.45
			var advance_eased: float = (
					advance_progress * advance_progress
					* (3.0 - 2.0 * advance_progress))
			next_position = lift_target.lerp(_climb_target, advance_eased)
	_body.global_position = next_position
	_body.velocity = Vector3.ZERO
	_body.vertical_velocity = 0.0
	_face_ledge()
	if progress >= 1.0:
		_body.global_position = _climb_target
		var exit_momentum: Vector3 = _climb_exit_momentum
		release()
		_body.bump_velocity = exit_momentum

## Desplaza `_hang_position` a lo largo de la tangente horizontal de la pared segun el input
## lateral. Valida la posicion candidata con `_probe_shimmy` antes de aceptarla: sin pared+tapa
## validas ahi, el frame no mueve nada — te frenas en el borde en vez de quedar colgado del aire.
func _shimmy(delta: float) -> void:
	if _body == null:
		return
	var raw_input: Vector2 = _body.locomotion.read_move_input()
	if not _body.locomotion.has_move_input(raw_input):
		return
	var tangent: Vector3 = Vector3.UP.cross(_ledge_normal)
	tangent.y = 0.0
	if tangent.length_squared() < 0.0001:
		return
	tangent = tangent.normalized()
	var input_dir: Vector3 = _body.locomotion.camera_relative(raw_input)
	var lateral: float = Vector3(input_dir.x, 0.0, input_dir.z).dot(tangent)
	if absf(lateral) < 0.0001:
		return
	var tuning: PlayerTuning = _body.tuning
	var candidate: Vector3 = _hang_position + tangent * lateral * tuning.ledge_shimmy_speed * delta
	var probe: Dictionary = _probe_shimmy(candidate)
	if probe.is_empty():
		return
	var wall_normal: Vector3 = probe.get("wall_normal", _ledge_normal)
	var top_position: Vector3 = probe.get("top_position", Vector3.ZERO)
	_ledge_normal = wall_normal
	_hang_position = (
			top_position + wall_normal * tuning.ledge_grab_hang_wall_offset
			- Vector3.UP * tuning.ledge_grab_hang_body_offset)

## Version simplificada del par de raycasts de `try_grab` (pared + tapa), a la altura media de la
## hitbox, para validar una posicion de shimmy candidata. Exige que la pared nueva no se aparte
## demasiado de la normal actual (0.5 ~ 60°) para no saltar de golpe a la vuelta de una esquina.
func _probe_shimmy(candidate_hang_position: Vector3) -> Dictionary:
	if _body_collision == null:
		return {}
	var tuning: PlayerTuning = _body.tuning
	var hitbox_band: Vector2 = _get_hitbox_band()
	if hitbox_band.y <= hitbox_band.x:
		return {}
	var space: PhysicsDirectSpaceState3D = _body.get_world_3d().direct_space_state
	var wall_xz: Vector3 = candidate_hang_position + _ledge_normal * tuning.ledge_grab_hang_wall_offset
	var wall_origin: Vector3 = Vector3(wall_xz.x, (hitbox_band.x + hitbox_band.y) * 0.5, wall_xz.z)
	var wall_hit: Dictionary = _raycast(
			space, wall_origin, wall_origin - _ledge_normal * tuning.ledge_grab_forward_probe_distance)
	if wall_hit.is_empty():
		return {}
	var wall_normal: Vector3 = wall_hit.get("normal", Vector3.ZERO)
	wall_normal.y = 0.0
	if wall_normal.length_squared() < 0.0001 or wall_normal.dot(_ledge_normal) < 0.5:
		return {}
	wall_normal = wall_normal.normalized()
	var wall_position: Vector3 = wall_hit.get("position", Vector3.ZERO)
	var top_from: Vector3 = (
			wall_position - wall_normal * tuning.ledge_grab_top_inset
			+ Vector3.UP * (hitbox_band.y - wall_position.y + tuning.ledge_grab_top_probe_margin))
	var top_hit: Dictionary = _raycast(
			space, top_from,
			top_from - Vector3.UP * (
					hitbox_band.y - hitbox_band.x
					+ tuning.ledge_grab_top_probe_margin * 2.0))
	if top_hit.is_empty():
		return {}
	var top_normal: Vector3 = top_hit.get("normal", Vector3.ZERO)
	if top_normal.dot(Vector3.UP) < tuning.ledge_grab_min_top_normal_y:
		return {}
	var top_position: Vector3 = top_hit.get("position", Vector3.ZERO)
	if top_position.y < hitbox_band.x or top_position.y > hitbox_band.y:
		return {}
	return {"wall_normal": wall_normal, "top_position": top_position}

func release() -> void:
	_state = State.NONE
	_ledge_normal = Vector3.ZERO
	_hang_position = Vector3.ZERO
	_climb_start = Vector3.ZERO
	_climb_target = Vector3.ZERO
	_climb_exit_momentum = Vector3.ZERO
	_is_direct_climb = false
	_climb_started_at = -INF

func _raycast(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	var params: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
	params.from = from
	params.to = to
	params.collision_mask = World.LAYER_WORLD
	params.exclude = [_body.get_rid()]
	return space.intersect_ray(params)

func _get_hitbox_band() -> Vector2:
	if _body_collision == null:
		return Vector2.ZERO
	var capsule: CapsuleShape3D = _body_collision.shape as CapsuleShape3D
	if capsule == null:
		return Vector2.ZERO
	var half_height: float = capsule.height * 0.5 * _body_collision.global_basis.get_scale().y
	var middle_y: float = _body_collision.global_position.y
	return Vector2(middle_y - half_height, middle_y + half_height)

func _face_ledge() -> void:
	if _ledge_normal.length_squared() < 0.0001:
		return
	_body.look_at(_body.global_position - _ledge_normal, Vector3.UP)

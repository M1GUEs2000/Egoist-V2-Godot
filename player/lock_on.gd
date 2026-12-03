class_name LockOn extends Node3D
## Lock-on por botón tipo Dark Souls (ex sistema direccional tipo Hades). `toggle_lock()`
## ancla un target persistente (el más centrado en cámara, dentro de rango/cono) que ya no se
## recalcula solo — se suelta con el mismo botón o si el target muere/sale de rango.
## Con lock activo, camera_left/camera_right cambia un target por gesto y exige volver a neutral.
## CameraRig deja de rotar libre mientras `is_locked`.
## El hard conserva el gate de armas afuera. El soft usa una dona tenue y recurso propio.
## El soft ademas elige objetivos que no son enemigos (los bloques de traversal): todo nodo del
## grupo SOFT_TARGET_GROUP que exponga `can_be_soft_targeted`, `lock_on_aim_point` y
## `lock_on_top_position`. El hard y el Brazo siguen siendo solo de enemigos.

## Grupo de los objetivos del soft que no son enemigos (hoy: TraversalBlock).
const SOFT_TARGET_GROUP := &"soft_lock_target"

## Recurso independiente de asistencia y visibilidad del soft lock-on.
@export var soft_lock_on: SoftLockOnTuning

## Alturas del rayo de linea de vista: del pecho del jugador al torso del enemigo (el mismo 0.8 que
## usa Perception para mirar al jugador). Ninguna seleccion de enemigo ve a traves del mundo.
const SIGHT_FROM_HEIGHT := 1.0
const SIGHT_TO_HEIGHT := 0.8

var current_target: EnemyBase = null
var is_locked := false
## Estado `locked-on-targetless`: activo mientras se mantiene R1 (`lock_on`) sin enemigo marcado.
## Fija el encare en `locked_direction` y habilita los inputs direccionales respecto a ese frente.
var is_targetless_locked := false
var locked_direction := Vector3.FORWARD
## Enemigo o bloque de traversal (ver SOFT_TARGET_GROUP).
var soft_target: Node3D = null

var _body: Player
var _cam: Camera3D
var _cycle_input_armed := true
var _cycle_cooldown := 0.0
var _soft_direction: Vector3 = Vector3.ZERO
## Ultima vez que el target del hard estuvo a la vista. De aca corre `lock_lost_sight_grace`.
var _target_seen_at := -999.0

@onready var _reticle: MeshInstance3D = $Reticle
@onready var _reticle_material: ShaderMaterial = _reticle.get_surface_override_material(0)
@onready var _target_landing: LandingIndicator = $TargetLandingIndicator

func setup(body: Player, cam: Camera3D) -> void:
	_body = body
	_cam = cam
	_soft_direction = body.forward()
	_reticle.visible = false
	_reticle_material.set_shader_parameter("fill", 1.0)
	_target_landing.enabled = false

## Target visible (reticle sobre cabeza) solo con lock activo y armas afuera si el tuning lo exige.
func has_visible_target() -> bool:
	return is_locked and current_target != null and _is_weapons_out()

## No activa el hard ni sus gestos. Se resuelve tambien al atacar para leer el input actual.
## Sin hard puede devolver un bloque de traversal: apuntarle va a `aim_point`, no a su pie.
func attack_target() -> Node3D:
	if is_locked:
		return current_target if _target_still_valid(current_target) else null
	_update_soft_target()
	return soft_target

## Solo corrige el encare inicial. No modifica caminar, esquivar, camara ni homing.
func assist_attack_facing() -> void:
	if is_locked or _body == null or _body.facing_is_locked():
		return
	var target := attack_target()
	if target == null:
		return
	var direction := aim_point(target) - _body.global_position
	direction.y = 0.0
	if direction.length_squared() > 0.0001:
		_body.locomotion.set_facing(direction)

func _update_soft_target() -> void:
	soft_target = null
	if is_locked or _body == null or soft_lock_on == null or not soft_lock_on.enabled:
		return
	var input := _body.locomotion.read_move_input()
	if _body.locomotion.has_move_input(input):
		_soft_direction = _body.locomotion.camera_relative(input).normalized()
	# Al soltar el stick conserva la intencion, sin realimentarla con el giro asistido.
	var best_distance: float = INF
	for candidate in _soft_candidates():
		var offset := aim_point(candidate) - _body.global_position
		var distance := offset.length()
		if distance > soft_lock_on.max_range or distance >= best_distance:
			continue
		var flat := Vector3(offset.x, 0.0, offset.z)
		if flat.length_squared() < 0.0001:
			continue
		if rad_to_deg(_soft_direction.angle_to(flat)) > soft_lock_on.half_angle:
			continue
		if absf(rad_to_deg(atan2(offset.y, flat.length()))) > soft_lock_on.vertical_half_angle:
			continue
		if not can_see(candidate):
			continue
		soft_target = candidate
		best_distance = distance

## Enemigos golpeables y bloques de traversal que hoy responden. Mismo filtro para los dos: el que
## gana es el mas cercano dentro del cono, sea lo que sea.
func _soft_candidates() -> Array[Node3D]:
	var result: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as EnemyBase
		if enemy != null and enemy.can_receive_hit():
			result.append(enemy)
	for node in get_tree().get_nodes_in_group(SOFT_TARGET_GROUP):
		var target := node as Node3D
		if target != null and target.call(&"can_be_soft_targeted"):
			result.append(target)
	return result

## Adonde se apunta un objetivo: el enemigo en su origen (como siempre), un bloque en su nucleo,
## que es lo que se golpea. Lo usan la seleccion del soft y el tracking del X cargado aereo.
func aim_point(target: Node3D) -> Vector3:
	if target.has_method(&"lock_on_aim_point"):
		return target.call(&"lock_on_aim_point")
	return target.global_position

## Ancla/suelta el lock-on. Al anclar, elige el enemigo más centrado en cámara dentro de
## rango/cono (ver `_best_camera_target`).
func toggle_lock() -> void:
	if is_locked:
		_release()
	else:
		_acquire()

## Cambia el target lockeado al vecino en rango, ordenado izquierda→derecha respecto a cámara.
## `direction`: -1 (camera_left) o +1 (camera_right).
func cycle_target(direction: int) -> void:
	if not is_locked or current_target == null:
		return
	# El target actual se queda en la lista aunque este tapado: hace falta para ubicar al vecino.
	var candidates: Array[EnemyBase] = []
	for enemy in _targets_in_range():
		if enemy == current_target or can_see(enemy):
			candidates.append(enemy)
	if candidates.size() <= 1:
		return
	var cam_fwd := _camera_forward()
	var cam_right := _camera_right()
	candidates.sort_custom(func(a: EnemyBase, b: EnemyBase) -> bool:
		return _screen_angle(a, cam_fwd, cam_right) < _screen_angle(b, cam_fwd, cam_right))
	var idx := candidates.find(current_target)
	if idx == -1:
		return
	current_target = candidates[wrapi(idx + direction, 0, candidates.size())]
	_target_seen_at = World.real_now()

## Enemigo más cercano dentro del cono de `direction` (rango + ángulo horizontal/vertical),
## SIN tocar el lock activo. Lo usa PlayerLocomotion para el snap del golpe cuando no hay lock.
##
## Acá el cono SÍ nace en el jugador y se mide contra un eje del jugador (`direction`), así que los
## dos marcos coinciden y la geometría es correcta. Por eso usa sus propios tuneables
## (`attack_snap_half_angle`/`lock_vertical_half_angle`) y no los del lock-on, que vive en el marco
## de la cámara: compartirlos hacía que recalibrar uno rompiera el feel del otro.
func nearest_in_cone(direction: Vector3) -> EnemyBase:
	var dir := direction
	dir.y = 0.0
	if dir.length_squared() < 0.0001:
		return null
	dir = dir.normalized()
	var best: EnemyBase = null
	var best_dist := INF
	for enemy in _targets_in_range():
		var to := enemy.global_position - _body.global_position
		var horiz := to
		horiz.y = 0.0
		var horiz_dist := horiz.length()
		if horiz_dist < 0.01:
			continue
		if rad_to_deg(dir.angle_to(horiz)) > _body.tuning.attack_snap_half_angle:
			continue
		var vertical_angle := rad_to_deg(atan2(to.y, horiz_dist))
		if absf(vertical_angle) > _body.tuning.lock_vertical_half_angle:
			continue
		var dist := to.length()
		if dist < best_dist and can_see(enemy):
			best_dist = dist
			best = enemy
	return best

func _process(delta: float) -> void:
	delta = World.unscaled_delta(delta)  # corre al ritmo del Player: la camara lenta no lo frena
	if _body == null:
		return
	if is_targetless_locked:
		if not Input.is_action_pressed("lock_on") or _body.is_stunned():
			_release()
	elif is_locked and not _target_still_valid(current_target):
		if Input.is_action_pressed("lock_on") and not _body.is_stunned():
			_enter_targetless_lock()
		else:
			_release()
	elif is_locked:
		# Perderlo de vista suelta el lock, con una gracia corta para que rozar una esquina no lo corte.
		if can_see(current_target):
			_target_seen_at = World.real_now()
		elif World.real_now() - _target_seen_at > _body.tuning.lock_lost_sight_grace:
			_release()
	_update_cycle_input(delta)
	_update_soft_target()
	var has_target := has_visible_target()
	var displayed_target: Node3D = current_target if has_target else soft_target
	_reticle.visible = is_instance_valid(displayed_target)
	# El ring de aterrizaje del target reusa LandingIndicator: solo se muestra mientras
	# hay lock-on activo (el propio LandingIndicator filtra si el target no esta en el aire).
	_target_landing.enabled = has_target
	_target_landing.source = current_target
	if _reticle.visible:
		_reticle.global_position = head_position(displayed_target)
		_reticle_material.set_shader_parameter("fill", _target_health_ratio(displayed_target))
		_reticle_material.set_shader_parameter("opacity",
				1.0 if has_target else soft_lock_on.reticle_opacity)

## Un flick cambia una sola vez. Sostener el stick no repite; volver por debajo del umbral de
## release rearma ambos lados. El cooldown filtra rebotes rapidos, pero no genera auto-repeat.
func _update_cycle_input(delta: float) -> void:
	_cycle_cooldown = maxf(0.0, _cycle_cooldown - delta)
	var input := Input.get_axis("camera_left", "camera_right")
	var release_threshold := minf(_body.tuning.lock_cycle_release_threshold,
			_body.tuning.lock_cycle_press_threshold)
	if absf(input) <= release_threshold:
		_cycle_input_armed = true
		return
	if absf(input) < _body.tuning.lock_cycle_press_threshold:
		return
	if not is_locked or _body.is_stunned() or not _cycle_input_armed:
		_cycle_input_armed = false
		return
	_cycle_input_armed = false
	if _cycle_cooldown > 0.0:
		return
	cycle_target(int(signf(input)))
	_cycle_cooldown = _body.tuning.lock_cycle_cooldown

## Fraccion de vida restante del target (1 = intacto, 0 = a punto de morir). El shader del
## reticle usa esto para "vaciar" la dona a medida que se le pega (ver reticle_fill.gdshader).
## Lo que no es enemigo (un bloque de traversal) muestra la dona llena.
func _target_health_ratio(target: Node3D) -> float:
	if target is not EnemyBase:
		return 1.0
	var enemy := target as EnemyBase
	if enemy.health == null or enemy.health.max_health <= 0.0:
		return 1.0
	return clampf(enemy.health.current / enemy.health.max_health, 0.0, 1.0)

func _is_weapons_out() -> bool:
	return not _body.tuning.lock_require_weapons_out or _body.combat.weapons_out()

## Suelta el estado `locked-on-targetless` al soltar el boton R1 (`lock_on`).
func on_lock_released() -> void:
	if is_targetless_locked:
		_release()

func _acquire() -> void:
	var best := _best_camera_target()
	if best == null:
		if _body != null and Input.is_action_pressed("lock_on") and not _body.is_stunned():
			_enter_targetless_lock()
		return
	current_target = best
	is_locked = true
	is_targetless_locked = false
	_target_seen_at = World.real_now()
	_cycle_input_armed = absf(Input.get_axis("camera_left", "camera_right")) \
			<= _body.tuning.lock_cycle_release_threshold

func _enter_targetless_lock() -> void:
	current_target = null
	is_locked = true
	is_targetless_locked = true
	var fwd := _body.forward()
	fwd.y = 0.0
	locked_direction = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD

## Suelta todo objetivo, hard y soft. Lo llama el boton de respawn ANTES de liberar a los enemigos:
## seguir apuntando a uno liberado crashea.
func release_all() -> void:
	_release()
	soft_target = null

func _release() -> void:
	is_locked = false
	is_targetless_locked = false
	current_target = null
	_cycle_cooldown = 0.0

## Object y no EnemyBase: un objetivo liberado de golpe (respawn de enemigos) llega como instancia
## liberada, y un parametro tipado revienta antes de llegar al is_instance_valid.
func _target_still_valid(target: Object) -> bool:
	if not is_instance_valid(target):
		return false
	var enemy := target as EnemyBase
	if enemy == null or not enemy.can_receive_hit():
		return false
	return (enemy.global_position - _body.global_position).length() <= _body.tuning.lock_max_range

## El enemigo en rango más centrado en PANTALLA: "lockea lo que estás mirando".
##
## El ángulo se mide desde la POSICIÓN de la cámara contra su forward 3D, así que equivale a la
## distancia angular al centro del viewport (la cámara hace look_at del jugador, ver CameraRig),
## y `lock_half_angle` es un cono circular alrededor de ese centro.
##
## Antes el vector nacía en el jugador pero se comparaba contra el eje de la cámara: dos marcos
## de referencia distintos mezclados. Como la cámara mira al jugador desde atrás y arriba, todo
## enemigo que apareciera a los costados o por debajo del jugador en pantalla daba >90° y se
## descartaba — con half_angle 60 quedaba lockeable solo el 34% del plano alrededor del jugador,
## y ningún valor arreglaba eso porque la magnitud medida no era "qué tan centrado está".
func _best_camera_target() -> EnemyBase:
	# Sin Camera3D (probes) se cae al marco del jugador: origen y eje coherentes entre sí.
	var origin := _cam.global_position if _cam != null else _body.global_position
	var fwd := -_cam.global_basis.z if _cam != null else _body.forward()
	var best: EnemyBase = null
	var best_angle := INF
	for enemy in _targets_in_range():
		var to := enemy.global_position - origin
		if to.length_squared() < 0.0001:
			continue
		var angle := rad_to_deg(fwd.angle_to(to))
		if angle > _body.tuning.lock_half_angle:
			continue
		if angle < best_angle and can_see(enemy):
			best_angle = angle
			best = enemy
	return best

## Nada solido del mundo entre el pecho del jugador y el torso del enemigo. Lo piden el soft, la
## adquisicion y el ciclado del hard, y la seleccion del Brazo: no se marca lo que no se ve. Va al
## final de cada filtro porque es el unico que tira un rayo. Un bloque de traversal se mira a su
## nucleo (`aim_point`), no al torso.
##
## El hard ya anclado tambien lo mira cada frame: si el target queda tapado mas de
## `lock_lost_sight_grace`, el lock se suelta (ver _process).
func can_see(target: Node3D) -> bool:
	var from := _body.global_position + Vector3.UP * SIGHT_FROM_HEIGHT
	var to := target.global_position + Vector3.UP * SIGHT_TO_HEIGHT if target is EnemyBase \
			else aim_point(target)
	var params := PhysicsRayQueryParameters3D.create(from, to, World.LAYER_WORLD, [_body.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(params)
	if hit.is_empty():
		return true
	# Si lo primero que toca es el propio objetivo (o algo suyo en la capa de mundo), se ve.
	var collider := hit.get("collider") as Node
	return collider != null and (collider == target or target.is_ancestor_of(collider))

## Enemigos vivos dentro de `lock_max_range`, sin filtro de ángulo (lo usan tanto la
## adquisición inicial como el ciclado, que sí puede saltar a algo fuera del cono original).
func _targets_in_range() -> Array[EnemyBase]:
	var result: Array[EnemyBase] = []
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as EnemyBase
		if enemy == null or not enemy.can_receive_hit():
			continue
		if (enemy.global_position - _body.global_position).length() > _body.tuning.lock_max_range:
			continue
		result.append(enemy)
	return result

func _screen_angle(enemy: EnemyBase, cam_fwd: Vector3, cam_right: Vector3) -> float:
	var to := enemy.global_position - _body.global_position
	to.y = 0.0
	if to.length_squared() < 0.0001:
		return 0.0
	to = to.normalized()
	return atan2(to.dot(cam_right), to.dot(cam_fwd))

func _camera_forward() -> Vector3:
	if _cam == null:
		return _body.forward()
	var fwd := -_cam.global_basis.z
	fwd.y = 0.0
	return fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD

func _camera_right() -> Vector3:
	if _cam == null:
		return _body.global_basis.x
	var right := _cam.global_basis.x
	right.y = 0.0
	return right.normalized() if right.length_squared() > 0.0001 else Vector3.RIGHT

## Centro sobre la cabeza: AABB combinado de los MeshInstance3D del target (fallback:
## su global_position + offset si no tiene mallas visibles). Publico: lo usa tambien el
## marcador liviano del Brazo (ver PlayerArm) para ubicarse en el mismo punto que el reticle.
## Un bloque de traversal declara su propia punta: sus hijos visuales (cintas hasta el jugador,
## flecha del dash) inflarian el AABB.
func head_position(target: Node3D) -> Vector3:
	if target.has_method(&"lock_on_top_position"):
		var top: Vector3 = target.call(&"lock_on_top_position")
		return top + Vector3.UP * _body.tuning.lock_reticle_height
	var found := false
	var combined := AABB()
	for mesh in target.find_children("*", "MeshInstance3D", true):
		var mesh_instance := mesh as MeshInstance3D
		if mesh_instance == null or not mesh_instance.is_visible_in_tree():
			continue
		var box: AABB = mesh_instance.global_transform * mesh_instance.get_aabb()
		combined = box if not found else combined.merge(box)
		found = true
	var height := _body.tuning.lock_reticle_height
	if found:
		var top := combined.position.y + combined.size.y
		var center := combined.get_center()
		return Vector3(center.x, top + height, center.z)
	return target.global_position + Vector3.UP * height

class_name SlamAttack extends Node3D
## Salto con caida (slam): carga, sube en diagonal hacia el objetivo y cae en linea recta sobre
## donde esta al llegar arriba. Al tocar el piso pega una vez a quien este dentro de `impact_radius`.
## Mismo contrato duck-typed que MeleeAttack/RangedAttack (GroundedEnemy lo junta igual) y mismo
## telegraph (`charge_started`/`charge_ended`). Los dos tramos son el Mover del cuerpo; la IA cuenta
## esto como ataque melee. Desde que despega hasta que aterriza el cuerpo es intangible para el
## objetivo (excepcion de colision en los dos cuerpos): lo atraviesa en vez de chocarlo.

signal charge_started(duration: float, color: Color)
signal charge_ended

@export_group("Seleccion por distancia")
## Distancia minima desde la que este ataque puede elegirse.
@export var min_attack_range := 6.0
## Distancia maxima desde la que este ataque puede elegirse.
@export var attack_range := 11.0
## Peso relativo cuando su banda se solapa con otro ataque disponible.
@export_range(0.0, 20.0, 0.1) var selection_weight := 1.0

@export_group("Ejecucion")
@export var attack_cooldown := 4.0
@export var windup := 0.9
## Color del aro de carga (ver AttackChargeTelegraph). Transparente = el color del tuning del telegraph.
@export var charge_color := Color.TRANSPARENT

@export_group("Subida")
## Metros que sube (en vertical) antes de caer.
@export_range(0.0, 20.0, 0.1, "suffix:m") var rise_height := 5.0
## Inclinacion de la subida sobre la horizontal, hacia el objetivo. 90 = vertical pura.
@export_range(10.0, 90.0, 1.0, "suffix:°") var rise_angle_degrees := 45.0
## Velocidad de la subida, en m/s.
@export var rise_speed := 18.0
## Segundos quieto arriba antes de caer: la ultima ventana para leer donde va a caer.
@export_range(0.0, 2.0, 0.05, "suffix:s") var apex_hang := 0.2

@export_group("Caida")
## Velocidad de la caida, en m/s. Va recta hacia donde estaba el objetivo al terminar `apex_hang`.
@export var fall_speed := 28.0
## Tope de metros de la caida; termina antes al tocar piso o pared.
@export var max_fall_distance := 30.0

@export_group("Impacto")
## Radio alrededor del punto de caida en el que el golpe entra.
@export_range(0.0, 10.0, 0.1, "suffix:m") var impact_radius := 2.5
@export var impact_damage := 15.0
## Stun del impacto. El receptor decide si entra por su threshold.
@export var impact_stun: StunSettings

var is_attacking := false

var _owner: EnemyBase
var _target: Node3D
var _last_attack := -999.0
var _routine_id := 0
## Cuerpo con el que se puso la excepcion de colision del salto (null = ninguno).
var _passing_through: PhysicsBody3D
## RID del cuerpo atravesado: si muere a mitad del slam, la excepcion se quita por RID.
var _passing_rid := RID()

func setup(body: EnemyBase) -> void:
	_owner = body

func try_attack(target: Node3D, opening_windup := 0.0) -> bool:
	if not _can_start_attack():
		return false
	if not can_attack_at_distance(_flat_distance_to(target)):
		return false
	_target = target
	_slam_routine(maxf(windup, opening_windup))
	return true

func can_attack_at_distance(distance: float) -> bool:
	return distance >= min_attack_range and distance <= attack_range

func selection_weight_at_distance(distance: float, ready_only := false) -> float:
	if not can_attack_at_distance(distance):
		return 0.0
	if ready_only and not _can_start_attack():
		return 0.0
	return maxf(0.0, selection_weight)

func max_attack_range() -> float:
	return attack_range

func spacing_range() -> float:
	return attack_range

func approach_range_from(distance: float) -> float:
	if min_attack_range <= distance and attack_range < distance:
		return attack_range
	return 0.0

func try_parry() -> bool:
	return false

func _slam_routine(total_windup: float) -> void:
	total_windup = _owner.attack_time(total_windup)
	is_attacking = true
	_routine_id += 1
	var id := _routine_id
	var elapsed := 0.0
	if total_windup > 0.0:
		charge_started.emit(total_windup, charge_color)
	while elapsed < total_windup:
		if id != _routine_id or _owner == null or not _owner.can_attack():
			_end(id)
			charge_ended.emit()
			return
		_face_target()
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
	if total_windup > 0.0:
		charge_ended.emit()
	_pass_through_target(true)
	var risen: bool = await _travel(id, _rise_settings())
	if not risen:
		return
	var hang_until := World.now() + _owner.attack_time(apex_hang)
	while World.now() < hang_until:
		await get_tree().physics_frame
		if not _continues(id):
			return
		_face_target()
	var landed: bool = await _travel(id, _fall_settings())
	if not landed:
		return
	# La caida puede cortarse antes del piso (pared, tope): el golpe sale recien al aterrizar.
	var land_deadline := World.now() + 2.0
	while _owner.is_airborne() and World.now() < land_deadline:
		await get_tree().physics_frame
		if not _continues(id):
			return
	_impact()
	_end(id)

## Corre un tramo con el Mover del cuerpo y espera a que termine. False si lo cortan (stun, muerte).
## La subida pasa por `request_attack_mover` (el gate de despegue); la caida arranca ya en el aire,
## donde ese gate no deja, asi que va directo al Mover.
func _travel(id: int, settings: MoverSettings) -> bool:
	if _owner.is_airborne():
		_owner.mover.start_mover(settings)
	elif _owner.has_method("request_attack_mover"):
		_owner.call("request_attack_mover", settings)
	if not _owner.mover.is_moving():
		_end(id)
		return false
	while _owner.mover.is_moving():
		await get_tree().physics_frame
		if not _continues(id):
			return false
	return true

func _rise_settings() -> MoverSettings:
	var flat := _flat_to_target()
	if flat == Vector3.ZERO:
		flat = _owner.forward()
		flat.y = 0.0
		flat = flat.normalized()
	var pitch := deg_to_rad(rise_angle_degrees)
	var settings := MoverSettings.new()
	settings.aimed_direction = flat * cos(pitch) + Vector3.UP * sin(pitch)
	settings.distance = rise_height / sin(pitch)
	settings.speed = rise_speed
	settings.stop_on = MoverSettings.STOP_ON_DISTANCE | MoverSettings.STOP_ON_WALL
	# El Floater sostiene arriba mientras dura `apex_hang`; la caida lo pisa al arrancar.
	settings.float_duration = maxf(_owner.attack_time(apex_hang), 0.05)
	return settings

func _fall_settings() -> MoverSettings:
	var aim := Vector3.DOWN
	if is_instance_valid(_target):
		var to := _target.global_position - _owner.global_position
		if to.y < -0.1:
			aim = to.normalized()
	var settings := MoverSettings.new()
	settings.aimed_direction = aim
	settings.distance = max_fall_distance
	settings.speed = fall_speed
	settings.stop_on = MoverSettings.STOP_ON_DISTANCE | MoverSettings.STOP_ON_FLOOR \
			| MoverSettings.STOP_ON_WALL
	return settings

func _impact() -> void:
	if _target == null or not is_instance_valid(_target):
		return
	var hurtbox := _target.get_node_or_null("Hurtbox") as Hurtbox
	if hurtbox == null:
		return
	var offset := _target.global_position - _owner.global_position
	if absf(offset.y) > impact_radius:
		return
	var flat := Vector3(offset.x, 0.0, offset.z)
	if flat.length() > impact_radius:
		return
	var direction := flat.normalized() if flat.length_squared() > 0.0001 else _owner.forward()
	hurtbox.receive_hit(_owner, impact_damage, direction, impact_stun)

func _continues(id: int) -> bool:
	if id == _routine_id and _owner != null and _owner.can_receive_hit() and not _owner.is_stunned():
		return true
	_end(id)
	return false

func _end(id: int) -> void:
	if id != _routine_id:
		return
	_pass_through_target(false)
	is_attacking = false
	_last_attack = World.now()

## El dueño se libera a mitad del slam: sin esto la excepcion queda en el target con un RID muerto
## (error "body is null" cada vez que lista sus excepciones, visto en la arena F10, 2026-11-04).
func _exit_tree() -> void:
	_pass_through_target(false)

## La excepcion va en los DOS cuerpos: el move_and_slide de cada uno solo mira las suyas.
func _pass_through_target(on: bool) -> void:
	if on:
		# El target puede haber muerto en la carga (en el ecosistema es otro enemigo): castearlo
		# liberado frena el juego (visto en la arena F10, 2026-11-04).
		_passing_through = _target as PhysicsBody3D if is_instance_valid(_target) else null
		if _passing_through != null:
			_passing_rid = _passing_through.get_rid()
			_owner.add_collision_exception_with(_passing_through)
			_passing_through.add_collision_exception_with(_owner)
		return
	if is_instance_valid(_passing_through):
		_owner.remove_collision_exception_with(_passing_through)
		_passing_through.remove_collision_exception_with(_owner)
	elif _passing_rid.is_valid() and is_instance_valid(_owner):
		# El target murio a mitad del slam: sin objeto no se puede quitar por nodo, y la excepcion
		# vieja quedaba en el owner (error "body is null" al listar sus excepciones).
		PhysicsServer3D.body_remove_collision_exception(_owner.get_rid(), _passing_rid)
	_passing_through = null
	_passing_rid = RID()

func _face_target() -> void:
	var flat := _flat_to_target()
	if flat != Vector3.ZERO:
		_owner.look_at(_owner.global_position + flat, Vector3.UP)

func _flat_to_target() -> Vector3:
	if _owner == null or _target == null or not is_instance_valid(_target):
		return Vector3.ZERO
	var to := _target.global_position - _owner.global_position
	to.y = 0.0
	return to.normalized() if to.length_squared() > 0.01 else Vector3.ZERO

func _can_start_attack() -> bool:
	return _owner != null and _owner.can_attack() and not is_attacking \
			and World.now() - _last_attack >= _owner.attack_time(attack_cooldown)

func _flat_distance_to(target: Node3D) -> float:
	var offset := target.global_position - _owner.global_position
	offset.y = 0.0
	return offset.length()

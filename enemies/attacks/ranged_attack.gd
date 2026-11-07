class_name RangedAttack extends Node3D
## Ataque a distancia componible (ex RangedAttack.cs): apunta y dispara Projectile.

## Tope del tiron contra otro enemigo, en segundos: si algo lo traba, el hold arranca igual.
const GRAB_PULL_LIMIT := 1.0

## Arranca el windup antes del disparo (`duration` en segundos). Mismo contrato que MeleeAttack:
## quien dibuja el telegraph escucha esto y `charge_ended`.
signal charge_started(duration: float, color: Color)
## El windup termino: el tiro sale ya, o se cancelo.
signal charge_ended

@export_group("Seleccion por distancia")
## Distancia minima desde la que este ataque puede elegirse.
@export var min_attack_range := 0.0
## Distancia maxima desde la que este ataque puede elegirse.
@export var attack_range := 10.0
## Peso relativo cuando su banda se solapa con otro ataque disponible.
@export_range(0.0, 20.0, 0.1) var selection_weight := 1.0

@export_group("Ejecucion")
@export var attack_cooldown := 2.0
@export var windup := 0.4
## Color del aro de carga (ver AttackChargeTelegraph). Transparente = el color del tuning del telegraph.
@export var charge_color := Color.TRANSPARENT
@export var projectile_speed := 10.0
@export var homing_turn_rate := 120.0
@export var projectile_damage := 10.0
@export var projectile_lifetime := 5.0
@export var muzzle_forward_offset := 0.8
@export var muzzle_height := 1.0
@export var projectile_scene: PackedScene
## Stun que recibe el objetivo al impactar. El receptor decide si entra por su threshold.
@export var stun: StunSettings
## Retroceso horizontal aplicado al player cuando este stun supera su threshold, en m/s.
@export var player_stun_push_speed := 4.0
## Impulso vertical aplicado al player durante el stun PUSH, en m/s.
@export var player_stun_push_vertical_speed := 0.0
## Cuanto apunta a donde VA a estar el objetivo en vez de a donde esta: 0 = donde esta, 1 = la
## intercepcion entera con su velocidad horizontal y la del tiro (`Projectile.lead_point`). Vale
## para la salida y para el homing.
@export_range(0.0, 1.5, 0.05) var lead_target := 1.0

@export_group("Subida antes del tiro")
## Metros que sube el tirador ANTES de la carga: sube, carga arriba y dispara. 0 = todo desde el piso.
@export_range(0.0, 20.0, 0.1, "suffix:m") var rise_height := 0.0
## Velocidad de la subida, en m/s.
@export var rise_speed := 20.0
## Probabilidad de subir antes de disparar, si `rise_height` > 0. 1.0 = siempre sube; 0.5 = la mitad
## de los tiros salen desde el piso (la veloz).
@export_range(0.0, 1.0, 0.05) var rise_chance := 1.0
## Segundos que queda quieto arriba despues del tiro (la carga ya se cuenta aparte); despues cae.
@export_range(0.0, 3.0, 0.05, "suffix:s") var rise_hang := 0.4

@export_group("Hold del agarre")
## Si el proyectil jala al Player (`Projectile.player_pull_speed`), al terminar el tiron lo sostiene
## frente al tirador estos segundos, pegandole cada `grab_hold_tick_interval`. 0 = sin hold.
@export_range(0.0, 5.0, 0.05, "suffix:s") var grab_hold_duration := 0.0
## Cada cuanto le pega mientras lo sostiene, en segundos.
@export_range(0.05, 2.0, 0.01, "suffix:s") var grab_hold_tick_interval := 0.33
## Daño de cada tick del hold.
@export var grab_hold_tick_damage := 2.0
## Stun de cada tick: lo que lo deja quieto mientras dura el hold. Sin stun, el Player se suelta.
@export var grab_hold_tick_stun: StunSettings
## true = el agarre no se suelta: desde que el proyectil conecta hasta que termina el hold, el Player
## no tiene input (ni el salto ni el dash cortan el tiron) y queda stuneado sin pasar por su poise.
## false (la esfera) = saltar o dashear durante el tiron lo suelta.
@export var grab_locks_player := false
## Empujon con el que lo suelta al terminar el hold (angulo y velocidad). null = lo suelta ahi.
@export var grab_release_push: PushSettings
## Segundos que sigue stuneado despues del empujon de salida: lo que dura el vuelo sin control.
@export_range(0.0, 3.0, 0.05, "suffix:s") var grab_release_stun := 0.6
## SUPER ARMOR (`EnemyBase.super_armor`) mientras carga y mientras sostiene al agarrado. Tutupa
## (2026-11-06): solo la fuerte. El vuelo del proyectil no cuenta: el tirador ya termino el tiro.
@export var grab_super_armor := false

var is_attacking := false:
	set(value):
		is_attacking = value
		if grab_super_armor and _owner != null:
			_owner.super_armor = value

var _owner: EnemyBase
var _target: Node3D
var _last_attack := -999.0
var _routine_id := 0

func setup(body: EnemyBase) -> void:
	_owner = body

func try_attack(target: Node3D, opening_windup := 0.0) -> bool:
	if not _can_start_attack():
		return false
	var distance := _flat_distance_to(target)
	if not can_attack_at_distance(distance):
		return false
	_target = target
	_fire_routine(maxf(windup, opening_windup))
	return true

## Tiro desde el aire, fuera del sorteo: lo pide el esquive saltando (`GroundedEnemy.evade_leap_*`)
## con el tirador ya arriba, donde `try_attack` no deja atacar. Sin subida, banda ni cooldown: carga
## `windup_time` donde esta y dispara.
func try_air_shot(target: Node3D, windup_time: float) -> bool:
	if _owner == null or target == null or is_attacking:
		return false
	if not _owner.can_receive_hit() or _owner.is_stunned():
		return false
	_target = target
	_fire_routine(windup_time, false)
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

## Con subida, el orden es subir → cargar arriba → disparar: el aro se ve en el aire, donde va a
## salir el tiro, y no en el piso antes de despegar.
func _fire_routine(total_windup: float, with_rise := true) -> void:
	total_windup = _owner.charge_time(total_windup)
	is_attacking = true
	_routine_id += 1
	var id := _routine_id
	if with_rise and rise_height > 0.0 and randf() < rise_chance:
		var risen: bool = await _rise(id, total_windup)
		if not risen:
			if id == _routine_id:
				is_attacking = false
			return
	var elapsed := 0.0
	if total_windup > 0.0:
		charge_started.emit(total_windup, charge_color)
	while elapsed < total_windup:
		if id != _routine_id or not _can_keep_attacking():
			is_attacking = false
			charge_ended.emit()
			return
		_face_target()
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
	if total_windup > 0.0:
		charge_ended.emit()
	if id == _routine_id:
		_fire()
	_last_attack = World.now()
	is_attacking = false

## `can_attack()` da falso en el aire, pero en el aire tambien se carga (despues de la subida) y se
## sostiene el agarre (el tiron del JumpGrabAttack termina con la capsula arriba). En el aire alcanza
## con que siga viva y sin stun; en el piso manda `can_attack()` como siempre.
func _can_keep_attacking() -> bool:
	if _owner == null:
		return false
	if _owner.is_airborne():
		return _owner.can_receive_hit() and not _owner.is_stunned()
	return _owner.can_attack()

## Sube `rise_height` con el Mover del tirador (`request_attack_mover`) y lo deja sostenido por el
## Floater la carga entera (`windup_time`) mas `rise_hang`. Devuelve false si lo cortan en el camino
## (stun, muerte); si el cuerpo no acepta la subida, carga y tira desde donde esta.
func _rise(id: int, windup_time: float) -> bool:
	if not _owner.has_method("request_attack_mover"):
		return true
	var settings := MoverSettings.new()
	settings.direction = MoverSettings.Direction.UP
	settings.distance = rise_height
	settings.speed = rise_speed
	settings.float_duration = windup_time + _owner.attack_time(rise_hang)
	_owner.call("request_attack_mover", settings)
	while _owner.mover.is_moving():
		await get_tree().physics_frame
		if id != _routine_id or not _owner.can_receive_hit() or _owner.is_stunned():
			return false
		_face_target()
	return true

func _face_target() -> void:
	_drop_freed_target()
	if _owner == null or _target == null:
		return
	var to := _target.global_position - _owner.global_position
	to.y = 0.0
	if to.length_squared() > 0.01:
		_owner.look_at(_owner.global_position + to.normalized(), Vector3.UP)

## El target puede liberarse en plena carga (en el ecosistema es otro enemigo que muere o se fusiona):
## `!= null` no lo detecta y `launch` revienta. Sin target, tira derecho.
func _drop_freed_target() -> void:
	# Sin `_target != null` delante: un objeto liberado compara igual a null, asi que ese chequeo
	# dejaba pasar la referencia liberada y `launch` frenaba el juego igual (2026-11-04).
	if not is_instance_valid(_target):
		_target = null

## El tiro predictivo (`lead_target`) es solo contra el Player. Enemigo contra enemigo apunta a donde
## esta el otro, sin adelantar: salida y homing (pedido de Tutupa 2026-10-28).
func _lead_for_target() -> float:
	if _target != null and _target.is_in_group(&"player"):
		return lead_target
	return 0.0

func _fire() -> void:
	if _owner == null:
		return
	_drop_freed_target()
	var projectile := _build_projectile()
	var origin := _owner.global_position - _owner.global_basis.z * muzzle_forward_offset + Vector3.UP * muzzle_height
	var dir := -_owner.global_basis.z
	var lead := _lead_for_target()
	if _target != null:
		var aim := Projectile.lead_point(origin, _target.global_position + Vector3.UP * 0.8,
				Projectile.planar_velocity(_target), projectile_speed, lead)
		dir = (aim - origin).normalized()
	var parent := get_tree().current_scene
	if parent == null:
		parent = _owner.get_parent()
	parent.add_child(projectile)
	if grab_hold_duration > 0.0:
		projectile.player_pulled.connect(_hold_grabbed.bind(_routine_id), CONNECT_ONE_SHOT)
		if grab_locks_player:
			projectile.enemy_pulled.connect(_hold_enemy.bind(_routine_id), CONNECT_ONE_SHOT)
	projectile.player_pull_locked = grab_locks_player
	projectile.target_lead = lead
	projectile.launch(origin, dir, _target, _owner, projectile_speed, homing_turn_rate,
			projectile_damage, projectile_lifetime, stun, player_stun_push_speed,
			player_stun_push_vertical_speed)

## Hold del agarre: espera a que el tiron termine (el Player llega frente al tirador) y lo sostiene
## `grab_hold_duration` segundos con un tick de daño y stun cada `grab_hold_tick_interval`. Mientras
## dura cuenta como ataque en curso (`is_attacking`), asi la IA no lo manda a hacer otra cosa. Se
## corta si el tirador deja de poder atacar (stun, muerte) o si el Player se libera del tiron.
func _hold_grabbed(hurtbox: Hurtbox, routine_id: int) -> void:
	var player := hurtbox.owner_node as Player if is_instance_valid(hurtbox) else null
	if player == null or _owner == null or routine_id != _routine_id:
		return
	is_attacking = true
	_routine_id += 1
	var id := _routine_id
	# El tiron es GRABBED: ningun stun lo pisa mientras dura, asi que el primer tick espera a que
	# termine. Tope por si el tiron se corta raro (pared, salto).
	var pull_deadline := World.now() + 2.0
	while player.pusher.is_grab_pull() and World.now() < pull_deadline:
		await get_tree().physics_frame
		if not _hold_continues(id, hurtbox):
			return
	var hold_until := World.now() + grab_hold_duration
	var next_tick := World.now() + grab_hold_tick_interval
	if grab_locks_player:
		player.seize(grab_hold_duration)
	while World.now() < hold_until:
		await get_tree().physics_frame
		if not _hold_continues(id, hurtbox):
			return
		_face_target()
		if World.now() >= next_tick:
			next_tick += grab_hold_tick_interval
			var direction := player.global_position - _owner.global_position
			direction.y = 0.0
			hurtbox.receive_hit(_owner, grab_hold_tick_damage, direction.normalized(),
					grab_hold_tick_stun)
	_release_grabbed(player)
	_last_attack = World.now()
	is_attacking = false

## Fin del hold: lo suelta con `grab_release_push`, alejandolo del tirador, y lo deja stuneado
## `grab_release_stun` para que el vuelo no se corte con input. `Player.push` exige stun activo.
func _release_grabbed(player: Player) -> void:
	if grab_release_push == null:
		return
	var direction := player.global_position - _owner.global_position
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		direction = -_owner.global_basis.z
	player.seize(grab_release_stun)
	player.push(direction, grab_release_push)

func _hold_continues(id: int, hurtbox: Hurtbox) -> bool:
	if id == _routine_id and _can_keep_attacking() and is_instance_valid(hurtbox):
		return true
	if id == _routine_id:
		is_attacking = false
	return false

## El mismo agarre contra otro enemigo: conectar alcanza, no pasa por su poise ni su armadura (Tutupa,
## 2026-11-06). Lo jala frente al tirador, lo sostiene con los mismos ticks y lo suelta con el empujon.
func _hold_enemy(victim: EnemyBase, pull_speed: float, stop_distance: float, routine_id: int) -> void:
	if _owner == null or routine_id != _routine_id or not victim.seize(GRAB_PULL_LIMIT):
		return
	is_attacking = true
	_routine_id += 1
	var id := _routine_id
	_target = victim
	var pull_deadline := World.now() + GRAB_PULL_LIMIT
	while World.now() < pull_deadline:
		await get_tree().physics_frame
		if not _enemy_hold_continues(id, victim):
			return
		if not victim.pull_step(_owner.global_position,
				pull_speed * get_physics_process_delta_time(), stop_distance):
			break
	victim.seize(grab_hold_duration)
	var hold_until := World.now() + grab_hold_duration
	var next_tick := World.now() + grab_hold_tick_interval
	while World.now() < hold_until:
		await get_tree().physics_frame
		if not _enemy_hold_continues(id, victim):
			return
		_face_target()
		if World.now() >= next_tick:
			next_tick += grab_hold_tick_interval
			victim.hurtbox.receive_hit(_owner, grab_hold_tick_damage, _away_from_owner(victim),
					grab_hold_tick_stun)
	if _enemy_hold_continues(id, victim):
		victim.seize(grab_release_stun)
		if grab_release_push != null:
			victim.push(_away_from_owner(victim), grab_release_push)
		_last_attack = World.now()
		is_attacking = false

func _enemy_hold_continues(id: int, victim: EnemyBase) -> bool:
	if id == _routine_id and _can_keep_attacking() and is_instance_valid(victim) \
			and victim.can_receive_hit():
		return true
	if id == _routine_id:
		is_attacking = false
	return false

func _away_from_owner(victim: EnemyBase) -> Vector3:
	var direction := victim.global_position - _owner.global_position
	direction.y = 0.0
	return direction.normalized() if direction.length_squared() > 0.0001 else -_owner.global_basis.z

func _build_projectile() -> Projectile:
	if projectile_scene != null:
		var inst := projectile_scene.instantiate() as Projectile
		if inst != null:
			return inst
	var projectile := Projectile.new()
	projectile.name = "Projectile"
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.25
	shape.shape = sphere
	projectile.add_child(shape)
	var mesh := MeshInstance3D.new()
	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = 0.25
	sphere_mesh.height = 0.5
	mesh.mesh = sphere_mesh
	projectile.add_child(mesh)
	return projectile

func _can_start_attack() -> bool:
	return _owner != null and _owner.can_attack() and not is_attacking \
			and World.now() - _last_attack >= _owner.attack_time(attack_cooldown)

func _flat_distance_to(target: Node3D) -> float:
	var offset := target.global_position - _owner.global_position
	offset.y = 0.0
	return offset.length()

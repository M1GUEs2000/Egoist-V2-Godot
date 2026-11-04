class_name SwordStab extends Node
## Stab_State (bóveda: Armas/Espada): el sweet spot del X cargado AEREO clava al Player en el enemigo
## que conecto. Quedan pegados como un solo cuerpo: el Floater los sostiene `stab_float_duration` con
## `stab_float_fall_scale` y despues caen juntos con gravedad normal. El enemigo no tiene fisica
## propia mientras dura (`EnemyBase.hold_in_place`): este nodo lo arrastra cada frame a `stab_gap` del
## Player, del lado donde estaba al clavarse.
##
## Salidas: el salto (`jump`), los X que decide `Sword.try_stab_x` (`end_for_attack`) y, al pasar
## `stab_duration` sin usar ninguna, un enemy bounce automatico. Tocar piso, quedar stuneado, el
## agarre del Brazo o que el enemigo muera o aterrice lo terminan sin salida (`end`).
##
## Este nodo es dueño del CUERPO (la sujecion y los impulsos); el golpe del salto y los ataques los
## cobra la Espada, que es la que sabe pegar.

var _player: Player
var _tuning: SwordTuning
var _active := false
var _enemy: EnemyBase
## RID del enemigo clavado: si se libera durante el estoque, la excepcion del Player se quita por RID.
var _enemy_rid := RID()
var _hurtbox: Hurtbox
## Donde va el enemigo respecto del Player mientras estan pegados: horizontal a `stab_gap` y a la
## MISMA altura, asi se ven como un solo cuerpo aunque el recorrido conectara con desnivel.
var _offset := Vector3.ZERO
var _until := -999.0

func setup(player: Player, tuning: SwordTuning) -> void:
	_player = player
	_tuning = tuning

func is_active() -> bool:
	return _active

func hurtbox() -> Hurtbox:
	return _hurtbox

## Rumbo horizontal Player -> enemigo. Es contra lo que se leen atras/adelante + X.
func direction_to_enemy() -> Vector3:
	var flat := Vector3(_offset.x, 0.0, _offset.z)
	return flat.normalized() if flat.length_squared() > 0.0001 else _player.forward()

## Se clava en el dueño de `target`. Solo en un enemigo vivo cuyo poise ya no aguanta: la sujecion
## lo desplaza, y el gate universal de desplazamiento (ver Stun) manda tambien aca.
func begin(target: Hurtbox) -> bool:
	if _player == null or target == null or not is_instance_valid(target):
		return false
	var enemy := target.owner_node as EnemyBase
	if enemy == null or enemy.is_dead() or not enemy.can_accept_vertical_control():
		return false
	if _player.is_stunned() or World.on_solid_floor(_player):
		return false
	_enemy = enemy
	_hurtbox = target
	var flat := enemy.global_position - _player.global_position
	flat.y = 0.0
	flat = flat.normalized() if flat.length_squared() > 0.0001 else _player.forward()
	_offset = flat * _tuning.stab_gap
	# Sin esto el arrastre del enemigo frena contra la capsula del Player y quedan separados.
	_enemy_rid = enemy.get_rid()
	_player.add_collision_exception_with(enemy)
	enemy.add_collision_exception_with(_player)
	CameraRig.request_zoom(self, _tuning.stab_camera_distance, _tuning.stab_camera_focus_height)
	_until = World.real_now() + _tuning.stab_duration
	_active = true
	# El stun cubre el estado entero: es lo que deja empujarlo en cualquiera de las salidas.
	enemy.apply_stun(_tuning.stab_duration)
	enemy.hold_in_place(_tuning.stab_duration + 1.0)  # lo suelta `_release`, no el reloj
	# El Player queda quieto en el aire: sin inercia del recorrido ni el hang que dejo su Mover.
	_player.enemy_bounce.cancel()
	_player.cancel_jump_arc()
	_player.set_momentum(Vector3.ZERO)
	_player.bump_velocity = Vector3.ZERO
	_player.vertical_velocity = 0.0
	_player.floater.cancel_float()
	_player.floater.start_float(_tuning.stab_float_duration, _tuning.stab_float_fall_scale)
	_player.locomotion.set_facing(flat)
	return true

## Termina sin salida: suelta al enemigo donde esta. Idempotente.
func end() -> void:
	_release()

## Salida por ataque (X): lo suelta y lo deja colgado el instante que tarda el swing en llegar, con el
## mismo hold que el golpe aereo normal (`air_hit_enemy_floater`).
func end_for_attack() -> void:
	var enemy := _enemy
	_release()
	var f := _tuning.air_hit_enemy_floater
	if is_instance_valid(enemy) and f != null and f.duration > 0.0:
		enemy.request_float(f.duration, f.fall_scale)

## Salida por salto: el rebote de wall jump hacia el stick a `stab_jump_angle`, o derecho para
## arriba (`stab_jump_neutral_angle`) con el stick neutro. No gasta el doble salto. Devuelve hacia
## donde hay que empujar al enemigo: el lado contrario del salto (neutro: hacia afuera del Player).
func jump(aim: Vector3) -> Vector3:
	var away := -direction_to_enemy()
	var flat_aim := Vector3(aim.x, 0.0, aim.z)
	var neutral := flat_aim.length_squared() < 0.0001
	_release()
	_player.floater.cancel_float()  # el rebote impone su vertical: el Floater la re-escalaria
	_player.wall_slide.launch_from_support(away, flat_aim, _tuning.stab_jump_power_percent,
			_tuning.stab_jump_neutral_angle if neutral else _tuning.stab_jump_angle)
	return -away if neutral else -flat_aim.normalized()

func _physics_process(_delta: float) -> void:
	if not _active:
		return
	if not is_instance_valid(_enemy) or _enemy.is_dead() or _player.is_stunned() \
			or World.on_solid_floor(_player) or _player.arm_grab.is_grabbing():
		_release()
		return
	if World.real_now() >= _until:
		_auto_bounce()
		return
	# Corre despues del move del Player (este nodo cuelga de el): el enemigo sigue la posicion de este
	# frame. move_and_collide y no un teleport, para que no atraviese el piso si va mas bajo.
	var collision := _enemy.move_and_collide(_player.global_position + _offset - _enemy.global_position)
	if collision != null and collision.get_normal().dot(Vector3.UP) > 0.7:
		_release()  # el enemigo aterrizo: ya no hay en que estar clavado

## Al vencer `stab_duration`: el enemy bounce de siempre, sin boton. Mismos impulsos, stun y push que
## el rebote manual de PlayerTuning; sale hacia afuera del enemigo.
func _auto_bounce() -> void:
	var enemy := _enemy
	var away := -direction_to_enemy()
	_release()
	var t := _player.tuning
	_player.floater.cancel_float()
	_player.set_momentum(away * t.enemy_bounce_away_speed)
	_player.vertical_velocity = t.enemy_bounce_up_speed
	_player.air_state = Player.AirState.AIRBORNE
	_player.lock_move_input(t.enemy_bounce_lock_time)
	_player.spawn_traversal_bounce_vfx(_player.global_position - away * 0.35, away)
	if not is_instance_valid(enemy) or enemy.is_dead():
		return
	var stun := t.enemy_bounce_stun
	if stun != null:
		enemy.try_apply_stun(stun.duration_for(enemy.is_airborne()), stun.poise_damage)
	if t.enemy_bounce_push != null:
		enemy.push(-away, t.enemy_bounce_push)

func _release() -> void:
	if not _active:
		return
	_active = false
	CameraRig.release_zoom(self)
	if is_instance_valid(_enemy):
		_enemy.release_hold()
		_player.remove_collision_exception_with(_enemy)
		_enemy.remove_collision_exception_with(_player)
	elif _enemy_rid.is_valid():
		PhysicsServer3D.body_remove_collision_exception(_player.get_rid(), _enemy_rid)
	_enemy_rid = RID()
	_enemy = null
	_hurtbox = null

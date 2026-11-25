class_name PlayerEnemyBounce extends Node
## Rebote manual sobre enemigos. El jugador no rebota por contacto: rebota al PEDIR salto dentro de
## una ventana breve tras entrar en la EnemyBounceHitbox del enemigo, estando en el aire. El stick no
## hace falta para activarlo. La superficie se lee como impulso instantaneo.
##
## Este modulo recuerda el ultimo contacto valido y, al pedir salto, decide si hay rebote; la DIRECCION
## de salida la elige el stick durante la pausa (`enemy_bounce_pause`), en cualquier sentido. Player.
## \_on_jump orquesta el orden (suelo, wall jump, rebote, doble salto).

var _body: Player
var _enemy: Node
var _normal := Vector3.ZERO
var _contact_speed := 0.0
var _contact_time := -999.0
# El enemigo rebotado se recuerda por instance_id, no por referencia: muere y se libera
# (EnemyBase._die) mientras su cooldown sigue corriendo.
var _bounced_id := 0
var _bounce_time := -999.0
var _move_lock_until := -999.0
## Datos de la PAUSA (`enemy_bounce_pause`), el mismo mecanismo que el JUMP_PAUSE del wall jump: el
## rebote se decide AL APRETAR y espera. Mientras `_hold_until` no vence, el jugador queda quieto
## en el aire y elige con el stick hacia donde sale (neutro = recto hacia arriba); al vencer salen el
## impulso y el push del enemigo, juntos. `_pending_contact_speed` congela la llegada al apretar:
## durante la espera la esfera sigue reportando contacto, ya con el jugador quieto.
var _hold_until := -999.0
var _pending_contact_speed := 0.0
var _pending_enemy: Node

func setup(body: Player) -> void:
	_body = body

## La llama la caja del enemigo, cada frame mientras el jugador siga dentro.
func remember_contact(enemy: Node, normal: Vector3) -> void:
	if _body == null:
		return
	_remember_contact_if_enemy(enemy, normal, _approach_speed())

## `_input_dir` ya no decide nada: el rebote no exige stick. Queda en la firma por los llamadores.
func try_bounce(_input_dir: Vector3) -> bool:
	# Ya hay un rebote esperando en la pausa: el boton se consume y no pasa nada mas (ni doble salto,
	# ni estirar la espera). Mismo criterio que machacar salto en la pausa del wall jump.
	if is_holding():
		return true
	# Sin contacto por la esfera del enemigo queda el enganche asistido, el mismo del wall slide y el
	# Wall Bounce: la caja del player tocando la capsula del enemigo. Aca solo se DETECTA; el cuerpo
	# se acerca recien cuando el rebote ya paso todas sus reglas, asi un salto que no rebota no te
	# deja teletransportado junto al enemigo.
	var assisted := false
	if not _can_bounce():
		if not _find_assisted_contact():
			return false
		assisted = true
	# Ni el stomp ni el lateral piden stick para activarse: basta saltar en el aire dentro de la
	# esfera. El stick solo decide hacia donde sale, al vencer la pausa (ver `_exit_direction`).
	if assisted and not _snap_to_enemy():
		return false
	_mark_bounced()
	var flat := Vector3(_normal.x, 0.0, _normal.z)
	if flat.length_squared() < 0.0001:
		_start(_body.global_position, Vector3.UP)
	else:
		flat = flat.normalized()
		_start(_body.global_position - flat * 0.35, flat)
	return true

func is_holding() -> bool:
	return World.real_now() < _hold_until

## La pausa tiene el cuerpo tomado. La llama Player despues de la gravedad y antes del move: durante
## la espera anula la vertical y devuelve horizontal cero; al vencer suelta el rebote guardado, que
## escribe `bump_velocity` y `vertical_velocity` a tiempo para este mismo move.
func apply_hold(horizontal: Vector3) -> Vector3:
	if _hold_until < 0.0:
		return horizontal
	# Tocar piso durante la espera descarta el rebote: un salto que no salio no sobrevive al corte.
	if _body.is_on_floor():
		cancel()
		return horizontal
	if World.real_now() < _hold_until:
		_body.vertical_velocity = 0.0
		return Vector3.ZERO
	_hold_until = -999.0
	_fire()
	return Vector3.ZERO

func blocks_move_input() -> bool:
	if _body == null or _body.is_on_floor():
		return false
	return is_holding() or World.real_now() < _move_lock_until

func cancel() -> void:
	_enemy = null
	_normal = Vector3.ZERO
	_contact_speed = 0.0
	_contact_time = -999.0
	_move_lock_until = -999.0
	_hold_until = -999.0
	_pending_contact_speed = 0.0
	_release_enemy()

## Suelta al enemigo sujetado (si lo hay) y olvida la referencia. Un rebote cancelado a mitad de la
## pausa no puede dejar al enemigo clavado el resto del tiempo.
func _release_enemy() -> void:
	if is_instance_valid(_pending_enemy) and _pending_enemy.has_method("release_hold"):
		_pending_enemy.call("release_hold")
	_pending_enemy = null

func _mark_bounced() -> void:
	_bounced_id = _enemy.get_instance_id()
	_bounce_time = World.real_now()

## Arranca el rebote. El golpe visual y el stun del enemigo salen AL APRETAR —es lo que hace legible
## la pausa y deja al enemigo quieto—; el impulso del jugador y el push del enemigo salen juntos al
## vencerla, hacia donde apunte el stick en ese instante. Sin pausa, todo sale en este mismo frame
## (con el stick de este frame).
func _start(vfx_pos: Vector3, vfx_normal: Vector3) -> void:
	_body.air_state = Player.AirState.AIRBORNE
	_body.spawn_traversal_bounce_vfx(vfx_pos, vfx_normal)
	_stun_enemy()
	_pending_contact_speed = _contact_speed
	var pause := _body.tuning.enemy_bounce_pause
	if pause <= 0.0:
		_fire()
		return
	_hold_until = World.real_now() + pause
	# El enemigo queda pegado al jugador durante la espera: sin esto el knockback del stun, la
	# gravedad o el descenso del plunge lo separan antes de que salgan los impulsos.
	if is_instance_valid(_pending_enemy) and _pending_enemy.has_method("hold_in_place"):
		_pending_enemy.call("hold_in_place", pause)
	_body.set_momentum(Vector3.ZERO)
	_body.vertical_velocity = 0.0

## Aplica el impulso del jugador y el push del enemigo, en la direccion de `_exit_direction()`. La
## horizontal es fija (`enemy_bounce_away_speed` + la llegada que conserva `momentum_keep`) y la
## vertical tambien: cambia solo hacia donde sale. El lock de input cuenta desde el DESPEGUE, no
## desde el boton —la pausa no se lo come— y protege solo un impulso horizontal: con el stick neutro
## el rebote sale vertical y no bloquea nada.
func _fire() -> void:
	var t := _body.tuning
	var out_dir := _exit_direction()
	# Stick neutro: sale recto arriba con la parabola del doble salto a potencia maxima, no con
	# `enemy_bounce_up_speed` (sobre la gravedad normal quedaba muy corto). Sin horizontal: ni lock
	# ni push, solo queda el stun del apretar.
	if out_dir.length_squared() < 0.0001:
		_body.set_momentum(Vector3.ZERO)
		_body.jump_straight_up_like_double_jump()
		_release_enemy()
		return
	Sfx.play(_body, Sfx.Event.JUMP)  # el neutro ya suena en jump_straight_up_like_double_jump
	var speed := t.enemy_bounce_away_speed + _pending_contact_speed * t.enemy_bounce_momentum_keep
	_body.set_momentum(out_dir * speed)
	_body.vertical_velocity = t.enemy_bounce_up_speed
	_body.air_state = Player.AirState.AIRBORNE
	if out_dir.length_squared() > 0.0001:
		_move_lock_until = World.real_now() + t.enemy_bounce_lock_time
	_push_enemy(out_dir)

## Hacia donde sale el rebote: el stick al vencer la pausa, en CUALQUIER direccion —hacia el enemigo
## lo pasa de largo, de costado lo esquiva, hacia atras rebota—. Con el stick neutro no hay
## horizontal: sale recto hacia arriba (y sin push al enemigo).
func _exit_direction() -> Vector3:
	var locomotion := _body.locomotion
	var stick := locomotion.read_move_input()
	if locomotion.has_move_input(stick):
		var dir := locomotion.camera_relative(stick)
		dir.y = 0.0
		if dir.length_squared() > 0.0001:
			return dir.normalized()
	return Vector3.ZERO

func _can_bounce() -> bool:
	if not _body_can_bounce():
		return false
	if World.real_now() - _contact_time > _body.tuning.enemy_bounce_grace:
		return false
	return _enemy_can_be_bounced(_enemy)

## Lo que el CUERPO del jugador tiene que cumplir para rebotar, haya contacto por esfera o por caja.
## Un Mover EXCLUSIVO (launcher/dash) bloquea el rebote; el NO-EXCLUSIVO (plunge) NO: rebotar en
## un enemigo es justamente la cancelacion del plunge (ver Player.cancel_plunge en _on_jump).
func _body_can_bounce() -> bool:
	if _body == null or World.on_solid_floor(_body) or _body.dash.is_dashing:
		return false
	return not (_body.mover.is_moving() and _body.mover.is_total())

## Cooldown contra el MISMO enemigo; encadenar enemigos distintos siempre se permite.
func _enemy_can_be_bounced(enemy: Node) -> bool:
	if not is_instance_valid(enemy):
		return false
	return not (enemy.get_instance_id() == _bounced_id \
			and World.real_now() - _bounce_time < _body.tuning.enemy_bounce_cooldown)

## Contacto por la caja del enganche asistido (la `WallSlideBox`, la misma del muro) contra la
## capsula del enemigo. Los enemigos muertos o del otro mundo apagan su `collision_layer`, asi que la
## caja no los ve. La normal es la de la capsula en el punto de contacto, hacia afuera: la misma
## convencion que la esfera, asi el stomp y el rebote lateral se deciden igual por los dos caminos.
func _find_assisted_contact() -> bool:
	if not _body_can_bounce():
		return false
	var rest := _body.wall_slide.probe_assist_box(World.LAYER_ENEMY)
	if rest.is_empty():
		return false
	var enemy := instance_from_id(rest.get("collider_id", 0)) as Node
	if not _enemy_can_be_bounced(enemy):
		return false
	var normal: Vector3 = rest.get("normal", Vector3.ZERO)
	if normal.length_squared() < 0.0001:
		return false
	return _remember_contact_if_enemy(enemy, normal.normalized(), _approach_speed())

## Acerca el jugador contra la capsula del enemigo, por el mismo reposicionamiento que el muro: sin
## tocar ninguna velocidad, y la camara ignora el tramo. Si lo primero que toca no es ese enemigo,
## no queda movido y no hay rebote.
func _snap_to_enemy() -> bool:
	return _body.wall_slide.assist_snap(-_normal * _body.wall_slide.assist_reach(), _enemy)

## Rapidez horizontal de LLEGADA: `approach_velocity`, la de antes del move. `velocity` ya viene
## recortada contra lo que choco (la capsula del enemigo incluida), y el snap asistido tampoco la
## toca: es la velocidad con la que venias, no la del tp.
func _approach_speed() -> float:
	return Vector3(_body.approach_velocity.x, 0.0, _body.approach_velocity.z).length()

func _remember_contact_if_enemy(collider: Node, normal: Vector3, contact_speed: float) -> bool:
	var object := collider as CollisionObject3D
	if object == null or (object.collision_layer & World.LAYER_ENEMY) == 0:
		return false
	_enemy = collider
	_normal = normal
	_contact_speed = contact_speed
	_contact_time = World.real_now()
	return true

## Reaccion del enemigo: stun primero, push despues. Ese orden es obligatorio y es el mismo que usan
## las armas (ver EnemyBase.apply_spike_hit): `push()` solo desplaza si la reserva de poise quedo
## quebrada, asi que sin el stun previo el empujon se descarta entero y el enemigo aguanta plantado.
## El rebote pisa poise, nunca vida: no hace daño.
##
## Con pausa, el stun sale al apretar y el push al vencer: el enemigo queda quieto mientras el jugador
## espera, y los dos salen despedidos a la vez. El orden stun → push se conserva igual.
## El enemigo se guarda en `_pending_enemy` al apretar: durante la espera la caja de otro enemigo
## puede pisar `_enemy`, y el push tiene que ir al que rebotaste.
func _stun_enemy() -> void:
	_pending_enemy = _enemy
	if not is_instance_valid(_pending_enemy):
		return
	var stun: StunSettings = _body.tuning.enemy_bounce_stun
	if stun != null and _pending_enemy.has_method("try_apply_stun"):
		_pending_enemy.call("try_apply_stun", stun.duration_for(_pending_enemy.is_airborne()),
				stun.poise_damage)

## `away` es la direccion horizontal en la que sale el jugador (la del stick o la normal); el enemigo
## sale hacia el lado contrario. Con el stick neutro viene en cero: no hay horizontal, asi que se
## stunea pero no se empuja.
func _push_enemy(away: Vector3) -> void:
	var enemy := _pending_enemy
	_release_enemy()
	if not is_instance_valid(enemy) or away.length_squared() < 0.0001:
		return
	var push: PushSettings = _body.tuning.enemy_bounce_push
	if push != null and enemy.has_method("push"):
		enemy.call("push", -away, push)

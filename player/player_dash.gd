class_name PlayerDash extends Node3D
## Bloque (ex PlayerDash.cs): dash terrestre/aéreo + boost de momentum + dash ofensivo.
## El daño vive AQUÍ (Hitbox esférico hijo), no en el glue: el dash es la única mecánica
## de movimiento que toca combate, así que ese acoplamiento queda contenido en este bloque.
## v2: SOLO el dash ofensivo (force_dash, ej. el cargado de la espada) atraviesa enemigos
## quitando la capa enemy del collision_mask (reemplaza el hack de Physics.IgnoreCollision
## de v1). El dodge de esquivar choca con enemigos y objetos, no los traspasa.

signal airdash_changed(available: bool)
## Cambio en la reserva de dodges de SUELO. Lo escucha el HUD para dibujar un icono por carga
## (mismo patrón que PlayerArm.taps_changed).
signal charges_changed(available: int, max_charges: int)

var is_dashing := false

var _body: Player
var _loco: PlayerLocomotion
var _cancel_controlled_movement: Callable
## Dodges aéreos gastados en este salto (tope: `tuning.air_dash_max_charges`).
var _airdashes_used := 0
var _dash_dir := Vector3.ZERO
var _timer := 0.0
var _active_distance := 0.01
var _active_duration := 0.01
var _is_forced_dash := false
var _iframe_timer := 0.0
var _exit_bop_velocity := Vector3.ZERO
var _exit_bop_vertical_speed := 0.0
## Empujón aéreo esperando su `airdash_push_delay`. Rumbo congelado al apretar.
var _push_pending := false
var _push_aim := Vector3.ZERO
## Cargas de suelo gastadas. El aire NO las toca: allá manda `_airdashes_used`.
var _charges_used := 0
## Instante en que vuelve el pool ENTERO. Cada dodge de suelo lo re-arma, así que no es un
## cooldown por carga: es una ventana de inactividad (ver _refresh_charges).
var _refill_at := -999.0
## El dash en curso es un dodge de suelo: el unico que habilita el salto tras dash.
var _is_ground_dodge := false
## Hasta cuando un salto todavia cuenta como salto tras dash una vez terminado el dodge.
var _dash_jump_until := -INF

@onready var _hitbox: Hitbox = $DashHitbox
@onready var _hitbox_shape: CollisionShape3D = $DashHitbox/CollisionShape3D
@onready var _particles: GPUParticles3D = get_node_or_null("DashParticles") as GPUParticles3D

func setup(body: Player, loco: PlayerLocomotion, cancel_controlled_movement: Callable) -> void:
	_body = body
	_loco = loco
	_cancel_controlled_movement = cancel_controlled_movement
	var t := body.tuning
	_hitbox.source = body
	_hitbox.damage = t.dash_damage
	var no_stun := StunSettings.new()
	no_stun.grounded = 0.0
	no_stun.airborne = 0.0
	_hitbox.stun = no_stun
	_hitbox.can_be_parried = false  # el dash nunca se parria (solo la espada)
	(_hitbox_shape.shape as SphereShape3D).radius = t.dash_hit_radius
	_hitbox.landed.connect(_on_dash_hit)
	_tint_particles_from_world()

## El color del dash vive en World (COLOR_TRAVERSAL_DASH), no en el .tscn: el material del
## emisor trae solo un preview de editor y acá se pinta desde la fuente única (ver Colores de mundo).
func _tint_particles_from_world() -> void:
	if _particles == null:
		return
	var mesh := _particles.draw_pass_1 as PrimitiveMesh
	if mesh == null:
		return
	var mat := mesh.material as StandardMaterial3D
	if mat == null:
		return
	mat.albedo_color = World.COLOR_TRAVERSAL_DASH
	if mat.emission_enabled:
		mat.emission = World.COLOR_TRAVERSAL_DASH_EMISSION

func restore_airdash() -> void:
	_set_airdashes_used(0)

func can_airdash() -> bool:
	return _airdashes_used < max_air_charges()

func max_air_charges() -> int:
	if _body == null or _body.tuning == null:
		return 1
	return _body.tuning.air_dash_max_charges

## Dodges de suelo que quedan en la reserva.
func charges_available() -> int:
	return maxi(0, max_charges() - _charges_used)

func max_charges() -> int:
	if _body == null or _body.tuning == null:
		return 1
	return _body.tuning.dash_max_charges

## Recuperación del pool de suelo: NO hay cooldown entre dashes ni recarga de a una. Basta con
## pasar `dash_charge_refill_delay` segundos sin dodgear para que vuelvan TODAS las cargas de
## golpe, se haya gastado una o el pool entero.
## Vive en _process (y no colgado del dodge) por lo mismo que PlayerArm._refresh_regen: el guard
## de `dodge()` corta antes de llegar a gastar cuando no queda margen, así que si la recuperación
## dependiera de un dodge el jugador quedaría sin dash para siempre al agotarse.
func _process(_delta: float) -> void:
	if _charges_used <= 0 or World.real_now() < _refill_at:
		return
	_charges_used = 0
	charges_changed.emit(charges_available(), max_charges())

func _spend_charge() -> void:
	_charges_used = mini(_charges_used + 1, max_charges())
	_refill_at = World.real_now() + _body.tuning.dash_charge_refill_delay
	charges_changed.emit(charges_available(), max_charges())

func cancel() -> void:
	if _push_pending:
		# Cortado durante la espera (golpe, Mover...): el empujón no sale, pero el airdash ya se gastó.
		_push_pending = false
		is_dashing = false
		return
	if is_dashing:
		_end_dash()

## Esquiva del jugador (el dueño ya soltó el swing si lo había).
## `forced_dir` (horizontal, en coordenadas de mundo) pisa la lectura del stick: lo pide el dodge que
## CORTA un recorrido en curso (hoy, el viaje al ledge), donde la direccion ya la eligio el recorrido.
func dodge(forced_dir := Vector3.ZERO) -> void:
	# En el aire: `air_dash_max_charges` por salto. En el piso: pool de `dash_max_charges` seguidos,
	# sin cooldown entre ellos, que se recarga entero tras `dash_charge_refill_delay` sin dodgear.
	# Los dos gates van ANTES del world switch: un dodge que no sale no dispara el modificador.
	var grounded := _body.is_on_floor()
	if grounded:
		if charges_available() <= 0:
			return
	elif not can_airdash():
		return
	_body.fire_action_world_switch()
	if not grounded:
		_set_airdashes_used(_airdashes_used + 1)
		_air_push(forced_dir)
		return
	_spend_charge()
	# El dodge golpea SOLO si había barra: spend_dash devuelve si alcanzaba el coste
	# (igual mueve sin barra, solo que sin daño).
	var had_bar := _body.meter != null and _body.meter.spend_dash()

	var input := _loco.read_move_input()
	var camera_dir := _loco.camera_relative(input)
	if forced_dir.length_squared() > 0.0001:
		_dash_dir = forced_dir.normalized()
	elif _loco.has_move_input(input):
		_dash_dir = _loco.movement_direction(input, camera_dir).normalized()
	else:
		_dash_dir = _body.forward()
	# El dash es dueño del rumbo mientras dura, asi que tambien se queda con el rumbo de salida:
	# cortar la parabola del salto (normal o doble) evita que al terminar el dodge el jugador sea
	# devuelto a la direccion con la que despego. force_dash ya lo hace via _cancel_controlled_movement.
	_body.cancel_jump_arc()
	# Dodge: choca con enemigos y objetos (pass_through_enemies = false). La distancia captura el
	# nivel de sprint al ARRANCAR: aunque el boost venza durante estos pocos frames, el dash conserva
	# el alcance que ya cobro. Los force_dash de armas y bloques mantienen su distancia declarada.
	var dash_distance := _body.tuning.dash_distance \
			* _body.sprint_scale(PlayerSprint.DASH_DISTANCE)
	_start_dash(_dash_dir, dash_distance, _body.tuning.dash_duration, true, false,
			had_bar and _body.tuning.dash_deals_damage, false, false)
	_is_ground_dodge = true
	# Clampeado a _active_duration: el timer de tick() solo corre mientras is_dashing, así que
	# un i-frame más largo que el dash nunca se apagaría solo.
	_iframe_timer = minf(_body.tuning.dodge_iframe_duration, _active_duration)

## Dodge AÉREO: no es un dash sino un empujón con la fuerza del wall jump, hacia donde apunta el
## stick y a `airdash_push_angle` sobre el horizonte. Después mandan la gravedad y el momentum, como
## tras cualquier wall jump. Sin stick sale hacia adelante.
func _air_push(forced_dir: Vector3) -> void:
	var aim := forced_dir
	if aim.length_squared() < 0.0001:
		var input := _loco.read_move_input()
		if _loco.has_move_input(input):
			aim = _loco.movement_direction(input, _loco.camera_relative(input))
		else:
			aim = _body.forward()
	cancel()
	_cancel_controlled_movement.call()
	_body.cancel_jump_arc()
	_push_aim = aim
	if _body.tuning.airdash_push_delay <= 0.0:
		_fire_air_push()
		return
	# La espera usa `is_dashing` a propósito: mientras dura, Player le cede el cuerpo a tick() y
	# gravedad, wall slide y rebote no corren. Por eso el jugador queda clavado donde apretó.
	_push_pending = true
	is_dashing = true
	_timer = _body.tuning.airdash_push_delay
	_body.vertical_velocity = 0.0

func _tick_air_push_hold(delta: float) -> void:
	_timer -= delta
	_body.velocity = Vector3.ZERO
	World.move_and_slide(_body)
	if _timer <= 0.0:
		_fire_air_push()

func _fire_air_push() -> void:
	_push_pending = false
	is_dashing = false
	var t := _body.tuning
	_body.wall_slide.launch_from_support(_push_aim, _push_aim, t.airdash_push_power_percent,
			t.airdash_push_angle, Sfx.Event.DASH)
	var elevation := deg_to_rad(t.airdash_push_angle)
	var flat := Vector3(_push_aim.x, 0.0, _push_aim.z).normalized()
	_body.burst_air_push(flat * cos(elevation) + Vector3.UP * sin(elevation))

## Dash dirigido por otra mecánica (dash cargado de la espada, paso del Mazo, bloque verde).
## Por defecto SOLO movimiento; con `deals_damage` prende el DashHitbox propio del player y
## daña al atravesar (lo usa el bloque verde). Espada/Mazo lo dejan en false: su daño, si lo
## hay, lo pone el ataque que solicito el desplazamiento.
func force_dash(dir: Vector3, distance: float, duration: float, boost_bump_momentum: bool,
		deals_damage := false) -> void:
	if dir.length_squared() < 0.0001:
		dir = _body.forward()
	# Conserva Y: los bloques de traversal pueden orientar el dash hacia arriba o abajo.
	# Dash ofensivo: atraviesa enemigos, choca con objetos (pass_through_enemies = true).
	_start_dash(dir.normalized(), distance, duration, boost_bump_momentum, true, deals_damage, true,
			true)

## Reorienta un force_dash que ya esta corriendo. No reinicia su duracion ni su distancia: solo
## cambia la direccion que cobrara el siguiente tick. El dodge normal nunca acepta steering externo.
func steer_force_dash(dir: Vector3) -> void:
	if not is_dashing or not _is_forced_dash or dir.length_squared() < 0.0001:
		return
	_dash_dir = dir.normalized()

## Impulso extra para el final del dash (ej. el bop de salida del bloque verde).
func set_exit_bop(dir: Vector3, forward_speed: float, vertical_speed: float) -> void:
	var horizontal_dir := Vector3(dir.x, 0.0, dir.z)
	_exit_bop_velocity = Vector3.ZERO
	if horizontal_dir.length_squared() > 0.0001:
		_exit_bop_velocity = horizontal_dir.normalized() * forward_speed
	_exit_bop_vertical_speed = vertical_speed

## Un salto pedido AHORA sale como salto tras dash: hay un dodge de suelo corriendo o termino hace
## menos de `dash_jump_grace`. Solo con piso real debajo: un dodge que se salio del borde ya esta en
## el aire, y ahi el salto es el doble salto, no un rebote gratis.
func can_dash_jump() -> bool:
	if not _body.tuning.dash_jump_enabled or not World.on_solid_floor(_body):
		return false
	return (is_dashing and _is_ground_dodge) or World.real_now() < _dash_jump_until

## Corta el dodge (si sigue) y cierra la ventana. Devuelve el rumbo del dash: el Player lo usa como
## salida del rebote cuando no hay stick.
func consume_dash_jump() -> Vector3:
	cancel()
	_dash_jump_until = -INF
	return _dash_dir

## I-frames del dodge de esquiva. force_dash (dash ofensivo) nunca los pide.
func is_invulnerable() -> bool:
	return _iframe_timer > 0.0

func tick(delta: float) -> void:
	if _push_pending:
		_tick_air_push_hold(delta)
		return
	_timer -= delta
	_iframe_timer -= delta
	var speed := _active_distance / _active_duration
	# El hitbox acompaña el dash: offset vertical + adelante en la dirección del dash (local).
	_hitbox.position = Vector3.UP * _body.tuning.dash_hit_vertical_offset \
			+ _body.global_basis.inverse() * (_dash_dir * _body.tuning.dash_hit_forward_offset)
	_body.velocity = _dash_dir * speed + _body.bump_velocity
	World.move_and_slide(_body)
	_activate_overlapping_traversal_blocks()
	# Siluetas del dash. Va acá y no en _start_dash porque el pedido se re-extiende solo: así cubre
	# igual un dodge corto que un force_dash largo, sin que la duración se tenga que declarar dos
	# veces. Un force_dash pedido por un arma que costó barra NO se pinta de verde — la ventana de
	# combate tiene prioridad y ya está abierta (ver MeshAfterimages._priority).
	# El dodge propio ya no las pide: sale en humo (DashSmoke, ver _uses_smoke).
	if _body.afterimages != null and not _uses_smoke() and not _uses_dash_trail():
		_body.afterimages.activate(MeshAfterimages.Source.DASH)
	if _timer <= 0.0:
		_end_dash(true)

func _start_dash(dir: Vector3, distance: float, duration: float, boost_bump_momentum: bool,
		cancel_controlled: bool, deal_damage: bool, pass_through_enemies: bool,
		forced_dash: bool) -> void:
	if cancel_controlled:
		_cancel_controlled_movement.call()
	Sfx.play(_body, Sfx.Event.DASH)
	# El dash borra la caída acumulada: sin esto, Player.vertical_velocity sobrevive al dash
	# y al salir seguís cayendo a la velocidad que traías antes de entrar.
	_body.vertical_velocity = 0.0
	_exit_bop_velocity = Vector3.ZERO
	_exit_bop_vertical_speed = 0.0
	_dash_dir = dir
	_is_forced_dash = forced_dash
	_is_ground_dodge = false  # dodge() lo prende despues; cualquier otro dash lo deja apagado
	_dash_jump_until = -INF
	_active_distance = maxf(0.01, distance)
	_active_duration = maxf(0.01, duration)
	if boost_bump_momentum:
		_boost_bump_momentum()
	is_dashing = true
	_timer = _active_duration
	if pass_through_enemies:
		_body.collision_mask &= ~World.LAYER_ENEMY  # solo el dash ofensivo atraviesa enemigos
	if deal_damage:
		_hitbox.begin_swing()
	if _uses_dash_trail():
		_body.dash_trail.start(dir)
	if _uses_smoke():
		_body.dash_smoke.start(dir)
	elif not _uses_dash_trail():
		_set_particles(true)

func _end_dash(apply_exit_bop := false) -> void:
	if _uses_dash_trail():
		_body.dash_trail.stop()
	if _uses_smoke():
		_body.dash_smoke.stop()
	is_dashing = false
	_is_forced_dash = false
	_iframe_timer = 0.0
	# Solo el final natural del dodge (apply_exit_bop) abre la gracia: uno cortado por un golpe o
	# un Mover no deja un salto tras dash pendiente.
	if _is_ground_dodge and apply_exit_bop:
		_dash_jump_until = World.real_now() + _body.tuning.dash_jump_grace
	_is_ground_dodge = false
	_hitbox.end_swing()
	_body.collision_mask |= World.LAYER_ENEMY
	_set_particles(false)
	# Continuidad post-dash: la inercia aérea del input queda apuntando a la salida del dash
	# a velocidad de carrera (el exceso, si lo hubo, ya vive en bump por el boost de momentum).
	_loco.set_air_velocity(_dash_dir * _body.tuning.move_speed)
	if apply_exit_bop:
		_apply_exit_bop()
	else:
		_exit_bop_velocity = Vector3.ZERO
		_exit_bop_vertical_speed = 0.0

func _apply_exit_bop() -> void:
	var has_bop := _exit_bop_velocity.length_squared() > 0.0001 \
			or absf(_exit_bop_vertical_speed) > 0.0001
	if _exit_bop_velocity.length_squared() > 0.0001:
		# El bop lo define el bloque verde, así que PISA el momentum en vez de sumársele: su empuje
		# de salida es siempre el mismo, se llegue al bloque parado o encadenando.
		_body.set_momentum(_exit_bop_velocity)
	if absf(_exit_bop_vertical_speed) > 0.0001:
		_body.vertical_velocity = _exit_bop_vertical_speed
		_body.air_state = Player.AirState.AIRBORNE
	if has_bop:
		_burst_exit_bop()
	_exit_bop_velocity = Vector3.ZERO
	_exit_bop_vertical_speed = 0.0

## Estallido verde en el momento en que el bop del bloque verde empuja al player (color del dash
## desde World, no hardcodeado). Se cuelga del padre del player para sobrevivir al frame.
func _burst_exit_bop() -> void:
	var t := _body.tuning
	if not t.dash_bop_burst_enabled:
		return
	var host := _body.get_parent()
	if host == null:
		host = _body
	World.spawn_color_burst(host, _body.global_position + Vector3.UP,
			World.COLOR_TRAVERSAL_DASH, World.COLOR_TRAVERSAL_DASH_EMISSION,
			t.dash_bop_burst_amount, t.dash_bop_burst_speed, t.dash_bop_burst_gravity,
			t.dash_bop_burst_lifetime, t.dash_bop_burst_size)

## El dodge del jugador (no forzado) usa el nuevo trail evaporativo verde (`DashTrail`), y/o el
## dash de humo (`DashSmoke`) si `replace_dash_smoke` está apagado. El force_dash de armas y bloques
## conserva siluetas y particulas — no es un dash del jugador sino el desplazamiento de un ataque o
## de un bloque, y su color lo decide quien lo pide.
func _uses_dash_trail() -> bool:
	return not _is_forced_dash and _body.dash_trail != null \
			and _body.dash_trail.tuning != null and _body.dash_trail.tuning.enabled

func _uses_smoke() -> bool:
	if _is_forced_dash or _body.dash_smoke == null:
		return false
	if _uses_dash_trail() and _body.dash_trail.replaces_dash_smoke():
		return false
	return true

func _set_particles(active: bool) -> void:
	if _particles != null and _particles.emitting != active:
		_particles.emitting = active

## El dash activa bloques de traversal aunque no haya gastado barra. No usa el DashHitbox para
## esto: abrirlo durante cada dodge haria que tambien "pegue" enemigos con dano cero, disparando
## sus reacciones de impacto. La consulta conserva el volumen real del hitbox y solo entrega la
## activacion a los TraversalBlock que toca el dash.
func _activate_overlapping_traversal_blocks() -> void:
	var shape := _hitbox_shape.shape
	if shape == null:
		return
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = _hitbox_shape.global_transform
	query.collision_mask = World.LAYER_HURTBOX
	query.collide_with_areas = true
	query.collide_with_bodies = false
	for result in get_world_3d().direct_space_state.intersect_shape(query):
		var hurtbox := result.get("collider") as Hurtbox
		if hurtbox == null:
			continue
		var block := hurtbox.owner_node as TraversalBlock
		if block != null:
			block.activate(_body, true)

func _boost_bump_momentum() -> void:
	var horizontal := Vector3(_body.bump_velocity.x, 0.0, _body.bump_velocity.z)
	if horizontal.length_squared() < 0.01:
		return
	var t := _body.tuning
	var dash_speed := _active_distance / maxf(0.01, _active_duration)
	var boosted := minf(
		t.dash_bump_max_speed,
		horizontal.length() * t.dash_bump_momentum_multiplier
			+ dash_speed * t.dash_bump_dash_speed_multiplier
	)
	_body.set_momentum(_dash_dir * boosted)

## Golpe del dash ofensivo: frena la caida, pero NO le come el momentum horizontal — el
## desplazamiento del dash es el move; el impacto pide su Float sin cortar momentum horizontal.
func _on_dash_hit(hurtbox: Hurtbox, _died: bool) -> void:
	if not hurtbox.triggers_air_hit_stall:
		return
	var f := _body.tuning.dash_air_hit_floater
	if f != null:
		_body.request_float(f.duration, f.fall_scale)

## La señal sigue siendo "queda o no queda dodge aéreo" (la lee el HUD); se emite en cada cambio
## del contador para que el icono se refresque también al cambiar el tope desde el menu F3.
func _set_airdashes_used(used: int) -> void:
	if _airdashes_used == used:
		return
	_airdashes_used = used
	airdash_changed.emit(can_airdash())

## Re-emite las dos señales del HUD tras cambiar los topes en caliente (menu F3).
func refresh_charges() -> void:
	_charges_used = mini(_charges_used, max_charges())
	charges_changed.emit(charges_available(), max_charges())
	airdash_changed.emit(can_airdash())

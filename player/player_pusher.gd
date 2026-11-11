class_name PlayerPusher extends Node
## Variante balistica del Mover para el propio Player. Usa PushSettings para que angulo, gravedad
## y rebotes tengan el mismo lenguaje que el push de EnemyBase.

signal pusher_started
signal pusher_ended

var _body: CharacterBody3D
var _settings: PushSettings
var _active := false
var _floor_bounces := 0
var _wall_bounces := 0
## Punto donde el arco corta en seco (INF = no corta, sigue hasta piso o pared). Es el tiron del
## Brazo: llegas delante del enemigo y te quedas ahi, no seguis de largo.
var _stop_at := Vector3.INF
var _stop_dir := Vector3.ZERO
## Tiron GRABBED del Brazo: `cancel()` no lo corta, solo `release()` (salto, dash, respawn).
var _grab := false

func setup(body: CharacterBody3D) -> void:
	_body = body

func is_pushing() -> bool:
	return _active

## True durante el tiron GRABBED del Brazo: nada lo corta salvo saltar o dashear.
func is_grab_pull() -> bool:
	return _active and _grab

## Corta el arco en curso. El tiron GRABBED lo ignora: ese solo se suelta con `release()`.
func cancel() -> void:
	if _grab:
		return
	release()

## Corta el arco en curso, GRABBED incluido. Lo llaman solo el salto, el dash y el respawn.
func release() -> void:
	if not _active:
		return
	_active = false
	_grab = false
	_restore_enemy_collision()
	pusher_ended.emit()

## `aim_at` (opcional): la vertical inicial se calcula para que el arco pase por la altura de ese
## punto (ver PushSettings.aimed_vertical_speed). Sin el, manda el `angle_degrees`.
## `grab`: el tiron del Brazo. El arco corta en seco al llegar a `aim_at` en planta (sin velocidad que
## siga) y solo `release()` lo interrumpe antes.
func start_pusher(settings: PushSettings, direction: Vector3, aim_at := Vector3.INF,
		grab := false) -> void:
	if _body == null or settings == null:
		return
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return
	_settings = settings
	_floor_bounces = 0
	_wall_bounces = 0
	_grab =grab and aim_at.is_finite()
	_stop_at = aim_at if _grab else Vector3.INF
	_stop_dir = direction.normalized()
	# Al iniciar pegado en el aire, el collider del enemigo bloqueaba el primer frame del arco.
	# El ataque ya lo empuja y el Player debe atravesar ESE cuerpo, igual que un dash ofensivo.
	_body.collision_mask &= ~World.LAYER_ENEMY
	_start_arc(direction.normalized())
	if aim_at.is_finite():
		var aimed := settings.aimed_vertical_speed(_body.global_position, aim_at, _body.velocity)
		if not is_nan(aimed):
			_body.velocity.y = aimed
	pusher_started.emit()

func tick(delta: float) -> void:
	if not _active or _body == null or _settings == null:
		return
	# Igual que EnemyBase._update_airborne: el arco es dueno de su propia aceleracion vertical;
	# no usa la gravedad normal del Player mientras esta activo.
	_body.velocity.y += _settings.acceleration * maxf(0.0, delta)
	if _stop_at.is_finite() and _tick_toward_stop(delta):
		return
	var arrival_velocity := _body.velocity
	World.move_and_slide(_body)
	if _body.is_on_wall():
		_try_wall_bounce(arrival_velocity)
	if not _active:
		return
	if _body.is_on_floor():
		if _try_floor_bounce():
			return
		_finish()
		return

## Si este frame llega (o se pasaria) del punto de parada, recorre justo lo que falta y termina
## quieto. True = termino.
func _tick_toward_stop(delta: float) -> bool:
	var remaining := (_stop_at - _body.global_position).dot(_stop_dir)
	var planar_speed := Vector2(_body.velocity.x, _body.velocity.z).length()
	if delta <= 0.0 or remaining > planar_speed * delta:
		return false
	var planar := _stop_dir * maxf(0.0, remaining) / delta
	_body.velocity.x = planar.x
	_body.velocity.z = planar.z
	World.move_and_slide(_body)
	_body.velocity.y = 0.0
	_finish()
	return true

func _start_arc(direction: Vector3, speed_scale := 1.0) -> void:
	var speeds := _settings.initial_velocity() * maxf(0.0, speed_scale)
	_body.velocity = direction * speeds.x
	_body.velocity.y = speeds.y
	_active = true

## Pared: rebota como contra el piso mientras queden `wall_bounce_times` (arco espejado); agotados,
## `Stop On Wall` decide si termina. El tiron del Brazo no rebota: va a un punto fijo.
## `arrival_velocity` es la de antes del move, que ya le recorto el tramo contra la pared.
func _try_wall_bounce(arrival_velocity: Vector3) -> void:
	if not _active:
		return
	for i in _body.get_slide_collision_count():
		var normal := _body.get_slide_collision(i).get_normal()
		if absf(normal.y) > 0.7:
			continue
		if not _grab and _wall_bounces < _settings.wall_bounce_times:
			var bounce_dir := PushSettings.wall_bounce_direction(arrival_velocity, normal)
			if bounce_dir != Vector3.ZERO:
				var scale := _settings.wall_bounce_scale(_wall_bounces)
				_wall_bounces += 1
				_spawn_wall_vfx(normal)
				_start_arc(bounce_dir, scale)
				return
		if not _settings.stops_on(PushSettings.STOP_ON_WALL):
			return
		_spawn_wall_vfx(normal)
		_finish()
		return

func _spawn_wall_vfx(normal: Vector3) -> void:
	var player := _body as Player
	if player != null:
		player.spawn_traversal_bounce_vfx(_body.global_position - normal * 0.35, normal)

func _try_floor_bounce() -> bool:
	if _floor_bounces >= _settings.floor_bounce_times:
		return false
	var planar := Vector3(_body.velocity.x, 0.0, _body.velocity.z)
	if planar.length_squared() < 0.0001:
		return false
	var scale := _settings.floor_bounce_scale(_floor_bounces)
	_floor_bounces += 1
	_start_arc(planar.normalized(), scale)
	_body.velocity.y = absf(_body.velocity.y)
	return true

func _finish() -> void:
	if not _active:
		return
	_active = false
	_grab = false
	_body.velocity.x = 0.0
	_body.velocity.z = 0.0
	_restore_enemy_collision()
	pusher_ended.emit()

func _restore_enemy_collision() -> void:
	if _body != null:
		_body.collision_mask |= World.LAYER_ENEMY

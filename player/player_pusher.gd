class_name PlayerPusher extends Node
## Variante balistica del Mover para el propio Player. Usa PushSettings para que angulo, gravedad
## y rebotes tengan el mismo lenguaje que el push de EnemyBase.

signal pusher_started
signal pusher_ended

var _body: CharacterBody3D
var _settings: PushSettings
var _active := false
var _floor_bounces := 0

func setup(body: CharacterBody3D) -> void:
	_body = body

func is_pushing() -> bool:
	return _active

func cancel() -> void:
	if not _active:
		return
	_active = false
	_restore_enemy_collision()
	pusher_ended.emit()

## `aim_at` (opcional): la vertical inicial se calcula para que el arco pase por la altura de ese
## punto (ver PushSettings.aimed_vertical_speed). Es el tiron del Brazo hacia un enemigo que resiste:
## si esta abajo bajas hasta el, si esta arriba subis. Sin el, manda el `angle_degrees`.
func start_pusher(settings: PushSettings, direction: Vector3, aim_at := Vector3.INF) -> void:
	if _body == null or settings == null:
		return
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return
	_settings = settings
	_floor_bounces = 0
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
	World.move_and_slide(_body)
	if _body.is_on_wall():
		_try_wall_bounce()
	if not _active:
		return
	if _body.is_on_floor():
		if _try_floor_bounce():
			return
		_finish()
		return
func _start_arc(direction: Vector3, speed_scale := 1.0) -> void:
	var speeds := _settings.initial_velocity() * maxf(0.0, speed_scale)
	_body.velocity = direction * speeds.x
	_body.velocity.y = speeds.y
	_active = true

func _try_wall_bounce() -> void:
	if not _active or not _settings.stops_on(PushSettings.STOP_ON_WALL):
		return
	for i in _body.get_slide_collision_count():
		var normal := _body.get_slide_collision(i).get_normal()
		if absf(normal.y) > 0.7:
			continue
		var player := _body as Player
		if player != null:
			player.spawn_traversal_bounce_vfx(_body.global_position - normal * 0.35, normal)
		_finish()
		return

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
	_body.velocity.x = 0.0
	_body.velocity.z = 0.0
	_restore_enemy_collision()
	pusher_ended.emit()

func _restore_enemy_collision() -> void:
	if _body != null:
		_body.collision_mask |= World.LAYER_ENEMY

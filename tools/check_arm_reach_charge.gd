extends RefCounted
## Ejecutar por MCP game_eval con el juego completo abierto:
## return await load("res://tools/check_arm_reach_charge.gd").new().run(get_tree().get_first_node_in_group("player"))
## Vigila la carga de la cuerda del Brazo (PlayerArmGrab._begin_charge): toda cuerda carga en el
## muñon y despues sale disparada, tardando en total lo mismo que la cuerda normal. La del agarre no
## flota. Cubre aire, wall slide (arma el columpio), piso y el tap de empujon. Restaura todo.

const DISTANCE := 10.0
## Margen de los tiempos medidos: se mide frame a frame, asi que un frame de fisica de mas no es falla.
const TIME_TOLERANCE := 0.05

func run(player: Player) -> Dictionary:
	var failures: Array[String] = []
	var original_transform := player.global_transform
	var original_mode := player.process_mode
	var original_disable := player.disable_mode
	var original_tuning := player.arm.tuning
	player.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.arm.tuning = original_tuning.duplicate() as ArmTuning
	var tuning: ArmTuning = player.arm.tuning
	tuning.reach_charge_enabled = true
	var grab := player.arm_grab
	var forward := player.locomotion.camera_relative(Vector2.UP * -1.0).normalized()
	var origin := Vector3(1000.0, 1000.0, 1000.0)

	var wall := StaticBody3D.new()
	wall.collision_layer = World.LAYER_WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 4.0, 4.0)
	shape.shape = box
	wall.add_child(shape)
	player.get_tree().root.add_child(wall)
	wall.global_position = origin + forward * (DISTANCE + 2.0) + Vector3.DOWN * 2.0
	await player.get_tree().physics_frame

	var ledge := LedgeProbe.new()
	ledge.outward = -forward
	ledge.tangent = Vector3.UP.cross(-forward).normalized()
	ledge.collider = wall

	# --- En el aire: carga, suspende y dispara ---
	_place_airborne(player, origin)
	ledge.anchor = player.global_position + Vector3.UP * tuning.grab_tether_player_offset_y \
			+ forward * DISTANCE
	player.vertical_velocity = 8.0  # subiendo: la carga no toca la vertical
	var normal_time := PlayerArmGrab._reach_travel_time(DISTANCE, tuning.ledge_reach_speed,
			tuning.ledge_reach_acceleration)
	var shot_time := DISTANCE / tuning.reach_charge_shot_speed
	var started := World.real_now()
	grab.start_ledge_reach(ledge)
	if not grab.is_charging():
		failures.append("En el aire la cuerda al filo no cargo.")
	if player.floater.is_floating():
		failures.append("La carga prendio un flote: el flote es del tap, no del agarre.")
	if not is_equal_approx(player.vertical_velocity, 8.0):
		failures.append("La carga toco la vertical (venia subiendo a 8 m/s).")
	if not is_equal_approx(grab._charge_duration, maxf(0.0, normal_time - shot_time)):
		failures.append("La carga no dura lo de la cuerda normal menos el disparo (%.3f vs %.3f)."
				% [grab._charge_duration, normal_time - shot_time])
	# Corre la cuerda frame a frame hasta que se agarre.
	var charge_ended_at := -1.0
	var connected_at := -1.0
	for i: int in 240:
		await player.get_tree().physics_frame
		grab.tick_reach(1.0 / Engine.physics_ticks_per_second)
		if charge_ended_at < 0.0 and not grab.is_charging():
			charge_ended_at = World.real_now()
		if not grab.is_reaching():
			connected_at = World.real_now()
			break
	if connected_at < 0.0:
		failures.append("La cuerda cargada nunca llego al filo.")
	else:
		if absf((charge_ended_at - started) - grab_charge_expected(normal_time, shot_time)) \
				> TIME_TOLERANCE:
			failures.append("La carga duro %.3f s, se esperaban %.3f s."
					% [charge_ended_at - started, grab_charge_expected(normal_time, shot_time)])
		if absf((connected_at - started) - normal_time) > TIME_TOLERANCE + shot_time:
			failures.append("El total fue %.3f s, la cuerda normal tarda %.3f s."
					% [connected_at - started, normal_time])
		if not grab.is_on_ledge():
			failures.append("Al llegar la cuerda cargada no agarro el filo.")
	_release(player)

	# --- Soltar a mitad de la carga: se corta ---
	_place_airborne(player, origin)
	grab.start_ledge_reach(ledge)
	await player.get_tree().physics_frame
	if not grab.cancel_ledge_reach():
		failures.append("No se pudo cortar la cuerda durante la carga.")
	if grab.is_charging():
		failures.append("Cortar la carga la dejo viva.")
	_release(player)

	# --- Deslizando una pared: carga y al llegar arma el columpio ---
	_place_airborne(player, origin)
	player.wall_slide.state = PlayerWallSlide.State.SLIDE
	player.wall_slide.wall_normal = -forward
	player.wall_slide._begin_slide(ledge.tangent * 12.0)
	if player.wall_slide.is_sliding:
		grab.start_ledge_reach(ledge)
		if not grab.is_charging():
			failures.append("Deslizando una pared la cuerda no cargo.")
		for i: int in 240:
			await player.get_tree().physics_frame
			grab.tick_reach(1.0 / Engine.physics_ticks_per_second)
			if not grab.is_reaching():
				break
		if grab.is_reaching() or not player.wall_slide.is_ledge_swinging:
			failures.append("La carga desde wall slide no armo el columpio al llegar.")
	else:
		failures.append("El fixture no pudo poner al jugador deslizando.")
	player.wall_slide.release_ledge_swing()
	player.wall_slide.cancel()
	_release(player)

	# --- En el piso: tambien carga ---
	_place_airborne(player, origin)
	player.air_state = Player.AirState.GROUNDED
	grab.start_ledge_reach(ledge)
	if not grab.is_charging():
		failures.append("En el piso la cuerda no cargo.")
	_release(player)

	# --- Tap de empujon: carga con su cuerda mas rapida, y conserva su flote en el aire ---
	_place_airborne(player, origin)
	grab.start_push_reach(ledge.anchor)
	var push_scale := tuning.tap_push_reach_speed_percent * 0.01
	var push_expected := maxf(0.0, PlayerArmGrab._reach_travel_time(DISTANCE,
			tuning.ledge_reach_speed * push_scale, tuning.ledge_reach_acceleration * push_scale)
			- shot_time)
	if not grab.is_charging():
		failures.append("La cuerda del tap de empujon no cargo.")
	elif not is_equal_approx(grab._charge_duration, push_expected):
		failures.append("La carga del tap no usa su cuerda mas rapida (%.3f vs %.3f)."
				% [grab._charge_duration, push_expected])
	if tuning.ledge_reach_air_float_duration > 0.0 and not player.floater.is_floating():
		failures.append("El tap de empujon perdio su flote.")
	grab._clear_reach()
	_release(player)

	wall.queue_free()
	player.arm.tuning = original_tuning
	player.global_transform = original_transform
	player.velocity = Vector3.ZERO
	player.vertical_velocity = 0.0
	player.process_mode = original_mode
	player.disable_mode = original_disable
	if failures.is_empty():
		print("CHECK arm_reach_charge=OK")
	return {"ok": failures.is_empty(), "failures": failures}

static func grab_charge_expected(normal_time: float, shot_time: float) -> float:
	return maxf(0.0, normal_time - shot_time)

func _place_airborne(player: Player, at: Vector3) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.vertical_velocity = 0.0
	player.air_state = Player.AirState.AIRBORNE

func _release(player: Player) -> void:
	player.arm_grab.cancel_ledge_reach()
	if player.arm_grab.is_grabbing():
		player.arm_grab.release()
	player.floater.cancel_float()

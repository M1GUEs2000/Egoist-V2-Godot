extends RefCounted
## Ejecutar por MCP game_eval con el juego completo abierto:
## var g := GDScript.new(); g.source_code = FileAccess.get_file_as_string("res://tools/check_ledge_leash.gd")
## g.reload(); return await g.new().run(get_tree().get_first_node_in_group("player"))
## (compilado del disco: load() devuelve la version vieja si el .gd cambio con el juego abierto)
## La CORREA del Brazo (cuerda floja a un filo a tu altura o mas abajo, ver PlayerArmGrab.start_leash):
## - Caminar fuera del borde: cae floja y recien cuelga tensa y bastante por debajo, sin rebotar.
## - En el piso la cuerda frena en su largo y seguis en el piso.
## - Colgado, pasar por encima del filo afloja, y aterrizar arriba te deja caminando, no colgado.
## - Colgado, tocar un piso de abajo te deja caminando atado, no en el aire.
## Fixture temporal en el mundo real; restaura posicion y procesamiento al terminar.

const DT := 1.0 / 60.0

func run(player: Player) -> Dictionary:
	var failures: Array[String] = []
	var original_transform := player.global_transform
	var original_mode := player.process_mode
	var original_disable := player.disable_mode
	player.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	player.process_mode = Node.PROCESS_MODE_DISABLED
	var tuning: ArmTuning = player.arm.tuning
	var forward := Vector3.FORWARD
	# Plataforma de 40 m de largo cuyo borde (el filo) queda en `edge`, mirando hacia `forward`.
	var edge := Vector3(2000.0, 1000.0, 2000.0)
	var platform := StaticBody3D.new()
	platform.collision_layer = World.LAYER_WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20.0, 10.0, 40.0)
	shape.shape = box
	platform.add_child(shape)
	player.get_tree().root.add_child(platform)
	platform.global_position = edge + Vector3.DOWN * 5.0 - forward * 20.0
	await player.get_tree().physics_frame
	var ledge := LedgeProbe.new()
	ledge.anchor = edge
	ledge.outward = forward
	ledge.tangent = Vector3.UP.cross(forward).normalized()
	ledge.collider = platform

	var walk_off := await _walk_off(player, ledge, edge, forward, tuning)
	failures.append_array(walk_off.failures)
	var ground := await _ground_limit(player, ledge, edge, forward, tuning)
	failures.append_array(ground.failures)
	var land := await _swing_over_and_land(player, ledge, edge, forward, tuning)
	failures.append_array(land.failures)
	var touch := await _hang_touches_floor(player, ledge, edge, forward, tuning)
	failures.append_array(touch.failures)

	_reset(player)
	player.global_transform = original_transform
	player.process_mode = original_mode
	player.disable_mode = original_disable
	platform.queue_free()
	return {"passed": failures.is_empty(), "failures": failures, "walk_off": walk_off.info,
			"ground": ground.info, "land": land.info, "touch": touch.info}

## Parado a 2 m del borde, atado, sale caminando hacia afuera y cae.
func _walk_off(player: Player, ledge: LedgeProbe, edge: Vector3, forward: Vector3,
		tuning: ArmTuning) -> Dictionary:
	var failures: Array[String] = []
	_place(player, edge - forward * 2.0)
	player.arm_grab.start_leash(ledge, tuning.ledge_rope_max_length)
	var switches := 0
	var was_grabbing := false
	var hung_at := -1
	var hang_depth := 0.0
	var max_distance := 0.0
	for frame in range(360):
		if not player.arm_grab.is_grabbing():
			player.bump_velocity = forward * 6.0 if frame < 40 else player.bump_velocity
		player._physics_process(DT)
		var grabbing := player.arm_grab.is_grabbing()
		if grabbing != was_grabbing:
			switches += 1
			if grabbing and hung_at < 0:
				hung_at = frame
				hang_depth = edge.y - player.global_position.y
		was_grabbing = grabbing
		max_distance = maxf(max_distance, player.global_position.distance_to(_pivot(ledge, tuning)))
	if hung_at < 0:
		failures.append("Caminar fuera del borde: la correa nunca colgo.")
	elif hang_depth < tuning.leash_hang_min_drop - 0.01:
		failures.append("Caminar fuera del borde: colgo demasiado cerca del filo (%.2f m)." % hang_depth)
	if switches > 1:
		failures.append("Caminar fuera del borde: la cuerda rebota entre colgar y aflojar (%d cambios)." % switches)
	if max_distance > tuning.ledge_rope_max_length + 0.3:
		failures.append("Caminar fuera del borde: la cuerda se estiro a %.2f m." % max_distance)
	_reset(player)
	return {"failures": failures, "info": {"hung_at": hung_at, "hang_depth": hang_depth,
			"switches": switches, "max_distance": max_distance}}

## Atado al borde, camina tierra adentro mas alla del largo: la cuerda lo frena y sigue en el piso.
func _ground_limit(player: Player, ledge: LedgeProbe, edge: Vector3, forward: Vector3,
		tuning: ArmTuning) -> Dictionary:
	var failures: Array[String] = []
	_place(player, edge - forward * 3.0)
	player.arm_grab.start_leash(ledge, tuning.ledge_rope_max_length)
	var max_flat := 0.0
	var airborne_frames := 0
	for frame in range(180):
		player.bump_velocity = -forward * 8.0
		player._physics_process(DT)
		var flat := Vector3(player.global_position.x - edge.x, 0.0, player.global_position.z - edge.z)
		max_flat = maxf(max_flat, flat.length())
		if player.air_state == Player.AirState.AIRBORNE:
			airborne_frames += 1
	if max_flat > tuning.ledge_rope_max_length + 0.6:
		failures.append("En el piso la cuerda no frena: llego a %.2f m del filo." % max_flat)
	if airborne_frames > 2:
		failures.append("En el piso la cuerda saca al jugador del suelo (%d frames en el aire)." % airborne_frames)
	if player.arm_grab.is_grabbing():
		failures.append("En el piso la cuerda termino colgandolo.")
	_reset(player)
	return {"failures": failures, "info": {"max_flat": max_flat, "airborne_frames": airborne_frames}}

## Colgado bajo el borde, sale disparado hacia arriba y hacia adentro: pasa el filo, se afloja y
## aterriza arriba caminando.
func _swing_over_and_land(player: Player, ledge: LedgeProbe, edge: Vector3, forward: Vector3,
		tuning: ArmTuning) -> Dictionary:
	var failures: Array[String] = []
	# Lejos de la pose de agarre (si no, el agarre lo captura al filo y no hay columpio): 3 m afuera.
	_place(player, _pivot(ledge, tuning) + forward * 3.0 + Vector3.DOWN * 1.0)
	player.air_state = Player.AirState.AIRBORNE
	player.arm_grab.grab_ledge(ledge, false)
	if not player.arm_grab.is_grabbing():
		failures.append("Colgarse: no entro al agarre.")
	player.arm_grab._ledge_velocity = Vector3.UP * 12.0 - forward * 14.0
	var slackened_at := -1
	var regrabs := 0
	var landed_at := -1
	for frame in range(240):
		var before := player.arm_grab.is_grabbing()
		player._physics_process(DT)
		var after := player.arm_grab.is_grabbing()
		if before and not after and slackened_at < 0:
			slackened_at = frame
		elif not before and after:
			regrabs += 1
		if landed_at < 0 and slackened_at >= 0 and player.air_state == Player.AirState.GROUNDED:
			landed_at = frame
	if slackened_at < 0:
		failures.append("Colgado: pasar por encima del filo no aflojo la cuerda.")
	if regrabs > 0:
		failures.append("Colgado: despues de aflojar volvio a colgar %d veces." % regrabs)
	if landed_at < 0:
		failures.append("Colgado: despues de aflojar no aterrizo caminando arriba.")
	if player.air_state != Player.AirState.GROUNDED or player.arm_grab.is_grabbing():
		failures.append("Colgado: no termino parado en el piso.")
	if not player.arm_grab.is_leashed():
		failures.append("Colgado: al aterrizar se perdio la correa.")
	var info := {"slackened_at": slackened_at, "regrabs": regrabs, "landed_at": landed_at,
			"final_y_over_edge": player.global_position.y - edge.y}
	_reset(player)
	return {"failures": failures, "info": info}

## Colgado con cuerda larga sobre un piso de abajo: al tocarlo queda caminando atado, no colgado ni
## en el aire, y no vuelve a colgarse.
func _hang_touches_floor(player: Player, ledge: LedgeProbe, edge: Vector3, forward: Vector3,
		tuning: ArmTuning) -> Dictionary:
	var failures: Array[String] = []
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = World.LAYER_WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20.0, 10.0, 20.0)
	shape.shape = box
	floor_body.add_child(shape)
	player.get_tree().root.add_child(floor_body)
	# Piso 4 m por debajo del filo, del lado de afuera, desde 1 m del muro.
	floor_body.global_position = edge + forward * 11.0 + Vector3.DOWN * 9.0
	await player.get_tree().physics_frame
	_place(player, _pivot(ledge, tuning) + forward * 3.0 + Vector3.DOWN * 3.5)
	player.air_state = Player.AirState.AIRBORNE
	player.arm_grab.grab_ledge(ledge, false)
	var slackened_at := -1
	var regrabs := 0
	for frame in range(180):
		var before := player.arm_grab.is_grabbing()
		player._physics_process(DT)
		var after := player.arm_grab.is_grabbing()
		if before and not after and slackened_at < 0:
			slackened_at = frame
		elif not before and after:
			regrabs += 1
	if slackened_at < 0:
		failures.append("Colgado sobre un piso: tocarlo no lo solto a caminar.")
	if regrabs > 0:
		failures.append("Colgado sobre un piso: despues de tocarlo volvio a colgar %d veces." % regrabs)
	if player.air_state != Player.AirState.GROUNDED:
		failures.append("Colgado sobre un piso: termino en el aire en vez de parado.")
	if not player.arm_grab.is_leashed():
		failures.append("Colgado sobre un piso: al tocarlo se perdio la correa.")
	var info := {"slackened_at": slackened_at, "regrabs": regrabs,
			"final_y_over_edge": player.global_position.y - edge.y}
	_reset(player)
	floor_body.queue_free()
	return {"failures": failures, "info": info}

func _place(player: Player, at: Vector3) -> void:
	_reset(player)
	player.global_position = at + Vector3.UP * 0.05
	player.velocity = Vector3.DOWN
	player.move_and_slide()  # refresca el contacto de suelo despues del teleport
	player.air_state = Player.AirState.GROUNDED if player.is_on_floor() else Player.AirState.AIRBORNE

func _reset(player: Player) -> void:
	player.arm_grab.release()
	player.set_momentum(Vector3.ZERO)
	player.vertical_velocity = 0.0
	player.velocity = Vector3.ZERO

func _pivot(ledge: LedgeProbe, tuning: ArmTuning) -> Vector3:
	return ledge.anchor + ledge.outward * tuning.ledge_hang_wall_clearance

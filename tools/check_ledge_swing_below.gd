extends RefCounted
## Ejecutar por MCP game_eval con el juego completo abierto:
## return await load("res://tools/check_ledge_swing_below.gd").new().run(get_tree().get_first_node_in_group("player"))
## Columpio desde el wall slide con el filo POR DEBAJO: es el espejo del de siempre. Tiene que pasar
## por encima del punto, bajar del otro lado y soltarse sin colgarse del filo.
## Fixture temporal en el mundo real; restaura posicion y procesamiento al terminar.

func run(player: Player) -> Dictionary:
	var failures: Array[String] = []
	var original_transform := player.global_transform
	var original_mode := player.process_mode
	var original_disable := player.disable_mode
	player.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	player.process_mode = Node.PROCESS_MODE_DISABLED
	var tuning: ArmTuning = player.arm.tuning
	var forward := player.locomotion.camera_relative(Vector2.UP * -1.0).normalized()
	var outward := -forward
	var tangent := Vector3.UP.cross(outward).normalized()
	var face := Vector3(2000.0, 1000.0, 2000.0)
	var wall := StaticBody3D.new()
	wall.collision_layer = World.LAYER_WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 60.0, 2.0)
	shape.shape = box
	wall.add_child(shape)
	player.get_tree().root.add_child(wall)
	wall.global_position = face + forward
	wall.look_at(wall.global_position + forward)
	await player.get_tree().physics_frame
	# El filo esta 3 m al costado y 2 m por debajo de los pies, sobre la cara del muro.
	var ledge := LedgeProbe.new()
	ledge.anchor = face + tangent * 3.0 + Vector3.DOWN * 2.0
	ledge.outward = outward
	ledge.tangent = tangent
	ledge.collider = wall
	var start := face + outward * tuning.ledge_hang_wall_clearance
	player.global_position = start
	player.velocity = Vector3.ZERO
	player.move_and_slide() # Refresca contacto de suelo: si no, el piso de antes del teleport cancela el slide.
	player.air_state = Player.AirState.AIRBORNE
	player.wall_slide.state = PlayerWallSlide.State.SLIDE
	player.wall_slide.wall_normal = outward
	player.wall_slide._begin_slide(tangent * 12.0)
	Input.action_press("arm_attack")  # la cuerda se sostiene con L1: soltarlo corta el columpio
	player.arm.connect_ledge(ledge)
	if not player.wall_slide.is_ledge_swinging:
		failures.append("El filo de abajo no arranco el columpio.")
	var peak := start.y
	var crossed_above := false
	var released_at := -1
	var ended_below := false
	for frame in range(240):
		player._physics_process(1.0 / 60.0)
		var p := player.global_position
		peak = maxf(peak, p.y)
		var along := (p - ledge.anchor).dot(tangent)
		if absf(along) < 0.2 and p.y > ledge.anchor.y:
			crossed_above = true
		if player.arm_grab.is_grabbing():
			failures.append("El espejo termino colgado del filo de abajo.")
			break
		if not player.wall_slide.is_ledge_swinging:
			released_at = frame
			ended_below = p.y < ledge.anchor.y + 0.5
			break
	if peak < start.y + 0.3:
		failures.append("El espejo no sube: no pasa por encima del punto.")
	if not crossed_above:
		failures.append("El espejo no cruza la vertical del filo por encima.")
	if released_at < 0:
		failures.append("El espejo no se suelta nunca.")
	elif not ended_below:
		failures.append("El espejo se solto antes de bajar del otro lado.")
	Input.action_release("arm_attack")
	player.wall_slide.cancel()
	player.arm_grab.release()
	player.set_momentum(Vector3.ZERO)
	player.vertical_velocity = 0.0
	player.velocity = Vector3.ZERO
	player.global_transform = original_transform
	player.process_mode = original_mode
	player.disable_mode = original_disable
	wall.queue_free()
	return {"passed": failures.is_empty(), "failures": failures, "peak_rise": peak - start.y,
			"released_at": released_at}

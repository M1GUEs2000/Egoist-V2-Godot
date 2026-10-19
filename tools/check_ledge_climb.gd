extends RefCounted
## Ejecutar por MCP game_eval con el juego completo abierto:
## return await load("res://tools/check_ledge_climb.gd").new().run(get_tree().get_first_node_in_group("player"))
## Fixture temporal en el mundo real; restaura posicion, tuning y procesamiento al terminar.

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
	tuning.ledge_pull_impulse = 0.0
	var forward := player.locomotion.camera_relative(Vector2.UP * -1.0).normalized()
	var outward := -forward
	var anchor := Vector3(1000.0, 1000.0, 1000.0)
	var wall := StaticBody3D.new()
	wall.collision_layer = World.LAYER_WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, 20.0, 2.0)
	shape.shape = box
	wall.add_child(shape)
	player.get_tree().root.add_child(wall)
	wall.global_position = anchor + forward + Vector3.DOWN * 10.0
	wall.look_at(wall.global_position + forward)
	await player.get_tree().physics_frame
	var ledge := LedgeProbe.new()
	ledge.anchor = anchor
	ledge.outward = outward
	ledge.tangent = Vector3.UP.cross(outward).normalized()
	ledge.collider = wall
	var start := anchor + outward * tuning.ledge_hang_wall_clearance + Vector3.DOWN * 4.0
	player.global_position = start
	player.velocity = Vector3.ZERO
	player.move_and_slide() # Refresca contacto de suelo despues de mover el fixture al aire.
	player.air_state = Player.AirState.AIRBORNE
	player.wall_slide.state = PlayerWallSlide.State.SLIDE
	player.wall_slide.wall_normal = outward
	player.wall_slide._begin_slide(ledge.tangent * 12.0)
	player.arm.connect_ledge(ledge)
	if player.arm_grab.is_on_ledge() or not player.wall_slide.is_ledge_swinging:
		failures.append("El wall slide perdio su columpio al conectar.")
	var swing_motion := player.wall_slide.apply_slide_velocity(Vector3.ZERO, Vector3.ZERO, 1.0 / 60.0)
	if swing_motion.slide(outward).length() < 0.1 or not player.wall_slide.is_ledge_swinging:
		failures.append("El columpio de wall slide no avanza sobre el muro.")
	player.wall_slide.try_wall_jump(Vector3.ZERO)
	if not player.wall_slide.is_ledge_swinging:
		failures.append("Saltar del columpio de wall slide solto la cuerda.")
	player.wall_slide.cancel()
	player.global_position = ledge.hang_position(tuning) + Vector3.DOWN * 0.49
	player.wall_slide.state = PlayerWallSlide.State.SLIDE
	player.wall_slide.wall_normal = outward
	player.wall_slide._begin_slide(ledge.tangent * 12.0)
	player.arm.connect_ledge(ledge)
	player._physics_process(1.0 / 60.0)
	if not player.arm_grab.is_holding_ledge() or player.wall_slide.is_sliding:
		failures.append("El arco no entrega el agarre a menos de 0.5 m.")
	_reset(player, ledge, start)
	for frame in range(120):
		player.arm_grab.tick(1.0 / 60.0)
	if not player.arm_grab.is_on_ledge() or player.global_position.distance_to(start) > 0.1:
		failures.append("El impulso cero no conserva el cuelgue debajo del borde.")
	Input.action_press("move_down")
	for frame in range(40):
		player.arm_grab.tick(1.0 / 60.0)
	Input.action_release("move_down")
	if player.global_position.y >= start.y - 0.5 or not player.arm_grab.is_on_ledge():
		failures.append("Atras debe bajar sin soltar.")
	var low := player.global_position.y
	Input.action_press("move_up")
	for frame in range(40):
		player.arm_grab.tick(1.0 / 60.0)
	Input.action_release("move_up")
	if player.global_position.y <= low + 0.5:
		failures.append("Adelante debe recoger cuerda.")
	_reset(player, ledge, start)
	Input.action_press("dodge")
	Input.action_press("move_right")
	var max_height := start.y
	for frame in range(240):
		player.arm_grab.tick(1.0 / 60.0)
		max_height = maxf(max_height, player.global_position.y)
	Input.action_release("move_right")
	Input.action_release("dodge")
	if max_height > anchor.y + 0.01:
		failures.append("El pendulo supero el ancla.")
	if absf((player.global_position - start).dot(ledge.tangent)) < 0.1:
		failures.append("B y lateral contra muro no producen pendulo.")
	player._on_dodge()
	if not player.arm_grab.is_on_ledge() or player.dash.is_dashing:
		failures.append("B activo dash o solto el borde.")
	_reset(player, ledge, start)
	player.arm_grab.try_jump_from_grab()
	if not player.arm_grab.is_on_ledge() or player.arm_grab._ledge_velocity.slide(Vector3.UP).normalized().dot(outward) < 0.99:
		failures.append("El salto en contacto no sale perpendicular.")
	var full_speed := player.arm_grab._ledge_velocity.length()
	var jump_start := player.global_position
	for frame in range(5):
		player.arm_grab.tick(1.0 / 60.0)
	if not player.arm_grab.is_on_ledge() or (player.global_position - jump_start).dot(outward) <= 0.05:
		failures.append("El salto no se aleja sujeto a la cuerda.")
	tuning.ledge_wall_jump_power_percent *= 0.5
	_reset(player, ledge, start)
	player.arm_grab.try_jump_from_grab()
	if not is_equal_approx(player.arm_grab._ledge_velocity.length(), full_speed * 0.5):
		failures.append("El tuning no escala el impulso de salida.")
	# El BOMBEO con B pide muro. Se apaga el balanceo libre para medir solo eso.
	var sway := tuning.ledge_rope_sway_acceleration
	tuning.ledge_rope_sway_acceleration = 0.0
	_reset(player, ledge, start + outward * 3.0)
	Input.action_press("dodge")
	Input.action_press("move_right")
	for frame in range(30):
		player.arm_grab.tick(1.0 / 60.0)
	Input.action_release("move_right")
	Input.action_release("dodge")
	if absf((player.global_position - start).dot(ledge.tangent)) > 0.05:
		failures.append("El stick bombea lateralmente sin contacto de muro.")
	tuning.ledge_rope_sway_acceleration = sway
	# Colgado de la cuerda, el stick SOLO mece: sin boton y sin muro.
	_reset(player, ledge, start + outward * 3.0)
	Input.action_press("move_right")
	for frame in range(30):
		player.arm_grab.tick(1.0 / 60.0)
	Input.action_release("move_right")
	if absf((player.global_position - start).dot(ledge.tangent)) <= 0.05:
		failures.append("El stick lateral no mece el cuelgue.")
	_reset(player, ledge, start + outward * 3.0)
	player.arm_grab.try_jump_from_grab()
	if player.bump_velocity.length() > 0.01:
		failures.append("Sin contacto se aplico impulso de muro.")
	_reset(player, ledge, start)
	if not player.arm_grab.release_on_input_release() or player.arm_grab.is_grabbing():
		failures.append("Soltar L1 no libera el agarre.")
	_reset(player, ledge, start)
	Input.action_press("move_up")
	for frame in range(180):
		player.arm_grab.tick(1.0 / 60.0)
	Input.action_release("move_up")
	if not player.arm_grab.is_holding_ledge():
		failures.append("Trepar no termina agarrado al filo.")
	var held := player.global_position
	Input.action_press("move_right")
	for frame in range(15):
		player.arm_grab.tick(1.0 / 60.0)
	Input.action_release("move_right")
	if not player.arm_grab.is_holding_ledge() or absf((player.global_position - held).dot(ledge.tangent)) < 0.2:
		failures.append("El shimmy no recorre el borde.")
	player.arm_grab.tick(1.0 / 60.0)
	# Agarrado al filo el stick NO sube ni baja: pedir adelante no monta nada.
	Input.action_press("move_up")
	for frame in range(60):
		player.arm_grab.tick(1.0 / 60.0)
	Input.action_release("move_up")
	if not player.arm_grab.is_holding_ledge():
		failures.append("El stick hacia la pared mueve al jugador estando agarrado al filo.")
	# Subir es el boton de SALTAR.
	player.arm_grab.try_jump_from_grab()
	for frame in range(60):
		player.arm_grab.tick(1.0 / 60.0)
	if player.arm_grab.is_grabbing() or player.global_position.y < anchor.y:
		failures.append("Saltar agarrado al filo no termina sobre la plataforma.")
	# Stick a un costado o hacia atras: saltar suelta el filo y rebota contra la pared hacia alla.
	for action: String in ["move_right", "move_left", "move_down"]:
		_reset(player, ledge, ledge.hang_position(tuning) + Vector3.DOWN * 0.49)
		player.arm_grab.tick(1.0 / 60.0)
		Input.action_press(action)
		var aim := player.locomotion.camera_relative(player.locomotion.read_move_input())
		player.arm_grab.try_jump_from_grab()
		Input.action_release(action)
		var launch := Vector3(player.bump_velocity.x, 0.0, player.bump_velocity.z)
		if player.arm_grab.is_grabbing() or launch.length() < 0.5 \
				or launch.normalized().dot(Vector3(aim.x, 0.0, aim.z).normalized()) < 0.9 \
				or player.vertical_velocity <= 0.0:
			failures.append("Saltar agarrado al filo con %s no rebota hacia esa direccion." % action)
		player.set_momentum(Vector3.ZERO)
		player.vertical_velocity = 0.0
	# Un impulso fuerte no atraviesa la pared y debe completar el borde cercano.
	tuning.ledge_pull_impulse = 30.0
	_reset(player, ledge, start)
	for frame in range(120):
		player.arm_grab.tick(1.0 / 60.0)
	if not player.arm_grab.is_holding_ledge():
		failures.append("Un impulso suficiente no termina agarrado al filo.")
	tuning.ledge_pull_impulse = 0.0
	# El umbral se mide hasta la pose de manos, sin necesidad de tocar exactamente el punto.
	_reset(player, ledge, ledge.hang_position(tuning) + Vector3.DOWN * 0.51)
	player.arm_grab.tick(1.0 / 60.0)
	if player.arm_grab.is_holding_ledge():
		failures.append("Se captura fuera del umbral de 0.5 m.")
	_reset(player, ledge, ledge.hang_position(tuning) + Vector3.DOWN * 0.49)
	player.arm_grab.tick(1.0 / 60.0)
	if not player.arm_grab.is_holding_ledge():
		failures.append("No se captura dentro del umbral de 0.5 m.")
	if player.arm_grab.release_on_input_release() or not player.arm_grab.is_holding_ledge():
		failures.append("Soltar L1 despues de capturar el filo pierde el agarre.")
	# Bajar es el boton de DASH: vuelve a la cuerda sin soltar el agarre.
	Input.action_press("dodge")
	player.arm_grab.tick(1.0 / 60.0)
	Input.action_release("dodge")
	if not player.arm_grab.is_on_ledge() or player.arm_grab.is_holding_ledge():
		failures.append("El dash agarrado al filo no devuelve a la cuerda.")
	# El jalon desde arriba conserva su contrato: no entra en estado de trepada.
	_reset(player, ledge, anchor + outward * 2.0 + Vector3.UP * 2.0)
	if player.arm_grab.is_grabbing() or player.vertical_velocity <= 0.0:
		failures.append("El jalon desde arriba dejo de ser balistico.")
	# Techo sobre la cornisa: la capsula debe frenar la trepada.
	var ceiling := StaticBody3D.new()
	ceiling.collision_layer = World.LAYER_WORLD
	var ceiling_shape := CollisionShape3D.new()
	var ceiling_box := BoxShape3D.new()
	ceiling_box.size = Vector3(12.0, 0.5, 12.0)
	ceiling_shape.shape = ceiling_box
	ceiling.add_child(ceiling_shape)
	player.get_tree().root.add_child(ceiling)
	ceiling.global_position = anchor + Vector3.UP * 1.5
	await player.get_tree().physics_frame
	tuning.ledge_pull_impulse = 0.0
	_reset(player, ledge, start)
	Input.action_press("move_up")
	for frame in range(180):
		player.arm_grab.tick(1.0 / 60.0)
	Input.action_release("move_up")
	player.arm_grab.tick(1.0 / 60.0)
	Input.action_press("move_up")
	for frame in range(60):
		player.arm_grab.tick(1.0 / 60.0)
	Input.action_release("move_up")
	if not player.arm_grab.is_on_ledge() or player.global_position.y >= anchor.y:
		failures.append("La trepada atraveso el techo.")
	# Sin lugar arriba, saltar agarrado al filo INTENTA: se levanta un poco y vuelve al cuelgue.
	_reset(player, ledge, ledge.hang_position(tuning) + Vector3.DOWN * 0.49)
	player.arm_grab.tick(1.0 / 60.0)
	if not player.arm_grab.is_holding_ledge():
		failures.append("Con techo no se captura el filo para probar el intento.")
	var hold_position := player.global_position
	player.arm_grab.try_jump_from_grab()
	var peak := hold_position.y
	for frame in range(ceili(tuning.ledge_climb_blocked_duration * 60.0) + 2):
		player.arm_grab.tick(1.0 / 60.0)
		peak = maxf(peak, player.global_position.y)
	if peak < hold_position.y + tuning.ledge_climb_blocked_rise * 0.5:
		failures.append("El intento de subir sin lugar no se levanta.")
	if not player.arm_grab.is_holding_ledge() \
			or player.global_position.distance_to(hold_position) > 0.05:
		failures.append("El intento de subir sin lugar no vuelve al cuelgue.")
	ceiling.queue_free()
	player.arm_grab.release()
	player.cancel_jump_arc()
	player.set_momentum(Vector3.ZERO)
	player.vertical_velocity = 0.0
	player.velocity = Vector3.ZERO
	player.arm.tuning = original_tuning
	player.global_transform = original_transform
	player.process_mode = original_mode
	player.disable_mode = original_disable
	wall.queue_free()
	return {"passed": failures.is_empty(), "failures": failures}

func _reset(player: Player, ledge: LedgeProbe, position: Vector3) -> void:
	player.arm_grab.release()
	player.global_position = position
	player.velocity = Vector3.ZERO
	player.arm_grab.grab_ledge(ledge)

class_name DebugFreeCamera extends Node
## F6: vuelo en primera persona con teclado y ratón mientras el mando controla al jugador.

const MOVE_SPEED := 12.0
const SPRINT_MULTIPLIER := 3.0
const LOOK_SENSITIVITY := 0.0025
const PITCH_LIMIT := deg_to_rad(89.0)
const GAMEPLAY_ACTIONS: Array[StringName] = [
	&"move_left", &"move_right", &"move_up", &"move_down",
	&"camera_left", &"camera_right", &"camera_up", &"camera_down",
	&"jump", &"dodge", &"wall_slide", &"lock_on", &"attack_x", &"attack_y",
	&"arm_attack", &"meter_button",
]

var _camera: Camera3D
var _previous_camera: Camera3D
var _pixel_output: PixelArtViewport
var _player: Player
var _previous_mouse_mode: Input.MouseMode
var _menu_open := false
var _terrain_states: Dictionary[Terrain3D, Dictionary] = {}
var _desktop_bindings: Dictionary[StringName, Array] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	GameManager.state_changed.connect(_on_game_state_changed)


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.keycode == KEY_F6:
			if _camera == null:
				_enable()
			else:
				_disable()
			get_viewport().set_input_as_handled()
			return
		if _camera != null and (key.keycode == KEY_F9 or key.keycode == KEY_F10):
			_disable()
			return
	if _camera == null:
		return
	if event is InputEventKey and event.is_action_pressed("pause"):
		_disable()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and not _menu_open 			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		_camera.rotation.y -= motion.screen_relative.x * LOOK_SENSITIVITY
		_camera.rotation.x = clampf(_camera.rotation.x - motion.screen_relative.y * LOOK_SENSITIVITY,
				-PITCH_LIMIT, PITCH_LIMIT)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _menu_open or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED 			or not get_window().has_focus():
		return
	var right := float(Input.is_physical_key_pressed(KEY_D)) 			- float(Input.is_physical_key_pressed(KEY_A))
	var forward := float(Input.is_physical_key_pressed(KEY_W)) 			- float(Input.is_physical_key_pressed(KEY_S))
	var up := float(Input.is_physical_key_pressed(KEY_SPACE)) 			- float(Input.is_physical_key_pressed(KEY_SHIFT))
	var horizontal := Basis(Vector3.UP, _camera.rotation.y) * Vector3(right, 0.0, -forward)
	var direction := (horizontal + Vector3.UP * up).limit_length()
	var speed := MOVE_SPEED * (SPRINT_MULTIPLIER if Input.is_physical_key_pressed(KEY_CTRL) else 1.0)
	_camera.global_position += direction * speed * delta / maxf(Engine.time_scale, 0.01)


func set_menu_open(open: bool) -> void:
	_menu_open = open
	if _camera != null:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED


func _enable() -> void:
	if get_tree().paused or GameManager.state != GameManager.State.PLAYING:
		return
	var scene := get_tree().current_scene
	if scene == null:
		return
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		return
	var output := get_tree().get_first_node_in_group("camera_output") as PixelArtViewport
	var source := get_viewport().get_camera_3d()
	if output != null:
		source = output.get_node_or_null(output.source_camera_path) as Camera3D
	if source == null:
		return

	_previous_camera = source
	_pixel_output = output
	_player = player
	_previous_mouse_mode = Input.mouse_mode
	_camera = Camera3D.new()
	add_child(_camera)
	_camera.global_transform = source.global_transform.orthonormalized()
	_camera.fov = source.fov
	_camera.far = source.far
	_camera.cull_mask = source.cull_mask
	_camera.environment = source.environment
	_camera.attributes = source.attributes

	if output != null:
		output.set_source_camera(_camera)
	else:
		_camera.make_current()
	for node: Node in scene.find_children("*", "Terrain3D", true, false):
		var terrain := node as Terrain3D
		var collision_mode := terrain.collision_mode
		_terrain_states[terrain] = {"camera": terrain.get_camera(), "collision_mode": collision_mode}
		# Terrain3D 1.0.2 centra la colisión dinámica en la cámara, que ahora puede alejarse del jugador.
		if collision_mode == Terrain3DCollision.DYNAMIC_GAME \
				or collision_mode == Terrain3DCollision.DYNAMIC_EDITOR:
			terrain.collision_mode = Terrain3DCollision.FULL_GAME
		terrain.set_camera(_camera)
	_reserve_desktop_input()
	player.tree_exiting.connect(_disable, CONNECT_ONE_SHOT)
	set_menu_open(_menu_open)
	set_process(true)


func _disable() -> void:
	if _camera == null:
		return
	set_process(false)
	if is_instance_valid(_pixel_output):
		if is_instance_valid(_previous_camera):
			_pixel_output.set_source_camera(_previous_camera)
	elif is_instance_valid(_previous_camera):
		_previous_camera.make_current()
	if is_instance_valid(_player) and _player.tree_exiting.is_connected(_disable):
		_player.tree_exiting.disconnect(_disable)
	for terrain: Terrain3D in _terrain_states:
		if is_instance_valid(terrain):
			var previous: Camera3D = _terrain_states[terrain]["camera"]
			if is_instance_valid(previous):
				terrain.set_camera(previous)
			elif is_instance_valid(_previous_camera):
				terrain.set_camera(_previous_camera)
			terrain.collision_mode = _terrain_states[terrain]["collision_mode"]
	_terrain_states.clear()
	for action: StringName in _desktop_bindings:
		for binding: InputEvent in _desktop_bindings[action]:
			InputMap.action_add_event(action, binding)
	_desktop_bindings.clear()
	_camera.queue_free()
	_camera = null
	_player = null
	_previous_camera = null
	_pixel_output = null
	Input.mouse_mode = _previous_mouse_mode


func _reserve_desktop_input() -> void:
	for action: StringName in GAMEPLAY_ACTIONS:
		var bindings: Array[InputEvent] = []
		for binding: InputEvent in InputMap.action_get_events(action):
			if binding is InputEventKey or binding is InputEventMouseButton:
				bindings.append(binding)
				InputMap.action_erase_event(action, binding)
		if not bindings.is_empty():
			_desktop_bindings[action] = bindings


func _on_game_state_changed(state: int) -> void:
	if state != GameManager.State.PLAYING:
		_disable()

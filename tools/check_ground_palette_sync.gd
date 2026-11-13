extends SceneTree
## Contrato: editar uniforms directamente, sin setters de ControlsV2, sincroniza el suelo.
## --path . --script res://tools/check_ground_palette_sync.gd

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var fixture: Node3D = Node3D.new()
	root.add_child(fixture)
	var camera: Camera3D = Camera3D.new()
	fixture.add_child(camera)
	camera.position = Vector3(0.0, 10.0, 20.0)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	var player: Node3D = Node3D.new()
	player.add_to_group("player")
	fixture.add_child(player)
	var terrain: Terrain3D = Terrain3D.new()
	terrain.name = "Terrain"
	terrain.data_directory = "res://world/nivel_6_terrain"
	# Reusar configuracion valida del nivel sin instanciar sus nodos de gameplay.
	var scene: PackedScene = load("res://world/nivel_6.tscn") as PackedScene
	var state: SceneState = scene.get_state()
	for node_index: int in range(state.get_node_count()):
		if state.get_node_name(node_index) != &"Terrain3D":
			continue
		for property_index: int in range(state.get_node_property_count(node_index)):
			var key: StringName = state.get_node_property_name(node_index, property_index)
			if key == &"material":
				terrain.material = (state.get_node_property_value(node_index, property_index) as Terrain3DMaterial).duplicate() as Terrain3DMaterial
			elif key == &"assets":
				terrain.assets = state.get_node_property_value(node_index, property_index) as Terrain3DAssets
	fixture.add_child(terrain)
	var grass: TerrainGrass = TerrainGrass.new()
	grass.terrain_path = ^"../Terrain"
	# Sin tuning de distribucion: no genera sectores. El contrato de sincronizacion
	# no debe depender de reconstruir ni sembrar el campo.
	grass.blade_material = load("res://visual/terrain_grass/terrain_grass_material.tres").duplicate() as ShaderMaterial
	fixture.add_child(grass)
	await create_timer(0.2).timeout
	var changes: Dictionary[StringName, Variant] = {
		&"shade_amount": 0.0,
		&"shade_floor": 0.42,
		&"shade_scale": 0.011,
		&"shade_steps": 6.0,
		&"albedo2_threshold": 0.39,
	}
	var passed: bool = true
	for uniform_name: StringName in changes:
		grass.blade_material.set_shader_parameter(uniform_name, changes[uniform_name])
		await create_timer(0.15).timeout
		var actual: Variant = terrain.material.get_shader_param(uniform_name)
		var matches: bool = actual != null and is_equal_approx(float(actual), float(changes[uniform_name]))
		passed = passed and matches
		print("GROUND SYNC ", uniform_name, ": ", "PASS" if matches else "FAIL", " value=", actual)
	passed = passed and grass.get_child_count() == 0
	terrain.material.set_shader_param(&"shade_steps", 3.0)
	await create_timer(0.15).timeout
	passed = passed and is_equal_approx(float(terrain.material.get_shader_param(&"shade_steps")), 6.0)
	print("GROUND SYNC: ", "PASS" if passed else "FAIL", " | direct material edits; no sector rebuild")
	fixture.queue_free()
	await process_frame
	quit(0 if passed else 1)

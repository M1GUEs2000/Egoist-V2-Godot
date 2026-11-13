extends SceneTree
## Contratos GPU/CPU: buffers compartidos, LOD real, mascara de colisiones y reciclaje.
## --headless --path . --script res://tools/check_procedural_grass.gd
## Con -- --capture guarda una imagen de la fixture si se usa un renderer real.

var _failed: bool = false

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		push_error("GRASS CHECK: " + message)

func _run() -> void:
	var fixture: Node3D = Node3D.new()
	root.add_child(fixture)
	var environment: WorldEnvironment = WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.16, 0.20, 0.24)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = 0.7
	fixture.add_child(environment)
	var camera: Camera3D = Camera3D.new()
	fixture.add_child(camera)
	camera.position = Vector3(0.0, 5.0, 12.0)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	fixture.add_child(sun)
	sun.rotation_degrees = Vector3(-45.0, 20.0, 0.0)
	var player: Node3D = Node3D.new()
	player.add_to_group("player")
	fixture.add_child(player)
	# Una caja real prueba que el atlas evita obstaculos, no solo que carga el shader.
	var wall: StaticBody3D = StaticBody3D.new()
	var shape_node: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(2.0, 3.0, 2.0)
	shape_node.shape = box
	wall.position = Vector3(0.0, 1.5, 0.0)
	wall.add_child(shape_node)
	fixture.add_child(wall)
	await physics_frame
	await physics_frame
	var grass: ProceduralGrass = ProceduralGrass.new()
	grass.procedural_tuning = load("res://data/procedural_grass_tuning.tres").duplicate() as ProceduralGrassTuning
	grass.blade_material = load("res://world/stylized_3/procedural_grass_material.tres").duplicate() as ShaderMaterial
	grass.count = 9000
	grass.area = 24.0
	grass.clump_threshold = 0.0
	grass.clump_softness = 0.0
	grass.clump_height_gain = 0.0
	grass.avoid_collisions = true
	grass.view_distance = 70.0
	grass.follow_player = true
	grass.blade_size = Vector2(0.9, 0.9)
	fixture.add_child(grass)
	await process_frame
	await process_frame
	_check(grass.get_child_count() == 9, "24 m deben usar 9 sectores")
	var lods: Array[MultiMesh] = grass.get("_lod_meshes")
	_check(lods.size() == 3, "faltan buffers LOD")
	if lods.size() == 3:
		_check(lods[0].instance_count == 1000 and lods[1].instance_count == 500 and lods[2].instance_count == 250, "LOD no reduce las instancias enviadas")
		for index: int in range(3):
			var arrays: Array = lods[index].mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			_check(vertices.size() == (grass.procedural_tuning.lod_segments[index] + 1) * 2, "LOD no reduce vertices")
	var original_holders: Array[int] = []
	for holder: Node in grass.get_children():
		original_holders.append(holder.get_instance_id())
	var center: Node3D = grass.get_node("Sector_0_0") as Node3D
	var slot: int = int(center.get_meta(&"mask_slot"))
	var atlas: Image = grass.get("_atlas_image")
	var resolution: int = grass.procedural_tuning.mask_resolution
	var texel: Vector2i = Vector2i((slot % 3) * resolution + resolution / 2, (slot / 3) * resolution + resolution / 2)
	_check(atlas.get_pixelv(texel).r == 0.0, "la caja no recorta la mascara")
	_check(atlas.get_pixel((slot % 3) * resolution, (slot / 3) * resolution).r > 0.9, "la mascara borra campo abierto")
	var snapshot: PackedByteArray = atlas.get_data()
	grass._fill_sector(center, Vector2i.ZERO)
	_check(snapshot == atlas.get_data(), "la misma celda no conserva la mascara")
	for distance_to_camera: float in [12.0, 45.0, 75.0]:
		camera.position = Vector3(0.0, 0.0, distance_to_camera)
		grass._update_lods()
		var expected: int = 0 if distance_to_camera < 28.0 else (1 if distance_to_camera < 48.0 else 2)
		_check((center.get_child(0) as MultiMeshInstance3D).multimesh == lods[expected], "la distancia no selecciona el LOD esperado")
	player.position.x = 16.0
	for frame: int in range(8):
		await process_frame
	for holder: Node in grass.get_children():
		_check(holder.get_instance_id() in original_holders, "el streaming crea sectores nuevos")
	_check(grass.get_child_count() == 9, "el streaming cambia el presupuesto de sectores")
	# Pixel art desactiva la camara raiz: debe usarse la camara de la salida real.
	var output: SubViewport = SubViewport.new()
	output.size = Vector2i(64, 64)
	output.add_to_group("camera_output")
	fixture.add_child(output)
	var output_camera: Camera3D = Camera3D.new()
	output.add_child(output_camera)
	output_camera.position = center.global_position + Vector3(0.0, 0.0, 75.0)
	output_camera.current = true
	camera.current = false
	grass._update_lods()
	_check((center.get_child(0) as MultiMeshInstance3D).multimesh == lods[2], "LOD ignora la camara del viewport pixel art")
	output.queue_free()
	camera.current = true
	var saved_tuning: ProceduralGrassTuning = grass.procedural_tuning
	saved_tuning.width_ratio = 0.2
	await process_frame
	await process_frame
	_check(is_equal_approx((grass.blade_material.get_shader_parameter(&"blade_dimensions") as Vector2).x, 0.18), "tuning en vivo no llega al shader")
	# Carga el contrato de la escena objetivo sin arrancar una escena de gameplay suelta.
	var scene: PackedScene = load("res://world/stylized/stylized_scene_3.tscn") as PackedScene
	_check(scene != null, "stylized_scene_3 no carga")
	if "--capture" in OS.get_cmdline_user_args():
		grass.area = 120.0
		grass.count = 119520
		grass.random_seed = 20260915
		grass.clump_threshold = 0.33
		grass.clump_softness = 0.05
		grass.clump_patch_size = 21.0
		grass.clump_height_gain = 0.59
		grass.procedural_tuning.width_ratio = 1.0
		player.position = Vector3(2.0, 0.0, 0.0)
		camera.position = Vector3(0.0, 5.0, 12.0)
		camera.look_at(Vector3.ZERO)
		for frame: int in range(15):
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("TEMP").path_join("egoist-procedural-grass.png"))
		print("GRASS FULL FIELD: sectors=", grass.get_child_count(), " shared_buffers=", (grass.get("_lod_meshes") as Array).size())
	print("GRASS CHECK: ", "FAIL" if _failed else "PASS", " | buffers 1000/500/250, segments 2/1/1, collision mask, stable recycling, live tuning")
	fixture.queue_free()
	await process_frame
	quit(1 if _failed else 0)

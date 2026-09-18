extends SceneTree
## Contratos silenciosos: dimensiones, determinismo, raices en pendiente/borde y paleta sin rebuild.

var _failures: int = 0


func _init() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _run() -> void:
	var p: AnimePlantTuning = AnimePlantTuning.new()
	p.density = 30
	p.crown_count = 3
	p.height = 3.0
	p.width = 2.0
	for shape: int in 5:
		p.form = shape
		p.leaf_shape = shape % 3
		var first: Dictionary = AnimePlantBuilder.build(p)
		var second: Dictionary = AnimePlantBuilder.build(p)
		var leaves: ArrayMesh = first["leaves"]
		var trunk: ArrayMesh = first["trunk"]
		var bounds: AABB = leaves.get_aabb().merge(trunk.get_aabb())
		_check(absf(bounds.size.y - p.height) < 0.001, "Altura incorrecta en forma %d" % shape)
		_check(absf(bounds.size.x - p.width) < 0.001, "Ancho incorrecto en forma %d" % shape)
		_check(leaves.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == (second["leaves"] as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX], "Semilla no determinista")
	var stage: Node3D = Node3D.new()
	root.add_child(stage)
	current_scene = stage
	var ground: MeshInstance3D = MeshInstance3D.new()
	ground.name = "Ground"
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(4, 4)
	ground.mesh = plane
	ground.rotation.z = 0.28
	stage.add_child(ground)
	var plant: AnimePlant = AnimePlant.new()
	plant.name = "Plant"
	plant.tuning = p
	plant.ground_path = NodePath("../Ground")
	plant.position.y = 2.0
	stage.add_child(plant)
	await physics_frame
	plant.fit_ground()
	_check(absf(plant.global_position.y + p.ground_sink) < 0.001, "Base no encaja en el plano")
	_check(not plant.root_surface_points.is_empty(), "Raices ausentes sobre suelo valido")
	for point: Vector3 in plant.root_surface_points:
		_check(absf(point.y - tan(0.28) * point.x) < 0.002, "Muestra fuera de la pendiente")
	var mesh_before: ArrayMesh = plant.leaves_mesh
	p.leaf_top = Color.RED
	_check(plant.leaves_mesh == mesh_before, "Cambiar color reconstruye geometria")
	var leaf_node: MeshInstance3D = plant.get_node("Hojas") as MeshInstance3D
	_check((leaf_node.material_override as ShaderMaterial).get_shader_parameter("top_color") == Color.RED, "Color no actualizado")
	plant.position = Vector3(1.7, 1, 0)
	await physics_frame
	plant.fit_ground()
	for point: Vector3 in plant.root_surface_points:
		_check(absf(ground.to_local(point).x) <= 2.001, "Raiz cruza borde sin suelo")
	plant.position = Vector3(8, 1, 0)
	await physics_frame
	plant.fit_ground()
	_check((plant.get_node("Raices") as MeshInstance3D).mesh == null, "Raices flotando sin suelo")
	_check(plant.ground_status.begins_with("Sin suelo"), "Falta aviso cuando no hay suelo")
	stage.free()
	print("ANIME_PLANTS: ", "PASS" if _failures == 0 else "FAIL", " (", _failures, " fallos)")
	quit(0 if _failures == 0 else 1)

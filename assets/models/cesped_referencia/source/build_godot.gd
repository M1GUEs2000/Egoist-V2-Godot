extends SceneTree
## Asset conversion only. Requires a real renderer: do not use --headless.

func _init() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("MultiMesh serialization requires a real renderer; omit --headless.")
		quit(1)
		return
	var output: String = ProjectSettings.globalize_path("res://").path_join("..")
	var patch: Node3D = Node3D.new()
	patch.name = "GrassReferencePatch"
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 501
	var variants: Array[String] = ["short", "medium", "tall"]
	var counts: Array[int] = [320, 340, 100]
	for variant_index: int in range(variants.size()):
		var variant: String = variants[variant_index]
		var document: GLTFDocument = GLTFDocument.new()
		var state: GLTFState = GLTFState.new()
		assert(document.append_from_file(output.path_join("grass_%s.glb" % variant), state) == OK)
		var imported: Node = document.generate_scene(state)
		var mesh_node: MeshInstance3D = imported.find_child("*", true, false) as MeshInstance3D
		if mesh_node == null:
			for candidate: Node in imported.find_children("*", "MeshInstance3D", true, false):
				mesh_node = candidate as MeshInstance3D
				break
		assert(mesh_node != null)
		var mesh: ArrayMesh = mesh_node.mesh as ArrayMesh
		assert(mesh.get_surface_count() == 1)
		assert(mesh.get_aabb().position.y >= -0.001)
		var material: StandardMaterial3D = mesh.surface_get_material(0) as StandardMaterial3D
		material.vertex_color_use_as_albedo = true
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.roughness = 0.9
		assert(ResourceSaver.save(mesh, output.path_join("grass_%s_mesh.tres" % variant)) == OK)
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = counts[variant_index]
		mm.custom_aabb = AABB(Vector3(-1.9, -0.1, -1.4), Vector3(3.8, 1.0, 2.8))
		for i: int in range(mm.instance_count):
			var angle: float = rng.randf_range(0.0, TAU)
			var radius: float = sqrt(rng.randf())
			var position: Vector3 = Vector3(cos(angle) * radius * 1.65, 0, sin(angle) * radius * 1.1)
			var scale_value: float = rng.randf_range(0.65, 1.15)
			var basis: Basis = Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(scale_value, scale_value * rng.randf_range(0.8, 1.15), scale_value))
			mm.set_instance_transform(i, Transform3D(basis, position))
			var tone: float = rng.randf_range(0.8, 1.0)
			mm.set_instance_color(i, Color(tone, tone, tone, 1))
		assert(mm.buffer.size() == mm.instance_count * 16)
		assert(mm.get_instance_transform(0).basis.determinant() > 0.01)
		var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
		node.name = "Grass_" + variant
		node.multimesh = mm
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		patch.add_child(node)
		node.owner = patch
		print("VALIDATED ", variant, " height=", mesh.get_aabb().size.y, " vertices=", mesh.surface_get_array_len(0), " instances=", mm.instance_count)
		imported.free()
	var scene: PackedScene = PackedScene.new()
	assert(scene.pack(patch) == OK)
	var destination: String = output.path_join("grass_multimesh_patch.tscn")
	assert(ResourceSaver.save(scene, destination) == OK)
	var reloaded: PackedScene = ResourceLoader.load(destination, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	assert(reloaded != null)
	var instance: Node = reloaded.instantiate()
	assert(instance.get_child_count() == 3)
	for child: Node in instance.get_children():
		var saved_mm: MultiMesh = (child as MultiMeshInstance3D).multimesh
		assert(saved_mm.buffer.size() == saved_mm.instance_count * 16)
		assert(saved_mm.get_instance_transform(0).basis.determinant() > 0.01)
		assert(saved_mm.get_instance_transform(0).origin.distance_to(saved_mm.get_instance_transform(1).origin) > 0.01)
	instance.free()
	patch.free()
	print("GRASS_GODOT_OK: 760 instances, 3 MultiMeshes; saved and reloaded.")
	quit()

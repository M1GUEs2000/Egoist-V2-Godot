extends SceneTree
## Convierte el volcado de Blender (posicion/normal/altura/variacion + receta) a recursos nativos.
## --headless --path . --script tools/import_anime_plants.gd -- archivo.json
## Preserva exactamente las mallas de Blender; la regeneracion usa el RNG nativo de Godot.

const DEST: String = "res://world/vegetation/presets/"


func _init() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if arguments.is_empty():
		push_error("Falta el JSON exportado desde Blender")
		quit(1)
		return
	var input: Variant = JSON.parse_string(FileAccess.get_file_as_string(arguments[0]))
	if not input is Array:
		push_error("JSON de vegetacion invalido")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(DEST)
	var names: PackedStringArray = PackedStringArray(["broadleaf", "bush", "conifer", "layered"])
	var index: int = 0
	for plant: Dictionary in input:
		var stem: String = names[index]
		var tuning: AnimePlantTuning = AnimePlantTuning.new()
		tuning.resource_local_to_scene = true
		for key: String in plant["settings"]:
			var value: Variant = plant["settings"][key]
			if key == "seed":
				tuning.seed_value = int(value)
			elif key == "form":
				tuning.form = ["BROAD", "LAYERED", "PINE", "BUSH", "WIND"].find(value)
			elif key == "leaf_shape":
				tuning.leaf_shape = ["DIAMOND", "OVAL", "LANCE"].find(value)
			elif value is Array:
				tuning.set(key, Color(value[0], value[1], value[2]).linear_to_srgb())
			else:
				tuning.set(key, value)
		ResourceSaver.save(tuning, "res://data/vegetation/%s.tres" % stem, ResourceSaver.FLAG_CHANGE_PATH)
		tuning.take_over_path("res://data/vegetation/%s.tres" % stem)
		var node: AnimePlant = AnimePlant.new()
		node.name = stem.capitalize().replace(" ", "")
		node.tuning = tuning
		var triangles: int = 0
		for part: String in plant["parts"]:
			var data: Dictionary = plant["parts"][part]
			var vertices: PackedVector3Array = PackedVector3Array()
			var normals: PackedVector3Array = PackedVector3Array()
			var colors: PackedColorArray = PackedColorArray()
			for i: int in range(0, data["vertices"].size(), 3):
				vertices.append(Vector3(data["vertices"][i], data["vertices"][i + 1], data["vertices"][i + 2]))
				normals.append(Vector3(data["normals"][i], data["normals"][i + 1], data["normals"][i + 2]))
			for i: int in range(0, data["colors"].size(), 4):
				colors.append(Color(data["colors"][i], data["colors"][i + 1], data["colors"][i + 2], data["colors"][i + 3]))
			var arrays: Array = []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = vertices
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_COLOR] = colors
			var mesh: ArrayMesh = ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			ResourceSaver.save(mesh, DEST + stem + "_" + part + ".res", ResourceSaver.FLAG_COMPRESS | ResourceSaver.FLAG_CHANGE_PATH)
			mesh.take_over_path(DEST + stem + "_" + part + ".res")
			triangles += vertices.size() / 3
			if part == "trunk":
				node.trunk_mesh = mesh
				# Radio real de la base exportada, para empalmar las raices.
				var radius: float = 0.0
				for vertex: Vector3 in vertices:
					if vertex.y < tuning.height * 0.04:
						radius = maxf(radius, Vector2(vertex.x, vertex.z).length())
				node.root_radius = maxf(0.03, radius)
			else:
				node.leaves_mesh = mesh
				node.leaf_count = vertices.size() / (6 if tuning.leaf_shape == 0 else 18 if tuning.leaf_shape == 1 else 12)
		node.triangle_count = triangles
		var packed: PackedScene = PackedScene.new()
		packed.pack(node)
		ResourceSaver.save(packed, DEST + stem + ".tscn")
		node.free()
		print("IMPORTADO ", stem, ": ", triangles, " triangulos; paleta y controles conservados")
		index += 1
	quit()

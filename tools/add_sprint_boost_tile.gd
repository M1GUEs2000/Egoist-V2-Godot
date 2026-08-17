extends SceneTree
## Agrega o actualiza el item `sprint_boost` en las MeshLibraries del nivel activo.
## El gameplay lo reconoce por nombre desde PlayerSprint; la orientacion del GridMap decide si la
## celda funciona como piso o muro. Reejecutar es seguro: actualiza el item existente.

const LIBRARY_PATHS: Array[String] = [
	"res://world/Mesh Libraries/prototipadoV5.meshlib",
	"res://world/Mesh Libraries/prototipadov2.meshlib",
	"res://world/Mesh Libraries/sprint_boost.meshlib",
]
const SOURCE_SCENE := "res://world/Mesh Libraries/prototipado.tscn"
const ITEM_NAME := "sprint_boost"
const TILE_SIZE := Vector3(2.0, 2.0, 2.0)


func _init() -> void:
	var failed := not _validate_source_group()
	for path: String in LIBRARY_PATHS:
		if not _write_tile(path):
			failed = true
	quit(1 if failed else 0)


func _validate_source_group() -> bool:
	var packed := load(SOURCE_SCENE) as PackedScene
	if packed == null:
		push_error("No se pudo cargar la escena fuente: %s" % SOURCE_SCENE)
		return false
	var source := packed.instantiate()
	var valid := source.has_node(ITEM_NAME) \
			and source.has_node(ITEM_NAME + "/SprintBoost/StaticBody3D/CollisionShape3D")
	source.free()
	if not valid:
		push_error("La escena fuente no contiene el mesh group `%s` completo." % ITEM_NAME)
		return false
	print("%s: mesh group `%s` listo" % [SOURCE_SCENE, ITEM_NAME])
	return true


func _write_tile(path: String) -> bool:
	var library := load(path) as MeshLibrary if ResourceLoader.exists(path) else MeshLibrary.new()

	var item_id := _find_item(library)
	if item_id == -1:
		item_id = library.get_last_unused_item_id()
		library.create_item(item_id)

	var material := StandardMaterial3D.new()
	material.albedo_color = World.COLOR_TRAVERSAL_DASH
	material.emission_enabled = true
	material.emission = World.COLOR_TRAVERSAL_DASH_EMISSION
	material.emission_energy_multiplier = 2.0
	material.roughness = 0.35

	var mesh := BoxMesh.new()
	mesh.size = TILE_SIZE
	mesh.material = material

	var shape := BoxShape3D.new()
	shape.size = TILE_SIZE

	library.set_item_name(item_id, ITEM_NAME)
	library.set_item_mesh(item_id, mesh)
	library.set_item_shapes(item_id, [shape, Transform3D.IDENTITY])
	var error := ResourceSaver.save(library, path)
	if error != OK:
		push_error("No se pudo guardar %s (error %d)" % [path, error])
		return false
	print("%s: item %d `%s` listo" % [path, item_id, ITEM_NAME])
	return true


func _find_item(library: MeshLibrary) -> int:
	for item_id: int in library.get_item_list():
		if library.get_item_name(item_id).to_snake_case() == ITEM_NAME:
			return item_id
	return -1

extends RefCounted
## Reconstruye `world/Mesh Libraries/prototipado2.tscn` para que CADA pieza exista en las tres
## afiliaciones de mundo: sin sufijo (ambos), `_living` y `_dead`.
##
## Por que existe: la escena de prototipado es el catalogo del que se exporta la MeshLibrary de los
## GridMap, y `GridMapWorldBurn._affiliation_for()` decide el mundo de cada tile por el SUFIJO DEL
## NOMBRE DEL ITEM. Al exportar, el nombre del item lo da el MeshInstance3D, no el Node3D que lo
## contiene (la misma leccion que documenta `tools/fix_proto_variant_names.gd`). Hasta hoy solo 14
## de las 128 piezas tenian el trio; el resto eran instancias crudas de .glb sin variante, sin
## material de prototipo y sin colision.
##
## Que hace con cada pieza:
##   - la hornea a `Node3D > MeshInstance3D > StaticBody3D > CollisionShape3D`, el mismo patron que
##     ya usan las piezas locales. Las instancias de .glb tienen que pasar por aca si o si: el
##     nombre de un nodo interno de una escena instanciada no se puede sobrescribir, y sin renombrar
##     el MeshInstance3D las tres variantes exportarian el mismo item;
##   - le pone el material de prototipo que le corresponde (naranja vivo / morado muerto / gris
##     ambos) como surface override, para distinguirlas de un vistazo en la paleta del editor. En
##     runtime no manda: `GridMapWorldBurn.paint_prototype_texture` pisa el albedo con color plano;
##   - le da colision. Reusa la shape que la pieza ya tenia; si no tenia, genera una trimesh.
##
## El MESH y la SHAPE se COMPARTEN entre las tres variantes, igual que las 14 piezas que ya estaban
## bien hechas (`piso_cubo`, `piso_cubo_living` y `piso_cubo_dead` apuntan al mismo ArrayMesh).
## Duplicarlos aca embeberia 381 meshes en el .tscn y lo volveria de decenas de MB; la copia por
## item la hace el exportador de MeshLibrary, que es donde hace falta.
##
## Idempotente: reconstruye desde la variante base de cada pieza, asi que correrlo dos veces da lo
## mismo. Correr con:
##   load("res://tools/build_proto_variants.gd").new().build()

const SCENE_PATH := "res://world/Mesh Libraries/prototipado2.tscn"

const SUFFIXES: Array[String] = ["", "_living", "_dead"]

const MATERIALS := {
	"": preload("res://world/Mesh Libraries/mat_proto_both.tres"),
	"_living": preload("res://world/Mesh Libraries/mat_proto_living.tres"),
	"_dead": preload("res://world/Mesh Libraries/mat_proto_dead.tres"),
}

## Piezas que NO se hornean. `character-archer2` es la unica con Skeleton3D + AnimationPlayer:
## hornearla la congelaria en pose de reposo y como tile de GridMap no sirve.
const SKIP_NODES: Array[String] = ["character-archer2"]

## Piezas que conservan su material propio en vez de recibir el de prototipo. El sprint boost se
## reconoce por su lima emisiva (`World.COLOR_TRAVERSAL_DASH`); pintarlo de naranja o morado lo
## haria indistinguible de una pieza de mundo.
const KEEP_OWN_MATERIAL: Array[String] = ["sprint_boost"]


func build() -> Dictionary:
	var packed := load(SCENE_PATH) as PackedScene
	if packed == null:
		return {"error": "No se pudo cargar " + SCENE_PATH}
	var source := packed.instantiate()

	var sources := _pick_base_nodes(source)
	var root := Node3D.new()
	root.name = "Prototipado"
	var built: Array[String] = []
	var skipped: Array[String] = []

	for base_name in sources:
		var node := sources[base_name] as Node3D
		var pieces := _collect_meshes(node)
		if pieces.is_empty():
			skipped.append("%s (sin MeshInstance3D)" % base_name)
			continue
		var item_name := _item_name(node, pieces)
		var mesh: Mesh = pieces[0].mesh
		var mesh_transform: Transform3D = pieces[0].transform
		if pieces.size() > 1:
			mesh = _merge(pieces)
			mesh_transform = Transform3D.IDENTITY
			if mesh == null:
				skipped.append("%s (no se pudo combinar %d meshes)" % [base_name, pieces.size()])
				continue
		var shape := _shape_for(node, mesh, pieces.size())
		if shape == null:
			skipped.append("%s (sin colision generable)" % base_name)
			continue
		var paint := not KEEP_OWN_MATERIAL.has(base_name)
		for suffix in SUFFIXES:
			_add_variant(root, base_name, item_name, suffix, mesh, mesh_transform, shape, paint)
		built.append(base_name)

	source.queue_free()
	_claim(root, root)

	var out := PackedScene.new()
	var pack_error := out.pack(root)
	if pack_error != OK:
		root.free()
		return {"error": "pack() fallo: " + error_string(pack_error)}
	var save_error := ResourceSaver.save(out, SCENE_PATH)
	root.free()
	return {
		"built": built.size(),
		"nodes": built.size() * SUFFIXES.size(),
		"skipped": skipped,
		"save": error_string(save_error),
	}


## Elige, para cada pieza, el nodo del que se copia la geometria. Si la pieza ya tenia trio, manda
## la variante SIN sufijo: es la fuente, las otras dos son copias suyas.
func _pick_base_nodes(source: Node) -> Dictionary:
	var chosen := {}
	for child in source.get_children():
		if not child is Node3D:
			continue
		var node_name := String(child.name)
		if SKIP_NODES.has(node_name):
			continue
		var base_name := _strip(node_name)
		if SKIP_NODES.has(base_name):
			continue
		if chosen.has(base_name) and node_name != base_name:
			continue
		chosen[base_name] = child
	return chosen


## Todos los MeshInstance3D de la pieza, con su transform relativo a la RAIZ de la escena (el nodo
## contenedor tambien puede estar transformado, y esa posicion es parte de como se ve hoy).
func _collect_meshes(node: Node3D) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	_walk(node, node.transform, found)
	return found


func _walk(node: Node, accumulated: Transform3D, found: Array[Dictionary]) -> void:
	var mesh_node := node as MeshInstance3D
	if mesh_node != null and mesh_node.mesh != null:
		found.append({"mesh": mesh_node.mesh, "transform": accumulated, "name": String(mesh_node.name)})
	for child in node.get_children():
		var child_3d := child as Node3D
		if child_3d == null:
			continue
		_walk(child_3d, accumulated * child_3d.transform, found)


## El nombre del item que va a salir al exportar la MeshLibrary. Con un solo mesh es el nombre de
## ese MeshInstance3D (asi quedaron nombradas las 14 piezas que ya tenian trio: `cube4` contiene
## `Cube_004`); combinando varios ya no hay un nombre unico y manda el de la pieza.
func _item_name(node: Node3D, pieces: Array[Dictionary]) -> String:
	if pieces.size() == 1:
		return _strip(String(pieces[0].name))
	return _strip(String(node.name))


## Combina varios meshes en uno solo, llevando cada vertice al espacio de la pieza. Una superficie
## del combinado por superficie de origen: la MeshLibrary asigna material por indice de superficie,
## asi que fusionarlas perderia el mapeo.
func _merge(pieces: Array[Dictionary]) -> ArrayMesh:
	var merged := ArrayMesh.new()
	for piece in pieces:
		var mesh: Mesh = piece.mesh
		var transform: Transform3D = piece.transform
		for surface in mesh.get_surface_count():
			var surface_tool := SurfaceTool.new()
			surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			surface_tool.append_from(mesh, surface, transform)
			surface_tool.commit(merged)
	if merged.get_surface_count() == 0:
		return null
	return merged


## La colision de la pieza. Reusa la shape que ya tenia (misma geometria, ya aprobada) y solo cae en
## trimesh cuando la pieza no traia ninguna — el caso de las 82 instancias de .glb.
func _shape_for(node: Node3D, mesh: Mesh, mesh_count: int) -> Shape3D:
	if mesh_count == 1:
		var existing := _find_shape(node)
		if existing != null:
			return existing
	return mesh.create_trimesh_shape()


func _find_shape(node: Node) -> Shape3D:
	var collision := node as CollisionShape3D
	if collision != null and collision.shape != null:
		return collision.shape
	for child in node.get_children():
		var found := _find_shape(child)
		if found != null:
			return found
	return null


func _add_variant(root: Node3D, base_name: String, item_name: String, suffix: String,
		mesh: Mesh, mesh_transform: Transform3D, shape: Shape3D, paint: bool) -> void:
	var container := Node3D.new()
	container.name = base_name + suffix
	root.add_child(container)

	var mesh_node := MeshInstance3D.new()
	mesh_node.name = item_name + suffix
	mesh_node.mesh = mesh
	mesh_node.transform = mesh_transform
	container.add_child(mesh_node)
	if paint:
		for surface in mesh.get_surface_count():
			mesh_node.set_surface_override_material(surface, MATERIALS[suffix])

	var body := StaticBody3D.new()
	body.name = "StaticBody3D"
	mesh_node.add_child(body)

	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	collision.shape = shape
	body.add_child(collision)


## Sin owner, `PackedScene.pack()` guarda solo la raiz.
func _claim(node: Node, owner: Node) -> void:
	for child in node.get_children():
		if child != owner:
			child.owner = owner
		_claim(child, owner)


func _strip(name: String) -> String:
	for suffix in SUFFIXES:
		if suffix.is_empty():
			continue
		if name.to_lower().ends_with(suffix):
			return name.substr(0, name.length() - suffix.length())
	return name

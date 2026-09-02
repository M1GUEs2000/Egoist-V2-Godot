extends RefCounted
## Construye `world/Mesh Libraries/prototipadov8.meshlib` = todo lo de V7 + los hexagonos de
## `modelos/estructuras/hexagonos/` + las paredes curvas de `modelos/estructuras/paredes/`, cada
## pieza en sus tres afiliaciones de mundo.
##
## Por que existe: `GridMapWorldBurn._affiliation_for()` decide el mundo de cada tile por el SUFIJO
## DEL NOMBRE DEL ITEM (`_living` / `_dead` / sin sufijo = ambos), asi que una pieza nueva no sirve
## como un solo item: necesita el trio. Es la misma regla que documenta `build_proto_variants.gd`,
## pero aca las piezas entran desde .glb ya horneados en Blender en vez de desde la escena de
## prototipado.
##
## Que hace con cada pieza .glb:
##   - saca el ArrayMesh del MeshInstance3D y la shape del StaticBody3D que el importador genero a
##     partir del sufijo del nodo hijo. Los hexagonos usan `-convcolonly`: un prisma hexagonal ES
##     convexo, asi que la shape es exacta y mucho mas barata que una trimesh. Las paredes curvas
##     usan `-colonly` (trimesh), porque un casco convexo sobre un arco rellenaria su lado concavo
##     y el jugador chocaria contra el hueco. Esa trimesh NO se usa tal cual: GridMap no instancia
##     shapes concavas, asi que se reemplaza por una tira de prismas convexos (`_wall_hulls`);
##   - duplica el mesh una vez por variante (el material de prototipo vive EN la superficie del
##     mesh, como en V7, asi que las tres no pueden compartir el mismo ArrayMesh);
##   - copia el mesh_transform tal cual: los .glb salen con el origen en la base, igual que las
##     paredes de V7 despues de su transform, asi que apoyan en el plano de la celda.
##
## Las paredes curvas NO son modulares con la grilla hexagonal: miden 20 y 13 m de arco contra una
## celda de 3.46 x 2. Entran como piezas sueltas para componer a ojo, no para tilear.
##
## Los 23 items de V7 se copian DUPLICANDO su mesh y reasignando los materiales por referencia, para
## que v8 quede autocontenido y no herede sub-recursos de V7: dos GridMap de la misma escena usan
## hoy las dos librerias, y `GridMapWorldBurn` reescribe los materiales de la libreria EN EL LUGAR.
##
## Idempotente: reconstruye v8 entero desde V7 + los .glb. Correr con:
##   load("res://tools/build_hex_meshlib.gd").new().build()

const SOURCE_LIBRARY := "res://world/Mesh Libraries/prototipadoV7.meshlib"
const TARGET_LIBRARY := "res://world/Mesh Libraries/prototipadov8.meshlib"
const HEX_DIR := "res://modelos/estructuras/hexagonos/"
const WALL_DIR := "res://modelos/estructuras/paredes/"

const WIDTHS: Array[int] = [4, 8, 16]
const HEIGHTS: Array[int] = [1, 4, 8]

## Largo de arco de las paredes curvas, en metros. El alto es siempre 8.
const WALL_LENGTHS: Array[int] = [20, 13]
## Angulo de curvatura de cada pared, en grados. 0 = recta.
const WALL_ANGLES: Array[int] = [0, 15, 30, 45, 60, 90, 120, 180]
const WALL_HEIGHT := 8

## Geometria con la que se modelaron las paredes en Blender. La colision se reconstruye desde
## estos numeros, asi que tienen que seguir a los del .glb.
const WALL_THICKNESS := 1.0
const WALL_SEGMENT_LENGTH := 0.5

## Cuantos tramos del arco entran en cada prisma convexo de colision. Mas alto = menos cuerpos
## por celda y mas relleno en la cara concava; mas bajo = colision mas fiel y mas cara.
const HULL_SEGMENTS := 4

const SUFFIXES: Array[String] = ["", "_living", "_dead"]

const MATERIALS := {
	"": preload("res://world/Mesh Libraries/mat_proto_both.tres"),
	"_living": preload("res://world/Mesh Libraries/mat_proto_living.tres"),
	"_dead": preload("res://world/Mesh Libraries/mat_proto_dead.tres"),
}


func build() -> Dictionary:
	var source := load(SOURCE_LIBRARY) as MeshLibrary
	if source == null:
		return {"error": "No se pudo cargar " + SOURCE_LIBRARY}

	var library := MeshLibrary.new()
	var copied: Array[String] = []
	var next_id := 0
	for id in source.get_item_list():
		_copy_item(source, library, id)
		copied.append(source.get_item_name(id))
		next_id = maxi(next_id, id + 1)

	var added: Array[String] = []
	var skipped: Array[String] = []
	for width in WIDTHS:
		for height in HEIGHTS:
			var glb := HEX_DIR + "SM_Hex_W%02d_H%02d.glb" % [width, height]
			var piece := _piece_from_glb(glb)
			if piece.has("error"):
				skipped.append("%s: %s" % [glb, piece.error])
				continue
			for suffix in SUFFIXES:
				var item_name := "hex_%dx%d%s" % [width, height, suffix]
				_add_glb_item(library, next_id, item_name, piece, suffix)
				added.append(item_name)
				next_id += 1

	var walls: Array[String] = []
	for length in WALL_LENGTHS:
		for angle in WALL_ANGLES:
			var glb := WALL_DIR + "SM_WallCurve_L%02d_A%03d_H%02d.glb" % [length, angle, WALL_HEIGHT]
			var piece := _piece_from_glb(glb)
			if piece.has("error"):
				skipped.append("%s: %s" % [glb, piece.error])
				continue
			var hulls := _wall_hulls(float(length), float(angle), piece.mesh_transform)
			if not _hulls_cover_mesh(hulls, piece.mesh):
				skipped.append("%s: los prismas de colision no cubren el mesh" % glb)
				continue
			piece.shapes = hulls
			for suffix in SUFFIXES:
				var item_name := "wall_%dm_a%d%s" % [length, angle, suffix]
				_add_glb_item(library, next_id, item_name, piece, suffix)
				walls.append(item_name)
				next_id += 1

	var save_error := ResourceSaver.save(library, TARGET_LIBRARY)
	return {
		"copied_from_v7": copied.size(),
		"hex_items_added": added.size(),
		"wall_items_added": walls.size(),
		"total_items": library.get_item_list().size(),
		"skipped": skipped,
		"save": error_string(save_error),
	}


## Copia un item de V7 con mesh propio. El mesh se duplica SIN subrecursos y los materiales se
## reasignan por referencia: `duplicate(true)` clonaria tambien los `mat_proto_*.tres`, y v8
## quedaria con tres copias sueltas en vez de apuntar a los del proyecto.
func _copy_item(source: MeshLibrary, target: MeshLibrary, id: int) -> void:
	target.create_item(id)
	target.set_item_name(id, source.get_item_name(id))
	target.set_item_mesh_transform(id, source.get_item_mesh_transform(id))
	target.set_item_navigation_mesh(id, source.get_item_navigation_mesh(id))
	target.set_item_navigation_mesh_transform(id, source.get_item_navigation_mesh_transform(id))
	target.set_item_navigation_layers(id, source.get_item_navigation_layers(id))
	target.set_item_shapes(id, source.get_item_shapes(id))

	var mesh := source.get_item_mesh(id) as ArrayMesh
	if mesh == null:
		return
	var copy := mesh.duplicate(false) as ArrayMesh
	for surface in mesh.get_surface_count():
		copy.surface_set_material(surface, mesh.surface_get_material(surface))
	target.set_item_mesh(id, copy)


## Abre el .glb importado y saca de el las tres cosas que la MeshLibrary necesita: el mesh visible,
## su transform y la shape que el importador genero desde el sufijo `-convcolonly`.
func _piece_from_glb(path: String) -> Dictionary:
	var packed := load(path) as PackedScene
	if packed == null:
		return {"error": "no se pudo cargar"}
	var root := packed.instantiate()

	var mesh_node := _find_mesh(root)
	if mesh_node == null:
		root.queue_free()
		return {"error": "sin MeshInstance3D"}
	var mesh := mesh_node.mesh as ArrayMesh
	if mesh == null:
		root.queue_free()
		return {"error": "el MeshInstance3D no tiene ArrayMesh"}

	var collision := _find_collision(root)
	if collision == null or collision.shape == null:
		root.queue_free()
		return {"error": "el importador no genero colision (revisar el sufijo -convcolonly / -colonly)"}

	var piece := {
		"mesh": mesh,
		"mesh_transform": _relative_transform(root, mesh_node),
		"shapes": [collision.shape, _relative_transform(root, collision)],
	}
	root.queue_free()
	return piece


## Reconstruye la pared como una tira de prismas convexos, con la MISMA formula con la que se
## modelo en Blender. Hacen falta dos cosas para que la celda tenga colision de verdad:
##   - GridMap NO instancia una ConcavePolygonShape3D. La trimesh que genera el importador desde
##     `-colonly` queda guardada en la libreria pero la celda nace SIN cuerpo y el jugador la
##     atraviesa (verificado con un raycast; la misma celda con una shape convexa si responde);
##   - un unico casco convexo tampoco sirve, porque rellenaria el lado concavo del arco.
##
## Cada prisma cubre HULL_SEGMENTS tramos y COMPARTE el anillo del borde con el siguiente. El anillo
## entero, no un par de vertices sueltos: si dos prismas solo se tocaran en una arista, entre ellos
## quedaria una rendija fina por donde colarse.
##
## Ejes: en Blender el arco abre sobre +Y y sube sobre +Z, y el export glTF deja eso como -Z y +Y.
func _wall_hulls(arc_length: float, angle_degrees: float, transform: Transform3D) -> Array:
	var segments := maxi(2, int(round(arc_length / WALL_SEGMENT_LENGTH)))
	var angle := deg_to_rad(angle_degrees)

	var rings: Array[PackedVector3Array] = []
	for i in segments + 1:
		var center := Vector3.ZERO
		var normal := Vector3(0.0, 0.0, 1.0)
		if is_zero_approx(angle):
			center.x = -arc_length / 2.0 + arc_length * i / float(segments)
		else:
			var radius := arc_length / angle
			var phi := -angle / 2.0 + angle * i / float(segments)
			center = Vector3(radius * sin(phi), 0.0, -(radius - radius * cos(phi)))
			normal = Vector3(sin(phi), 0.0, cos(phi))

		var offset := normal * (WALL_THICKNESS / 2.0)
		var ring := PackedVector3Array()
		for base in [center - offset, center + offset]:
			ring.append(base)
			ring.append(base + Vector3(0.0, float(WALL_HEIGHT), 0.0))
		rings.append(ring)

	var shapes: Array = []
	var index := 0
	while index < rings.size() - 1:
		var last := mini(index + HULL_SEGMENTS, rings.size() - 1)
		var points := PackedVector3Array()
		for i in range(index, last + 1):
			points.append_array(rings[i])
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		shapes.append(hull)
		shapes.append(transform)
		index = last
	return shapes


## Los prismas se calculan desde las constantes de arriba, no desde el .glb. Si alguien remodela las
## paredes en Blender y no las actualiza, la colision dejaria de coincidir con lo que se ve — y en
## silencio. Comparar las dos cajas es barato y convierte eso en un item salteado y visible.
func _hulls_cover_mesh(shapes: Array, mesh: ArrayMesh) -> bool:
	if shapes.is_empty():
		return false
	var bounds := AABB((shapes[0] as ConvexPolygonShape3D).points[0], Vector3.ZERO)
	for i in range(0, shapes.size(), 2):
		for point in (shapes[i] as ConvexPolygonShape3D).points:
			bounds = bounds.expand(point)
	var target := mesh.get_aabb()
	return bounds.position.distance_to(target.position) < 0.02 			and bounds.size.distance_to(target.size) < 0.02


func _add_glb_item(library: MeshLibrary, id: int, item_name: String, piece: Dictionary,
		suffix: String) -> void:
	var mesh := (piece.mesh as ArrayMesh).duplicate(false) as ArrayMesh
	for surface in mesh.get_surface_count():
		mesh.surface_set_material(surface, MATERIALS[suffix])

	library.create_item(id)
	library.set_item_name(id, item_name)
	library.set_item_mesh(id, mesh)
	library.set_item_mesh_transform(id, piece.mesh_transform)
	library.set_item_shapes(id, piece.shapes)


func _find_mesh(node: Node) -> MeshInstance3D:
	var mesh_node := node as MeshInstance3D
	if mesh_node != null and mesh_node.mesh != null:
		return mesh_node
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null


func _find_collision(node: Node) -> CollisionShape3D:
	var collision := node as CollisionShape3D
	if collision != null:
		return collision
	for child in node.get_children():
		var found := _find_collision(child)
		if found != null:
			return found
	return null


## Transform de `node` respecto de `root`. El .glb sale con la pieza en el origen, pero el
## importador puede meter nodos intermedios y ese encadenado es parte de donde queda la geometria.
func _relative_transform(root: Node, node: Node3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	var current := node
	while current != null and current != root:
		result = current.transform * result
		current = current.get_parent() as Node3D
	return result

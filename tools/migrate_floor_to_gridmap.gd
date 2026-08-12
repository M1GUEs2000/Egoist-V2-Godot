extends SceneTree
## Migra los grupos "Piso 3xN" (StaticBody3D + MeshInstance3D + CollisionShape3D repetidos en
## grilla) de una escena a un GridMap POR GRUPO, todos compartiendo un MeshLibrary de un item.
## Un GridMap por grupo (no uno solo para toda la escena) porque los grupos NO estan alineados
## entre si a una grilla global comun (probesado con un dry-run: usar un origen unico generaba
## cientos de colisiones de celda entre islas de piso distintas). Dentro de cada grupo si estan
## alineados entre si, asi que cada uno usa su propio primer tile como origen local.
##
## Pensado para reutilizarse: cambiar las constantes de abajo para otra escena/prefijo/tamano.
##
## Uso:
##   godot --headless --path . --script res://tools/migrate_floor_to_gridmap.gd -- --dry-run
##   godot --headless --path . --script res://tools/migrate_floor_to_gridmap.gd
## (sin --dry-run escribe MESH_LIBRARY_PATH y sobreescribe SCENE_PATH; con --dry-run solo imprime
## el diagnostico, no toca ningun archivo).

const SCENE_PATH := "res://lvl1-002.tscn"
const TILE_GROUP_PREFIX := "Piso "
const MESH_LIBRARY_PATH := "res://world/floor_mesh_library.tres"
const CELL_SIZE := Vector3(2.0, 1.0, 2.0)  # x/z deben calzar con el ancho/profundidad real del tile

func _init() -> void:
	var dry_run := "--dry-run" in OS.get_cmdline_args()

	var packed: PackedScene = load(SCENE_PATH)
	var root: Node = packed.instantiate()

	var tile_mesh: Mesh = null
	var tile_shape: Shape3D = null
	var tile_material: Material = null
	var groups_to_remove: Array[Node] = []
	var group_positions: Array = []  # Array[Array[Vector3]], paralelo a groups_to_remove
	var rotation_warnings := 0
	var mesh_mismatch_warnings := 0

	for child in root.get_children():
		if not child.name.begins_with(TILE_GROUP_PREFIX):
			continue
		var positions: Array[Vector3] = []
		for tile in child.get_children():
			if not (tile is StaticBody3D):
				continue
			var mesh_inst := tile.get_node_or_null("MeshInstance3D") as MeshInstance3D
			var coll := tile.get_node_or_null("CollisionShape3D") as CollisionShape3D
			if mesh_inst == null or coll == null:
				continue
			if not tile.transform.basis.is_equal_approx(Basis.IDENTITY):
				rotation_warnings += 1
				push_warning("Tile con rotacion/escala no identidad: %s/%s" % [child.name, tile.name])
			if tile_mesh == null:
				tile_mesh = mesh_inst.mesh
				tile_shape = coll.shape
				tile_material = mesh_inst.get_surface_override_material(0)
			elif mesh_inst.mesh != tile_mesh or coll.shape != tile_shape:
				mesh_mismatch_warnings += 1
			positions.append(child.transform * tile.transform.origin)
		if positions.is_empty():
			continue
		groups_to_remove.append(child)
		group_positions.append(positions)

	var total_tiles := 0
	for positions: Array in group_positions:
		total_tiles += positions.size()

	print("--- Diagnostico migracion de piso ---")
	print("Grupos '%s*' encontrados: %d" % [TILE_GROUP_PREFIX, groups_to_remove.size()])
	print("Tiles encontrados: %d" % total_tiles)
	print("Tiles con rotacion/escala distinta a identidad: %d" % rotation_warnings)
	print("Tiles que NO comparten mesh/shape con el primero: %d" % mesh_mismatch_warnings)
	if tile_mesh == null:
		push_error("No se encontro ningun tile valido. Abortando sin escribir nada.")
		quit(1)
		return
	if mesh_mismatch_warnings > 0:
		push_error("Hay tiles con mesh/shape distinto: la migracion asume UN solo tipo de tile. Abortando.")
		quit(1)
		return

	# Celdas POR GRUPO: cada grupo usa su propio primer tile como origen local, porque los
	# grupos no comparten una grilla global comun entre si (ver comentario de arriba).
	var per_group_cells: Array = []  # Array[Array[Vector3i]]
	var per_group_origin: Array[Vector3] = []
	var total_collisions := 0
	var total_misaligned := 0
	for positions: Array in group_positions:
		var origin: Vector3 = positions[0]
		var cell_set := {}
		var cells: Array[Vector3i] = []
		for pos: Vector3 in positions:
			var rel: Vector3 = pos - origin
			var cell := Vector3i(
					roundi(rel.x / CELL_SIZE.x),
					roundi(rel.y / CELL_SIZE.y),
					roundi(rel.z / CELL_SIZE.z))
			var reconstructed := origin + Vector3(cell) * CELL_SIZE
			if not reconstructed.is_equal_approx(pos):
				total_misaligned += 1
			if cell_set.has(cell):
				total_collisions += 1
			cell_set[cell] = true
			cells.append(cell)
		per_group_cells.append(cells)
		per_group_origin.append(origin)

	print("Colisiones de celda DENTRO de un mismo grupo (debe ser 0): %d" % total_collisions)
	print("Tiles no alineados a la grilla de %s dentro de su grupo (debe ser 0): %d" % [CELL_SIZE, total_misaligned])

	if dry_run:
		print("--- dry-run: no se escribio ningun archivo ---")
		quit(0)
		return

	if total_collisions > 0 or total_misaligned > 0:
		push_error("Hay colisiones o desalineaciones dentro de un grupo. Abortando sin escribir nada.")
		quit(1)
		return

	# MeshLibrary compartido con un solo item: el mesh real, con el material override horneado
	# adentro (GridMap no tiene override por instancia, asi que el mesh del item lleva el
	# material puesto).
	var lib := MeshLibrary.new()
	var item_id := 0
	lib.create_item(item_id)
	var mesh_dup: Mesh = tile_mesh.duplicate()
	if tile_material != null and mesh_dup is ArrayMesh:
		(mesh_dup as ArrayMesh).surface_set_material(0, tile_material)
	lib.set_item_mesh(item_id, mesh_dup)
	lib.set_item_name(item_id, "floor_tile")
	if tile_shape != null:
		lib.set_item_shapes(item_id, [tile_shape, Transform3D.IDENTITY])
	var lib_err := ResourceSaver.save(lib, MESH_LIBRARY_PATH)
	if lib_err != OK:
		push_error("Fallo al guardar el MeshLibrary: %s" % lib_err)
		quit(1)
		return
	var lib_on_disk: MeshLibrary = load(MESH_LIBRARY_PATH)

	# Nombres ANTES de borrar los grupos viejos: si el GridMap nuevo se crea mientras el nodo
	# viejo con el mismo nombre todavia esta en el arbol, Godot lo renombra por colision
	# (@GridMap@N en vez de "Piso 3x3"). Por eso se borra todo primero y se crea despues.
	var group_names: Array[String] = []
	for group in groups_to_remove:
		group_names.append(group.name)
		root.remove_child(group)
		group.free()

	for i in range(group_names.size()):
		var grid := GridMap.new()
		grid.mesh_library = lib_on_disk
		grid.cell_size = CELL_SIZE
		# Sin centrado: la celda (0,0,0) cae exacta en el origen del grupo (posicion real de su
		# primer tile), no en el centro de la celda. Asi el calculo de arriba coincide con lo
		# que GridMap va a renderizar de verdad.
		grid.cell_center_x = false
		grid.cell_center_y = false
		grid.cell_center_z = false
		grid.position = per_group_origin[i]
		root.add_child(grid)
		grid.name = group_names[i]  # conserva el nombre original ("Piso 3x3", etc.)
		# Clave: un nodo agregado en runtime no se guarda con pack() a menos que tenga owner.
		# El editor lo hace solo cuando agregas un nodo a mano; aca hay que hacerlo explicito.
		grid.owner = root
		for cell in per_group_cells[i]:
			grid.set_cell_item(cell, item_id)

	var new_packed := PackedScene.new()
	var pack_err := new_packed.pack(root)
	if pack_err != OK:
		push_error("Fallo al empaquetar la escena: %s" % pack_err)
		quit(1)
		return
	var save_err := ResourceSaver.save(new_packed, SCENE_PATH)
	print("Guardado de escena: %s" % save_err)
	quit(0 if save_err == OK else 1)

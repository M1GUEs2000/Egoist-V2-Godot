extends SceneTree
## Alinea el nombre del MeshInstance3D de cada variante de mundo con el nombre del item que tiene
## que salir al exportar la MeshLibrary.
##
## Al exportar (Scene > Export As > MeshLibrary), el nombre del item lo da el MeshInstance3D, NO el
## Node3D que lo contiene. Un nodo `cube5_dead` cuyo MeshInstance3D sigue llamandose `Cube_005`
## exporta un item `Cube_005`: sin sufijo, o sea afiliacion "ambos", y encima pisando al del nodo
## base. La regla que aplica GridMapWorldBurn es el sufijo del NOMBRE DEL ITEM (ver
## grid_map_world_burn.gd::_affiliation_for).
##
## Edita el .tscn como texto en vez de re-empaquetar la escena: renombrar es un cambio de dos
## lineas por nodo, y volver a empaquetar 127 hijos (82 de ellos instancias de escenas externas)
## arriesga mucho mas de lo que resuelve.
##
## Idempotente. Correr con: --headless --script res://tools/fix_proto_variant_names.gd

const SCENE_PATH := "res://world/Mesh Libraries/prototipado.tscn"
const SUFFIXES := ["_living", "_dead"]


func _init() -> void:
	var renames := _plan()
	if renames.is_empty():
		print("Nada que renombrar: cada variante ya exporta con su sufijo.")
		quit()
		return

	var file := FileAccess.open(SCENE_PATH, FileAccess.READ)
	if file == null:
		push_error("No se pudo abrir " + SCENE_PATH)
		quit()
		return
	var text := file.get_as_text()
	file.close()

	for rename in renames:
		var owner_node: String = rename.owner
		var old_name: String = rename.old
		var new_name: String = rename.new
		# 1) la declaracion del propio MeshInstance3D
		var old_decl := 'name="%s" type="MeshInstance3D" parent="%s"' % [old_name, owner_node]
		var new_decl := 'name="%s" type="MeshInstance3D" parent="%s"' % [new_name, owner_node]
		if not text.contains(old_decl):
			push_error("No encontre la declaracion de %s en %s" % [old_name, owner_node])
			quit()
			return
		text = text.replace(old_decl, new_decl)
		# 2) los descendientes que lo nombran en su parent (StaticBody3D, CollisionShape3D...)
		text = text.replace('parent="%s/%s"' % [owner_node, old_name], 'parent="%s/%s"' % [owner_node, new_name])
		text = text.replace('parent="%s/%s/' % [owner_node, old_name], 'parent="%s/%s/' % [owner_node, new_name])
		print("  %-24s %s -> %s" % [owner_node, old_name, new_name])

	var out := FileAccess.open(SCENE_PATH, FileAccess.WRITE)
	out.store_string(text)
	out.close()
	print("\n%d MeshInstance3D renombrados en %s" % [renames.size(), SCENE_PATH])
	quit()


## Recorre la escena y arma la lista de renombres. El nombre destino es el del mesh del item BASE
## (el mismo MeshInstance3D, sin sufijo) mas el sufijo que ya declara el Node3D contenedor.
func _plan() -> Array[Dictionary]:
	var plan: Array[Dictionary] = []
	var root := (load(SCENE_PATH) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	for child in root.get_children():
		var suffix := ""
		for candidate in SUFFIXES:
			if child.name.to_lower().ends_with(candidate):
				suffix = candidate
		if suffix.is_empty():
			continue
		var mesh_node := _find_mesh(child)
		if mesh_node == null:
			continue
		var base_name := String(mesh_node.name)
		for candidate in SUFFIXES:
			if base_name.to_lower().ends_with(candidate):
				base_name = base_name.substr(0, base_name.length() - candidate.length())
		var wanted := base_name + suffix
		if String(mesh_node.name) == wanted:
			continue  # ya esta bien
		plan.append({"owner": String(child.name), "old": String(mesh_node.name), "new": wanted})
	root.free()
	return plan


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null

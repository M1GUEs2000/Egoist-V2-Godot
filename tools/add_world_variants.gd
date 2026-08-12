extends SceneTree
## Duplica items de una MeshLibrary en variantes _living y _dead, para que GridMapWorldBurn
## pueda filtrarlos por mundo (la regla es el sufijo del nombre del item, ver
## grid_map_world_burn.gd::_affiliation_for). Idempotente: si la variante ya existe, la saltea.
##
## Correr con: --headless --script res://tools/add_world_variants.gd

## Qué duplicar en cada MeshLibrary. Los nombres son los items BASE, sin sufijo.
const TARGETS := {
	"res://world/Mesh Libraries/prototipadov4.meshlib": ["Cube_005", "Cube", "ground"],
	"res://world/Mesh Libraries/prototipadov3.meshlib": ["Cube_005", "Cube"],
	"res://world/Mesh Libraries/prototipadov2.meshlib": ["ground"],
}

const SUFFIXES := ["_living", "_dead"]

## Material de prototipo por afiliacion. Es lo que hace que los tres se distingan EN EL EDITOR al
## pintar (naranja vivo / morado muerto / gris ambos). En runtime no se usa: con
## `paint_prototype_texture` encendido, GridMapWorldBurn pisa el albedo con el color plano.
const PROTO_MATERIALS := {
	"_living": preload("res://world/Mesh Libraries/mat_proto_living.tres"),
	"_dead": preload("res://world/Mesh Libraries/mat_proto_dead.tres"),
	"": preload("res://world/Mesh Libraries/mat_proto_both.tres"),
}


func _init() -> void:
	for path in TARGETS:
		var library := load(path) as MeshLibrary
		if library == null:
			print("NO SE PUDO CARGAR: ", path)
			continue
		var added := 0
		for base_name in TARGETS[path]:
			var base_id := library.find_item_by_name(base_name)
			if base_id < 0:
				print("  [!] no existe el item '%s' en %s" % [base_name, path])
				continue
			for suffix in SUFFIXES:
				if _add_variant(library, base_id, base_name + suffix):
					added += 1
			# El base es la variante "ambos": tambien tiene que llevar su color de prototipo, o al
			# pintar no se distingue de las otras dos.
			for suffix in PROTO_MATERIALS:
				_paint(library, base_name + suffix, suffix)
		var error := ResourceSaver.save(library, path)
		print(path, ": +%d items nuevos, save=%s" % [added, error_string(error)])
	quit()


func _add_variant(library: MeshLibrary, base_id: int, variant_name: String) -> bool:
	if library.find_item_by_name(variant_name) >= 0:
		print("  = ya existe: ", variant_name)
		return false
	var id := library.get_last_unused_item_id()
	library.create_item(id)
	library.set_item_name(id, variant_name)
	# El mesh se DUPLICA, no se comparte: GridMapWorldBurn escribe el uniform `affiliation` sobre
	# el material del ArrayMesh de la MeshLibrary, así que dos items con el mismo mesh se pisarían
	# y la variante living terminaría con la afiliación de la dead (o al revés).
	var base_mesh := library.get_item_mesh(base_id)
	if base_mesh != null:
		library.set_item_mesh(id, base_mesh.duplicate(true))
	library.set_item_mesh_transform(id, library.get_item_mesh_transform(base_id))
	library.set_item_mesh_cast_shadow(id, library.get_item_mesh_cast_shadow(base_id))
	library.set_item_shapes(id, library.get_item_shapes(base_id))
	library.set_item_navigation_mesh(id, library.get_item_navigation_mesh(base_id))
	library.set_item_navigation_mesh_transform(id, library.get_item_navigation_mesh_transform(base_id))
	library.set_item_navigation_layers(id, library.get_item_navigation_layers(base_id))
	library.set_item_preview(id, library.get_item_preview(base_id))
	print("  + %s (id %d, copia de %s)" % [variant_name, id, library.get_item_name(base_id)])
	return true


## Pone el material de prototipo que le corresponde a la afiliacion del item. Compartir el mismo
## .tres entre items de la misma afiliacion es seguro: GridMapWorldBurn no lo muta, crea un
## ShaderMaterial nuevo por superficie y lo asigna al mesh (que sí es propio de cada item).
func _paint(library: MeshLibrary, item_name: String, suffix: String) -> void:
	var id := library.find_item_by_name(item_name)
	if id < 0:
		return
	var mesh := library.get_item_mesh(id) as ArrayMesh
	if mesh == null:
		return
	for surface in mesh.get_surface_count():
		mesh.surface_set_material(surface, PROTO_MATERIALS[suffix])
	print("  ~ %s -> %s" % [item_name, PROTO_MATERIALS[suffix].resource_path.get_file()])

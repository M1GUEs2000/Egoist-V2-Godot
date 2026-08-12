extends SceneTree
## Lista, por GridMap de cada escena, con qué tiles está pintado y qué afiliación de mundo
## tiene cada uno según la regla de GridMapWorldBurn (sufijo _living / _dead / nada = ambos).
## Solo lee. Correr con: --headless --script res://tools/dump_meshlib_items.gd

const SCENES := [
	"res://world/lvl1-003.tscn",
	"res://lvl1-002.tscn",
	"res://world/lvl1.tscn",
]


func _init() -> void:
	for scene_path in SCENES:
		print("\n=========== ", scene_path, " ===========")
		var packed := load(scene_path) as PackedScene
		if packed == null:
			print("  NO SE PUDO CARGAR")
			continue
		var root := packed.instantiate(PackedScene.GEN_EDIT_STATE_DISABLED)
		_walk(root)
		root.free()
	quit()


func _walk(node: Node) -> void:
	var grid := node as GridMap
	if grid != null:
		_report(grid)
	for child in node.get_children():
		_walk(child)


func _report(grid: GridMap) -> void:
	print("\n--- GridMap: ", grid.name, " ---")
	var burn := false
	for child in grid.get_children():
		if child.name == "WorldBurn":
			burn = true
	print("  WorldBurn hijo: ", burn)
	var library := grid.mesh_library
	if library == null:
		print("  SIN MeshLibrary")
		return
	print("  MeshLibrary: ", library.resource_path)
	var counts: Dictionary = {}
	for cell in grid.get_used_cells():
		var item := grid.get_cell_item(cell)
		counts[item] = int(counts.get(item, 0)) + 1
	var switchable := 0
	var fixed := 0
	for item in counts:
		var item_name := library.get_item_name(item)
		var lowered := item_name.to_lower()
		var tag := "BOTH  (nunca cambia de mundo)"
		if lowered.ends_with("_living"):
			tag = "LIVING"
			switchable += int(counts[item])
		elif lowered.ends_with("_dead"):
			tag = "DEAD"
			switchable += int(counts[item])
		else:
			fixed += int(counts[item])
		print("  item %3d  %-24s x%-6d %s" % [item, item_name, counts[item], tag])
	print("  ==> celdas que cambian de mundo: %d / fijas: %d" % [switchable, fixed])

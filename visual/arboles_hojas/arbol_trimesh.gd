class_name ArbolTrimesh extends Node3D
## Genera la colision fisica tipo Trimesh (`StaticBody3D` + `ConcavePolygonShape3D`) desde la
## malla del tronco/ramas del arbol (excluye hojas y raices). Comparte la `ConcavePolygonShape3D`
## por `Mesh` en cache para que cientos de arboles no dupliquen geometria de colision, y coloca el
## `StaticBody3D` como hijo directo del arbol para sobrevivir al agrupado MultiMesh de `ArbolBosque`.

static var _shape_cache: Dictionary[Mesh, ConcavePolygonShape3D] = {}

func _ready() -> void:
	_build_trimesh_colliders()

func _build_trimesh_colliders() -> void:
	var root_inv := global_transform.affine_inverse()
	var meshes: Array[MeshInstance3D] = []
	_collect_trunk_meshes(self, meshes)
	for mi: MeshInstance3D in meshes:
		var shape := _cached_trimesh(mi.mesh)
		if shape == null:
			continue
		var body := StaticBody3D.new()
		body.name = "Colision_%s" % mi.name
		body.collision_layer = World.LAYER_WORLD
		body.collision_mask = 0
		body.transform = root_inv * mi.global_transform
		var col := CollisionShape3D.new()
		col.shape = shape
		body.add_child(col)
		add_child(body)

func _collect_trunk_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.visible and mi.mesh != null and not _is_non_solid_part(mi.name):
			out.append(mi)
	for child: Node in node.get_children():
		_collect_trunk_meshes(child, out)

static func _is_non_solid_part(mesh_name: String) -> bool:
	var lower := mesh_name.to_lower()
	return lower.contains("hoja") or lower.contains("raic")

static func _cached_trimesh(mesh: Mesh) -> ConcavePolygonShape3D:
	if mesh == null:
		return null
	if _shape_cache.has(mesh):
		return _shape_cache[mesh]
	var shape := mesh.create_trimesh_shape()
	if shape != null:
		_shape_cache[mesh] = shape
	return shape

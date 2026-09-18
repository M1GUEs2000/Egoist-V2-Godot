@tool
class_name AnimePlantGround extends RefCounted
## Muestreo de Terrain3D, mallas explicitas y colision de mundo.
## TriangleMesh permite seguir suelo en el editor sin depender de su simulacion fisica.

var _plant: Node3D
var _target: Node3D
var _terrains: Array[Node] = []
var _meshes: Array[MeshInstance3D] = []
var _triangles: Array[TriangleMesh] = []
var _probe: float = 8.0


func setup(plant: Node3D, target: Node3D, probe: float) -> void:
	_plant = plant
	_target = target
	_probe = probe
	_terrains.clear()
	_meshes.clear()
	_triangles.clear()
	var root: Node = target if target != null else plant.get_tree().edited_scene_root if Engine.is_editor_hint() else plant.get_tree().current_scene
	if root != null:
		_collect(root, target != null)


func sample(world_position: Vector3) -> Dictionary:
	var top: Vector3 = Vector3(world_position.x, _plant.global_position.y + _probe, world_position.z)
	var bottom: Vector3 = top - Vector3.UP * _probe * 2.0
	var best: Dictionary = {}
	for terrain: Node in _terrains:
		var data: Object = terrain.get("data") as Object
		if data == null or not data.has_method("get_height"):
			continue
		var height: float = float(data.call("get_height", world_position))
		if is_finite(height) and height <= top.y and height >= bottom.y:
			best = _higher(best, {"position": Vector3(world_position.x, height, world_position.z)})
	for i: int in _meshes.size():
		var mesh: MeshInstance3D = _meshes[i]
		var hit: Dictionary = _triangles[i].intersect_segment(mesh.to_local(top), mesh.to_local(bottom))
		if not hit.is_empty():
			hit["position"] = mesh.to_global(hit["position"])
			best = _higher(best, hit)
	if not Engine.is_editor_hint() and _target == null:
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(top, bottom, World.LAYER_WORLD)
		query.collide_with_areas = false
		best = _higher(best, _plant.get_world_3d().direct_space_state.intersect_ray(query))
	return best


func _collect(node: Node, explicit: bool) -> void:
	if node == _plant or node is AnimePlant:
		return
	if node.is_class("Terrain3D"):
		_terrains.append(node)
	if node is MeshInstance3D:
		var mesh: MeshInstance3D = node as MeshInstance3D
		if mesh.mesh != null and mesh.is_visible_in_tree() and (explicit or _is_ground(mesh)):
			var bounds: AABB = mesh.global_transform * mesh.mesh.get_aabb()
			var origin: Vector3 = _plant.global_position
			# Evita construir BVHs de geometria distante.
			if bounds.grow(_probe).has_point(origin):
				var triangle_mesh: TriangleMesh = mesh.mesh.generate_triangle_mesh()
				if triangle_mesh != null:
					_meshes.append(mesh)
					_triangles.append(triangle_mesh)
	for child: Node in node.get_children():
		_collect(child, explicit)


func _is_ground(node: Node) -> bool:
	var ancestor: Node = node
	while ancestor != null:
		if ancestor.is_in_group("anime_plant_ground"):
			return true
		if ancestor is StaticBody3D:
			return ((ancestor as StaticBody3D).collision_layer & World.LAYER_WORLD) != 0
		ancestor = ancestor.get_parent()
	return false


func _higher(first: Dictionary, second: Dictionary) -> Dictionary:
	if second.is_empty():
		return first
	if first.is_empty() or (second["position"] as Vector3).y > (first["position"] as Vector3).y:
		return second
	return first

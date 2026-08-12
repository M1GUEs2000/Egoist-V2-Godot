@tool
extends Node3D

const BLADE_WIDTH: float = 0.615
const BLADE_HEIGHT: float = 0.955

func _ready() -> void:
	if not Engine.is_editor_hint():
		return
	var grass: MeshInstance3D = get_node_or_null("GrassLOD0") as MeshInstance3D
	if grass == null:
		return
	var half_width: float = BLADE_WIDTH * 0.5
	var vertices := PackedVector3Array([
		Vector3(-half_width, 0.0, 0.0),
		Vector3(half_width, 0.0, 0.0),
		Vector3(half_width, BLADE_HEIGHT, 0.0),
		Vector3(-half_width, BLADE_HEIGHT, 0.0),
		Vector3(0.0, 0.0, -half_width),
		Vector3(0.0, 0.0, half_width),
		Vector3(0.0, BLADE_HEIGHT, half_width),
		Vector3(0.0, BLADE_HEIGHT, -half_width),
	])
	var uvs := PackedVector2Array([
		Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0),
		Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0),
	])
	var indices := PackedInt32Array([0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var cross_mesh := ArrayMesh.new()
	cross_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	grass.mesh = cross_mesh

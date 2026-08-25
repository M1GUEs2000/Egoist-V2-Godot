class_name ActivationPointer
extends Node3D
## Flecha temporal que nace sobre el jugador y apunta a un objetivo activado.
## Es feedback de mundo: no toma control de la cámara ni tapa la ejecución.

const ARROW_LENGTH := 3.5
const ARROW_HEAD_LENGTH := 1.0
const ARROW_SHAFT_HALF_WIDTH := 0.16
const ARROW_HEAD_HALF_WIDTH := 0.48
const ORIGIN_HEIGHT := 2.2
const FADE_OUT_DURATION := 0.35

var _origin: Node3D
var _target: Node3D
var _remaining := 0.0
var _color := Color.WHITE

var _mesh: ImmediateMesh
var _material: StandardMaterial3D
var _instance: MeshInstance3D


func setup(origin: Node3D, target: Node3D, color: Color, duration: float) -> void:
	_origin = origin
	_target = target
	_color = color
	_remaining = maxf(0.01, duration)


func _ready() -> void:
	top_level = true
	_mesh = ImmediateMesh.new()
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.no_depth_test = true
	_material.emission_enabled = true
	_instance = MeshInstance3D.new()
	_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_instance.mesh = _mesh
	_instance.material_override = _material
	add_child(_instance)
	_build_arrow_mesh()
	_update_arrow()


func _process(delta: float) -> void:
	_remaining -= delta
	if _remaining <= 0.0 or not is_instance_valid(_origin) or not is_instance_valid(_target):
		queue_free()
		return
	_update_arrow()


func _build_arrow_mesh() -> void:
	var shaft_end := -ARROW_LENGTH + ARROW_HEAD_LENGTH
	var left := Vector3(-ARROW_SHAFT_HALF_WIDTH, 0.0, 0.0)
	var right := Vector3(ARROW_SHAFT_HALF_WIDTH, 0.0, 0.0)
	var end_left := Vector3(-ARROW_SHAFT_HALF_WIDTH, 0.0, shaft_end)
	var end_right := Vector3(ARROW_SHAFT_HALF_WIDTH, 0.0, shaft_end)
	var head_left := Vector3(-ARROW_HEAD_HALF_WIDTH, 0.0, shaft_end)
	var head_right := Vector3(ARROW_HEAD_HALF_WIDTH, 0.0, shaft_end)
	var tip := Vector3(0.0, 0.0, -ARROW_LENGTH)

	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_triangle(left, right, end_right)
	_add_triangle(left, end_right, end_left)
	_add_triangle(head_left, head_right, tip)
	_mesh.surface_end()
	_mesh.surface_set_material(0, _material)


func _update_arrow() -> void:
	var direction := _target.global_position - _origin.global_position
	direction.y = 0.0
	if direction.length_squared() <= 0.0001:
		direction = -_origin.global_transform.basis.z
		direction.y = 0.0
	if direction.length_squared() <= 0.0001:
		direction = Vector3.FORWARD

	global_position = _origin.global_position + Vector3.UP * ORIGIN_HEIGHT
	look_at(global_position + direction, Vector3.UP)
	var alpha := minf(1.0, _remaining / FADE_OUT_DURATION)
	var fade_color := _color
	fade_color.a = alpha
	_material.albedo_color = fade_color
	_material.emission = _color
	_material.emission_energy_multiplier = 3.0 * alpha


func _add_triangle(a: Vector3, b: Vector3, c: Vector3) -> void:
	_mesh.surface_add_vertex(a)
	_mesh.surface_add_vertex(b)
	_mesh.surface_add_vertex(c)

extends MeshInstance3D
## Dibuja las consultas reales de los ataques en coordenadas del mundo.

const PROBE_COLOR := Color(0.15, 0.75, 1.0)
const CONTACT_COLOR := Color(1.0, 0.8, 0.2)
const HOLD_MSEC := 550

static var enabled := false

var _lines := ImmediateMesh.new()
var _sphere_vertices: PackedVector3Array
var _swept_sphere := CapsuleShape3D.new()
var _writing := false
var _hide_at := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	top_level = true
	global_transform = Transform3D.IDENTITY
	mesh = _lines
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.no_depth_test = true
	material.vertex_color_use_as_albedo = true
	material_override = material
	var unit_sphere := SphereShape3D.new()
	unit_sphere.radius = 1.0
	_sphere_vertices = _wireframe_vertices(unit_sphere)
	hide()
	set_process(false)

func _process(_delta: float) -> void:
	if not enabled or Time.get_ticks_msec() >= _hide_at:
		hide()
		set_process(false)

func begin_capture() -> void:
	_lines.clear_surfaces()

func add_segment(from: Vector3, to: Vector3, contact: bool) -> void:
	_add_vertex(from, contact)
	_add_vertex(to, contact)

func add_shape(shape: Shape3D, pose: Transform3D, contact: bool) -> void:
	var vertices := _sphere_vertices if shape is SphereShape3D else _wireframe_vertices(shape)
	if shape is SphereShape3D:
		pose = pose.scaled_local(Vector3.ONE * (shape as SphereShape3D).radius)
	for vertex in vertices:
		_add_vertex(pose * vertex, contact)

func add_sphere_sweep(sphere: SphereShape3D, from: Vector3, to: Vector3, contact: bool) -> void:
	var motion := to - from
	if motion.is_zero_approx():
		add_shape(sphere, Transform3D(Basis.IDENTITY, from), contact)
		return
	_swept_sphere.radius = sphere.radius
	_swept_sphere.height = motion.length() + 2.0 * sphere.radius
	var pose := Transform3D(Basis(Quaternion(Vector3.UP, motion.normalized())), (from + to) * 0.5)
	add_shape(_swept_sphere, pose, contact)
	add_segment(from, to, contact)

func end_capture() -> void:
	if not _writing:
		return
	_lines.surface_end()
	_writing = false
	_hide_at = Time.get_ticks_msec() + HOLD_MSEC
	show()
	set_process(true)

func _add_vertex(vertex: Vector3, contact: bool) -> void:
	if not _writing:
		_lines.surface_begin(Mesh.PRIMITIVE_LINES)
		_writing = true
	_lines.surface_set_color(CONTACT_COLOR if contact else PROBE_COLOR)
	_lines.surface_add_vertex(vertex)

func _wireframe_vertices(shape: Shape3D) -> PackedVector3Array:
	var wire := Hitbox.wireframe_mesh(shape)
	if wire == null:
		return PackedVector3Array()
	return wire.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]

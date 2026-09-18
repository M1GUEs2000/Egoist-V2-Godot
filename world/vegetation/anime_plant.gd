@tool
class_name AnimePlant extends Node3D
## Planta parametrica. Receta editable + mallas generadas compartibles + raices por emplazamiento.
## Regenerar cambia geometria; la paleta responde al Resource.changed sin tocar vertices.

## Receta. Hacer unico para editar una variante sin afectar otras plantas que la compartan.
@export var tuning: AnimePlantTuning:
	set(value):
		if tuning != null and tuning.changed.is_connected(_update_materials):
			tuning.changed.disconnect(_update_materials)
		tuning = value
		if tuning != null and not tuning.changed.is_connected(_update_materials):
			tuning.changed.connect(_update_materials)
		if is_node_ready():
			_update_materials()
## Opcional: Terrain3D, MeshInstance3D o padre de mallas. Vacio busca Terrain3D/suelo con colision.
@export_node_path("Node3D") var ground_path: NodePath
@export_tool_button("Regenerar planta", "Reload") var regenerate_button: Callable = regenerate
@export_tool_button("Ajustar raices al suelo", "Snap") var ground_button: Callable = request_ground_fit
## Mallas horneadas para reutilizar geometria al cargar. El boton Regenerar las reemplaza.
@export_storage var trunk_mesh: ArrayMesh
@export_storage var leaves_mesh: ArrayMesh
@export_storage var root_radius: float = 0.49
@export_storage var triangle_count: int = 0
@export_storage var leaf_count: int = 0

const SHADER: Shader = preload("res://world/vegetation/anime_plant.gdshader")

var ground_status: String = "Sin comprobar"
var root_surface_points: PackedVector3Array = PackedVector3Array()
var _trunk: MeshInstance3D
var _leaves: MeshInstance3D
var _roots: MeshInstance3D
var _bark_material: ShaderMaterial
var _leaf_material: ShaderMaterial
var _ground_pending: bool = false
var _snapping: bool = false


func _ready() -> void:
	set_notify_transform(true)
	set_physics_process(false)
	if tuning == null:
		tuning = AnimePlantTuning.new()
	_ensure_nodes()
	if trunk_mesh == null or leaves_mesh == null:
		regenerate()
	else:
		_trunk.mesh = trunk_mesh
		_leaves.mesh = leaves_mesh
		_update_materials()
		request_ground_fit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and is_node_ready() and not _snapping:
		request_ground_fit()


func _physics_process(_delta: float) -> void:
	set_physics_process(false)
	_ground_pending = false
	fit_ground()


func regenerate() -> void:
	if not is_inside_tree() or tuning == null:
		return
	_ensure_nodes()
	var built: Dictionary = AnimePlantBuilder.build(tuning)
	trunk_mesh = built["trunk"]
	leaves_mesh = built["leaves"]
	root_radius = built["root_radius"]
	triangle_count = built["triangles"]
	leaf_count = built["leaf_count"]
	_trunk.mesh = trunk_mesh
	_leaves.mesh = leaves_mesh
	_update_materials()
	request_ground_fit()


func request_ground_fit() -> void:
	if not is_inside_tree() or _ground_pending:
		return
	_ground_pending = true
	if Engine.is_editor_hint():
		_fit_editor.call_deferred()
	else:
		set_physics_process(true)


func fit_ground() -> void:
	if tuning == null or not is_instance_valid(_roots):
		return
	root_surface_points.clear()
	_roots.mesh = null
	if not tuning.follow_ground:
		ground_status = "Adaptacion desactivada; raices ocultas"
		update_configuration_warnings()
		return
	var target: Node3D = get_node_or_null(ground_path) as Node3D if not ground_path.is_empty() else null
	var ground: AnimePlantGround = AnimePlantGround.new()
	ground.setup(self, target, tuning.ground_probe)
	var base: Dictionary = ground.sample(global_position)
	if base.is_empty():
		ground_status = "Sin suelo bajo la base: raices ocultas. Asigna Ground Path o colision de mundo."
		update_configuration_warnings()
		return
	_snapping = true
	var new_position: Vector3 = global_position
	new_position.y = (base["position"] as Vector3).y - tuning.ground_sink
	if not is_equal_approx(global_position.y, new_position.y):
		global_position = new_position
	_snapping = false
	var geometry: AnimePlantBuilder.Geometry = AnimePlantBuilder.Geometry.new()
	var root_total: int = 0
	var steps: int = maxi(2, ceili(tuning.root_length / tuning.root_step))
	for root_index: int in tuning.root_count:
		var angle: float = root_index * TAU / maxi(1, tuning.root_count) + 0.2
		var along: Vector3 = Vector3(cos(angle), 0, sin(angle))
		var across: Vector3 = Vector3(-sin(angle), 0, cos(angle))
		var rings: Array[PackedVector3Array] = []
		var previous_height: float = (base["position"] as Vector3).y
		for step: int in range(steps + 1):
			var t: float = float(step) / steps
			var distance: float = lerpf(root_radius * 0.15, maxf(root_radius * 1.6, tuning.root_length), t)
			var center: Vector3 = along * distance
			var width: float = lerpf(root_radius * 0.55, 0.015, t)
			var center_hit: Dictionary = ground.sample(to_global(center))
			if center_hit.is_empty():
				break
			var height: float = (center_hit["position"] as Vector3).y
			if absf(height - previous_height) > tuning.root_max_step:
				break
			var ring: PackedVector3Array = PackedVector3Array()
			var contact_points: PackedVector3Array = PackedVector3Array()
			for side: int in 7:
				var theta: float = float(side) * PI / 6.0
				var probe: Vector3 = to_global(center + across * cos(theta) * width)
				var hit: Dictionary = ground.sample(probe)
				if hit.is_empty() or absf((hit["position"] as Vector3).y - height) > tuning.root_max_step:
					ring.clear()
					break
				var surface: Vector3 = hit["position"]
				contact_points.append(surface)
				# Se adapta tambien a los lados: no queda una arista suspendida en las pendientes.
				var vertex: Vector3 = to_local(surface)
				vertex.y += sin(theta) * width * 0.7 - 0.035
				ring.append(vertex)
			if ring.is_empty():
				break
			rings.append(ring)
			root_surface_points.append_array(contact_points)
			previous_height = height
		if rings.size() < 2:
			continue
		root_total += 1
		for r: int in range(rings.size() - 1):
			for side: int in 6:
				var a: Vector3 = rings[r][side]
				var b: Vector3 = rings[r][side + 1]
				var c: Vector3 = rings[r + 1][side + 1]
				var normal: Vector3 = (b - a).cross(c - a).normalized()
				if normal.y < 0.0:
					normal = -normal
				geometry.polygon(PackedVector3Array([a, b, c, rings[r + 1][side]]), normal, 0.96)
	_roots.mesh = geometry.mesh()
	ground_status = "%d/%d raices adaptadas; %d muestras de suelo" % [root_total, tuning.root_count, root_surface_points.size()]
	update_configuration_warnings()


func _get_configuration_warnings() -> PackedStringArray:
	if ground_status.begins_with("Sin suelo"):
		return PackedStringArray([ground_status])
	return PackedStringArray()


func _fit_editor() -> void:
	_ground_pending = false
	if is_inside_tree():
		fit_ground()


func _ensure_nodes() -> void:
	if is_instance_valid(_trunk):
		return
	_trunk = _mesh_node("Tronco")
	_leaves = _mesh_node("Hojas")
	_roots = _mesh_node("Raices")
	_bark_material = ShaderMaterial.new()
	_bark_material.shader = SHADER
	_leaf_material = ShaderMaterial.new()
	_leaf_material.shader = SHADER
	_trunk.material_override = _bark_material
	_roots.material_override = _bark_material
	_leaves.material_override = _leaf_material


func _mesh_node(node_name: String) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = node_name
	add_child(node, false, Node.INTERNAL_MODE_BACK)
	return node


func _update_materials() -> void:
	if tuning == null or _leaf_material == null:
		return
	for material: ShaderMaterial in [_bark_material, _leaf_material]:
		material.set_shader_parameter("light_threshold", tuning.light_threshold)
		material.set_shader_parameter("light_softness", tuning.light_softness)
		material.set_shader_parameter("shadow_color", tuning.shadow_color)
		material.set_shader_parameter("highlight_color", tuning.highlight_color)
	# En Blender la corteza usa su propia rampa, independiente de los tintes del follaje.
	_bark_material.set_shader_parameter("shadow_color", Color(0.24, 0.42, 0.38).linear_to_srgb())
	_bark_material.set_shader_parameter("highlight_color", Color(1.0, 1.0, 0.86).linear_to_srgb())
	_bark_material.set_shader_parameter("light_threshold", 0.475)
	_bark_material.set_shader_parameter("light_softness", 0.325)
	_leaf_material.set_shader_parameter("bottom_color", tuning.leaf_bottom)
	_leaf_material.set_shader_parameter("top_color", tuning.leaf_top)
	_bark_material.set_shader_parameter("bottom_color", tuning.bark_bottom)
	_bark_material.set_shader_parameter("top_color", tuning.bark_top)
	for node: MeshInstance3D in [_trunk, _leaves, _roots]:
		node.visibility_range_end = tuning.view_distance

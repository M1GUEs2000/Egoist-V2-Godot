@tool
class_name TerrainGrass extends ProceduralGrass
## Adapta el campo GPU a Terrain3D. CPU: sectores y mascara de ruinas. GPU: cada raiz y su altura.

## Terreno que aporta mapas, altura, huecos y colision que debe excluirse de la mascara.
@export_node_path("Terrain3D") var terrain_path: NodePath = ^"../Terrain3D"

const GROUND_SHADER: Shader = preload("res://visual/terrain_grass/terrain_ground.gdshader")
const TUFT_MESH: ArrayMesh = preload("res://visual/terrain_grass/grass_tuft.obj")
## Los uniforms de ShaderMaterial no garantizan Resource.changed. Comprobarlos a 10 Hz
## permite editar el material directamente sin enviar parametros iguales cada frame.
const GROUND_SYNC_INTERVAL: float = 0.1

var terrain: Terrain3D

var _terrain_data: Terrain3DData
var _filling_sector: Node3D
var _ground_uniforms: Array[StringName] = []
var _ground_sync_left: float = 0.0

func _process(delta: float) -> void:
	super(delta)
	_ground_sync_left -= delta
	if _ground_sync_left <= 0.0:
		_ground_sync_left = GROUND_SYNC_INTERVAL
		refresh_ground_palette()

func _ready() -> void:
	terrain = get_node_or_null(terrain_path) as Terrain3D
	if terrain != null:
		_terrain_data = terrain.data
		if _terrain_data != null:
			_terrain_data.maps_changed.connect(_queue_rebuild)
			_terrain_data.maps_edited.connect(_on_terrain_edited)
	super()

func _exit_tree() -> void:
	if is_instance_valid(_terrain_data):
		if _terrain_data.maps_changed.is_connected(_queue_rebuild):
			_terrain_data.maps_changed.disconnect(_queue_rebuild)
		if _terrain_data.maps_edited.is_connected(_on_terrain_edited):
			_terrain_data.maps_edited.disconnect(_on_terrain_edited)

func _rebuild() -> void:
	if terrain == null:
		terrain = get_node_or_null(terrain_path) as Terrain3D
	var settings: TerrainGrassTuning = procedural_tuning as TerrainGrassTuning
	if settings == null or terrain == null or terrain.data == null or terrain.data.get_region_count() == 0:
		_rebuild_pending = false
		return
	# Una ventana acotada; cualquier otra region se cubre al viajar, sin guardar transforms por hoja.
	area = ceilf(settings.coverage_radius / SECTOR_SIZE) * SECTOR_SIZE * 2.0 + SECTOR_SIZE
	count = roundi(area * area * settings.density)
	blade_size = settings.tuft_size
	view_distance = settings.coverage_radius
	view_fade = settings.end_transition
	follow_player = true
	clump_threshold = 0.0
	clump_softness = 0.0
	clump_height_gain = 0.0
	ground_bounds = Rect2()
	super()

func _push_tuning() -> void:
	super()
	var settings: TerrainGrassTuning = procedural_tuning as TerrainGrassTuning
	blade_material.set_shader_parameter(&"terrain_enabled", true)
	blade_material.set_shader_parameter(&"terrain_vertex_spacing", terrain.vertex_spacing)
	blade_material.set_shader_parameter(&"terrain_region_size", terrain.region_size)
	blade_material.set_shader_parameter(&"terrain_region_map", terrain.data.get_region_map())
	blade_material.set_shader_parameter(&"terrain_slope_cos", _grass_slope_cos())
	blade_material.set_shader_parameter(&"terrain_root_offset", settings.root_offset)
	blade_material.set_shader_parameter(&"fade_end", settings.coverage_radius)
	# Los mapas son RID de Texture2DArray administrados por Terrain3D, no copias CPU.
	RenderingServer.material_set_param(blade_material.get_rid(), &"terrain_height_maps", terrain.data.get_height_maps_rid())
	RenderingServer.material_set_param(blade_material.get_rid(), &"terrain_control_maps", terrain.data.get_control_maps_rid())
	_sync_ground_palette()

func _build_ribbon(_segments: int) -> ArrayMesh:
	# Las tres tarjetas aprobadas comparten un solo draw; los LOD reducen cantidad.
	return TUFT_MESH

func _sync_ground_palette() -> void:
	# Desactivar el debug ANTES de cambiar shader: el addon inyecta codigo de checker
	# que asume variables del shader estandar mientras se cambia el override.
	if terrain.show_checkered:
		terrain.show_checkered = false
	if terrain.material.show_checkered:
		terrain.material.show_checkered = false
	if terrain.material.shader_override != GROUND_SHADER:
		terrain.material.shader_override = GROUND_SHADER
	if not terrain.material.shader_override_enabled:
		terrain.material.shader_override_enabled = true
	# Una sola paleta: copiar tambien escalas/umbrales evita parches corridos entre piso y matas.
	if _ground_uniforms.is_empty():
		for uniform: Dictionary in GROUND_SHADER.get_shader_uniform_list():
			var uniform_name: StringName = StringName(uniform.name)
			var label: String = str(uniform_name)
			if label.begins_with("albedo") or label.begins_with("dead_albedo") or label.begins_with("shade_") or label.begins_with("burn_") or uniform_name in [&"light_model", &"light_steps", &"light_wrap", &"light_color_amount", &"cloud_shadow_strength", &"toon_dither_width", &"light_dither_width", &"point_light_dither"]:
				_ground_uniforms.append(uniform_name)
	for uniform_name: StringName in _ground_uniforms:
		var value: Variant = blade_material.get_shader_parameter(uniform_name)
		if value != null and terrain.material.get_shader_param(uniform_name) != value:
			terrain.material.set_shader_param(uniform_name, value)
	# Al reves que la paleta: la roca del suelo manda sobre donde crece el cesped.
	var slope_cos: float = _grass_slope_cos()
	if not is_equal_approx(float(blade_material.get_shader_parameter(&"terrain_slope_cos")), slope_cos):
		blade_material.set_shader_parameter(&"terrain_slope_cos", slope_cos)

## Coseno de la pendiente maxima del cesped. Donde hay roca no hay cesped y viceversa: el corte
## es la mitad de la franja de roca del suelo (donde la roca pasa del 50 %). Sin roca en el
## material, vale maximum_slope del tuning.
func _grass_slope_cos() -> float:
	var settings: TerrainGrassTuning = procedural_tuning as TerrainGrassTuning
	var fallback: float = cos(deg_to_rad(settings.maximum_slope)) if settings != null else 0.0
	if terrain == null or terrain.material == null:
		return fallback
	var rock_start: Variant = _ground_param(&"rock_slope_start")
	var rock_end: Variant = _ground_param(&"rock_slope_end")
	if rock_start == null or rock_end == null:
		return fallback
	return (float(rock_start) + maxf(float(rock_end), float(rock_start) + 0.001)) * 0.5

## Valor del uniform en el material del suelo; si nadie lo sobreescribio, el default del shader.
func _ground_param(param: StringName) -> Variant:
	var value: Variant = terrain.material.get_shader_param(param)
	if value == null:
		value = RenderingServer.shader_get_parameter_default(GROUND_SHADER.get_rid(), param)
	return value

## Reaplica la paleta desde ControlsV2 sin reconstruir los sectores.
func refresh_ground_palette() -> void:
	if terrain != null and terrain.material != null and blade_material != null:
		_sync_ground_palette()

func _center_cell() -> Vector2i:
	var camera: Camera3D = _terrain_camera()
	if camera == null:
		return Vector2i.ZERO
	var center: Vector3 = to_local(camera.global_position)
	return Vector2i(roundi(center.x / SECTOR_SIZE), roundi(center.z / SECTOR_SIZE))

func _terrain_camera() -> Camera3D:
	for output: Node in get_tree().get_nodes_in_group("camera_output"):
		if output is SubViewport:
			var camera: Camera3D = (output as SubViewport).get_camera_3d()
			if camera != null:
				return camera
	return terrain.get_camera() if terrain != null else get_viewport().get_camera_3d()

func _fill_sector(holder: Node3D, cell: Vector2i) -> void:
	var center: Vector3 = global_transform * Vector3(holder.position.x, 0.0, holder.position.z)
	var height: float = terrain.data.get_height(center)
	holder.position.y = height - global_position.y if is_finite(height) else 0.0
	_filling_sector = holder
	super(holder, cell)
	_filling_sector = null

func _setup_collision_probe() -> void:
	super()
	if _probe_query != null:
		var terrain_body: RID = terrain.get_collision().get_rid()
		if terrain_body.is_valid():
			_probe_query.exclude = [terrain_body]
			_sector_query.exclude = [terrain_body]

func _bake_sector_mask(origin: Vector3, tile: Vector2i) -> void:
	var resolution: int = procedural_tuning.mask_resolution
	var step_size: float = SECTOR_SIZE / float(resolution)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var height_range: Vector2 = terrain.data.get_height_range()
	var has_solid: bool = false
	if _sector_query != null:
		# Prefiltro vertical: el suelo puede estar muy por encima o debajo del origen del nivel.
		_sector_box.size.y = maxf(1.0, absf(height_range.y - height_range.x) + collision_probe_height * 2.0)
		_sector_query.transform = Transform3D(Basis.IDENTITY, Vector3(origin.x + global_position.x, (height_range.x + height_range.y) * 0.5, origin.z + global_position.z))
		has_solid = not space.intersect_shape(_sector_query, 1).is_empty()
		_probe_cylinder.radius = maxf(collision_clearance, 0.01) + step_size * 0.707107
	var lowest: float = INF
	var highest: float = -INF
	var occupied: bool = false
	for y: int in range(resolution):
		for x: int in range(resolution):
			var spot: Vector3 = global_transform * (origin + Vector3((x + 0.5) * step_size - 4.0, 0.0, (y + 0.5) * step_size - 4.0))
			var height: float = terrain.data.get_height(spot)
			var density: float = 0.0
			if is_finite(height):
				lowest = minf(lowest, height)
				highest = maxf(highest, height)
				density = 1.0
				if has_solid:
					spot.y = height
					var local_spot: Vector3 = to_local(spot)
					if _is_blocked(space, local_spot):
						density = 0.0
			occupied = occupied or density > 0.0
			_atlas_image.set_pixel(tile.x * resolution + x, tile.y * resolution + y, Color(density, 1.0, 0.0, 1.0))
	var render: MultiMeshInstance3D = _filling_sector.get_child(0) as MultiMeshInstance3D
	render.visible = occupied
	if occupied:
		var bounds: AABB = _lod_meshes[0].custom_aabb
		var margin: float = maxf(-bounds.position.x - 4.0, terrain.vertex_spacing)
		bounds.position.y = lowest - _filling_sector.global_position.y - margin
		bounds.size.y = highest - lowest + blade_size.y * (1.0 + size_variation) + margin * 2.0
		render.custom_aabb = bounds
		render.visibility_range_end = view_distance + bounds.size.length() * 0.5

func _on_terrain_edited(_area: AABB) -> void:
	_queue_rebuild()

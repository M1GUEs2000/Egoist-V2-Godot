@tool
class_name ProceduralGrass extends StylizedGrass
## Adaptador del sembrador existente: conserva sus paneles, clumps y reciclaje.
## Solo la GPU conoce las posiciones de las briznas: INSTANCE_ID + celda + semilla.
## La CPU mueve sectores y calcula una mascara de colisiones, nunca una consulta por hoja.

## Presupuesto/forma compartidos por los tres LOD. Cambios en vivo reconstruyen el campo.
@export var procedural_tuning: ProceduralGrassTuning:
	set(value):
		if procedural_tuning != null and procedural_tuning.changed.is_connected(_queue_rebuild):
			procedural_tuning.changed.disconnect(_queue_rebuild)
		procedural_tuning = value
		if procedural_tuning != null:
			procedural_tuning.changed.connect(_queue_rebuild)
		_queue_rebuild()

## Solo editor: apagado, el campo no se arma ni se reconstruye al esculpir el terreno (cada trazo
## de Terrain3D lo rearmaba entero). En el juego el cesped sale siempre, marcado o no.
@export var editor_preview: bool = true:
	set(value):
		editor_preview = value
		_queue_rebuild()

var _lod_meshes: Array[MultiMesh] = []
var _atlas_image: Image
var _atlas_texture: ImageTexture
var _atlas_side: int = 1
var _next_slot: int = 0
var _atlas_dirty: bool = false

func _process(delta: float) -> void:
	if _editor_off():
		return
	super(delta)
	if _atlas_dirty:
		_atlas_texture.update(_atlas_image)
		_atlas_dirty = false
	_update_lods()

func _editor_off() -> bool:
	return Engine.is_editor_hint() and not editor_preview

func _rebuild() -> void:
	if _editor_off():
		_rebuild_pending = false
		_lod_meshes.clear()
		_sectors.clear()
		for child: Node in get_children():
			remove_child(child)
			child.queue_free()
		return
	if procedural_tuning == null or blade_material == null:
		_rebuild_pending = false
		return
	_lod_meshes.clear()
	_next_slot = 0
	_atlas_side = _sector_radius() * 2 + 1
	var pixels: int = _atlas_side * procedural_tuning.mask_resolution
	_atlas_image = Image.create_empty(pixels, pixels, false, Image.FORMAT_RGF)
	_atlas_texture = ImageTexture.create_from_image(_atlas_image)
	_push_tuning()
	# Solo tres buffers de instancias para TODO el campo, compartidos entre sectores.
	for lod: int in range(3):
		var instances: MultiMesh = MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = _build_ribbon(maxi(1, procedural_tuning.lod_segments[lod]))
		instances.instance_count = maxi(0, roundi(_tufts_per_sector() * procedural_tuning.lod_density[lod]))
		var buffer: PackedFloat32Array = PackedFloat32Array()
		buffer.resize(instances.instance_count * 12)
		for index: int in range(instances.instance_count):
			buffer[index * 12] = 1.0
			buffer[index * 12 + 5] = 1.0
			buffer[index * 12 + 10] = 1.0
		instances.buffer = buffer
		# Incluye toda la curva, empuje, ancho de canto y viento maximos (no solo las raices).
		var height: float = maxf(blade_size.y, 0.01) * (1.0 + size_variation)
		var width: float = maxf(blade_size.x, 0.01) * procedural_tuning.width_ratio * (1.0 + size_variation)
		var wind: float = absf(float(blade_material.get_shader_parameter(&"wind_strength")))
		var push: float = absf(float(blade_material.get_shader_parameter(&"player_strength")))
		var reach: float = height * procedural_tuning.lean + wind + push + procedural_tuning.bob_strength
		reach += width * procedural_tuning.max_width * procedural_tuning.distant_width
		instances.custom_aabb = AABB(Vector3(-4.0 - reach, -reach, -4.0 - reach), Vector3(8.0 + 2.0 * reach, height + 2.0 * reach, 8.0 + 2.0 * reach))
		_lod_meshes.append(instances)
	super()
	_atlas_texture.update(_atlas_image)
	_atlas_dirty = false
	_update_lods()

func _push_tuning() -> void:
	var params: Dictionary[StringName, Variant] = {
		&"field_mask": _atlas_texture,
		&"field_seed": random_seed,
		&"blade_dimensions": Vector2(blade_size.x * procedural_tuning.width_ratio, blade_size.y),
		&"blade_variation": size_variation,
		&"blade_lean": procedural_tuning.lean,
		&"edge_width": procedural_tuning.edge_width,
		&"max_width": procedural_tuning.max_width,
		&"distant_width": procedural_tuning.distant_width,
		&"lod_distances": procedural_tuning.lod_distances,
		&"lod_transition": procedural_tuning.lod_transition,
		&"lod_counts": Vector2(roundi(_tufts_per_sector() * procedural_tuning.lod_density.y), roundi(_tufts_per_sector() * procedural_tuning.lod_density.z)),
		&"bob_strength": procedural_tuning.bob_strength,
		&"bob_speed": procedural_tuning.bob_speed,
		&"gust_power": procedural_tuning.gust_power,
		&"sector_fade": view_fade,
	}
	for param: StringName in params:
		blade_material.set_shader_parameter(param, params[param])

func _fill_sector(holder: Node3D, _cell: Vector2i) -> void:
	if not holder.has_meta(&"mask_slot"):
		holder.set_meta(&"mask_slot", _next_slot)
		_next_slot += 1
	var slot: int = int(holder.get_meta(&"mask_slot"))
	var render: MultiMeshInstance3D = _sector_slot(holder, 0)
	var root: Vector3 = holder.global_position
	render.set_instance_shader_parameter(&"sector_origin", root)
	var tile: Vector2i = Vector2i(slot % _atlas_side, floori(float(slot) / float(_atlas_side)))
	render.set_instance_shader_parameter(&"mask_tile", Vector3(float(tile.x), float(tile.y), float(_atlas_side)))
	_bake_sector_mask(holder.position, tile)
	_atlas_dirty = true

func _sector_slot(holder: Node3D, _slot: int) -> MultiMeshInstance3D:
	if holder.get_child_count() > 0:
		return holder.get_child(0) as MultiMeshInstance3D
	var render: MultiMeshInstance3D = MultiMeshInstance3D.new()
	render.name = "BriznasGPU"
	render.multimesh = _lod_meshes[0]
	render.material_override = blade_material
	render.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if blades_cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# El shader achica las puntas al limite. No se usa FADE_SELF/transparencia del motor.
	render.visibility_range_end = view_distance + _lod_meshes[0].custom_aabb.size.length() * 0.5 if view_distance > 0.0 else 0.0
	render.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	holder.add_child(render)
	return render

func _update_lods() -> void:
	if _lod_meshes.size() != 3 or not is_inside_tree():
		return
	var camera: Camera3D = get_viewport().get_camera_3d()
	# Con PixelArtViewport la camara del viewport raiz se desactiva. La salida real
	# esta en el grupo que registra PixelArtViewport; sus distancias deben mandar.
	if camera == null:
		for output: Node in get_tree().get_nodes_in_group("camera_output"):
			if output is SubViewport:
				camera = (output as SubViewport).get_camera_3d()
				if camera != null:
					break
	if camera == null:
		return
	for holder: Node3D in _sectors.values():
		var render: MultiMeshInstance3D = holder.get_child(0) as MultiMeshInstance3D
		var bounds: AABB = render.custom_aabb if render.custom_aabb.size != Vector3.ZERO else render.multimesh.custom_aabb
		var camera_local: Vector3 = holder.to_local(camera.global_position)
		# Cambiar buffer solo cuando TODO el sector ya cruzo el umbral. El shader
		# desvanece cada mechon por su distancia real, evitando escalones cuadrados.
		var nearest: Vector3 = camera_local.clamp(bounds.position, bounds.end)
		var distance_to_camera: float = camera_local.distance_to(nearest)
		var lod: int = 0 if distance_to_camera < procedural_tuning.lod_distances.x else (1 if distance_to_camera < procedural_tuning.lod_distances.y else 2)
		if render.multimesh != _lod_meshes[lod]:
			render.multimesh = _lod_meshes[lod]

func _setup_collision_probe() -> void:
	super()
	if _sector_box != null and procedural_tuning != null:
		var margin: float = SECTOR_SIZE / float(procedural_tuning.mask_resolution) * 1.414214
		_sector_box.size += Vector3(margin, 0.0, margin)

func _bake_sector_mask(origin: Vector3, tile: Vector2i) -> void:
	var resolution: int = procedural_tuning.mask_resolution
	var step_size: float = SECTOR_SIZE / float(resolution)
	var carve_space: PhysicsDirectSpaceState3D = null
	if _probe_query != null and _sector_has_solid(origin):
		carve_space = get_world_3d().direct_space_state
		# Cubre el texel completo: una pared fina no puede caer entre muestras.
		_probe_cylinder.radius = maxf(collision_clearance, 0.01) + step_size * 0.707107
	for y: int in range(resolution):
		for x: int in range(resolution):
			var spot: Vector3 = origin + Vector3((x + 0.5) * step_size - 4.0, 0.0, (y + 0.5) * step_size - 4.0)
			var clump: float = _clump_noise.get_noise_2d(spot.x, spot.z) * 0.5 + 0.5
			var density: float = smoothstep(clump_threshold - clump_softness, clump_threshold + clump_softness, clump) if clump_softness > 0.0 else (1.0 if clump >= clump_threshold else 0.0)
			var height_scale: float = lerpf(1.0 - clump_height_gain, 1.0, density)
			if _mask_image != null:
				density *= _mask_density(spot)
			if ground_bounds.has_area() and not ground_bounds.has_point(Vector2(spot.x, spot.z)):
				density = 0.0
			if density > 0.0 and carve_space != null and _is_blocked(carve_space, spot):
				density = 0.0
			_atlas_image.set_pixel(tile.x * resolution + x, tile.y * resolution + y, Color(density, height_scale, 0.0, 1.0))

func _build_ribbon(segments: int) -> ArrayMesh:
	var vertices: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var indices: PackedInt32Array = PackedInt32Array()
	for row: int in range(segments + 1):
		var t: float = float(row) / float(segments)
		for side: int in range(2):
			vertices.append(Vector3(float(side) - 0.5, t, 0.0))
			uvs.append(Vector2(float(side), 1.0 - t))
			normals.append(Vector3.UP)
	for row: int in range(segments):
		var index: int = row * 2
		indices.append_array(PackedInt32Array([index, index + 1, index + 2, index + 1, index + 3, index + 2]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

@tool
class_name RainVfx
extends Node3D

## Lluvia 3D con particulas GPU basada en la tecnica de Watt Interactive (Godot 4):
## GPUParticles3D con trails en espacio mundo (local_coords = false), RibbonTrailMesh
## con curva de gota y textura radial suave generada por codigo, siguiendo la camara.

const _COLLISION_RECENTER_DISTANCE_SQ: float = 16.0

@export var rain_enabled: bool = false:
	set(value):
		rain_enabled = value
		if not _suppress_apply:
			_apply_cached_settings()

@export_range(1, 20000, 1) var rain_amount: int = 1000:
	set(value):
		rain_amount = maxi(value, 1)
		if not _suppress_apply:
			_apply_cached_settings()

@export var rain_area_size: Vector3 = Vector3(30.0, 4.0, 30.0):
	set(value):
		rain_area_size = Vector3(maxf(value.x, 1.0), maxf(value.y, 0.2), maxf(value.z, 1.0))
		if not _suppress_apply:
			_apply_cached_settings()

@export_range(1.0, 80.0, 0.5) var rain_height_offset: float = 16.0:
	set(value):
		rain_height_offset = maxf(value, 1.0)
		if not _suppress_apply:
			_apply_cached_settings()

@export_range(1.0, 80.0, 0.5) var rain_fall_speed: float = 22.0:
	set(value):
		rain_fall_speed = maxf(value, 1.0)
		if not _suppress_apply:
			_apply_cached_settings()

@export var rain_wind_tilt: Vector2 = Vector2.ZERO:
	set(value):
		rain_wind_tilt = value
		if not _suppress_apply:
			_apply_cached_settings()

@export_range(0.005, 0.5, 0.005) var rain_drop_width: float = 0.06:
	set(value):
		rain_drop_width = maxf(value, 0.005)
		if not _suppress_apply:
			_apply_cached_settings()

@export_range(0.01, 1.0, 0.01) var rain_trail_lifetime: float = 0.1:
	set(value):
		rain_trail_lifetime = clampf(value, 0.01, 1.0)
		if not _suppress_apply:
			_apply_cached_settings()

@export var rain_color: Color = Color(0.82, 0.88, 0.94, 0.65):
	set(value):
		rain_color = value
		if not _suppress_apply:
			_apply_cached_settings()

@export var rain_collision_enabled: bool = true:
	set(value):
		rain_collision_enabled = value
		if not _suppress_apply:
			_apply_cached_settings()

var _particles: GPUParticles3D = null
var _collision_heightfield: GPUParticlesCollisionHeightField3D = null
var _process_material: ParticleProcessMaterial = null
var _trail_mesh: RibbonTrailMesh = null
var _trail_material: StandardMaterial3D = null
var _last_collision_anchor: Vector3 = Vector3(INF, INF, INF)
var _suppress_apply: bool = false


func _ready() -> void:
	_ensure_nodes()
	_ensure_resources()
	_apply_cached_settings()
	_update_emitter_position(true)


func _process(_delta: float) -> void:
	if _particles == null or not _particles.emitting:
		return
	_update_emitter_position(false)


func apply_settings(
		enabled: bool,
		amount: int,
		area_size: Vector3,
		height_offset: float,
		fall_speed: float,
		wind_tilt: Vector2,
		drop_width: float,
		trail_lifetime: float,
		color: Color,
		collision_enabled: bool
) -> void:
	_suppress_apply = true
	rain_enabled = enabled
	rain_amount = maxi(amount, 1)
	rain_area_size = Vector3(maxf(area_size.x, 1.0), maxf(area_size.y, 0.2), maxf(area_size.z, 1.0))
	rain_height_offset = maxf(height_offset, 1.0)
	rain_fall_speed = maxf(fall_speed, 1.0)
	rain_wind_tilt = wind_tilt
	rain_drop_width = maxf(drop_width, 0.005)
	rain_trail_lifetime = clampf(trail_lifetime, 0.01, 1.0)
	rain_color = color
	rain_collision_enabled = collision_enabled
	_suppress_apply = false
	_apply_cached_settings()
	if rain_enabled:
		_update_emitter_position(true)


func _ensure_nodes() -> void:
	if _particles == null:
		_particles = get_node_or_null("RainParticles") as GPUParticles3D
	if _particles == null:
		_particles = GPUParticles3D.new()
		_particles.name = "RainParticles"
		add_child(_particles)

	if _collision_heightfield == null:
		_collision_heightfield = get_node_or_null("RainCollisionHeightField") as GPUParticlesCollisionHeightField3D
	if _collision_heightfield == null:
		_collision_heightfield = GPUParticlesCollisionHeightField3D.new()
		_collision_heightfield.name = "RainCollisionHeightField"
		add_child(_collision_heightfield)


func _ensure_resources() -> void:
	if _particles == null:
		return

	if _process_material == null:
		_process_material = _particles.process_material as ParticleProcessMaterial
	if _process_material == null:
		_process_material = ParticleProcessMaterial.new()
		_particles.process_material = _process_material

	_process_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_process_material.spread = 5.0
	_process_material.gravity = Vector3.ZERO
	_process_material.collision_bounce = 0.0
	_process_material.collision_friction = 1.0

	if _trail_mesh == null:
		_trail_mesh = _particles.draw_pass_1 as RibbonTrailMesh
	if _trail_mesh == null:
		_trail_mesh = RibbonTrailMesh.new()
		_particles.draw_pass_1 = _trail_mesh

	_trail_mesh.shape = RibbonTrailMesh.SHAPE_CROSS
	_trail_mesh.sections = 5
	_trail_mesh.section_length = 0.2
	_trail_mesh.section_segments = 3
	if _trail_mesh.curve == null:
		_trail_mesh.curve = _build_raindrop_curve()

	if _trail_material == null:
		_trail_material = _trail_mesh.material as StandardMaterial3D
	if _trail_material == null:
		_trail_material = StandardMaterial3D.new()
		_trail_mesh.material = _trail_material

	_trail_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trail_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trail_material.vertex_color_use_as_albedo = true
	_trail_material.use_particle_trails = true
	_trail_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if _trail_material.albedo_texture == null:
		_trail_material.albedo_texture = _build_soft_circle_texture()

	_particles.local_coords = false
	_particles.trail_enabled = true
	_particles.randomness = 0.35
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if _collision_heightfield != null:
		_collision_heightfield.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512
		_collision_heightfield.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
		_collision_heightfield.follow_camera_enabled = false


func _apply_cached_settings() -> void:
	if not is_inside_tree():
		return

	_ensure_nodes()
	_ensure_resources()
	if _particles == null or _process_material == null or _trail_mesh == null:
		return

	visible = rain_enabled
	_particles.emitting = rain_enabled

	if _particles.amount != rain_amount:
		_particles.amount = rain_amount

	if not is_equal_approx(_particles.trail_lifetime, rain_trail_lifetime):
		_particles.trail_lifetime = rain_trail_lifetime

	var fall_distance: float = rain_height_offset + rain_area_size.y + 12.0
	var target_lifetime: float = clampf(fall_distance / maxf(rain_fall_speed, 1.0), 0.6, 8.0)
	if not is_equal_approx(_particles.lifetime, target_lifetime):
		_particles.lifetime = target_lifetime

	_process_material.emission_box_extents = rain_area_size * 0.5
	var fall_direction: Vector3 = Vector3(rain_wind_tilt.x, -1.0, rain_wind_tilt.y).normalized()
	_process_material.direction = fall_direction
	_process_material.spread = 5.0
	_process_material.initial_velocity_min = rain_fall_speed * 0.95
	_process_material.initial_velocity_max = rain_fall_speed * 1.05
	_process_material.gravity = Vector3.ZERO
	_process_material.color = rain_color
	_process_material.collision_mode = (
		ParticleProcessMaterial.COLLISION_RIGID
		if rain_collision_enabled
		else ParticleProcessMaterial.COLLISION_DISABLED
	)

	_trail_mesh.size = rain_drop_width

	var wind_drift: float = rain_wind_tilt.length() * fall_distance
	var half_x: float = maxf(rain_area_size.x * 0.5 + wind_drift + 12.0, 28.0)
	var half_z: float = maxf(rain_area_size.z * 0.5 + wind_drift + 12.0, 28.0)
	var min_y: float = -(rain_height_offset + rain_area_size.y + 24.0)
	var max_y: float = rain_area_size.y * 0.5 + 10.0
	_particles.visibility_aabb = AABB(
		Vector3(-half_x, min_y, -half_z),
		Vector3(half_x * 2.0, max_y - min_y, half_z * 2.0)
	)

	if _collision_heightfield != null:
		_collision_heightfield.visible = rain_enabled and rain_collision_enabled
		_collision_heightfield.size = Vector3(
			maxf(rain_area_size.x + wind_drift * 2.0 + 16.0, 48.0),
			maxf((rain_height_offset + rain_area_size.y) * 2.5, 64.0),
			maxf(rain_area_size.z + wind_drift * 2.0 + 16.0, 48.0)
		)


func _update_emitter_position(force_collision_sync: bool) -> void:
	if _particles == null or not is_inside_tree():
		return

	var anchor: Vector3 = global_position
	if not Engine.is_editor_hint():
		var viewport: Viewport = get_viewport()
		if viewport != null:
			var cam: Camera3D = viewport.get_camera_3d()
			if cam != null:
				anchor = cam.global_position

	_particles.global_position = anchor + Vector3(0.0, rain_height_offset, 0.0)

	if _collision_heightfield != null and _collision_heightfield.visible:
		var flat_anchor: Vector3 = Vector3(anchor.x, anchor.y, anchor.z)
		if force_collision_sync or flat_anchor.distance_squared_to(_last_collision_anchor) >= _COLLISION_RECENTER_DISTANCE_SQ:
			_collision_heightfield.global_position = flat_anchor
			_last_collision_anchor = flat_anchor


func _build_raindrop_curve() -> Curve:
	var curve: Curve = Curve.new()
	# En RibbonTrailMesh t=0.0 es la cabeza (abajo) y t=1.0 es la cola (arriba).
	curve.add_point(Vector2(0.0, 0.15))
	curve.add_point(Vector2(0.15, 1.0))
	curve.add_point(Vector2(0.45, 0.5))
	curve.add_point(Vector2(1.0, 0.0))
	return curve


func _build_soft_circle_texture() -> GradientTexture2D:
	var gradient: Gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.65),
		Color(1.0, 1.0, 1.0, 0.0),
	])

	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.gradient = gradient
	return tex

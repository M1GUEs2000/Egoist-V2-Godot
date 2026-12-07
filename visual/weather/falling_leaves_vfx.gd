@tool
class_name FallingLeavesVfx
extends Node3D

## Hojas cayendo realistas 3D con GPUParticles3D (fisica basada en ParticleProcessMaterial:
## gravedad suave, rotacion en Y, velocidad angular, damping, turbulencia y aceleracion lineal),
## con doble emisor para modo "Solo Arboles" (emision desde las copas reales del bosque via
## EMISSION_SHAPE_POINTS), "En el Viento" (volumen alrededor de la camara sincronizado con el
## viento) o ambos a la vez.

enum EmissionMode {
	TREES_ONLY = 0,
	WIND_ONLY = 1,
	TREES_AND_WIND = 2,
}

const _LEAF_SHADER: Shader = preload("res://visual/weather/falling_leaves.gdshader")
const _DEFAULT_TEXTURE: Texture2D = preload("res://assets/textures/hojas/hojas_verde_atlas_128.png")
const _POINT_TEX_WIDTH: int = 64
const _POINT_TEX_HEIGHT: int = 16
const _MAX_EMISSION_POINTS: int = _POINT_TEX_WIDTH * _POINT_TEX_HEIGHT
const _TREE_RECENTER_DISTANCE_SQ: float = 144.0
const _COLLISION_RECENTER_DISTANCE_SQ: float = 16.0
const _EMPTY_RETRY_INTERVAL: float = 1.0

var _enabled: bool = false
var _mode: int = EmissionMode.TREES_ONLY
var _sync_tree_colors: bool = true
var _manual_color: Color = Color.WHITE
var _leaf_texture: Texture2D = _DEFAULT_TEXTURE
var _atlas_grid: Vector2i = Vector2i(4, 2)
var _custom_mesh: Mesh = null

var _leaf_size: float = 0.35
var _leaf_curvature: float = 0.22
var _backlight_color: Color = Color(0.85, 0.95, 0.72, 1.0)
var _backlight_strength: float = 0.75
var _flutter_amount: float = 0.45

var _tree_amount: int = 80
var _tree_radius: float = 55.0
var _tree_wind_push: float = 1.5

var _wind_amount: int = 60
var _wind_area_size: Vector3 = Vector3(36.0, 12.0, 36.0)
var _wind_height_offset: float = 5.0
var _wind_direction: Vector2 = Vector2(1.0, 0.25)
var _wind_speed: float = 10.0

var _lifetime: float = 10.0
var _gravity: float = -7.0
var _initial_velocity_min: float = 5.0
var _initial_velocity_max: float = 10.0
var _angular_velocity: float = 120.0
var _damping_min: float = 5.0
var _damping_max: float = 7.0
var _linear_accel: float = 6.0
var _turbulence_enabled: bool = true
var _turbulence_strength: float = 20.0
var _turbulence_scale: float = 9.0
var _collision_enabled: bool = false

# Paleta sincronizada desde M_Arbol_Hojas_Musgo.tres
var _tree_tint_1: Color = Color(0.274, 0.858, 0.823, 1.0)
var _tree_tint_1_brightness: float = 0.65
var _tree_tint_2: Color = Color(0.397, 0.621, 0.372, 1.0)
var _tree_tint_2_brightness: float = 0.45
var _tree_tint_3: Color = Color(0.860, 0.834, 0.545, 1.0)
var _tree_tint_3_brightness: float = 0.50
var _tree_use_random_tints: bool = true
var _tree_tint_recolor: float = 1.0

var _tree_particles: GPUParticles3D = null
var _wind_particles: GPUParticles3D = null
var _collision_heightfield: GPUParticlesCollisionHeightField3D = null

var _tree_process_material: ParticleProcessMaterial = null
var _wind_process_material: ParticleProcessMaterial = null
var _leaf_material: ShaderMaterial = null
var _procedural_mesh: ArrayMesh = null
var _built_curvature: float = -1.0
var _scale_curve_tex: CurveTexture = null
var _wind_color_ramp: GradientTexture1D = null

var _points_image: Image = null
var _points_texture: ImageTexture = null
var _colors_image: Image = null
var _colors_texture: ImageTexture = null

var _tree_canopies: Array[Dictionary] = []
var _trees_dirty: bool = true
var _last_tree_anchor: Vector3 = Vector3(INF, INF, INF)
var _last_collision_anchor: Vector3 = Vector3(INF, INF, INF)
var _empty_retry_timer: float = 0.0


func _ready() -> void:
	_ensure_nodes()
	_ensure_resources()
	refresh_trees()
	_apply_cached_settings()
	_update_emitters(true)
	if _tree_canopies.is_empty():
		_deferred_initial_refresh.call_deferred()


func _process(delta: float) -> void:
	if not _enabled:
		return
	if _wants_trees() and _tree_canopies.is_empty():
		_empty_retry_timer += delta
		if _empty_retry_timer >= _EMPTY_RETRY_INTERVAL:
			_empty_retry_timer = 0.0
			refresh_trees()
	_update_emitters(false)


## Vuelve a escanear las copas de arboles con hojas en la escena (llamar tras replantar/borrar).
func refresh_trees() -> int:
	_tree_canopies.clear()
	_trees_dirty = true
	if not is_inside_tree():
		return 0

	var root: Node = get_tree().edited_scene_root if Engine.is_editor_hint() else get_tree().current_scene
	if root == null:
		root = get_tree().root
	if root == null:
		return 0

	var visited_roots: Dictionary = {}
	_scan_scene_for_trees(root, visited_roots)
	_last_tree_anchor = Vector3(INF, INF, INF)
	if _enabled and _wants_trees():
		_update_tree_emitter(_resolve_anchor(), true)
	return _tree_canopies.size()


## Aplica todos los parametros del panel ControlsV2 en un solo paso.
func apply_settings(config: Dictionary) -> void:
	_enabled = bool(config.get(&"enabled", false))
	_mode = clampi(int(config.get(&"mode", EmissionMode.TREES_ONLY)), EmissionMode.TREES_ONLY, EmissionMode.TREES_AND_WIND)
	_sync_tree_colors = bool(config.get(&"sync_tree_colors", true))
	_manual_color = config.get(&"color", Color.WHITE) as Color
	var tex: Texture2D = config.get(&"texture", _DEFAULT_TEXTURE) as Texture2D
	_leaf_texture = tex if tex != null else _DEFAULT_TEXTURE
	var grid: Vector2i = config.get(&"atlas_grid", Vector2i(4, 2)) as Vector2i
	_atlas_grid = Vector2i(maxi(grid.x, 1), maxi(grid.y, 1))
	_custom_mesh = config.get(&"custom_mesh", null) as Mesh

	_leaf_size = clampf(float(config.get(&"size", 0.35)), 0.02, 4.0)
	_leaf_curvature = clampf(float(config.get(&"curvature", 0.22)), 0.0, 0.8)
	_backlight_color = config.get(&"backlight_color", Color(0.85, 0.95, 0.72, 1.0)) as Color
	_backlight_strength = maxf(float(config.get(&"backlight_strength", 0.75)), 0.0)
	_flutter_amount = maxf(float(config.get(&"flutter", 0.45)), 0.0)

	_tree_amount = maxi(int(config.get(&"tree_amount", 80)), 1)
	var new_tree_radius: float = clampf(float(config.get(&"tree_radius", 55.0)), 5.0, 250.0)
	if not is_equal_approx(new_tree_radius, _tree_radius):
		_trees_dirty = true
	_tree_radius = new_tree_radius
	_tree_wind_push = maxf(float(config.get(&"tree_wind_push", 1.5)), 0.0)

	_wind_amount = maxi(int(config.get(&"wind_amount", 60)), 1)
	var area: Vector3 = config.get(&"wind_area_size", Vector3(36.0, 12.0, 36.0)) as Vector3
	_wind_area_size = Vector3(maxf(area.x, 2.0), maxf(area.y, 1.0), maxf(area.z, 2.0))
	_wind_height_offset = float(config.get(&"wind_height_offset", 5.0))
	_wind_direction = config.get(&"wind_direction", Vector2(1.0, 0.25)) as Vector2
	_wind_speed = maxf(float(config.get(&"wind_speed", 10.0)), 0.1)

	_lifetime = clampf(float(config.get(&"lifetime", 10.0)), 0.5, 30.0)
	_gravity = float(config.get(&"gravity", -7.0))
	_initial_velocity_min = maxf(float(config.get(&"initial_velocity_min", 5.0)), 0.0)
	_initial_velocity_max = maxf(float(config.get(&"initial_velocity_max", 10.0)), _initial_velocity_min)
	_angular_velocity = maxf(float(config.get(&"angular_velocity", 120.0)), 0.0)
	_damping_min = maxf(float(config.get(&"damping_min", 5.0)), 0.0)
	_damping_max = maxf(float(config.get(&"damping_max", 7.0)), _damping_min)
	_linear_accel = maxf(float(config.get(&"linear_accel", 6.0)), 0.0)
	_turbulence_enabled = bool(config.get(&"turbulence_enabled", true))
	_turbulence_strength = maxf(float(config.get(&"turbulence_strength", 20.0)), 0.0)
	_turbulence_scale = maxf(float(config.get(&"turbulence_scale", 9.0)), 0.1)
	_collision_enabled = bool(config.get(&"collision_enabled", false))

	var t1: Color = config.get(&"tree_tint_1", _tree_tint_1) as Color
	var b1: float = float(config.get(&"tree_tint_1_brightness", _tree_tint_1_brightness))
	var t2: Color = config.get(&"tree_tint_2", _tree_tint_2) as Color
	var b2: float = float(config.get(&"tree_tint_2_brightness", _tree_tint_2_brightness))
	var t3: Color = config.get(&"tree_tint_3", _tree_tint_3) as Color
	var b3: float = float(config.get(&"tree_tint_3_brightness", _tree_tint_3_brightness))
	var use_rand: bool = bool(config.get(&"tree_use_random_tints", _tree_use_random_tints))
	var recolor: float = float(config.get(&"tree_tint_recolor", _tree_tint_recolor))

	if t1 != _tree_tint_1 or not is_equal_approx(b1, _tree_tint_1_brightness) \
			or t2 != _tree_tint_2 or not is_equal_approx(b2, _tree_tint_2_brightness) \
			or t3 != _tree_tint_3 or not is_equal_approx(b3, _tree_tint_3_brightness) \
			or use_rand != _tree_use_random_tints:
		_trees_dirty = true

	_tree_tint_1 = t1
	_tree_tint_1_brightness = b1
	_tree_tint_2 = t2
	_tree_tint_2_brightness = b2
	_tree_tint_3 = t3
	_tree_tint_3_brightness = b3
	_tree_use_random_tints = use_rand
	_tree_tint_recolor = clampf(recolor, 0.0, 1.0)

	_apply_cached_settings()
	if _enabled:
		if _wants_trees() and _tree_canopies.is_empty():
			refresh_trees()
		_update_emitters(true)


func _deferred_initial_refresh() -> void:
	if not is_inside_tree():
		return
	if _tree_canopies.is_empty():
		refresh_trees()
		if _enabled:
			_update_emitters(true)


func _wants_trees() -> bool:
	return _mode == EmissionMode.TREES_ONLY or _mode == EmissionMode.TREES_AND_WIND


func _wants_wind() -> bool:
	return _mode == EmissionMode.WIND_ONLY or _mode == EmissionMode.TREES_AND_WIND


func _ensure_nodes() -> void:
	if _tree_particles == null:
		_tree_particles = get_node_or_null(^"TreeLeavesParticles") as GPUParticles3D
	if _tree_particles == null:
		_tree_particles = GPUParticles3D.new()
		_tree_particles.name = "TreeLeavesParticles"
		add_child(_tree_particles)

	if _wind_particles == null:
		_wind_particles = get_node_or_null(^"WindLeavesParticles") as GPUParticles3D
	if _wind_particles == null:
		_wind_particles = GPUParticles3D.new()
		_wind_particles.name = "WindLeavesParticles"
		add_child(_wind_particles)

	if _collision_heightfield == null:
		_collision_heightfield = get_node_or_null(^"LeavesCollisionHeightField") as GPUParticlesCollisionHeightField3D
	if _collision_heightfield == null:
		_collision_heightfield = GPUParticlesCollisionHeightField3D.new()
		_collision_heightfield.name = "LeavesCollisionHeightField"
		add_child(_collision_heightfield)


func _ensure_resources() -> void:
	if _leaf_material == null:
		_leaf_material = ShaderMaterial.new()
		_leaf_material.shader = _LEAF_SHADER

	if _scale_curve_tex == null:
		var curve := Curve.new()
		curve.add_point(Vector2(0.0, 0.0))
		curve.add_point(Vector2(0.08, 1.0))
		curve.add_point(Vector2(0.84, 1.0))
		curve.add_point(Vector2(1.0, 0.0))
		_scale_curve_tex = CurveTexture.new()
		_scale_curve_tex.curve = curve

	if _tree_process_material == null:
		_tree_process_material = ParticleProcessMaterial.new()
	if _wind_process_material == null:
		_wind_process_material = ParticleProcessMaterial.new()

	if _points_image == null:
		_points_image = Image.create_empty(_POINT_TEX_WIDTH, _POINT_TEX_HEIGHT, false, Image.FORMAT_RGBF)
		_points_texture = ImageTexture.create_from_image(_points_image)
	if _colors_image == null:
		_colors_image = Image.create_empty(_POINT_TEX_WIDTH, _POINT_TEX_HEIGHT, false, Image.FORMAT_RGBAF)
		_colors_texture = ImageTexture.create_from_image(_colors_image)

	_tree_process_material.emission_point_texture = _points_texture
	_tree_process_material.emission_point_count = 1

	if _tree_particles != null:
		_tree_particles.local_coords = false
		_tree_particles.randomness = 1.0
		_tree_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tree_particles.process_material = _tree_process_material
		_tree_particles.material_override = _leaf_material

	if _wind_particles != null:
		_wind_particles.local_coords = false
		_wind_particles.randomness = 1.0
		_wind_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_wind_particles.process_material = _wind_process_material
		_wind_particles.material_override = _leaf_material

	if _collision_heightfield != null:
		_collision_heightfield.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512
		_collision_heightfield.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
		_collision_heightfield.follow_camera_enabled = false


func _apply_cached_settings() -> void:
	if not is_inside_tree():
		return
	_ensure_nodes()
	_ensure_resources()
	if _tree_particles == null or _wind_particles == null:
		return

	visible = _enabled
	var active_trees: bool = _enabled and _wants_trees()
	var active_wind: bool = _enabled and _wants_wind()

	# Material visual de la hoja (compartido por ambos emisores)
	_leaf_material.set_shader_parameter(&"leaf_texture", _leaf_texture)
	_leaf_material.set_shader_parameter(&"atlas_grid", _atlas_grid)
	_leaf_material.set_shader_parameter(&"tint_recolor", _tree_tint_recolor if _sync_tree_colors else 0.0)
	_leaf_material.set_shader_parameter(&"backlight_color", _backlight_color)
	_leaf_material.set_shader_parameter(&"backlight_strength", _backlight_strength)
	_leaf_material.set_shader_parameter(&"sync_backlight_tint", _sync_tree_colors)
	_leaf_material.set_shader_parameter(&"flutter_amount", _flutter_amount)

	# Malla de hoja (personalizada o procedural con curvatura)
	var mesh_to_use: Mesh = _custom_mesh
	if mesh_to_use == null:
		if _procedural_mesh == null or not is_equal_approx(_built_curvature, _leaf_curvature):
			_procedural_mesh = _build_leaf_mesh(_leaf_curvature)
			_built_curvature = _leaf_curvature
		mesh_to_use = _procedural_mesh
	_tree_particles.draw_pass_1 = mesh_to_use
	_wind_particles.draw_pass_1 = mesh_to_use

	var wind_dir_3d: Vector3 = _normalized_wind_3d()
	var col_mode: ParticleProcessMaterial.CollisionMode = (
		ParticleProcessMaterial.COLLISION_RIGID
		if _collision_enabled
		else ParticleProcessMaterial.COLLISION_DISABLED
	)

	# --- 1) Emisor Solo Arboles (fisica del tutorial + puntos en copas reales) ---
	_tree_particles.visible = active_trees
	if not active_trees:
		_tree_particles.emitting = false
	if _tree_particles.amount != _tree_amount:
		_tree_particles.amount = _tree_amount
	if not is_equal_approx(_tree_particles.lifetime, _lifetime):
		_tree_particles.lifetime = _lifetime

	_tree_process_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	_tree_process_material.particle_flag_rotate_y = true
	_tree_process_material.angle_min = -180.0
	_tree_process_material.angle_max = 180.0
	_tree_process_material.direction = Vector3(wind_dir_3d.x * 0.25, -1.0, wind_dir_3d.z * 0.25).normalized()
	_tree_process_material.spread = 180.0
	_tree_process_material.gravity = Vector3(
		wind_dir_3d.x * _tree_wind_push,
		_gravity,
		wind_dir_3d.z * _tree_wind_push
	)
	_tree_process_material.initial_velocity_min = _initial_velocity_min
	_tree_process_material.initial_velocity_max = _initial_velocity_max
	_tree_process_material.angular_velocity_min = -_angular_velocity
	_tree_process_material.angular_velocity_max = _angular_velocity
	_tree_process_material.damping_min = _damping_min
	_tree_process_material.damping_max = _damping_max
	_tree_process_material.linear_accel_min = 0.0
	_tree_process_material.linear_accel_max = _linear_accel
	_tree_process_material.turbulence_enabled = _turbulence_enabled
	_tree_process_material.turbulence_noise_strength = _turbulence_strength
	_tree_process_material.turbulence_noise_scale = _turbulence_scale
	_tree_process_material.turbulence_influence_min = 0.01
	_tree_process_material.turbulence_influence_max = 1.0
	_tree_process_material.turbulence_noise_speed = wind_dir_3d * (_tree_wind_push * 0.15)
	_tree_process_material.scale_min = _leaf_size * 0.72
	_tree_process_material.scale_max = _leaf_size * 1.25
	_tree_process_material.scale_curve = _scale_curve_tex
	_tree_process_material.anim_offset_min = 0.0
	_tree_process_material.anim_offset_max = 1.0
	_tree_process_material.collision_mode = col_mode
	_tree_process_material.collision_bounce = 0.05
	_tree_process_material.collision_friction = 0.9
	if _sync_tree_colors:
		_tree_process_material.color = Color.WHITE
		_tree_process_material.emission_color_texture = _colors_texture
	else:
		_tree_process_material.color = _manual_color
		_tree_process_material.emission_color_texture = null

	var tree_aabb_h: float = _tree_radius + 24.0
	_tree_particles.visibility_aabb = AABB(
		Vector3(-tree_aabb_h, -45.0, -tree_aabb_h),
		Vector3(tree_aabb_h * 2.0, 90.0, tree_aabb_h * 2.0)
	)

	# --- 2) Emisor En el Viento (volumen alrededor de la camara arrastrado por el viento) ---
	_wind_particles.visible = active_wind
	_wind_particles.emitting = active_wind
	if _wind_particles.amount != _wind_amount:
		_wind_particles.amount = _wind_amount
	var wind_lifetime: float = clampf(_lifetime * 0.75, 2.0, 20.0)
	if not is_equal_approx(_wind_particles.lifetime, wind_lifetime):
		_wind_particles.lifetime = wind_lifetime

	_wind_process_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_wind_process_material.emission_box_extents = _wind_area_size * 0.5
	_wind_process_material.particle_flag_rotate_y = true
	_wind_process_material.angle_min = -180.0
	_wind_process_material.angle_max = 180.0
	_wind_process_material.direction = Vector3(wind_dir_3d.x, -0.15, wind_dir_3d.z).normalized()
	_wind_process_material.spread = 32.0
	_wind_process_material.initial_velocity_min = _wind_speed * 0.65
	_wind_process_material.initial_velocity_max = _wind_speed * 1.25
	_wind_process_material.gravity = Vector3(
		wind_dir_3d.x * (_wind_speed * 0.45),
		_gravity * 0.22,
		wind_dir_3d.z * (_wind_speed * 0.45)
	)
	_wind_process_material.angular_velocity_min = -_angular_velocity * 1.35
	_wind_process_material.angular_velocity_max = _angular_velocity * 1.35
	_wind_process_material.damping_min = clampf(_damping_min * 0.2, 0.5, 3.0)
	_wind_process_material.damping_max = clampf(_damping_max * 0.25, 0.8, 4.0)
	_wind_process_material.linear_accel_min = 0.0
	_wind_process_material.linear_accel_max = _linear_accel * 0.45
	_wind_process_material.turbulence_enabled = _turbulence_enabled
	_wind_process_material.turbulence_noise_strength = _turbulence_strength * 0.65
	_wind_process_material.turbulence_noise_scale = _turbulence_scale
	_wind_process_material.turbulence_influence_min = 0.05
	_wind_process_material.turbulence_influence_max = 0.35
	_wind_process_material.turbulence_noise_speed = wind_dir_3d * (_wind_speed * 0.14)
	_wind_process_material.scale_min = _leaf_size * 0.72
	_wind_process_material.scale_max = _leaf_size * 1.25
	_wind_process_material.scale_curve = _scale_curve_tex
	_wind_process_material.anim_offset_min = 0.0
	_wind_process_material.anim_offset_max = 1.0
	_wind_process_material.collision_mode = col_mode
	_wind_process_material.collision_bounce = 0.05
	_wind_process_material.collision_friction = 0.9
	_apply_wind_color_ramp()

	var wind_pad: float = maxf(_wind_speed * wind_lifetime * 0.6, 20.0)
	var wind_half: Vector3 = _wind_area_size * 0.5 + Vector3(wind_pad, 24.0, wind_pad)
	_wind_particles.visibility_aabb = AABB(-wind_half, wind_half * 2.0)

	# --- 3) Colision GPU opcional con heightfield ---
	if _collision_heightfield != null:
		_collision_heightfield.visible = _enabled and _collision_enabled
		var col_span: float = maxf(maxf(_tree_radius * 2.0, maxf(_wind_area_size.x, _wind_area_size.z)) + 24.0, 64.0)
		_collision_heightfield.size = Vector3(col_span, 72.0, col_span)


func _apply_wind_color_ramp() -> void:
	if _wind_process_material == null:
		return
	if not _sync_tree_colors:
		_wind_process_material.color = _manual_color
		_wind_process_material.color_initial_ramp = null
		return

	var c1: Color = Color(
		_tree_tint_1.r * _tree_tint_1_brightness,
		_tree_tint_1.g * _tree_tint_1_brightness,
		_tree_tint_1.b * _tree_tint_1_brightness,
		1.0
	)
	if not _tree_use_random_tints:
		_wind_process_material.color = c1
		_wind_process_material.color_initial_ramp = null
		return

	var c2: Color = Color(
		_tree_tint_2.r * _tree_tint_2_brightness,
		_tree_tint_2.g * _tree_tint_2_brightness,
		_tree_tint_2.b * _tree_tint_2_brightness,
		1.0
	)
	var c3: Color = Color(
		_tree_tint_3.r * _tree_tint_3_brightness,
		_tree_tint_3.g * _tree_tint_3_brightness,
		_tree_tint_3.b * _tree_tint_3_brightness,
		1.0
	)
	if _wind_color_ramp == null:
		_wind_color_ramp = GradientTexture1D.new()
		_wind_color_ramp.width = 32
		_wind_color_ramp.use_hdr = true
	var grad := Gradient.new()
	grad.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	grad.offsets = PackedFloat32Array([0.0, 0.333, 0.667])
	grad.colors = PackedColorArray([c1, c2, c3])
	_wind_color_ramp.gradient = grad
	_wind_process_material.color = Color.WHITE
	_wind_process_material.color_initial_ramp = _wind_color_ramp


func _update_emitters(force: bool) -> void:
	if not is_inside_tree():
		return
	var anchor: Vector3 = _resolve_anchor()

	if _wants_trees():
		_update_tree_emitter(anchor, force)

	if _wants_wind() and _wind_particles != null:
		var wind_dir_3d: Vector3 = _normalized_wind_3d()
		var upwind_shift: Vector3 = -wind_dir_3d * (minf(_wind_area_size.x, _wind_area_size.z) * 0.22)
		_wind_particles.global_position = anchor + upwind_shift + Vector3(0.0, _wind_height_offset, 0.0)

	if _collision_heightfield != null and _collision_heightfield.visible:
		if force or anchor.distance_squared_to(_last_collision_anchor) >= _COLLISION_RECENTER_DISTANCE_SQ:
			_collision_heightfield.global_position = anchor
			_last_collision_anchor = anchor


func _update_tree_emitter(anchor: Vector3, force: bool) -> void:
	if _tree_particles == null or _tree_process_material == null:
		return
	if not force and not _trees_dirty and anchor.distance_squared_to(_last_tree_anchor) < _TREE_RECENTER_DISTANCE_SQ:
		return

	_last_tree_anchor = anchor
	_trees_dirty = false
	_tree_particles.global_position = anchor

	if _tree_canopies.is_empty():
		_tree_particles.emitting = false
		return

	var radius_sq: float = _tree_radius * _tree_radius
	var nearby: Array[Dictionary] = []
	for canopy: Dictionary in _tree_canopies:
		var c: Vector3 = canopy["center"]
		var dx: float = c.x - anchor.x
		var dz: float = c.z - anchor.z
		if dx * dx + dz * dz <= radius_sq:
			nearby.append(canopy)

	# En el editor, si el nodo ControlsV2 queda lejos de las copas, acercarse al arbol mas proximo.
	if nearby.is_empty() and Engine.is_editor_hint():
		var best_dist_sq: float = INF
		var best_center: Vector3 = anchor
		for canopy: Dictionary in _tree_canopies:
			var c: Vector3 = canopy["center"]
			var d_sq: float = (c.x - anchor.x) * (c.x - anchor.x) + (c.z - anchor.z) * (c.z - anchor.z)
			if d_sq < best_dist_sq:
				best_dist_sq = d_sq
				best_center = c
		anchor = Vector3(best_center.x, best_center.y - 6.0, best_center.z)
		_last_tree_anchor = anchor
		_tree_particles.global_position = anchor
		for canopy: Dictionary in _tree_canopies:
			var c: Vector3 = canopy["center"]
			var dx: float = c.x - anchor.x
			var dz: float = c.z - anchor.z
			if dx * dx + dz * dz <= radius_sq:
				nearby.append(canopy)

	if nearby.is_empty():
		_tree_particles.emitting = false
		return

	var points_per_tree: int = clampi(floori(float(_MAX_EMISSION_POINTS) / float(nearby.size())), 4, 24)
	var rng := RandomNumberGenerator.new()
	var idx: int = 0

	for canopy: Dictionary in nearby:
		if idx >= _MAX_EMISSION_POINTS:
			break
		var center: Vector3 = canopy["center"]
		var extents: Vector3 = canopy["extents"]
		var origin: Vector3 = canopy["origin"]
		var tree_color: Color = _compute_tree_tint(origin)
		rng.seed = hash(Vector3i(roundi(origin.x * 10.0), roundi(origin.y * 10.0), roundi(origin.z * 10.0)))

		for _p: int in range(points_per_tree):
			if idx >= _MAX_EMISSION_POINTS:
				break
			# Punto uniforme dentro de un elipsoide que envuelve la copa del arbol.
			var u: float = rng.randf() * TAU
			var v: float = rng.randf_range(-1.0, 1.0)
			var r: float = pow(rng.randf(), 0.333333)
			var s: float = sqrt(maxf(1.0 - v * v, 0.0))
			var local_in_canopy := Vector3(
				cos(u) * s * r * extents.x,
				v * r * extents.y,
				sin(u) * s * r * extents.z
			)
			var rel_pos: Vector3 = (center + local_in_canopy) - anchor
			var px: int = idx % _POINT_TEX_WIDTH
			var py: int = floori(float(idx) / float(_POINT_TEX_WIDTH))
			_points_image.set_pixel(px, py, Color(rel_pos.x, rel_pos.y, rel_pos.z, 1.0))
			_colors_image.set_pixel(px, py, tree_color)
			idx += 1

	if idx <= 0:
		_tree_particles.emitting = false
		return

	_points_texture.update(_points_image)
	_colors_texture.update(_colors_image)
	_tree_process_material.emission_point_count = idx
	_tree_process_material.emission_point_texture = _points_texture
	_tree_process_material.emission_color_texture = _colors_texture if _sync_tree_colors else null
	_tree_particles.emitting = true


func _scan_scene_for_trees(node: Node, visited_roots: Dictionary) -> void:
	if node == self:
		return
	if node is ArbolBosque or (node is Node3D and node.has_method("rebuild") and node.has_method("tree_count")):
		for child: Node in node.get_children():
			if not (child is Node3D) or child is MultiMeshInstance3D or String(child.name).begins_with("_"):
				continue
			_try_register_tree(child as Node3D, visited_roots)
		return

	if node is ArbolTrimesh:
		_try_register_tree(node as Node3D, visited_roots)
		return

	for child: Node in node.get_children():
		_scan_scene_for_trees(child, visited_roots)


func _try_register_tree(tree_root: Node3D, visited_roots: Dictionary) -> void:
	var id: int = tree_root.get_instance_id()
	if visited_roots.has(id):
		return
	visited_roots[id] = true

	var canopy_aabb: AABB = _measure_canopy_aabb(tree_root)
	if canopy_aabb.size.length_squared() < 0.01:
		return

	_tree_canopies.append({
		"center": canopy_aabb.get_center(),
		"extents": canopy_aabb.size * 0.41,
		"origin": tree_root.global_position,
	})


func _measure_canopy_aabb(tree_root: Node3D) -> AABB:
	var combined := AABB()
	var found: bool = false
	for n: Node in tree_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		if not String(mi.name).to_lower().contains("hoja"):
			continue
		var b: AABB = mi.global_transform * mi.get_aabb()
		combined = b if not found else combined.merge(b)
		found = true
	if found:
		return combined

	# Respaldo en runtime si ArbolBosque ya compacto y libero los MeshInstance3D:
	# los arboles con hojas conservan su OclusorCopa (StaticBody3D con BoxShape3D).
	var oclusor := tree_root.get_node_or_null(^"OclusorCopa") as Node3D
	if oclusor != null:
		for n: Node in oclusor.find_children("*", "CollisionShape3D", true, false):
			var cs := n as CollisionShape3D
			if cs.shape is BoxShape3D:
				var half: Vector3 = (cs.shape as BoxShape3D).size * 0.5
				var local_aabb := AABB(-half, half * 2.0)
				var b: AABB = cs.global_transform * local_aabb
				combined = b if not found else combined.merge(b)
				found = true
	return combined if found else AABB()


func _compute_tree_tint(tree_origin: Vector3) -> Color:
	if not _tree_use_random_tints:
		return Color(
			_tree_tint_1.r * _tree_tint_1_brightness,
			_tree_tint_1.g * _tree_tint_1_brightness,
			_tree_tint_1.b * _tree_tint_1_brightness,
			1.0
		)
	var dot_val: float = tree_origin.x * 12.9898 + tree_origin.z * 78.233 + tree_origin.y * 37.719
	var pick: float = fposmod(sin(dot_val) * 43758.5453, 1.0)
	if pick < 0.333333:
		return Color(
			_tree_tint_1.r * _tree_tint_1_brightness,
			_tree_tint_1.g * _tree_tint_1_brightness,
			_tree_tint_1.b * _tree_tint_1_brightness,
			1.0
		)
	if pick < 0.666667:
		return Color(
			_tree_tint_2.r * _tree_tint_2_brightness,
			_tree_tint_2.g * _tree_tint_2_brightness,
			_tree_tint_2.b * _tree_tint_2_brightness,
			1.0
		)
	return Color(
		_tree_tint_3.r * _tree_tint_3_brightness,
		_tree_tint_3.g * _tree_tint_3_brightness,
		_tree_tint_3.b * _tree_tint_3_brightness,
		1.0
	)


func _normalized_wind_3d() -> Vector3:
	var dir := Vector3(_wind_direction.x, 0.0, _wind_direction.y)
	if dir.length_squared() < 0.0001:
		return Vector3(1.0, 0.0, 0.0)
	return dir.normalized()


func _resolve_anchor() -> Vector3:
	if Engine.is_editor_hint():
		return global_position
	var cam: Camera3D = _active_camera()
	if cam != null:
		return cam.global_position
	return global_position


func _active_camera() -> Camera3D:
	if not is_inside_tree():
		return null
	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam == null:
		for output: Node in get_tree().get_nodes_in_group("camera_output"):
			if output is SubViewport:
				cam = (output as SubViewport).get_camera_3d()
				if cam != null:
					break
	return cam


static func _build_leaf_mesh(curvature: float) -> ArrayMesh:
	var grid_n: int = 3 if curvature > 0.001 else 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	for iy: int in range(grid_n + 1):
		var v: float = float(iy) / float(grid_n)
		var y: float = 0.5 - v
		var vc: float = v - 0.5
		for ix: int in range(grid_n + 1):
			var u: float = float(ix) / float(grid_n)
			var x: float = u - 0.5
			var uc: float = x
			var z: float = 0.0
			var normal := Vector3(0.0, 0.0, 1.0)
			if curvature > 0.001:
				# Arqueado suave a lo largo y ancho (taza sutil de hoja natural).
				z = curvature * (0.16 - (uc * uc * 1.3 + vc * vc * 0.7))
				var dz_dx: float = -curvature * 2.6 * uc
				var dz_dy: float = curvature * 1.4 * vc
				normal = Vector3(-dz_dx, -dz_dy, 1.0).normalized()
			verts.append(Vector3(x, y, z))
			normals.append(normal)
			uvs.append(Vector2(u, v))

	var stride: int = grid_n + 1
	for iy: int in range(grid_n):
		for ix: int in range(grid_n):
			var i0: int = iy * stride + ix
			var i1: int = i0 + 1
			var i2: int = i0 + stride
			var i3: int = i2 + 1
			indices.append(i0)
			indices.append(i1)
			indices.append(i2)
			indices.append(i1)
			indices.append(i3)
			indices.append(i2)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

@tool
class_name WindLinesVfx
extends Node3D

## Líneas/ráfagas de viento 3D estilizadas (técnica Nolkaloid) usando GPUParticles3D
## con shader_type particles + RibbonTrailMesh. Sigue la cámara activa en juego.

var _enabled: bool = true
var _height_offset: float = 3.0
var _last_amount: int = -1
var _last_trail_lifetime: float = -1.0
var _last_lifetime: float = -1.0


func _ready() -> void:
	var particles: GPUParticles3D = _get_particles()
	if particles != null:
		_last_amount = particles.amount
		_last_trail_lifetime = particles.trail_lifetime
		_last_lifetime = particles.lifetime
	_update_emitter_position()


func _process(_delta: float) -> void:
	if not _enabled:
		return
	_update_emitter_position()


func apply_settings(
	enabled: bool,
	amount: int,
	area_size: Vector3,
	height_offset: float,
	wind_direction: Vector2,
	speed: float,
	wave_amplitude: float,
	wave_frequency: float,
	curl_strength: float,
	line_width: float,
	trail_lifetime: float,
	color: Color
) -> void:
	_enabled = enabled
	_height_offset = height_offset

	var particles: GPUParticles3D = _get_particles()
	if particles == null:
		visible = enabled
		return

	if not enabled:
		visible = false
		particles.emitting = false
		return

	visible = true
	particles.emitting = true

	var clamped_amount: int = maxi(amount, 1)
	if particles.amount != clamped_amount:
		particles.amount = clamped_amount
	_last_amount = clamped_amount

	var clamped_trail: float = clampf(trail_lifetime, 0.05, 4.0)
	if not is_equal_approx(_last_trail_lifetime, clamped_trail):
		particles.trail_lifetime = clamped_trail
		_last_trail_lifetime = clamped_trail

	var target_lifetime: float = maxf(clamped_trail * 2.5, 1.8)
	if not is_equal_approx(_last_lifetime, target_lifetime):
		particles.lifetime = target_lifetime
		_last_lifetime = target_lifetime

	var safe_extents: Vector3 = Vector3(
		maxf(area_size.x * 0.5, 0.5),
		maxf(area_size.y * 0.5, 0.5),
		maxf(area_size.z * 0.5, 0.5)
	)
	var dir_3d: Vector3 = Vector3(wind_direction.x, 0.0, wind_direction.y)
	if dir_3d.length_squared() < 0.0001:
		dir_3d = Vector3(1.0, 0.0, 0.0)
	else:
		dir_3d = dir_3d.normalized()

	var clamped_speed: float = maxf(speed, 0.0)
	var pad: float = maxf(clamped_speed * target_lifetime, 16.0)
	var aabb_half: Vector3 = safe_extents + Vector3(pad, pad * 0.5, pad)
	particles.visibility_aabb = AABB(-aabb_half, aabb_half * 2.0)

	var proc_mat: ShaderMaterial = particles.process_material as ShaderMaterial
	if proc_mat != null:
		proc_mat.set_shader_parameter(&"box_extents", safe_extents)
		proc_mat.set_shader_parameter(&"wind_direction", dir_3d)
		proc_mat.set_shader_parameter(&"speed", clamped_speed)
		proc_mat.set_shader_parameter(&"wave_amplitude", maxf(wave_amplitude, 0.0))
		proc_mat.set_shader_parameter(&"wave_frequency", maxf(wave_frequency, 0.0))
		proc_mat.set_shader_parameter(&"curl_strength", maxf(curl_strength, 0.0))
		proc_mat.set_shader_parameter(&"line_color", color)

	var ribbon_mesh: RibbonTrailMesh = particles.draw_pass_1 as RibbonTrailMesh
	if ribbon_mesh != null:
		ribbon_mesh.size = maxf(line_width, 0.01)

	_update_emitter_position()


func _get_particles() -> GPUParticles3D:
	return get_node_or_null(^"WindParticles") as GPUParticles3D


func _update_emitter_position() -> void:
	var particles: GPUParticles3D = _get_particles()
	if particles == null:
		return

	if Engine.is_editor_hint():
		particles.global_position = global_position + Vector3(0.0, _height_offset, 0.0)
		return

	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam != null:
		particles.global_position = cam.global_position + Vector3(0.0, _height_offset, 0.0)
	else:
		particles.global_position = global_position + Vector3(0.0, _height_offset, 0.0)

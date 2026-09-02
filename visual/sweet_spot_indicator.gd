@tool
class_name SweetSpotIndicator extends Node3D
## Reloj espacial del sweet spot: el aro exterior se contrae hacia el interior y su coincidencia
## representa exactamente la ventana valida de WeaponTuning.

@export_group("Forma")
@export_range(0.05, 0.95, 0.01) var inner_radius := 0.5
@export_range(0.05, 0.95, 0.01) var outer_radius := 0.9
@export_range(0.005, 0.15, 0.001) var ring_thickness := 0.018

@export_group("Feel")
## Evita que un tap breve dibuje el reloj. La cuenta visual empieza al superar este tiempo.
@export_range(0.0, 0.5, 0.01) var reveal_delay := 0.15
## Tiempo tras perder la ventana en que el aro atraviesa el objetivo y desaparece.
@export_range(0.01, 1.0, 0.01) var miss_fade_duration := 0.2
@export_range(0.0, 8.0, 0.1) var idle_brightness := 2.2
@export_range(0.0, 8.0, 0.1) var active_brightness := 3.2
@export_range(0.0, 1.0, 0.05) var active_pulse_strength := 0.18

@onready var _inner_mesh: MeshInstance3D = $InnerRing
@onready var _outer_mesh: MeshInstance3D = $OuterRing

var _inner_material: ShaderMaterial
var _outer_material: ShaderMaterial

func _ready() -> void:
	_inner_material = _inner_mesh.material_override as ShaderMaterial
	_outer_material = _outer_mesh.material_override as ShaderMaterial
	_apply_shape()
	visible = false

## Actualiza el reloj con el mismo tiempo crudo que resuelve WeaponTuning.in_sweet_spot().
func update_charge(held_time: float, sweet_start: float, sweet_duration: float,
		color: Color, charging: bool) -> void:
	if not charging or sweet_duration <= 0.0 or held_time <= reveal_delay:
		visible = false
		return
	visible = true
	var sweet_end := sweet_start + sweet_duration
	var active := held_time >= sweet_start and held_time <= sweet_end
	var radius := outer_radius
	var opacity := 1.0
	if held_time < sweet_start:
		var approach := clampf((held_time - reveal_delay) \
				/ maxf(sweet_start - reveal_delay, 0.001), 0.0, 1.0)
		radius = lerpf(outer_radius, inner_radius, smoothstep(0.0, 1.0, approach))
	elif active:
		radius = inner_radius
	else:
		var missed := clampf((held_time - sweet_end) / miss_fade_duration, 0.0, 1.0)
		if is_equal_approx(missed, 1.0):
			visible = false
			return
		radius = lerpf(inner_radius, inner_radius * 0.2, missed)
		opacity = 1.0 - missed
	_apply_state(radius, opacity, color, active)

func hide_indicator() -> void:
	visible = false

func _apply_shape() -> void:
	if _inner_material == null or _outer_material == null:
		return
	_inner_material.set_shader_parameter(&"radius", inner_radius)
	_inner_material.set_shader_parameter(&"ring_thickness", ring_thickness)
	_outer_material.set_shader_parameter(&"ring_thickness", ring_thickness)

func _apply_state(radius: float, opacity: float, color: Color, active: bool) -> void:
	var display_color := color.lerp(Color.WHITE, 0.35) if active else color
	for material: ShaderMaterial in [_inner_material, _outer_material]:
		material.set_shader_parameter(&"ring_color", display_color)
		material.set_shader_parameter(&"opacity", opacity)
		material.set_shader_parameter(&"brightness",
				active_brightness if active else idle_brightness)
		material.set_shader_parameter(&"pulse_strength", active_pulse_strength if active else 0.0)
	_outer_material.set_shader_parameter(&"radius", radius)

class_name SwordSwingFx extends Node3D
## Blur y rayas del swing de la Espada (port de la escena `TrailEspadas` de Espadas_Cristal.blend).
## Los prende y apaga SwordTrail junto con la estela (la ventana de dano del golpe), asi que no hay
## un segundo lugar que decida cuando sale.
##
## Cada frame del swing muestrea la hoja VIGENTE (verde en X, rosa en Y: `set_heavy`) desde tres
## markers sobre BladeMesh: agarre, guarda y punta. Con esas muestras arma dos mallas en mundo:
##   - Blur (sword_swing_blur.gdshader): cinta de la guarda + `blur_inner_fraction` a la punta +
##     `blur_tip_margin`. Desenfoca y aclara lo de atras, como BodyWindTrail.
##   - Rayas (sword_swing_streaks.gdshader): trazos del color de la hoja con centro negro, en haces
##     a `streak_bands` del largo. Ningun trazo pasa la punta.
## UV.x de las dos es el tiempo del swing en `time_unit`; el shader las apaga con `progress`.

@export var tuning: SwordSwingFxTuning
@export var grip_marker: NodePath
@export var guard_light_marker: NodePath
@export var tip_light_marker: NodePath
@export var guard_heavy_marker: NodePath
@export var tip_heavy_marker: NodePath

const BLUR_SHADER := preload("res://visual/sword_swing_blur.gdshader")
const STREAK_SHADER := preload("res://visual/sword_swing_streaks.gdshader")
## Fundido del arranque del blur: x < esto entra de a poco (Blender: se apaga en x < 0.06).
const BLUR_START_FADE := 0.06

var _heavy := false
var _emitting := false
var _time := 0.0
var _rng := RandomNumberGenerator.new()

var _grip_node: Node3D
var _guard_nodes: Array[Node3D] = []
var _tip_nodes: Array[Node3D] = []

# Muestras del swing en curso.
var _grip := PackedVector3Array()
var _dir := PackedVector3Array()
var _length := PackedFloat32Array()
var _guard := PackedFloat32Array()
var _x := PackedFloat32Array()
## Trazos del swing: [radio, ancho, amplitud, ondas, fase, x inicio, x fin, centro negro].
var _strokes: Array[PackedFloat32Array] = []

var _blur_mesh := ArrayMesh.new()
var _streak_mesh := ArrayMesh.new()
var _blur_material := ShaderMaterial.new()
var _streak_material := ShaderMaterial.new()
var _blur_instance: MeshInstance3D
var _streak_instance: MeshInstance3D

func _ready() -> void:
	_rng.randomize()
	_grip_node = get_node_or_null(grip_marker) as Node3D
	_guard_nodes = [get_node_or_null(guard_light_marker) as Node3D,
			get_node_or_null(guard_heavy_marker) as Node3D]
	_tip_nodes = [get_node_or_null(tip_light_marker) as Node3D,
			get_node_or_null(tip_heavy_marker) as Node3D]
	if _grip_node == null or _guard_nodes.has(null) or _tip_nodes.has(null):
		push_warning("%s no resolvio sus markers: blur y rayas quedan apagados." % name)
	_blur_material.shader = BLUR_SHADER
	_streak_material.shader = STREAK_SHADER
	_blur_instance = _make_instance(_blur_mesh, _blur_material)
	_streak_instance = _make_instance(_streak_mesh, _streak_material)
	set_process(false)

func _make_instance(mesh_resource: ArrayMesh, material: ShaderMaterial) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh_resource
	instance.material_override = material
	instance.top_level = true
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	instance.global_transform = Transform3D.IDENTITY
	return instance

## La hoja del golpe que sale: false = verde (X), true = rosa (Y). Cambia markers y color.
func set_heavy(heavy: bool) -> void:
	_heavy = heavy

func emit() -> void:
	if tuning == null or _grip_node == null or _guard_nodes.has(null) or _tip_nodes.has(null):
		return
	_clear()
	_emitting = true
	_time = 0.0
	_apply_tuning()
	_sample()
	_roll_strokes()
	set_process(true)

## Corta el muestreo; lo que ya se dibujo se apaga solo por su edad.
func stop() -> void:
	_emitting = false

func _process(delta: float) -> void:
	_time += delta
	var progress := _time / maxf(tuning.time_unit, 0.001)
	if _emitting:
		_sample()
	elif _x.is_empty() or progress - _x[_x.size() - 1] > maxf(tuning.blur_life, tuning.streak_life):
		_clear()
		set_process(false)
		return
	_blur_material.set_shader_parameter(&"progress", progress)
	_streak_material.set_shader_parameter(&"progress", progress)
	_rebuild_blur()
	_rebuild_streaks()

func _sample() -> void:
	var blade := 1 if _heavy else 0
	var grip := _grip_node.global_position
	var to_tip := _tip_nodes[blade].global_position - grip
	var length := to_tip.length()
	if length < 0.001:
		return
	_grip.append(grip)
	_dir.append(to_tip / length)
	_length.append(length)
	_guard.append(grip.distance_to(_guard_nodes[blade].global_position))
	_x.append(_time / maxf(tuning.time_unit, 0.001))

func _apply_tuning() -> void:
	_blur_material.set_shader_parameter(&"life", tuning.blur_life)
	_blur_material.set_shader_parameter(&"brightness", tuning.blur_brightness)
	_blur_material.set_shader_parameter(&"refract_strength", tuning.blur_refract)
	_blur_material.set_shader_parameter(&"blur_radius", tuning.blur_radius)
	_blur_material.set_shader_parameter(&"opacity", tuning.blur_opacity)
	_blur_material.set_shader_parameter(&"dither_strength", tuning.blur_dither_strength)
	_blur_material.set_shader_parameter(&"dither_pixel_size", tuning.blur_dither_pixel_size)
	_blur_material.set_shader_parameter(&"blur_lod", tuning.blur_lod)
	_blur_material.set_shader_parameter(&"edge_power", tuning.blur_edge_power)
	_streak_material.set_shader_parameter(&"life", tuning.streak_life)
	_streak_material.set_shader_parameter(&"break_amount", tuning.streak_break)
	_streak_material.set_shader_parameter(&"energy", tuning.streak_energy)
	_streak_material.set_shader_parameter(&"blade_color",
			tuning.streak_color_heavy if _heavy else tuning.streak_color_light)
	_blur_instance.visible = tuning.blur_enabled
	_streak_instance.visible = tuning.streaks_enabled

## Los trazos se sortean al arrancar el swing contra el largo de la hoja vigente.
func _roll_strokes() -> void:
	_strokes.clear()
	if _length.is_empty():
		return
	var length := _length[0]
	var low := mini(tuning.streaks_per_band_min, tuning.streaks_per_band_max)
	var high := maxi(tuning.streaks_per_band_min, tuning.streaks_per_band_max)
	for band in tuning.streak_bands:
		for i in _rng.randi_range(low, high):
			var width := _rng.randf_range(tuning.streak_width_min, tuning.streak_width_max)
			var amp := _rng.randf_range(tuning.streak_wobble_min, tuning.streak_wobble_max)
			var radius := band * length + _rng.randf_range(-1.0, 1.0) * tuning.streak_radius_jitter
			# Ningun trazo pasa la punta (Tutupa marco uno que se pasaba en Blender).
			radius = minf(radius, length - tuning.streak_tip_clearance - width * 0.5 - amp)
			radius = maxf(radius, width * 0.5 + amp)
			var core := 0.0
			if not tuning.streak_cores.is_empty():
				core = tuning.streak_cores[_rng.randi_range(0, tuning.streak_cores.size() - 1)]
			_strokes.append(PackedFloat32Array([radius, width, amp,
					_rng.randf_range(tuning.streak_wobble_freq_min, tuning.streak_wobble_freq_max),
					_rng.randf_range(0.0, TAU),
					_rng.randf_range(tuning.streak_start.x, tuning.streak_start.y),
					_rng.randf_range(tuning.streak_end.x, tuning.streak_end.y), core]))

func _rebuild_blur() -> void:
	_blur_mesh.clear_surfaces()
	var n := _x.size()
	if n < 2 or not tuning.blur_enabled:
		return
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for i in n:
		var inner := _guard[i] + tuning.blur_inner_fraction * (_length[i] - _guard[i])
		var outer := _length[i] + tuning.blur_tip_margin
		var start_fade := smoothstep(0.0, BLUR_START_FADE, _x[i])
		vertices.append(_grip[i] + _dir[i] * inner)
		vertices.append(_grip[i] + _dir[i] * outer)
		uvs.append(Vector2(_x[i], 0.0))
		uvs.append(Vector2(_x[i], 1.0))
		colors.append(Color(1, 1, 1, start_fade))
		colors.append(Color(1, 1, 1, start_fade))
		if i > 0:
			indices.append_array(_quad(i * 2 - 2))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	_blur_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

func _rebuild_streaks() -> void:
	_streak_mesh.clear_surfaces()
	if _x.size() < 2 or not tuning.streaks_enabled:
		return
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var indices := PackedInt32Array()
	for stroke in _strokes:
		var x_start := stroke[5]
		var x_end := stroke[6]
		var span := maxf(x_end - x_start, 0.001)
		var previous := -1
		for i in _x.size():
			if _x[i] < x_start or _x[i] > x_end:
				continue
			var u := (_x[i] - x_start) / span
			var taper := maxf(0.06, pow(sin(PI * u), 0.6))
			var center := stroke[0] + stroke[2] * sin(TAU * stroke[3] * u + stroke[4])
			var half := stroke[1] * 0.5 * taper
			var first := vertices.size()
			vertices.append(_grip[i] + _dir[i] * (center - half))
			vertices.append(_grip[i] + _dir[i] * (center + half))
			uvs.append(Vector2(_x[i], 0.0))
			uvs.append(Vector2(_x[i], 1.0))
			uv2s.append(Vector2(u, stroke[7]))
			uv2s.append(Vector2(u, stroke[7]))
			if previous >= 0:
				indices.append_array(_quad(previous))
			previous = first
	if indices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = indices
	_streak_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

## Dos triangulos entre el par de vertices `a` (interno, externo) y el par siguiente. Devuelve los
## indices en vez de escribirlos: un PackedArray pasado por parametro es una copia.
static func _quad(a: int) -> PackedInt32Array:
	return PackedInt32Array([a, a + 1, a + 2, a + 1, a + 3, a + 2])

func _clear() -> void:
	_grip.clear()
	_dir.clear()
	_length.clear()
	_guard.clear()
	_x.clear()
	_strokes.clear()
	_blur_mesh.clear_surfaces()
	_streak_mesh.clear_surfaces()

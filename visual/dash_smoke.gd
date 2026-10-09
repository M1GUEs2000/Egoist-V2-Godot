class_name DashSmoke extends Node3D
## Dash de humo: media figura del jugador se deshace en humo verde y gris-negro y la otra mitad
## sobrevive. Reemplaza al feedback del dodge de suelo y del empujon aereo (las siluetas y las
## particulas); el force_dash de armas y bloques conserva el suyo. Disenado en Blender (escena
## DashHumo de tools/art_sources/slash_vfx_anatomy.blend) y portado a runtime.
##
## Tres piezas, todas colgadas de este nodo:
##   Corte   - instance uniforms `dash_cut_*` de pixel_toon.gdshader en las mallas del Player. Lo
##             de atras y abajo del dash se trama hasta desaparecer y el filo arde en verde.
##   Cintas  - estelas verdes finas + humo negro, generadas en MUNDO cada frame (ImmediateMesh de
##             frente a la camara, visual/dash_smoke_ribbon.gdshader). La cola se queda donde paso
##             el cuerpo. Las estelas serpentean en profundidad entre las capas de humo: un mismo
##             hilo pasa por encima del humo en un tramo y por debajo en otro.
##   Escamas - hijo `Flakes` (GPUParticles3D en mundo): verdes y ceniza.
##
## API: start(dir) / stop() para un estado sostenido (el dodge de suelo); burst(dir) para un
## impulso sin estado (el empujon aereo), que se apaga solo a los `air_emit_time`; follow(vel, on)
## cada frame para un estado que decide otro (el desplazamiento de un golpe pagado).
##
## Con `color_profile` el mismo dash cambia de color: estelas, filo y escamas salen del perfil de las
## siluetas de combate (magenta <-> cian, ver visual/mesh_afterimages.gd). Es el MISMO recurso que
## usan las siluetas, no una copia: el golpe pagado dice "esto costo barra" con un solo gradiente.

enum Kind { STREAK, HIGHLIGHT, SMOKE }

## Nivel del corte que deja el cuerpo entero (el shader lo apaga por encima de 1.5).
const CUT_OFF := 1.6
const PIXEL_TOON := "res://visual/pixel_art/shaders/pixel_toon.gdshader"

@export var tuning: DashSmokeTuning
@export var streak_material: ShaderMaterial
@export var highlight_material: ShaderMaterial
@export var smoke_material: ShaderMaterial
## Opcional: pinta estelas, highlight, filo y escamas con el `tint`/`gradient_tint` de este perfil.
## Los materiales de estela y highlight tienen que tener `use_vertex_color` prendido. Vacio = verde.
@export var color_profile: MeshAfterimagesTuning

var _body: Node3D
var _cut_meshes: Array[GeometryInstance3D] = []
var _emitting := false
var _dir := Vector3.FORWARD
var _time := 0.0
var _stop_at := -1.0
var _cut_level := CUT_OFF
var _cut_tween: Tween
var _strands: Array[Strand] = []
var _immediate: ImmediateMesh
var _ribbons: MeshInstance3D
## Cuando arranco la tanda: el gradiente corre desde aca, igual que las siluetas arrancan en `tint`.
var _gradient_start := 0.0
## El golpe pagado que lo pide acerto el sweet spot: emiten tambien las cintas `sweet_only`.
var _sweet_spot := false

## Quien escribe hoy el corte del cuerpo. El dash verde y el de los golpes pagados comparten las
## mismas instance uniforms: un dodge que cancela un golpe pagado arranca uno mientras el otro se
## rearma, y sin dueño los dos tweens se pisarian. Manda el ultimo que arranco hasta que se rearma.
static var _cut_owner: DashSmoke = null

@onready var _flakes: GPUParticles3D = get_node_or_null("Flakes") as GPUParticles3D

## Una cinta: de donde nace respecto del cuerpo y sus muestras vivas en mundo.
class Strand:
	var kind := 0
	var height := 1.0
	var half_width := 0.2
	var lifetime := 0.5
	var depth := 0.0
	var depth_swing := 0.0
	var depth_freq := 1.0
	var wobble := 0.1
	var wobble_freq := 1.0
	var rise := 0.0
	var phase := 0.0
	var travelled := 0.0
	var points := PackedVector3Array()
	var born := PackedFloat32Array()
	## 1 donde arranca un tramo nuevo: dos dashes seguidos no se unen con una banda recta.
	var starts := PackedByteArray()
	var fresh := true
	## Solo emite con sweet spot (las estelas y highlights de mas del golpe pagado).
	var sweet_only := false

func _ready() -> void:
	_immediate = ImmediateMesh.new()
	_ribbons = MeshInstance3D.new()
	_ribbons.name = "Ribbons"
	_ribbons.mesh = _immediate
	_ribbons.top_level = true
	_ribbons.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Los vertices ya estan en mundo y se mueven con el jugador: sin margen, el AABB del primer
	# frame lo recortaria contra la camara apenas la cola sale de ahi.
	_ribbons.extra_cull_margin = 16384.0
	add_child(_ribbons)
	_ribbons.global_transform = Transform3D.IDENTITY
	_build_strands()
	_tint_flakes()
	set_process(false)

## Junta las mallas del jugador que usan pixel_toon (cuerpo, ropa, brazo) y les deja el corte
## apagado con su look. Lo llama Player en _ready.
func setup(body: Node3D, visual_root: Node) -> void:
	_body = body
	_cut_meshes.clear()
	if visual_root != null:
		for node in visual_root.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			if _uses_pixel_toon(mesh):
				_cut_meshes.append(mesh)
	_apply_cut_look()
	_set_cut_level(CUT_OFF)

## Dash sostenido: emite hasta stop().
func start(dir: Vector3) -> void:
	_stop_at = -1.0
	_begin(dir)

## Impulso sin estado (empujon aereo): emite `air_emit_time` y se apaga solo.
func burst(dir: Vector3) -> void:
	_begin(dir)
	_stop_at = _time + (tuning.air_emit_time if tuning != null else 0.2)

func stop() -> void:
	if not _emitting:
		return
	_emitting = false
	_stop_at = -1.0
	if _flakes != null:
		_flakes.emitting = false
	_tween_cut(CUT_OFF, tuning.cut_out_time if tuning != null else 0.18)

## Sostenido por quien lo llama cada frame: emite mientras `active` y el cuerpo vaya al menos a
## `follow_min_speed`; si no, se apaga. Un golpe que te mueve a tirones prende y apaga solo.
## `sweet_spot` suma las estelas y highlights de mas del tuning.
func follow(velocity: Vector3, active: bool, sweet_spot := false) -> void:
	_sweet_spot = sweet_spot
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var min_speed := tuning.follow_min_speed if tuning != null else 3.0
	if not active or flat.length() < min_speed:
		stop()
		return
	if _emitting:
		_dir = flat.normalized()
		return
	start(flat)

func is_emitting() -> bool:
	return _emitting

func _process(delta: float) -> void:
	_time += delta
	if _stop_at >= 0.0 and _time >= _stop_at:
		stop()
	if _cut_level < CUT_OFF:
		_update_cut_frame()
	if _emitting:
		_sample()
	_expire()
	_rebuild()
	if not _emitting and _cut_level >= CUT_OFF and not _has_live_points():
		set_process(false)

func _begin(dir: Vector3) -> void:
	if tuning == null or _body == null:
		return
	var flat := Vector3(dir.x, 0.0, dir.z)
	_dir = flat.normalized() if flat.length_squared() > 0.0001 else -_body.global_basis.z
	if not _emitting:
		for strand in _strands:
			strand.travelled = 0.0
			strand.fresh = true
		_gradient_start = _time
	_emitting = true
	_cut_owner = self
	# El look del corte se reaplica en cada arranque: el dash verde y el de los golpes pagados
	# escriben las mismas instance uniforms del cuerpo, y cada uno trae su color de filo.
	_apply_cut_look()
	if _flakes != null:
		_flakes.restart()
		_flakes.emitting = true
	_update_cut_frame()
	_tween_cut(tuning.cut_level, tuning.cut_in_time)
	set_process(true)

func _build_strands() -> void:
	_strands.clear()
	if tuning == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var t := tuning
	for i in t.streak_count:
		var s := _new_strand(Kind.STREAK, rng.randf_range(t.streak_height.x, t.streak_height.y),
				rng.randf_range(t.streak_half_width.x, t.streak_half_width.y), t.streak_lifetime, rng)
		s.depth = rng.randf_range(-0.05, 0.2)
		s.depth_swing = rng.randf_range(t.streak_depth_swing.x, t.streak_depth_swing.y)
		s.wobble = t.streak_wobble
		s.wobble_freq = t.streak_wobble_freq
	for i in t.highlight_count:
		var h := lerpf(t.highlight_height.x, t.highlight_height.y,
				float(i) / maxf(1.0, float(t.highlight_count - 1)))
		var s := _new_strand(Kind.HIGHLIGHT, h, t.highlight_half_width, t.highlight_lifetime, rng)
		s.depth = -0.05
		s.depth_swing = 0.4
		s.wobble = t.streak_wobble * 0.6
		s.wobble_freq = t.streak_wobble_freq
	for i in t.smoke_count:
		var s := _new_strand(Kind.SMOKE, rng.randf_range(t.smoke_height.x, t.smoke_height.y),
				rng.randf_range(t.smoke_half_width.x, t.smoke_half_width.y), t.smoke_lifetime, rng)
		s.depth = lerpf(t.smoke_depth.x, t.smoke_depth.y,
				float(i) / maxf(1.0, float(t.smoke_count - 1)))
		s.wobble = t.smoke_wobble
		s.wobble_freq = t.smoke_wobble_freq
		s.rise = t.smoke_rise
	# Las de sweet spot van AL FINAL: el rng ya repartio las de siempre, asi que agregarlas no le
	# cambia la forma a ninguna de las que ya estaban tuneadas.
	for i in t.sweet_spot_extra_streaks:
		var s := _new_strand(Kind.STREAK, rng.randf_range(t.streak_height.x, t.streak_height.y),
				rng.randf_range(t.streak_half_width.x, t.streak_half_width.y), t.streak_lifetime, rng)
		s.depth = rng.randf_range(-0.05, 0.2)
		s.depth_swing = rng.randf_range(t.streak_depth_swing.x, t.streak_depth_swing.y)
		s.wobble = t.streak_wobble
		s.wobble_freq = t.streak_wobble_freq
		s.sweet_only = true
	var extra_highlights := t.highlight_count * maxi(0, t.sweet_spot_highlight_multiplier - 1)
	for i in extra_highlights:
		var h := lerpf(t.highlight_height.x, t.highlight_height.y,
				(float(i) + 0.5) / float(extra_highlights))
		var s := _new_strand(Kind.HIGHLIGHT, h, t.highlight_half_width, t.highlight_lifetime, rng)
		s.depth = -0.05
		s.depth_swing = 0.4
		s.wobble = t.streak_wobble * 0.6
		s.wobble_freq = t.streak_wobble_freq
		s.sweet_only = true

func _new_strand(kind: Kind, height: float, half_width: float, lifetime: float,
		rng: RandomNumberGenerator) -> Strand:
	var s := Strand.new()
	s.kind = kind
	s.height = height
	s.half_width = half_width
	s.lifetime = maxf(0.05, lifetime)
	s.phase = rng.randf() * TAU
	s.depth_freq = rng.randf_range(0.8, 1.8)
	_strands.append(s)
	return s

## Una muestra por cinta: nace detras del cuerpo, a su altura, corrida en profundidad respecto de
## la camara y ondulando segun lo recorrido (no segun el tiempo, asi la forma queda en el mundo).
func _sample() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var view := -cam.global_basis.z
	var depth_axis := Vector3(view.x, 0.0, view.z).normalized()
	var origin := _body.global_position - _dir * tuning.head_back_offset
	for s in _strands:
		if s.sweet_only and not _sweet_spot:
			# Fresca al volver: si no, la proxima muestra se uniria a la ultima con una banda recta.
			s.fresh = true
			continue
		var travelled := s.travelled
		if not s.fresh and not s.points.is_empty():
			travelled += Vector2(origin.x - s.points[-1].x, origin.z - s.points[-1].z).length()
		var depth := s.depth + s.depth_swing * sin(travelled * s.depth_freq * TAU * 0.5 + s.phase)
		var wobble := s.wobble * sin(travelled * s.wobble_freq * TAU * 0.5 + s.phase * 1.7)
		var p := origin + Vector3.UP * (s.height + wobble) + depth_axis * depth
		if not s.fresh and not s.points.is_empty() \
				and s.points[-1].distance_to(p) < tuning.min_sample_distance:
			continue
		s.travelled = travelled
		s.points.append(p)
		s.born.append(_time)
		s.starts.append(1 if s.fresh else 0)
		s.fresh = false

func _expire() -> void:
	for s in _strands:
		var dead := 0
		while dead < s.born.size() and _time - s.born[dead] > s.lifetime:
			dead += 1
		if dead > 0:
			s.points = s.points.slice(dead)
			s.born = s.born.slice(dead)
			s.starts = s.starts.slice(dead)
			if not s.starts.is_empty():
				s.starts[0] = 1

func _has_live_points() -> bool:
	for s in _strands:
		if not s.points.is_empty():
			return true
	return false

## Tira de frente a la camara por tramo. UV.x = edad, UV.y = a lo ancho (contrato del shader).
func _rebuild() -> void:
	_immediate.clear_surfaces()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for s in _strands:
		var mat := _material_for(s.kind)
		if mat == null:
			continue
		var first := 0
		for i in range(1, s.points.size() + 1):
			if i == s.points.size() or s.starts[i] == 1:
				_add_strip(s, first, i, mat, cam.global_position)
				first = i

func _add_strip(s: Strand, from: int, to: int, mat: ShaderMaterial, cam_pos: Vector3) -> void:
	if to - from < 2:
		return
	_immediate.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, mat)
	var tinted := color_profile != null and s.kind != Kind.SMOKE
	for i in range(from, to):
		if tinted:
			_immediate.surface_set_color(_gradient_color(s.born[i]))
		var life := _time - s.born[i]
		var age := clampf(life / s.lifetime, 0.0, 1.0)
		var p := s.points[i] + Vector3.UP * (s.rise * life)
		var tangent := s.points[mini(i + 1, to - 1)] - s.points[maxi(i - 1, from)]
		var side := tangent.cross(cam_pos - p)
		if side.length_squared() < 0.000001:
			side = Vector3.UP
		side = side.normalized() * s.half_width
		_immediate.surface_set_uv(Vector2(age, 0.0))
		_immediate.surface_add_vertex(p - side)
		_immediate.surface_set_uv(Vector2(age, 1.0))
		_immediate.surface_add_vertex(p + side)
	_immediate.surface_end()

## El color de una muestra segun CUANDO nacio, no su edad: queda fijo en el mundo y la cinta se lee
## en bandas a lo largo del recorrido, igual que las siluetas. Mismo `pingpong` que
## MeshAfterimages._ghost_tint, con su ritmo pasado a tiempo: `gradient_span` siluetas de
## `snapshot_interval` cada una. Va a lineal porque el shader no convierte el COLOR de vertice y
## las siluetas reciben su `tint` como source_color.
func _gradient_color(born: float) -> Color:
	var p := color_profile
	if not p.gradient_enabled:
		return p.tint.srgb_to_linear()
	var period := maxf(0.001, p.snapshot_interval * float(maxi(1, p.gradient_span)))
	var along := pingpong((born - _gradient_start) / period, 1.0)
	return p.tint.lerp(p.gradient_tint, along).srgb_to_linear()

func _material_for(kind: int) -> ShaderMaterial:
	match kind:
		Kind.STREAK:
			return streak_material
		Kind.HIGHLIGHT:
			return highlight_material
	return smoke_material

func _uses_pixel_toon(mesh: MeshInstance3D) -> bool:
	if mesh.mesh == null or mesh.mesh.get_surface_count() == 0:
		return false
	var mat := mesh.get_surface_override_material(0)
	if mat == null:
		mat = mesh.mesh.surface_get_material(0)
	var shader_mat := mat as ShaderMaterial
	return shader_mat != null and shader_mat.shader != null \
			and shader_mat.shader.resource_path == PIXEL_TOON

func _apply_cut_look() -> void:
	if tuning == null:
		return
	var t := tuning
	for mesh in _cut_meshes:
		mesh.set_instance_shader_parameter(&"dash_cut_color",
				color_profile.tint if color_profile != null else t.cut_edge_color)
		mesh.set_instance_shader_parameter(&"dash_cut_shape",
				Vector4(t.cut_noise, t.cut_edge_width, t.cut_edge_energy, t.cut_noise_scale))
		mesh.set_instance_shader_parameter(&"dash_cut_dither", t.cut_dither_pixel_size)

## El corte sigue al cuerpo: centro en el torso y eje = frente del dash + arriba.
func _update_cut_frame() -> void:
	if tuning == null or _body == null or not _owns_cut():
		return
	var origin := _body.global_position + Vector3.UP * tuning.cut_center_height
	var axis := _dir * tuning.cut_back_weight + Vector3.UP * tuning.cut_down_weight
	for mesh in _cut_meshes:
		mesh.set_instance_shader_parameter(&"dash_cut_origin", origin)
		mesh.set_instance_shader_parameter(&"dash_cut_axis", axis)

func _tween_cut(target: float, seconds: float) -> void:
	if _cut_tween != null and _cut_tween.is_valid():
		_cut_tween.kill()
	if seconds <= 0.0:
		_set_cut_level(target)
		return
	_cut_tween = create_tween()
	_cut_tween.tween_method(_set_cut_level, _cut_level, target, seconds)

func _set_cut_level(level: float) -> void:
	_cut_level = level
	if not _owns_cut():
		return
	for mesh in _cut_meshes:
		mesh.set_instance_shader_parameter(&"dash_cut_level", level)
	if level >= CUT_OFF and _cut_owner == self:
		_cut_owner = null

func _owns_cut() -> bool:
	return _cut_owner == null or _cut_owner == self

## Pinta la rampa inicial de las escamas desde el tuning: dos tramos constantes, verde y ceniza.
## Con `color_profile` son tres: `tint`, `gradient_tint` (si el perfil lo usa) y ceniza.
func _tint_flakes() -> void:
	if _flakes == null or tuning == null:
		return
	var ppm := _flakes.process_material as ParticleProcessMaterial
	if ppm == null:
		return
	# El material vive como sub_resource de dash_smoke.tscn y lo comparten todas sus instancias:
	# pintarlo sin copiar le cambiaria el color tambien al dash verde.
	ppm = ppm.duplicate() as ParticleProcessMaterial
	_flakes.process_material = ppm
	var ramp := GradientTexture1D.new()
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var colored := 1.0 - tuning.flake_ash_ratio
	if color_profile == null:
		g.offsets = PackedFloat32Array([0.0, colored])
		g.colors = PackedColorArray([tuning.flake_color, tuning.flake_ash_color])
	elif color_profile.gradient_enabled:
		g.offsets = PackedFloat32Array([0.0, colored * 0.5, colored])
		g.colors = PackedColorArray([color_profile.tint, color_profile.gradient_tint,
				tuning.flake_ash_color])
	else:
		g.offsets = PackedFloat32Array([0.0, colored])
		g.colors = PackedColorArray([color_profile.tint, tuning.flake_ash_color])
	ramp.gradient = g
	ppm.color_initial_ramp = ramp

class_name BodyEvapTrail extends Node3D
## Trail evaporativo continuo en segmentos con dither Bayer 4x4 (port de TrailDashVerde en
## tools/art_sources/slash_vfx_anatomy.blend). Seis cintas principales (4 carriles en ladrillo) +
## seis hebras finas brillantes (2 carriles) ancladas a los 6 huesos del Skeleton3D:
##   - Durante el dash / burst nacen 100 % continuas y unidas sin costuras.
##   - Tras un breve HoldTime (+ jitter por segmento), cada ladrillo se separa hacia arriba (+Y) a
##     su propia velocidad, deriva suavemente a los lados y hacia atras (nunca hacia el jugador),
##     suaviza sus bordes locales a una brizna ovalada, se enfria por la paleta de 5 paradas y se
##     evapora en puntos Bayer 4x4.
##
## API reusable para dash terrestre (`start`/`stop`), airdash (`burst`), y a futuro sweetspot o
## cargados (con otro .tres de tuning y/o materiales de 5 paradas).

const BODY_DITHER_SHADER := preload("res://visual/body_dash_cut.gdshader")

@export var tuning: BodyEvapTrailTuning
@export var main_material: ShaderMaterial
@export var thread_material: ShaderMaterial

## Referencia de arco de una tanda de emision; al terminar el dash queda congelada para que los
## segmentos de esa estela no se encojan ni retraigan hacia el jugador al encadenar otro dash.
class DashRun:
	var head_arc := 0.0

## Estado de un carril transversal en construccion (punta abierta entre el ultimo corte y el hueso).
class OpenLane:
	var v0 := 0.0
	var v1 := 1.0
	var next_cut_arc := 0.28
	var open_p := Vector3.ZERO
	var open_side := Vector3.RIGHT
	var open_arc := 0.0
	var open_born := 0.0
	var has_open := false

## Segmento independiente ya cortado en mundo, listo para esperar HoldTime y evaporarse hacia +Y.
class Seg:
	var is_thread := false
	var run: DashRun
	var p0 := Vector3.ZERO
	var p1 := Vector3.ZERO
	var side0 := Vector3.RIGHT
	var side1 := Vector3.RIGHT
	var arc0 := 0.0
	var arc1 := 0.0
	var v0 := 0.0
	var v1 := 1.0
	var born := 0.0
	var delay := 0.0
	var rise := 1.0
	var lateral := 0.0
	var back := 0.15
	var seed_value := 0.0
	var forward_dir := Vector3.FORWARD
	var side_dir := Vector3.RIGHT
	## Progreso de evaporacion sin clampear, calculado una vez por frame en `_expire_segments`.
	var evap := 0.0

## Buffers de una capa (cintas o hebras) que se reusan frame a frame: quads indexados de 4 vertices.
class LayerBuf:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var quads := 0

## Flujo continuo de una capa (cinta principal o hebra) sobre un hueso del esqueleto.
class LayerStream:
	var is_thread := false
	var phase := 0.0
	var twist_sign := 1.0
	var has_prev := false
	var raw_prev := Vector3.ZERO
	var prev_p := Vector3.ZERO
	var prev_side := Vector3.RIGHT
	var prev_tan := Vector3.FORWARD
	var prev_arc := 0.0
	var run: DashRun
	var lanes: Array[OpenLane] = []

## Anclaje de uno de los 6 huesos del cuerpo (cada hueso lleva su cinta principal y su hebra fina).
class Anchor:
	var bone_name := &""
	var bone_idx := -1
	var socket := Vector3.ZERO
	var main_stream: LayerStream
	var thread_stream: LayerStream

var _body: CharacterBody3D
var _skeleton: Skeleton3D
var _last_handedness := 1.0
var _active_tuning: BodyEvapTrailTuning
var _anchors: Array[Anchor] = []
var _segments: Array[Seg] = []
var _body_meshes: Array[MeshInstance3D] = []
var _body_materials: Array[ShaderMaterial] = []
var _body_dither_amount := 0.0
var _body_dither_tween: Tween
var _body_dither_applied := false
var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _emitting := false
var _stop_at := -1.0
var _dash_dir := Vector3.FORWARD
var _mesh: ArrayMesh
var _ribbons: MeshInstance3D
var _main_buf := LayerBuf.new()
var _thread_buf := LayerBuf.new()

func _ready() -> void:
	if tuning == null:
		tuning = BodyEvapTrailTuning.new()
	_active_tuning = tuning
	_rng.seed = 4219
	_mesh = ArrayMesh.new()
	_ribbons = MeshInstance3D.new()
	_ribbons.name = "Ribbons"
	_ribbons.mesh = _mesh
	_ribbons.top_level = true
	_ribbons.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Vertices en mundo que viajan con el jugador: sin margen el AABB del primer frame los recorta.
	_ribbons.extra_cull_margin = 16384.0
	add_child(_ribbons)
	_ribbons.global_transform = Transform3D.IDENTITY
	set_process(false)

## Conecta el trail al Player y ubica el Skeleton3D. Lo llama Player en _ready().
func setup(body: CharacterBody3D, visual_root: Node = null) -> void:
	if _body != null and _body.has_signal(&"respawned") \
			and _body.is_connected(&"respawned", _on_body_respawned):
		_body.disconnect(&"respawned", _on_body_respawned)
	_body = body
	_skeleton = _find_skeleton(visual_root)
	if _skeleton != null:
		var det := _skeleton.global_basis.determinant()
		_last_handedness = -1.0 if det < 0.0 else 1.0
	if _body != null and _body.has_signal(&"respawned") \
			and not _body.is_connected(&"respawned", _on_body_respawned):
		_body.connect(&"respawned", _on_body_respawned)
	_collect_body_meshes(visual_root)
	_build_anchors()

## True si el trail esta activo y configurado para reemplazar a DashSmoke en dash terrestre/aereo.
func replaces_dash_smoke() -> bool:
	return tuning != null and tuning.enabled and tuning.replace_dash_smoke

## Emision continua hasta llamar `stop()` (ej. dodge terrestre o desplazamientos sostenidos).
func start(dir := Vector3.ZERO, override_tuning: BodyEvapTrailTuning = null) -> void:
	_stop_at = -1.0
	_begin(dir, override_tuning)

## Emision temporizada (ej. airdash / empujon aereo, sweetspot, cargados).
## Si `duration <= 0`, usa `air_burst_duration` del tuning.
func burst(dir := Vector3.ZERO, duration := -1.0, override_tuning: BodyEvapTrailTuning = null) -> void:
	_begin(dir, override_tuning)
	if not _emitting:
		return
	var dur := duration if duration > 0.0 else _active_tuning.air_burst_duration
	_stop_at = _time + maxf(0.02, dur)

## Detiene la generacion de segmentos nuevos y cierra limpiamente las puntas abiertas para que se
## evaporen hacia arriba sin cortes ni retracciones.
func stop() -> void:
	if not _emitting:
		return
	_flush_open_lanes()
	_emitting = false
	_stop_at = -1.0
	if _body_dither_applied or _body_dither_amount > 0.0:
		var out_t := _active_tuning.body_dither_out_time if _active_tuning != null else 0.0
		_tween_body_dither(0.0, out_t)

func is_emitting() -> bool:
	return _emitting

## Tinte runtime por instancia. Blanco = manda la paleta de 5 paradas del material.
func set_tint(color: Color) -> void:
	if _ribbons != null:
		_ribbons.set_instance_shader_parameter(&"tint_color", color)

## Limpia todos los segmentos vivos de inmediato (respawn / teleport).
func clear() -> void:
	_emitting = false
	_stop_at = -1.0
	_segments.clear()
	_clear_body_dither()
	for a in _anchors:
		_reset_stream(a.main_stream)
		_reset_stream(a.thread_stream)
	if _mesh != null:
		_mesh.clear_surfaces()
	set_process(false)

func _process(delta: float) -> void:
	if _body == null or _active_tuning == null:
		set_process(false)
		return
	_time += delta
	if _body_dither_applied:
		_apply_body_dither_look()
	if _emitting:
		if _stop_at >= 0.0 and _time >= _stop_at:
			stop()
		else:
			_sample_all()
	_expire_segments()
	_rebuild()
	if not _emitting and not _body_dither_applied and _segments.is_empty():
		_mesh.clear_surfaces()
		set_process(false)

func _on_body_respawned(_offset: Vector3) -> void:
	clear()

func _begin(dir: Vector3, override_tuning: BodyEvapTrailTuning) -> void:
	_active_tuning = override_tuning if override_tuning != null else tuning
	if _body == null or _active_tuning == null or not _active_tuning.enabled:
		return
	if _emitting:
		_flush_open_lanes()
	if _anchors.size() != maxi(_active_tuning.socket_bones.size(), _active_tuning.socket_offsets.size()):
		_build_anchors()
	if dir.length_squared() > 0.0001:
		_dash_dir = dir.normalized()
	else:
		_dash_dir = -_body.global_basis.z
	for a in _anchors:
		_start_stream(a.main_stream, maxi(1, _active_tuning.main_lanes))
		_start_stream(a.thread_stream, maxi(1, _active_tuning.thread_lanes))
	_emitting = true
	if _active_tuning.body_dither_enabled:
		_apply_body_dither_look()
		_tween_body_dither(1.0, _active_tuning.body_dither_in_time)
	elif _body_dither_applied:
		_clear_body_dither()
	set_process(true)
	_sample_all()

func _build_anchors() -> void:
	_anchors.clear()
	var t := _active_tuning if _active_tuning != null else tuning
	if t == null:
		return
	var count := maxi(t.socket_bones.size(), t.socket_offsets.size())
	for i in count:
		var a := Anchor.new()
		a.socket = t.socket_offsets[i] if i < t.socket_offsets.size() else Vector3.ZERO
		_bind_anchor_bone(a, t.socket_bones[i] if i < t.socket_bones.size() else &"")
		a.main_stream = LayerStream.new()
		a.main_stream.is_thread = false
		a.main_stream.phase = float(i) / float(maxi(count, 1)) * TAU
		a.main_stream.twist_sign = 1.0 if (i % 2 == 0) else -1.0
		a.thread_stream = LayerStream.new()
		a.thread_stream.is_thread = true
		a.thread_stream.phase = (float(i) / float(maxi(count, 1)) + 0.37) * TAU
		a.thread_stream.twist_sign = -1.0 if (i % 2 == 0) else 1.0
		_anchors.append(a)

func _bind_anchor_bone(a: Anchor, bone_name: StringName) -> void:
	a.bone_name = bone_name
	if _skeleton == null or bone_name == &"":
		a.bone_idx = -1
		return
	a.bone_idx = _skeleton.find_bone(String(bone_name))
	if a.bone_idx < 0:
		push_warning("BodyEvapTrail: no existe el hueso %s; usando offset local al Player." % bone_name)

func _start_stream(st: LayerStream, lane_count: int) -> void:
	st.has_prev = false
	st.prev_arc = 0.0
	st.prev_tan = _dash_dir
	st.run = DashRun.new()
	st.lanes.clear()
	var seg_len := maxf(0.05, _active_tuning.segment_length)
	for l in lane_count:
		var lane := OpenLane.new()
		lane.v0 = float(l) / float(lane_count)
		lane.v1 = float(l + 1) / float(lane_count)
		# Escalonado en ladrillo: carriles pares cortan en 1.0*L, impares en 0.5*L.
		lane.next_cut_arc = seg_len if (l % 2 == 0) else seg_len * 0.5
		lane.has_open = false
		st.lanes.append(lane)

func _reset_stream(st: LayerStream) -> void:
	if st == null:
		return
	st.has_prev = false
	st.prev_arc = 0.0
	st.lanes.clear()

func _sample_all() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cam_pos := cam.global_position
	var body_xf := _body.global_transform
	var sk_xf := Transform3D.IDENTITY
	if _skeleton != null:
		sk_xf = _skeleton.global_transform
		var det := sk_xf.basis.determinant()
		var handedness := -1.0 if det < 0.0 else 1.0
		if handedness != _last_handedness:
			_last_handedness = handedness
			_flush_open_lanes()
			for a in _anchors:
				_start_stream(a.main_stream, maxi(1, _active_tuning.main_lanes))
				_start_stream(a.thread_stream, maxi(1, _active_tuning.thread_lanes))

	var t := _active_tuning
	for i in _anchors.size():
		var a := _anchors[i]
		a.socket = t.socket_offsets[i] if i < t.socket_offsets.size() else Vector3.ZERO
		var desired_bone: StringName = t.socket_bones[i] if i < t.socket_bones.size() else &""
		if desired_bone != a.bone_name:
			_bind_anchor_bone(a, desired_bone)
		var raw_world: Vector3
		if _skeleton != null and a.bone_idx >= 0:
			raw_world = sk_xf * (_skeleton.get_bone_global_pose(a.bone_idx) * a.socket)
		else:
			raw_world = body_xf * a.socket
		_advance_stream(a.main_stream, raw_world, cam_pos)
		if t.threads_enabled:
			_advance_stream(a.thread_stream, raw_world, cam_pos)

func _advance_stream(st: LayerStream, raw_world: Vector3, cam_pos: Vector3) -> void:
	var t := _active_tuning
	if not st.has_prev:
		var side0 := _compute_ribbon_side(raw_world, _dash_dir, cam_pos, 0.0, st)
		st.has_prev = true
		st.raw_prev = raw_world
		st.prev_p = raw_world
		st.prev_side = side0
		st.prev_tan = _dash_dir
		st.prev_arc = 0.0
		for lane in st.lanes:
			lane.open_p = raw_world
			lane.open_side = side0
			lane.open_arc = 0.0
			lane.open_born = _time
			lane.has_open = true
		return

	var delta_vec := raw_world - st.raw_prev
	var step_dist := delta_vec.length()
	if step_dist < 0.002:
		return
	if step_dist > t.max_segment_length:
		_flush_stream_lanes(st)
		_start_stream(st, st.lanes.size())
		_advance_stream(st, raw_world, cam_pos)
		return

	var tan_dir := delta_vec / step_dist
	var prev_arc := st.prev_arc
	var new_arc := prev_arc + step_dist
	var curr_p := _apply_wobble(raw_world, tan_dir, cam_pos, new_arc, st)
	var curr_side := _compute_ribbon_side(curr_p, tan_dir, cam_pos, new_arc, st)
	var seg_len := maxf(0.05, t.segment_length)

	for lane in st.lanes:
		if not lane.has_open:
			lane.open_p = st.prev_p
			lane.open_side = st.prev_side
			lane.open_arc = prev_arc
			lane.open_born = _time
			lane.has_open = true
		while new_arc >= lane.next_cut_arc:
			var frac := clampf((lane.next_cut_arc - prev_arc) / step_dist, 0.0, 1.0)
			var cut_raw := st.raw_prev.lerp(raw_world, frac)
			var cut_arc := lane.next_cut_arc
			var cut_p := _apply_wobble(cut_raw, tan_dir, cam_pos, cut_arc, st)
			var cut_side := _compute_ribbon_side(cut_p, tan_dir, cam_pos, cut_arc, st)
			_spawn_segment(st, lane, cut_p, cut_side, cut_arc, tan_dir, cam_pos)
			lane.open_p = cut_p
			lane.open_side = cut_side
			lane.open_arc = cut_arc
			lane.open_born = _time
			lane.next_cut_arc += seg_len

	st.raw_prev = raw_world
	st.prev_p = curr_p
	st.prev_side = curr_side
	st.prev_tan = tan_dir
	st.prev_arc = new_arc
	if st.run != null:
		st.run.head_arc = new_arc

func _flush_open_lanes() -> void:
	for a in _anchors:
		_flush_stream_lanes(a.main_stream)
		_flush_stream_lanes(a.thread_stream)

func _flush_stream_lanes(st: LayerStream) -> void:
	if st == null or not st.has_prev:
		return
	var cam := get_viewport().get_camera_3d()
	var cam_pos := cam.global_position if cam != null else (st.prev_p + Vector3.BACK)
	for lane in st.lanes:
		if lane.has_open and st.prev_arc - lane.open_arc > 0.005:
			_spawn_segment(st, lane, st.prev_p, st.prev_side, st.prev_arc, st.prev_tan, cam_pos)
		lane.has_open = false

func _spawn_segment(st: LayerStream, lane: OpenLane, p1: Vector3, side1: Vector3, arc1: float,
		tan_dir: Vector3, cam_pos: Vector3) -> void:
	var t := _active_tuning
	var seg := Seg.new()
	seg.is_thread = st.is_thread
	seg.run = st.run
	seg.p0 = lane.open_p
	seg.p1 = p1
	seg.side0 = lane.open_side
	seg.side1 = side1
	seg.arc0 = lane.open_arc
	seg.arc1 = arc1
	seg.v0 = lane.v0
	seg.v1 = lane.v1
	seg.born = _time
	seg.delay = _rng.randf_range(minf(t.seg_delay_min, t.seg_delay_max),
			maxf(t.seg_delay_min, t.seg_delay_max))
	seg.rise = _rng.randf_range(minf(t.seg_rise_min, t.seg_rise_max),
			maxf(t.seg_rise_min, t.seg_rise_max))
	seg.lateral = _rng.randf_range(-t.seg_lateral_max, t.seg_lateral_max)
	seg.back = _rng.randf_range(minf(t.seg_back_min, t.seg_back_max),
			maxf(t.seg_back_min, t.seg_back_max))
	seg.seed_value = _rng.randf()
	seg.forward_dir = tan_dir
	var lat := tan_dir.cross(Vector3.UP)
	if lat.length_squared() < 0.0001:
		lat = tan_dir.cross(cam_pos - p1)
	if lat.length_squared() < 0.0001:
		lat = Vector3.RIGHT
	seg.side_dir = lat.normalized()
	_segments.append(seg)

func _apply_wobble(raw_pos: Vector3, tan_dir: Vector3, cam_pos: Vector3, arc: float,
		st: LayerStream) -> Vector3:
	var t := _active_tuning
	var amp := t.thread_wobble_amplitude if st.is_thread else t.main_wobble_amplitude
	if amp <= 0.0001:
		return raw_pos
	var freq := (t.thread_wobble_frequency if st.is_thread else t.main_wobble_frequency) * TAU
	var env := smoothstep(0.0, 0.35, arc)
	var cam_side := _camera_side(raw_pos, tan_dir, cam_pos)
	var cam_up := cam_side.cross(tan_dir).normalized()
	var wa := sin(arc * freq + st.phase) * amp * env
	var wb := cos(arc * freq * 0.73 + st.phase * 1.4) * amp * 0.5 * env
	return raw_pos + cam_side * wa + cam_up * wb

func _compute_ribbon_side(pos: Vector3, tan_dir: Vector3, cam_pos: Vector3, arc: float,
		st: LayerStream) -> Vector3:
	var t := _active_tuning
	var cam_side := _camera_side(pos, tan_dir, cam_pos)
	var twist_deg := t.thread_twist_degrees if st.is_thread else t.main_twist_degrees
	var trail_len := maxf(0.2, t.thread_trail_length if st.is_thread else t.main_trail_length)
	var twist_rad := deg_to_rad(twist_deg) * (arc / trail_len) * st.twist_sign
	return cam_side.rotated(tan_dir, twist_rad)

func _camera_side(pos: Vector3, tan_dir: Vector3, cam_pos: Vector3) -> Vector3:
	var side := tan_dir.cross(cam_pos - pos)
	if side.length_squared() < 0.000001:
		side = tan_dir.cross(Vector3.UP)
		if side.length_squared() < 0.000001:
			side = Vector3.RIGHT
	return side.normalized()

## Progreso de evaporacion (sin clampear arriba) de un segmento: combina el tiempo real de nacimiento
## con una ola espacial (`evap_wave_duration`) desde donde empezo el dash (arc = 0) hasta donde
## termino (arc = head_arc), para que incluso en dashes muy rapidos desaparezca claramente de inicio
## a fin y nunca todo a la vez.
func _segment_evap_raw(seg: Seg) -> float:
	var t := _active_tuning
	var hold := t.thread_hold_time if seg.is_thread else t.main_hold_time
	var evap_dur := maxf(0.05, t.thread_evap_duration if seg.is_thread else t.main_evap_duration)
	var head_arc := seg.run.head_arc if seg.run != null else seg.arc1
	var dash_progress := clampf(seg.arc1 / maxf(head_arc, 0.25), 0.0, 1.0)
	var wave_delay := dash_progress * t.evap_wave_duration
	return (_time - (seg.born + hold + wave_delay + seg.delay)) / evap_dur

func _expire_segments() -> void:
	if _segments.is_empty():
		return
	var write_idx := 0
	for i in _segments.size():
		var seg := _segments[i]
		seg.evap = _segment_evap_raw(seg)
		if seg.evap < 1.0:
			_segments[write_idx] = seg
			write_idx += 1
	if write_idx < _segments.size():
		_segments.resize(write_idx)

## Arma la malla del frame en una sola pasada sobre los segmentos: cada capa llena sus arrays
## (quads indexados de 4 vertices) y se sube con un `add_surface_from_arrays` por capa. Antes se
## armaba con ImmediateMesh vertice a vertice (24 llamadas por quad y dos pasadas por la lista), lo
## que con ~650 ladrillos vivos por dash trababa el frame. El resultado visual es el mismo.
func _rebuild() -> void:
	_mesh.clear_surfaces()
	var t := _active_tuning
	var draw_threads := t.threads_enabled and thread_material != null
	_main_buf.quads = 0
	_thread_buf.quads = 0
	_reserve(_main_buf, _segments.size() + _anchors.size() * maxi(1, t.main_lanes))
	if draw_threads:
		_reserve(_thread_buf, _segments.size() + _anchors.size() * maxi(1, t.thread_lanes))

	var main_head := t.main_head_width
	var main_tip := t.main_tip_width
	var main_taper := t.main_taper_exponent
	var main_rise := t.main_rise_mult
	var thr_head := t.thread_head_width
	var thr_tip := t.thread_tip_width
	var thr_taper := t.thread_taper_exponent
	var thr_rise := t.thread_rise_mult
	var rise_power := t.seg_rise_power

	# 1. Segmentos ya cortados (mantienen posicion en mundo y al evaporarse flotan hacia +Y).
	for seg in _segments:
		var is_thread := seg.is_thread
		if is_thread and not draw_threads:
			continue
		var buf := _thread_buf if is_thread else _main_buf
		var head_w := thr_head if is_thread else main_head
		var tip_w := thr_tip if is_thread else main_tip
		var taper_exp := thr_taper if is_thread else main_taper
		var evap_life := clampf(seg.evap, 0.0, 1.0)
		var head_arc := seg.run.head_arc if seg.run != null else seg.arc1
		# El largo visible siempre cubre el desplazamiento entero del dash (3 m, 10 m, etc.): nunca se
		# recorta por un techo fijo de metros.
		var span := maxf(head_arc, 0.25)
		var u0 := clampf((head_arc - seg.arc0) / span, 0.0, 1.0)
		var u1 := clampf((head_arc - seg.arc1) / span, 0.0, 1.0)
		var half0 := lerpf(tip_w, head_w, pow(1.0 - u0, taper_exp)) * 0.5
		var half1 := lerpf(tip_w, head_w, pow(1.0 - u1, taper_exp)) * 0.5

		var offset := Vector3.ZERO
		if evap_life > 0.0:
			var dy := pow(evap_life, rise_power) * seg.rise * (thr_rise if is_thread else main_rise)
			offset = Vector3(0.0, dy, 0.0) \
					+ seg.side_dir * (evap_life * seg.lateral) \
					- seg.forward_dir * (evap_life * seg.back)

		var a0 := seg.v0 * 2.0 - 1.0
		var a1 := seg.v1 * 2.0 - 1.0
		var p0 := seg.p0 + offset
		var p1 := seg.p1 + offset
		_add_quad(buf,
				p0 + seg.side0 * (a0 * half0), p0 + seg.side0 * (a1 * half0),
				p1 + seg.side1 * (a0 * half1), p1 + seg.side1 * (a1 * half1),
				u0, u1, seg.v0, seg.v1,
				Color(seg.seed_value, evap_life, u0, 1.0), Color(seg.seed_value, evap_life, u1, 1.0))

	# 2. Puntas abiertas pegadas al hueso mientras el dash sigue emitiendo (evap_life = 0).
	if _emitting:
		for a in _anchors:
			_add_open_tips(_main_buf, a.main_stream, main_head, main_tip, main_taper)
			if draw_threads:
				_add_open_tips(_thread_buf, a.thread_stream, thr_head, thr_tip, thr_taper)

	if main_material != null:
		_commit_layer(_main_buf, main_material)
	if draw_threads:
		_commit_layer(_thread_buf, thread_material)

func _add_open_tips(buf: LayerBuf, st: LayerStream, head_w: float, tip_w: float,
		taper_exp: float) -> void:
	if st == null or not st.has_prev:
		return
	var head_arc := st.run.head_arc if st.run != null else st.prev_arc
	var span := maxf(head_arc, 0.25)
	var seed_val := fposmod(st.phase / TAU, 1.0)
	var half1 := head_w * 0.5
	for lane in st.lanes:
		if not lane.has_open or st.prev_arc - lane.open_arc <= 0.001:
			continue
		var u0 := clampf((head_arc - lane.open_arc) / span, 0.0, 1.0)
		var half0 := lerpf(tip_w, head_w, pow(1.0 - u0, taper_exp)) * 0.5
		var a0 := lane.v0 * 2.0 - 1.0
		var a1 := lane.v1 * 2.0 - 1.0
		_add_quad(buf,
				lane.open_p + lane.open_side * (a0 * half0), lane.open_p + lane.open_side * (a1 * half0),
				st.prev_p + st.prev_side * (a0 * half1), st.prev_p + st.prev_side * (a1 * half1),
				u0, 0.0, lane.v0, lane.v1,
				Color(seed_val, 0.0, u0, 1.0), Color(seed_val, 0.0, 0.0, 1.0))

## Garantiza lugar para `quads` quads. Los arrays solo crecen (se reusan entre frames); los indices
## de cada quad son fijos, asi que se escriben una sola vez al crecer.
func _reserve(buf: LayerBuf, quads: int) -> void:
	var have := buf.verts.size() >> 2
	if quads <= have:
		return
	var n := maxi(quads, have * 2)
	buf.verts.resize(n * 4)
	buf.uvs.resize(n * 4)
	buf.uv2s.resize(n * 4)
	buf.colors.resize(n * 4)
	buf.indices.resize(n * 6)
	for q in range(have, n):
		var v := q * 4
		var i := q * 6
		# Mismos dos triangulos que antes: q00 -> q01 -> q10 y q10 -> q01 -> q11.
		buf.indices[i] = v
		buf.indices[i + 1] = v + 1
		buf.indices[i + 2] = v + 2
		buf.indices[i + 3] = v + 2
		buf.indices[i + 4] = v + 1
		buf.indices[i + 5] = v + 3
		# UV2 = coordenadas locales del ladrillo, iguales en todos los quads.
		buf.uv2s[v] = Vector2(0.0, 0.0)
		buf.uv2s[v + 1] = Vector2(0.0, 1.0)
		buf.uv2s[v + 2] = Vector2(1.0, 0.0)
		buf.uv2s[v + 3] = Vector2(1.0, 1.0)

func _add_quad(buf: LayerBuf, q00: Vector3, q01: Vector3, q10: Vector3, q11: Vector3,
		u0: float, u1: float, v0: float, v1: float, c0: Color, c1: Color) -> void:
	var v := buf.quads * 4
	buf.verts[v] = q00
	buf.verts[v + 1] = q01
	buf.verts[v + 2] = q10
	buf.verts[v + 3] = q11
	buf.uvs[v] = Vector2(u0, v0)
	buf.uvs[v + 1] = Vector2(u0, v1)
	buf.uvs[v + 2] = Vector2(u1, v0)
	buf.uvs[v + 3] = Vector2(u1, v1)
	buf.colors[v] = c0
	buf.colors[v + 1] = c0
	buf.colors[v + 2] = c1
	buf.colors[v + 3] = c1
	buf.quads += 1

func _commit_layer(buf: LayerBuf, mat: ShaderMaterial) -> void:
	if buf.quads == 0:
		return
	var nv := buf.quads * 4
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = buf.verts.slice(0, nv)
	arrays[Mesh.ARRAY_TEX_UV] = buf.uvs.slice(0, nv)
	arrays[Mesh.ARRAY_TEX_UV2] = buf.uv2s.slice(0, nv)
	arrays[Mesh.ARRAY_COLOR] = buf.colors.slice(0, nv)
	arrays[Mesh.ARRAY_INDEX] = buf.indices.slice(0, buf.quads * 6)
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh.surface_set_material(_mesh.get_surface_count() - 1, mat)

func _find_skeleton(root: Node) -> Skeleton3D:
	if root == null:
		return null
	if root is Skeleton3D:
		return root as Skeleton3D
	for child in root.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

## Recolecta las mallas skineadas del modelo del personaje (Mannequin, Poncho, Hombrera, Brazo,
## BrazoHuesos) y prepara un ShaderMaterial de dithering verde brillante por malla conservando su
## textura base para el fundido de entrada/salida.
func _collect_body_meshes(visual_root: Node) -> void:
	_clear_body_dither()
	_body_meshes.clear()
	_body_materials.clear()
	if visual_root == null:
		return
	for node in visual_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := node as MeshInstance3D
		if mesh_inst == null or mesh_inst.skin == null or mesh_inst.mesh == null:
			continue
		var dither_mat := _build_body_dither_material(mesh_inst)
		_body_meshes.append(mesh_inst)
		_body_materials.append(dither_mat)

func _build_body_dither_material(mesh_inst: MeshInstance3D) -> ShaderMaterial:
	var dither_mat := ShaderMaterial.new()
	dither_mat.shader = BODY_DITHER_SHADER
	var base_mat: Material = mesh_inst.get_surface_override_material(0)
	if base_mat == null and mesh_inst.mesh.get_surface_count() > 0:
		base_mat = mesh_inst.mesh.surface_get_material(0)
	if base_mat is StandardMaterial3D:
		var std := base_mat as StandardMaterial3D
		dither_mat.set_shader_parameter(&"albedo_color", std.albedo_color)
		if std.albedo_texture != null:
			dither_mat.set_shader_parameter(&"has_albedo_texture", true)
			dither_mat.set_shader_parameter(&"albedo_texture", std.albedo_texture)
		if std.emission_enabled:
			dither_mat.set_shader_parameter(&"emission_color", std.emission)
			dither_mat.set_shader_parameter(&"emission_energy", std.emission_energy_multiplier)
	elif base_mat is ShaderMaterial:
		var sm := base_mat as ShaderMaterial
		var tex: Variant = sm.get_shader_parameter(&"albedo_texture")
		if tex is Texture2D:
			dither_mat.set_shader_parameter(&"has_albedo_texture", true)
			dither_mat.set_shader_parameter(&"albedo_texture", tex)
		var em_col: Variant = sm.get_shader_parameter(&"emission_color")
		if em_col is Color:
			dither_mat.set_shader_parameter(&"emission_color", em_col)
		var em_gain: Variant = sm.get_shader_parameter(&"emission_gain")
		if em_gain is float:
			dither_mat.set_shader_parameter(&"emission_energy", em_gain)
	dither_mat.set_shader_parameter(&"dither_amount", 0.0)
	return dither_mat

func _apply_body_dither_look() -> void:
	var t := _active_tuning
	if t == null:
		return
	for mat in _body_materials:
		mat.set_shader_parameter(&"dither_color", t.body_dither_color)
		mat.set_shader_parameter(&"dither_energy", t.body_dither_energy)
		mat.set_shader_parameter(&"dither_coverage", t.body_dither_coverage)
		mat.set_shader_parameter(&"dither_noise", t.body_dither_noise)
		mat.set_shader_parameter(&"dither_noise_scale", t.body_dither_noise_scale)
		mat.set_shader_parameter(&"dither_pixel_size", t.body_dither_pixel_size)

func _tween_body_dither(target: float, seconds: float) -> void:
	if _body_dither_tween != null and _body_dither_tween.is_valid():
		_body_dither_tween.kill()
	if seconds <= 0.0:
		_set_body_dither_amount(target)
		return
	_body_dither_tween = create_tween()
	_body_dither_tween.tween_method(_set_body_dither_amount, _body_dither_amount, target, seconds)

func _set_body_dither_amount(amount: float) -> void:
	_body_dither_amount = clampf(amount, 0.0, 1.0)
	if _body_dither_amount > 0.001:
		if not _body_dither_applied:
			for i in _body_meshes.size():
				if is_instance_valid(_body_meshes[i]):
					_body_meshes[i].material_override = _body_materials[i]
			_body_dither_applied = true
		for mat in _body_materials:
			mat.set_shader_parameter(&"dither_amount", _body_dither_amount)
	else:
		_release_body_dither_override()

func _clear_body_dither() -> void:
	if _body_dither_tween != null and _body_dither_tween.is_valid():
		_body_dither_tween.kill()
	_body_dither_amount = 0.0
	_release_body_dither_override()

func _release_body_dither_override() -> void:
	if not _body_dither_applied:
		return
	for mesh_inst in _body_meshes:
		if is_instance_valid(mesh_inst):
			mesh_inst.material_override = null
	_body_dither_applied = false

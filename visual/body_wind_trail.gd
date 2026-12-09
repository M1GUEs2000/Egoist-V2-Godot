class_name BodyWindTrail extends Node3D
## Trails de viento transparente luminoso en el cuerpo del Player: 6 cintas en mundo desde la
## espalda hasta las piernas, con ritmo escalonado (4 activas y 2 en pausa en todo momento),
## gruesas al nacer en el cuerpo y afinandose hacia la punta. Se encienden cuando el Player alcanza
## las velocidades de landing roll (horizontal o de caida) y usan visual/body_wind_trail.gdshader
## para aclarar y desenfocar gaussianamente el fondo detras de cada estela.
##
## Disenado en Blender (escena TrailAire de tools/art_sources/slash_vfx_anatomy.blend) y portado a
## cintas dinamicas en mundo (ImmediateMesh top_level, mismo patron que HandHeatTrail y DashSmoke).

@export var tuning: BodyWindTrailTuning
@export var trail_material: ShaderMaterial

## Estado vivo de una de las 6 cintas del cuerpo.
class Strand:
	var bone_name := &""
	var bone_idx := -1
	var socket := Vector3.ZERO
	var phase := 0.0
	var seed_value := 0.0
	var target_length := 3.2
	var twist_sign := 1.0
	var travelled := 0.0
	var raw_last := Vector3.ZERO
	var points := PackedVector3Array()
	var born := PackedFloat32Array()
	var arcs := PackedFloat32Array()
	var glows := PackedFloat32Array()
	var alphas := PackedFloat32Array()
	## 1 donde arranca un tramo nuevo: cada relevo de ciclo o teleport abre una cinta aparte.
	var starts := PackedByteArray()
	var fresh := true

var _body: Player
var _skeleton: Skeleton3D
var _last_handedness := 1.0
var _strands: Array[Strand] = []
var _time := 0.0
var _cycle_time := 0.0
var _global_intensity := 0.0
var _burst_active := false
var _burst_started_at := 0.0
var _burst_stop_at := -1.0
var _immediate: ImmediateMesh
var _ribbons: MeshInstance3D
var _dist_scratch := PackedFloat32Array()

func _ready() -> void:
	if tuning == null:
		tuning = BodyWindTrailTuning.new()
	_immediate = ImmediateMesh.new()
	_ribbons = MeshInstance3D.new()
	_ribbons.name = "Ribbons"
	_ribbons.mesh = _immediate
	_ribbons.top_level = true
	_ribbons.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Vertices en mundo que viajan con el jugador: sin margen el AABB del primer frame los recorta.
	_ribbons.extra_cull_margin = 16384.0
	add_child(_ribbons)
	_ribbons.global_transform = Transform3D.IDENTITY
	_build_strands()
	set_process(false)

## Conecta el efecto al Player y ubica el Skeleton3D. Lo llama Player en _ready().
func setup(body: Player, visual_root: Node = null) -> void:
	if _body != null and _body.respawned.is_connected(_on_body_respawned):
		_body.respawned.disconnect(_on_body_respawned)
	_body = body
	_skeleton = _find_skeleton(visual_root)
	if _skeleton != null:
		var det := _skeleton.global_basis.determinant()
		_last_handedness = -1.0 if det < 0.0 else 1.0
	if _body != null:
		if not _body.respawned.is_connected(_on_body_respawned):
			_body.respawned.connect(_on_body_respawned)
		_build_strands()
		set_process(true)
	else:
		set_process(false)

## Dispara el burst luminoso de evento (wall jump, Wall Bounce, salto del rol, dash jump, zona
## verde): enciende las cintas del cuerpo con gradiente de brillo que empieza fuerte y va perdiendo
## intensidad a lo largo de la cinta y del burst.
func burst() -> void:
	if _body == null or tuning == null or not tuning.enabled:
		return
	_burst_active = true
	_burst_started_at = _time
	_burst_stop_at = _time + maxf(0.05, tuning.event_burst_duration)
	_global_intensity = 1.0

## Corta solo el burst de evento; si el jugador sigue a velocidad de landing roll el trail normal
## continua activo.
func stop_burst() -> void:
	_burst_active = false
	_burst_stop_at = -1.0

## Tinte runtime por instancia. Blanco = manda el material (.tres).
func set_tint(color: Color) -> void:
	if _ribbons != null:
		_ribbons.set_instance_shader_parameter(&"tint_color", color)

## Corta todas las cintas de inmediato (util en respawn o teleport).
func clear() -> void:
	stop_burst()
	for s in _strands:
		s.points.clear()
		s.born.clear()
		s.arcs.clear()
		s.glows.clear()
		s.alphas.clear()
		s.starts.clear()
		s.travelled = 0.0
		s.fresh = true
	if _immediate != null:
		_immediate.clear_surfaces()

func is_active() -> bool:
	return _global_intensity > 0.01

func _process(delta: float) -> void:
	if _body == null or tuning == null:
		return
	_time += delta
	if _burst_active:
		var grounded := _body.is_on_floor() and _time - _burst_started_at >= tuning.event_floor_grace
		if _time >= _burst_stop_at or grounded:
			stop_burst()
	var want_emit := _is_at_roll_speed() or _burst_active
	var target_intensity := 1.0 if want_emit else 0.0
	var ramp_time := tuning.fade_in_time if want_emit else tuning.fade_out_time
	var step := delta / maxf(0.005, ramp_time)
	_global_intensity = move_toward(_global_intensity, target_intensity, step)

	var current_glow := 0.0
	if _burst_active:
		var burst_dur := maxf(0.01, _burst_stop_at - _burst_started_at)
		var burst_u := clampf((_time - _burst_started_at) / burst_dur, 0.0, 1.0)
		current_glow = lerpf(1.0, 1.0 - burst_u, clampf(tuning.event_glow_decay, 0.0, 1.0))

	var emitting_any := _global_intensity > 0.01
	if emitting_any:
		_cycle_time += delta
		_sample_strands(current_glow)
	else:
		for s in _strands:
			s.fresh = true

	_expire()
	if _has_live_points():
		_rebuild()
	elif _immediate.get_surface_count() > 0:
		_immediate.clear_surfaces()

func _on_body_respawned(_offset: Vector3) -> void:
	clear()
	_global_intensity = 0.0

func _build_strands() -> void:
	_strands.clear()
	if tuning == null:
		return
	var count := maxi(tuning.socket_bones.size(), tuning.socket_offsets.size())
	if count == 0:
		return
	var len_min := minf(tuning.trail_length_min, tuning.trail_length_max)
	var len_max := maxf(tuning.trail_length_min, tuning.trail_length_max)
	for i in count:
		var s := Strand.new()
		s.socket = tuning.socket_offsets[i] if i < tuning.socket_offsets.size() else Vector3.ZERO
		_bind_strand_bone(s, tuning.socket_bones[i] if i < tuning.socket_bones.size() else &"")
		if i < tuning.strand_phases.size():
			s.phase = tuning.strand_phases[i]
		else:
			s.phase = float(i) / float(count)
		s.seed_value = float(i) / float(maxi(count, 1))
		# Largo levemente escalonado entre 2.85 y 3.60 m (mas largo en espalda, algo mas corto abajo).
		var height_ratio := 1.0 - (float(i) / float(maxi(count - 1, 1)))
		s.target_length = lerpf(len_min, len_max, height_ratio)
		s.twist_sign = 1.0 if (i % 2 == 0) else -1.0
		_strands.append(s)

func _bind_strand_bone(s: Strand, bone_name: StringName) -> void:
	s.bone_name = bone_name
	if _skeleton == null or bone_name == &"":
		s.bone_idx = -1
		return
	s.bone_idx = _skeleton.find_bone(String(bone_name))
	if s.bone_idx < 0:
		push_warning("BodyWindTrail: no existe el hueso %s; usando offset local al Player." % bone_name)

## Misma condicion de velocidad que PlayerLandingRoll.try_start: horizontal >= landing_roll_min_speed
## o caida >= landing_roll_min_fall_speed.
func _is_at_roll_speed() -> bool:
	if not tuning.enabled or _body == null:
		return false
	if tuning.only_while_airborne and not _body.is_airborne():
		return false
	var vel := _body.velocity
	var planar_speed := Vector2(vel.x, vel.z).length()
	var fall_speed := maxf(0.0, -vel.y)
	var min_h := tuning.min_horizontal_speed
	var min_fall := tuning.min_fall_speed
	if tuning.use_landing_roll_thresholds and _body.tuning != null:
		min_h = _body.tuning.landing_roll_min_speed
		min_fall = _body.tuning.landing_roll_min_fall_speed
	if tuning.respect_slide_ceiling and _body.floor_slide != null:
		if planar_speed >= _body.floor_slide.momentum_enter_speed():
			return false
	return planar_speed >= min_h or fall_speed >= min_fall

func _sample_strands(current_glow: float) -> void:
	var body_xf := _body.global_transform
	var sk_xf := Transform3D.IDENTITY
	if _skeleton != null:
		sk_xf = _skeleton.global_transform
		# En wall run el AnimationController espeja Visual (scale.x = -1): abrir tramo nuevo para
		# evitar cruzar la cinta de un lado al otro del cuerpo en un solo frame.
		var det := sk_xf.basis.determinant()
		var handedness := -1.0 if det < 0.0 else 1.0
		if handedness != _last_handedness:
			_last_handedness = handedness
			for s in _strands:
				s.fresh = true

	var cycle_dur := maxf(0.05, tuning.cycle_duration)
	var duty := clampf(tuning.active_fraction, 0.05, 1.0)
	var birth_frac := clampf(tuning.birth_fade_fraction, 0.0, 0.5)
	var release_frac := clampf(tuning.release_fade_fraction, 0.0, 0.5)

	var count := maxi(tuning.socket_bones.size(), tuning.socket_offsets.size())
	if count != _strands.size():
		_build_strands()
	var len_min := minf(tuning.trail_length_min, tuning.trail_length_max)
	var len_max := maxf(tuning.trail_length_min, tuning.trail_length_max)
	for i in _strands.size():
		var s := _strands[i]
		s.socket = tuning.socket_offsets[i] if i < tuning.socket_offsets.size() else Vector3.ZERO
		var desired_bone: StringName = tuning.socket_bones[i] if i < tuning.socket_bones.size() else &""
		if desired_bone != s.bone_name:
			_bind_strand_bone(s, desired_bone)
		s.phase = tuning.strand_phases[i] if i < tuning.strand_phases.size() else float(i) / float(maxi(count, 1))
		var height_ratio := 1.0 - (float(i) / float(maxi(count - 1, 1)))
		s.target_length = lerpf(len_min, len_max, height_ratio)
		var cycle_u := fposmod(_cycle_time / cycle_dur + s.phase, 1.0)
		if cycle_u >= duty:
			s.fresh = true
			continue
		var active_u := cycle_u / duty
		var envelope := 1.0
		if birth_frac > 0.001 and active_u < birth_frac:
			envelope = minf(envelope, smoothstep(0.0, birth_frac, active_u))
		if release_frac > 0.001 and active_u > 1.0 - release_frac:
			envelope = minf(envelope, smoothstep(1.0, 1.0 - release_frac, active_u))

		var world_socket: Vector3
		if _skeleton != null and s.bone_idx >= 0:
			world_socket = sk_xf * (_skeleton.get_bone_global_pose(s.bone_idx) * s.socket)
		else:
			world_socket = body_xf * s.socket
		_append_sample(s, world_socket, current_glow, envelope)

func _append_sample(s: Strand, p: Vector3, glow: float, envelope: float) -> void:
	var n := s.points.size()
	var step_dist := 0.0
	if not s.fresh and n > 0:
		step_dist = p.distance_to(s.raw_last)
		if step_dist > tuning.max_segment_length:
			s.fresh = true
			step_dist = 0.0
		elif step_dist < tuning.min_sample_distance:
			s.points[n - 1] = p
			s.raw_last = p
			s.born[n - 1] = _time
			s.glows[n - 1] = glow
			s.alphas[n - 1] = envelope
			return
	if s.fresh:
		s.travelled = 0.0
	else:
		s.travelled += step_dist
	s.raw_last = p
	s.points.append(p)
	s.born.append(_time)
	s.arcs.append(s.travelled)
	s.glows.append(glow)
	s.alphas.append(envelope)
	s.starts.append(1 if s.fresh else 0)
	s.fresh = false

func _expire() -> void:
	var life := maxf(0.05, tuning.sample_lifetime)
	for s in _strands:
		var dead := 0
		while dead < s.born.size() and _time - s.born[dead] > life:
			dead += 1
		if dead == 0:
			continue
		s.points = s.points.slice(dead)
		s.born = s.born.slice(dead)
		s.arcs = s.arcs.slice(dead)
		s.glows = s.glows.slice(dead)
		s.alphas = s.alphas.slice(dead)
		s.starts = s.starts.slice(dead)
		if not s.starts.is_empty():
			s.starts[0] = 1

func _has_live_points() -> bool:
	for s in _strands:
		if s.points.size() >= 2:
			return true
	return false

func _rebuild() -> void:
	_immediate.clear_surfaces()
	if trail_material == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cam_pos := cam.global_position
	for s in _strands:
		var first := 0
		for i in range(1, s.points.size() + 1):
			if i == s.points.size() or s.starts[i] == 1:
				_add_strip(s, first, i, cam_pos)
				first = i

func _add_strip(s: Strand, from: int, to: int, cam_pos: Vector3) -> void:
	var count := to - from
	if count < 2:
		return
	if _dist_scratch.size() < count:
		_dist_scratch.resize(count)
	_dist_scratch[count - 1] = 0.0
	for k in range(count - 2, -1, -1):
		var idx := from + k
		_dist_scratch[k] = _dist_scratch[k + 1] + s.points[idx + 1].distance_to(s.points[idx])

	var target_len := maxf(0.1, s.target_length)
	var life := maxf(0.05, tuning.sample_lifetime)
	var first_visible := 0
	while first_visible < count - 2:
		var u_check := maxf(
			_dist_scratch[first_visible + 1] / target_len,
			(_time - s.born[from + first_visible + 1]) / life
		)
		if u_check < 1.0:
			break
		first_visible += 1

	if count - first_visible < 2:
		return

	var twist_total := deg_to_rad(tuning.twist_degrees)
	var wobble_amp := tuning.wobble_amplitude
	var wobble_freq := tuning.wobble_frequency * TAU
	var phase_rad := s.phase * TAU

	_immediate.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, trail_material)
	for k in range(first_visible, count):
		var idx := from + k
		var u_len := _dist_scratch[k] / target_len
		var u_age := (_time - s.born[idx]) / life
		var u := clampf(maxf(u_len, u_age), 0.0, 1.0)

		# Gruesa en el cuerpo (u = 0) y afinandose suavemente hacia la punta (u = 1).
		var taper := pow(1.0 - u, tuning.taper_exponent)
		var half_w := lerpf(tuning.tip_width, tuning.head_width, taper) * 0.5

		var p := s.points[idx]
		var prev_idx := maxi(idx - 1, from)
		var next_idx := mini(idx + 1, to - 1)
		var tangent := s.points[next_idx] - s.points[prev_idx]
		var tan_dir := tangent.normalized() if tangent.length_squared() > 0.000001 else Vector3.FORWARD

		var cam_side := tan_dir.cross(cam_pos - p)
		if cam_side.length_squared() < 0.000001:
			cam_side = tan_dir.cross(Vector3.UP)
			if cam_side.length_squared() < 0.000001:
				cam_side = Vector3.RIGHT
		cam_side = cam_side.normalized()
		var cam_up := cam_side.cross(tan_dir).normalized()

		# Ondulacion organica fija en el arco recorrido, clavada a 0 en el nacimiento (u = 0).
		if wobble_amp > 0.0001:
			var wave_env := smoothstep(0.0, 0.18, u)
			var arc := s.arcs[idx]
			var wave_a := sin(arc * wobble_freq + phase_rad) * wobble_amp * wave_env
			var wave_b := cos(arc * wobble_freq * 0.73 + phase_rad * 1.4) * wobble_amp * 0.5 * wave_env
			p += cam_side * wave_a + cam_up * wave_b

		var twist_rad := twist_total * (u * 2.0 - 1.0) * s.twist_sign
		var side := cam_side.rotated(tan_dir, twist_rad) * half_w

		var v_alpha := clampf(s.alphas[idx] * _global_intensity, 0.0, 1.0)
		var v_color := Color(s.seed_value, s.glows[idx], 0.0, v_alpha)

		_immediate.surface_set_color(v_color)
		_immediate.surface_set_uv(Vector2(u, 0.0))
		_immediate.surface_add_vertex(p - side)
		_immediate.surface_set_color(v_color)
		_immediate.surface_set_uv(Vector2(u, 1.0))
		_immediate.surface_add_vertex(p + side)
	_immediate.surface_end()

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

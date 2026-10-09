class_name HandHeatTrail extends Node3D
## Trail de calor de las manos: cada mano deja una estela blanca fina y, mas ancha detras, una cinta
## que hace temblar el aire. Sale en los saltos que nacen de un rebote — wall jump, Wall Bounce y el
## salto que corta el rol — y dura `emit_time` o hasta tocar suelo. Disenado en Blender (escena
## TrailAire de tools/art_sources/slash_vfx_anatomy.blend) y portado a runtime: alla era una malla
## horneada sobre un recorrido fijo, aca la cinta se arma en MUNDO cada frame siguiendo el hueso.
##
## Cintas de frente a la camara (ImmediateMesh top_level), dos capas por mano:
##   Calor  - visual/hand_heat_trail_calor.gdshader, distorsion de pantalla. Se dibuja primero.
##   Estela - visual/hand_heat_trail_estela.gdshader, blanca con dither.
##
## El color cambia por golpe (RT, cargado): set_tint() pinta el `tint_color` por instancia de las dos
## capas sin tocar los .tres.

@export var tuning: HandHeatTrailTuning
@export var estela_material: ShaderMaterial
@export var calor_material: ShaderMaterial

var _body: CharacterBody3D
var _skeleton: Skeleton3D
var _bones: PackedInt32Array = []
var _hands: Array[Hand] = []
var _time := 0.0
var _emitting := false
var _started_at := 0.0
var _stop_at := -1.0
var _immediate: ImmediateMesh
var _ribbons: MeshInstance3D

## Muestras vivas de una mano, en mundo.
class Hand:
	var points := PackedVector3Array()
	var born := PackedFloat32Array()
	## 1 donde arranca un tramo nuevo: dos saltos seguidos no se unen con una banda recta.
	var starts := PackedByteArray()
	var fresh := true

func _ready() -> void:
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
	set_process(false)

## Ubica el esqueleto y los huesos de las manos. Lo llama Player en _ready.
func setup(body: CharacterBody3D, visual_root: Node) -> void:
	_body = body
	_skeleton = _find_skeleton(visual_root)
	_bones.clear()
	_hands.clear()
	if _skeleton == null or tuning == null:
		push_warning("HandHeatTrail: sin Skeleton3D o sin tuning; el trail de calor queda apagado.")
		return
	for bone_name in tuning.bones:
		var idx := _skeleton.find_bone(String(bone_name))
		if idx < 0:
			push_warning("HandHeatTrail: no existe el hueso %s." % bone_name)
			continue
		_bones.append(idx)
		_hands.append(Hand.new())

## Las manos dejan estela `emit_time` segundos. Volver a llamarlo estando activo la estira.
func burst() -> void:
	if _hands.is_empty():
		return
	if not _emitting:
		for h in _hands:
			h.fresh = true
		_started_at = _time
	_emitting = true
	_stop_at = _time + tuning.emit_time
	set_process(true)

## Corta la emision; la cola ya dibujada se apaga sola.
func stop() -> void:
	_emitting = false
	_stop_at = -1.0

func is_emitting() -> bool:
	return _emitting

## Tinte runtime de las dos capas. Blanco = el color de los .tres.
func set_tint(color: Color) -> void:
	_ribbons.set_instance_shader_parameter(&"tint_color", color)

func _process(delta: float) -> void:
	_time += delta
	if _emitting:
		var grounded := _body != null and _body.is_on_floor() \
				and _time - _started_at >= tuning.floor_grace
		if _time >= _stop_at or grounded:
			stop()
		else:
			_sample()
	_expire()
	_rebuild()
	if not _emitting and not _has_live_points():
		_immediate.clear_surfaces()
		set_process(false)

func _sample() -> void:
	var sk_xf := _skeleton.global_transform
	for i in _hands.size():
		var h := _hands[i]
		var p := sk_xf * _skeleton.get_bone_global_pose(_bones[i]).origin
		var n := h.points.size()
		if not h.fresh and n > 0:
			var travelled := p.distance_to(h.points[n - 1])
			if travelled > tuning.max_segment_length:
				h.fresh = true
			elif travelled < tuning.min_sample_distance:
				h.points[n - 1] = p
				h.born[n - 1] = _time
				continue
		h.points.append(p)
		h.born.append(_time)
		h.starts.append(1 if h.fresh else 0)
		h.fresh = false

## La vida de una muestra la pone la capa mas larga; cada capa calcula su edad aparte.
func _expire() -> void:
	var life := maxf(tuning.estela_lifetime, tuning.calor_lifetime)
	for h in _hands:
		var dead := 0
		while dead < h.born.size() and _time - h.born[dead] > life:
			dead += 1
		if dead == 0:
			continue
		h.points = h.points.slice(dead)
		h.born = h.born.slice(dead)
		h.starts = h.starts.slice(dead)
		if not h.starts.is_empty():
			h.starts[0] = 1

func _has_live_points() -> bool:
	for h in _hands:
		if not h.points.is_empty():
			return true
	return false

## Calor primero y estela encima: la estela queda nitida sobre el aire que tiembla.
func _rebuild() -> void:
	_immediate.clear_surfaces()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cam_pos := cam.global_position
	for layer in 2:
		var mat := calor_material if layer == 0 else estela_material
		if mat == null:
			continue
		var half := tuning.calor_half_width if layer == 0 else tuning.estela_half_width
		var lifetime := tuning.calor_lifetime if layer == 0 else tuning.estela_lifetime
		for h in _hands:
			var first := 0
			for i in range(1, h.points.size() + 1):
				if i == h.points.size() or h.starts[i] == 1:
					_add_strip(h, first, i, mat, half, lifetime, cam_pos)
					first = i

## Solo dibuja las muestras que siguen vivas para ESTA capa.
func _add_strip(h: Hand, from: int, to: int, mat: ShaderMaterial, half: float, lifetime: float,
		cam_pos: Vector3) -> void:
	while from < to and _time - h.born[from] > lifetime:
		from += 1
	if to - from < 2:
		return
	_immediate.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, mat)
	for i in range(from, to):
		var age := clampf((_time - h.born[i]) / lifetime, 0.0, 1.0)
		var p := h.points[i]
		var tangent := h.points[mini(i + 1, to - 1)] - h.points[maxi(i - 1, from)]
		var side := tangent.cross(cam_pos - p)
		if side.length_squared() < 0.000001:
			side = Vector3.UP
		side = side.normalized() * half
		_immediate.surface_set_uv(Vector2(age, 0.0))
		_immediate.surface_add_vertex(p - side)
		_immediate.surface_set_uv(Vector2(age, 1.0))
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

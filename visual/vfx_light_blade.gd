@tool
class_name VfxLightBlade extends Node3D
## Hoja de luz: un tubo fino que nace del origen hasta `length` metros sobre el -Z del nodo, con una
## estrella que viaja en la punta, otra en la base y speed lines alrededor SOLO mientras se estira.
## Look autorado en Blender (escena EspadaLuz de tools/art_sources/slash_vfx_anatomy.blend), pero
## procedural en Godot: el largo es un parametro y el detalle se mide en metros, no se estira.
##
## Piezas (las arma el script, no hay glb):
##   Hoja / Lineas: CylinderMesh + visual/vfx_light_blade.gdshader (estira el tubo en el vertex).
##   Punta / Base:  QuadMesh + visual/vfx_explosion_destello.tres (la estrella de la explosion),
##                  siempre de frente a la camara: se lee igual desde cualquier angulo.
##
## Contrato VfxInjector: one_shot / play() / finished + tint_color / fringe_color / brightness.
## Orientacion: la hoja apunta al -Z del nodo (spawn_impact con `aim` la deja hacia ahi).

signal finished

@export var one_shot := true

@export_group("Forma")
## Largo final de la hoja, en metros. Cambiarlo NO estira el detalle.
@export_range(0.1, 20.0, 0.05) var length := 3.0:
	set(v):
		length = v
		_update_aabb()
## Radio del tubo de la hoja (el halo entero; el nucleo es una fraccion, ver el material).
@export_range(0.005, 0.5, 0.005) var blade_radius := 0.06:
	set(v):
		blade_radius = v
		_rebuild()
## Radio del cilindro donde corren las speed lines.
@export_range(0.02, 2.0, 0.01) var lines_radius := 0.2:
	set(v):
		lines_radius = v
		_rebuild()
## Lado del quad de la estrella de la punta y de la base, en metros.
@export var tip_star_size := 0.6
@export var base_star_size := 0.35

@export_group("Tiempo")
## Segundos en que la hoja llega de 0 a `length` (sale disparada y frena).
@export var grow_time := 0.2
## Segundos que queda entera despues de estirarse. Negativo = hasta llamar a release().
@export var hold_time := 0.3
## Segundos en que el dither se la come al final.
@export var fade_time := 0.2
## Segundos en que se apagan las speed lines apenas termina de estirarse.
@export var lines_fade_time := 0.1

@export_group("Color")
@export var tint_color := Color(0.35, 0.95, 1.0):
	set(v):
		tint_color = v
		_apply_look()
@export var fringe_color := Color(0.05, 0.4, 1.0):
	set(v):
		fringe_color = v
		_apply_look()
@export var core_color := Color(0.0, 0.008, 0.035):
	set(v):
		core_color = v
		_apply_look()
@export var brightness := 1.0:
	set(v):
		brightness = v
		_apply_look()

@warning_ignore("unused_private_class_variable")
@export_tool_button("Play") var _play_button := func() -> void: play()

const BLADE_SHADER := preload("res://visual/vfx_light_blade.gdshader")
const STAR_MATERIAL := preload("res://visual/vfx_explosion_destello.tres")

var _blade: MeshInstance3D
var _lines: MeshInstance3D
var _tip: MeshInstance3D
var _base: MeshInstance3D
var _blade_mat: ShaderMaterial
var _lines_mat: ShaderMaterial
var _playing := false
var _t := 0.0
var _release_at := -1.0

func _ready() -> void:
	_rebuild()
	_apply_look()
	_apply_state(grow_time + 0.01 if Engine.is_editor_hint() else 0.0)
	if not Engine.is_editor_hint():
		_set_visible(false)

func play() -> void:
	_rebuild()
	_apply_look()
	_t = 0.0
	_release_at = grow_time + hold_time if hold_time >= 0.0 else -1.0
	_playing = true
	_set_visible(true)
	_apply_state(0.0)

## Arranca el apagado ya (sirve con hold_time negativo, o para cortar antes).
func release() -> void:
	if _playing:
		_release_at = maxf(_t, grow_time)

## Largo actual de la hoja en metros, usando la misma curva que el shader.
func current_length() -> float:
	return maxf(length * _grow_factor(_t), 0.001)

## True cuando el tramo de crecimiento termino y la hoja alcanzo su largo final.
func is_grown() -> bool:
	return _t >= grow_time

func _process(delta: float) -> void:
	if not _playing:
		return
	_t += delta
	_apply_state(_t)
	if _release_at >= 0.0 and _t >= _release_at + fade_time:
		_playing = false
		_set_visible(false)
		finished.emit()

func _grow_factor(t: float) -> float:
	var k := clampf(t / maxf(grow_time, 0.0001), 0.0, 1.0)
	return 1.0 - pow(1.0 - k, 3.0)

func _apply_state(t: float) -> void:
	if _blade == null:
		return
	var k := clampf(t / maxf(grow_time, 0.0001), 0.0, 1.0)
	var len_now := maxf(length * _grow_factor(t), 0.001)
	var fade := 1.0
	if _release_at >= 0.0:
		fade = 1.0 - clampf((t - _release_at) / maxf(fade_time, 0.0001), 0.0, 1.0)
	var lines_fade := 1.0 - clampf((t - grow_time) / maxf(lines_fade_time, 0.0001), 0.0, 1.0)
	for mesh: MeshInstance3D in [_blade, _lines]:
		mesh.set_instance_shader_parameter(&"len_now", len_now)
	_blade.set_instance_shader_parameter(&"fade", fade)
	_lines.set_instance_shader_parameter(&"fade", lines_fade * fade)
	_lines.visible = lines_fade > 0.0
	# Estrellas: la de la punta viaja con ella, grande al nacer y chica al quedar.
	var settle := clampf((t - grow_time) / 0.07, 0.0, 1.0)
	var tip_scale := lerpf(lerpf(1.2, 1.0, k), 0.55, settle) * fade
	var base_scale := lerpf(1.3, 0.6, clampf(t / 0.1, 0.0, 1.0)) * fade
	_tip.position = Vector3(0.0, 0.0, -len_now)
	_place_star(_tip, tip_star_size * tip_scale)
	_place_star(_base, base_star_size * base_scale)

## Estrella de frente a la camara (billboard), con su tamano en metros.
func _place_star(star: MeshInstance3D, size: float) -> void:
	star.visible = size > 0.001
	star.set_instance_shader_parameter(&"heat", 1.0)
	star.set_instance_shader_parameter(&"fade", 1.0)
	var cam := get_viewport().get_camera_3d() if is_inside_tree() and not Engine.is_editor_hint() else null
	var facing := cam.global_basis.orthonormalized() if cam != null else global_basis.orthonormalized()
	star.global_basis = facing.scaled(Vector3.ONE * maxf(size, 0.001))

func _rebuild() -> void:
	if not is_inside_tree() and _blade == null:
		return
	_blade_mat = _blade_mat if _blade_mat != null else _make_mat(0)
	_lines_mat = _lines_mat if _lines_mat != null else _make_mat(1)
	_blade = _ensure_mesh("Hoja", _tube(blade_radius, 12), _blade_mat)
	_lines = _ensure_mesh("Lineas", _tube(lines_radius, 24), _lines_mat)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_tip = _ensure_mesh("Punta", quad, STAR_MATERIAL)
	_base = _ensure_mesh("Base", quad, STAR_MATERIAL)
	_update_aabb()

func _make_mat(shape: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = BLADE_SHADER
	mat.set_shader_parameter(&"shape", shape)
	return mat

func _tube(radius: float, segments: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 1.0
	mesh.radial_segments = segments
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	return mesh

## Nodo hijo interno (no se guarda en la escena): se recrea en cada _ready.
func _ensure_mesh(node_name: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var node := get_node_or_null(node_name) as MeshInstance3D
	if node == null:
		node = MeshInstance3D.new()
		node.name = node_name
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node, false, Node.INTERNAL_MODE_FRONT)
	node.mesh = mesh
	node.material_override = mat
	return node

## El tubo se estira en el vertex shader: la caja de la malla (1 m centrado) cullearia la hoja.
func _update_aabb() -> void:
	if _blade == null:
		return
	var r := maxf(blade_radius, lines_radius)
	var box := AABB(Vector3(-r, -r, -length - 0.5), Vector3(2.0 * r, 2.0 * r, length + 1.0))
	_blade.custom_aabb = box
	_lines.custom_aabb = box

func _apply_look() -> void:
	for mesh: MeshInstance3D in [_blade, _lines, _tip, _base]:
		if mesh == null:
			continue
		mesh.set_instance_shader_parameter(&"tint_color", tint_color)
		mesh.set_instance_shader_parameter(&"fringe_color", fringe_color)
		mesh.set_instance_shader_parameter(&"core_color", core_color)
		mesh.set_instance_shader_parameter(&"brightness", brightness)

func _set_visible(on: bool) -> void:
	for mesh: MeshInstance3D in [_blade, _lines, _tip, _base]:
		if mesh != null:
			mesh.visible = on

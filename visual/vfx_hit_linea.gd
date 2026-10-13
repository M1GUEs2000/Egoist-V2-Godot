@tool
class_name VfxHitLinea extends Node3D
## Impacto "linea": la linea roja diagonal con destellos y chispas radiales (VFX autorado en
## Blender, coleccion HitLinea de tools/art_sources/slash_vfx_anatomy.blend).
##
## Division de trabajo Blender <-> Godot:
##   - Blender pone la GEOMETRIA y el TIMING: assets/vfx/HitLinea.glb trae los quads y una sola
##     animacion (escala de la linea, vuelo de las chispas, pop de los destellos). Re-exportar el glb
##     actualiza este efecto sin tocar nada aca.
##   - Godot pone la FORMA y el COLOR: visual/vfx_hit_linea.gdshader + un .tres por capa, mapeados
##     por nombre de material en el .import del glb. Ese mapeo sobrevive al re-export.
##
## Contrato VfxInjector: one_shot / play() / finished + tint_color / fringe_color / brightness
## (apply_look). Los colores van como `instance uniform` en cada MeshInstance3D: un golpe RT y uno
## normal pueden estar en pantalla a la vez sin pisarse aunque compartan material.
##
## Orientacion: el nodo llega con su -Z en la tangente del swing (VfxInjector.spawn_impact con
## `aim`). Cada frame se gira el modelo para que la LINEA quede sobre esa tangente y su PLANO de
## frente a la camara — el mismo billboard cilindrico que el tajo de la Espada.

signal finished

## Prefijos de nombre de nodo (los de Blender) de cada capa.
const LINE_PREFIX := "HitLinea_Linea"
const SPARK_PREFIX := "HitLinea_Chispa"
const FLASH_PREFIX := "HitLinea_Destello"
## Nodo sin animacion que define el marco del efecto: su X es el eje de la linea y su Y la normal
## del plano. Se usa este y no la linea porque la escala animada de la linea llega a 0.
const FRAME_NODE := "HitLinea_Burst"

## Contrato VfxInjector. Un impacto es siempre one-shot; el flag existe para el duck typing.
@export var one_shot := true
## Segundos de vida. La animacion de Blender se estira o encoge para durar esto, asi el
## `duration_scale` de spawn_impact funciona igual que en los otros impactos.
@export var duration := 0.5

@export_group("Color")
## Nucleo caliente (contrato apply_look: primary).
@export var tint_color := Color(1.0, 0.767, 0.312):
	set(v):
		tint_color = v
		_apply_look()
## Borde rojo de la linea y de las chispas (contrato apply_look: secondary).
@export var fringe_color := Color(1.0, 0.381, 0.0):
	set(v):
		fringe_color = v
		_apply_look()
## Multiplica la energia de todas las capas. apply_look lo PISA (hit_vfx_empowered_brightness).
@export var brightness := 1.0:
	set(v):
		brightness = v
		_apply_look()

@export_group("Calor")
## Calor de la linea sobre la vida (0..1). Al bajar, el nucleo blanco se apaga y queda el borde rojo.
@export var heat_line: Curve
## Calor de las chispas sobre la vida.
@export var heat_spark: Curve
## Calor de los destellos sobre la vida.
@export var heat_flash: Curve

@export_group("Forma")
## Estira el efecto A LO LARGO de la linea. Es el `slash_width` del contrato: spawn_impact lo
## multiplica por `length_scale` en el golpe potenciado, que se ALARGA en vez de engordar.
@export var slash_width := 1.0

## Boton de tuning en editor, mismo patron que VfxSwordImpact.
@warning_ignore("unused_private_class_variable")
@export_tool_button("Play") var _play_button := func() -> void: play()

var _anim: AnimationPlayer
var _anim_name := &""
var _frame_node: Node3D
var _pivot: Node3D
var _lines: Array[MeshInstance3D] = []
var _sparks: Array[MeshInstance3D] = []
var _flashes: Array[MeshInstance3D] = []
var _playing := false

func _ready() -> void:
	_grab_nodes()
	_apply_look()
	_apply_heat(0.0)
	_face_camera()

func _process(_delta: float) -> void:
	if not _playing or _anim == null:
		return
	var length := _anim.current_animation_length
	var t := clampf(_anim.current_animation_position / length, 0.0, 1.0) if length > 0.0 else 1.0
	_apply_heat(t)
	_face_camera()

func play() -> void:
	_grab_nodes()
	if _anim == null or _anim_name == &"":
		finished.emit()
		return
	_apply_look()
	var length := _anim.get_animation(_anim_name).length
	_anim.speed_scale = length / maxf(duration, 0.01)
	_anim.stop()
	_anim.play(_anim_name)
	_anim.seek(0.0, true)
	_playing = true
	_face_camera()
	_set_visible(true)

func _on_animation_finished(_name: StringName) -> void:
	_playing = false
	_set_visible(false)
	finished.emit()

func _grab_nodes() -> void:
	if _anim != null:
		return
	var players := find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_anim = players[0] as AnimationPlayer
		var names := _anim.get_animation_list()
		for n in names:
			if n != &"RESET":
				_anim_name = n
				break
		if not _anim.animation_finished.is_connected(_on_animation_finished):
			_anim.animation_finished.connect(_on_animation_finished)
	_frame_node = find_child(FRAME_NODE, true, false) as Node3D
	if _frame_node != null:
		_pivot = _frame_node.get_parent() as Node3D
	for node in find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.name.begins_with(LINE_PREFIX):
			_lines.append(mesh)
		elif mesh.name.begins_with(SPARK_PREFIX):
			_sparks.append(mesh)
		elif mesh.name.begins_with(FLASH_PREFIX):
			_flashes.append(mesh)

## Calor de cada capa en el instante `t` (0..1 de la vida). Sin curva, la capa queda a pleno.
func _apply_heat(t: float) -> void:
	_set_param(_lines, &"heat", heat_line.sample_baked(t) if heat_line != null else 1.0)
	_set_param(_sparks, &"heat", heat_spark.sample_baked(t) if heat_spark != null else 1.0)
	_set_param(_flashes, &"heat", heat_flash.sample_baked(t) if heat_flash != null else 1.0)

func _apply_look() -> void:
	for group: Array[MeshInstance3D] in [_lines, _sparks, _flashes]:
		_set_param(group, &"tint_color", tint_color)
		_set_param(group, &"fringe_color", fringe_color)
		_set_param(group, &"brightness", brightness)

func _set_param(meshes: Array[MeshInstance3D], param: StringName, value: Variant) -> void:
	for mesh in meshes:
		mesh.set_instance_shader_parameter(param, value)

func _set_visible(on: bool) -> void:
	if _pivot != null:
		_pivot.visible = on

## Gira el modelo para que la linea quede sobre la tangente del swing (-Z de este nodo) y el plano
## de frente a la camara. Sin camara (el editor) lo deja centrado y de frente al eje +Z, con la
## linea en X: la pose de Blender trae el offset y la inclinacion de SU camara, que aca no sirven.
func _face_camera() -> void:
	if _pivot == null or _frame_node == null or not is_inside_tree():
		return
	var axis := global_basis.x.normalized()
	var normal := global_basis.z.normalized()
	var cam := get_viewport().get_camera_3d() if not Engine.is_editor_hint() else null
	if cam != null:
		axis = -global_basis.z.normalized()
		var to_cam := cam.global_position - global_position
		normal = to_cam - axis * to_cam.dot(axis)
		if normal.length_squared() < 0.000001:
			# La tangente apunta a la camara: no hay plano que mostrar, se usa el de la pantalla.
			axis = cam.global_basis.x
			normal = cam.global_basis.z
		normal = normal.normalized()
	var target := Basis(axis, normal, axis.cross(normal))
	var frame := _frame_node.transform.basis.orthonormalized()
	var model := Basis(frame.x, frame.y, frame.x.cross(frame.y))
	var stretch := Basis.from_scale(Vector3(slash_width, 1.0, 1.0))
	var pivot_basis := (target * stretch * model.transposed()).scaled(global_basis.get_scale())
	_pivot.global_transform = Transform3D(pivot_basis, global_position)

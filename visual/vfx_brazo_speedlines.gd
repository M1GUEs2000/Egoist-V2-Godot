@tool
class_name VfxBrazoSpeedlines extends Node3D
## Speedlines del disparo del Brazo: un cono de lineas que nace en el puño y se abre hacia atras, con
## una llamarada pegada a su espalda, como un cohete. Reemplaza al estallido de salida (ver
## PlayerArmGrab._spawn_reach_burst). Autorado en Blender, escena BrazoSpeedlines de
## tools/art_sources/slash_vfx_anatomy.blend.
##
## Misma division Blender <-> Godot que VfxBrazoBurst:
##   - Blender pone la GEOMETRIA y el TIMING: assets/vfx/BrazoSpeedlines.glb trae las lineas
##     (Speedline*, SpeedlineCentro*) y la llamarada (Escape*) con una sola animacion.
##   - Godot pone la FORMA y el COLOR: los quads usan vfx_brazo_lengua.tres (mapeado en el .import).
##
## Autorado sobre una cuerda FIJA: el muñon en el origen y el puño viajando 5 m por +X entre los frames
## 3 y 13 (a 30 fps). En juego la cuerda mide lo que mida y el disparo dura un par de frames, asi que
## `launch` estira el efecto a lo largo hasta el destino real y comprime el tramo del viaje al tiempo
## del disparo. Lo que viene despues (la cola apagandose) corre a `tail_speed`.
##
## El borrado de cada linea desde la cabeza (`fade` en Blender) no viaja en glTF como propiedad: en
## Blender se copia a la escala Z de cada linea (escala = 1 + fade). La linea es plana, asi que esa
## escala no se ve; este script la lee cada frame (llega como escala Y, por el Z-arriba -> Y-arriba)
## y se la pasa al shader.
##
## Contrato VfxInjector: one_shot / play() / finished + tint_color / fringe_color / brightness.

signal finished

## Largo de la cuerda en Blender: del muñon al destino del puño, en metros.
const AUTHORED_LENGTH := 5.0
## Segundo de la animacion en que el puño sale (frame 3) y en que llega (frame 13).
const AUTHORED_SHOT_FROM := 2.0 / 30.0
const AUTHORED_SHOT_TO := 12.0 / 30.0

## Contrato VfxInjector. Siempre one-shot; el flag existe para el duck typing.
@export var one_shot := true

@export_group("Color")
## Nucleo caliente (contrato apply_look: primary).
@export var tint_color := Color(1.0, 0.3, 0.62):
	set(v):
		tint_color = v
		_apply_look()
## Borde de las lineas (contrato apply_look: secondary). El fucsia del Brazo.
@export var fringe_color := Color(0.9333, 0.0, 0.3529):
	set(v):
		fringe_color = v
		_apply_look()
## Multiplica la energia de todas las lineas. apply_look lo PISA.
@export var brightness := 1.0:
	set(v):
		brightness = v
		_apply_look()
## Calor de las lineas (0..1). Bajo = mas color y menos blanco. El de la previa de Blender es 1.
@export_range(0.0, 1.0, 0.01) var heat := 1.0:
	set(v):
		heat = v
		_apply_look()

@export_group("Tiempo y forma")
## Segundos minimos del tramo del viaje. Un disparo de 2 frames dejaria las lineas sin tiempo de
## leerse; con mas que el disparo la llamarada llega un poco despues que el puño.
@export_range(0.0, 0.5, 0.005) var min_shot_time := 0.06
## Velocidad de la cola despues de que el puño llega: 1 = la de Blender, 2 = se apaga el doble de
## rapido.
@export_range(0.1, 5.0, 0.05) var tail_speed := 1.0
## Ancho del cono, sin tocar el largo (que lo pone la cuerda). 1 = el de Blender.
@export_range(0.1, 3.0, 0.01) var width := 1.0

## Boton de tuning en editor: lo dispara sobre la cuerda de Blender (5 m, viaje de 0.33 s).
@warning_ignore("unused_private_class_variable")
@export_tool_button("Play") var _play_button := func() -> void: play()

var _anim: AnimationPlayer
var _anim_name := &""
var _model: Node3D
var _lines: Array[MeshInstance3D] = []
var _origin := Vector3.ZERO
var _axis := Vector3.RIGHT
var _length := AUTHORED_LENGTH
var _shot_speed := 1.0
var _launched := false
var _driven := false
var _playing := false

func _ready() -> void:
	_grab_nodes()
	_apply_look()
	_apply_fade()
	if not _playing:
		_set_visible(false)

func _process(_delta: float) -> void:
	if not _playing or _anim == null:
		return
	if not _driven:
		_anim.speed_scale = _shot_speed if _anim.current_animation_position < AUTHORED_SHOT_TO \
				else tail_speed
		_apply_fade()
	_orient()

## Ubica el efecto sobre la cuerda que sale de `from` hacia `to` y lo arranca. `shot_time` son los
## segundos que tarda el puño en llegar.
func launch(from: Vector3, to: Vector3, shot_time: float) -> void:
	_driven = false
	_set_span(from, to)
	_shot_speed = (AUTHORED_SHOT_TO - AUTHORED_SHOT_FROM) / maxf(shot_time, maxf(min_shot_time, 0.001))
	_launched = true
	play()

## Arranca el efecto manejado frame a frame por el vuelo real del puño (`sync_flight` +
## `finish_flight` / `cancel_flight`). Asi el cono sigue aceleracion, movimiento del jugador,
## blancos moviles y camara lenta sin adelantarse ni quedar atras.
func launch_driven(from: Vector3, to: Vector3) -> void:
	_driven = true
	_set_span(from, to)
	_launched = true
	play()

## Clava el origen, el destino y el avance (0..1) de las speedlines al vuelo real de este frame.
func sync_flight(from: Vector3, to: Vector3, progress: float) -> void:
	if not _playing or _anim == null:
		return
	_set_span(from, to)
	var t := lerpf(AUTHORED_SHOT_FROM, AUTHORED_SHOT_TO, clampf(progress, 0.0, 1.0))
	_anim.seek(t, true)
	_apply_fade()
	_orient()

## El puño llego: suelta el control manual en el punto de llegada y deja apagarse la cola a `tail_speed`.
func finish_flight() -> void:
	if not _playing or _anim == null:
		return
	_driven = false
	_anim.speed_scale = tail_speed
	_anim.play(_anim_name)
	_anim.seek(AUTHORED_SHOT_TO, true)
	_apply_fade()
	_orient()

## La cuerda se corto antes de llegar: apaga las speedlines de inmediato.
func cancel_flight() -> void:
	_driven = false
	if _anim != null:
		_anim.stop()
	_on_animation_finished(_anim_name)

func _set_span(from: Vector3, to: Vector3) -> void:
	var span := to - from
	if span.length_squared() > 0.000001:
		_axis = span.normalized()
		_length = span.length()
	_origin = from

func play() -> void:
	_grab_nodes()
	if _anim == null or _anim_name == &"":
		finished.emit()
		return
	if not is_inside_tree():
		return
	if not _launched:
		# Sin launch (el boton del editor): la cuerda de Blender, a su velocidad.
		_driven = false
		_origin = global_position
		_axis = global_basis.x.normalized()
		_length = AUTHORED_LENGTH
		_shot_speed = 1.0
	_launched = false
	_apply_look()
	_anim.stop()
	_anim.play(_anim_name)
	_anim.seek(AUTHORED_SHOT_FROM, true)
	if _driven:
		_anim.pause()
	else:
		_anim.speed_scale = _shot_speed
	_apply_fade()
	_playing = true
	_orient()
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
		for n in _anim.get_animation_list():
			if n != &"RESET":
				_anim_name = n
				break
		if not _anim.animation_finished.is_connected(_on_animation_finished):
			_anim.animation_finished.connect(_on_animation_finished)
	if get_child_count() > 0:
		_model = get_child(0) as Node3D
	for node in find_children("*", "MeshInstance3D", true, false):
		_lines.append(node as MeshInstance3D)

## El `fade` de Blender viaja en la escala Y de cada linea (1 + fade).
func _apply_fade() -> void:
	for line in _lines:
		line.set_instance_shader_parameter(&"fade", line.scale.y - 1.0)

func _apply_look() -> void:
	for line in _lines:
		line.set_instance_shader_parameter(&"tint_color", tint_color)
		line.set_instance_shader_parameter(&"fringe_color", fringe_color)
		line.set_instance_shader_parameter(&"brightness", brightness)
		line.set_instance_shader_parameter(&"heat", heat)

func _set_visible(on: bool) -> void:
	if _model != null:
		_model.visible = on

## El X del glb va por la cuerda, estirado a su largo. El plano de las lineas (XZ del glb tras el
## Z-arriba -> Y-arriba, normal +Y) gira sobre la cuerda hasta quedar de frente a la camara. Sin
## camara (el editor) la normal queda lo mas cerca posible de +Z.
func _orient() -> void:
	if _model == null or not is_inside_tree():
		return
	var cam := get_viewport().get_camera_3d() if not Engine.is_editor_hint() else null
	var to_eye := cam.global_basis.z if cam != null else Vector3.BACK
	var normal := to_eye - _axis * to_eye.dot(_axis)
	if normal.length_squared() < 0.000001:
		normal = Vector3.UP - _axis * _axis.y
	normal = normal.normalized()
	var side := _axis.cross(normal)
	var stretch := _length / AUTHORED_LENGTH
	_model.global_transform = Transform3D(
			Basis(_axis * stretch, normal * width, side * width), _origin)

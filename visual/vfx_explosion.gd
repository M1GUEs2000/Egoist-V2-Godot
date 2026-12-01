@tool
class_name VfxExplosion extends Node3D
## Explosion contenida: destello celeste (rayos + estrella + anillo) -> bola que se quema de adentro
## hacia afuera (centro negro, borde celeste) -> escombros y chispas que salen a los lados.
## Escena ExplosionAzul de tools/art_sources/slash_vfx_anatomy.blend.
##
## Misma division Blender <-> Godot que VfxBrazoBurst:
##   - Blender pone la GEOMETRIA y el TIMING: assets/vfx/ExplosionAzul.glb trae las mallas y una
##     sola animacion (escalas, vuelo de escombros y chispas). Re-exportar actualiza el efecto.
##   - Godot pone la FORMA, el COLOR y la TRAMA: visual/vfx_explosion.gdshader +
##     visual/vfx_explosion_*.tres, mapeados por nombre de material en el .import del glb.
##
## Lo que en Blender serian propiedades animadas (calor, quemado, disolucion) no viaja en glTF: lo
## reproduce este script con ventanas de tiempo (segundos del clip de Blender, sin estirar).
##
## Contrato VfxInjector: one_shot / play() / finished + tint_color / fringe_color / brightness
## (apply_look). Los colores son `instance uniform`: el mismo efecto sirve en cualquier paleta.
##
## Orientacion: el plano del efecto (XY de Blender) mira a la camara cada frame; los bultos y los
## escombros tienen volumen, asi que se leen igual desde cualquier lado. No usa `aim`: es radial.

signal finished

## Las capas se reconocen por lo que CONTIENE el nombre del nodo de Blender.
const TAGS := ["Rayo", "Destello", "Anillo", "Chispa", "Bola", "Escombro"]

## Contrato VfxInjector. Una explosion es siempre one-shot; el flag existe para el duck typing.
@export var one_shot := true
## Segundos de vida. 0 = la duracion autorada en Blender. Otro valor estira o encoge la animacion.
@export var duration := 0.0

@export_group("Color")
## Nucleo caliente: el celeste (contrato apply_look: primary).
@export var tint_color := Color(0.35, 0.95, 1.0):
	set(v):
		tint_color = v
		_apply_look()
## Borde de la bola y de los escombros frios: el azul (contrato apply_look: secondary).
@export var fringe_color := Color(0.05, 0.4, 1.0):
	set(v):
		fringe_color = v
		_apply_look()
## El centro quemado de la bola. Casi negro.
@export var core_color := Color(0.0, 0.008, 0.035):
	set(v):
		core_color = v
		_apply_look()
## Multiplica la energia de todas las capas. apply_look lo PISA.
@export var brightness := 1.0:
	set(v):
		brightness = v
		_apply_look()

@export_group("Destello")
## Rayos, estrella y anillo: se enfrian (blanco -> celeste) en esta ventana de segundos.
@export var flash_cool := Vector2(0.0, 0.2)
## ...y el dither se los come en esta.
@export var flash_fade := Vector2(0.12, 0.33)
## El anillo dura un poco mas que los rayos.
@export var ring_fade := Vector2(0.18, 0.36)

@export_group("Bola")
## Ventana en que la bola pasa de blanco-celeste a quemada (centro negro).
@export var burn_window := Vector2(0.1, 0.3)
## Ventana en que el ruido se la come entera. Arranca apenas revienta: la bola se deshace MIENTRAS
## crece (en Blender sigue agrandandose hasta el final del clip).
@export var dissolve_window := Vector2(0.17, 0.63)
## Radio del racimo a escala 1, en metros: de aca sale el tamano del nucleo negro.
@export var blast_radius := 0.5

@export_group("Escombros")
## Ventana en que los escombros se enfrian (celeste -> oscuro con canto azul).
@export var debris_cool := Vector2(0.1, 0.5)
## Ventana en que el dither se come los escombros mientras se alejan.
@export var debris_fade := Vector2(0.13, 0.57)
## Las chispas se enfrian en esta ventana...
@export var spark_cool := Vector2(0.1, 0.35)
## ...y se traman hasta desaparecer en esta.
@export var spark_fade := Vector2(0.25, 0.43)

## Boton de tuning en editor, mismo patron que VfxBrazoBurst.
@warning_ignore("unused_private_class_variable")
@export_tool_button("Play") var _play_button := func() -> void: play()

## Levanta el plano del glb (acostado en XZ tras el import Z-arriba -> Y-arriba) a XY.
const _UPRIGHT := Basis(Vector3.RIGHT, PI * 0.5)

var _anim: AnimationPlayer
var _anim_name := &""
var _model: Node3D
var _layers := {}
var _playing := false

func _ready() -> void:
	_grab_nodes()
	_apply_look()
	_apply_time(0.0)
	_face_camera()

func _process(_delta: float) -> void:
	if not _playing or _anim == null:
		return
	_face_camera()
	_apply_time(_anim.current_animation_position)

func play() -> void:
	_grab_nodes()
	if _anim == null or _anim_name == &"":
		finished.emit()
		return
	_apply_look()
	var length := _anim.get_animation(_anim_name).length
	_anim.speed_scale = length / duration if duration > 0.0 else 1.0
	_anim.stop()
	_anim.play(_anim_name)
	_anim.seek(0.0, true)
	_playing = true
	_face_camera()
	_apply_time(0.0)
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
	for tag: String in TAGS:
		_layers[tag] = [] as Array[MeshInstance3D]
	for node in find_children("*", "MeshInstance3D", true, false):
		for tag: String in TAGS:
			if String(node.name).contains(tag):
				(_layers[tag] as Array[MeshInstance3D]).append(node)
				break

## Estado de cada capa en el instante `t` del clip (segundos de Blender).
func _apply_time(t: float) -> void:
	if _layers.is_empty():
		return
	var flash_heat := 1.0 - _window(t, flash_cool)
	var flash_cover := 1.0 - _window(t, flash_fade)
	for tag: String in ["Rayo", "Destello"]:
		_set_layer(tag, &"heat", flash_heat)
		_set_layer(tag, &"fade", flash_cover)
	_set_layer("Anillo", &"heat", flash_heat)
	_set_layer("Anillo", &"fade", 1.0 - _window(t, ring_fade))
	_set_layer("Bola", &"burn", _window(t, burn_window))
	_set_layer("Bola", &"dissolve", _window(t, dissolve_window))
	_set_layer("Bola", &"blast_center", global_position)
	_set_layer("Bola", &"blast_radius", blast_radius * global_basis.get_scale().x)
	_set_layer("Escombro", &"heat", 1.0 - _window(t, debris_cool))
	_set_layer("Escombro", &"fade", 1.0 - _window(t, debris_fade))
	_set_layer("Chispa", &"heat", 1.0 - _window(t, spark_cool) * 0.6)
	_set_layer("Chispa", &"fade", 1.0 - _window(t, spark_fade))

func _apply_look() -> void:
	for tag: String in _layers:
		_set_layer(tag, &"tint_color", tint_color)
		_set_layer(tag, &"fringe_color", fringe_color)
		_set_layer(tag, &"core_color", core_color)
		_set_layer(tag, &"brightness", brightness)

## 0 antes de la ventana, 1 despues, smoothstep en el medio.
func _window(t: float, w: Vector2) -> float:
	return smoothstep(0.0, 1.0, (t - w.x) / maxf(w.y - w.x, 0.0001))

func _set_layer(tag: String, param: StringName, value: Variant) -> void:
	for mesh: MeshInstance3D in _layers.get(tag, []):
		mesh.set_instance_shader_parameter(param, value)

func _set_visible(on: bool) -> void:
	if _model != null:
		_model.visible = on

## Mismo giro que VfxBrazoBurst._face_camera: el glb llega acostado en XZ; _UPRIGHT lo para y la
## basis de la camara lo pone de frente. Sin camara (el editor) queda mirando a +Z.
func _face_camera() -> void:
	if _model == null or not is_inside_tree():
		return
	var cam := get_viewport().get_camera_3d() if not Engine.is_editor_hint() else null
	var facing := cam.global_basis.orthonormalized() if cam != null else Basis.IDENTITY
	_model.global_transform = Transform3D((facing * _UPRIGHT).scaled(global_basis.get_scale()),
			global_position)

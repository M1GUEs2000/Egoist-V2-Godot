@tool
class_name VfxBrazoBurst extends Node3D
## Estallido del Brazo: lenguas en anillo + chispas + estrella central (VFX autorado en Blender,
## escenas BrazoSalida / BrazoAgarre de tools/art_sources/slash_vfx_anatomy.blend).
##
## Misma division Blender <-> Godot que VfxHitLinea:
##   - Blender pone la GEOMETRIA y el TIMING: assets/vfx/BrazoSalida.glb (y BrazoAgarre.glb) traen
##     los quads y una sola animacion. Re-exportar el glb actualiza el efecto sin tocar nada aca.
##   - Godot pone la FORMA y el COLOR: visual/vfx_hit_linea.gdshader + visual/vfx_brazo_*.tres,
##     mapeados por nombre de material en el .import del glb.
##
## El borrado de las lenguas desde la base (`fade` en Blender, una propiedad animada del objeto) NO
## viaja en el glb: glTF no exporta animaciones de propiedades propias. Lo reproduce este script con
## la ventana `tongue_fade_*`, que copia la de Blender.
##
## Contrato VfxInjector: one_shot / play() / finished + tint_color / fringe_color / brightness
## (apply_look). Los colores son `instance uniform`: el mismo efecto sirve en cualquier color.
##
## Orientacion: el plano del efecto (XY del glb) se pone de frente a la camara cada frame. No usa el
## `aim` de spawn_impact: un estallido radial no tiene direccion.

signal finished

## Las capas se reconocen por lo que CONTIENE el nombre del nodo de Blender.
const TONGUE_TAG := "Lengua"
const SPARK_TAG := "Chispa"

## Contrato VfxInjector. Un estallido es siempre one-shot; el flag existe para el duck typing.
@export var one_shot := true
## Segundos de vida. 0 = la duracion autorada en Blender. Otro valor estira o encoge la animacion.
@export var duration := 0.0
## Mantiene una pose visible desde el primer frame hasta agotar duration (aviso de Brazo-link).
@export var hold_pose := false
## Segundo del clip autorado que se sostiene. La estrella alcanza su maximo en el frame 2 a 30 fps.
@export var hold_pose_time := 0.066667

@export_group("Color")
## Nucleo caliente (contrato apply_look: primary).
@export var tint_color := Color(1.0, 0.3, 0.62):
	set(v):
		tint_color = v
		_apply_look()
## Borde de las lenguas y chispas (contrato apply_look: secondary). El fucsia del Brazo.
@export var fringe_color := Color(0.9333, 0.0, 0.3529):
	set(v):
		fringe_color = v
		_apply_look()
## Multiplica la energia de todas las capas. apply_look lo PISA.
@export var brightness := 1.0:
	set(v):
		brightness = v
		_apply_look()

@export_group("Calor")
## Calor de las lenguas (0..1). Bajo = mas color y menos blanco. El de Blender es 0.25.
@export_range(0.0, 1.0, 0.01) var heat_tongue := 0.25:
	set(v):
		heat_tongue = v
		_apply_heat()
## Calor de las chispas sueltas.
@export_range(0.0, 1.0, 0.01) var heat_spark := 0.57:
	set(v):
		heat_spark = v
		_apply_heat()
## Calor de la estrella central.
@export_range(0.0, 1.0, 0.01) var heat_flash := 0.2:
	set(v):
		heat_flash = v
		_apply_heat()

@export_group("Borrado de las lenguas")
## Segundo de la animacion (tiempo de Blender, sin estirar) en que la lengua empieza a borrarse
## desde la base. Blender: frame 4 a 30 fps.
@export var tongue_fade_from := 0.133
## Segundo en que ya se borro entera. Blender: frame 9.
@export var tongue_fade_to := 0.3
## Retraso de las lenguas impares: en Blender salen un frame despues para no explotar todas juntas.
@export var tongue_stagger := 0.0333

## Boton de tuning en editor, mismo patron que VfxHitLinea.
@warning_ignore("unused_private_class_variable")
@export_tool_button("Play") var _play_button := func() -> void: play()

## Valor de `fade` con la lengua entera y ya borrada (los de Blender).
const FADE_FULL := -0.3
const FADE_GONE := 1.0
## Levanta el plano del glb (acostado en XZ tras el import Z-arriba -> Y-arriba) a XY.
const _UPRIGHT := Basis(Vector3.RIGHT, PI * 0.5)

var _anim: AnimationPlayer
var _anim_name := &""
var _model: Node3D
var _tongues: Array[MeshInstance3D] = []
var _tongue_delays: Array[float] = []
var _sparks: Array[MeshInstance3D] = []
var _flashes: Array[MeshInstance3D] = []
var _playing := false
var _hold_until := 0.0

func _ready() -> void:
	_grab_nodes()
	_apply_look()
	_apply_heat()
	_apply_fade(0.0)
	_face_camera()

func _process(_delta: float) -> void:
	if not _playing or _anim == null:
		return
	if hold_pose:
		if World.now() >= _hold_until:
			_on_animation_finished(_anim_name)
		else:
			_face_camera()
		return
	_apply_fade(_anim.current_animation_position)
	_face_camera()

func play() -> void:
	_grab_nodes()
	if _anim == null or _anim_name == &"":
		finished.emit()
		return
	_apply_look()
	_apply_heat()
	var length := _anim.get_animation(_anim_name).length
	_anim.speed_scale = length / duration if duration > 0.0 else 1.0
	_anim.stop()
	_anim.play(_anim_name)
	if hold_pose:
		_anim.seek(minf(hold_pose_time, length), true)
		_anim.pause()
		_hold_until = World.now() + (duration if duration > 0.0 else length)
		_apply_fade(hold_pose_time)
	else:
		_anim.seek(0.0, true)
		_apply_fade(0.0)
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
		for n in _anim.get_animation_list():
			if n != &"RESET":
				_anim_name = n
				break
		if not _anim.animation_finished.is_connected(_on_animation_finished):
			_anim.animation_finished.connect(_on_animation_finished)
	if get_child_count() > 0:
		_model = get_child(0) as Node3D
	for node in find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var tag := String(mesh.name)
		if tag.contains(TONGUE_TAG):
			_tongues.append(mesh)
			# El numero del nombre (Lengua00, Lengua01...) dice si es par o impar, como en Blender.
			var index := tag.to_int()
			_tongue_delays.append(tongue_stagger if index % 2 == 1 else 0.0)
		elif tag.contains(SPARK_TAG):
			_sparks.append(mesh)
		else:
			_flashes.append(mesh)

## Borrado de cada lengua en el instante `t` de la animacion (segundos de Blender).
func _apply_fade(t: float) -> void:
	var span := maxf(tongue_fade_to - tongue_fade_from, 0.0001)
	for i in _tongues.size():
		var k := smoothstep(0.0, 1.0, (t - _tongue_delays[i] - tongue_fade_from) / span)
		_tongues[i].set_instance_shader_parameter(&"fade", lerpf(FADE_FULL, FADE_GONE, k))

func _apply_heat() -> void:
	_set_param(_tongues, &"heat", heat_tongue)
	_set_param(_sparks, &"heat", heat_spark)
	_set_param(_flashes, &"heat", heat_flash)

func _apply_look() -> void:
	for group: Array[MeshInstance3D] in [_tongues, _sparks, _flashes]:
		_set_param(group, &"tint_color", tint_color)
		_set_param(group, &"fringe_color", fringe_color)
		_set_param(group, &"brightness", brightness)

func _set_param(meshes: Array[MeshInstance3D], param: StringName, value: Variant) -> void:
	for mesh in meshes:
		mesh.set_instance_shader_parameter(param, value)

func _set_visible(on: bool) -> void:
	if _model != null:
		_model.visible = on

## Pone el efecto de frente a la camara, conservando la escala del nodo. Sin camara (el editor)
## queda mirando a +Z.
##
## En Blender el efecto esta en el plano XY (normal +Z), pero el import glTF pasa de Z-arriba a
## Y-arriba: en Godot llega ACOSTADO en XZ, con la normal en +Y. Copiar la basis de la camara tal
## cual lo dejaba de canto (se veia aplastado); el giro de 90° en X lleva su normal a la de la
## pantalla y su "arriba" de Blender (+Y, ahora -Z) al arriba de la camara (ver _UPRIGHT).
func _face_camera() -> void:
	if _model == null or not is_inside_tree():
		return
	var cam := get_viewport().get_camera_3d() if not Engine.is_editor_hint() else null
	var facing := cam.global_basis.orthonormalized() if cam != null else Basis.IDENTITY
	_model.global_transform = Transform3D((facing * _UPRIGHT).scaled(global_basis.get_scale()),
			global_position)

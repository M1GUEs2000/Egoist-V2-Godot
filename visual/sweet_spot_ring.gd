@tool
class_name SweetSpotRing extends Node3D
## Reloj del sweet spot de las armas, autorado en Blender: escena CirculoCierre de
## tools/art_sources/slash_vfx_anatomy.blend -> assets/vfx/CirculoCierre.glb, cinco clips.
##
##   Previo         cargando: dos arcos giran y se cierran. NO se reproduce: se posiciona con el
##                  tiempo sostenido, asi el circulo se completa EXACTAMENTE en sweet_spot_start.
##   Unido          entraste a la ventana: estalla y la estrella queda girando — "solta ahora". Si
##                  seguis sosteniendo, la estrella sigue girando en loop hasta que sueltes.
##   UnidoRevienta  soltaste dentro de la ventana (acierto).
##   PulsaApaga     fallaste (soltaste antes de que se una o despues de la ventana), o la carga se
##                  corto sin cargado. El fallo sale suave: PulsaRevienta queda en el glb sin usar.
##
## Misma division que VfxBrazoBurst: Blender pone la geometria y el timing, Godot el color
## (vfx_hit_linea.gdshader con instance uniforms, materiales mapeados en el .import del glb).
## Reemplaza a SweetSpotIndicator en las armas; los aros procedurales siguen siendo los del Brazo.

enum Phase { IDLE, CHARGING, WINDOW, ENDING }

const CLIP_CHARGE := &"Previo"
const CLIP_WINDOW := &"Unido"
const CLIP_HIT := &"UnidoRevienta"
const CLIP_CANCEL := &"PulsaApaga"

## Las capas se reconocen por lo que CONTIENE el nombre del nodo de Blender.
const SPARK_TAG := "Chispa"
const STAR_TAG := "Estrella"

## Levanta el plano del glb (acostado en XZ tras el import Z-arriba -> Y-arriba) a XY.
const _UPRIGHT := Basis(Vector3.RIGHT, PI * 0.5)

@export_group("Forma")
## Escala del efecto. A 1 el circulo grande del Previo mide 1.25 m de radio y el unido 0.5 m.
@export_range(0.1, 4.0, 0.05) var size := 1.4

@export_group("Feel")
## Evita que un tap breve dibuje el reloj. El Previo arranca al superar este tiempo.
@export_range(0.0, 0.5, 0.01) var reveal_delay := 0.15
## Margen tras dejar de cargar antes de tomarlo como cancelado (PulsaApaga). Cubre el cargado que
## queda unos frames en el buffer al soltar en medio de otro golpe: si llega, gana su resultado.
@export_range(0.0, 0.5, 0.01) var release_grace := 0.2
## Segundo del Unido desde el que se repite mientras sigas sosteniendo. Tiene que caer despues de
## que se apagan chispas y onda, y con la estrella a un multiplo de 90° del final del clip (gira
## 12°/frame y tiene 4 puntas): 0.5 s = -180°, el final = -360°, el loop no salta.
@export_range(0.0, 1.0, 0.01) var window_loop_from := 0.5

@export_group("Color")
## Borde de arcos, chispas y estrella. El nucleo lo pone el arma (sweet_spot_indicator_color).
@export var fringe_color := Color(0.9333, 0.0, 0.3529)
## Multiplica la energia de todas las capas.
@export_range(0.0, 4.0, 0.05) var brightness := 1.0

@export_group("Calor")
## Calor (0..1) de los arcos y el anillo. Bajo = mas color y menos blanco.
@export_range(0.0, 1.0, 0.01) var heat_ring := 0.45
@export_range(0.0, 1.0, 0.01) var heat_spark := 0.57
@export_range(0.0, 1.0, 0.01) var heat_star := 0.6

var _anim: AnimationPlayer
var _model: Node3D
var _meshes: Array[MeshInstance3D] = []
var _phase := Phase.IDLE
## Momento (reloj del Player) en que se dejo de cargar sin resolver; -1 = cargando o resuelto.
var _uncharged_at := -1.0
var _tint := Color.WHITE
## El press actual ya tuvo su final. Un cargado que sale con el boton todavia apretado deja
## `charging` en true: sin esto el mismo press volveria a abrir el reloj.
var _press_done := false
var _last_held := 0.0
## Lugar del reloj en el arma, para volver despues de un UnidoRevienta suelto en el mundo.
var _rest_transform := Transform3D.IDENTITY

func _ready() -> void:
	_rest_transform = transform
	if get_child_count() > 0:
		_model = get_child(0) as Node3D
	var players := find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_anim = players[0] as AnimationPlayer
		# Lo avanza este script con el delta del Player: la camara lenta no frena el reloj.
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for node in find_children("*", "MeshInstance3D", true, false):
		_meshes.append(node as MeshInstance3D)
	_apply_look()
	_show(false)

func _process(delta: float) -> void:
	# @tool solo para que los tests de editor puedan manejarlo; en el editor no corre solo.
	if Engine.is_editor_hint():
		return
	_tick(World.unscaled_delta(delta))

func _tick(delta: float) -> void:
	if _anim == null:
		return
	if _uncharged_at >= 0.0 and World.real_now() - _uncharged_at >= release_grace:
		_end(CLIP_CANCEL)
	if _phase == Phase.WINDOW or _phase == Phase.ENDING:
		_anim.advance(delta)
		if not _anim.is_playing():
			if _phase == Phase.ENDING:
				_reset()
			else:
				_anim.play(CLIP_WINDOW)
				_anim.seek(window_loop_from, true)
	if _phase != Phase.IDLE:
		_face_camera()

## Mismo contrato que SweetSpotIndicator: lo llama WeaponBase cada frame con el tiempo crudo que
## resuelve WeaponTuning.in_sweet_spot(). `charging` se apaga al soltar o cancelar.
func update_charge(held_time: float, sweet_start: float, sweet_duration: float,
		color: Color, charging: bool) -> void:
	if color != _tint:
		_tint = color
		_apply_look()
	if not charging:
		if (_phase == Phase.CHARGING or _phase == Phase.WINDOW) and _uncharged_at < 0.0:
			_uncharged_at = World.real_now()
		return
	_uncharged_at = -1.0
	# El tiempo sostenido solo vuelve a bajar con un press nuevo.
	if held_time < _last_held:
		_press_done = false
	_last_held = held_time
	if _anim == null or sweet_duration <= 0.0 or held_time <= reveal_delay or _press_done:
		return
	if _phase == Phase.IDLE or _phase == Phase.ENDING:
		_phase = Phase.CHARGING
		_play(CLIP_CHARGE)
	if _phase == Phase.CHARGING:
		if held_time < sweet_start:
			var progress := inverse_lerp(reveal_delay, sweet_start, held_time)
			_anim.seek(_clip_length(CLIP_CHARGE) * clampf(progress, 0.0, 1.0), true)
			return
		# Pasarse de la ventana sosteniendo no revienta: el fallo se decide al soltar (resolve).
		_phase = Phase.WINDOW
		_play(CLIP_WINDOW)

## Salio el cargado: lo llama WeaponBase.arm_sweet_spot con el veredicto de la ventana.
func resolve(sweet: bool) -> void:
	if _phase == Phase.CHARGING or _phase == Phase.WINDOW:
		_end(CLIP_HIT if sweet else CLIP_CANCEL)

## Los finales se quedan en el arma, salvo el UnidoRevienta: ese queda en el mundo donde revento
## (ver _play), asi no nos sigue cuando el Player sale con el cargado.
func _end(clip: StringName) -> void:
	_uncharged_at = -1.0
	_press_done = true
	_phase = Phase.ENDING
	_play(clip)

func _reset() -> void:
	_phase = Phase.IDLE
	_show(false)
	_set_loose(false)

## Suelto = top_level: se queda en el punto del mundo donde estaba. Al volver se recoloca en su
## lugar del arma (top_level=false conservaria la posicion global, no la del arma).
func _set_loose(loose: bool) -> void:
	if loose == top_level:
		return
	top_level = loose
	if not loose:
		transform = _rest_transform

func _play(clip: StringName) -> void:
	_set_loose(clip == CLIP_HIT)
	_show(true)
	_anim.play(clip)
	_anim.seek(0.0, true)
	_face_camera()

func _clip_length(clip: StringName) -> float:
	return _anim.get_animation(clip).length if _anim.has_animation(clip) else 0.0

func _show(on: bool) -> void:
	if _model != null:
		_model.visible = on

func _apply_look() -> void:
	for mesh in _meshes:
		var tag := String(mesh.name)
		var heat := heat_ring
		if tag.contains(SPARK_TAG):
			heat = heat_spark
		elif tag.contains(STAR_TAG):
			heat = heat_star
		mesh.set_instance_shader_parameter(&"heat", heat)
		mesh.set_instance_shader_parameter(&"tint_color", _tint)
		mesh.set_instance_shader_parameter(&"fringe_color", fringe_color)
		mesh.set_instance_shader_parameter(&"brightness", brightness)

## De frente a la camara (ver VfxBrazoBurst._face_camera: el glb llega acostado en XZ).
func _face_camera() -> void:
	if _model == null or not is_inside_tree():
		return
	var cam := get_viewport().get_camera_3d()
	var facing := cam.global_basis.orthonormalized() if cam != null else Basis.IDENTITY
	_model.global_transform = Transform3D(
			(facing * _UPRIGHT).scaled(global_basis.get_scale() * size), global_position)

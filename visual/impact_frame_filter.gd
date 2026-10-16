class_name ImpactFrameFilter extends CanvasLayer
## Impact frame de pantalla: unos pocos frames a dos tintas puras con lineas de velocidad que nacen en
## un nodo del mundo (el Player). Cada frame invierte blanco/negro respecto del anterior y cambia las
## lineas, que es de donde sale el golpe: se siente, no se mira. La dispara el sweet spot acertado
## (WeaponBase.arm_sweet_spot), dentro de su freeze.
##
## Mismo montaje que SlowMotionFilter: capa 0, encima del mundo pixelado y debajo del HUD. Corre en
## tiempo real y con PROCESS_MODE_ALWAYS porque suele caer dentro de un freeze_world.

const SHADER := preload("res://visual/impact_frame_filter.gdshader")

var _material: ShaderMaterial
var _target: Node3D
var _started_at := 0.0
var _frames := 0
var _frame_time := 0.0
var _shown_frame := -1
## Altura sobre el origen del objetivo (los pies del Player) donde nacen las lineas.
var _height := 1.0

func _ready() -> void:
	layer = 0
	process_mode = Node.PROCESS_MODE_ALWAYS
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	var rect := ColorRect.new()
	rect.material = _material
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(rect)
	_stop()

func play(target: Node3D, frames: int, frame_time: float, threshold: float, lines: float,
		ink: Color, paper: Color, height := 1.0) -> void:
	if frames <= 0 or frame_time <= 0.0:
		return
	_target = target
	_frames = frames
	_frame_time = frame_time
	_height = height
	_shown_frame = -1
	_started_at = World.real_now()
	_material.set_shader_parameter(&"threshold", threshold)
	_material.set_shader_parameter(&"lines", lines)
	_material.set_shader_parameter(&"ink", ink)
	_material.set_shader_parameter(&"paper", paper)
	_material.set_shader_parameter(&"center", _screen_center())
	visible = true
	set_process(true)
	_process(0.0)

func _process(_delta: float) -> void:
	var frame := floori((World.real_now() - _started_at) / _frame_time)
	if frame >= _frames:
		_stop()
		return
	if frame == _shown_frame:
		return
	_shown_frame = frame
	_material.set_shader_parameter(&"inverted", frame % 2 == 1)
	_material.set_shader_parameter(&"seed", randf() * 100.0)

func _stop() -> void:
	visible = false
	set_process(false)
	_target = null

## UV de pantalla del objetivo. La camara vive en el viewport del mundo pixelado, que se estira a la
## pantalla entera: proyectar en su viewport y normalizar por su tamaño da la misma UV.
func _screen_center() -> Vector2:
	if not is_instance_valid(_target) or not _target.is_inside_tree():
		return Vector2(0.5, 0.5)
	var cam := _target.get_viewport().get_camera_3d()
	var point := _target.global_position + Vector3.UP * _height
	if cam == null or cam.is_position_behind(point):
		return Vector2(0.5, 0.5)
	var size := _target.get_viewport().get_visible_rect().size
	return cam.unproject_position(point) / size

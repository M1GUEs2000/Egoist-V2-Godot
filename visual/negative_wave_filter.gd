class_name NegativeWaveFilter extends CanvasLayer
## Onda de negativo de pantalla: una franja fina de negativo nace en un nodo del mundo (el Player) y
## viaja hacia afuera hasta salir de la pantalla en `duration` segundos. `width` es el grosor de la
## franja en altos de pantalla. La dispara el sweet spot acertado (WeaponBase.arm_sweet_spot).
##
## Mismo montaje que SlowMotionFilter: capa 0, encima del mundo pixelado y debajo del HUD. Corre en
## tiempo real y con PROCESS_MODE_ALWAYS porque suele caer dentro de un freeze_world.

const SHADER := preload("res://visual/negative_wave_filter.gdshader")
## Cuanto muerde el fuego el borde del circulo, en altos de pantalla (ver burn_amount del shader).
const BURN_AMOUNT := 0.06

var _material: ShaderMaterial
var _rect: ColorRect
var _target: Node3D
var _started_at := 0.0
var _duration := 0.0
var _width := 0.0
## Altura sobre el origen del objetivo (los pies del Player) donde nace la onda.
var _height := 0.0

func _ready() -> void:
	layer = 0
	process_mode = Node.PROCESS_MODE_ALWAYS
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"burn_amount", BURN_AMOUNT)
	_rect = ColorRect.new()
	_rect.material = _material
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_rect)
	_stop()

func play(target: Node3D, duration: float, width: float, height := 1.0) -> void:
	if duration <= 0.0 or width <= 0.0:
		return
	_target = target
	_height = height
	_duration = duration
	_width = width
	_started_at = World.real_now()
	_material.set_shader_parameter(&"seed", randf() * 100.0)
	visible = true
	set_process(true)
	_process(0.0)

func _process(_delta: float) -> void:
	var t := World.real_now() - _started_at
	if t >= _duration:
		_stop()
		return
	var center := _screen_center()
	# Radio que tapa la pantalla entera desde el centro: hasta la esquina mas lejana.
	var aspect := Vector2(_aspect(), 1.0)
	var reach := 0.0
	for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
		reach = maxf(reach, ((corner - center) * aspect).length())
	# El frente quemado se adelanta hasta burn_amount: tambien tiene que salir de la pantalla.
	reach += BURN_AMOUNT
	# El borde de adentro tambien tiene que salir de la pantalla al terminar.
	var outer := (reach + _width) * clampf(t / _duration, 0.0, 1.0)
	var inner := outer - _width
	_material.set_shader_parameter(&"center", center)
	_material.set_shader_parameter(&"outer", outer)
	_material.set_shader_parameter(&"inner", inner)

func _stop() -> void:
	visible = false
	set_process(false)
	_target = null

func _aspect() -> float:
	var size := get_viewport().get_visible_rect().size
	return size.x / size.y if size.y > 0.0 else 1.0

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

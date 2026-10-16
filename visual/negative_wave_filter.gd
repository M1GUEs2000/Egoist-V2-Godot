class_name NegativeWaveFilter extends CanvasLayer
## Onda de negativo de pantalla, en dos frentes que nacen en un nodo del mundo (el Player) y salen de
## la pantalla:
##   negativo  tapa la pantalla durante el primer `split` (0..1) de `duration`.
##   borrador  la destapa, tambien desde el Player, durante el resto.
## `width` limita el grosor de la franja (en altos de pantalla): el borde de atras nunca queda mas
## lejos que eso del de adelante. Con una franja fina el borrador nunca la alcanza y lo que se ve es
## un anillo que cruza la pantalla en `split * duration`; con `width` grande (0.5 sobra) se ve el
## tapar/destapar entero. La dispara el sweet spot acertado (WeaponBase.arm_sweet_spot).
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
var _split := 0.5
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

func play(target: Node3D, duration: float, width: float, split := 0.5, height := 1.0) -> void:
	if duration <= 0.0 or width <= 0.0:
		return
	_target = target
	_split = clampf(split, 0.0, 1.0)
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
	# El negativo llega hasta reach + width: asi tambien sale el borde de atras de una franja fina.
	var cover := _split * _duration
	var erase := _duration - cover
	var outer := reach + _width if cover <= 0.0 else (reach + _width) * clampf(t / cover, 0.0, 1.0)
	var eraser := 0.0
	if t >= cover:
		eraser = reach if erase <= 0.0 else reach * clampf((t - cover) / erase, 0.0, 1.0)
	var inner := maxf(eraser, outer - _width)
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

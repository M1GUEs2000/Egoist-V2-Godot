class_name SlowMotionFilter extends CanvasLayer
## Aberracion cromatica de pantalla mientras dura la camara lenta (GameManager.slow_world). Su fuerza
## sigue a la escala del mundo (GameManager.slow_motion_weight): entra de golpe con el slow-mo y se va
## con la misma rampa de salida, asi el ojo lee un solo evento y no dos.
##
## Va en la capa 0: encima del mundo pixelado (PixelArtCanvas, capa -1) y debajo del HUD (capa 1), asi
## el HUD no se abre. Lo crea GameManager, por eso existe en toda escena sin tocar ningun .tscn.

const SHADER := preload("res://visual/slow_motion_filter.gdshader")

var _material: ShaderMaterial
var _rect: ColorRect

func _ready() -> void:
	layer = 0
	# Sigue dibujando durante un freeze_world (el arbol en pausa) que caiga dentro del slow-mo.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_rect = ColorRect.new()
	_rect.material = _material
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_rect)
	GameManager.slow_motion_changed.connect(_on_slow_motion_changed)
	_on_slow_motion_changed(GameManager.is_slow_motion())

func _process(_delta: float) -> void:
	_material.set_shader_parameter(&"intensity", GameManager.slow_motion_weight())

func _on_slow_motion_changed(active: bool) -> void:
	_material.set_shader_parameter(&"aberration_amount", GameManager.tuning.slow_motion_aberration_amount)
	_material.set_shader_parameter(&"intensity", GameManager.slow_motion_weight())
	# Apagado no cuesta nada: ni el rect lee la pantalla ni el nodo procesa.
	visible = active
	set_process(active)

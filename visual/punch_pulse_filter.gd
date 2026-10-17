class_name PunchPulseFilter extends CanvasLayer
## Aberracion cromatica del pulso de golpe (GameManager.punch_pulse, lo dispara el sweet spot
## acertado). Usa el mismo shader que SlowMotionFilter con su propio material, asi los dos pueden
## convivir sin pisarse la fuerza.
##
## Mismo montaje que SlowMotionFilter: capa 0, encima del mundo pixelado y debajo del HUD. Corre en
## tiempo real y con PROCESS_MODE_ALWAYS porque suele caer dentro de un freeze_world.

const SHADER := preload("res://visual/slow_motion_filter.gdshader")

var _material: ShaderMaterial

func _ready() -> void:
	layer = 0
	process_mode = Node.PROCESS_MODE_ALWAYS
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"intensity", 1.0)
	var rect := ColorRect.new()
	rect.material = _material
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(rect)
	visible = false

## Procesa siempre (es un float por frame); apagado no dibuja, asi el rect no lee la pantalla.
func _process(_delta: float) -> void:
	var amount := GameManager.punch_pulse_aberration()
	visible = amount > 0.0
	if visible:
		_material.set_shader_parameter(&"aberration_amount", amount)

@tool
class_name CloudShadows extends Node
## Driver de la sombra de nubes global. Port de ShaderGlobals.gd + LightDirection.gd del demo
## 3D Pixel Art Grass de Dylearn (MIT).
##
## Empuja el tuning (data/cloud_tuning.tres) y la direccion del sol a los `global uniform` que
## declara visual/pixel_art/shaders/clouds.gdshaderinc. Cualquier shader que incluya ese archivo
## y llame a get_cloud_noise() en su light() recibe la sombra sin cablear nada mas.
##
## Corre tambien en editor (@tool) para poder tunear las nubes viendo el viewport.

signal tuning_applied()

## Knobs de las nubes. Al cambiar el recurso se reaplica todo.
@export var tuning: CloudTuning:
	set(value):
		if tuning != null and tuning.changed.is_connected(_apply_tuning):
			tuning.changed.disconnect(_apply_tuning)
		tuning = value
		if tuning != null and not tuning.changed.is_connected(_apply_tuning):
			tuning.changed.connect(_apply_tuning)
		_apply_tuning()
## Luz direccional cuya orientacion define desde donde caen las sombras de nube.
@export var sun: DirectionalLight3D:
	set(value):
		sun = value
		_push_light_direction()

var _last_light_direction := Vector3.ZERO

func _ready() -> void:
	if tuning == null:
		tuning = load("res://data/cloud_tuning.tres") as CloudTuning
	_apply_tuning()
	_push_light_direction()

func _process(_delta: float) -> void:
	_push_light_direction()

## Empuja los 9 knobs del .tres a las globales. Publico porque el editor puede querer forzarlo.
func _apply_tuning() -> void:
	if tuning == null:
		return
	RenderingServer.global_shader_parameter_set(&"cloud_noise", tuning.noise)
	RenderingServer.global_shader_parameter_set(&"cloud_scale", tuning.scale)
	RenderingServer.global_shader_parameter_set(&"cloud_world_y", tuning.world_y)
	RenderingServer.global_shader_parameter_set(&"cloud_speed", tuning.speed)
	RenderingServer.global_shader_parameter_set(&"cloud_contrast", tuning.contrast)
	RenderingServer.global_shader_parameter_set(&"cloud_threshold", tuning.threshold)
	RenderingServer.global_shader_parameter_set(&"cloud_direction", tuning.direction)
	RenderingServer.global_shader_parameter_set(&"cloud_diverge_angle", tuning.diverge_angle)
	RenderingServer.global_shader_parameter_set(&"cloud_shadow_min", tuning.shadow_min)
	tuning_applied.emit()

## La direccion de la luz se empuja cada frame porque el sol puede rotar (ciclo dia/noche, world
## switch). Solo se escribe cuando cambio de verdad para evitar trabajo redundante.
func _push_light_direction() -> void:
	if sun == null or not sun.is_inside_tree():
		return
	var direction: Vector3 = sun.global_transform.basis.z.normalized()
	if direction.is_equal_approx(_last_light_direction):
		return
	_last_light_direction = direction
	RenderingServer.global_shader_parameter_set(&"light_direction", direction)

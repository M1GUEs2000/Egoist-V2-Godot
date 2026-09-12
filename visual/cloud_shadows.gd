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
var _noise_image: Image
var _sample_origin: Node3D
var _base_volumetric_energy := 1.0
var _target_volumetric_energy := 1.0
var _sample_time := 0.0

func _ready() -> void:
	if tuning == null:
		tuning = load("res://data/cloud_tuning.tres") as CloudTuning
	if sun != null:
		_base_volumetric_energy = sun.light_volumetric_fog_energy
		_target_volumetric_energy = _base_volumetric_energy
	_apply_tuning()
	_push_light_direction()

func _process(delta: float) -> void:
	_push_light_direction()
	_update_godrays(delta)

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

## Modula solo la energia volumetrica del sol: no agrega volumenes, luces ni shadow casters.
## La mascara se consulta a baja frecuencia y se interpola para que el cambio no salte.
func _update_godrays(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if tuning == null or sun == null or not sun.is_inside_tree():
		return
	_sample_time -= delta
	if _sample_time <= 0.0:
		_sample_time = tuning.godray_sample_interval
		_target_volumetric_energy = _sample_godray_energy()
	var smoothing := 1.0 - exp(-delta / max(tuning.godray_sample_interval, 0.001))
	sun.light_volumetric_fog_energy = lerpf(
			sun.light_volumetric_fog_energy, _target_volumetric_energy, smoothing)

## Vuelve a tomar la energia volumetrica actual del sol como TECHO de los godrays. _ready la cachea
## una sola vez, asi que quien la cambie despues -- el panel del sandbox, por ejemplo -- tiene que
## avisar por aca o los godrays se quedan clavados en el valor viejo.
func rebase_godrays() -> void:
	if sun == null:
		return
	_base_volumetric_energy = sun.light_volumetric_fog_energy
	_target_volumetric_energy = _base_volumetric_energy

func _sample_godray_energy() -> float:
	if tuning.godray_shadow_strength <= 0.0:
		return _base_volumetric_energy
	if _noise_image == null or _noise_image.is_empty():
		_noise_image = tuning.noise.get_image() if tuning.noise != null else null
	if _noise_image == null or _noise_image.is_empty():
		return _base_volumetric_energy
	if not is_instance_valid(_sample_origin):
		_sample_origin = get_tree().get_first_node_in_group(&"player") as Node3D
	if _sample_origin == null:
		return _base_volumetric_energy
	var cloud_light := _cloud_light_at(_sample_origin.global_position)
	var multiplier := lerpf(1.0, cloud_light, tuning.godray_shadow_strength)
	return _base_volumetric_energy * multiplier

## Replica en CPU get_cloud_noise() para una sola posicion. Dos muestras cada 0.1 s sustituyen
## un FogVolume o un plano gigante dentro de los cuatro shadow maps del sol.
func _cloud_light_at(world_position: Vector3) -> float:
	if absf(_last_light_direction.y) < 0.001:
		return 1.0
	var hit_time := (tuning.world_y - world_position.y) / _last_light_direction.y
	var hit_position := world_position + hit_time * _last_light_direction
	var direction_a := tuning.direction.rotated(deg_to_rad(tuning.diverge_angle)).normalized()
	var direction_b := tuning.direction.rotated(deg_to_rad(-tuning.diverge_angle)).normalized()
	var elapsed := Time.get_ticks_msec() * 0.001
	var hit_xz := Vector2(hit_position.x, hit_position.z)
	var uv_a := hit_xz / tuning.scale + elapsed * tuning.speed * direction_a
	var uv_b := hit_xz * (0.8 / tuning.scale)
	uv_b += elapsed * tuning.speed * direction_b * (0.89 * PI / 3.0)
	var cloud_sample := _sample_noise(uv_a) * _sample_noise(uv_b)
	var light_value := clampf(cloud_sample + tuning.threshold, 0.0, 1.0)
	light_value = (light_value - 0.5) * tuning.contrast + 0.5
	return clampf(light_value + tuning.threshold, tuning.shadow_min, 1.0)

func _sample_noise(uv: Vector2) -> float:
	var width := _noise_image.get_width()
	var height := _noise_image.get_height()
	var x := posmod(int(floor(uv.x * width)), width)
	var y := posmod(int(floor(uv.y * height)), height)
	return _noise_image.get_pixel(x, y).r

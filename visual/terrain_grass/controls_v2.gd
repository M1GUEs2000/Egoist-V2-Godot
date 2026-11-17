@tool
class_name ControlsV2 extends StylizedControls
## Todos los paneles anteriores, con el cesped conectado a TerrainGrass y su suelo.
## Heredar conserva las opciones de cielo, arboles, luces, niebla, pixelado y world_burn.

@export_group("Cielo - Movimiento")
## PNG del cielo vivo sin nubes. Se queda fija detras de Sky Clouds Living.
@export var sky_background_living: Texture2D:
	set(value):
		sky_background_living = value
		_apply_sky()

## PNG de nubes del mundo vivo con fondo transparente. Al asignarla, el fondo del cielo
## queda fijo y solo se mueve esta capa. El alfa conserva la semitransparencia de las nubes.
@export var sky_clouds_living: Texture2D:
	set(value):
		sky_clouds_living = value
		_apply_sky()

## Velocidad de las nubes respecto a Cloud Speed. 0 fija, 1 misma velocidad UV,
## 0.7 mueve al 70 %. Sin capa separada, mueve el panorama completo como antes.
@export_range(0.0, 2.0, 0.01) var sky_motion_multiplier: float = 0.7:
	set(value):
		sky_motion_multiplier = value
		_apply_sky()

@export_group("Contornos")
## Material del postproceso PixelArtOutlinePost de esta escena.
@export var outline_material: ShaderMaterial:
	set(value):
		outline_material = value
		_apply_outline()

## Multiplica el color del borde: menos de 1 oscurece, 1 conserva, mas de 1 aclara.
@export_range(0.0, 3.0, 0.01) var outline_brightness: float = 1.3:
	set(value):
		outline_brightness = value
		_apply_outline()

## Intensidad del contorno: 0 lo apaga, 1 aplica todo el brillo elegido.
@export_range(0.0, 1.0, 0.01) var outline_strength: float = 0.85:
	set(value):
		outline_strength = value
		_apply_outline()

## Diferencia de profundidad entre pixeles que inicia un borde. Bajar detecta separaciones
## mas pequenas y siluetas lejanas; subir elimina bordes debiles. No se mide en metros.
@export_range(0.0001, 0.1, 0.0001) var outline_depth_threshold: float = 0.004:
	set(value):
		outline_depth_threshold = value
		_apply_outline()

## Cambio de orientacion entre pixeles que inicia un borde. Bajar revela curvas suaves
## (cilindros); subir conserva aristas fuertes (cajas). Muy bajo puede marcar demasiado detalle.
@export_range(0.0001, 1.0, 0.0001) var outline_normal_threshold: float = 0.22:
	set(value):
		outline_normal_threshold = value
		_apply_outline()

@export_group("Cesped GPU - Cobertura y LOD")
## Aplica al cesped y suelo las sombras de nubes del panel. Apagado conserva el look actual.
@export var grass_clouds_enabled: bool = false:
	set(value):
		grass_clouds_enabled = value
		_push_grass(&"cloud_shadow_strength", cloud_shadow_strength)

## Mismo Resource de Terreno/CespedGPU: densidad, alcance, pendiente, LOD y anti-canto.
## Count/Area/Blade Size del panel anterior tambien actualizan este recurso.
@export var grass_gpu_settings: TerrainGrassTuning:
	set(value):
		if grass_gpu_settings != null and grass_gpu_settings.changed.is_connected(_on_gpu_settings_changed):
			grass_gpu_settings.changed.disconnect(_on_gpu_settings_changed)
		grass_gpu_settings = value
		if grass_gpu_settings != null:
			grass_gpu_settings.changed.connect(_on_gpu_settings_changed)
		if _panel_ready:
			_on_gpu_settings_changed()

var _panel_ready: bool = false
var _geometry_guard: bool = false
var _ground_sync_pending: bool = false

func _ready() -> void:
	_panel_ready = true
	super()
	_apply_outline()
	if _grass is TerrainGrass and grass_gpu_settings != null:
		(_grass as TerrainGrass).procedural_tuning = grass_gpu_settings
	_schedule_ground_sync()

func _exit_tree() -> void:
	if grass_gpu_settings != null and grass_gpu_settings.changed.is_connected(_on_gpu_settings_changed):
		grass_gpu_settings.changed.disconnect(_on_gpu_settings_changed)

func _validate_property(property: Dictionary) -> void:
	if property.name == "grass_count":
		property.hint_string = "0,2000000,500"
	elif property.name == "grass_area":
		property.hint_string = "40,328,16"
	elif property.name == "grass_path":
		property.hint_string = "Node3D"

func _apply_outline() -> void:
	if outline_material == null:
		return
	outline_material.set_shader_parameter(&"outline_darkening", outline_brightness)
	outline_material.set_shader_parameter(&"outline_strength", outline_strength)
	outline_material.set_shader_parameter(&"depth_threshold", outline_depth_threshold)
	outline_material.set_shader_parameter(&"normal_threshold", outline_normal_threshold)

func _apply_sky() -> void:
	super()
	if _environment == null or _environment.environment == null or _environment.environment.sky == null:
		return
	var material: ShaderMaterial = _environment.environment.sky.sky_material as ShaderMaterial
	if material != null and material.shader == CAMPO_SKY_SHADER:
		material.set_shader_parameter(&"sky_motion_multiplier", sky_motion_multiplier)
		material.set_shader_parameter(&"clouds_living", sky_clouds_living)
		material.set_shader_parameter(&"cloud_background_living", sky_background_living)
		material.set_shader_parameter(&"separate_clouds_enabled", sky_clouds_living != null and sky_background_living != null)

func _apply_grass_geometry() -> void:
	if not _panel_ready or _geometry_guard or _grass == null or grass_gpu_settings == null:
		return
	_geometry_guard = true
	var radius: float = clampf((grass_area - 8.0) * 0.5, 16.0, 160.0)
	var side: float = ceilf(radius / 8.0) * 16.0 + 8.0
	grass_gpu_settings.coverage_radius = radius
	grass_gpu_settings.density = maxf(0.0, float(grass_count) / (side * side))
	grass_gpu_settings.tuft_size = grass_blade_size
	_grass.size_variation = grass_size_variation
	_geometry_guard = false

func _on_gpu_settings_changed() -> void:
	if not _panel_ready or _geometry_guard or grass_gpu_settings == null:
		return
	_geometry_guard = true
	var side: float = ceilf(grass_gpu_settings.coverage_radius / 8.0) * 16.0 + 8.0
	grass_area = side
	grass_count = roundi(side * side * grass_gpu_settings.density)
	grass_blade_size = grass_gpu_settings.tuft_size
	var terrain_grass: TerrainGrass = _grass as TerrainGrass
	if terrain_grass != null and terrain_grass.procedural_tuning != grass_gpu_settings:
		terrain_grass.procedural_tuning = grass_gpu_settings
	_geometry_guard = false
	notify_property_list_changed()

func _push_grass(param: StringName, value: Variant) -> void:
	# El padre mantiene el enlace de paleta con los arboles. Los aliases apuntan a uniforms reales.
	super(param, value)
	if grass_material == null:
		return
	match param:
		&"wind_velocity":
			var wind: Vector2 = value
			grass_material.set_shader_parameter(&"wind_direction", Vector3(wind.x, 0.0, wind.y))
		&"mask_threshold":
			grass_material.set_shader_parameter(&"alpha_threshold", value)
		&"light_dither_pixel_size":
			grass_material.set_shader_parameter(&"dither_pixel_size", value)
		&"light_dither_pattern":
			grass_material.set_shader_parameter(&"dither_pattern", value)
		&"cloud_shadow_strength":
			grass_material.set_shader_parameter(param, value if grass_clouds_enabled else 0.0)
		&"color_patch_size", &"albedo2_patch_size", &"albedo3_patch_size":
			var scale: float = maxf(grass_color_patch_size, 1.0) / 57.0
			grass_material.set_shader_parameter(&"albedo2_patch_size", grass_patch2_size * scale)
			grass_material.set_shader_parameter(&"albedo3_patch_size", grass_patch3_size * scale)
	_schedule_ground_sync()

func _apply_grass_uniforms() -> void:
	super()
	_apply_grass_flowers()

func _apply_dither() -> void:
	super()
	_push_grass(&"point_light_dither", point_light_dither)
	_push_grass(&"light_dither_width", light_dither_width)

func _apply_grass_flowers() -> void:
	if grass_material != null:
		grass_material.set_shader_parameter(&"flower_threshold", grass_flower_threshold)
		grass_material.set_shader_parameter(&"flower_patch_size", grass_flower_patch_size)

func _schedule_ground_sync() -> void:
	if not _panel_ready or not is_inside_tree() or _ground_sync_pending:
		return
	_ground_sync_pending = true
	_sync_ground.call_deferred()

func _sync_ground() -> void:
	_ground_sync_pending = false
	if _grass is TerrainGrass:
		(_grass as TerrainGrass).refresh_ground_palette()

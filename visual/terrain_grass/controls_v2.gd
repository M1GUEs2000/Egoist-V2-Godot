@tool
class_name ControlsV2 extends StylizedControls
## Todos los paneles anteriores, con el cesped conectado a TerrainGrass y su suelo.
## Heredar conserva las opciones de cielo, arboles, luces, niebla, pixelado y world_burn.

@export_group("Cielo - Movimiento")
## Velocidad horizontal de la PNG respecto a Cloud Speed. 0 fija, 1 misma velocidad UV,
## 0.7 mueve al 70 %. Los panoramas vivo y muerto comparten movimiento durante el viraje.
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

@export_group("Retro Custom Effect", "retro_")
## Activa el postproceso de color a pantalla completa.
@export var retro_enabled: bool = false:
	set(value):
		retro_enabled = value
		_apply_retro_effect()

## Mezcla entre la imagen original (0) y el filtro completo (1).
@export_range(0.0, 1.0, 0.01) var retro_strength: float = 1.0:
	set(value):
		retro_strength = value
		_apply_retro_effect()

## Amplitud del tramado Bayer. 0 deja solo la cuantizacion de color.
@export_range(0.0, 0.5, 0.005) var retro_dither_spread: float = 0.1:
	set(value):
		retro_dither_spread = value
		_apply_retro_effect()

## Resolucion por canal RGB. Menos pasos producen bandas mas marcadas.
@export_range(2, 64, 1) var retro_color_resolution: int = 8:
	set(value):
		retro_color_resolution = value
		_apply_retro_effect()

@export_group("Cesped GPU - Cobertura y LOD")
## Solo editor: desmarcado, el cesped no se dibuja ni se rearma al esculpir el Terrain3D (mas
## fluido). En el juego sale siempre. Lo reenvia a CespedGPU.editor_preview.
@export var grass_editor_preview: bool = true:
	set(value):
		grass_editor_preview = value
		_apply_grass_editor_preview()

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

const RETRO_EFFECT_SCENE: PackedScene = preload("res://visual/pixel_art/retro_custom_effect.tscn")

var _panel_ready: bool = false
var _geometry_guard: bool = false
var _ground_sync_pending: bool = false
var _retro_effect: CanvasLayer
var _retro_material: ShaderMaterial

func _ready() -> void:
	_panel_ready = true
	super()
	_apply_outline()
	_retro_effect = RETRO_EFFECT_SCENE.instantiate() as CanvasLayer
	var retro_pass: ColorRect = _retro_effect.get_node(^"ColorPass") as ColorRect
	_retro_material = retro_pass.material as ShaderMaterial
	add_child(_retro_effect)
	_apply_retro_effect()
	if _grass is TerrainGrass and grass_gpu_settings != null:
		(_grass as TerrainGrass).procedural_tuning = grass_gpu_settings
	_apply_grass_editor_preview()
	_schedule_ground_sync()

func _apply_grass_editor_preview() -> void:
	if _panel_ready and _grass is ProceduralGrass:
		(_grass as ProceduralGrass).editor_preview = grass_editor_preview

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

func _apply_retro_effect() -> void:
	if _retro_material == null:
		return
	_retro_material.set_shader_parameter(&"strength", retro_strength)
	_retro_material.set_shader_parameter(&"dither_spread", retro_dither_spread)
	_retro_material.set_shader_parameter(&"color_resolution", retro_color_resolution)
	_retro_effect.visible = retro_enabled and retro_strength > 0.0

func _apply_sky() -> void:
	super()
	if _environment == null or _environment.environment == null or _environment.environment.sky == null:
		return
	var material: ShaderMaterial = _environment.environment.sky.sky_material as ShaderMaterial
	if material != null and material.shader == CAMPO_SKY_SHADER:
		material.set_shader_parameter(&"sky_motion_multiplier", sky_motion_multiplier)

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

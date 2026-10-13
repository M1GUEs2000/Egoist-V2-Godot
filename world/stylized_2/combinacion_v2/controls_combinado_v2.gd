@tool
class_name ControlsCombinadoV2 extends Node
## Panel unico de tuning de Combinacion v2. Lo mismo que [ControlsCombinado] (color normal y oscuro
## por zona, parches, manchon) MAS lo propio de v2: el color de PUNTA por zona y el brillo de punta
## tramado copiado del cesped de IslandGrass.
##
## Corre como @tool: mover un valor se ve en el viewport del editor sin darle play, y con el juego
## corriendo funciona desde el inspector remoto. Escribe solo sobre los materiales de
## `world/stylized_2/combinacion_v2/`.

## Materiales de GrassMedium. Vacio cae a la variante medium de v2.
@export var grass_materials: Array[ShaderMaterial] = []:
	set(value):
		grass_materials = value
		_apply_all()

## Materiales del PISO. Reciben los mismos colores y umbrales que el cesped.
@export var ground_materials: Array[ShaderMaterial] = []:
	set(value):
		ground_materials = value
		_apply_all()

const DEFAULT_GRASS_MEDIUM: ShaderMaterial = preload("res://world/stylized_2/combinacion_v2/combinacion_v2_grass_medium.tres")
const DEFAULT_GRASS_TALL: ShaderMaterial = preload("res://world/stylized_2/combinacion_v2/combinacion_v2_grass_tall.tres")
const DEFAULT_GROUND: ShaderMaterial = preload("res://world/stylized_2/combinacion_v2/combinacion_v2_ground.tres")

@export_group("Densidad segura")
## Cantidad de matas medianas. Cambiar este numero NO toca el MultiMesh todavia: pulsa el boton
## de abajo para reconstruir su buffer de transforms de forma segura.
@export_range(1, 30000, 1) var grass_medium_instance_count: int = 10000
## Reconstruye GrassMedium en vez de cambiar instance_count sobre el recurso existente, operacion
## que Godot resuelve vaciando su buffer de transforms.
@export_tool_button("Aplicar GrassMedium", "MultiMesh") var apply_grass_medium: Callable = _rebuild_grass_medium

@export_group("GrassMedium - Zona 1")
## El color que se ve donde no cae ningun parche.
@export var albedo1: Color = Color(0.52156866, 0.7529412, 0.6313726):
	set(value):
		albedo1 = value
		_push_color_medium_and_ground(&"albedo1", value)
## Su oscuro. Conviene MAS SATURADO y mas bajo que el normal, no el normal apagado.
@export var albedo1_dark: Color = Color(0.16831375, 0.4367059, 0.29568632):
	set(value):
		albedo1_dark = value
		_push_color_medium_and_ground(&"albedo1_dark", value)
## El color de la PUNTA en esta area. Mas claro que el normal aclara las puntas de esta zona; mas
## oscuro las apaga. Solo lo usa el cesped -- el piso no tiene puntas.
@export var albedo1_tip: Color = Color(0.88, 0.95, 0.80):
	set(value):
		albedo1_tip = value
		_push_color_medium_and_ground(&"albedo1_tip", value)

@export_group("GrassMedium - Zona 2")
@export var albedo2: Color = Color(0.5176471, 0.7882353, 0.827451):
	set(value):
		albedo2 = value
		_push_color_medium_and_ground(&"albedo2", value)
@export var albedo2_dark: Color = Color(0.12054906, 0.43443137, 0.47992158):
	set(value):
		albedo2_dark = value
		_push_color_medium_and_ground(&"albedo2_dark", value)
@export var albedo2_tip: Color = Color(0.84, 0.96, 0.98):
	set(value):
		albedo2_tip = value
		_push_color_medium_and_ground(&"albedo2_tip", value)
## Cada cuantos METROS se repite el ruido de este parche: el ancho del manchon.
@export_range(0.5, 200.0, 0.1) var albedo2_patch_size: float = 76.0:
	set(value):
		albedo2_patch_size = value
		_push_medium_and_ground(&"albedo2_patch_size", value)
## Piso que el ruido tiene que cruzar para que el parche aparezca. MAS BAJO = parche mas grande.
@export_range(0.0, 1.0, 0.005) var albedo2_threshold: float = 0.53:
	set(value):
		albedo2_threshold = value
		_push_medium_and_ground(&"albedo2_threshold", value)

@export_group("GrassMedium - Zona 3")
@export var albedo3: Color = Color(0.47058824, 0.7529412, 0.75686276):
	set(value):
		albedo3 = value
		_push_color_medium_and_ground(&"albedo3", value)
@export var albedo3_dark: Color = Color(0.10690196, 0.43443139, 0.4389804):
	set(value):
		albedo3_dark = value
		_push_color_medium_and_ground(&"albedo3_dark", value)
@export var albedo3_tip: Color = Color(0.80, 0.94, 0.95):
	set(value):
		albedo3_tip = value
		_push_color_medium_and_ground(&"albedo3_tip", value)
@export_range(0.5, 200.0, 0.1) var albedo3_patch_size: float = 64.7:
	set(value):
		albedo3_patch_size = value
		_push_medium_and_ground(&"albedo3_patch_size", value)
@export_range(0.0, 1.0, 0.005) var albedo3_threshold: float = 0.59:
	set(value):
		albedo3_threshold = value
		_push_medium_and_ground(&"albedo3_threshold", value)

@export_group("GrassMedium - Manchon oscuro")
## Cada cuantos metros se repite el manchon. MAS ALTO = manchones mas chicos y mas frecuentes.
@export_range(0.001, 0.5, 0.001) var shade_scale: float = 0.04:
	set(value):
		shade_scale = value
		_push_medium_and_ground(&"shade_scale", value)
## En cuantas bandas se cuantiza. Menos bandas = borde mas duro, mas lectura de mancha.
@export_range(2.0, 8.0, 1.0) var shade_steps: float = 4.0:
	set(value):
		shade_steps = value
		_push_medium_and_ground(&"shade_steps", value)
## Hasta donde puede bajar. ALTO = se lee como volumen; BAJO = matas enteras oscuras.
@export_range(0.0, 1.0, 0.01) var shade_floor: float = 0.7:
	set(value):
		shade_floor = value
		_push_medium_and_ground(&"shade_floor", value)
## Cuanto entra el oscuro EN EL CESPED. 0 deja la zona plana.
@export_range(0.0, 1.0, 0.05) var grass_shade_amount: float = 1.0:
	set(value):
		grass_shade_amount = value
		_push_medium(&"shade_amount", value)
## Lo mismo para el PISO. Arranca en 0: el piso del tutorial es plano.
@export_range(0.0, 1.0, 0.05) var ground_shade_amount: float = 0.0:
	set(value):
		ground_shade_amount = value
		_push_ground(&"shade_amount", value)

@export_group("GrassMedium - Puntas")
## Desde que altura de la brizna entra el color de punta de la zona. 0 lo reparte por la carta
## entera y lava el color de la base.
@export_range(0.0, 0.99, 0.01) var tip_start: float = 0.64:
	set(value):
		tip_start = value
		_push_medium(&"tip_start", value)
## Cuanto entra ese color. 0 = la punta queda del color de la zona. Es la perilla de "aclarar u
## oscurecer las puntas" a nivel general; el TONO de cada area sale de su albedoN_tip.
@export_range(0.0, 1.0, 0.01) var tip_brightness: float = 0.3:
	set(value):
		tip_brightness = value
		_push_medium(&"tip_brightness", value)
## Forma de la rampa vertical, de la base (0) a la punta (1). La usan el pintado Y el brillo, para
## que suban con el mismo gradiente. 1.0 = lineal; mas alto empuja el efecto hacia la punta; mas
## bajo lo reparte hacia abajo.
@export_range(0.25, 4.0, 0.05) var tip_curve: float = 1.0:
	set(value):
		tip_curve = value
		_push_medium(&"tip_curve", value)

@export_group("GrassMedium - Brillo tramado")
## Brillo de punta cuando le pega la luz, el de IslandGrass. Es 1 BIT: o prende o no, y el borde lo
## decide la matriz de Bayer, asi que sale pixelado y tramado en vez de un degradado suave. 0 apaga.
@export_range(0.0, 2.0, 0.01) var tip_glow: float = 0.6:
	set(value):
		tip_glow = value
		_push_medium(&"tip_glow", value)
## Desde que altura arranca la rampa del brillo. En 0 el gradiente sale de la BASE y sube hasta
## 100% en la punta: es lo que evita que el brillo se lea como un corte a media brizna.
@export_range(0.0, 0.99, 0.01) var tip_glow_start: float = 0.0:
	set(value):
		tip_glow_start = value
		_push_medium(&"tip_glow_start", value)
## Cuanta luz hace falta para que prenda. Alto = solo las briznas mas de cara a la luz.
@export_range(0.0, 1.0, 0.01) var tip_glow_threshold: float = 0.6:
	set(value):
		tip_glow_threshold = value
		_push_medium(&"tip_glow_threshold", value)
## La trama del brillo es PROPIA del cesped: no comparte nada con el dithering de las luces de la
## escena. Mover el dither de la escena no toca esto, y viceversa.
##   Bayer 8x8 - 64 niveles, el gradiente mas suave (default)
##   Bayer 4x4 - 16 niveles, el grano del cesped de IslandGrass
##   Bayer 2x2 - 4 niveles, grano grueso y muy marcado
##   Ruido     - sin patron reconocible; estable por pixel, no hierve
@export_enum("Bayer 8x8", "Bayer 4x4", "Bayer 2x2", "Ruido") var dither_pattern: int = 0:
	set(value):
		dither_pattern = value
		_push_medium(&"dither_pattern", value)
## Tamano del pixel de la trama. 1 = un pixel de pantalla por celda; subirlo engorda el grano.
@export_range(1.0, 8.0, 1.0) var dither_pixel_size: float = 1.0:
	set(value):
		dither_pixel_size = value
		_push_medium(&"dither_pixel_size", value)

## Estos valores solo escriben en GrassTall. Sus defaults conservan el look que tenia el material
## antes de separarlo del panel compartido.
@export_group("GrassTall - Zona 1")
@export var tall_albedo1: Color = Color(0.7483412, 0.7712125, 0.52761763):
	set(value):
		tall_albedo1 = value
		_push_color_tall(&"albedo1", value)
@export var tall_albedo1_dark: Color = Color(0.16831376, 0.4367059, 0.29568633):
	set(value):
		tall_albedo1_dark = value
		_push_color_tall(&"albedo1_dark", value)
@export var tall_albedo1_tip: Color = Color(0.94277257, 0.97558635, 0.90776026):
	set(value):
		tall_albedo1_tip = value
		_push_color_tall(&"albedo1_tip", value)

@export_group("GrassTall - Zona 2")
@export var tall_albedo2: Color = Color(0.3858612, 0.82726204, 0.73675525):
	set(value):
		tall_albedo2 = value
		_push_color_tall(&"albedo2", value)
@export var tall_albedo2_dark: Color = Color(0.12054906, 0.43443137, 0.47992158):
	set(value):
		tall_albedo2_dark = value
		_push_color_tall(&"albedo2_dark", value)
@export var tall_albedo2_tip: Color = Color(1.0072496, 1.1618294, 1.1709996):
	set(value):
		tall_albedo2_tip = value
		_push_color_tall(&"albedo2_tip", value)
@export_range(0.5, 200.0, 0.1) var tall_albedo2_patch_size: float = 8.4:
	set(value):
		tall_albedo2_patch_size = value
		_push_tall(&"albedo2_patch_size", value)
@export_range(0.0, 1.0, 0.005) var tall_albedo2_threshold: float = 0.62:
	set(value):
		tall_albedo2_threshold = value
		_push_tall(&"albedo2_threshold", value)

@export_group("GrassTall - Zona 3")
@export var tall_albedo3: Color = Color(0.5344029, 0.7890802, 0.5172765):
	set(value):
		tall_albedo3 = value
		_push_color_tall(&"albedo3", value)
@export var tall_albedo3_dark: Color = Color(0.10690196, 0.4344314, 0.4389804):
	set(value):
		tall_albedo3_dark = value
		_push_color_tall(&"albedo3_dark", value)
@export var tall_albedo3_tip: Color = Color(0.9242633, 0.9777326, 0.9805046):
	set(value):
		tall_albedo3_tip = value
		_push_color_tall(&"albedo3_tip", value)
@export_range(0.5, 200.0, 0.1) var tall_albedo3_patch_size: float = 26.9:
	set(value):
		tall_albedo3_patch_size = value
		_push_tall(&"albedo3_patch_size", value)
@export_range(0.0, 1.0, 0.005) var tall_albedo3_threshold: float = 0.55:
	set(value):
		tall_albedo3_threshold = value
		_push_tall(&"albedo3_threshold", value)

@export_group("GrassTall - Manchon oscuro")
@export_range(0.001, 0.5, 0.001) var tall_shade_scale: float = 0.445:
	set(value):
		tall_shade_scale = value
		_push_tall(&"shade_scale", value)
@export_range(2.0, 8.0, 1.0) var tall_shade_steps: float = 8.0:
	set(value):
		tall_shade_steps = value
		_push_tall(&"shade_steps", value)
@export_range(0.0, 1.0, 0.01) var tall_shade_floor: float = 0.7:
	set(value):
		tall_shade_floor = value
		_push_tall(&"shade_floor", value)
@export_range(0.0, 1.0, 0.05) var tall_shade_amount: float = 1.0:
	set(value):
		tall_shade_amount = value
		_push_tall(&"shade_amount", value)

@export_group("GrassTall - Puntas y brillo")
@export_range(0.0, 0.99, 0.01) var tall_tip_start: float = 0.35:
	set(value):
		tall_tip_start = value
		_push_tall(&"tip_start", value)
@export_range(0.0, 1.0, 0.01) var tall_tip_brightness: float = 0.88:
	set(value):
		tall_tip_brightness = value
		_push_tall(&"tip_brightness", value)
@export_range(0.25, 4.0, 0.05) var tall_tip_curve: float = 1.1:
	set(value):
		tall_tip_curve = value
		_push_tall(&"tip_curve", value)
@export_range(0.0, 2.0, 0.01) var tall_tip_glow: float = 1.88:
	set(value):
		tall_tip_glow = value
		_push_tall(&"tip_glow", value)
@export_range(0.0, 0.99, 0.01) var tall_tip_glow_start: float = 0.51:
	set(value):
		tall_tip_glow_start = value
		_push_tall(&"tip_glow_start", value)
@export_range(0.0, 1.0, 0.01) var tall_tip_glow_threshold: float = 0.3:
	set(value):
		tall_tip_glow_threshold = value
		_push_tall(&"tip_glow_threshold", value)
@export_enum("Bayer 8x8", "Bayer 4x4", "Bayer 2x2", "Ruido") var tall_dither_pattern: int = 0:
	set(value):
		tall_dither_pattern = value
		_push_tall(&"dither_pattern", value)
@export_range(1.0, 8.0, 1.0) var tall_dither_pixel_size: float = 2.0:
	set(value):
		tall_dither_pixel_size = value
		_push_tall(&"dither_pixel_size", value)

func _ready() -> void:
	# Los setters corren durante la carga, cuando los arrays todavia pueden estar vacios.
	_apply_all()

## Reemplaza el MultiMesh por uno nuevo con un buffer completo. Al bajar conserva una muestra
## distribuida del campo; al subir conserva todas las matas actuales y siembra las adicionales
## dentro de los mismos limites. Nunca asignar instance_count directamente desde el inspector.
func _rebuild_grass_medium() -> void:
	var grass_medium: MultiMeshInstance3D = get_parent().get_node_or_null("GrassMedium") as MultiMeshInstance3D
	if grass_medium == null or grass_medium.multimesh == null:
		push_error("ControlsCombinadoV2 no encontro CombinacionV2/GrassMedium.")
		return

	var source: MultiMesh = grass_medium.multimesh
	# El inspector puede tener una copia sucia en memoria tras tocar instance_count directamente.
	# Ignorar su cache nos asegura partir del ultimo buffer completo guardado en disco.
	if not source.resource_path.is_empty():
		var disk_source: MultiMesh = ResourceLoader.load(
			source.resource_path,
			"",
			ResourceLoader.CACHE_MODE_IGNORE
		) as MultiMesh
		if disk_source != null:
			source = disk_source
	var source_count: int = source.instance_count
	if source_count <= 0:
		push_error("GrassMedium no tiene transforms desde los que reconstruirse.")
		return

	var source_transforms: Array[Transform3D] = []
	var min_origin: Vector3 = source.get_instance_transform(0).origin
	var max_origin: Vector3 = min_origin
	for index in source_count:
		var transform: Transform3D = source.get_instance_transform(index)
		source_transforms.append(transform)
		min_origin = min_origin.min(transform.origin)
		max_origin = max_origin.max(transform.origin)

	var rebuilt: MultiMesh = MultiMesh.new()
	rebuilt.transform_format = source.transform_format
	rebuilt.use_colors = source.use_colors
	rebuilt.use_custom_data = source.use_custom_data
	rebuilt.mesh = source.mesh
	rebuilt.instance_count = grass_medium_instance_count

	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 1369987669
	for index in grass_medium_instance_count:
		var transform: Transform3D
		if index < source_count:
			# Distribuye la seleccion al bajar en lugar de conservar solo una esquina del campo.
			var source_index: int = floori(float(index) * float(source_count) / float(grass_medium_instance_count))
			transform = source_transforms[source_index]
		else:
			# Conserva las escalas y orientaciones ya tuneadas; solo siembra una posicion nueva.
			transform = source_transforms[random.randi_range(0, source_count - 1)]
			transform.origin = Vector3(
				random.randf_range(min_origin.x, max_origin.x),
				random.randf_range(min_origin.y, max_origin.y),
				random.randf_range(min_origin.z, max_origin.z)
			)
		rebuilt.set_instance_transform(index, transform)

	if Engine.is_editor_hint():
		var error: Error = ResourceSaver.save(rebuilt, source.resource_path)
		if error != OK:
			push_error("No se pudo guardar el MultiMesh de GrassMedium: %s" % error_string(error))
			return
	grass_medium.multimesh = rebuilt

func _resolved_medium() -> Array[ShaderMaterial]:
	if grass_materials.is_empty():
		return [DEFAULT_GRASS_MEDIUM] as Array[ShaderMaterial]
	return grass_materials

func _resolved_ground() -> Array[ShaderMaterial]:
	if ground_materials.is_empty():
		return [DEFAULT_GROUND] as Array[ShaderMaterial]
	return ground_materials

func _push_medium(param: StringName, value: Variant) -> void:
	for material in _resolved_medium():
		if material != null:
			material.set_shader_parameter(param, value)

func _push_tall(param: StringName, value: Variant) -> void:
	DEFAULT_GRASS_TALL.set_shader_parameter(param, value)

func _push_ground(param: StringName, value: Variant) -> void:
	for material in _resolved_ground():
		if material != null:
			material.set_shader_parameter(param, value)

## El piso sigue la paleta de Medium; Tall es completamente independiente.
func _push_medium_and_ground(param: StringName, value: Variant) -> void:
	_push_medium(param, value)
	_push_ground(param, value)

## Los COLORES se ceden cuando la escena tiene un WorldVisual: ahi la paleta de los dos mundos sale
## de su tuning, que es la fuente unica. Lo que sigue siendo del panel es la FORMA — tamaño de
## manchon, umbrales, escalones de sombra, donde arranca la punta, tramado: nada de eso lo toca
## WorldVisual, y es lo que de verdad se tunea mirando el campo.
##
## Van por funciones aparte y no por un `if` adentro de _push_*: asi se lee de un vistazo cual de los
## treinta empujes de _apply_all es color y cual no.
func _push_color_medium_and_ground(param: StringName, value: Variant) -> void:
	if WorldVisual.exists_in(self):
		return
	_push_medium_and_ground(param, value)

func _push_color_tall(param: StringName, value: Variant) -> void:
	if WorldVisual.exists_in(self):
		return
	_push_tall(param, value)

func _apply_all() -> void:
	_push_color_medium_and_ground(&"albedo1", albedo1)
	_push_color_medium_and_ground(&"albedo1_dark", albedo1_dark)
	_push_color_medium_and_ground(&"albedo1_tip", albedo1_tip)
	_push_color_medium_and_ground(&"albedo2", albedo2)
	_push_color_medium_and_ground(&"albedo2_dark", albedo2_dark)
	_push_color_medium_and_ground(&"albedo2_tip", albedo2_tip)
	_push_medium_and_ground(&"albedo2_patch_size", albedo2_patch_size)
	_push_medium_and_ground(&"albedo2_threshold", albedo2_threshold)
	_push_color_medium_and_ground(&"albedo3", albedo3)
	_push_color_medium_and_ground(&"albedo3_dark", albedo3_dark)
	_push_color_medium_and_ground(&"albedo3_tip", albedo3_tip)
	_push_medium_and_ground(&"albedo3_patch_size", albedo3_patch_size)
	_push_medium_and_ground(&"albedo3_threshold", albedo3_threshold)
	_push_medium_and_ground(&"shade_scale", shade_scale)
	_push_medium_and_ground(&"shade_steps", shade_steps)
	_push_medium_and_ground(&"shade_floor", shade_floor)
	_push_medium(&"shade_amount", grass_shade_amount)
	_push_ground(&"shade_amount", ground_shade_amount)
	_push_medium(&"tip_start", tip_start)
	_push_medium(&"tip_brightness", tip_brightness)
	_push_medium(&"tip_curve", tip_curve)
	_push_medium(&"tip_glow", tip_glow)
	_push_medium(&"tip_glow_start", tip_glow_start)
	_push_medium(&"tip_glow_threshold", tip_glow_threshold)
	_push_medium(&"dither_pattern", dither_pattern)
	_push_medium(&"dither_pixel_size", dither_pixel_size)
	_push_color_tall(&"albedo1", tall_albedo1)
	_push_color_tall(&"albedo1_dark", tall_albedo1_dark)
	_push_color_tall(&"albedo1_tip", tall_albedo1_tip)
	_push_color_tall(&"albedo2", tall_albedo2)
	_push_color_tall(&"albedo2_dark", tall_albedo2_dark)
	_push_color_tall(&"albedo2_tip", tall_albedo2_tip)
	_push_tall(&"albedo2_patch_size", tall_albedo2_patch_size)
	_push_tall(&"albedo2_threshold", tall_albedo2_threshold)
	_push_color_tall(&"albedo3", tall_albedo3)
	_push_color_tall(&"albedo3_dark", tall_albedo3_dark)
	_push_color_tall(&"albedo3_tip", tall_albedo3_tip)
	_push_tall(&"albedo3_patch_size", tall_albedo3_patch_size)
	_push_tall(&"albedo3_threshold", tall_albedo3_threshold)
	_push_tall(&"shade_scale", tall_shade_scale)
	_push_tall(&"shade_steps", tall_shade_steps)
	_push_tall(&"shade_floor", tall_shade_floor)
	_push_tall(&"shade_amount", tall_shade_amount)
	_push_tall(&"tip_start", tall_tip_start)
	_push_tall(&"tip_brightness", tall_tip_brightness)
	_push_tall(&"tip_curve", tall_tip_curve)
	_push_tall(&"tip_glow", tall_tip_glow)
	_push_tall(&"tip_glow_start", tall_tip_glow_start)
	_push_tall(&"tip_glow_threshold", tall_tip_glow_threshold)
	_push_tall(&"dither_pattern", tall_dither_pattern)
	_push_tall(&"dither_pixel_size", tall_dither_pixel_size)

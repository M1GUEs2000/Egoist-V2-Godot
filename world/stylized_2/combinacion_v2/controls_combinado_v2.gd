@tool
class_name ControlsCombinadoV2 extends Node
## Panel unico de tuning de Combinacion v2. Lo mismo que [ControlsCombinado] (color normal y oscuro
## por zona, parches, manchon) MAS lo propio de v2: el color de PUNTA por zona y el brillo de punta
## tramado copiado del cesped de IslandGrass.
##
## Corre como @tool: mover un valor se ve en el viewport del editor sin darle play, y con el juego
## corriendo funciona desde el inspector remoto. Escribe solo sobre los materiales de
## `world/stylized_2/combinacion_v2/`.

## Materiales del CESPED. Vacio cae a las dos variantes de v2.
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

@export_group("Zona 1 - fondo")
## El color que se ve donde no cae ningun parche.
@export var albedo1: Color = Color(0.52156866, 0.7529412, 0.6313726):
	set(value):
		albedo1 = value
		_push(&"albedo1", value)
## Su oscuro. Conviene MAS SATURADO y mas bajo que el normal, no el normal apagado.
@export var albedo1_dark: Color = Color(0.16831375, 0.4367059, 0.29568632):
	set(value):
		albedo1_dark = value
		_push(&"albedo1_dark", value)
## El color de la PUNTA en esta area. Mas claro que el normal aclara las puntas de esta zona; mas
## oscuro las apaga. Solo lo usa el cesped -- el piso no tiene puntas.
@export var albedo1_tip: Color = Color(0.88, 0.95, 0.80):
	set(value):
		albedo1_tip = value
		_push(&"albedo1_tip", value)

@export_group("Zona 2 - parche")
@export var albedo2: Color = Color(0.5176471, 0.7882353, 0.827451):
	set(value):
		albedo2 = value
		_push(&"albedo2", value)
@export var albedo2_dark: Color = Color(0.12054906, 0.43443137, 0.47992158):
	set(value):
		albedo2_dark = value
		_push(&"albedo2_dark", value)
@export var albedo2_tip: Color = Color(0.84, 0.96, 0.98):
	set(value):
		albedo2_tip = value
		_push(&"albedo2_tip", value)
## Cada cuantos METROS se repite el ruido de este parche: el ancho del manchon.
@export_range(0.5, 200.0, 0.1) var albedo2_patch_size: float = 76.0:
	set(value):
		albedo2_patch_size = value
		_push(&"albedo2_patch_size", value)
## Piso que el ruido tiene que cruzar para que el parche aparezca. MAS BAJO = parche mas grande.
@export_range(0.0, 1.0, 0.005) var albedo2_threshold: float = 0.53:
	set(value):
		albedo2_threshold = value
		_push(&"albedo2_threshold", value)

@export_group("Zona 3 - parche")
@export var albedo3: Color = Color(0.47058824, 0.7529412, 0.75686276):
	set(value):
		albedo3 = value
		_push(&"albedo3", value)
@export var albedo3_dark: Color = Color(0.10690196, 0.43443139, 0.4389804):
	set(value):
		albedo3_dark = value
		_push(&"albedo3_dark", value)
@export var albedo3_tip: Color = Color(0.80, 0.94, 0.95):
	set(value):
		albedo3_tip = value
		_push(&"albedo3_tip", value)
@export_range(0.5, 200.0, 0.1) var albedo3_patch_size: float = 64.7:
	set(value):
		albedo3_patch_size = value
		_push(&"albedo3_patch_size", value)
@export_range(0.0, 1.0, 0.005) var albedo3_threshold: float = 0.59:
	set(value):
		albedo3_threshold = value
		_push(&"albedo3_threshold", value)

@export_group("Manchon oscuro")
## Cada cuantos metros se repite el manchon. MAS ALTO = manchones mas chicos y mas frecuentes.
@export_range(0.001, 0.5, 0.001) var shade_scale: float = 0.04:
	set(value):
		shade_scale = value
		_push(&"shade_scale", value)
## En cuantas bandas se cuantiza. Menos bandas = borde mas duro, mas lectura de mancha.
@export_range(2.0, 8.0, 1.0) var shade_steps: float = 4.0:
	set(value):
		shade_steps = value
		_push(&"shade_steps", value)
## Hasta donde puede bajar. ALTO = se lee como volumen; BAJO = matas enteras oscuras.
@export_range(0.0, 1.0, 0.01) var shade_floor: float = 0.7:
	set(value):
		shade_floor = value
		_push(&"shade_floor", value)
## Cuanto entra el oscuro EN EL CESPED. 0 deja la zona plana.
@export_range(0.0, 1.0, 0.05) var grass_shade_amount: float = 1.0:
	set(value):
		grass_shade_amount = value
		_push_grass(&"shade_amount", value)
## Lo mismo para el PISO. Arranca en 0: el piso del tutorial es plano.
@export_range(0.0, 1.0, 0.05) var ground_shade_amount: float = 0.0:
	set(value):
		ground_shade_amount = value
		_push_ground(&"shade_amount", value)

@export_group("Puntas - pintado")
## Desde que altura de la brizna entra el color de punta de la zona. 0 lo reparte por la carta
## entera y lava el color de la base.
@export_range(0.0, 0.99, 0.01) var tip_start: float = 0.64:
	set(value):
		tip_start = value
		_push_grass(&"tip_start", value)
## Cuanto entra ese color. 0 = la punta queda del color de la zona. Es la perilla de "aclarar u
## oscurecer las puntas" a nivel general; el TONO de cada area sale de su albedoN_tip.
@export_range(0.0, 1.0, 0.01) var tip_brightness: float = 0.3:
	set(value):
		tip_brightness = value
		_push_grass(&"tip_brightness", value)
## Forma de la rampa vertical, de la base (0) a la punta (1). La usan el pintado Y el brillo, para
## que suban con el mismo gradiente. 1.0 = lineal; mas alto empuja el efecto hacia la punta; mas
## bajo lo reparte hacia abajo.
@export_range(0.25, 4.0, 0.05) var tip_curve: float = 1.0:
	set(value):
		tip_curve = value
		_push_grass(&"tip_curve", value)

@export_group("Puntas - brillo tramado")
## Brillo de punta cuando le pega la luz, el de IslandGrass. Es 1 BIT: o prende o no, y el borde lo
## decide la matriz de Bayer, asi que sale pixelado y tramado en vez de un degradado suave. 0 apaga.
@export_range(0.0, 2.0, 0.01) var tip_glow: float = 0.6:
	set(value):
		tip_glow = value
		_push_grass(&"tip_glow", value)
## Desde que altura arranca la rampa del brillo. En 0 el gradiente sale de la BASE y sube hasta
## 100% en la punta: es lo que evita que el brillo se lea como un corte a media brizna.
@export_range(0.0, 0.99, 0.01) var tip_glow_start: float = 0.0:
	set(value):
		tip_glow_start = value
		_push_grass(&"tip_glow_start", value)
## Cuanta luz hace falta para que prenda. Alto = solo las briznas mas de cara a la luz.
@export_range(0.0, 1.0, 0.01) var tip_glow_threshold: float = 0.6:
	set(value):
		tip_glow_threshold = value
		_push_grass(&"tip_glow_threshold", value)
## La trama del brillo es PROPIA del cesped: no comparte nada con el dithering de las luces de la
## escena. Mover el dither de la escena no toca esto, y viceversa.
##   Bayer 8x8 - 64 niveles, el gradiente mas suave (default)
##   Bayer 4x4 - 16 niveles, el grano del cesped de IslandGrass
##   Bayer 2x2 - 4 niveles, grano grueso y muy marcado
##   Ruido     - sin patron reconocible; estable por pixel, no hierve
@export_enum("Bayer 8x8", "Bayer 4x4", "Bayer 2x2", "Ruido") var dither_pattern: int = 0:
	set(value):
		dither_pattern = value
		_push_grass(&"dither_pattern", value)
## Tamano del pixel de la trama. 1 = un pixel de pantalla por celda; subirlo engorda el grano.
@export_range(1.0, 8.0, 1.0) var dither_pixel_size: float = 1.0:
	set(value):
		dither_pixel_size = value
		_push_grass(&"dither_pixel_size", value)

func _ready() -> void:
	# Los setters corren durante la carga, cuando los arrays todavia pueden estar vacios.
	_apply_all()

func _resolved_grass() -> Array[ShaderMaterial]:
	if grass_materials.is_empty():
		return [DEFAULT_GRASS_MEDIUM, DEFAULT_GRASS_TALL] as Array[ShaderMaterial]
	return grass_materials

func _resolved_ground() -> Array[ShaderMaterial]:
	if ground_materials.is_empty():
		return [DEFAULT_GROUND] as Array[ShaderMaterial]
	return ground_materials

func _push_grass(name: StringName, value: Variant) -> void:
	for material in _resolved_grass():
		if material != null:
			material.set_shader_parameter(name, value)

func _push_ground(name: StringName, value: Variant) -> void:
	for material in _resolved_ground():
		if material != null:
			material.set_shader_parameter(name, value)

## Todo lo que vive en zonas.gdshaderinc va a los DOS lados. Los colores de punta tambien: el piso
## los declara aunque no los use, y mandarselos mantiene los dos materiales leyendose igual.
func _push(name: StringName, value: Variant) -> void:
	_push_grass(name, value)
	_push_ground(name, value)

func _apply_all() -> void:
	_push(&"albedo1", albedo1)
	_push(&"albedo1_dark", albedo1_dark)
	_push(&"albedo1_tip", albedo1_tip)
	_push(&"albedo2", albedo2)
	_push(&"albedo2_dark", albedo2_dark)
	_push(&"albedo2_tip", albedo2_tip)
	_push(&"albedo2_patch_size", albedo2_patch_size)
	_push(&"albedo2_threshold", albedo2_threshold)
	_push(&"albedo3", albedo3)
	_push(&"albedo3_dark", albedo3_dark)
	_push(&"albedo3_tip", albedo3_tip)
	_push(&"albedo3_patch_size", albedo3_patch_size)
	_push(&"albedo3_threshold", albedo3_threshold)
	_push(&"shade_scale", shade_scale)
	_push(&"shade_steps", shade_steps)
	_push(&"shade_floor", shade_floor)
	_push_grass(&"shade_amount", grass_shade_amount)
	_push_ground(&"shade_amount", ground_shade_amount)
	_push_grass(&"tip_start", tip_start)
	_push_grass(&"tip_brightness", tip_brightness)
	_push_grass(&"tip_curve", tip_curve)
	_push_grass(&"tip_glow", tip_glow)
	_push_grass(&"tip_glow_start", tip_glow_start)
	_push_grass(&"tip_glow_threshold", tip_glow_threshold)
	_push_grass(&"dither_pattern", dither_pattern)
	_push_grass(&"dither_pixel_size", dither_pixel_size)

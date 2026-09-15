@tool
class_name ControlsCombinado extends Node
## Panel unico de tuning de Combinacion v1: el color NORMAL y el OSCURO de cada una de las tres
## zonas, donde cae cada parche, y cuanto se ve el manchon oscuro.
##
## Mismo patron que [StylizedControls]: corre como @tool, asi que mover un valor en el inspector se
## ve en el viewport del editor sin darle play, y con el juego corriendo funciona desde el inspector
## remoto.
##
## Escribe sobre los materiales de `world/stylized_2/combinacion_v1/` y sobre nadie mas. Los
## uniforms y su significado estan documentados en `zonas.gdshaderinc`, que es el include que
## comparten el cesped y el piso -- por eso el mismo valor de zona llega a los dos de una.

## Materiales del CESPED. Si queda vacio cae al material de v1, asi el panel funciona sin configurar
## nada (mismo criterio que los DEFAULT_PATCH_NOISE de StylizedControls).
@export var grass_materials: Array[ShaderMaterial] = []:
	set(value):
		grass_materials = value
		_apply_all()

## Materiales del PISO. Reciben los mismos colores y umbrales que el cesped: es lo que hace que el
## suelo debajo de una mata sea del color de esa mata.
@export var ground_materials: Array[ShaderMaterial] = []:
	set(value):
		ground_materials = value
		_apply_all()

## Las dos variantes de cesped. Son el MISMO shader y los mismos colores: lo unico que cambia
## entre ellas es la textura de `grass_alpha`, o sea la silueta de la mata.
const DEFAULT_GRASS_MEDIUM: ShaderMaterial = preload("res://world/stylized_2/combinacion_v1/combinacion_v1_grass_medium.tres")
const DEFAULT_GRASS_TALL: ShaderMaterial = preload("res://world/stylized_2/combinacion_v1/combinacion_v1_grass_tall.tres")
const DEFAULT_GROUND_MATERIAL: ShaderMaterial = preload("res://world/stylized_2/combinacion_v1/combinacion_v1_ground.tres")

@export_group("Zona 1 - fondo")
## El color que se ve donde no cae ningun parche.
@export var albedo1: Color = Color(0.52156866, 0.7529412, 0.6313726):
	set(value):
		albedo1 = value
		_push(&"albedo1", value)
## Su oscuro. Conviene MAS SATURADO y mas bajo que el normal, no el normal apagado: el manchon
## oscuro tiene que seguir siendo del color de la zona, no gris.
@export var albedo1_dark: Color = Color(0.16831375, 0.4367059, 0.29568632):
	set(value):
		albedo1_dark = value
		_push(&"albedo1_dark", value)

@export_group("Zona 2 - parche")
## Pisa al fondo donde su ruido cruza el umbral.
@export var albedo2: Color = Color(0.5176471, 0.7882353, 0.827451):
	set(value):
		albedo2 = value
		_push(&"albedo2", value)
@export var albedo2_dark: Color = Color(0.12054906, 0.43443137, 0.47992158):
	set(value):
		albedo2_dark = value
		_push(&"albedo2_dark", value)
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
## Pisa a los dos anteriores donde se solapan.
@export var albedo3: Color = Color(0.47058824, 0.7529412, 0.75686276):
	set(value):
		albedo3 = value
		_push(&"albedo3", value)
@export var albedo3_dark: Color = Color(0.10690196, 0.43443139, 0.4389804):
	set(value):
		albedo3_dark = value
		_push(&"albedo3_dark", value)
@export_range(0.5, 200.0, 0.1) var albedo3_patch_size: float = 64.7:
	set(value):
		albedo3_patch_size = value
		_push(&"albedo3_patch_size", value)
@export_range(0.0, 1.0, 0.005) var albedo3_threshold: float = 0.59:
	set(value):
		albedo3_threshold = value
		_push(&"albedo3_threshold", value)

@export_group("Manchon oscuro")
## Cada cuantos metros se repite el manchon. MAS ALTO = manchones mas chicos y mas frecuentes
## (criterio inverso al de patch_size, que esta en metros).
@export_range(0.001, 0.5, 0.001) var shade_scale: float = 0.04:
	set(value):
		shade_scale = value
		_push(&"shade_scale", value)
## En cuantas bandas se cuantiza el manchon. Menos bandas = borde mas duro, mas lectura de mancha.
@export_range(2.0, 8.0, 1.0) var shade_steps: float = 4.0:
	set(value):
		shade_steps = value
		_push(&"shade_steps", value)
## Hasta donde puede bajar el manchon. ALTO = variacion sutil, se lee como volumen (asi lo hace el
## tutorial). BAJO = matas enteras del color oscuro, que se leen como una sombra tirada encima.
@export_range(0.0, 1.0, 0.01) var shade_floor: float = 0.7:
	set(value):
		shade_floor = value
		_push(&"shade_floor", value)
## Cuanto entra el oscuro EN EL CESPED. 0 deja la zona plana.
@export_range(0.0, 1.0, 0.05) var grass_shade_amount: float = 1.0:
	set(value):
		grass_shade_amount = value
		_push_grass(&"shade_amount", value)
## Lo mismo para el PISO. Arranca en 0 -- el piso del tutorial es plano y solo el cesped manchonea.
## Subirlo mete el mismo manchon abajo, calzado con el del cesped porque comparten el ruido.
@export_range(0.0, 1.0, 0.05) var ground_shade_amount: float = 0.0:
	set(value):
		ground_shade_amount = value
		_push_ground(&"shade_amount", value)

func _ready() -> void:
	# Los setters corren durante la carga de la escena, cuando los arrays todavia pueden estar
	# vacios. Esta pasada deja todo consistente una vez que el arbol existe.
	_apply_all()

func _resolved_grass() -> Array[ShaderMaterial]:
	if grass_materials.is_empty():
		return [DEFAULT_GRASS_MEDIUM, DEFAULT_GRASS_TALL] as Array[ShaderMaterial]
	return grass_materials

func _resolved_ground() -> Array[ShaderMaterial]:
	if ground_materials.is_empty():
		return [DEFAULT_GROUND_MATERIAL] as Array[ShaderMaterial]
	return ground_materials

func _push_grass(name: StringName, value: Variant) -> void:
	for material in _resolved_grass():
		if material != null:
			material.set_shader_parameter(name, value)

func _push_ground(name: StringName, value: Variant) -> void:
	for material in _resolved_ground():
		if material != null:
			material.set_shader_parameter(name, value)

## Todo lo que vive en zonas.gdshaderinc va a los DOS lados: si el cesped y el piso no comparten
## color, umbral y escala de parche, el suelo deja de calzar con la mata que tiene encima.
func _push(name: StringName, value: Variant) -> void:
	_push_grass(name, value)
	_push_ground(name, value)

func _apply_all() -> void:
	_push(&"albedo1", albedo1)
	_push(&"albedo1_dark", albedo1_dark)
	_push(&"albedo2", albedo2)
	_push(&"albedo2_dark", albedo2_dark)
	_push(&"albedo2_patch_size", albedo2_patch_size)
	_push(&"albedo2_threshold", albedo2_threshold)
	_push(&"albedo3", albedo3)
	_push(&"albedo3_dark", albedo3_dark)
	_push(&"albedo3_patch_size", albedo3_patch_size)
	_push(&"albedo3_threshold", albedo3_threshold)
	_push(&"shade_scale", shade_scale)
	_push(&"shade_steps", shade_steps)
	_push(&"shade_floor", shade_floor)
	_push_grass(&"shade_amount", grass_shade_amount)
	_push_ground(&"shade_amount", ground_shade_amount)

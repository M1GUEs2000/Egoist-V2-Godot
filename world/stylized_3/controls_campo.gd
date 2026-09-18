@tool
class_name ControlsCampo extends ControlsCombinadoV2
## El panel de COLOR del campo: [ControlsCombinadoV2] (zonas, manchon, puntas, brillo tramado) MAS
## el grupo de CLUMPS, que es lo unico propio de la escena 3.
##
## El tamano del campo NO esta aca: vive en el nodo hermano `Campo/Area` ([ControlsAreaCampo]).
## Estan separados porque metidos en el mismo nodo el area quedaba al final de setenta propiedades
## heredadas y no habia forma de encontrarla en el inspector.
##
## Los clumps viven aca y no en el sembrador aunque sean sus propiedades, porque prenderlos es UN
## cambio que toca DOS cosas: el sembrador deja de sembrar en las calvas y el piso tiene que pintar
## tierra justo ahi. Tocarlas por separado deja medio efecto puesto (calvas verdes, o tierra debajo
## de pasto vivo), y en el sandbox el panel es la unica autoridad.

const CAMPO_GRASS_MEDIUM: ShaderMaterial = preload("res://world/stylized_3/cesped_campo.tres")
const CAMPO_GRASS_TALL: ShaderMaterial = preload("res://world/stylized_3/campo_grass_tall.tres")
const CAMPO_GROUND: ShaderMaterial = preload("res://world/stylized_3/campo_ground.tres")

@export_group("Clumps de cesped")
## El sembrador al que le manda la forma de los claros. Por default el hermano de la escena 3.
@export_node_path("Node3D") var grass_seeder_path: NodePath = ^"../Cesped":
	set(value):
		grass_seeder_path = value
		_apply_clumps()
## EL toggle. Apagado, el campo es el parejo de siempre y el piso no pinta tierra: los dos lados
## vuelven exactamente al estado anterior, no a una aproximacion.
@export var clumps_enabled: bool = false:
	set(value):
		clumps_enabled = value
		_apply_clumps()
## Piso que el ruido tiene que cruzar para que la mata exista. MAS ALTO = mas calvas.
@export_range(0.0, 1.0, 0.01) var clump_threshold: float = 0.45:
	set(value):
		clump_threshold = value
		_apply_clumps()
## Ancho del manchon, en metros. Chico = cesped apolillado; grande = claros abiertos y pocos.
@export_range(1.0, 80.0, 0.5) var clump_patch_size: float = 12.0:
	set(value):
		clump_patch_size = value
		_apply_clumps()
## Ancho del degrade del borde del claro. 0 = borde duro y se delata el ruido.
@export_range(0.0, 0.5, 0.01) var clump_softness: float = 0.16:
	set(value):
		clump_softness = value
		_apply_clumps()
## Cuanto se achican las matas hacia el borde del claro. Es la variacion de ALTURA: sin esto el
## manchon termina en una pared de matas enteras y se lee como un recorte.
@export_range(0.0, 1.0, 0.01) var clump_height_gain: float = 0.45:
	set(value):
		clump_height_gain = value
		_apply_clumps()

@export_group("Tierra de los claros")
## Cuanta tierra se ve en la calva mas pelada. Es lo que el toggle apaga del lado del piso.
@export_range(0.0, 1.0, 0.01) var dirt_amount: float = 1.0:
	set(value):
		dirt_amount = value
		_apply_clumps()
## Donde arranca la tierra dentro del degrade del claro. Alto = tambien se come el borde raleado.
@export_range(0.0, 1.0, 0.01) var dirt_threshold: float = 0.55:
	set(value):
		dirt_threshold = value
		_apply_dirt()
@export_range(0.0, 0.5, 0.01) var dirt_softness: float = 0.22:
	set(value):
		dirt_softness = value
		_apply_dirt()
@export var dirt_color: Color = Color(0.7607843, 0.65882355, 0.47058824):
	set(value):
		dirt_color = value
		_apply_dirt()
## Su oscuro, para que la tierra tome el mismo manchon escalonado que las zonas del pasto.
@export var dirt_dark: Color = Color(0.5411765, 0.45882353, 0.3137255):
	set(value):
		dirt_dark = value
		_apply_dirt()
@export var dead_dirt_color: Color = Color(0.3372549, 0.32156864, 0.29411766):
	set(value):
		dead_dirt_color = value
		_apply_dirt()
@export var dead_dirt_dark: Color = Color(0.21176471, 0.20392157, 0.1882353):
	set(value):
		dead_dirt_dark = value
		_apply_dirt()
## Cuantos metros del mundo cubre el mapa de claros que recibe el piso. Tiene que alcanzar al PLANO
## del piso, no al campo de cesped: con follow_player el cesped es una ventana que viaja y el piso
## no. Mas chico deja el borde del plano sin tierra (ahi el mapa se lee como campo lleno).
@export_range(10.0, 1000.0, 10.0) var clump_map_extent: float = 500.0:
	set(value):
		clump_map_extent = value
		_apply_clumps()
## Lado del mapa en pixeles. Cada pixel cubre `clump_map_extent / resolucion` metros, asi que con
## manchones chicos hace falta subirlo o la tierra sale con el borde escalonado. Cuesta: el horneado
## es una muestra de ruido por pixel en GDScript, y se rehace con cada cambio de forma del claro.
@export_enum("128:128", "256:256", "512:512", "1024:1024") var clump_map_resolution: int = 256:
	set(value):
		clump_map_resolution = value
		_apply_clumps()

var _bake_pending: bool = false

func _ready() -> void:
	super()
	_apply_clumps()

## El padre cae a los materiales de `combinacion_v2/` cuando los arrays estan vacios, y eso
## escribiria sobre la escena 2. Aca el respaldo son los materiales propios del campo.
func _resolved_grass() -> Array[ShaderMaterial]:
	if grass_materials.is_empty():
		return [CAMPO_GRASS_MEDIUM, CAMPO_GRASS_TALL] as Array[ShaderMaterial]
	return grass_materials

func _resolved_ground() -> Array[ShaderMaterial]:
	if ground_materials.is_empty():
		return [CAMPO_GROUND] as Array[ShaderMaterial]
	return ground_materials

## Los dos lados del toggle en una sola funcion, a proposito: la forma del claro la tienen que leer
## igual el sembrador y el piso, y separarlas es la forma segura de que se desincronicen.
func _apply_clumps() -> void:
	if not is_inside_tree():
		return
	var seeder: StylizedGrass = get_node_or_null(grass_seeder_path) as StylizedGrass
	if seeder != null:
		# Apagado, threshold 0 es lo que ya tenia la escena: no se descarta ninguna mata.
		seeder.clump_threshold = clump_threshold if clumps_enabled else 0.0
		seeder.clump_softness = clump_softness
		seeder.clump_patch_size = clump_patch_size
		seeder.clump_height_gain = clump_height_gain if clumps_enabled else 0.0
	_apply_dirt()
	_push_ground_param(&"clump_extent", clump_map_extent)
	if seeder != null:
		var center: Vector3 = seeder.global_position
		_push_ground_param(&"clump_center", Vector2(center.x, center.z))
	# El horneado se difiere y se agrupa: mover un slider de forma dispara un setter por paso del
	# mouse, y cada mapa son decenas de miles de muestras de ruido en GDScript.
	if clumps_enabled and not _bake_pending:
		_bake_pending = true
		_bake_clump_map.call_deferred()

## Todos los knobs de tierra de una, y no cada setter el suyo: al ABRIR la escena ningun setter de
## color corre, asi que si cada uno empujara solo lo propio el piso arrancaria con los defaults del
## shader hasta que alguien tocara el slider. El panel es la unica autoridad tambien al cargar.
func _apply_dirt() -> void:
	if not is_inside_tree():
		return
	_push_ground_param(&"dirt_amount", dirt_amount if clumps_enabled else 0.0)
	_push_ground_param(&"dirt_threshold", dirt_threshold)
	_push_ground_param(&"dirt_softness", dirt_softness)
	_push_ground_param(&"dirt_color", dirt_color)
	_push_ground_param(&"dirt_dark", dirt_dark)
	_push_ground_param(&"dead_dirt_color", dead_dirt_color)
	_push_ground_param(&"dead_dirt_dark", dead_dirt_dark)

func _bake_clump_map() -> void:
	_bake_pending = false
	if not clumps_enabled:
		return
	var seeder: StylizedGrass = get_node_or_null(grass_seeder_path) as StylizedGrass
	if seeder == null:
		push_warning("ControlsCampo no encontro el sembrador en '%s': el piso queda sin tierra." % grass_seeder_path)
		return
	_push_ground_param(&"clump_map", seeder.bake_clump_map(clump_map_extent, clump_map_resolution))

func _push_ground_param(param: StringName, value: Variant) -> void:
	for material: ShaderMaterial in _resolved_ground():
		if material != null:
			material.set_shader_parameter(param, value)

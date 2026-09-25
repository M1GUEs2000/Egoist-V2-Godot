@tool
class_name ControlsAreaCampo extends Node
## EL PANEL DEL AREA. Vive en su propio nodo (`Campo/Area`) y no en el de los colores: colgado del
## panel de color quedaba al final de setenta propiedades heredadas y habia que scrollear todo el
## inspector para llegar.
##
## Quien siembra el cesped es [StylizedGrass] (`Campo/Cesped`), el mismo sembrador por sectores que
## usa IslandGrass, con el material del Combinacion v2 puesto encima. El cesped se parte en sectores
## de 8 m, VIAJA con el jugador y descarta los lejanos, asi que el costo depende de `grass_reach` y
## de `view_distance`, NO del tamano del piso. Por eso un piso de 500 m ya no hace toser a la
## maquina: solo existe el cesped que te rodea.
##
## De ahi que aca haya DOS medidas y no una:
##   - `field_size` es el PISO, o sea el mundo. Puede ser enorme y no cuesta nada.
##   - `grass_reach` es cuanto CESPED te rodea. Es lo que cuesta, y tiene tope porque mas alla no se
##     ve: el cesped se mueve con vos, asi que un alcance de 120 m alcanza para un piso infinito.

## Ancho (X) y largo (Z) del PISO en metros, con su colision. Agrandarlo es gratis: no suma cesped.
@export var field_size: Vector2 = Vector2(120.0, 120.0):
	set(value):
		field_size = value
		_apply()

@export_group("Cesped")
## Cuantos METROS de cesped te rodean. El campo viaja con el jugador, asi que esto no es el tamano
## del mundo sino el radio sembrado. Es la medida que cuesta: subirla multiplica las matas.
## Tope 120 m, que es el limite del sembrador; con el campo siguiendote no hace falta mas.
@export_range(1.0, 120.0, 1.0) var grass_reach: float = 120.0:
	set(value):
		grass_reach = value
		_apply()
## Cuantas matas por METRO CUADRADO. Se mantiene al cambiar el alcance, asi que el cesped no se
## "estira". 9.8 es la densidad del parche original del v2.
@export_range(0.0, 30.0, 0.1) var density: float = 9.8:
	set(value):
		density = value
		_apply()
## Con esto prendido el campo VIAJA con el jugador en vez de ser un cuadrado fijo. Apagarlo deja el
## cesped clavado alrededor del origen: util para mirarlo desde afuera, caro si el piso es grande.
@export var follow_player: bool = true:
	set(value):
		follow_player = value
		_apply()

@export_group("Vision de los chunks")
## El cesped no es una sola pieza: se siembra en SECTORES de 8 m que entran y salen segun donde
## estes. Todo lo de aca abajo gobierna cuando ves un sector y como entra; el ESTILO (colores,
## zonas, puntas, brillo) vive en el panel hermano `Campo/ControlsCombinado`.
@export_subgroup("Corte de sectores")
## A cuantos metros un sector deja de dibujarse. ES LA PERILLA QUE HACE QUE ESTO CORRA: el frustum
## ya descarta lo que queda a tus espaldas, y esto descarta lo lejano que cae dentro del cono.
@export_range(0.0, 400.0, 5.0) var view_distance: float = 70.0:
	set(value):
		view_distance = value
		_apply()
## Metros de desvanecido antes del corte, para que el sector no aparezca de golpe. Va de la mano de
## la caida de opacidad de abajo: cuanto mas largo, menos se nota que entra un sector nuevo.
@export_range(0.0, 80.0, 1.0) var view_fade: float = 30.0:
	set(value):
		view_fade = value
		_apply()

@export_subgroup("Caida de opacidad")
## Cuanto se ve el cesped pegado al jugador. No es niebla: no tine nada, solo deja pasar menos
## cesped. El recorte es tramado con la matriz de Bayer del shader, asi que no hay transparencia de
## verdad y no hay problemas de orden con decenas de miles de cartas.
@export_range(0.0, 1.0, 0.01) var near_visibility: float = 0.9:
	set(value):
		near_visibility = value
		_apply()
## Cuanto se ve el cesped mas lejano, justo antes de que el sector se corte.
@export_range(0.0, 1.0, 0.01) var far_visibility: float = 0.3:
	set(value):
		far_visibility = value
		_apply()
## A cuantos metros del jugador ARRANCA la caida. Antes de esto el cesped se ve entero.
@export_range(0.0, 200.0, 1.0) var fade_start: float = 18.0:
	set(value):
		fade_start = value
		_apply()

const GROUND_THICKNESS: float = 1.0
## Tope de matas del sembrador. Si la densidad pedida se pasa, se avisa en vez de recortar en silencio.
const MAX_TUFTS: int = 120000

func _ready() -> void:
	_apply()

## Traduce las medidas de este panel a las propiedades del sembrador y estira el piso. El sembrador
## se resiembra solo cuando alguna de sus propiedades cambia.
func _apply() -> void:
	var campo: Node = get_parent()
	if campo == null:
		return

	var grass: StylizedGrass = campo.get_node_or_null("Cesped") as StylizedGrass
	if grass != null:
		var wanted: int = roundi(grass_reach * grass_reach * density)
		if wanted > MAX_TUFTS:
			push_warning("El cesped pide %d matas y el tope son %d: baja la densidad o el alcance." % [wanted, MAX_TUFTS])
		grass.area = grass_reach
		grass.count = mini(wanted, MAX_TUFTS)
		grass.view_distance = view_distance
		grass.view_fade = view_fade
		grass.follow_player = follow_player
		_push_fade(grass.blade_material as ShaderMaterial)

	var ground: MeshInstance3D = campo.get_node_or_null("Ground") as MeshInstance3D
	_resize_ground(ground)
	# El cesped viaja con el jugador pero no sale del piso: sin esto, al caminar fuera del piso el
	# campo lo sigue sembrando en el aire a la altura del Campo.
	if grass != null and ground != null:
		var center: Vector3 = ground.position - grass.position
		grass.ground_bounds = Rect2(Vector2(center.x, center.z) - field_size * 0.5, field_size)

## La caida de opacidad vive en el material del cesped. `fade_end` NO es un knob aparte: se ata a la
## distancia de corte de los sectores, porque si el cesped no llegara al minimo justo ahi, el corte
## volveria a verse como un salto.
func _push_fade(material: ShaderMaterial) -> void:
	if material == null:
		return
	material.set_shader_parameter(&"near_visibility", near_visibility)
	material.set_shader_parameter(&"far_visibility", far_visibility)
	material.set_shader_parameter(&"fade_start", fade_start)
	material.set_shader_parameter(&"fade_end", view_distance if view_distance > 0.0 else 400.0)

## El piso tiene que llegar hasta donde llega el cesped, y su colision con el. Los colores del piso
## salen de coordenadas de mundo, asi que estirarlo no descoloca ningun parche.
func _resize_ground(ground: MeshInstance3D) -> void:
	if ground == null:
		return

	var plane: PlaneMesh = ground.mesh as PlaneMesh
	if plane != null:
		plane.size = field_size

	var shape_node: CollisionShape3D = ground.get_node_or_null("StaticBody3D/CollisionShape3D") as CollisionShape3D
	if shape_node == null:
		return
	var box: BoxShape3D = shape_node.shape as BoxShape3D
	if box == null:
		return
	box.size = Vector3(field_size.x, GROUND_THICKNESS, field_size.y)
	# La cara de arriba de la caja queda a ras del plano visible.
	shape_node.position = Vector3(0.0, -GROUND_THICKNESS * 0.5, 0.0)

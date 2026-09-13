@tool
class_name StylizedRoom extends Node3D
## Cuarto cuadrado con puertas y ventanas, armado por codigo a partir de medidas.
##
## Es `@tool`, a diferencia de StylizedGrass y StylizedFireflies: la geometria se rearma en el
## EDITOR con cada cambio, asi los numeros de abajo se mueven mirando el resultado y no a ciegas.
##
## Lo que arma NO se guarda en el .tscn. Los nodos generados se cuelgan sin `owner`, y un nodo sin
## owner Godot no lo serializa: el archivo sigue teniendo un solo nodo por cuarto por mas que en el
## viewport se vean cuarenta cajas. Por eso tampoco se pueden agarrar los muros uno por uno con el
## gizmo — se mueven con los numeros del inspector, que es lo que hay abajo.
##
## Los muros NO son cuatro cajas: cada lado se corta en tramos alrededor de sus huecos (dintel
## arriba de la puerta, antepecho abajo de la ventana, pilares entre hueco y hueco). Por eso una
## puerta o una ventana es un agujero de verdad por el que entra la luz, y no una textura pintada.
##
## El TECHO y los muros que quedan entre la camara y el cuarto se esconden cuando el jugador entra:
## la camara es fija y mira desde una esquina, asi que sin eso adentro no se ve nada.
##
## OJO con COMO se esconden: no se apagan con `visible = false` sino que pasan a SHADOWS_ONLY. En
## Godot un mesh invisible tampoco proyecta sombra, asi que apagar el techo abriria el cuarto al sol
## y apagar un muro dejaria entrar de golpe toda la luz de su ventana en vez del haz. Con
## SHADOWS_ONLY la caja desaparece de la vista pero sigue tapando la luz: el interior queda oscuro y
## los haces de las ventanas siguen siendo haces. Es el truco central de esta escena.
##
## El techo no tiene colision: es solo visual, no se camina por arriba.

## Medidas INTERIORES del cuarto, en metros. Los muros crecen hacia afuera de esta caja.
@export var interior_size: Vector2 = Vector2(14.0, 14.0):
	set(value):
		interior_size = value
		_queue_rebuild()
@export_range(2.0, 10.0, 0.1) var wall_height: float = 4.0:
	set(value):
		wall_height = value
		_queue_rebuild()
@export_range(0.1, 2.0, 0.05) var wall_thickness: float = 0.4:
	set(value):
		wall_thickness = value
		_queue_rebuild()
## Espesor de la losa del piso. La cara de ARRIBA queda en y = 0 local, asi que el nodo se planta a
## la altura del suelo y no hay que compensar nada.
@export_range(0.05, 1.5, 0.05) var floor_thickness: float = 0.3:
	set(value):
		floor_thickness = value
		_queue_rebuild()
@export_range(0.05, 1.5, 0.05) var roof_thickness: float = 0.4:
	set(value):
		roof_thickness = value
		_queue_rebuild()
## Cuanto vuela el techo por fuera de los muros. Da alero y sombra en la fachada.
@export_range(0.0, 3.0, 0.05) var roof_overhang: float = 0.7:
	set(value):
		roof_overhang = value
		_queue_rebuild()

@export_group("Huecos")
## En que lados hay puerta. Norte es -Z, Sur es +Z, Este es +X, Oeste es -X.
@export_flags("Norte:1", "Sur:2", "Este:4", "Oeste:8") var door_sides: int = 10:
	set(value):
		door_sides = value
		_queue_rebuild()
@export_range(0.8, 6.0, 0.1) var door_width: float = 2.4:
	set(value):
		door_width = value
		_queue_rebuild()
@export_range(1.6, 6.0, 0.1) var door_height: float = 2.8:
	set(value):
		door_height = value
		_queue_rebuild()
@export_flags("Norte:1", "Sur:2", "Este:4", "Oeste:8") var window_sides: int = 15:
	set(value):
		window_sides = value
		_queue_rebuild()
## Cuantas ventanas se INTENTAN por lado. Las que caerian encima de la puerta no se hacen, asi que
## un lado con puerta suele terminar con menos.
@export_range(0, 6, 1) var windows_per_side: int = 2:
	set(value):
		windows_per_side = value
		_queue_rebuild()
@export_range(0.4, 5.0, 0.1) var window_width: float = 1.8:
	set(value):
		window_width = value
		_queue_rebuild()
@export_range(0.4, 4.0, 0.1) var window_height: float = 1.5:
	set(value):
		window_height = value
		_queue_rebuild()
## Altura del antepecho: desde donde arranca la ventana. Mas alto = el haz entra mas tendido.
@export_range(0.0, 4.0, 0.1) var window_sill: float = 1.4:
	set(value):
		window_sill = value
		_queue_rebuild()

@export_subgroup("Ajuste del techo")
## Techo puesto A MANO en la escena, en vez del generado. Existe porque lo generado no se puede
## agarrar con el gizmo: cuelga sin `owner` y un nodo sin owner no aparece en el arbol del editor ni
## se puede seleccionar en el viewport. Un MeshInstance3D de verdad en el .tscn si.
##
## Con esto apuntado, el script NO arma techo y NO le toca la transform al tuyo: lo movés, lo
## escalás y lo rotás como cualquier malla. Lo unico que sigue haciendo es esconderlo al entrar
## (pasarlo a SHADOWS_ONLY), que es lo que hace falta para ver adentro sin que el cuarto se inunde.
##
## La contra: deja de seguir las medidas. Si cambiás `interior_size`, `wall_height` o el alero, el
## techo se queda donde estaba y lo acomodás vos. `roof_offset`, `roof_tilt`, `roof_thickness` y
## `roof_overhang` no le hacen nada — esos son del generado. Vaciá el campo para volver al automatico.
@export_node_path("MeshInstance3D") var roof_path: NodePath:
	set(value):
		roof_path = value
		_queue_rebuild()
## Corrimiento del techo respecto de donde cae solo (justo encima de los muros). Subirlo en Y abre
## una franja de aire entre muro y techo por la que entra luz, que es un recurso, no un error.
@export var roof_offset: Vector3 = Vector3.ZERO:
	set(value):
		roof_offset = value
		_apply_roof_transform()
## Inclinacion del techo en grados sobre el eje X. Lo vuelve un plano caido en vez de una losa
## horizontal. Mucha inclinacion despega las esquinas de los muros.
@export_range(-45.0, 45.0, 0.5) var roof_tilt: float = 0.0:
	set(value):
		roof_tilt = value
		_apply_roof_transform()

@export_subgroup("Ajuste por muro")
## Empuja ese muro hacia AFUERA en metros (negativo lo mete para adentro). Es un retoque, no una
## forma de agrandar el cuarto: el muro se corre pero conserva su largo, asi que pasados unos pocos
## metros se abre una ranura en la esquina. Para cambiar el tamaño esta `interior_size`.
@export_range(-8.0, 8.0, 0.1) var wall_offset_north: float = 0.0:
	set(value):
		wall_offset_north = value
		_queue_rebuild()
@export_range(-8.0, 8.0, 0.1) var wall_offset_south: float = 0.0:
	set(value):
		wall_offset_south = value
		_queue_rebuild()
@export_range(-8.0, 8.0, 0.1) var wall_offset_east: float = 0.0:
	set(value):
		wall_offset_east = value
		_queue_rebuild()
@export_range(-8.0, 8.0, 0.1) var wall_offset_west: float = 0.0:
	set(value):
		wall_offset_west = value
		_queue_rebuild()

@export_group("Materiales")
@export var wall_material: Material:
	set(value):
		wall_material = value
		_queue_rebuild()
@export var floor_material: Material:
	set(value):
		floor_material = value
		_queue_rebuild()
@export var roof_material: Material:
	set(value):
		roof_material = value
		_queue_rebuild()

@export_group("Apertura")
## Lados que se esconden mientras el jugador esta adentro: los que tapan la vista de la camara.
## El default (Sur + Este) es el par que mira a la esquina desde donde encuadra StylizedFixedCamera.
@export_flags("Norte:1", "Sur:2", "Este:4", "Oeste:8") var open_sides: int = 6
@export var hide_roof: bool = true
## Escondido = SHADOWS_ONLY en vez de invisible. Apagarlo lo vuelve invisible de verdad y el cuarto
## se inunda de luz: sirve para VER que hace la sombra, no como opcion de look.
@export var hidden_keeps_shadow: bool = true
## Margen en metros alrededor del cuarto para decidir que el jugador esta "adentro". Sin margen el
## techo parpadea justo en el vano de la puerta.
@export_range(0.0, 4.0, 0.1) var inside_margin: float = 0.6

@export_group("Luz ambiente")
## Piso de luz PROPIO del interior, para que el cuarto no dependa entero de las antorchas.
##
## Es un ReflectionProbe en modo AMBIENT_COLOR, no una luz. La razon es justamente el bug que acaba
## de arreglarse: una OmniLight3D enorme y sin sombra puesta en el centro seria lo obvio, pero una
## luz sin sombra ATRAVIESA las paredes y le pone un halo al pasto de afuera; y con sombra, a este
## tamaño, cuesta mas que todas las antorchas juntas. El probe no es una luz: define una CAJA y a lo
## que este adentro le cambia el ambiente. Cuesta una captura, y con update ONCE esa captura se hace
## una sola vez.
##
## `interior` va prendido para que el cielo no entre por el probe: si no, la nave heredaria el
## ambiente del exterior y esto no serviria para nada.
@export var ambient_enabled: bool = true:
	set(value):
		ambient_enabled = value
		_apply_ambient()
## Color del piso de luz. Frio a proposito: contra el naranja de las antorchas separa los volumenes.
## Igualarlo al de las antorchas aplana el cuarto.
@export var ambient_color: Color = Color(0.22, 0.27, 0.4):
	set(value):
		ambient_color = value
		_apply_ambient()
## Fuerza del piso de luz. En 0 el cuarto vuelve a depender solo de las antorchas.
@export_range(0.0, 4.0, 0.05) var ambient_energy: float = 0.5:
	set(value):
		ambient_energy = value
		_apply_ambient()
## Cuanto sobresale la caja del ambiente por fuera de los muros. Un poco de margen evita que el
## jugador pierda el ambiente justo al pisar el vano de la puerta.
@export_range(0.0, 6.0, 0.1) var ambient_margin: float = 1.0:
	set(value):
		ambient_margin = value
		_apply_ambient()

@export_group("Luz de ventana")
## Un SpotLight3D por ventana, plantado AFUERA y mirando para adentro. No es decoracion: es el que
## hace el haz, porque la niebla volumetrica de la escena se enciende con la luz que la atraviesa y
## el hueco de la ventana es lo unico que deja pasar el cono.
@export var window_lights_enabled: bool = true:
	set(value):
		window_lights_enabled = value
		_queue_rebuild()
## En que lados las ventanas llevan foco. NO es lo mismo que window_sides: los huecos son baratos y
## la luz no. MEDIDO en esta escena: los 10 focos con sombra cuestan 2.9 ms de los 21 del frame, y
## ademas cada uno inyecta en la niebla volumetrica, que es el otro pico. Se dejan encendidos los
## lados cuyo haz entra al cuadro y los demas quedan como hueco a secas.
@export_flags("Norte:1", "Sur:2", "Este:4", "Oeste:8") var window_light_sides: int = 15:
	set(value):
		window_light_sides = value
		_queue_rebuild()
@export var window_light_color: Color = Color(0.56, 0.72, 1.0):
	set(value):
		window_light_color = value
		_apply_window_lights()
@export_range(0.0, 32.0, 0.1) var window_light_energy: float = 4.0:
	set(value):
		window_light_energy = value
		_apply_window_lights()
@export_range(1.0, 60.0, 0.5) var window_light_range: float = 26.0:
	set(value):
		window_light_range = value
		_apply_window_lights()
@export_range(5.0, 80.0, 0.5) var window_light_angle: float = 34.0:
	set(value):
		window_light_angle = value
		_apply_window_lights()
## Cuanto mira hacia abajo, en grados. El charco de luz cae mas cerca del muro cuanto mas alto.
@export_range(0.0, 80.0, 1.0) var window_light_pitch: float = 28.0:
	set(value):
		window_light_pitch = value
		_apply_window_lights()
## A cuantos metros del muro se planta el foco. Lejos = cono mas parejo; cerca = mancha mas dura.
@export_range(0.5, 20.0, 0.5) var window_light_distance: float = 4.0:
	set(value):
		window_light_distance = value
		_apply_window_lights()
## SIN sombra el cono atraviesa el muro entero y no hay ventana que valga: el haz lo recorta la
## sombra del propio muro. Esta aca por si hace falta medir cuanto cuestan.
@export var window_light_shadows: bool = true:
	set(value):
		window_light_shadows = value
		_apply_window_lights()
## Cuanto enciende la niebla volumetrica, o sea cuanto se ve el haz en el aire. 0 = solo el charco
## en el piso.
@export_range(0.0, 8.0, 0.05) var window_light_fog: float = 1.6:
	set(value):
		window_light_fog = value
		_apply_window_lights()

const SIDE_NORTH: int = 1
const SIDE_SOUTH: int = 2
const SIDE_EAST: int = 4
const SIDE_WEST: int = 8
const SIDES: Array[int] = [SIDE_NORTH, SIDE_SOUTH, SIDE_EAST, SIDE_WEST]

## Una sola caja unitaria para todos los tramos: cada muro es la MISMA malla escalada. Un recurso y
## un solo lote de instanciado en vez de treinta BoxMesh distintos.
var _unit_box: BoxMesh = null
## Todo lo que arma el script cuelga de ACA y no del nodo del cuarto. Es la diferencia entre
## reconstruir y borrar la escena: las antorchas y los muebles son hijos puestos a mano en el .tscn,
## y un rebuild que limpiara `get_children()` se los llevaba puestos.
var _generated: Node3D = null
var _body: StaticBody3D = null
var _roof: MeshInstance3D = null
## El techo lo puso el usuario en la escena: se esconde, pero no se le toca la transform.
var _roof_is_manual: bool = false
var _lights_holder: Node3D = null
var _ambient: ReflectionProbe = null
var _window_lights: Array[SpotLight3D] = []
## Tramos de muro por lado, para poder esconder un lado entero de una.
var _side_meshes: Dictionary[int, Array] = {}
var _player: Node3D = null
var _rebuild_pending: bool = false

func _ready() -> void:
	_rebuild()

func _queue_rebuild() -> void:
	if not is_node_ready() or _rebuild_pending:
		return
	_rebuild_pending = true
	_rebuild.call_deferred()

func _rebuild() -> void:
	_rebuild_pending = false
	if is_instance_valid(_generated):
		remove_child(_generated)
		_generated.queue_free()
	_generated = Node3D.new()
	_generated.name = "Construccion"
	add_child(_generated)
	_side_meshes.clear()
	_window_lights.clear()
	_roof = null

	_unit_box = BoxMesh.new()
	_unit_box.size = Vector3.ONE
	_body = StaticBody3D.new()
	_body.name = "Colisiones"
	_generated.add_child(_body)
	_lights_holder = Node3D.new()
	_lights_holder.name = "LucesDeVentana"
	_generated.add_child(_lights_holder)

	var outer: Vector2 = interior_size + Vector2.ONE * (wall_thickness * 2.0)
	# Losa: la cara de arriba en y = 0, asi el nodo se planta directo a la altura del suelo.
	var slab: MeshInstance3D = _add_box(
		Vector3(0.0, -floor_thickness * 0.5, 0.0),
		Vector3(outer.x, floor_thickness, outer.y),
		floor_material,
		"Piso"
	)
	slab.name = "Piso"

	for side: int in SIDES:
		_build_side(side)

	_roof_is_manual = false
	var manual_roof: MeshInstance3D = get_node_or_null(roof_path) as MeshInstance3D
	if manual_roof != null:
		_roof = manual_roof
		_roof_is_manual = true
	elif roof_thickness > 0.0:
		_roof = _add_box(
			Vector3(0.0, wall_height + roof_thickness * 0.5, 0.0),
			Vector3(outer.x + roof_overhang * 2.0, roof_thickness, outer.y + roof_overhang * 2.0),
			roof_material,
			"",  # el techo no tiene colision: es solo visual, no se camina por arriba
			false
		)
		_roof.name = "Techo"
		_apply_roof_transform()

	_ambient = ReflectionProbe.new()
	_ambient.name = "Ambiente"
	# Una sola captura: el interior no cambia de forma, y ALWAYS lo re-renderiza todos los frames.
	_ambient.update_mode = ReflectionProbe.UPDATE_ONCE
	_ambient.interior = true
	_generated.add_child(_ambient)

	_apply_window_lights()
	_apply_ambient()

## El techo se mueve SIN rearmar el cuarto: es un solo nodo y reconstruir cuarenta cajas por cada
## paso de un slider hace que arrastrarlo en el editor se sienta pegajoso.
func _apply_roof_transform() -> void:
	if not is_instance_valid(_roof) or _roof_is_manual:
		return
	var outer: Vector2 = interior_size + Vector2.ONE * (wall_thickness * 2.0)
	_roof.position = Vector3(0.0, wall_height + roof_thickness * 0.5, 0.0) + roof_offset
	_roof.rotation = Vector3(deg_to_rad(roof_tilt), 0.0, 0.0)
	_roof.scale = Vector3(outer.x + roof_overhang * 2.0, roof_thickness, outer.y + roof_overhang * 2.0)

## Arma un lado entero: corta el muro en tramos alrededor de sus huecos y cuelga un foco por
## ventana. Los lados Norte/Sur cubren todo el ancho exterior y los Este/Oeste solo el interior, asi
## las esquinas las cierra uno solo de los dos y no se pisan.
func _build_side(side: int) -> void:
	var along_x: bool = side == SIDE_NORTH or side == SIDE_SOUTH
	var length: float = (interior_size.x + wall_thickness * 2.0) if along_x else interior_size.y
	var half_length: float = length * 0.5
	var offset: float = (interior_size.y if along_x else interior_size.x) * 0.5 + wall_thickness * 0.5 + _side_offset(side)
	var outward: float = 1.0 if (side == SIDE_SOUTH or side == SIDE_EAST) else -1.0
	# Normal hacia AFUERA: es la que usa la luz de ventana para plantarse del lado de la calle.
	var normal: Vector3 = (Vector3(0.0, 0.0, outward) if along_x else Vector3(outward, 0.0, 0.0))

	var openings: Array[Dictionary] = []
	if door_sides & side:
		openings.append({"u": 0.0, "w": door_width, "y0": 0.0, "y1": door_height, "window": false})
	if (window_sides & side) and windows_per_side > 0:
		for index: int in range(windows_per_side):
			var u: float = -half_length + length * float(index + 1) / float(windows_per_side + 1)
			# Una ventana encima de la puerta no es una ventana: es la puerta mas alta. Se descarta,
			# y por eso un lado con puerta termina con menos ventanas que windows_per_side.
			var clearance: float = (door_width + window_width) * 0.5 + wall_thickness
			if (door_sides & side) and absf(u) < clearance:
				continue
			openings.append({
				"u": u,
				"w": window_width,
				"y0": window_sill,
				"y1": minf(window_sill + window_height, wall_height),
				"window": true,
			})
	openings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["u"]) < float(b["u"]))

	var meshes: Array[MeshInstance3D] = []
	var cursor: float = -half_length
	for opening: Dictionary in openings:
		var u: float = float(opening["u"])
		var left: float = u - float(opening["w"]) * 0.5
		var right: float = u + float(opening["w"]) * 0.5
		var y0: float = float(opening["y0"])
		var y1: float = float(opening["y1"])
		if left - cursor > 0.001:
			meshes.append(_add_wall_piece(side, along_x, offset * outward, (cursor + left) * 0.5, left - cursor, 0.0, wall_height))
		if y0 > 0.001:  # antepecho: el pedazo de muro debajo de la ventana
			meshes.append(_add_wall_piece(side, along_x, offset * outward, u, right - left, 0.0, y0))
		if y1 < wall_height - 0.001:  # dintel: el pedazo de arriba, el que hace que el hueco sea hueco
			meshes.append(_add_wall_piece(side, along_x, offset * outward, u, right - left, y1, wall_height))
		if bool(opening["window"]) and window_lights_enabled and (window_light_sides & side):
			_add_window_light(along_x, offset * outward, u, (y0 + y1) * 0.5, normal)
		cursor = right
	if half_length - cursor > 0.001:
		meshes.append(_add_wall_piece(side, along_x, offset * outward, (cursor + half_length) * 0.5, half_length - cursor, 0.0, wall_height))
	_side_meshes[side] = meshes

## Cuanto se corrio ese muro a mano desde el inspector.
func _side_offset(side: int) -> float:
	match side:
		SIDE_NORTH:
			return wall_offset_north
		SIDE_SOUTH:
			return wall_offset_south
		SIDE_EAST:
			return wall_offset_east
		SIDE_WEST:
			return wall_offset_west
	return 0.0

## Un tramo de muro. `u` corre a lo largo del lado y `across` es la coordenada fija del muro.
func _add_wall_piece(side: int, along_x: bool, across: float, u: float, run: float, y0: float, y1: float) -> MeshInstance3D:
	var height: float = y1 - y0
	var center_y: float = (y0 + y1) * 0.5
	var at: Vector3 = Vector3(u, center_y, across) if along_x else Vector3(across, center_y, u)
	var size: Vector3 = Vector3(run, height, wall_thickness) if along_x else Vector3(wall_thickness, height, run)
	var mesh: MeshInstance3D = _add_box(at, size, wall_material, "Muro%d" % side)
	return mesh

## Caja con su colision. `collision_name` vacio = solo malla (el techo).
func _add_box(at: Vector3, size: Vector3, material: Material, collision_name: String, with_collision: bool = true) -> MeshInstance3D:
	var mesh: MeshInstance3D = MeshInstance3D.new()
	mesh.mesh = _unit_box
	mesh.material_override = material
	mesh.position = at
	mesh.scale = size
	_generated.add_child(mesh)
	if with_collision and not collision_name.is_empty():
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = size
		var collision: CollisionShape3D = CollisionShape3D.new()
		collision.shape = shape
		collision.position = at
		_body.add_child(collision)
	return mesh

func _add_window_light(along_x: bool, across: float, u: float, y: float, normal: Vector3) -> void:
	var at_wall: Vector3 = Vector3(u, y, across) if along_x else Vector3(across, y, u)
	var light: SpotLight3D = SpotLight3D.new()
	light.name = "Ventana"
	_lights_holder.add_child(light)
	light.position = at_wall + normal * window_light_distance + Vector3.UP * (window_light_distance * tan(deg_to_rad(window_light_pitch)))
	# look_at razona en GLOBAL, asi que el punto de mira se pasa convertido: si no, el cuarto rotado
	# o corrido apuntaria los focos a cualquier lado.
	light.look_at(to_global(at_wall - normal * 2.0), Vector3.UP)
	_window_lights.append(light)

func _apply_window_lights() -> void:
	for light: SpotLight3D in _window_lights:
		if not is_instance_valid(light):
			continue
		light.light_color = window_light_color
		light.light_energy = window_light_energy
		light.light_volumetric_fog_energy = window_light_fog
		light.spot_range = window_light_range
		light.spot_angle = window_light_angle
		light.shadow_enabled = window_light_shadows
		# Mismo motivo que en StylizedTorch: el normal bias de Godot vale 1.0, o sea un metro, y con
		# muros mas finos que eso la muestra de la sombra sale por el otro lado y el muro deja de tapar.
		light.shadow_normal_bias = 0.05
		light.shadow_bias = 0.02

## La caja del ambiente se calca del cuarto: al cambiar las medidas no hay que reacomodarla a mano.
func _apply_ambient() -> void:
	if not is_instance_valid(_ambient):
		return
	var outer: Vector2 = interior_size + Vector2.ONE * (wall_thickness * 2.0 + ambient_margin * 2.0)
	var tall: float = wall_height + roof_thickness + ambient_margin
	_ambient.size = Vector3(outer.x, tall, outer.y)
	_ambient.position = Vector3(0.0, tall * 0.5, 0.0)
	_ambient.ambient_mode = ReflectionProbe.AMBIENT_COLOR if ambient_enabled else ReflectionProbe.AMBIENT_DISABLED
	_ambient.ambient_color = ambient_color
	_ambient.ambient_color_energy = ambient_energy

func _process(_delta: float) -> void:
	# En el editor no hay jugador ni nada que esconder: el cuarto se muestra entero, que es
	# justamente lo que se quiere mientras se lo acomoda.
	if Engine.is_editor_hint():
		return
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	var inside: bool = is_inside(_player.global_position)
	if _roof != null:
		_set_hidden(_roof, inside and hide_roof)
	for side: int in SIDES:
		if not _side_meshes.has(side):
			continue
		var hidden: bool = inside and bool(open_sides & side)
		for mesh: MeshInstance3D in _side_meshes[side]:
			_set_hidden(mesh, hidden)

## Si un punto del mundo cae adentro del cuarto. Es publico porque no lo usa solo el techo: el
## cambio de camara pregunta lo mismo, y si cada uno se armara su caja por separado terminarian
## discrepando justo en el vano de la puerta.
func is_inside(at: Vector3) -> bool:
	var local: Vector3 = to_local(at)
	var half: Vector2 = interior_size * 0.5 + Vector2.ONE * (wall_thickness + inside_margin)
	var in_plan: bool = absf(local.x) <= half.x and absf(local.z) <= half.y
	return in_plan and local.y > -1.0 and local.y < wall_height + roof_thickness

## Esconder = SHADOWS_ONLY, no invisible. Ver la cabecera: un mesh invisible deja de tapar la luz y
## el cuarto se inunda; asi desaparece de la vista pero la sombra que proyecta sigue intacta.
func _set_hidden(mesh: MeshInstance3D, hidden: bool) -> void:
	if hidden:
		if hidden_keeps_shadow:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			mesh.visible = true
		else:
			mesh.visible = false
	else:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mesh.visible = true

@tool
class_name StylizedGrass extends Node3D
## Mechones en sectores, visibles tambien en el editor.
##
## Es @tool para poder juzgar densidad y silueta sin entrar al juego. Es seguro porque los sectores
## se cuelgan con add_child() SIN fijarles owner: Godot solo serializa los nodos que tienen owner,
## asi que las decenas de miles de matas nunca entran al .tscn por mas que se guarde la escena con
## el campo armado. Si algun dia alguien les pone owner, esto deja de ser seguro.
##
## Extiende Node3D y no MultiMeshInstance3D: este nodo no dibuja nada, solo cuelga un sector por
## celda del mundo y cada sector tiene su propio MultiMeshInstance3D. PENDIENTE: en las escenas el
## nodo todavia esta creado como MultiMeshInstance3D, asi que sigue reservando una VisualInstance3D
## en el servidor de render que no se usa nunca. Cambiarle el tipo a Node3D en el editor lo libera;
## el script ya acepta las dos cosas porque MultiMeshInstance3D hereda de Node3D.

@export var blade_material: ShaderMaterial:
	set(value):
		blade_material = value
		_queue_rebuild()
## Cuantos mechones se SORTEAN (tres variantes). No es el total final: el clump map de abajo
## descarta los que caen en un claro, asi que el numero de matas vivas es menor y baja cuando
## subis clump_threshold. Es la misma semantica que la densidad de un grass type de Unreal.
@export_range(0, 120000, 500) var count: int = 48000:
	set(value):
		count = value
		_queue_rebuild()
@export_range(1.0, 120.0, 1.0) var area: float = 57.0:
	set(value):
		area = value
		_queue_rebuild()
## Ancho y altura del mechon medio, en metros.
@export var blade_size: Vector2 = Vector2(0.65, 0.55):
	set(value):
		blade_size = value
		_queue_rebuild()
@export_range(0.0, 1.0, 0.05) var size_variation: float = 0.35:
	set(value):
		size_variation = value
		_queue_rebuild()
@export var random_seed: int = 1:
	set(value):
		random_seed = value
		_queue_rebuild()
## Distancia a la que un sector deja de dibujarse, en metros. El frustum ya saca lo que queda atras
## de la camara, pero un sector lejano que cae DENTRO del cono se dibuja entero igual aunque mida
## cuatro pixeles: esto lo corta. 0 = sin limite, se dibuja todo como antes.
@export_range(0.0, 400.0, 5.0) var view_distance: float = 0.0:
	set(value):
		view_distance = value
		_queue_rebuild()
## Metros antes del corte en los que el sector se va desvaneciendo, para que no aparezca de golpe.
## El fade lo hace Godot con la misma trama de alfa que ya usa el cesped, asi que entra pixelado y
## no como un degradado suave. 0 = corte seco.
@export_range(0.0, 80.0, 1.0) var view_fade: float = 16.0:
	set(value):
		view_fade = value
		_queue_rebuild()
@export var blades_cast_shadows: bool = false:
	set(value):
		blades_cast_shadows = value
		_queue_rebuild()
## Mascara pintada de densidad, opcional. El canal ROJO dice cuanto cesped crece en cada punto:
## negro = nada, blanco = lo que digan los demas controles. Es el equivalente al "layer sample" de
## Unreal, y se multiplica con el clump map en vez de reemplazarlo: la mascara dice DONDE puede
## haber cesped (caminos, claros a mano) y el ruido le pone la irregularidad fina adentro.
## Fuera de la mascara no crece nada, asi que la mascara tambien define hasta donde llega el campo.
@export var density_mask: Texture2D:
	set(value):
		density_mask = value
		_queue_rebuild()
## Cuantos metros cubre la mascara, centrada en el nodo. 0 = usar `area`.
@export_range(0.0, 400.0, 1.0) var density_mask_extent: float = 0.0:
	set(value):
		density_mask_extent = value
		_queue_rebuild()
## Densidad en MANCHONES. Sin esto el campo sale perfectamente uniforme y se lee como alfombra:
## lo que hace que un pastizal parezca un pastizal son las calvas y los claros donde asoma el piso.
## Este ruido decide DONDE crece la mata, no de que color es -- el color lo reparten albedo2_noise
## y albedo3_noise dentro del shader, que son otro ruido y van a otra escala.
## Piso que el ruido tiene que cruzar para que la mata exista. MAS ALTO = mas calvas. En 0.0 no se
## descarta ninguna y el campo vuelve a ser el uniforme de siempre. MEDIDO sobre este ruido, no
## elegido a ojo: en 0.35 solo se caia el 15% y no se notaba nada; en 0.60 quedaba el campo pelado
## con 25%. En 0.45 sobrevive el 62% y los claros se leen sin que aparezca el piso desnudo.
@export_range(0.0, 1.0, 0.01) var clump_threshold: float = 0.45:
	set(value):
		clump_threshold = value
		_queue_rebuild()
## Ancho del manchon, en metros. Chico = cesped apolillado; grande = claros abiertos y pocos.
@export_range(1.0, 80.0, 0.5) var clump_patch_size: float = 9.0:
	set(value):
		clump_patch_size = value
		_queue_rebuild()
## Ancho del degrade del borde del claro, en unidades de ruido. El ruido no decide por si o por no
## sino que da una PROBABILIDAD: justo en el umbral la mata nace una de cada dos veces, asi el claro
## se ralea de a poco en vez de terminar en un filo recortado que delata el ruido. 0 = borde duro.
@export_range(0.0, 0.5, 0.01) var clump_softness: float = 0.16:
	set(value):
		clump_softness = value
		_queue_rebuild()
## Cuanto ACHICA la mata el borde del claro. Una mata que sobrevive justo en el filo del manchon sale
## igual de alta que una del centro, y eso delata que el claro es un recorte y no un manchon que se
## ralea: el pastizal queda con paredes. Con esto la mata escala por lo mismo que decidio si nacia,
## asi el manchon se apaga por altura ANTES de apagarse por cantidad. En 0 no hace nada y las matas
## salen todas del mismo tamano que antes.
## Solo ACHICA (nunca agranda) a proposito: el AABB de cada sector se calcula con `size_variation`,
## y una mata mas alta que eso se recortaria al salir de camara.
@export_range(0.0, 1.0, 0.01) var clump_height_gain: float = 0.0:
	set(value):
		clump_height_gain = value
		_queue_rebuild()
## Cuantas matas se reemplazan por una flor. Es un piso sobre el ruido: MAS BAJO = mas flores.
## En 1.0 no sale ninguna.
@export_range(0.0, 1.0, 0.01) var flower_threshold: float = 0.72:
	set(value):
		flower_threshold = value
		_queue_rebuild()
## Ancho del manchon de flores, en metros. Chico = flores sueltas repartidas; grande = ramos.
@export_range(0.5, 60.0, 0.5) var flower_patch_size: float = 6.0:
	set(value):
		flower_patch_size = value
		_queue_rebuild()
## El campo VIAJA con el jugador en vez de ser un cuadrado fijo: los sectores que quedan atras se
## reciclan adelante en vez de crearse y destruirse, asi el costo depende de `area` y no del tamano
## del mundo. Casi siempre va de la mano de view_distance, porque si no se ve el borde del cuadrado.
## Apagado, la grilla se arma una vez centrada en el nodo y no se mueve: eso es lo que quiere el
## sandbox, que es una isla fija.
@export var follow_player: bool = false:
	set(value):
		follow_player = value
		_queue_rebuild()
## Rectangulo del PISO en el plano XZ del nodo. Con follow_player el campo viaja sin fin, y sin esto
## siembra a la altura del nodo aunque abajo ya no haya piso: salir del piso deja cesped flotando
## alrededor del jugador. Tamano cero = sin limite.
@export var ground_bounds: Rect2 = Rect2():
	set(value):
		ground_bounds = value
		_queue_rebuild()
## Tope de sectores que se rellenan por frame. Subirlo hace que el cesped alcance antes al jugador
## corriendo, pero cada relleno cuesta un sector entero de matas y puede dar un tironcito. Solo se
## usa con follow_player.
@export_range(1, 16, 1) var sectors_per_frame: int = 2
## Cartas billboard en vez de los mechones 3D. Las briznas finas median menos de un pixel a
## distancia y titilaban: la geometria no se puede filtrar, la textura del atlas si (mipmaps).
## Cuesta 2 triangulos por mechon en vez de ~84. Empuja sus dos uniforms al material para que el
## toggle sea uno solo y el shader no quede a mitad de camino.
@export var billboard_cards: bool = true:
	set(value):
		billboard_cards = value
		_queue_rebuild()

@export_group("Colisiones")
## El cesped no nace donde hay algo solido. Se resuelve al SEMBRAR y no por frame: una mata que ya
## nacio no se entera de nada, asi que esto cuesta una consulta al espacio fisico por mata, una sola
## vez por sector, y cero durante el juego. El precio es que un cuerpo que se mueve no abre camino
## en el pasto -- para eso esta el empuje del jugador del shader, que es otra cosa.
@export var avoid_collisions: bool = false:
	set(value):
		avoid_collisions = value
		_queue_rebuild()
## Contra que capas se pregunta. Por defecto solo "world": el jugador y los enemigos no tienen que
## dejar un calvo permanente por haber estado parados ahi cuando se sembro.
@export_flags_3d_physics var collision_mask: int = 1:
	set(value):
		collision_mask = value
		_queue_rebuild()
## Cuanto aire pide una mata alrededor suyo, en metros. Es el radio del cilindro con el que se
## pregunta, asi que tambien es lo que se despega el cesped de la cara de una pared: en 0 las matas
## del borde quedan la mitad adentro del muro.
@export_range(0.0, 2.0, 0.05) var collision_clearance: float = 0.3:
	set(value):
		collision_clearance = value
		_queue_rebuild()
## Hasta que altura mira la consulta, en metros sobre el nodo. Tiene que pasar el TECHO de lo que se
## quiera esquivar: el cilindro busca solido entre `collision_probe_floor` y esta altura, asi que un
## muro mas alto que esto se detecta igual por sus caras, pero un volumen cerrado mas alto que esto
## podria no tocar el cilindro por ningun lado.
@export_range(0.5, 40.0, 0.5) var collision_probe_height: float = 6.0:
	set(value):
		collision_probe_height = value
		_queue_rebuild()
## Desde que altura arranca la consulta, en metros sobre el nodo. Existe para NO tocar el piso: el
## suelo tambien es un cuerpo solido, y preguntando desde 0.0 el campo entero se borraria a si mismo.
@export_range(0.0, 2.0, 0.01) var collision_probe_floor: float = 0.05:
	set(value):
		collision_probe_floor = value
		_queue_rebuild()
@export_group("")

const MESHES: Array[Mesh] = [
	preload("res://assets/models/cesped_referencia/grass_short_mesh.tres"),
	preload("res://assets/models/cesped_referencia/grass_medium_mesh.tres"),
	preload("res://assets/models/cesped_referencia/grass_tall_mesh.tres"),
]
## Atlas horneado desde los tres mechones de MESHES, una celda por variante.
const BLADE_ATLAS: Texture2D = preload("res://assets/models/cesped_referencia/billboard/cesped_atlas.png")
## Celda del atlas, en metros. Es el tamano real con el que se horneo: 160 px/m.
const CARD_SIZE: Vector2 = Vector2(0.40, 0.60)
## Filas del atlas, de arriba hacia abajo: 0=tall, 1=medium, 2=short, 3=flor. La variante que maneja
## el resto del script va 0=short, 1=medium, 2=tall, 3=flor, asi que hace falta la tabla: no es una
## simple inversion desde que la flor se sumo como cuarta fila.
const ATLAS_ROWS: int = 4
const VARIANT_ROW: Array[int] = [2, 1, 0, 3]
## Indice de variante de la flor. Solo existe con cartas billboard: no hay malla 3D de flor.
const FLOWER_VARIANT: int = 3
const SECTOR_SIZE: float = 8.0
## Tope del desplazamiento combinado en el shader.
const MAX_DISPLACEMENT: float = 2.5

var _player: Node3D
var _rebuild_pending: bool = false
## UNA sola carta para las cuatro variantes: la fila del atlas viaja por instancia.
var _card_mesh: Mesh = null
var _flower_noise: FastNoiseLite = FastNoiseLite.new()
var _clump_noise: FastNoiseLite = FastNoiseLite.new()
## Sector vivo por celda del mundo. Los nodos se reciclan; esta tabla dice cual esta donde.
var _sectors: Dictionary[Vector2i, Node3D] = {}
var _streamed_center: Vector2i = Vector2i.ZERO
## Uno solo para todos los sectores: rellenar uno reasigna la semilla en vez de instanciar un
## RandomNumberGenerator nuevo cada vez que se recicla.
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Imagen de density_mask ya descomprimida. get_image() en una textura comprimida devuelve datos que
## get_pixel() no sabe leer, asi que se descomprime una vez aca y no una vez por mata.
var _mask_image: Image = null
## Consulta reusada para el carve por colision. Armarla una vez por mata costaba mas que la consulta
## misma: son dos Resource y un Transform3D nuevos por brizna.
var _probe_query: PhysicsShapeQueryParameters3D = null
var _probe_cylinder: CylinderShape3D = null
## La misma consulta pero del tamano de un sector entero, para saber de una si hay ALGO ahi. En un
## campo abierto no hay nada en casi ningun sector, y esa respuesta sale gratis: sin esto habria que
## preguntar mata por mata en 225 sectores vacios para no borrar ninguna.
var _sector_query: PhysicsShapeQueryParameters3D = null
var _sector_box: BoxShape3D = null

func _ready() -> void:
	_queue_rebuild()

func _process(_delta: float) -> void:
	# En el editor el campo se arma y se queda quieto: no hay jugador que empujar ni sectores que
	# streamear, y seguir al nodo Player del editor reordenaria la grilla al moverlo en la escena.
	if Engine.is_editor_hint():
		return
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		# Sin jugador no hay nada que empujar ni que seguir: se apaga el _process y lo vuelve a
		# prender _on_player_entered cuando alguien entre al grupo. Antes esto barria el grupo entero
		# todos los frames para siempre en cualquier escena sin jugador.
		if _player == null:
			if blade_material != null:
				blade_material.set_shader_parameter(&"player_position", Vector3.ONE * 100000.0)
			set_process(false)
			get_tree().node_added.connect(_on_node_added)
			return
	if blade_material != null:
		blade_material.set_shader_parameter(&"player_position", _player.global_position)
	if follow_player:
		_stream_sectors()

## Vuelve a prender el _process en cuanto aparece un jugador, para no tener que sondear el grupo.
func _on_node_added(node: Node) -> void:
	if node.is_in_group("player"):
		get_tree().node_added.disconnect(_on_node_added)
		set_process(true)

func _queue_rebuild() -> void:
	if not is_node_ready() or _rebuild_pending:
		return
	_rebuild_pending = true
	_rebuild.call_deferred()

## Celda del jugador en coordenadas de sector. Sin follow_player la grilla no se mueve nunca, asi
## que el centro es el origen del nodo y esto devuelve siempre la misma celda.
func _center_cell() -> Vector2i:
	if not follow_player or not is_instance_valid(_player):
		return Vector2i.ZERO
	var local: Vector3 = to_local(_player.global_position)
	return Vector2i(roundi(local.x / SECTOR_SIZE), roundi(local.z / SECTOR_SIZE))

## Cuantos sectores de radio hace falta para cubrir `area`. La grilla esta centrada en una CELDA,
## asi que siempre tiene un numero impar de sectores por lado y casi nunca da justo: se redondea
## para ARRIBA, para que nunca haya menos campo del que se pidio. Con area 60 y sectores de 8 da
## radio 4, o sea 9 celdas y 72 m de lado.
func _sector_radius() -> int:
	return maxi(0, ceili((area / SECTOR_SIZE - 1.0) * 0.5))

## Celdas que tienen que existir alrededor de un centro.
func _wanted_cells(center: Vector2i) -> Array[Vector2i]:
	var radius: int = _sector_radius()
	var cells: Array[Vector2i] = []
	for x: int in range(center.x - radius, center.x + radius + 1):
		for y: int in range(center.y - radius, center.y + radius + 1):
			cells.append(Vector2i(x, y))
	return cells

## Cuantas matas se sortean en un sector. `count` se reparte entre las celdas que hay DE VERDAD, no
## entre las que entrarian en `area`: asi el total sigue siendo `count` aunque el redondeo de la
## grilla haya agrandado el campo, y `count` no se vuelve un numero que no significa nada.
func _tufts_per_sector() -> int:
	var cells: float = float(_sector_radius() * 2 + 1)
	return maxi(0, roundi(float(count) / (cells * cells)))

func _rebuild() -> void:
	_rebuild_pending = false
	_setup_collision_probe()
	if blade_material != null:
		blade_material.set_shader_parameter(&"use_blade_mask", billboard_cards)
		blade_material.set_shader_parameter(&"billboard", billboard_cards)
		if billboard_cards:
			blade_material.set_shader_parameter(&"blade_mask", BLADE_ATLAS)
	if billboard_cards and _card_mesh == null:
		_card_mesh = _build_card()
	_flower_noise.seed = random_seed + 977
	_flower_noise.frequency = 1.0 / maxf(flower_patch_size, 0.01)
	_configure_clump_noise()
	_mask_image = null
	if density_mask != null:
		var image: Image = density_mask.get_image()
		if image != null:
			if image.is_compressed():
				image = image.duplicate()
				image.decompress()
			_mask_image = image
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_sectors.clear()
	var center: Vector2i = _center_cell()
	for cell: Vector2i in _wanted_cells(center):
		var holder: Node3D = Node3D.new()
		holder.name = "Sector_%d_%d" % [cell.x, cell.y]
		holder.position = Vector3(cell.x * SECTOR_SIZE, 0.0, cell.y * SECTOR_SIZE)
		add_child(holder)
		_sectors[cell] = holder
		_fill_sector(holder, cell)
	_streamed_center = center

## Mueve los sectores que quedaron atras del jugador hacia los huecos de adelante, en vez de crear y
## destruir nodos. Es lo que hace que el costo dependa de `area` y no del tamano del mundo.
func _stream_sectors() -> void:
	if _sectors.is_empty():
		return
	var center: Vector2i = _center_cell()
	if center == _streamed_center:
		return
	var wanted: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in _wanted_cells(center):
		wanted[cell] = true
	var spare: Array[Vector2i] = []
	for cell: Vector2i in _sectors:
		if not wanted.has(cell):
			spare.append(cell)
	var missing: Array[Vector2i] = []
	for cell: Vector2i in wanted:
		if not _sectors.has(cell):
			missing.append(cell)
	if missing.is_empty() or spare.is_empty():
		_streamed_center = center
		return
	# Los huecos se tapan de adentro hacia afuera y se sacrifican los sectores mas lejanos primero: si
	# el presupuesto del frame no alcanza, lo que queda sin cesped es lo mas lejano y lo menos visible,
	# no un agujero al lado del jugador.
	missing.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - center).length_squared() < (b - center).length_squared())
	spare.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - center).length_squared() > (b - center).length_squared())
	var moves: int = mini(maxi(1, sectors_per_frame), mini(spare.size(), missing.size()))
	for index: int in range(moves):
		var holder: Node3D = _sectors[spare[index]]
		_sectors.erase(spare[index])
		var cell: Vector2i = missing[index]
		holder.name = "Sector_%d_%d" % [cell.x, cell.y]
		holder.position = Vector3(cell.x * SECTOR_SIZE, 0.0, cell.y * SECTOR_SIZE)
		_fill_sector(holder, cell)
		_sectors[cell] = holder
	# Solo se da por alcanzado el centro cuando no quedan huecos: si el presupuesto corto el trabajo,
	# el proximo frame vuelve a entrar y sigue.
	if missing.size() <= moves:
		_streamed_center = center

## Cuanto cesped deja crecer la mascara pintada en una posicion local. 1.0 si no hay mascara.
## Semilla propia: con la misma que la flor, los ramos caerian siempre en el mismo borde del claro.
func _configure_clump_noise() -> void:
	_clump_noise.seed = random_seed + 5231
	_clump_noise.frequency = 1.0 / maxf(clump_patch_size, 0.01)

## Hornea el clump map a una textura: el canal ROJO es la misma densidad 0..1 que decide si una mata
## nace, muestreada sobre un cuadrado de `extent` metros centrado en el nodo.
##
## Existe para que el PISO pueda pintar tierra debajo de los claros. No alcanza con que el shader del
## piso se arme su propio ruido: seria otro ruido, los claros caerian en otro lado y se veria tierra
## bajo matas vivas y verde en las calvas. El unico que sabe donde estan los claros es el que los
## sembro, asi que el mapa sale de aca.
##
## `extent` es lo que cubre el SUELO, no `area`: con follow_player el campo es una ventana que viaja,
## y un mapa del tamano de esa ventana viajaria con ella dejando la tierra corrida. El mapa es fijo
## al mundo, como el ruido que lo genera.
func bake_clump_map(extent: float, resolution: int) -> ImageTexture:
	_configure_clump_noise()
	var size: int = clampi(resolution, 8, 2048)
	var image: Image = Image.create_empty(size, size, false, Image.FORMAT_RF)
	var span: float = maxf(extent, 1.0)
	var step: float = span / float(size)
	var origin: Vector3 = global_position if is_inside_tree() else position
	var corner: Vector2 = Vector2(origin.x, origin.z) - Vector2(span, span) * 0.5
	for y: int in range(size):
		# El centro del texel y no su esquina: con filter_linear el shader interpola entre centros, y
		# medir en la esquina corre el mapa medio texel contra las matas.
		var world_z: float = corner.y + (float(y) + 0.5) * step
		for x: int in range(size):
			var world_x: float = corner.x + (float(x) + 0.5) * step
			var clump: float = _clump_noise.get_noise_2d(world_x, world_z) * 0.5 + 0.5
			var density: float = 1.0
			if clump_softness > 0.0:
				density = smoothstep(clump_threshold - clump_softness, clump_threshold + clump_softness, clump)
			elif clump < clump_threshold:
				density = 0.0
			image.set_pixel(x, y, Color(density, 0.0, 0.0, 1.0))
	return ImageTexture.create_from_image(image)

func _mask_density(at: Vector3) -> float:
	if _mask_image == null:
		return 1.0
	var extent: float = density_mask_extent if density_mask_extent > 0.0 else area
	var half: float = extent * 0.5
	var u: float = (at.x + half) / maxf(extent, 0.01)
	var v: float = (at.z + half) / maxf(extent, 0.01)
	if u < 0.0 or u >= 1.0 or v < 0.0 or v >= 1.0:
		return 0.0
	var px: int = clampi(int(u * float(_mask_image.get_width())), 0, _mask_image.get_width() - 1)
	var py: int = clampi(int(v * float(_mask_image.get_height())), 0, _mask_image.get_height() - 1)
	return _mask_image.get_pixel(px, py).r

## Llena (o rellena) un sector. Todo sale de una semilla derivada de la CELDA, no de un stream
## global: la misma celda del mundo produce siempre las mismas matas, asi que un sector que se
## recicla y mas tarde vuelve trae exactamente el cesped que tenia y el campo no se rebaraja al
## caminar de ida y de vuelta.
##
## El nodo del sector y su MultiMesh se REUSAN en vez de destruirse y volver a crearse en cada
## reciclado: antes cada paso del jugador tiraba y volvia a pedir un recurso y una VisualInstance3D
## al servidor de render.
##
## Dos intentos de acelerar esto que se PROBARON y se descartaron, para que nadie los vuelva a
## intentar: (1) armar a mano el buffer plano de floats del MultiMesh y subirlo de una sola vez salio
## peor (155 ms contra 102 en el campo entero), porque 16 escrituras sueltas en un PackedFloat32Array
## desde GDScript cuestan mas que las dos llamadas al servidor que ahorran; (2) reservar el cupo
## entero, escribir las matas que nacen y despues achicar instance_count no sirve: achicarlo BORRA el
## buffer y el campo queda invisible. Por eso las matas se juntan primero en un Array y recien
## despues se sabe cuantas son y se escriben.
## Arma (o tira) las dos consultas del carve por colision. Se rehacen enteras en cada rebuild porque
## los knobs que las definen -- radio, alturas, mascara -- son justamente los que disparan el rebuild.
##
## El espacio fisico se puede consultar desde aca, fuera de `_physics_process`, porque el proyecto
## corre la fisica en el hilo principal (`physics/3d/run_on_separate_thread` sin tocar, o sea false).
## Si algun dia eso se prende, este carve tiene que mudarse a un frame de fisica o Godot lo rechaza.
func _setup_collision_probe() -> void:
	if not avoid_collisions or not is_inside_tree():
		_probe_query = null
		_sector_query = null
		return
	var span: float = maxf(collision_probe_height - collision_probe_floor, 0.01)

	_probe_cylinder = CylinderShape3D.new()
	_probe_cylinder.radius = maxf(collision_clearance, 0.01)
	_probe_cylinder.height = span
	_probe_query = PhysicsShapeQueryParameters3D.new()
	_probe_query.shape = _probe_cylinder
	_probe_query.collision_mask = collision_mask
	# Las Area3D no son solidas: un trigger de guion no tiene por que pelar el pasto.
	_probe_query.collide_with_areas = false

	# El prefiltro cubre el sector entero MAS el aire que pide una mata del borde, para que una pared
	# justo del otro lado del limite igual cuente: si no, las matas del borde del sector la ignoran.
	var margin: float = maxf(collision_clearance, 0.01)
	_sector_box = BoxShape3D.new()
	_sector_box.size = Vector3(SECTOR_SIZE + margin * 2.0, span, SECTOR_SIZE + margin * 2.0)
	_sector_query = PhysicsShapeQueryParameters3D.new()
	_sector_query.shape = _sector_box
	_sector_query.collision_mask = collision_mask
	_sector_query.collide_with_areas = false

## Altura del centro de las dos consultas, en metros sobre el nodo.
func _probe_center_height() -> float:
	return (collision_probe_floor + maxf(collision_probe_height, collision_probe_floor + 0.01)) * 0.5

## Si hay algo solido en algun lado del sector. Devuelve false tambien cuando el carve esta apagado,
## que es lo que hace que un campo sin colisiones no pague absolutamente nada.
func _sector_has_solid(holder_origin: Vector3) -> bool:
	if _sector_query == null:
		return false
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return false
	var center: Vector3 = holder_origin + Vector3.UP * _probe_center_height()
	_sector_query.transform = Transform3D(Basis.IDENTITY, global_transform * center)
	return not space.intersect_shape(_sector_query, 1).is_empty()

## Si una mata plantada aca quedaria dentro de (o pegada a) algo solido.
##
## El cilindro va PARADO y cubre de `collision_probe_floor` a `collision_probe_height` de una sola
## vez, en vez de ser una esfera a la altura de la brizna. Esa diferencia importa: un muro generado
## por AreaShape3D es una malla de triangulos, y una malla no tiene "adentro" -- una esfera metida en
## el medio de un muro de un metro de espesor no toca ninguna cara y no detectaria nada. El cilindro
## alto cruza el TECHO del muro, que es una cara como cualquier otra, asi que tambien atrapa lo que
## queda debajo de un volumen cerrado.
##
## La base arranca en `collision_probe_floor` y no en 0 por el motivo opuesto: el piso tambien es un
## cuerpo solido, y un cilindro que lo toque haria que el campo se borre entero a si mismo.
func _is_blocked(space: PhysicsDirectSpaceState3D, local_at: Vector3) -> bool:
	var center: Vector3 = local_at + Vector3.UP * _probe_center_height()
	_probe_query.transform = Transform3D(Basis.IDENTITY, global_transform * center)
	return not space.intersect_shape(_probe_query, 1).is_empty()

func _fill_sector(holder: Node3D, cell: Vector2i) -> void:
	_rng.seed = hash(Vector3i(cell.x, cell.y, random_seed))
	var medium_bounds: Vector3 = Vector3(CARD_SIZE.x, CARD_SIZE.y, CARD_SIZE.x) if billboard_cards else MESHES[1].get_aabb().size
	var width_scale: float = maxf(blade_size.x, 0.01) / maxf(medium_bounds.x, medium_bounds.z)
	var mesh_scale: Vector3 = Vector3(width_scale, maxf(blade_size.y, 0.01) / medium_bounds.y, width_scale)
	var half: float = SECTOR_SIZE * 0.5
	var origin: Vector3 = holder.position
	var budget: int = _tufts_per_sector()
	# Un sector entero fuera del piso no sortea nada: queda vacio pero sigue en la grilla, para
	# reciclarse cuando el jugador vuelva.
	var bounded: bool = ground_bounds.has_area()
	if bounded and not ground_bounds.intersects(Rect2(origin.x - half, origin.z - half, SECTOR_SIZE, SECTOR_SIZE)):
		budget = 0
	var reach: float = blade_size.length() * (1.0 + size_variation) * 1.5 + MAX_DISPLACEMENT
	var bounds: AABB = AABB(Vector3(-half - reach, -reach, -half - reach), Vector3(SECTOR_SIZE + reach * 2.0, reach * 2.0, SECTOR_SIZE + reach * 2.0))
	var cards: Array[Transform3D] = []
	var rows: PackedFloat32Array = PackedFloat32Array()
	# Se pregunta UNA vez y no una por mata: llamar a _mask_density() 80.000 veces para que devuelva
	# 1.0 costaba 40 ms de los 145 del campo entero, medido, solo por el ida y vuelta de la llamada.
	var has_mask: bool = _mask_image != null
	var buckets: Dictionary[int, Array] = {}
	# Mismo criterio que la mascara: se pregunta UNA vez si en este sector hay algo solido, y recien
	# entonces se paga una consulta por mata. En un campo abierto eso es una consulta por sector en
	# lugar de quinientas, y los sectores con una pared adentro son un punado.
	var carve_space: PhysicsDirectSpaceState3D = null
	if _probe_query != null and _sector_has_solid(origin):
		carve_space = get_world_3d().direct_space_state
	for index: int in range(budget):
		var offset: Vector3 = Vector3(_rng.randf_range(-half, half), 0.0, _rng.randf_range(-half, half))
		# Los ruidos y la mascara se consultan en la posicion dentro del NODO, no en la del sector: asi
		# los manchones quedan clavados al mundo y no viajan con el sector cuando se recicla.
		var position: Vector3 = origin + offset
		# Clump map: se decide ACA, antes de elegir variante, para no armar nada por una mata que igual
		# no va a nacer. get_noise_2d devuelve -1..1, de ahi el remapeo a 0..1.
		var clump: float = _clump_noise.get_noise_2d(position.x, position.z) * 0.5 + 0.5
		var density: float = 1.0
		if clump_softness > 0.0:
			density = smoothstep(clump_threshold - clump_softness, clump_threshold + clump_softness, clump)
		elif clump < clump_threshold:
			density = 0.0
		# La altura se toma de la densidad del CLUMP y no de la final: si la mascara pintada tapa un
		# area, lo que queda afuera tiene que ser campo normal, no un campo de matas enanas.
		var clump_t: float = density
		if has_mask:
			density *= _mask_density(position)
		# El dado se tira SIEMPRE, incluso con densidad 1, para que la tirada numero N sea la misma
		# tenga o no mascara: si no, poner una mascara rebarajaria todo el campo y no solo lo tapado.
		if _rng.randf() > density:
			continue
		# Despues del dado y no antes: una mata que el clump map ya descarto no merece una consulta al
		# espacio fisico. Y sin consumir azar, para que prender el carve no rebaraje el campo entero
		# sino que solo saque las matas tapadas.
		if carve_space != null and _is_blocked(carve_space, position):
			continue
		# Mismo criterio que el carve: sin consumir azar, el borde del piso no rebaraja el campo.
		if bounded and not ground_bounds.has_point(Vector2(position.x, position.z)):
			continue
		var choice: float = _rng.randf()
		var variant: int = 0 if choice < 0.40 else (1 if choice < 0.90 else 2)
		# La flor se decide por RUIDO y no por dado suelto: asi flower_patch_size controla si salen
		# desperdigadas o en manchones, y flower_threshold cuantas. Con un dado por mata solo se podria
		# elegir la cantidad, nunca la agrupacion. Sin cartas no hay flor: no existe malla 3D.
		if billboard_cards:
			var flower_n: float = _flower_noise.get_noise_2d(position.x, position.z) * 0.5 + 0.5
			if flower_n > flower_threshold:
				variant = FLOWER_VARIANT
		var factor: float = maxf(0.1, 1.0 + _rng.randf_range(-size_variation, size_variation))
		# Se aplica DESPUES del dado y sin consumir azar, igual que el carve: subir clump_height_gain
		# cambia el tamano de las matas pero no cuales nacieron.
		if clump_height_gain > 0.0:
			factor *= lerpf(1.0 - clump_height_gain, 1.0, clump_t)
		var orientation: Basis = Basis(Vector3.UP, _rng.randf_range(0, TAU)).scaled(mesh_scale * factor)
		if not billboard_cards:
			if not buckets.has(variant):
				buckets[variant] = []
			buckets[variant].append(Transform3D(orientation, offset))
			continue
		cards.append(Transform3D(orientation, offset))
		rows.append(float(VARIANT_ROW[variant]))
	if billboard_cards:
		var instances: MultiMesh = _sector_slot(holder, 0).multimesh
		instances.instance_count = cards.size()
		for index: int in range(cards.size()):
			instances.set_instance_transform(index, cards[index])
			# La fila del atlas se manda dividida por 255 y el shader la recupera con round(). Es a
			# proposito: asi sobrevive igual si el buffer de custom data se guarda como float o como 8
			# bits por canal. Mandar el offset v ya calculado (0.75 para la flor) se redondearia a 0.749
			# en el caso de 8 bits y el atlas sangraria la fila vecina.
			instances.set_instance_custom_data(index, Color(rows[index] / 255.0, 0.0, 0.0, 0.0))
		instances.custom_aabb = bounds
		return
	# Camino viejo, con las mallas 3D: cada variante ES geometria distinta y necesita su propio
	# MultiMesh, asi que no hay un solo buffer que subir de una.
	for slot: int in range(MESHES.size()):
		var sector: MultiMeshInstance3D = _sector_slot(holder, slot)
		var instances: MultiMesh = sector.multimesh
		var transforms: Array = buckets.get(slot, [])
		instances.instance_count = transforms.size()
		for index: int in range(transforms.size()):
			instances.set_instance_transform(index, transforms[index])
		instances.custom_aabb = bounds

## Devuelve (creandolo la primera vez) el MultiMeshInstance3D numero `slot` de un sector. Reusar el
## nodo y su MultiMesh es lo que hace barato reciclar: destruirlos y volver a crearlos tiraba y
## pedia un recurso y una VisualInstance3D al servidor de render en cada paso del jugador.
func _sector_slot(holder: Node3D, slot: int) -> MultiMeshInstance3D:
	if holder.get_child_count() > slot:
		return holder.get_child(slot) as MultiMeshInstance3D
	var instances: MultiMesh = MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	# use_custom_data va ANTES de instance_count: tocar el formato despues resetea el buffer.
	instances.use_custom_data = billboard_cards
	instances.mesh = _card_mesh if billboard_cards else MESHES[slot]
	var sector: MultiMeshInstance3D = MultiMeshInstance3D.new()
	sector.name = "Variante_%d" % slot
	sector.multimesh = instances
	sector.material_override = blade_material
	sector.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if blades_cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if view_distance > 0.0:
		sector.visibility_range_end = view_distance
		sector.visibility_range_end_margin = view_fade
		sector.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF if view_fade > 0.0 else GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	holder.add_child(sector)
	return sector

## Carta unica para las cuatro variantes. La UV recorre una celda NORMALIZADA (0..1) y el shader la
## corre a la fila que le toca leyendo INSTANCE_CUSTOM, asi las cuatro comparten malla y el sector
## entero cae en un solo draw call. v=1 en la raiz y v=0 en la punta, igual que la geometria
## importada, de modo que el shader saca la altura de la brizna del mismo UV y ya no hace falta UV2.
func _build_card() -> ArrayMesh:
	var half_width: float = CARD_SIZE.x * 0.5
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-half_width, 0.0, 0.0), Vector3(half_width, 0.0, 0.0),
		Vector3(half_width, CARD_SIZE.y, 0.0), Vector3(-half_width, CARD_SIZE.y, 0.0),
	])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([
		Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0),
	])
	# El shader pisa NORMAL con (0,1,0), pero Godot exige el array para armar la superficie.
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var card: ArrayMesh = ArrayMesh.new()
	card.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return card

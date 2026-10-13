@tool
class_name PlantasSembrador extends Node3D
## Siembra plantas (arboles, arbustos) por sectores, con un MultiMesh por capa.
##
## Es @tool para poder juzgar densidad y distribucion sin entrar al juego, igual que el sembrador de
## cesped. En el editor la grilla se arma una vez y se queda quieta: no hay jugador que seguir.
##
## POR QUE UNA MALLA POR CAPA, y no la malla entera del .obj: un MultiMeshInstance3D dibuja UNA
## superficie y su `material_override` pisa todas por igual, asi que con la malla completa no se le
## puede dar un material a la corteza y otro a las hojas. La salida es partir el .obj en un archivo
## por grupo de material (ver `assets/models/arboles/Arbol-*.obj`) y sembrar UN MultiMesh por capa,
## todos compartiendo el mismo juego de transforms. Con eso un sector entero de 500 arboles son 2
## draw calls en vez de 2 por arbol.
##
## El otro motivo para partirla es que cada capa importa con sus propios ajustes: la corteza es el
## 85% de los triangulos y no depende del alfa, asi que lleva LOD; las hojas son cartas recortadas
## por alfa y decimarlas borra cartas ENTERAS de golpe, asi que van con `generate_lods=false`. Ese
## es el arreglo de fondo del popping de follaje, del que `lod_bias` solo era paliativo.

## Una malla de UNA superficie por capa. El indice del array empareja con `materials`.
@export var meshes: Array[Mesh] = []:
	set(value):
		meshes = value
		_queue_rebuild()
## Un material por capa, EN ORDEN, emparejado con `meshes`. Va como `material_override` del
## MultiMeshInstance3D de esa capa. Una entrada nula deja la capa con el material de su malla.
@export var materials: Array[ShaderMaterial] = []:
	set(value):
		materials = value
		_queue_rebuild()
## Cuantas plantas hay en el campo entero. Se reparte entre los sectores que existen de verdad, asi
## que sigue significando lo mismo aunque el redondeo de la grilla agrande el campo.
@export_range(0, 2000, 1) var count: int = 100:
	set(value):
		count = value
		_queue_rebuild()
## Lado del campo sembrado, en metros. Con follow_player es el campo que VIAJA con el jugador.
@export_range(8.0, 800.0, 1.0) var area: float = 120.0:
	set(value):
		area = value
		_queue_rebuild()
## Lado de la celda de sembrado, en metros. Es la granularidad del frustum culling: cada sector es
## un MultiMesh que se dibuja entero o no se dibuja. Chico cullea fino pero multiplica los draw
## calls; grande son pocos draw calls pero se dibujan plantas de mas en los bordes. A diferencia
## del cesped NO tiene que coincidir con ninguna otra grilla: las plantas son fijas y no se
## desvanecen con las matas, asi que no hay desfasaje que se note.
@export_range(8.0, 128.0, 8.0) var sector_size: float = 64.0:
	set(value):
		sector_size = value
		_queue_rebuild()
@export var random_seed: int = 20260915:
	set(value):
		random_seed = value
		_queue_rebuild()
## Distancia a la que un SECTOR deja de dibujarse, en metros. 0 = sin limite. Con MultiMesh el corte
## es por sector, no por planta, asi que conviene tenerlo bastante mas lejos que `sector_size`.
@export_range(0.0, 600.0, 5.0) var view_distance: float = 0.0:
	set(value):
		view_distance = value
		_queue_rebuild()
## Metros antes del corte en los que el sector se desvanece, para que no aparezca de golpe.
@export_range(0.0, 120.0, 1.0) var view_fade: float = 30.0:
	set(value):
		view_fade = value
		_queue_rebuild()
## Escala minima y maxima por planta. Rompe la repeticion sin necesitar mallas distintas. Es UNIFORME
## a proposito: el billboard de las hojas reconstruye la carta en espacio local y una escala no
## uniforme se la deformaria.
@export var scale_range: Vector2 = Vector2(0.8, 1.25):
	set(value):
		scale_range = value
		_queue_rebuild()
@export var cast_shadows: bool = true:
	set(value):
		cast_shadows = value
		_queue_rebuild()
## Que tan rapido la corteza baja de nivel de detalle. 1.0 es el default de Godot; MAS ALTO conserva
## la malla detallada hasta mas lejos. Solo afecta a las capas que importaron con LOD: las hojas van
## con `generate_lods=false`, asi que a ellas este valor no las toca.
@export_range(0.25, 8.0, 0.25) var lod_bias: float = 1.0:
	set(value):
		lod_bias = value
		_queue_rebuild()
## Distancia minima al origen del campo, en metros, donde NO se siembra. Sirve para no tapar al
## jugador ni dejarle un arbol encima al spawnear. 0 = se siembra hasta el centro.
@export_range(0.0, 40.0, 0.5) var clear_radius: float = 0.0:
	set(value):
		clear_radius = value
		_queue_rebuild()
## El campo viaja con el jugador en vez de ser un cuadrado fijo, igual que el cesped.
@export var follow_player: bool = true:
	set(value):
		follow_player = value
		_queue_rebuild()
## Tope de sectores que se rellenan por frame. Solo se usa con follow_player.
@export_range(1, 16, 1) var sectors_per_frame: int = 2
## Las plantas tapan la vista de la camara: cada una lleva una caja del tamaño de su malla en
## `World.LAYER_OCCLUDER`, que es lo que mira el rayo de CameraOcclusionFade para abrir el agujero
## tramado. Esa capa NO es solida —el mask del jugador no la incluye—, asi que se camina a traves
## igual que antes. Sin cuerpo, el rayo no chocaba con nada y el arbol nunca se recortaba aunque su
## shader (anime_plant) ya supiera hacerlo. Solo en juego: en el editor no hay camara que seguir.
@export var occludes_camera: bool = true

## Cuanto se sale la planta de su AABB en reposo por el viento y el billboard, en metros. El AABB
## del sector se calcula a mano y no desde el buffer: el MultiMesh no sabe que el vertex shader
## empuja los vertices, asi que sin este margen un sector se cullea cuando su caja teorica sale de
## cuadro aunque sus hojas todavia se vean.
const WIND_REACH: float = 1.5

var _sectors: Dictionary[Vector2i, Node3D] = {}
var _streamed_center: Vector2i = Vector2i.ZERO
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _player: Node3D = null
var _rebuild_pending: bool = false

func _ready() -> void:
	_queue_rebuild()

func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if not follow_player:
		set_process(false)
		return
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			set_process(false)
			get_tree().node_added.connect(_on_node_added)
			return
	_stream_sectors()

func _on_node_added(node: Node) -> void:
	if node.is_in_group("player"):
		get_tree().node_added.disconnect(_on_node_added)
		set_process(true)

func _queue_rebuild() -> void:
	if not is_node_ready() or _rebuild_pending:
		return
	_rebuild_pending = true
	_rebuild.call_deferred()

func _center_cell() -> Vector2i:
	if not follow_player or not is_instance_valid(_player):
		return Vector2i.ZERO
	var local: Vector3 = to_local(_player.global_position)
	return Vector2i(roundi(local.x / sector_size), roundi(local.z / sector_size))

func _sector_radius() -> int:
	return maxi(0, ceili((area / sector_size - 1.0) * 0.5))

func _wanted_cells(center: Vector2i) -> Array[Vector2i]:
	var radius: int = _sector_radius()
	var cells: Array[Vector2i] = []
	for x: int in range(center.x - radius, center.x + radius + 1):
		for y: int in range(center.y - radius, center.y + radius + 1):
			cells.append(Vector2i(x, y))
	return cells

## Cuantas plantas le tocan a UN sector. Cuando el reparto da menos de una planta por sector,
## redondear daria cero y el campo saldria vacio: la parte fraccionaria se sortea. Con 0.44, el 44%
## de los sectores recibe una planta y el resto ninguna, y el total vuelve a dar ~`count`.
func _plants_per_sector() -> int:
	var side: float = float(_sector_radius() * 2 + 1)
	var expected: float = float(count) / (side * side)
	var whole: int = floori(expected)
	if _rng.randf() < expected - float(whole):
		whole += 1
	return whole

## La caja que ocupa un sector lleno, en coordenadas del sector. Se arma del alto real de las mallas
## por la escala maxima, mas el margen de viento; ver WIND_REACH.
func _sector_bounds() -> AABB:
	var top: float = 0.0
	var bottom: float = 0.0
	for mesh: Mesh in meshes:
		if mesh == null:
			continue
		var box: AABB = mesh.get_aabb()
		top = maxf(top, box.position.y + box.size.y)
		bottom = minf(bottom, box.position.y)
	var tallest: float = maxf(scale_range.x, scale_range.y)
	var half: float = sector_size * 0.5 + WIND_REACH
	return AABB(
		Vector3(-half, bottom * tallest - WIND_REACH, -half),
		Vector3(half * 2.0, (top - bottom) * tallest + WIND_REACH * 2.0, half * 2.0)
	)

func _rebuild() -> void:
	_rebuild_pending = false
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_sectors.clear()
	var center: Vector2i = _center_cell()
	for cell: Vector2i in _wanted_cells(center):
		var holder: Node3D = Node3D.new()
		holder.name = "Sector_%d_%d" % [cell.x, cell.y]
		holder.position = Vector3(cell.x * sector_size, 0.0, cell.y * sector_size)
		add_child(holder)
		_fill_sector(holder, cell)
		# Un sector vacio solo hace falta si hay streaming, porque el reciclado mueve holders de atras
		# hacia adelante y necesita uno por celda. Con el campo FIJO no se mueve nada, asi que tirarlo
		# deja en la escena solo los sectores que tienen planta.
		if not follow_player and _is_empty(holder):
			remove_child(holder)
			holder.queue_free()
			continue
		_sectors[cell] = holder
	_streamed_center = center

## Igual que el cesped: los sectores que quedan atras del jugador se mudan a los huecos de adelante
## en vez de crearse y destruirse, asi el costo depende de `area` y no del tamano del mundo.
func _stream_sectors() -> void:
	if _sectors.is_empty():
		return
	var center: Vector2i = _center_cell()
	if center == _streamed_center:
		return
	var wanted: Array[Vector2i] = _wanted_cells(center)
	var wanted_set: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in wanted:
		wanted_set[cell] = true
	var spare: Array[Vector2i] = []
	for cell: Vector2i in _sectors:
		if not wanted_set.has(cell):
			spare.append(cell)
	var missing: Array[Vector2i] = []
	for cell: Vector2i in wanted:
		if not _sectors.has(cell):
			missing.append(cell)
	# Los huecos se tapan de adentro hacia afuera y se sacrifican los sectores mas lejanos primero:
	# si no se alcanza a mover todo en un frame, lo que se ve cerca del jugador queda completo.
	missing.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - center).length_squared() < (b - center).length_squared())
	spare.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - center).length_squared() > (b - center).length_squared())
	var moves: int = mini(maxi(1, sectors_per_frame), mini(spare.size(), missing.size()))
	for index: int in moves:
		var holder: Node3D = _sectors[spare[index]]
		_sectors.erase(spare[index])
		var cell: Vector2i = missing[index]
		holder.name = "Sector_%d_%d" % [cell.x, cell.y]
		holder.position = Vector3(cell.x * sector_size, 0.0, cell.y * sector_size)
		_fill_sector(holder, cell)
		_sectors[cell] = holder
	if missing.size() <= moves:
		_streamed_center = center

func _is_empty(holder: Node3D) -> bool:
	for child: Node in holder.get_children():
		var layer: MultiMeshInstance3D = child as MultiMeshInstance3D
		if layer != null and layer.multimesh != null and layer.multimesh.instance_count > 0:
			return false
	return true

## Llena (o rellena) un sector. Todo sale de una semilla derivada de la CELDA del mundo, no de un
## stream global: la misma celda produce siempre las mismas plantas, en el mismo lugar y con la misma
## escala, asi que un sector que se recicla al volver sobre los pasos se ve igual que antes.
##
## Los nodos y sus MultiMesh se REUSAN entre reciclados: solo se reescribe el buffer de transforms.
func _fill_sector(holder: Node3D, cell: Vector2i) -> void:
	_rng.seed = hash(Vector3i(cell.x, cell.y, random_seed))
	var half: float = sector_size * 0.5
	var total: int = _plants_per_sector()

	# Las transforms se calculan UNA vez y se comparten entre todas las capas: la corteza y las hojas
	# de un mismo arbol tienen que caer exactamente en el mismo lugar o se despegan.
	var placements: Array[Transform3D] = []
	if not meshes.is_empty() and count > 0:
		for index: int in total:
			var offset: Vector3 = Vector3(_rng.randf_range(-half, half), 0.0, _rng.randf_range(-half, half))
			var yaw: float = _rng.randf_range(0.0, TAU)
			var size: float = _rng.randf_range(scale_range.x, scale_range.y)
			# El claro se mide contra el origen del CAMPO, no del sector, asi que hay que volver a
			# coordenadas del sembrador sumando la posicion del sector.
			if clear_radius > 0.0:
				var from_center: Vector3 = holder.position + offset
				if Vector2(from_center.x, from_center.z).length() < clear_radius:
					continue
			var placement_basis: Basis = Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size)
			placements.append(Transform3D(placement_basis, offset))

	var bounds: AABB = _sector_bounds()
	for layer: int in meshes.size():
		if meshes[layer] == null:
			continue
		var node: MultiMeshInstance3D = _layer_node(holder, layer)
		var instances: MultiMesh = node.multimesh
		instances.mesh = meshes[layer]
		instances.instance_count = placements.size()
		for index: int in placements.size():
			instances.set_instance_transform(index, placements[index])
		node.material_override = materials[layer] if layer < materials.size() else null
		node.custom_aabb = bounds
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.lod_bias = lod_bias
		node.visibility_range_end = view_distance
		node.visibility_range_end_margin = view_fade if view_distance > 0.0 else 0.0
		node.visibility_range_fade_mode = (
			GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			if view_distance > 0.0 and view_fade > 0.0
			else GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		)

	# Si bajo la cantidad de capas, las que sobran se tiran para que no queden dibujando lo viejo.
	for child: Node in holder.get_children():
		if child.get_meta("layer", -1) >= meshes.size():
			holder.remove_child(child)
			child.queue_free()

	if occludes_camera and not Engine.is_editor_hint():
		_fill_occluders(holder, placements)

## Una caja por planta en el cuerpo oclusor del sector, con las MISMAS transforms que el MultiMesh.
## El cuerpo se reusa entre reciclados igual que las capas; las cajas se rehacen porque la cantidad
## de plantas cambia de celda a celda.
func _fill_occluders(holder: Node3D, placements: Array[Transform3D]) -> void:
	var body: StaticBody3D = holder.get_node_or_null(^"Oclusor") as StaticBody3D
	if body == null:
		body = StaticBody3D.new()
		body.name = "Oclusor"
		body.collision_layer = World.LAYER_OCCLUDER
		body.collision_mask = 0
		holder.add_child(body)
	for child: Node in body.get_children():
		body.remove_child(child)
		child.queue_free()
	var bounds: AABB = _plant_bounds()
	if bounds.size.is_zero_approx():
		return
	for placement: Transform3D in placements:
		# La escala va en el TAMAÑO de la caja y no en la transform: una forma escalada en Jolt es un
		# caso especial que no hace falta pagar.
		var size: float = placement.basis.get_scale().x
		var turn: Basis = placement.basis.orthonormalized()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = bounds.size * size
		var shape: CollisionShape3D = CollisionShape3D.new()
		shape.shape = box
		shape.transform = Transform3D(turn, placement.origin + turn * (bounds.get_center() * size))
		body.add_child(shape)

## La caja de una planta en reposo: la union de las mallas de todas sus capas (corteza + hojas).
func _plant_bounds() -> AABB:
	var bounds: AABB = AABB()
	var first: bool = true
	for mesh: Mesh in meshes:
		if mesh == null:
			continue
		bounds = mesh.get_aabb() if first else bounds.merge(mesh.get_aabb())
		first = false
	return bounds

## Devuelve (creando si hace falta) el nodo de una capa dentro del sector. Cada sector tiene su
## PROPIO MultiMesh: compartir el recurso entre nodos haria que tocar `instance_count` en uno le
## destruya el buffer a todos los demas.
func _layer_node(holder: Node3D, layer: int) -> MultiMeshInstance3D:
	for child: Node in holder.get_children():
		if child.get_meta("layer", -1) == layer:
			return child as MultiMeshInstance3D
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = "Capa%d" % layer
	node.set_meta("layer", layer)
	var instances: MultiMesh = MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh = instances
	holder.add_child(node)
	return node

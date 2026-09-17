@tool
## Siembra islas de AreaShape3D por toda la escena a partir de una semilla.
##
## La verdad acá es la SEMILLA, no los nodos: las islas se generan como hijos
## internos y no se guardan en el .tscn, igual que la malla de AreaShape3D. Con
## la misma semilla salen siempre las mismas islas, así que el .tscn no crece y
## el diff de git no se llena de mallas. Si querés una isla a mano, hacé un
## AreaShape3D suelto al lado; este nodo no es para editar islas una por una.
class_name AreaScatter3D
extends Node3D

## De dónde salen los materiales y los ajustes del césped. Lo único que NO se
## copia del template es lo que cambia por isla: los puntos, la altura y la
## semilla del césped. Los materiales se comparten por referencia a propósito
## (nada de duplicate(true)): un ShaderMaterial por isla son 24 materiales
## distintos y se va al carajo el batcheo.
@export var template: AreaData:
	set(value):
		template = value
		_queue_rebuild()

@export_range(0, 200) var count: int = 24:
	set(value):
		count = value
		_queue_rebuild()

## La caja del plano XZ donde caen las islas, centrada en este nodo.
@export var extent: Vector2 = Vector2(460.0, 460.0):
	set(value):
		extent = value
		_queue_rebuild()

## Radio despejado en el centro. El jugador arranca ahí y una isla de 50 m
## encima del spawn no es un escenario, es una pared.
@export var exclude_radius: float = 28.0:
	set(value):
		exclude_radius = value
		_queue_rebuild()

## Alto de cada bloque, en metros. Es lo que sube desde su base, no la altura
## sobre el suelo del mundo.
@export var height_range: Vector2 = Vector2(8.0, 50.0):
	set(value):
		height_range = value
		_queue_rebuild()

## Cuánto se levanta la base del suelo. En 0 las islas son mesetas que salen
## del campo; subilo para que floten.
@export var base_range: Vector2 = Vector2(0.0, 0.0):
	set(value):
		base_range = value
		_queue_rebuild()

@export var radius_range: Vector2 = Vector2(7.0, 22.0):
	set(value):
		radius_range = value
		_queue_rebuild()

## Puntos de control por isla. Menos de 3 no cierra nada.
@export var point_count_range: Vector2i = Vector2i(5, 9):
	set(value):
		point_count_range = value
		_queue_rebuild()

## Cuánto se deforma el radio punto a punto. En 0 son polígonos regulares.
@export_range(0.0, 0.9, 0.01) var radius_jitter: float = 0.35:
	set(value):
		radius_jitter = value
		_queue_rebuild()

## Aire mínimo entre los bordes de dos islas.
@export var separation: float = 6.0:
	set(value):
		separation = value
		_queue_rebuild()

@export var scatter_seed: int = 20260916:
	set(value):
		scatter_seed = value
		_queue_rebuild()

@export var generate_collision: bool = true:
	set(value):
		generate_collision = value
		_queue_rebuild()


var _pending: bool = false


func _ready() -> void:
	_queue_rebuild()


## Cada export toca varias islas y regenerar 24 mallas con césped por cada
## tecla del inspector cuelga el editor. Se junta todo en un solo rebuild al
## final del frame.
func _queue_rebuild() -> void:
	if _pending or not is_inside_tree():
		return
	_pending = true
	_rebuild.call_deferred()


func _rebuild() -> void:
	_pending = false
	if not is_inside_tree():
		return
	_clear()
	if count <= 0:
		return
	if template == null:
		push_warning("AreaScatter3D: falta el template. Asignale un AreaData (por ejemplo res://world/stylized_3/meseta.tres) o no hay de dónde sacar los materiales ni el césped.")
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = scatter_seed

	for isla in _plantar(rng):
		var data := _crear_data(isla, rng)
		var nodo := AreaShape3D.new()
		nodo.generate_collision = generate_collision
		nodo.position = Vector3(isla.centro.x, isla.base, isla.centro.y)
		nodo.data = data
		add_child(nodo, false, Node.INTERNAL_MODE_FRONT)


## Un lugar donde va a ir una isla, antes de tener forma.
class Isla:
	var centro: Vector2
	var radio: float
	var alto: float
	var base: float

	## Lo que ocupa de verdad. El contorno deforma el radio hacia AFUERA tanto
	## como hacia adentro, así que separar por `radio` deja islas pisándose:
	## medido, 1 par de 24 con jitter 0.35.
	func huella(jitter: float) -> float:
		return radio * (1.0 + jitter)


## Muestreo por rechazo con distancia mínima. El presupuesto de INTENTOS está
## acotado aparte del de islas: con una caja chica y un radio grande no entran
## y sin tope esto gira para siempre. Si no entran todas, se dice.
func _plantar(rng: RandomNumberGenerator) -> Array[Isla]:
	var islas: Array[Isla] = []
	var mitad := extent * 0.5
	var intentos: int = 0
	var tope: int = count * 40 + 200
	while islas.size() < count and intentos < tope:
		intentos += 1
		var isla := Isla.new()
		isla.centro = Vector2(
			rng.randf_range(-mitad.x, mitad.x),
			rng.randf_range(-mitad.y, mitad.y))
		isla.radio = rng.randf_range(
			minf(radius_range.x, radius_range.y),
			maxf(radius_range.x, radius_range.y))
		if isla.centro.length() < exclude_radius + isla.huella(radius_jitter):
			continue
		var choca := false
		for otra in islas:
			var minima: float = isla.huella(radius_jitter) + otra.huella(radius_jitter) + separation
			if isla.centro.distance_to(otra.centro) < minima:
				choca = true
				break
		if choca:
			continue
		isla.alto = rng.randf_range(
			minf(height_range.x, height_range.y),
			maxf(height_range.x, height_range.y))
		isla.base = rng.randf_range(
			minf(base_range.x, base_range.y),
			maxf(base_range.x, base_range.y))
		islas.append(isla)

	if islas.size() < count:
		push_warning("AreaScatter3D: entraron %d de %d islas. Agrandá extent, bajá radius_range o bajá separation." % [islas.size(), count])
	return islas


## El polígono de una isla: los ángulos avanzan siempre hacia adelante, así que
## nunca se cruza solo. Un polígono que se cruza rompe el triangulado de la tapa
## y el césped sale por fuera del borde.
func _contorno(isla: Isla, rng: RandomNumberGenerator) -> PackedVector2Array:
	var n: int = rng.randi_range(
		maxi(mini(point_count_range.x, point_count_range.y), 3),
		maxi(point_count_range.x, point_count_range.y))
	var paso := TAU / float(n)
	var giro := rng.randf_range(0.0, TAU)
	var puntos := PackedVector2Array()
	for i in n:
		var ang: float = giro + paso * i + rng.randf_range(-0.35, 0.35) * paso
		var r: float = isla.radio * (1.0 + rng.randf_range(-1.0, 1.0) * radius_jitter)
		puntos.append(Vector2(cos(ang), sin(ang)) * r)
	return puntos


## Se copia campo por campo en vez de duplicate(): duplicate(true) clona los
## materiales (un material por isla, adiós batcheo) y duplicate(false) comparte
## el array de walls, que después _sync_walls() recorta para todas a la vez.
func _crear_data(isla: Isla, rng: RandomNumberGenerator) -> AreaData:
	var d := AreaData.new()
	d.closed = true
	d.solid = true
	d.smoothness = template.smoothness
	d.resolution = template.resolution
	d.smoothing_angle = template.smoothing_angle
	d.wall_thickness = template.wall_thickness
	d.floor_material = template.floor_material
	d.wall_material = template.wall_material
	d.ceiling_material = template.ceiling_material
	d.grass_cap = template.grass_cap
	d.grass_color = template.grass_color
	d.grass_drip = template.grass_drip
	d.rock_top_color = template.rock_top_color
	d.rock_bottom_color = template.rock_bottom_color
	d.grass_material = template.grass_material
	d.grass_density = template.grass_density
	d.grass_max_blades = template.grass_max_blades
	d.grass_blade_size = template.grass_blade_size
	d.grass_size_variation = template.grass_size_variation
	d.grass_cast_shadows = template.grass_cast_shadows
	d.grass_seed = rng.randi()
	d.height = isla.alto
	# Los puntos van al final: su setter es el que sincroniza walls.
	d.points = _contorno(isla, rng)
	return d


## Barre por árbol y no por referencia: si se recarga el @tool script las
## referencias se pierden pero los hijos siguen ahí, y las islas se apilarían.
func _clear() -> void:
	var internos: int = get_child_count(true) - get_child_count(false)
	var kids := get_children(true)
	for i in internos:
		if is_instance_valid(kids[i]):
			kids[i].free()

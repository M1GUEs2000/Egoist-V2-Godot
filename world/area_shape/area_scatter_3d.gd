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

## Grosor de la losa, en metros. Ya NO decide a qué altura queda la isla: eso
## lo resuelve la escalera a partir de `jump_height`. Acá solo se elige qué tan
## gruesa es la tajada, y la base sale de restarle el grosor al techo.
@export var thickness_range: Vector2 = Vector2(2.0, 6.0):
	set(value):
		thickness_range = value
		_queue_rebuild()

## Lo más alto que salta el jugador, en metros. Es la restricción que manda:
## ninguna isla queda a más de esto por encima de algo desde donde se pueda
## saltar, así que SIEMPRE hay una ruta desde el suelo hasta la más alta.
@export var jump_height: float = 8.0:
	set(value):
		jump_height = value
		_queue_rebuild()

## Hueco horizontal máximo, de borde a borde, que cuenta como saltable. Dos
## islas más separadas que esto no se consideran vecinas y no forman escalón.
## Tiene que ser >= separation o no habría un solo par vecino.
@export var jump_gap: float = 6.0:
	set(value):
		jump_gap = value
		_queue_rebuild()

## Qué parte de las islas forma la RUTA trepable. El resto queda suelto en
## altura: sube o baja a donde caiga, sin obligación de ser alcanzable.
##
## No son todas a propósito. Si cada isla tiene que estar a un salto de otra,
## el archipiélago entero se aplana contra el techo del salto y se pierde la
## silueta; midiéndolo con las 48 obligadas, el techo más alto quedaba en 12 m.
## Con la mitad libres, unas pocas suben de verdad y las otras siguen siendo
## camino.
@export_range(0.0, 1.0, 0.05) var climbable_ratio: float = 0.5:
	set(value):
		climbable_ratio = value
		_queue_rebuild()

## Alturas de las que NO son ruta, en metros. Acá sí se sortea suelto: son
## decorado y silueta, no plataformas.
@export var free_height_range: Vector2 = Vector2(12.0, 46.0):
	set(value):
		free_height_range = value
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

## Reparte las islas entre los dos mundos y les cuelga un WorldMembership, que
## es lo que les da la lectura del otro mundo: la cáscara que late y el humo
## alrededor del contorno.
##
## El reparto es por MITADES del array, no alternado ni sorteado, y las dos
## cosas están medidas:
##
##  - Sorteándolo, una semilla cualquiera deja 30 de un lado y 18 del otro, y
##    "la mitad y la mitad" deja de ser cierto sin que nada avise.
##  - Alternando isla por isla, dentro de un mundo falta un escalón de cada dos
##    y la ruta trepable se muere: medido, 1 de 24 alcanzable en el mundo vivo
##    y 0 de 24 en el muerto, contra 25 de 48 con todas sólidas.
##
## Como la cadena trepable ocupa el frente del array, cortar por la mitad la
## deja entera de un lado. Con climbable_ratio = 0.5 sale clavado: la ruta
## completa en un mundo, las sueltas en el otro, 24 y 24.
@export var world_split: bool = true:
	set(value):
		world_split = value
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

	var islas := _plantar(rng)
	_escalonar(islas, rng)
	for i in islas.size():
		var isla := islas[i]
		var data := _crear_data(isla, rng)
		var nodo := AreaShape3D.new()
		nodo.generate_collision = generate_collision
		nodo.position = Vector3(isla.centro.x, isla.base, isla.centro.y)
		nodo.data = data
		# Sin owner: por eso no se guarda en el .tscn. Ya no es hijo interno
		# porque los internos son invisibles para find_children(), que es como
		# WorldMembership junta las mallas del dueño.
		add_child(nodo)
		if world_split:
			nodo.add_child(_membresia(i, islas.size()))


## Un lugar donde va a ir una isla, antes de tener forma.
class Isla:
	var centro: Vector2
	var radio: float
	var alto: float
	var base: float
	var techo: float
	## El contorno se genera al COLOCAR y no al construir el AreaData, para que
	## `huella` sea el radio de verdad y no una estimación. Estimarlo se pagaba
	## en los dos extremos: inflándolo, la vecindad daba islas "saltables" que
	## en el mundo estaban más lejos que `jump_gap` y una quedaba inalcanzable;
	## desinflándolo, se pisaban.
	var contorno: PackedVector2Array
	var huella: float = 0.0
	## Si es un eslabón de la cadena trepable. Lo marca quien la coloca, y no se
	## vuelve a deducir de la posición en el array: si la cadena queda corta, el
	## recuento por proporción clasificaría como ruta a islas sueltas y la
	## escalera les pondría alturas que nadie puede alcanzar.
	var es_ruta: bool = false


## Coloca las islas en dos tandas, y el orden importa.
##
## La RUTA va primero y va encadenada: cada eslabón se pone a tiro de salto del
## anterior. No alcanza con sortear posiciones y después elegir cuáles son ruta:
## con 48 islas en 360x360 la vecina más cercana queda a unos 40 m, así que
## ninguna es saltable y la escalera no sube ni un escalón. Medido así, las 24
## de ruta quedaban las 24 a ras del suelo.
##
## El RESTO va después, por rechazo, y solo tiene que no pisar a nadie.
func _plantar(rng: RandomNumberGenerator) -> Array[Isla]:
	var islas: Array[Isla] = []
	var mitad := extent * 0.5
	var ruta: int = clampi(int(round(count * climbable_ratio)), 0, count)

	var seguidas: int = 0
	var intentos: int = 0
	var tope: int = count * 60 + 400
	while islas.size() < ruta and intentos < tope:
		intentos += 1
		var isla := _sortear(rng)
		# `seguidas` corta las cadenas que se pintaron a sí mismas en una
		# esquina: tras varios fallos se abre una rama nueva en otro lado en vez
		# de insistir contra la misma isla hasta agotar el presupuesto.
		if islas.is_empty() or seguidas >= 24:
			isla.centro = Vector2(
				rng.randf_range(-mitad.x, mitad.x),
				rng.randf_range(-mitad.y, mitad.y))
			seguidas = 0
		else:
			var previa: Isla = islas[islas.size() - 1]
			var ang: float = rng.randf_range(0.0, TAU)
			# El hueco entre BORDES cae entre `separation` y `jump_gap`: lejos
			# como para que no se toquen, cerca como para saltarlo.
			var d: float = previa.huella + isla.huella + rng.randf_range(
				separation, maxf(jump_gap, separation))
			isla.centro = previa.centro + Vector2(cos(ang), sin(ang)) * d
			if absf(isla.centro.x) > mitad.x or absf(isla.centro.y) > mitad.y:
				seguidas += 1
				continue
		if not _cabe(isla, islas):
			seguidas += 1
			continue
		isla.es_ruta = true
		islas.append(isla)
		seguidas = 0

	var eslabones := islas.size()

	intentos = 0
	while islas.size() < count and intentos < tope:
		intentos += 1
		var isla := _sortear(rng)
		isla.centro = Vector2(
			rng.randf_range(-mitad.x, mitad.x),
			rng.randf_range(-mitad.y, mitad.y))
		if not _cabe(isla, islas):
			continue
		islas.append(isla)

	if eslabones < ruta:
		push_warning("AreaScatter3D: la cadena trepable quedó en %d de %d eslabones. Subí jump_gap, bajá separation o bajá climbable_ratio." % [eslabones, ruta])
	if islas.size() < count:
		push_warning("AreaScatter3D: entraron %d de %d islas. Agrandá extent, bajá radius_range o bajá separation." % [islas.size(), count])
	return islas


## Una isla con su forma ya sorteada, todavía sin lugar.
func _sortear(rng: RandomNumberGenerator) -> Isla:
	var isla := Isla.new()
	isla.radio = rng.randf_range(
		minf(radius_range.x, radius_range.y),
		maxf(radius_range.x, radius_range.y))
	isla.contorno = _contorno(isla, rng)
	for punto in isla.contorno:
		isla.huella = maxf(isla.huella, punto.length())
	return isla


func _cabe(isla: Isla, islas: Array[Isla]) -> bool:
	if isla.centro.length() < exclude_radius + isla.huella:
		return false
	for otra in islas:
		if isla.centro.distance_to(otra.centro) < isla.huella + otra.huella + separation:
			return false
	return true


## Reparte las alturas de forma que TODAS las islas se puedan alcanzar saltando.
##
## Sortear la altura al azar es lo que hacía antes y es lo que las volvía
## decorado: una isla a 40 m con un salto de 8 no es una plataforma, es un
## techo. Acá las alturas no se sortean sueltas, se sortean CONTRA un vecino ya
## alcanzable, y nunca más de `jump_height` por encima de él. El resultado es un
## árbol enraizado en el suelo, así que hay camino desde el piso hasta la última.
##
## Las que no tienen ningún vecino a tiro (`jump_gap`) no quedan huérfanas: se
## enraízan en el suelo, o sea que su techo cae dentro de un salto desde el
## campo. Aislada no es lo mismo que inalcanzable.
func _escalonar(islas: Array[Isla], rng: RandomNumberGenerator) -> void:
	var n := islas.size()
	if n == 0:
		return

	# La cadena ya viene colocada al frente del array y marcada.
	var ruta: int = 0
	for isla in islas:
		if not isla.es_ruta:
			break
		ruta += 1

	var puesta := PackedByteArray()
	puesta.resize(ruta)
	var faltan := ruta
	var ultima := -1
	var piso: float = jump_height * 0.35

	while faltan > 0:
		var elegida := -1
		var desde := -1

		# Primero se intenta ESTIRAR la última rama. Si en vez de eso se busca
		# siempre la primera pendiente, el árbol crece a lo ancho: todas cuelgan
		# de las de abajo y la escalera nunca sube. Medido así, con las 48
		# obligadas el techo más alto daba 12 m.
		if ultima != -1:
			for i in ruta:
				if puesta[i] == 0 and _se_salta(islas[i], islas[ultima]):
					elegida = i
					desde = ultima
					break

		if elegida == -1:
			for i in ruta:
				if puesta[i] == 1:
					continue
				for j in ruta:
					if puesta[j] == 1 and _se_salta(islas[i], islas[j]):
						elegida = i
						desde = j
						break
				if elegida != -1:
					break

		if elegida == -1:
			# Nadie a tiro: arranca una rama nueva desde el suelo.
			for i in ruta:
				if puesta[i] == 0:
					elegida = i
					break

		if desde == -1:
			islas[elegida].techo = rng.randf_range(piso, jump_height * 0.9)
		else:
			# Se permite bajar además de subir: una escalera que solo sube es
			# una rampa, y no da dónde volver.
			islas[elegida].techo = maxf(piso, islas[desde].techo + rng.randf_range(
				-jump_height * 0.3, jump_height * 0.92))
		puesta[elegida] = 1
		ultima = elegida
		faltan -= 1

	# Las que no son ruta: altura suelta.
	for i in range(ruta, n):
		islas[i].techo = rng.randf_range(
			minf(free_height_range.x, free_height_range.y),
			maxf(free_height_range.x, free_height_range.y))

	# Recién ahora se corta la losa. El grosor se limita al techo para que
	# ninguna isla se hunda por debajo de y=0.
	for isla in islas:
		var grueso: float = rng.randf_range(
			minf(thickness_range.x, thickness_range.y),
			maxf(thickness_range.x, thickness_range.y))
		isla.alto = clampf(grueso, 1.0, isla.techo)
		isla.base = isla.techo - isla.alto


## Dos islas son vecinas si el hueco entre sus BORDES entra en un salto.
func _se_salta(a: Isla, b: Isla) -> bool:
	return a.centro.distance_to(b.centro) - a.huella - b.huella <= jump_gap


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
	d.grass_view_distance = template.grass_view_distance
	d.grass_view_fade = template.grass_view_fade
	d.grass_seed = rng.randi()
	d.height = isla.alto
	# Los puntos van al final: su setter es el que sincroniza walls.
	d.points = isla.contorno
	return d


## Barre por árbol y no por referencia: si se recarga el @tool script las
## referencias se pierden pero los hijos siguen ahí, y las islas se apilarían.
## `owner == null` es la marca de lo generado; lo que puso alguien a mano tiene
## owner y no se toca.
func _clear() -> void:
	for kid in get_children():
		if kid.owner == null and is_instance_valid(kid):
			kid.free()


## El componente que pone a la isla en un mundo y le da el eco del otro.
##
## WorldMembership NO es @tool, así que en el editor queda inerte: el humo y la
## cáscara se ven al correr el juego, no en el viewport. Se cuelga igual en el
## editor para que el nodo exista y la isla arranque en su mundo desde el
## primer frame.
func _membresia(indice: int, total: int) -> WorldMembership:
	var wm := WorldMembership.new()
	wm.name = "Membresia"
	wm.mode = WorldMembership.Mode.FIXED
	# Mitad y mitad exactas, con la cadena entera del mismo lado. Cortar por
	# `total / 2` da el reparto parejo aunque climbable_ratio no sea 0.5.
	wm.affiliation = World.Kind.LIVING if indice < floori(total / 2.0) else World.Kind.DEAD
	wm.other_world_echo_enabled = true
	# Las mallas de una isla son generadas y no tienen owner, así que la cáscara
	# que la vista previa les pinta encima no se guarda en ningún lado. Por eso
	# acá se puede prender sin riesgo, y en una escena hecha a mano no.
	wm.preview_in_editor = true
	return wm

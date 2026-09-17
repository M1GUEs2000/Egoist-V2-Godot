@tool
## Un área cerrada definida por puntos de control que se arrastran en el editor.
##
## Los `points` NO son los vértices de la geometría: son puntos de control de
## una spline cerrada. Mover uno deforma la curva suavemente; agregar uno da más
## forma. Esa es la diferencia entre "editar un polígono" y "dibujar un área",
## y es la razón de que la teselación viva acá y no en el builder.
##
## `points` es el perímetro INTERIOR (el espacio donde se camina). El grosor de
## pared crece hacia afuera, así que subirlo no te achica el área jugable.
class_name AreaData
extends Resource

## true = área cerrada (suelo, paredes y techo). false = pared suelta: una
## polilínea abierta, sin cerrar el último punto con el primero y sin suelo ni
## techo. Con dos puntos y `closed` en false tenés una pared recta y nada más.
##
## Cambia la cuenta de tramos: cerrada hay uno por punto, abierta uno menos.
@export var closed: bool = true:
	set(value):
		closed = value
		_sync_walls()
		emit_changed()

## true = bloque macizo que se mira desde AFUERA (una meseta, una plataforma,
## una roca): tapa arriba, tapa abajo y los costados, todo con las normales
## hacia afuera. false = habitación que se mira desde ADENTRO: suelo, paredes
## y techo mirando hacia el interior.
##
## Es el mismo prisma en los dos casos; lo único que cambia es hacia dónde
## miran las caras. Por eso un sólido ignora `wall_thickness` (un macizo no
## tiene espesor de pared) y también las aberturas: un hueco sin jambas dejaría
## ver que por dentro está vacío.
##
## Solo tiene sentido con `closed` en true.
@export var solid: bool = false:
	set(value):
		solid = value
		emit_changed()

## Puntos de control, en el plano XZ. Si `closed`, el bucle se cierra solo: no
## repitas el primero al final.
@export var points: PackedVector2Array:
	set(value):
		points = value
		_sync_walls()
		emit_changed()

## 0 = polígono de aristas rectas. 1 = lo más redondo que da la spline.
## Con 0 se recupera exactamente el comportamiento de polígono.
@export_range(0.0, 1.0) var smoothness: float = 0.5:
	set(value):
		smoothness = value
		emit_changed()

## Segmentos por tramo. Es el knob de costo: con grosor de pared, cada segmento
## son cara interior + exterior + tapa, así que sube rápido.
@export_range(1, 32) var resolution: int = 8:
	set(value):
		resolution = value
		emit_changed()

## Sobre este ángulo entre caras vecinas, la arista se sombrea DURA. Debajo, se
## promedia y la curva se ve lisa. Un solo valor resuelve los dos casos: una
## curva suave queda lisa y una esquina real de un cuarto queda filosa, sin
## tener que marcar nada a mano.
@export_range(0.0, 180.0) var smoothing_angle: float = 35.0:
	set(value):
		smoothing_angle = value
		emit_changed()

@export var height: float = 3.0:
	set(value):
		height = value
		emit_changed()

## 0 = pared de un solo quad (sin canto). > 0 = muro con cara interior,
## exterior, tapa superior y jambas en las aberturas.
@export var wall_thickness: float = 0.0:
	set(value):
		wall_thickness = value
		emit_changed()

## Los tres materiales valen para los dos modos, con los mismos nombres:
##   floor_material   -> el de abajo
##   wall_material    -> el de los costados (las "esquinas" del bloque)
##   ceiling_material -> el de arriba (la tapa del bloque)
@export var floor_material: Material:
	set(value):
		floor_material = value
		emit_changed()

@export var wall_material: Material:
	set(value):
		wall_material = value
		emit_changed()

@export var ceiling_material: Material:
	set(value):
		ceiling_material = value
		emit_changed()

## Pinta el bloque como un pedazo de terreno: césped arriba, que se derrama un
## poco por los costados con un borde irregular, y de ahí para abajo un
## degradado hasta la base.
##
## Es color POR VÉRTICE, no una textura: no depende de ningún archivo y se
## lleva bien con la luz y la niebla de la escena. Para que se vea, el material
## de cada superficie tiene que tener `vertex_color_use_as_albedo`; si no le
## ponés material, se genera uno solo con eso prendido.
##
## Solo tiene efecto en un sólido cerrado. En una habitación no significa nada
## (el césped iría por dentro) y en una pared suelta tampoco.
@export var grass_cap: bool = false:
	set(value):
		grass_cap = value
		emit_changed()

## Por defecto es `albedo1_dark` de cesped_campo.tres. El derrame de los
## costados tiene que ser del mismo color que las briznas: si no coincide, se
## nota que el pasto son cartas 2D paradas sobre otra cosa.
@export var grass_color: Color = Color(0.16831376, 0.4367059, 0.29568633):
	set(value):
		grass_color = value
		emit_changed()

## Cuánto baja el césped por los costados, en metros. El borde no es recto: se
## le suma una ondulación derivada de la POSICIÓN del punto, no de su índice,
## así que dos costados vecinos coinciden exacto en la esquina y no se abre una
## grieta entre ellos.
@export_range(0.0, 5.0, 0.05) var grass_drip: float = 0.6:
	set(value):
		grass_drip = value
		emit_changed()

## Arriba del degradado, justo debajo del césped.
@export var rock_top_color: Color = Color(0.55, 0.55, 0.57):
	set(value):
		rock_top_color = value
		emit_changed()

## La base. Por defecto va de gris arriba a plomo abajo; si lo querés al revés,
## intercambiá los dos colores.
@export var rock_bottom_color: Color = Color(0.28, 0.29, 0.32):
	set(value):
		rock_bottom_color = value
		emit_changed()


## El material de las briznas. Es el MISMO que usa el césped del campo
## (`cesped_campo.tres`): apuntándolo ahí, el pasto de arriba del bloque y el
## del suelo comparten shader, albedos, viento y desvanecido, porque son
## literalmente el mismo material.
##
## Sin material no se siembra nada y queda solo el verde plano de la tapa.
@export var grass_material: ShaderMaterial:
	set(value):
		grass_material = value
		emit_changed()

## Matas por metro cuadrado de tapa.
@export_range(0.0, 60.0, 0.5) var grass_density: float = 6.0:
	set(value):
		grass_density = value
		emit_changed()

## Tope duro de briznas. El área la definís arrastrando puntos, así que es
## facilísimo pedir sin querer un millón de matas y colgar el editor. Cuando el
## tope corta, la densidad efectiva baja pero nada se traba.
@export_range(0, 200000, 500) var grass_max_blades: int = 20000:
	set(value):
		grass_max_blades = value
		emit_changed()

## Mismos nombres y mismos valores que el nodo Cesped del campo.
@export var grass_blade_size: Vector2 = Vector2(0.9, 0.9):
	set(value):
		grass_blade_size = value
		emit_changed()

@export_range(0.0, 1.0, 0.05) var grass_size_variation: float = 0.25:
	set(value):
		grass_size_variation = value
		emit_changed()

@export var grass_seed: int = 20260915:
	set(value):
		grass_seed = value
		emit_changed()

@export var grass_cast_shadows: bool = false:
	set(value):
		grass_cast_shadows = value
		emit_changed()

## Distancia a la que el césped de la tapa deja de dibujarse, en metros. 0 lo
## apaga. Los valores por defecto son los MISMOS que los del campo en
## stylized_scene_3 (70 con fade de 30) a propósito: es el mismo césped, así
## que tiene que desaparecer a la misma distancia. Si uno se corta a 70 y el
## otro no, se ve el borde.
##
## No es streaming: las matas de una isla lejana siguen existiendo, solo que no
## se dibujan. StylizedGrass además RECICLA sectores alrededor del jugador, y
## eso acá no hace falta: una isla de 12 m de radio ya es más chica que un
## sector suyo, y hay 48, no un mundo entero.
@export_range(0.0, 400.0, 5.0) var grass_view_distance: float = 70.0:
	set(value):
		grass_view_distance = value
		emit_changed()

## Metros de desvanecido antes del corte, para que la isla no parpadee al
## cruzar el umbral.
@export_range(0.0, 80.0, 1.0) var grass_view_fade: float = 30.0:
	set(value):
		grass_view_fade = value
		emit_changed()


## Altura a la que termina el césped en un punto del perímetro. Depende solo de
## la posición, para que el borde cierre entre segmentos vecinos.
func grass_line(p: Vector2, height: float) -> float:
	if grass_drip <= 0.0:
		return height
	var w := sin(p.x * 1.7 + p.y * 0.9) * 0.5 + sin(p.x * 0.6 - p.y * 2.3) * 0.5
	var d: float = grass_drip * (0.55 + 0.45 * (w * 0.5 + 0.5))
	return maxf(height - d, 0.0)


## Una entrada por TRAMO, es decir una por punto de control: walls[i] gobierna
## el tramo que va de points[i] a points[i+1]. Se mantiene sincronizada sola
## cuando cambian los puntos — esa correspondencia es la invariante más frágil
## del sistema y dejarla en manos de quien edite es cómo se rompe.
@export var walls: Array[WallData] = []:
	set(value):
		walls = value
		_bind_walls()
		emit_changed()


## Cuántos tramos tiene el perímetro. Cerrado hay uno por punto (el último
## vuelve al primero); abierto hay uno menos. Todo lo demás cuelga de esto.
func span_count() -> int:
	if closed:
		return points.size()
	return maxi(points.size() - 1, 0)


## Mínimo de puntos para que haya algo que construir: un área necesita 3, una
## pared suelta se conforma con 2.
func min_points() -> int:
	return 3 if closed else 2


func _sync_walls() -> void:
	var want := span_count()
	while walls.size() < want:
		walls.append(WallData.new())
	if walls.size() > want:
		walls.resize(want)
	_bind_walls()


## Sin esto, tocar `type` de una pared en el inspector no regenera nada: el
## WallData emite `changed`, pero el área no lo escucha y la malla se queda con
## la puerta vieja. Es el bug más desconcertante posible desde el inspector,
## porque el dato SÍ cambió y lo que uno ve no.
func _bind_walls() -> void:
	for wall: WallData in walls:
		if wall != null and not wall.changed.is_connected(emit_changed):
			wall.changed.connect(emit_changed)


## Inserta un punto de control dentro del tramo `span`, con su pared.
## Usar esto y no tocar `points` a mano: mantiene walls[i] alineada.
##
## `at` es la posición del punto nuevo; sin ella cae en el medio del tramo.
## La pared nueva hereda el material de la que se parte, pero NO su abertura:
## partir una pared con puerta en dos no debería darte dos puertas.
func insert_point(span: int, at: Vector2 = Vector2.INF) -> void:
	var n := points.size()
	if n == 0:
		return
	var i := span % n
	var pos := at
	if pos == Vector2.INF:
		pos = (points[i] + points[(i + 1) % n]) * 0.5

	var fresh := WallData.new()
	if i < walls.size() and walls[i] != null:
		fresh.material = walls[i].material

	points.insert(i + 1, pos)
	walls.insert(mini(i + 1, walls.size()), fresh)
	_bind_walls()
	emit_changed()


func remove_point(index: int) -> void:
	if points.size() <= min_points():
		return  # por debajo del mínimo no queda nada que construir
	points.remove_at(index)
	# Quitar un punto fusiona los dos tramos que tocaba, así que se va una pared.
	# En una polilínea abierta el último punto no abre tramo propio: lo que se
	# pierde ahí es el último.
	var wall_index := index
	if not closed and wall_index >= walls.size():
		wall_index = walls.size() - 1
	if wall_index >= 0 and wall_index < walls.size():
		walls.remove_at(wall_index)
	emit_changed()


# ---------------------------------------------------------------- teselado --

## El perímetro ya teselado, listo para el builder.
##
## `poly` es la polilínea cerrada final (sin repetir el primer punto).
## `span_of_segment[k]` dice a qué pared lógica pertenece el segmento k.
## `arc_at_segment[k]` es la distancia recorrida DENTRO de ese tramo al empezar
## el segmento k, y `span_length[i]` el largo total del tramo i. Las aberturas
## se miden con esas dos, así que una puerta cae donde corresponde aunque la
## pared sea curva y esté partida en ocho segmentos.
class Tessellation extends RefCounted:
	var poly := PackedVector2Array()
	var span_of_segment := PackedInt32Array()
	var arc_at_segment := PackedFloat32Array()
	var span_length := PackedFloat32Array()


func tessellate() -> Tessellation:
	var t := Tessellation.new()
	var n := points.size()
	if n < min_points():
		return t

	var spans := span_count()
	var steps: int = 1 if smoothness <= 0.001 else maxi(resolution, 1)
	t.span_length.resize(spans)

	for i in spans:
		var p1 := points[i]
		var p2 := points[(i + 1) % n]
		var p0: Vector2
		var p3: Vector2
		if closed:
			p0 = points[(i - 1 + n) % n]
			p3 = points[(i + 2) % n]
		else:
			# En una polilínea abierta las puntas no tienen vecino del que sacar
			# la tangente. Se repite el propio extremo: la curva entra y sale
			# derecha en las puntas, en vez de pegar un latigazo contra el otro
			# lado de la pared.
			p0 = points[maxi(i - 1, 0)]
			p3 = points[mini(i + 2, n - 1)]

		# Catmull-Rom: la tangente en cada punto sale de sus vecinos, así que el
		# usuario solo arrastra puntos y nunca ve un manejador de bezier. Con
		# smoothness 0 las tangentes se anulan y queda la recta.
		var m1 := (p2 - p0) * 0.5 * smoothness
		var m2 := (p3 - p1) * 0.5 * smoothness

		var arc := 0.0
		for s in steps:
			var u := float(s) / float(steps)
			var pos := _hermite(p1, p2, m1, m2, u)
			t.poly.append(pos)
			t.span_of_segment.append(i)
			t.arc_at_segment.append(arc)
			var nxt := _hermite(p1, p2, m1, m2, float(s + 1) / float(steps))
			arc += pos.distance_to(nxt)
		t.span_length[i] = arc

	# Cada tramo aporta su punto inicial y deja el final para el siguiente. En
	# un bucle cerrado eso cierra solo; en una polilínea abierta falta la punta,
	# y sin ella la pared termina un segmento antes de donde la dibujaste.
	#
	# Queda la invariante que usa todo el builder: cerrado, un segmento por
	# punto de poly; abierto, uno menos.
	if not closed:
		t.poly.append(points[n - 1])

	return t


static func _hermite(p1: Vector2, p2: Vector2, m1: Vector2, m2: Vector2, u: float) -> Vector2:
	var u2 := u * u
	var u3 := u2 * u
	return (2.0 * u3 - 3.0 * u2 + 1.0) * p1 \
		+ (u3 - 2.0 * u2 + u) * m1 \
		+ (-2.0 * u3 + 3.0 * u2) * p2 \
		+ (u3 - u2) * m2

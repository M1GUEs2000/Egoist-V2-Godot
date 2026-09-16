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

## Puntos de control, en el plano XZ. El bucle se cierra solo: no repitas el
## primero al final.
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

## Una entrada por TRAMO, es decir una por punto de control: walls[i] gobierna
## el tramo que va de points[i] a points[i+1]. Se mantiene sincronizada sola
## cuando cambian los puntos — esa correspondencia es la invariante más frágil
## del sistema y dejarla en manos de quien edite es cómo se rompe.
@export var walls: Array[WallData] = []:
	set(value):
		walls = value
		_bind_walls()
		emit_changed()


func _sync_walls() -> void:
	while walls.size() < points.size():
		walls.append(WallData.new())
	if walls.size() > points.size():
		walls.resize(points.size())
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
	if points.size() <= 3:
		return  # por debajo de 3 no hay área
	points.remove_at(index)
	if index < walls.size():
		walls.remove_at(index)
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
	if n < 3:
		return t

	var steps: int = 1 if smoothness <= 0.001 else maxi(resolution, 1)
	t.span_length.resize(n)

	for i in n:
		var p0 := points[(i - 1 + n) % n]
		var p1 := points[i]
		var p2 := points[(i + 1) % n]
		var p3 := points[(i + 2) % n]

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

	return t


static func _hermite(p1: Vector2, p2: Vector2, m1: Vector2, m2: Vector2, u: float) -> Vector2:
	var u2 := u * u
	var u3 := u2 * u
	return (2.0 * u3 - 3.0 * u2 + 1.0) * p1 \
		+ (u3 - 2.0 * u2 + u) * m1 \
		+ (-2.0 * u3 + 3.0 * u2) * p2 \
		+ (u3 - u2) * m2

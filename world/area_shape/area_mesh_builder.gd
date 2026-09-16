@tool
## Construye la malla de un AreaData: suelo, paredes (rectas o curvas) y techo.
##
## Esqueleto para copiar al proyecto y adaptar. Tiene resueltas las cosas que
## cuestan horas descubrir a mano:
##   - el sentido de las normales (verificado con un test, no deducido)
##   - el grosor de pared con esquinas en inglete
##   - las aberturas, porque SurfaceTool no triangula polígonos con agujeros
##   - el sombreado suave a lo largo de una curva sin perder las esquinas duras
##
## Ver references/shape-grammar.md y references/godot-api.md.
class_name AreaMeshBuilder
extends RefCounted

## Metros por repetición de textura. World-space, no 0..1: normalizar por
## superficie haría que una pared de 2 m y una de 20 m muestren la textura al
## mismo tamaño y el área se ve como un collage.
const UV_SCALE := 2.0

## Tope del inglete, en múltiplos del grosor. Sin esto un vértice muy agudo
## dispara la esquina exterior al infinito.
const MITER_LIMIT := 4.0

const EPS := 0.0001


## Datos derivados del perímetro que usan todas las etapas. Se calcula una vez.
class Perimeter extends RefCounted:
	var poly := PackedVector2Array()          ## polilínea cerrada teselada
	var span_of_segment := PackedInt32Array()
	var arc_at_segment := PackedFloat32Array()
	var span_length := PackedFloat32Array()
	var face_normal := PackedVector2Array()   ## por segmento, hacia afuera
	var seg_length := PackedFloat32Array()
	var bisector := PackedVector2Array()      ## por vértice
	var miter := PackedFloat32Array()         ## por vértice, factor del inglete
	var smooth := PackedInt32Array()          ## por vértice, 1 = sombreado suave

	func size() -> int:
		return poly.size()


static func build(area: AreaData) -> ArrayMesh:
	if area.points.size() < 3:
		push_error("AreaData con menos de 3 puntos de control.")
		return null
	if area.walls.size() != area.points.size():
		push_error("walls (%d) no coincide con points (%d): la correspondencia walls[i] <-> tramo i está rota." % [area.walls.size(), area.points.size()])
		return null

	var per := _analyze(area)
	if per == null:
		return null

	var mesh := ArrayMesh.new()
	_build_cap(mesh, per, area, 0.0, true)          # suelo
	_build_walls(mesh, per, area)
	_build_cap(mesh, per, area, area.height, false) # techo
	return mesh


# ---------------------------------------------------------------- perímetro --

static func _analyze(area: AreaData) -> Perimeter:
	var tess := area.tessellate()
	var poly := tess.poly
	if poly.size() < 3:
		return null

	# El winding se normaliza una sola vez, acá. Todo lo de abajo asume el
	# resultado, así que no hay que volver a pensar el signo por pared.
	if signed_area(poly) < 0.0:
		poly = _reverse_all(poly, tess)

	var per := Perimeter.new()
	per.poly = poly
	per.span_of_segment = tess.span_of_segment
	per.arc_at_segment = tess.arc_at_segment
	per.span_length = tess.span_length

	var n := poly.size()
	per.face_normal.resize(n)
	per.seg_length.resize(n)
	for k in n:
		var a := poly[k]
		var b := poly[(k + 1) % n]
		per.seg_length[k] = a.distance_to(b)
		per.face_normal[k] = outward_2d(a.direction_to(b)) if per.seg_length[k] > EPS else Vector2.RIGHT

	var cos_limit := cos(deg_to_rad(area.smoothing_angle))
	per.bisector.resize(n)
	per.miter.resize(n)
	per.smooth.resize(n)
	for k in n:
		var n_prev := per.face_normal[(k - 1 + n) % n]
		var n_next := per.face_normal[k]
		var bis := n_prev + n_next
		if bis.length() < EPS:
			per.bisector[k] = n_next
			per.miter[k] = MITER_LIMIT
		else:
			bis = bis.normalized()
			per.bisector[k] = bis
			per.miter[k] = 1.0 / maxf(bis.dot(n_next), 1.0 / MITER_LIMIT)
		# Un solo umbral resuelve los dos casos: la curva teselada queda lisa y
		# la esquina real de un cuarto queda filosa, sin marcar nada a mano.
		per.smooth[k] = 1 if n_prev.dot(n_next) >= cos_limit else 0

	return per


static func _reverse_all(poly: PackedVector2Array, tess) -> PackedVector2Array:
	# Al dar vuelta la polilínea hay que dar vuelta también los metadatos, o la
	# correspondencia segmento -> pared lógica queda corrida y las puertas
	# aparecen en la pared equivocada.
	var n := poly.size()
	var out := PackedVector2Array()
	var spans := PackedInt32Array()
	var arcs := PackedFloat32Array()
	for i in range(n - 1, -1, -1):
		out.append(poly[i])
		var seg := (i - 1 + n) % n
		spans.append(tess.span_of_segment[seg])
		var sl: float = tess.span_length[tess.span_of_segment[seg]]
		var seg_len: float = poly[seg].distance_to(poly[(seg + 1) % n])
		arcs.append(maxf(sl - tess.arc_at_segment[seg] - seg_len, 0.0))
	tess.span_of_segment = spans
	tess.arc_at_segment = arcs
	return out


static func signed_area(poly: PackedVector2Array) -> float:
	var area := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		area += a.x * b.y - b.x * a.y
	return area * 0.5


## Normal exterior 2D de una arista con dirección `dir`, con el winding ya
## normalizado. Este signo está VERIFICADO con un test que compara la normal
## contra el centroide, no deducido: el mapeo Vector2(x, y) -> Vector3(x, 0, y)
## invierte la handedness y razonarlo de memoria es cómo se termina con un área
## que solo se ve desde afuera.
static func outward_2d(dir: Vector2) -> Vector2:
	return Vector2(dir.y, -dir.x)


static func _v3(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


# ------------------------------------------------------------ suelo y techo --

static func _build_cap(mesh: ArrayMesh, per: Perimeter, area: AreaData, y: float, is_floor: bool) -> void:
	var indices := Geometry2D.triangulate_polygon(per.poly)
	if indices.is_empty():
		push_error("Perímetro no triangulable: la curva se autointersecta. Separá los puntos de control o bajá smoothness.")
		return

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var normal := Vector3.UP if is_floor else Vector3.DOWN
	var order := range(indices.size()) if is_floor else range(indices.size() - 1, -1, -1)
	for i in order:
		var p := per.poly[indices[i]]
		st.set_normal(normal)
		st.set_uv(Vector2(p.x, p.y) / UV_SCALE)
		st.add_vertex(Vector3(p.x, y, p.y))
	st.index()
	st.commit(mesh)
	var mat := area.floor_material if is_floor else area.ceiling_material
	if mat:
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)


# ------------------------------------------------------------------ paredes --

static func _build_walls(mesh: ArrayMesh, per: Perimeter, area: AreaData) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var thick: float = area.wall_thickness
	var n := per.size()

	# Offset exterior por vértice. Se usa para la posición SIEMPRE (la geometría
	# tiene que cerrar aunque la esquina sea dura), mientras que el sombreado usa
	# la bisectriz solo si la esquina es suave. Son dos usos distintos del mismo
	# vector y confundirlos produce muros que no cierran o curvas facetadas.
	var outer := PackedVector2Array()
	outer.resize(n)
	for k in n:
		outer[k] = per.poly[k] + per.bisector[k] * (per.miter[k] * thick)

	# Arranque acumulado de cada tramo, para que la textura corra continua.
	var span_u := PackedFloat32Array()
	span_u.resize(area.walls.size())
	var acc := 0.0
	for i in area.walls.size():
		span_u[i] = acc
		acc += per.span_length[i]

	for k in n:
		if per.seg_length[k] <= EPS:
			continue
		var span: int = per.span_of_segment[k]
		var wall: WallData = area.walls[span]
		var a := per.poly[k]
		var b := per.poly[(k + 1) % n]
		var oa := outer[k]
		var ob := outer[(k + 1) % n]

		if wall.type == WallData.Type.OPENING:
			continue  # el tramo entero está ausente

		# Los paneles se calculan en coordenadas del TRAMO y después se recortan
		# a este segmento. Así una puerta cae en el lugar correcto aunque la
		# pared sea curva y esté partida en ocho pedazos.
		var seg_lo: float = per.arc_at_segment[k]
		var seg_hi: float = seg_lo + per.seg_length[k]
		for panel: Rect2 in wall_panels(per.span_length[span], area.height, wall):
			var lo: float = maxf(panel.position.x, seg_lo)
			var hi: float = minf(panel.end.x, seg_hi)
			if hi - lo <= EPS:
				continue
			var t0: float = (lo - seg_lo) / per.seg_length[k]
			var t1: float = (hi - seg_lo) / per.seg_length[k]
			var u0: float = span_u[span] + lo
			var u1: float = span_u[span] + hi

			var n0 := _shade_normal(per, k, true)
			var n1 := _shade_normal(per, k, false)
			var na := n0.lerp(n1, t0).normalized()
			var nb := n0.lerp(n1, t1).normalized()

			_emit_panel(st, a.lerp(b, t0), a.lerp(b, t1), na, nb,
				panel.position.y, panel.end.y, u0, u1, true)
			if thick > EPS:
				_emit_panel(st, oa.lerp(ob, t0), oa.lerp(ob, t1), na, nb,
					panel.position.y, panel.end.y, u0, u1, false)

		if thick > EPS:
			# Tapa superior. Como la exterior está ingletada, las tapas
			# consecutivas comparten arista exacta y el anillo cierra sin huecos.
			_emit_quad(st,
				[_v3(a, area.height), _v3(b, area.height),
				 _v3(ob, area.height), _v3(oa, area.height)],
				[Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])

	if thick > EPS:
		for i in area.walls.size():
			var wall: WallData = area.walls[i]
			if wall.type == WallData.Type.DOOR or wall.type == WallData.Type.WINDOW:
				_emit_reveals(st, per, outer, area, i)

	st.index()
	st.commit(mesh)
	if area.wall_material:
		mesh.surface_set_material(mesh.get_surface_count() - 1, area.wall_material)


## La normal de sombreado del segmento k en su extremo inicial o final. Si el
## vértice es suave usa la bisectriz (la curva se ve lisa), si es duro usa la
## normal de la cara (la esquina se ve filosa).
static func _shade_normal(per: Perimeter, k: int, at_start: bool) -> Vector2:
	var n := per.size()
	var v: int = k if at_start else (k + 1) % n
	return per.bisector[v] if per.smooth[v] == 1 else per.face_normal[k]


# ---------------------------------------------------------------- aberturas --

## Los paneles que quedan de una pared después de restarle su abertura, en
## coordenadas del tramo: x = arco recorrido, y = altura.
##
##   +-------------------------------+
##   |            ARRIBA             |
##   +-------+---------------+-------+
##   |  IZQ  |     hueco     |  DER  |
##   +-------+---------------+-------+
##   |            ABAJO              |   (altura 0 en una puerta)
##   +-------------------------------+
static func wall_panels(length: float, height: float, wall: WallData) -> Array[Rect2]:
	if wall.type == WallData.Type.SOLID:
		return [Rect2(0.0, 0.0, length, height)]
	if wall.type == WallData.Type.OPENING:
		return []

	var h := opening_rect(length, height, wall)
	var panels: Array[Rect2] = []
	if h.position.x > EPS:
		panels.append(Rect2(0.0, 0.0, h.position.x, height))
	if h.end.x < length - EPS:
		panels.append(Rect2(h.end.x, 0.0, length - h.end.x, height))
	if h.position.y > EPS:
		panels.append(Rect2(h.position.x, 0.0, h.size.x, h.position.y))
	if h.end.y < height - EPS:
		panels.append(Rect2(h.position.x, h.end.y, h.size.x, height - h.end.y))
	return panels


## El hueco, clampeado para que entre en la pared. Clampear en vez de fallar es
## lo correcto acá: un hueco mal dimensionado no hace el nivel injugable, y un
## generador que rechaza semillas por un umbral de puerta es insoportable.
static func opening_rect(length: float, height: float, wall: WallData) -> Rect2:
	var half: float = minf(wall.opening_width * 0.5, length * 0.5)
	var center := clampf(wall.opening_offset * length, half, length - half)
	var sill := clampf(wall.opening_sill, 0.0, height)
	var top := clampf(sill + wall.opening_height, sill, height)
	return Rect2(center - half, sill, half * 2.0, top - sill)


## Jambas, dintel y umbral: lo que conecta el hueco de la cara interior con el
## de la exterior. Con 1 m de grosor una puerta es un túnel, y sin estas caras
## se le ve el hueco por dentro.
static func _emit_reveals(st: SurfaceTool, per: Perimeter, outer: PackedVector2Array, area: AreaData, span: int) -> void:
	var wall: WallData = area.walls[span]
	var h := opening_rect(per.span_length[span], area.height, wall)
	var left := _sample(per, outer, span, h.position.x)
	var right := _sample(per, outer, span, h.end.x)
	if left.is_empty() or right.is_empty():
		return

	var y0: float = h.position.y
	var y1: float = h.end.y
	var li: Vector2 = left["inner"]
	var lo: Vector2 = left["outer"]
	var ri: Vector2 = right["inner"]
	var ro: Vector2 = right["outer"]

	_emit_quad(st, [_v3(li, y0), _v3(lo, y0), _v3(lo, y1), _v3(li, y1)])   # jamba izq
	_emit_quad(st, [_v3(ri, y0), _v3(ri, y1), _v3(ro, y1), _v3(ro, y0)])   # jamba der
	if y1 < area.height - EPS:
		_emit_quad(st, [_v3(li, y1), _v3(lo, y1), _v3(ro, y1), _v3(ri, y1)])  # dintel
	if y0 > EPS:
		_emit_quad(st, [_v3(li, y0), _v3(ri, y0), _v3(ro, y0), _v3(lo, y0)])  # umbral


## Posición interior y exterior a una distancia de arco dada dentro de un tramo.
## Hace falta porque en una pared curva el borde del hueco casi nunca cae justo
## en un vértice de la teselación.
static func _sample(per: Perimeter, outer: PackedVector2Array, span: int, arc: float) -> Dictionary:
	var n := per.size()
	for k in n:
		if per.span_of_segment[k] != span:
			continue
		var lo: float = per.arc_at_segment[k]
		var hi: float = lo + per.seg_length[k]
		if arc >= lo - EPS and arc <= hi + EPS and per.seg_length[k] > EPS:
			var t: float = clampf((arc - lo) / per.seg_length[k], 0.0, 1.0)
			return {
				"inner": per.poly[k].lerp(per.poly[(k + 1) % n], t),
				"outer": outer[k].lerp(outer[(k + 1) % n], t),
			}
	return {}


# --------------------------------------------------------------- primitivas --

static func _emit_panel(
	st: SurfaceTool, a: Vector2, b: Vector2, na: Vector2, nb: Vector2,
	y0: float, y1: float, u0: float, u1: float, inward: bool
) -> void:
	if y1 - y0 <= EPS:
		return
	var s := -1.0 if inward else 1.0
	var n_a := Vector3(na.x, 0.0, na.y) * s
	var n_b := Vector3(nb.x, 0.0, nb.y) * s

	var pts := [_v3(a, y0), _v3(b, y0), _v3(b, y1), _v3(a, y1)]
	var nrm := [n_a, n_b, n_b, n_a]
	var uvs := [
		Vector2(u0, y0) / UV_SCALE, Vector2(u1, y0) / UV_SCALE,
		Vector2(u1, y1) / UV_SCALE, Vector2(u0, y1) / UV_SCALE,
	]
	_emit_quad(st, pts, nrm, uvs)


## Emite un quad. Si se pasan normales por esquina se respetan (sombreado suave
## en una curva); si no, se deriva una plana de la geometría.
##
## En los dos casos el ORDEN de los triángulos se corrige contra la normal, así
## que es imposible que la normal declarada y el winding se contradigan. Esa
## contradicción es la familia de bugs más cara de este código: produce una
## pared que se ve perfecta desde el lado equivocado y ningún chequeo de
## consistencia interna la agarra.
static func _emit_quad(st: SurfaceTool, pts: Array, normals: Array = [], uvs: Array = []) -> void:
	var geo: Vector3 = (pts[2] - pts[0]).cross(pts[1] - pts[0])
	if geo.length_squared() < 1e-12:
		return
	geo = geo.normalized()

	var nrm := normals
	if nrm.is_empty():
		nrm = [geo, geo, geo, geo]

	var avg: Vector3 = (nrm[0] + nrm[1] + nrm[2] + nrm[3]).normalized()
	var p := pts
	if geo.dot(avg) < 0.0:
		p = [pts[0], pts[3], pts[2], pts[1]]
		nrm = [nrm[0], nrm[3], nrm[2], nrm[1]]
		if not uvs.is_empty():
			uvs = [uvs[0], uvs[3], uvs[2], uvs[1]]

	var t := uvs
	if t.is_empty():
		t = [_planar_uv(p[0], avg), _planar_uv(p[1], avg),
			_planar_uv(p[2], avg), _planar_uv(p[3], avg)]

	for i in [0, 1, 2, 0, 2, 3]:
		st.set_normal(nrm[i])
		st.set_uv(t[i])
		st.add_vertex(p[i])


static func _planar_uv(p: Vector3, normal: Vector3) -> Vector2:
	if absf(normal.y) > 0.7:
		return Vector2(p.x, p.z) / UV_SCALE
	if absf(normal.x) > absf(normal.z):
		return Vector2(p.z, p.y) / UV_SCALE
	return Vector2(p.x, p.y) / UV_SCALE


# ----------------------------------------------------------------- colisión --

## Trimesh estático, que es lo correcto para un área cóncava. Nada de
## ConvexPolygonShape3D acá: produce paredes invisibles que bloquean el medio.
## Las capas de física se setean por código; si el proyecto tiene constantes de
## capa, usalas en vez de números.
static func build_collision(mesh: ArrayMesh) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)
	return body

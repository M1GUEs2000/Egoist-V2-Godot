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
	var closed := true

	func size() -> int:
		return poly.size()

	## Cerrado hay un segmento por vértice (el último vuelve al primero);
	## abierto hay uno menos. Casi todos los bucles del builder van sobre esto
	## y NO sobre size(): recorrer vértices donde van segmentos es exactamente
	## cómo una pared suelta termina cerrándose sola.
	func seg_count() -> int:
		return poly.size() if closed else maxi(poly.size() - 1, 0)


static func build(area: AreaData) -> ArrayMesh:
	if area.points.size() < area.min_points():
		push_error("AreaData con menos de %d puntos de control." % area.min_points())
		return null
	if area.walls.size() != area.span_count():
		push_error("walls (%d) no coincide con los tramos (%d): la correspondencia walls[i] <-> tramo i está rota." % [area.walls.size(), area.span_count()])
		return null

	var per := _analyze(area)
	if per == null:
		return null

	var mesh := ArrayMesh.new()
	# Una polilínea abierta no encierra nada, así que no hay tapas que generar.
	# Triangularla daría un piso fantasma colgando del aire.
	#
	# Habitación y sólido son el MISMO prisma con las caras al revés: la de
	# abajo mira hacia arriba en una habitación (es el piso que pisás) y hacia
	# abajo en un sólido (es la panza del bloque). Idem la de arriba.
	# El césped es cosa de un bloque de terreno: en una habitación iría por
	# dentro y en una pared suelta no hay arriba que valga.
	var grass: bool = area.grass_cap and area.solid and area.closed
	var bottom_color: Variant = null
	var top_color: Variant = null
	if grass:
		bottom_color = area.rock_bottom_color
		top_color = area.grass_color
	if area.closed:
		_build_cap(mesh, per, area, 0.0, not area.solid, area.floor_material, bottom_color)
	_build_walls(mesh, per, area)
	if area.closed:
		_build_cap(mesh, per, area, area.height, area.solid, area.ceiling_material, top_color)
	return mesh


# ---------------------------------------------------------------- perímetro --

static func _analyze(area: AreaData) -> Perimeter:
	var tess := area.tessellate()
	var poly := tess.poly
	if poly.size() < (3 if area.closed else 2):
		return null

	# El winding se normaliza una sola vez, acá. Todo lo de abajo asume el
	# resultado, así que no hay que volver a pensar el signo por pared.
	#
	# Una polilínea abierta no tiene winding: no encierra área, así que no hay
	# "adentro" ni "afuera" que normalizar. El grosor crece hacia el lado que
	# da outward_2d, que depende del ORDEN de los puntos: si la pared engorda
	# para el lado que no querés, invertí el orden.
	if area.closed and signed_area(poly) < 0.0:
		poly = _reverse_all(poly, tess)

	var per := Perimeter.new()
	per.closed = area.closed
	per.poly = poly
	per.span_of_segment = tess.span_of_segment
	per.arc_at_segment = tess.arc_at_segment
	per.span_length = tess.span_length

	var n := poly.size()
	var segs := per.seg_count()
	per.face_normal.resize(segs)
	per.seg_length.resize(segs)
	for k in segs:
		var a := poly[k]
		var b := poly[(k + 1) % n]
		per.seg_length[k] = a.distance_to(b)
		per.face_normal[k] = outward_2d(a.direction_to(b)) if per.seg_length[k] > EPS else Vector2.RIGHT

	var cos_limit := cos(deg_to_rad(area.smoothing_angle))
	per.bisector.resize(n)
	per.miter.resize(n)
	per.smooth.resize(n)
	for k in n:
		var n_prev: Vector2
		var n_next: Vector2
		if per.closed:
			n_prev = per.face_normal[(k - 1 + segs) % segs]
			n_next = per.face_normal[k]
		else:
			# En las puntas no hay cara anterior ni siguiente. Se repite la que
			# hay: la bisectriz queda perpendicular a la pared y el extremo
			# corta recto, en lugar de irse en diagonal contra la nada.
			n_prev = per.face_normal[maxi(k - 1, 0)]
			n_next = per.face_normal[mini(k, segs - 1)]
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

static func _build_cap(mesh: ArrayMesh, per: Perimeter, _area: AreaData, y: float, face_up: bool, mat: Material, color: Variant = null) -> void:
	var indices := Geometry2D.triangulate_polygon(per.poly)
	if indices.is_empty():
		push_error("Perímetro no triangulable: la curva se autointersecta. Separá los puntos de control o bajá smoothness.")
		return

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var normal := Vector3.UP if face_up else Vector3.DOWN
	var order := range(indices.size()) if face_up else range(indices.size() - 1, -1, -1)
	for i in order:
		var p := per.poly[indices[i]]
		st.set_normal(normal)
		st.set_uv(Vector2(p.x, p.y) / UV_SCALE)
		if color != null:
			st.set_color(color)
		st.add_vertex(Vector3(p.x, y, p.y))
	st.index()
	st.commit(mesh)
	var use := _resolve_material(mat, color != null)
	if use:
		mesh.surface_set_material(mesh.get_surface_count() - 1, use)


## El color por vértice no se ve si el material no lo mira. Cuando no hay
## material asignado se genera uno mínimo que sí; cuando sí lo hay se respeta,
## porque pisarle el material a alguien para que se vea un degradado sería
## peor que el degradado.
static func _resolve_material(mat: Material, vertex_colors: bool) -> Material:
	if mat != null:
		return mat
	if not vertex_colors:
		return null
	var gen := StandardMaterial3D.new()
	gen.vertex_color_use_as_albedo = true
	gen.roughness = 0.95
	return gen


# ------------------------------------------------------------------ paredes --

static func _build_walls(mesh: ArrayMesh, per: Perimeter, area: AreaData) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Un macizo no tiene espesor de pared: el "grosor" deja de significar algo
	# en cuanto no hay un adentro. Se ignora en vez de hacer algo raro con él,
	# y con eso se apagan solos el panel exterior, las tapas del anillo, las
	# jambas y los cantos de las puntas, que están todos detrás de `thick`.
	var thick: float = 0.0 if area.solid else area.wall_thickness
	var grass: bool = area.grass_cap and area.solid and area.closed
	var n := per.size()
	var segs := per.seg_count()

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

	for k in segs:
		if per.seg_length[k] <= EPS:
			continue
		var span: int = per.span_of_segment[k]
		var wall: WallData = area.walls[span]
		var a := per.poly[k]
		var b := per.poly[(k + 1) % n]
		var oa := outer[k]
		var ob := outer[(k + 1) % n]

		if wall.type == WallData.Type.OPENING and not area.solid:
			continue  # el tramo entero está ausente

		# Los paneles se calculan en coordenadas del TRAMO y después se recortan
		# a este segmento. Así una puerta cae en el lugar correcto aunque la
		# pared sea curva y esté partida en ocho pedazos.
		var seg_lo: float = per.arc_at_segment[k]
		var seg_hi: float = seg_lo + per.seg_length[k]
		# En un macizo el costado va entero. Un hueco sin jambas dejaría ver que
		# por dentro está vacío, que es justo lo que un bloque no debe mostrar.
		var panels: Array[Rect2] = wall_panels(per.span_length[span], area.height, wall)
		if area.solid:
			panels = [Rect2(0.0, 0.0, per.span_length[span], area.height)]
		for panel: Rect2 in panels:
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

			if grass:
				_emit_side_grass(st, a.lerp(b, t0), a.lerp(b, t1), na, nb, area, u0, u1)
			else:
				# `inward` es la única diferencia entre el costado de un bloque
				# y la cara interior de un cuarto.
				_emit_panel(st, a.lerp(b, t0), a.lerp(b, t1), na, nb,
					panel.position.y, panel.end.y, u0, u1, not area.solid)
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
			# Y la inferior. El suelo del área cubre el perímetro interior, no
			# el canto de la pared, así que sin esto el anillo queda abierto por
			# abajo. Apoyado en el piso no se nota; levantá el muro un metro y
			# se le ve el hueco por dentro.
			_emit_quad(st,
				[_v3(a, 0.0), _v3(b, 0.0), _v3(ob, 0.0), _v3(oa, 0.0)],
				[Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, Vector3.DOWN])

	if thick > EPS:
		for i in area.walls.size():
			var wall: WallData = area.walls[i]
			if wall.type == WallData.Type.DOOR or wall.type == WallData.Type.WINDOW:
				_emit_reveals(st, per, outer, area, i)

	# Los cantos de las puntas. Un bucle cerrado no los necesita porque cada
	# pared termina contra la siguiente, pero una pared suelta con grosor queda
	# abierta en los dos extremos y se le ve el interior hueco.
	# Se indexa walls por el TRAMO del segmento, no por el segmento: con una
	# pared curva hay varios segmentos por tramo y los índices no coinciden.
	if thick > EPS and not per.closed and segs > 0:
		if area.walls[per.span_of_segment[0]].type != WallData.Type.OPENING:
			var dir0 := per.poly[0].direction_to(per.poly[1])
			_emit_end_cap(st, per.poly[0], outer[0], area.height, _v3(-dir0, 0.0))
		if area.walls[per.span_of_segment[segs - 1]].type != WallData.Type.OPENING:
			var dir1 := per.poly[n - 2].direction_to(per.poly[n - 1])
			_emit_end_cap(st, per.poly[n - 1], outer[n - 1], area.height, _v3(dir1, 0.0))

	st.index()
	st.commit(mesh)
	var use := _resolve_material(area.wall_material, grass)
	if use:
		mesh.surface_set_material(mesh.get_surface_count() - 1, use)


## Un costado partido en dos: la banda de césped que baja desde arriba y la
## roca debajo, con el degradado.
##
## Se parte de verdad en dos quads en vez de resolverlo interpolando un solo
## quad porque el borde del césped tiene que ser NÍTIDO. Con cuatro vértices lo
## único que se puede hacer es un desvanecido de arriba a abajo, y eso se ve
## como una mancha, no como pasto que se derrama por el canto.
##
## La línea de corte sale de `grass_line()`, que depende de la posición y no del
## índice: así el costado que termina en una esquina y el que empieza ahí dan el
## mismo valor y no queda una grieta entre los dos.
static func _emit_side_grass(
	st: SurfaceTool, pa: Vector2, pb: Vector2, na: Vector2, nb: Vector2,
	area: AreaData, u0: float, u1: float
) -> void:
	var h := area.height
	if h <= EPS:
		return
	var ga := area.grass_line(pa, h)
	var gb := area.grass_line(pb, h)
	var n_a := Vector3(na.x, 0.0, na.y)
	var n_b := Vector3(nb.x, 0.0, nb.y)

	var c_low := area.rock_bottom_color
	var c_a := c_low.lerp(area.rock_top_color, ga / h)
	var c_b := c_low.lerp(area.rock_top_color, gb / h)

	_emit_quad(st,
		[_v3(pa, 0.0), _v3(pb, 0.0), _v3(pb, gb), _v3(pa, ga)],
		[n_a, n_b, n_b, n_a],
		[Vector2(u0, 0.0) / UV_SCALE, Vector2(u1, 0.0) / UV_SCALE,
		 Vector2(u1, gb) / UV_SCALE, Vector2(u0, ga) / UV_SCALE],
		[c_low, c_low, c_b, c_a])

	var g := area.grass_color
	_emit_quad(st,
		[_v3(pa, ga), _v3(pb, gb), _v3(pb, h), _v3(pa, h)],
		[n_a, n_b, n_b, n_a],
		[Vector2(u0, ga) / UV_SCALE, Vector2(u1, gb) / UV_SCALE,
		 Vector2(u1, h) / UV_SCALE, Vector2(u0, h) / UV_SCALE],
		[g, g, g, g])


## El canto de una punta: el rectángulo que une la cara interior con la
## exterior, de piso a techo. La normal va explícita porque _emit_quad solo
## corrige el orden de los vértices cuando se le dice hacia dónde debería mirar
## la cara; sin ella se queda con la que le salga y la punta puede terminar
## mirando hacia adentro de la pared.
static func _emit_end_cap(st: SurfaceTool, inner: Vector2, outer_p: Vector2, height: float, normal: Vector3) -> void:
	var nrm := normal.normalized()
	_emit_quad(st,
		[_v3(inner, 0.0), _v3(outer_p, 0.0), _v3(outer_p, height), _v3(inner, height)],
		[nrm, nrm, nrm, nrm])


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
	for k in per.seg_count():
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
static func _emit_quad(st: SurfaceTool, pts: Array, normals: Array = [], uvs: Array = [], colors: Array = []) -> void:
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
		# Los colores viajan con su vértice o el degradado sale espejado justo
		# en los quads que hubo que dar vuelta, que es un bug que solo se ve
		# desde un lado.
		if not colors.is_empty():
			colors = [colors[0], colors[3], colors[2], colors[1]]

	var t := uvs
	if t.is_empty():
		t = [_planar_uv(p[0], avg), _planar_uv(p[1], avg),
			_planar_uv(p[2], avg), _planar_uv(p[3], avg)]

	for i in [0, 1, 2, 0, 2, 3]:
		st.set_normal(nrm[i])
		st.set_uv(t[i])
		if not colors.is_empty():
			st.set_color(colors[i])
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

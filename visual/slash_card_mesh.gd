@tool
class_name SlashCardMesh extends MeshInstance3D
## Malla del arco de la slash card: una cinta barrida sobre una curva de arco, que nace en punta y se
## va abriendo hasta cortarse a lo ancho. Es el equivalente procedural del par curva-bezier +
## curva-de-bevel del tutorial, con la ventaja de que el presupuesto de triangulos es un numero que
## se ve y se ajusta en el inspector en vez de quedar horneado en un .obj.
##
## Contrato con slash_card.gdshader — son las dos UV y nada mas:
##
##   UV.x = A LO LARGO del arco. 0 = INICIO (fino), 1 = FIN (ancho). Es el eje del barrido.
##   UV.y = A LO ANCHO de la banda. 0 = filo EXTERIOR, 1 = borde INTERIOR.
##
## La banda ARRANCA FINA Y SE VA ABRIENDO hacia el fin, donde queda cortada a lo ancho. No es una
## lente simetrica: un tajo que se afina en las dos puntas lee como una hoja quieta, y lo que tiene
## que leerse es un gesto que gana fuerza mientras barre.
##
## UV.y esta espejada alrededor del perfil (recorre 0 -> 1 -> 0 al dar la vuelta), que es lo mismo
## que consigue el mirror modifier del tutorial: las dos caras de la cinta comparten mapa, asi que el
## barrido se lee igual desde los dos lados en vez de correr al reves por detras.
##
## Como el contrato es solo la UV, cambiar esta malla por una autorada a mano en Blender mas adelante
## no toca el shader.

## La malla se construye SOLO en el editor y queda guardada dentro del .tscn. Instanciar el efecto en
## runtime no genera geometria: dibuja la que ya esta horneada. El precio es que estos exports no
## hacen nada con el juego corriendo — son parametros de forma, no de feel.
@export_group("Arco")
## Cuanto abarca el arco. Mas grados = tajo mas envolvente; 180 lo cierra en media luna.
@export_range(10.0, 330.0, 1.0, "degrees") var arc_degrees := 132.0:
	set(v):
		arc_degrees = v
		_rebuild()
## Radio de la linea media del arco. Es el tamano del gesto.
@export_range(0.05, 8.0, 0.01) var arc_radius := 1.0:
	set(v):
		arc_radius = v
		_rebuild()

@export_group("Perfil")
## Medio ANCHO de la banda en el FIN, que es donde mas abre. Knob principal de grosor.
@export_range(0.01, 2.0, 0.005) var belly := 0.42:
	set(v):
		belly = v
		_rebuild()
## Ancho en el INICIO, como fraccion de `belly`. Cerca de 0 el tajo nace en aguja. En 0 exacto nace
## en un punto: se ve bien, pero deja el primer anillo colapsado (triangulos degenerados).
@export_range(0.0, 1.0, 0.005) var start_width := 0.04:
	set(v):
		start_width = v
		_rebuild()
## Como CRECE el ancho de inicio a fin. 1 = parejo. Mas alto = se queda fino un buen tramo y recien
## despues se abre de golpe, que es lo que hace leer el gesto como que gana fuerza al barrer.
@export_range(0.15, 6.0, 0.05) var taper := 1.7:
	set(v):
		taper = v
		_rebuild()
## Achatamiento fuera del plano del arco. 1 = tubo redondo; bajo = cinta con un poco de volumen.
## Es lo que evita que la carta se vea de canto como una linea cuando la camara la cruza.
@export_range(0.02, 1.0, 0.01) var flatness := 0.22:
	set(v):
		flatness = v
		_rebuild()

@export_group("Presupuesto")
## Anillos a lo largo del arco. El tutorial baja la resolucion de la curva a 8 por rendimiento;
## aca el numero esta a la vista. Triangulos = arc_segments * profile_segments * 2.
@export_range(3, 64, 1) var arc_segments := 18:
	set(v):
		arc_segments = v
		_rebuild()
## Vertices alrededor del perfil. Con 6 la silueta ya lee curva y la UV espejada queda pareja.
@export_range(3, 24, 1) var profile_segments := 6:
	set(v):
		profile_segments = v
		_rebuild()

@warning_ignore("unused_private_class_variable")
@export_tool_button("Regenerar malla") var _rebuild_button := func() -> void: mesh = build_mesh()

func _ready() -> void:
	if Engine.is_editor_hint() and mesh == null:
		_rebuild()

func build_mesh() -> ArrayMesh:
	var rings := arc_segments + 1
	var ring_verts := profile_segments + 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var half := deg_to_rad(arc_degrees) * 0.5
	# El centro de curvatura va corrido para que el MEDIO del arco caiga en el origen: el pivote del
	# efecto es el punto donde el filo cruza al enemigo, no el centro del circulo imaginario.
	var pivot := Vector3(0.0, -arc_radius, 0.0)
	for i in rings:
		var u := float(i) / float(rings - 1)
		var angle := lerpf(-half, half, u)
		var radial := Vector3(sin(angle), cos(angle), 0.0)
		var center := pivot + radial * arc_radius
		# Cuna: fina en el inicio, ancha en el fin. Creciente a lo largo de TODO el arco, sin volver a
		# cerrarse — el extremo final queda cortado a lo ancho a proposito.
		var extent := belly * lerpf(start_width, 1.0, pow(u, taper))
		for j in ring_verts:
			var f := float(j) / float(ring_verts - 1)
			var theta := f * TAU
			var across := cos(theta)
			var depth := sin(theta)
			var offset := radial * (across * extent)
			offset.z = depth * extent * flatness
			verts.append(center + offset)
			normals.append((radial * across + Vector3(0.0, 0.0, depth)).normalized())
			uvs.append(Vector2(u, 1.0 - absf(2.0 * f - 1.0)))
	for i in arc_segments:
		for j in profile_segments:
			var a := i * ring_verts + j
			var b := a + 1
			var c := a + ring_verts
			var d := c + 1
			indices.append_array([a, c, b, b, c, d])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var built := ArrayMesh.new()
	built.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return built

func _rebuild() -> void:
	if not Engine.is_editor_hint() or not is_node_ready():
		return
	mesh = build_mesh()

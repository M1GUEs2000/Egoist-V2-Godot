@tool
class_name ArmCurveBar extends ArmBar
## Tubo de PUNTAS BLANCAS: la ESQUINA. No es un agarre libre: es un codo con una trayectoria fija,
## para doblar de un tramo al siguiente. Te agarras del largo con el Brazo, el tubo te lleva a la
## entrada del codo, te dobla y te escupe. No se salta ni se dashea para salir.
##
## El recorrido es SIEMPRE EL MISMO: el tubo declara su curva y vos la recorres entera. Por eso sirve
## para esquinas — una que va de subir a avanzar recto, o de avanzar a bajar — y no para cualquier
## lado. Se rota el nodo hasta que la curva del preview sea la esquina que necesita el nivel.
##
## La esquina es de DOBLE MANO: se recorre en los dos sentidos. Por cual de las dos puntas entras lo
## deciden las DOS CAJAS DE ENTRADA (`EntryBack` y `EntryFront` en la escena), que se mueven y se
## escalan a mano en el editor. Cada caja esta pintada del color de la flecha de SU punta: si el
## jugador esta parado en la caja verde, entra por la punta verde y sale por la flecha opuesta.
## Fuera de las dos cajas (o dentro de las dos) manda la punta mas cercana, como fallback.
##
## Como se lee la orientacion:
## - El largo del tubo es su eje **X local** (heredado de ArmBar): la curva vive en el plano
##   perpendicular a el.
## - La **salida** es su cara **-Z local**, igual que la flecha del bloque de dash y Player.forward.
## - La **entrada** es esa misma direccion rotada `sweep_degrees` hacia atras. Con los 90 de default,
##   entras perpendicular a como salis: eso es la esquina.
##
## La flecha del viewport dibuja la CURVA ENTERA — el arco blanco que va a recorrer el jugador y las
## dos ramas rectas de salida, cada una del color de su caja — asi que muestra la trayectoria exacta
## antes de probarla.
##
## Lo unico que cambia segun tu velocidad de llegada es con cuanta salis despedido (ver ArmBar:
## exit_speed_min/max).

@export_group("Esquina")
## Si la esquina se recorre en los dos sentidos. Apagarlo la vuelve de una sola mano: se entra
## siempre por la punta de atras y se sale siempre por -Z, vengas de donde vengas (y la caja de
## entrada de adelante deja de contar).
@export var bidirectional := true:
	set(value):
		bidirectional = value
		_queue_arrow_rebuild()
## Cuanto barre el codo, en grados. 90 = esquina recta (el caso normal). Cambiarlo mueve la ENTRADA,
## nunca la salida: la salida siempre es -Z local.
@export var sweep_degrees := 90.0:
	set(value):
		sweep_degrees = value
		_queue_arrow_rebuild()
## Grados por segundo del recorrido. Con 90 grados de barrido, 360 lo hace en un cuarto de segundo.
@export var curve_speed_degrees := 360.0
## Segundos del viaje desde donde estabas hasta la entrada del codo. Es lo que hace que la
## trayectoria sea siempre la misma sin teletransportar.
@export var entry_snap_duration := 0.12

@export_group("Cajas de entrada")
## Caja de la punta de ATRAS del codo: el jugador que la toca entra por ahi y sale por -Z (la flecha
## de la otra punta). Es el Area3D `EntryBack` de la escena; se mueve y se escala a ojo en el editor.
@export_node_path("Area3D") var entry_area_back := NodePath("EntryBack"):
	set(value):
		entry_area_back = value
		_queue_arrow_rebuild()
## Caja de la punta de ADELANTE (la de -Z): el jugador que la toca recorre el codo al reves y sale
## por la flecha de atras. Solo cuenta con `bidirectional` prendido.
@export_node_path("Area3D") var entry_area_front := NodePath("EntryFront"):
	set(value):
		entry_area_front = value
		_queue_arrow_rebuild()
## Color de la caja de atras y de la flecha de su misma punta. Los dos comparten color a proposito:
## es como se sabe, mirando el tubo, por donde se entra y por donde se sale.
@export var entry_color_back := Color(0.25, 1.0, 0.45):
	set(value):
		entry_color_back = value
		_queue_arrow_rebuild()
## Color de la caja de adelante y de la flecha de su misma punta.
@export var entry_color_front := Color(0.35, 0.6, 1.0):
	set(value):
		entry_color_front = value
		_queue_arrow_rebuild()
## Opacidad con la que se pintan las cajas en el viewport del editor. En el juego no se ven.
@export_range(0.0, 1.0, 0.01) var entry_box_alpha := 0.18:
	set(value):
		entry_box_alpha = value
		_queue_arrow_rebuild()

@export_group("Preview de la curva")
## Grosor de la linea de la trayectoria, en metros. Solo presentacion.
@export var arrow_radius := 0.07:
	set(value):
		arrow_radius = value
		_queue_arrow_rebuild()
## Cuantos metros sigue recto despues de salir del codo, antes de la punta de flecha.
@export var arrow_tail_length := 1.4:
	set(value):
		arrow_tail_length = value
		_queue_arrow_rebuild()
@export var arrow_head_length := 0.45
@export var arrow_head_radius := 0.18
## Segmentos con los que se dibuja el arco. Mas alto = curva mas suave, mas nodos.
@export var arrow_segments := 20

const ENTRY_BOX_PREVIEW_NAME := "EntryBoxPreview"

var _arrow: Node3D
var _arrow_dirty := false
var _entry_boxes_dirty := false

func _ready() -> void:
	super()
	_rebuild_exit_arrow()
	_rebuild_entry_boxes()
	set_notify_transform(true)  # rotar el nodo en el editor tiene que redibujar la curva

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and Engine.is_editor_hint() and is_node_ready():
		_queue_arrow_rebuild()

## Redibuja la curva al final del frame, no en el acto. Los setters de los @export corren en orden
## de declaracion —tambien al recargar el script en caliente, con el nodo ya en el arbol— asi que
## el primero que dispare encontraria los knobs de mas abajo todavia sin valor. Diferirlo espera a
## que esten todos.
func _queue_arrow_rebuild() -> void:
	if not is_node_ready() or _arrow_dirty:
		return
	_arrow_dirty = true
	_apply_arrow_rebuild.call_deferred()

func _apply_arrow_rebuild() -> void:
	_arrow_dirty = false
	_rebuild_exit_arrow()
	_rebuild_entry_boxes()

## Redibuja SOLO las cajas. Es lo que dispara el resize de un shape en el editor: arrastrar un
## handle emite `changed` por frame, y reconstruir tambien el arco entero en cada uno seria tirar
## veinte nodos a la basura por nada.
func _queue_entry_boxes_rebuild() -> void:
	if not is_node_ready() or _entry_boxes_dirty:
		return
	_entry_boxes_dirty = true
	_apply_entry_boxes_rebuild.call_deferred()

func _apply_entry_boxes_rebuild() -> void:
	_entry_boxes_dirty = false
	_rebuild_entry_boxes()

## La UNICA direccion en la que este tubo dispara: su -Z local.
func exit_direction() -> Vector3:
	return -global_basis.z.normalized()

## Direccion del radio (desde el eje del tubo hacia el jugador) en la SALIDA del codo. El radio es
## siempre perpendicular a la tangente, asi que sale de la direccion de salida y del eje.
func exit_radial() -> Vector3:
	var radial := exit_direction().cross(axis())
	return radial.normalized() if radial.length_squared() > 0.0001 else Vector3.ZERO

## Direccion del radio en la ENTRADA: la de la salida, rotada el barrido hacia atras. Es donde
## aparece el jugador al engancharse, sin importar de donde venia.
func entry_radial() -> Vector3:
	var radial := exit_radial()
	if radial == Vector3.ZERO:
		return Vector3.ZERO
	return radial.rotated(axis(), -deg_to_rad(sweep_degrees))

## Direccion en la que apunta la flecha de la punta de ATRAS: la tangente al arco en su arranque,
## hacia afuera del codo. Es por donde sale el que entro por la caja de adelante.
func back_direction() -> Vector3:
	var radial := entry_radial()
	if radial == Vector3.ZERO:
		return Vector3.ZERO
	return -axis().cross(radial).normalized()

func interact(by: Node) -> bool:
	if not super.interact(by):
		return false
	var player := by as Player
	if player == null:
		return true
	if entry_radial() == Vector3.ZERO:
		return true  # el tubo esta orientado de forma degenerada: no hay codo que recorrer
	var center := grab_center(player.global_position)
	var side := _entry_side(center, player.global_position)
	var radial := entry_radial() if side > 0.0 else exit_radial()
	var ratio := entry_ratio(player.velocity.length())
	player.arm_grab.orbit(self, axis(), center, orbit_radius,
			deg_to_rad(maxf(1.0, curve_speed_degrees)) * side, deg_to_rad(maxf(1.0, sweep_degrees)),
			exit_speed_for(ratio), PlayerArmGrab.Exit.AUTO, radial, entry_snap_duration)
	return true

## Por cual de las dos puntas del codo entra el jugador: +1 por la de atras (sale por -Z, el sentido
## que dibuja la flecha de adelante), -1 por la de adelante (recorre el codo al reves y sale por la
## flecha de atras).
##
## Manda la CAJA en la que este parado: cada caja es el lado que le corresponde, y por eso se pinta
## del mismo color que la flecha de su punta. Si esta en las dos, o en ninguna, cae al criterio
## viejo: la punta mas cercana, que es de donde venis.
func _entry_side(center: Vector3, from: Vector3) -> float:
	if not bidirectional:
		return 1.0
	var in_back := _point_inside_area(entry_box(entry_area_back), from)
	var in_front := _point_inside_area(entry_box(entry_area_front), from)
	if in_back != in_front:
		return 1.0 if in_back else -1.0
	var back := center + entry_radial() * orbit_radius
	var front := center + exit_radial() * orbit_radius
	return 1.0 if from.distance_squared_to(back) <= from.distance_squared_to(front) else -1.0

## La caja de entrada de un lado, o null si el nodo no esta (se borro, o el path quedo viejo). Se
## resuelve al vuelo y no se cachea: es una consulta por tap, y asi mover o reemplazar la caja en el
## editor se ve al toque.
func entry_box(path: NodePath) -> Area3D:
	if path.is_empty():
		return null
	return get_node_or_null(path) as Area3D

## True si el punto cae adentro de alguna forma de la caja. Es geometria pura, no fisica: el tap del
## brazo se resuelve en el frame en que se aprieta, y el resto de ArmInteractable tampoco usa areas
## de fisica para decidir nada (ver `can_interact`). Soporta caja y esfera, que es lo que se usa.
func _point_inside_area(area: Area3D, point: Vector3) -> bool:
	if area == null:
		return false
	for child in area.get_children():
		var collision := child as CollisionShape3D
		if collision == null or collision.disabled or collision.shape == null:
			continue
		var local := collision.global_transform.affine_inverse() * point
		var box := collision.shape as BoxShape3D
		if box != null:
			var half := box.size * 0.5
			if absf(local.x) <= half.x and absf(local.y) <= half.y and absf(local.z) <= half.z:
				return true
			continue
		var sphere := collision.shape as SphereShape3D
		if sphere != null and local.length() <= sphere.radius:
			return true
	return false

## Pinta cada caja de entrada de su color, solo en el viewport del editor: es una ayuda para ubicar
## las cajas a ojo, no algo que el jugador tenga que ver.
##
## El mesh cuelga del PROPIO CollisionShape3D, no del Area3D: asi moverlo, rotarlo o escalarlo lo
## arrastra solo, sin reconstruir nada ni tener que escuchar transforms. Lo unico que queda por
## avisar es el TAMANO del shape, y de eso se encarga su senal `changed`.
func _rebuild_entry_boxes() -> void:
	_paint_entry_box(entry_box(entry_area_back), entry_color_back, false)
	_paint_entry_box(entry_box(entry_area_front), entry_color_front, not bidirectional)

func _paint_entry_box(area: Area3D, color: Color, hidden: bool) -> void:
	if area == null:
		return
	var collision := _first_collision_shape(area)
	if collision == null:
		return
	var previous := collision.get_node_or_null(NodePath(ENTRY_BOX_PREVIEW_NAME))
	if previous != null:
		previous.free()
	if hidden or not Engine.is_editor_hint():
		return
	# Arrastrar un handle de tamano en el editor cambia el Shape3D, no el nodo: sin esto el mesh se
	# queda con la forma vieja hasta reabrir la escena.
	if not collision.shape.changed.is_connected(_queue_entry_boxes_rebuild):
		collision.shape.changed.connect(_queue_entry_boxes_rebuild)
	var mesh := _mesh_for_shape(collision.shape)
	if mesh == null:
		return
	var preview := MeshInstance3D.new()
	preview.name = ENTRY_BOX_PREVIEW_NAME
	preview.mesh = mesh
	preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	preview.set_surface_override_material(0, _preview_material(color, entry_box_alpha))
	collision.add_child(preview)

## El mesh que calca la forma del shape. Caja y esfera, las mismas dos que entiende
## `_point_inside_area`: pintar una forma que despues no se sabe detectar seria peor que no pintarla.
func _mesh_for_shape(shape: Shape3D) -> Mesh:
	var box := shape as BoxShape3D
	if box != null:
		var box_mesh := BoxMesh.new()
		box_mesh.size = box.size
		return box_mesh
	var sphere := shape as SphereShape3D
	if sphere != null:
		var sphere_mesh := SphereMesh.new()
		sphere_mesh.radius = sphere.radius
		sphere_mesh.height = sphere.radius * 2.0
		return sphere_mesh
	return null

func _first_collision_shape(area: Area3D) -> CollisionShape3D:
	for child in area.get_children():
		var collision := child as CollisionShape3D
		if collision != null and collision.shape != null:
			return collision
	return null

## Trayectoria exacta del jugador dibujada en el viewport (y en el juego): el arco blanco del codo y,
## en cada punta, la rama recta con su punta de flecha pintada del color de la caja de ese lado. Es
## la forma de ubicar la esquina — y de saber por donde se sale — sin tener que probarla jugando.
func _rebuild_exit_arrow() -> void:
	if _arrow != null:
		_arrow.queue_free()
		_arrow = null
	var radial := entry_radial()
	if radial == Vector3.ZERO:
		return
	_arrow = Node3D.new()
	add_child(_arrow)
	# Los puntos se hornean en espacio GLOBAL (el arco no es una forma local: depende del eje y de
	# la rotacion), asi que el contenedor no vuelve a heredar la transform del tubo.
	_arrow.top_level = true

	var arc_material := _preview_material(Color(1.0, 1.0, 1.0), 0.55)
	var sweep := deg_to_rad(maxf(1.0, sweep_degrees))
	var segments := maxi(2, arrow_segments)
	var points := PackedVector3Array()
	for i in range(segments + 1):
		var angle := sweep * float(i) / float(segments)
		points.append(global_position + radial.rotated(axis(), angle) * orbit_radius)
	for i in range(points.size() - 1):
		_add_tube_segment(points[i], points[i + 1], arc_material)

	# Rama de ADELANTE: la salida del que entro por la caja de atras. Lleva el color de la caja de
	# adelante porque es la flecha de ESA punta.
	var front_material := _preview_material(entry_color_front, 0.85)
	var exit_point := points[points.size() - 1]
	var front_tip := exit_point + exit_direction() * arrow_tail_length
	_add_tube_segment(exit_point, front_tip, front_material)
	_add_arrow_head(front_tip, exit_direction(), front_material)

	# Doble mano: la punta de atras tambien es una salida, con su tramo recto y su flecha, porque el
	# codo se recorre igual al reves.
	if not bidirectional:
		return
	var back := back_direction()
	if back == Vector3.ZERO:
		return
	var back_material := _preview_material(entry_color_back, 0.85)
	var back_tip := points[0] + back * arrow_tail_length
	_add_tube_segment(points[0], back_tip, back_material)
	_add_arrow_head(back_tip, back, back_material)

func _preview_material(color: Color, alpha: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(color, alpha)
	material.emission_enabled = true
	material.emission = color * 0.8
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

func _add_arrow_head(tip: Vector3, direction: Vector3, material: Material) -> void:
	var head := MeshInstance3D.new()
	var head_mesh := CylinderMesh.new()
	head_mesh.bottom_radius = arrow_head_radius
	head_mesh.top_radius = 0.0
	head_mesh.height = arrow_head_length
	head.mesh = head_mesh
	head.set_surface_override_material(0, material)
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arrow.add_child(head)
	head.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, direction)),
			tip + direction * arrow_head_length * 0.5)

func _add_tube_segment(from: Vector3, to: Vector3, material: Material) -> void:
	var direction := to - from
	var length := direction.length()
	if length < 0.001:
		return
	var segment := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = arrow_radius
	mesh.bottom_radius = arrow_radius
	mesh.height = length
	segment.mesh = mesh
	segment.set_surface_override_material(0, material)
	segment.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arrow.add_child(segment)
	segment.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, direction.normalized())),
			from + direction * 0.5)

@tool
class_name ArmCurvePrism extends ArmBar
## PRISMA de PUNTAS BLANCAS: la ESQUINA. No es un agarre libre: es un codo con una trayectoria fija,
## para doblar de un tramo al siguiente. Te agarras del largo con el Brazo, el prisma te dobla y te
## escupe. No se salta ni se dashea para salir.
##
## SE SOSTIENE CON EL BOTON: mientras mantengas L1 el codo te lleva; soltarlo te larga ahi mismo, por
## la tangente y con `exit_speed_*`. Es la unica forma de bajarse antes de tiempo, y cortar a mitad
## del arco sale hacia donde ibas — no hacia la salida de la pieza, que todavia no alcanzaste.
##
## LA CURVA ES FIJA, PERO EMPIEZA DONDE VOS ENTRAS. El prisma declara el recorrido y la salida, no
## desde donde arranca: enganchar tarde te hace el tramo que queda, no el codo entero desde el
## principio (ver `interact`). Lo unico que no se negocia es donde te suelta. Por eso sirve para
## esquinas — una que va de subir a avanzar recto, o de avanzar a bajar — y no para cualquier lado.
## Se rota el nodo hasta que la curva del preview sea la esquina que necesita el nivel.
##
## EL ALCANCE ES EL DEL BRAZO, como en cualquier interactuable: el mismo cono y rango del lock-on
## (`ledge_lock_*`, ver PlayerArm._nearest_interactable).
##
## LA ESQUINA ES DE DOBLE MANO Y LA MANO LA ELIGE LA CARA. El prisma tiene tres caras largas —la base
## y las dos iguales— y esas tres parten el aire a su alrededor sin huecos ni solapes: de la que te
## agarres decide en que sentido te lleva el codo. Cada cara igual es un tramo; la base cae al lado
## mas cercano (ver `_entry_side`). No hay nada que colocar por instancia: la pieza ya trae su
## respuesta encima.
##
## Como se lee la orientacion:
## - El largo del prisma es su eje **X local** (heredado de ArmBar): la curva vive en el plano
##   perpendicular a el.
## - La **salida** es su cara **-Z local**, igual que la flecha del bloque de dash y Player.forward.
## - La **entrada** es esa misma direccion rotada `sweep_degrees` hacia atras. Con los 90 de default,
##   entras perpendicular a como salis: eso es la esquina.
##
## La flecha del viewport dibuja la CURVA ENTERA — el arco blanco que va a recorrer el jugador y las
## dos ramas rectas de salida, cada una del color de su punta — asi que muestra la trayectoria exacta
## antes de probarla.
##
## Lo unico que cambia segun tu velocidad de llegada es con cuanta salis despedido (ver ArmBar:
## exit_speed_min/max).

@export_group("Esquina")
## Cuanto barre el codo, en grados. 90 = esquina recta (el caso normal). Cambiarlo mueve la ENTRADA,
## nunca la salida: la salida siempre es -Z local.
@export var sweep_degrees := 90.0:
	set(value):
		sweep_degrees = value
		_queue_arrow_rebuild()
## METROS POR SEGUNDO del recorrido, llegando lento / llegando rapido (interpola con la velocidad de
## llegada, igual que la salida — ver ArmBar.entry_ratio).
##
## Es velocidad LINEAL, no angular, y esa es la unica forma de que el radio no la toque: los grados
## por segundo se sacan dividiendo por el radio de TU agarre. En grados, agarrarse en el borde de la
## caja recorria un arco tres veces mas largo en el mismo tiempo, asi que quedarse quieto y enganchar
## de lejos te disparaba. Aca agarrarse lejos solo compra RECORRIDO: el arco es mas ancho y por eso
## tarda mas, pero se viaja igual de rapido que pegado a la pieza.
@export var curve_speed_min := 15.0
@export var curve_speed_max := 30.0
## Cuanto se abre la camara hacia un lateral al enganchar el prisma. 0 = detras exacto; 70 deja un
## encuadre bien abierto hacia el lado de la trayectoria de salida.
@export_range(-89.0, 89.0, 1.0) var camera_side_offset_degrees := 70.0

@export_group("Puntas")
## Color de la flecha de la punta de ATRAS del codo, la que dibuja por donde sale el que entro por la
## cara de adelante. Cada punta tiene el suyo: es como se sabe, mirando el prisma, en que sentido te
## va a llevar cada cara.
@export var entry_color_back := Color(0.25, 1.0, 0.45):
	set(value):
		entry_color_back = value
		_queue_arrow_rebuild()
## Color de la flecha de la punta de ADELANTE (la de -Z).
@export var entry_color_front := Color(0.35, 0.6, 1.0):
	set(value):
		entry_color_front = value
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

var _arrow: Node3D
var _arrow_dirty := false

func _ready() -> void:
	super()
	_rebuild_exit_arrow()
	set_notify_transform(true)  # rotar el nodo en el editor tiene que redibujar la curva

func _notification(what: int) -> void:
	super(what)  # ArmBar re-estira el mesh al escalar la pieza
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

## La UNICA direccion en la que este prisma dispara: su -Z local.
func exit_direction() -> Vector3:
	return -global_basis.z.normalized()

## Direccion del radio (desde el eje del prisma hacia el jugador) en la SALIDA del codo. El radio es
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
		return true  # el prisma esta orientado de forma degenerada: no hay codo que recorrer
	var center := grab_center(player.global_position)
	var side := _entry_side(player.global_position)
	var target := exit_radial() if side > 0.0 else entry_radial()
	# El arco arranca DONDE ESTAS y con el radio de TU AGARRE, y lo MANTIENE: enganchar lejos del eje
	# da un recorrido ancho que tambien te suelta lejos, y enganchar pegado uno corto que te suelta
	# cerca. La direccion de salida es la de la pieza; el punto, el tuyo. El presupuesto es todo lo que
	# falte hasta esa direccion, sin recortarlo a sweep_degrees: enganchar lejos y atras da el arco
	# amplio, no un viaje a la punta del codo.
	# Sin start_radial ni snap, orbit() arma el plano desde el cuerpo y no te mueve al enganchar.
	var remaining := _angle_to_exit(center, player.global_position, target, side)
	# Agarrarse EN LINEA con la salida (el wall slide que baja por la MISMA pared que termina en el
	# prisma) deja un presupuesto de casi nada: sin angulo que gastar la pieza te escupe en el acto, en
	# una recta pegada al muro en vez de doblarte. Ahi el recorrido es la vuelta entera: te despega
	# perpendicular, barre ancho y recien despues te suelta.
	#
	# Salvo PEGADO AL PRISMA. Adentro de `min_orbit_radius` no hay arco que valga la pena — una vuelta
	# entera a un metro del eje es una licuadora, y de tan cerca ya estas practicamente en la salida —
	# asi que la pieza vuelve a lo de siempre: te lleva a su radio y te manda por lo que quede.
	if grab_radius(player.global_position) >= min_orbit_radius 			and remaining < deg_to_rad(maxf(1.0, sweep_degrees)):
		remaining += TAU
	var ratio := entry_ratio(player.velocity.length())
	var radius := orbit_radius_for(player.global_position)
	# De metros por segundo a radianes por segundo: el radio entra ACA y en ningun otro lado. Como
	# `orbit_radius_for` nunca devuelve menos de `min_orbit_radius`, el giro tampoco se dispara pegado
	# al eje.
	var angular := maxf(0.1, lerpf(curve_speed_min, curve_speed_max, ratio)) / radius
	player.arm_grab.orbit(self, axis(), center, radius,
			angular * side, remaining, exit_speed_for(ratio), PlayerArmGrab.Exit.AUTO)
	# El presupuesto sobre la velocidad angular es, exactamente, lo que va a durar el recorrido.
	_snap_camera_behind(exit_direction() if side > 0.0 else back_direction(), remaining / angular)
	return true

## Planta la camara casi detras de la direccion en la que el codo va a escupir al jugador, apenas
## engancha. El corrimiento lateral propio del prisma abre el encuadre sin afectar los bloques de
## traversal. En un prisma que dobla, ver la salida ANTES de llegar es la diferencia entre encadenar
## el siguiente tramo y comerse la pared.
##
## El giro NO es un corte: se dispara al enganchar y dura lo mismo que el recorrido, asi que la camara
## termina de acomodarse justo cuando el codo te suelta. Arranca desde donde este mirando — venir de
## frente o de costado cambia cuanto tiene que girar, no cuanto tarda.
func _snap_camera_behind(direction: Vector3, seconds: float) -> void:
	if direction == Vector3.ZERO:
		return
	var camera_rig := get_tree().get_first_node_in_group("camera_rig") as CameraRig
	if camera_rig != null:
		camera_rig.snap_behind(direction, camera_side_offset_degrees, seconds)

## Cuantos radianes le faltan al jugador, desde donde esta parado, hasta el radial de SALIDA de su
## lado, medidos en el sentido en el que va a girar. Siempre positivo: es un presupuesto, y el signo
## del giro lo pone `side`.
##
## Sale de la MISMA base que despues arma `orbit()` — por eso `plane_basis` es static. Si las dos
## cuentas no partieran de la misma base, el presupuesto no coincidiria con el recorrido y el prisma
## soltaria antes o despues de su salida.
func _angle_to_exit(center: Vector3, from: Vector3, target: Vector3, side: float) -> float:
	var plane := PlayerArmGrab.plane_basis(axis(), center, from)
	var angle := atan2(target.dot(plane[1]), target.dot(plane[0]))
	if side > 0.0:
		return angle if angle >= 0.0 else angle + TAU
	return -angle if angle <= 0.0 else TAU - angle

## De cual de las TRES caras del prisma te agarraste, traducido al sentido en el que vas a recorrer
## el codo: +1 sale por -Z (la flecha de adelante), -1 lo recorre al reves y sale por la de atras.
##
## MANDA LA CARA QUE ESTAS MIRANDO, y nada mas. El prisma es un triangulo: sus tres caras parten el
## aire a su alrededor sin huecos ni solapes, y cada una de las dos caras iguales es un tramo del
## codo. La BASE cae al lado mas cercano —se parte por su bisectriz— asi que agarrarse por atras
## siempre responde, y siempre hacia el tramo que tenias mas a mano.
##
## Las dos preguntas son la misma: de las dos caras del recorrido, cual mira mas hacia vos. Eso
## reparte las tres solo, para cualquier `sweep_degrees` y con la pieza rotada como sea.
##
## Antes esto eran dos `Area3D` colocadas a ojo por instancia, con su propio estirado, su pintado y
## un test capsula-contra-forma escrito a mano. Colocarlas mal era la forma normal de que la esquina
## respondiera para el lado equivocado, y la pieza ya tenia la respuesta encima: sus caras.
func _entry_side(from: Vector3) -> float:
	var radial := _radial_toward(from)
	if radial == Vector3.ZERO:
		return 1.0  # parado en el eje: no hay cara que estes mirando
	var normals := _face_normals()
	var back := _face_toward(normals, entry_radial())
	var front := _face_toward(normals, exit_radial(), back)
	return 1.0 if radial.dot(back) >= radial.dot(front) else -1.0

## Direccion del eje de la pieza hacia `from`, sin la componente a lo largo del eje: es "desde que
## lado estas mirando el prisma".
func _radial_toward(from: Vector3) -> Vector3:
	var radial := from - grab_center(from)
	radial -= axis() * radial.dot(axis())
	return radial.normalized() if radial.length_squared() > 0.0001 else Vector3.ZERO

## Las normales de las tres caras LARGAS del prisma, en mundo y apuntando hacia AFUERA: la base y las
## dos iguales. Son las caras que se pueden agarrar.
##
## Salen de la MALLA y no de `sweep_degrees` porque el jugador elige su lado MIRANDO la pieza: lo que
## tiene que mandar es la cara que ve, no una direccion que solo existe en el inspector.
##
## Las TAPAS de las puntas se descartan por ser las unicas dos caras ANTIPARALELAS —se dan la espalda
## una a la otra—, y las tres caras de un triangulo nunca lo son. Es un criterio de la propia malla:
## el eje de la barra no sirve para distinguirlas porque nada garantiza que el prisma entre alineado
## con el (en las escenas actuales el cuerpo viene bastante torcido).
##
## Todo se mide con los vertices YA en mundo: el cuerpo va estirado ocho a uno sobre un eje, y una
## escala asi inclina cualquier normal que se transforme de la forma facil.
func _face_normals() -> Array[Vector3]:
	var normals: Array[Vector3] = []
	if _body == null or _body.mesh == null:
		return normals
	var xform := _body.global_transform
	var center := xform * _body.get_aabb().get_center()
	var faces := _body.mesh.get_faces()
	for i in range(0, faces.size() - 2, 3):
		var a := xform * faces[i]
		var b := xform * faces[i + 1]
		var c := xform * faces[i + 2]
		var normal := (b - a).cross(c - a)
		if normal.length_squared() < 0.000001:
			continue
		normal = normal.normalized()
		# Hacia afuera del centro de la pieza, sin confiar en el orden de los vertices: una escala con
		# determinante negativo —la pieza entra espejada desde la escena— da vuelta todas las normales
		# de una sola vez, y ahi las caras se leerian cruzadas.
		if normal.dot((a + b + c) / 3.0 - center) < 0.0:
			normal = -normal
		var known := false
		for seen in normals:
			if seen.dot(normal) > 0.99:
				known = true
				break
		if not known:
			normals.append(normal)
	var sides: Array[Vector3] = []
	for normal in normals:
		var is_cap := false
		for other in normals:
			if normal.dot(other) < -0.99:
				is_cap = true
				break
		if not is_cap:
			sides.append(normal)
	return sides

## La cara que mas mira hacia `direction`. Sin malla que leer devuelve la propia `direction`: el codo
## sigue funcionando, solo que el lado lo decide la geometria del recorrido en vez de las caras.
##
## `exclude` es la cara que ya se llevo la otra direccion: con un barrido angosto las dos pueden caer
## sobre la misma, y ahi el prisma dejaria de tener dos lados.
func _face_toward(normals: Array[Vector3], direction: Vector3,
		exclude := Vector3.ZERO) -> Vector3:
	var best := direction
	var best_alignment := -INF
	for normal in normals:
		if normal.dot(exclude) > 0.99:
			continue
		var alignment := normal.dot(direction)
		if alignment > best_alignment:
			best_alignment = alignment
			best = normal
	return best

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
	# la rotacion), asi que el contenedor no vuelve a heredar la transform del prisma.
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

	# Rama de ADELANTE: la salida del que se agarro de la cara de atras. Lleva el color de la punta
	# de adelante porque es la flecha de ESA punta.
	var front_material := _preview_material(entry_color_front, 0.85)
	var exit_point := points[points.size() - 1]
	var front_tip := exit_point + exit_direction() * arrow_tail_length
	_add_tube_segment(exit_point, front_tip, front_material)
	_add_arrow_head(front_tip, exit_direction(), front_material)

	# La punta de atras tambien es una salida, con su tramo recto y su flecha: el codo se recorre
	# igual al reves, y de que cara te agarres decide cual de las dos te toca.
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

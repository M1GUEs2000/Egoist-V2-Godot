@tool
class_name ArmCurvePrism extends ArmBar
## PRISMA de PUNTAS BLANCAS: la ESQUINA. No es un agarre libre: es un codo con una trayectoria fija,
## para doblar de un tramo al siguiente. Te agarras del largo con el Brazo, el prisma te dobla y te
## escupe. No se salta ni se dashea para salir.
##
## LA CURVA ES FIJA, PERO EMPIEZA DONDE VOS ENTRAS. El prisma declara el recorrido y la salida, no
## desde donde arranca: enganchar tarde te hace el tramo que queda, no el codo entero desde el
## principio (ver `interact`). Lo unico que no se negocia es donde te suelta. Por eso sirve para
## esquinas — una que va de subir a avanzar recto, o de avanzar a bajar — y no para cualquier lado.
## Se rota el nodo hasta que la curva del preview sea la esquina que necesita el nivel.
##
## ESTE PRISMA NO USA EL AREA REDONDA. Es la excepcion de los interactuables: el resto se alcanza
## desde cualquier lado dentro de su `interaction_radius`, pero una esquina no se dobla desde
## cualquier lado — hay que llegar por uno de sus dos tramos. Asi que el alcance son las CAJAS DE
## ENTRADA (`EntryBack` y `EntryFront` en la escena), y el area redonda no se dibuja ni decide nada
## (ver `can_interact` y `_rebuild_area_ring`). `interaction_radius` queda solo como la distancia con
## la que el cuerpo se enciende al acercarse.
##
## La esquina es de DOBLE MANO: se recorre en los dos sentidos, y la caja en la que estas parado es
## la que decide por cual de las dos puntas entras. Cada caja esta pintada del color de la flecha de
## SU punta: parado en la caja verde entras por la punta verde y salis por la flecha opuesta.
##
## Cada lado admite VARIAS cajas: todo `CollisionShape3D` colgado de esa `Area3D` cuenta, y se pinta.
## Es la forma de cubrir un tramo largo o en L sin estirar una sola caja gigante.
##
## Como se lee la orientacion:
## - El largo del prisma es su eje **X local** (heredado de ArmBar): la curva vive en el plano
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

@export_group("Cajas de entrada")
## Largo de las cajas de entrada sobre el eje X del prisma, en metros del mundo. 0 = usar
## `bar_length`, para que por defecto el alcance siga exactamente el largo visible de la pieza.
## Se puede separar por instancia cuando una esquina necesite una hitbox mas corta o mas larga.
@export_range(0.0, 100.0, 0.01, "or_greater") var entry_hitbox_length := 0.0:
	set(value):
		entry_hitbox_length = maxf(0.0, value)
		if is_node_ready():
			_apply_bar_length()
## Ancho de las cajas de entrada sobre el eje Z local del prisma, en metros del mundo. 0 conserva
## el ancho que trae cada forma de la escena; un valor mayor lo aplica a ambos lados de esta
## instancia sin cambiar su altura.
@export_range(0.0, 100.0, 0.01, "or_greater") var entry_hitbox_width := 0.0:
	set(value):
		entry_hitbox_width = maxf(0.0, value)
		if is_node_ready():
			_apply_bar_length()
## Alto de las cajas de entrada sobre el eje que queda (ni el largo ni el ancho), en metros del
## mundo. 0 conserva el alto que trae cada forma de la escena; un valor mayor lo aplica creciendo
## SOLO hacia el lado por el que entra el jugador: la cara pegada al prisma no se mueve.
@export_range(0.0, 100.0, 0.01, "or_greater") var entry_hitbox_height := 0.0:
	set(value):
		entry_hitbox_height = maxf(0.0, value)
		if is_node_ready():
			_apply_bar_length()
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
## es como se sabe, mirando el prisma, por donde se entra y por donde se sale.
@export var entry_color_back := Color(0.25, 1.0, 0.45):
	set(value):
		entry_color_back = value
		_queue_arrow_rebuild()
## Color de la caja de adelante y de la flecha de su misma punta.
@export var entry_color_front := Color(0.35, 0.6, 1.0):
	set(value):
		entry_color_front = value
		_queue_arrow_rebuild()
## Opacidad con la que se pintan las cajas. En el editor siempre se ven; en el juego dependen de
## `show_entry_boxes_in_game`.
@export_range(0.0, 1.0, 0.01) var entry_box_alpha := 0.18:
	set(value):
		entry_box_alpha = value
		_queue_arrow_rebuild()
## Mostrar las cajas TAMBIEN jugando. Es una ayuda para tunearlas viendo desde donde agarra de
## verdad, no algo que el jugador deba ver: se apaga antes de dar la esquina por terminada.
@export var show_entry_boxes_in_game := false:
	set(value):
		show_entry_boxes_in_game = value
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
const ENTRY_AUTHORED_POSITION_META := "arm_prism_authored_position"



var _arrow: Node3D
var _arrow_dirty := false
var _entry_boxes_dirty := false
var _entry_shape_local_bases: Dictionary[CollisionShape3D, Basis] = {}

func _ready() -> void:
	super()
	_rebuild_exit_arrow()
	_rebuild_entry_boxes()
	set_notify_transform(true)  # rotar el nodo en el editor tiene que redibujar la curva
	if not Engine.is_editor_hint():
		_arm_entry_area(entry_box(entry_area_back))
		_arm_entry_area(entry_box(entry_area_front))

## Deja una caja de entrada lista para detectar al jugador POR VOLUMEN. Las capas se escriben por
## codigo desde `World.LAYER_*`, como en todo el proyecto, no a mano en el editor.
##
## `monitorable` queda apagado: nadie tiene que detectar a la caja, es ella la que detecta.
func _arm_entry_area(area: Area3D) -> void:
	if area == null:
		return
	area.collision_layer = 0
	area.collision_mask = World.LAYER_PLAYER
	area.monitoring = true
	area.monitorable = false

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

## El alcance de la esquina son SUS CAJAS, no la esfera de `interaction_radius`: el brazo la agarra
## estando parado adentro de una y no la agarra desde ningun otro lado, por cerca que estes. Es lo
## que la separa del resto de los interactuables, donde el area redonda es la regla.
##
## El cooldown se respeta igual que en la base — lo unico que cambia es la forma del alcance.
func can_interact(_from: Vector3) -> bool:
	if World.now() < _cooldown_until:
		return false
	var player := _player_body()
	if _touches_area(entry_box(entry_area_back), player):
		return true
	return bidirectional and _touches_area(entry_box(entry_area_front), player)

## Los anillos del area redonda no se dibujan: aca el area no decide nada, y dibujar un alcance que
## no existe es peor que no dibujar ninguno. El alcance real se ve en las cajas de entrada.
func _rebuild_area_ring() -> void:
	for ring in _rings:
		ring.queue_free()
	_rings.clear()

func interact(by: Node) -> bool:
	if not super.interact(by):
		return false
	var player := by as Player
	if player == null:
		return true
	if entry_radial() == Vector3.ZERO:
		return true  # el prisma esta orientado de forma degenerada: no hay codo que recorrer
	var center := grab_center(player.global_position)
	var side := _entry_side(center, player.global_position)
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
	var player := _player_body()
	var in_back := _touches_area(entry_box(entry_area_back), player)
	var in_front := _touches_area(entry_box(entry_area_front), player)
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

## True si el CUERPO del jugador toca la caja: su capsula contra las formas del area, asi que
## **rozarla ya cuenta**. Una caja a la altura del pecho agarra al que pasa caminando por debajo.
##
## La cuenta se hace A MANO y no con `Area3D.overlaps_body`: esa lista se arma en el paso de fisica y
## llega un tick tarde, y el wall slide TELETRANSPORTA — su enganche asistido tira del cuerpo hasta un
## metro de golpe (ver PlayerWallSlide._snap_to_box_wall). Preguntandole a la fisica, el prisma seguia
## ubicando al jugador donde estaba ANTES del tiron y tardaba en responder justo llegando por la
## pared. Con `global_position` la respuesta es la de este frame, igual que en el resto de los
## interactuables (ver ArmInteractable.body_distance). Sin capsula que leer cae a la fisica, que es
## lo que habia antes.
func _touches_area(area: Area3D, player: Node3D) -> bool:
	if area == null or player == null:
		return false
	var capsule_node := _player_capsule()
	if capsule_node == null:
		return area.overlaps_body(player)
	var capsule := capsule_node.shape as CapsuleShape3D
	var half := maxf(0.0, capsule.height * 0.5 - capsule.radius)
	var center := capsule_node.global_position
	# La capsula es la union de esferas sobre su segmento, asi que probar puntos separados por menos de
	# un radio la cubre con centimetros de error y ahorra el test capsula-contra-forma entero.
	# ponytail: si una caja de entrada se hiciera mas fina que el radio del jugador, subir la densidad.
	var steps := maxi(1, ceili(half * 2.0 / maxf(0.05, capsule.radius)))
	for child in area.get_children():
		var collision := child as CollisionShape3D
		if collision == null or collision.disabled or collision.shape == null:
			continue
		# La escala va aparte de la rotacion: adentro del espacio de la forma las distancias tienen que
		# seguir siendo metros o el radio de la capsula no querria decir nada. Las cajas de entrada se
		# escalan a ojo en el editor, asi que esto no es un caso raro.
		var shape_transform := collision.global_transform
		var shape_scale := shape_transform.basis.get_scale()
		var into_shape := Transform3D(shape_transform.basis.orthonormalized(),
				shape_transform.origin).affine_inverse()
		for i in range(steps + 1):
			var point := center + Vector3.UP * lerpf(-half, half, float(i) / float(steps))
			if _point_touches_shape(collision.shape, into_shape * point, shape_scale, capsule.radius):
				return true
	return false

## True si `local` — el punto ya llevado al espacio de la forma, sin la escala aplicada — esta a
## `margin` metros o menos de ella. Cubre las mismas tres formas que sabe dibujar `_mesh_for_shape`;
## cualquier otra no agarra, igual que hoy no se pinta.
func _point_touches_shape(shape: Shape3D, local: Vector3, shape_scale: Vector3, margin: float) -> bool:
	var box := shape as BoxShape3D
	if box != null:
		var half := box.size * 0.5 * shape_scale.abs()
		var closest := Vector3(clampf(local.x, -half.x, half.x), clampf(local.y, -half.y, half.y),
				clampf(local.z, -half.z, half.z))
		return local.distance_to(closest) <= margin
	var cylinder := shape as CylinderShape3D
	if cylinder != null:
		var radius := cylinder.radius * maxf(absf(shape_scale.x), absf(shape_scale.z))
		var radial := Vector2(local.x, local.z).limit_length(radius)
		var half_height := cylinder.height * 0.5 * absf(shape_scale.y)
		var closest := Vector3(radial.x, clampf(local.y, -half_height, half_height), radial.y)
		return local.distance_to(closest) <= margin
	var sphere := shape as SphereShape3D
	if sphere != null:
		var radius := sphere.radius * maxf(absf(shape_scale.x), maxf(absf(shape_scale.y), absf(shape_scale.z)))
		return local.length() <= radius + margin
	return false

## El cuerpo del jugador, para preguntarle a las cajas si lo tocan. Sale del grupo, igual que hace
## `ArmInteractable._update_glow` — `can_interact` recibe una posicion, no el nodo.
func _player_body() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D

## Ademas del cuerpo y las tapas (ver ArmBar), el prisma estira sus CAJAS DE ENTRADA a lo largo del
## eje: alargar la pieza ensancha por donde se entra. Aca el alcance no es el area redonda sino las
## cajas, asi que una pieza mas larga con la caja vieja dejaba medio prisma al que no se llegaba.
##
## El largo sigue al cuerpo (o a `entry_hitbox_length`); `entry_hitbox_width` y `entry_hitbox_height`
## pisan el ancho y el alto de la instancia cuando el nivel lo necesita, y el alto ancla su cara
## interna al prisma. El resto del offset de la caja se queda como lo dejo la escena.
func _apply_bar_length() -> void:
	super()
	_stretch_entry_area(entry_box(entry_area_back))
	_stretch_entry_area(entry_box(entry_area_front))

## Deja TODAS las formas del lado midiendo el largo de hitbox elegido a lo largo del eje. Todas, no solo la
## primera: el test de entrada tambien las mira a todas (ver `_touches_area`), asi que una que no se
## estirara seria un tramo del prisma sin entrada.
func _stretch_entry_area(area: Area3D) -> void:
	if area == null:
		return
	for child in area.get_children():
		var collision := child as CollisionShape3D
		if collision != null and collision.shape != null:
			_stretch_shape_along_bar(collision)

## Estira una forma de entrada hasta que MIDA `bar_length` metros del mundo a lo largo del eje de la
## pieza. Se escribe en global —no en la escala local— para que la cadena de escalas de arriba (la
## pieza estirada desde el nivel, un area con escala propia) ya este contada: lo que importa es
## cuantos metros mide la caja donde el jugador la toca.
##
## Cual de los tres ejes locales de la forma es el del largo se resuelve por ORIENTACION, igual que
## con el mesh, porque las cajas y los cilindros del codo entran rotados distinto.
func _stretch_shape_along_bar(collision: CollisionShape3D) -> void:
	var shape_basis := _entry_shape_global_basis(collision)
	if shape_basis.x.length_squared() < 0.000001 or shape_basis.y.length_squared() < 0.000001 			or shape_basis.z.length_squared() < 0.000001:
		return
	var bar_axis := axis()
	var directions: Array[Vector3] = [shape_basis.x.normalized(), shape_basis.y.normalized(),
			shape_basis.z.normalized()]
	var index := 0
	var best := -1.0
	for i in directions.size():
		var alignment := absf(directions[i].dot(bar_axis))
		if alignment > best:
			best = alignment
			index = i
	var size := _shape_size_along(collision.shape, index)
	if size < 0.0001:
		return
	var stretched := directions[index] * (_entry_length() / size)
	match index:
		0: shape_basis.x = stretched
		1: shape_basis.y = stretched
		_: shape_basis.z = stretched
	collision.global_transform = _apply_entry_cross_section(collision, shape_basis, index)

## La longitud por defecto sigue al cuerpo visible. Cero es deliberado: mantiene compatibles las
## escenas existentes y deja que el nivel separe la hitbox solo cuando lo necesita.
func _entry_length() -> float:
	return entry_hitbox_length if entry_hitbox_length > 0.0 else bar_length

## Reconstruye la base desde el espacio local del `CollisionShape3D`, en vez de reescalar la base
## ya modificada. Asi cambiar largo/ancho varias veces no acumula escala y rotar el prisma conserva
## correctamente la orientacion de sus cajas.
func _entry_shape_global_basis(collision: CollisionShape3D) -> Basis:
	if not _entry_shape_local_bases.has(collision):
		_entry_shape_local_bases[collision] = collision.transform.basis
	var parent := collision.get_parent() as Node3D
	if parent == null:
		return collision.global_basis
	return parent.global_basis * _entry_shape_local_bases[collision]

## Ajusta la seccion transversal de la caja y devuelve su transform final.
##
## El ANCHO va sobre el eje Z local del prisma (la profundidad de entrada/salida del codo) y crece
## simetrico, como cualquier escala.
##
## El ALTO no: la caja crece DESDE EL PRISMA. El borde de adentro queda pegado al eje de la pieza y
## los metros se cuentan desde ahi hacia el lado por el que entra el jugador, asi que el centro cae
## exactamente a media altura del prisma. NO se ancla en la cara propia de la caja: varias entran
## atravesando la pieza (la de EntryBack mide 8.92 con el centro a 3.23, o sea que su cara de abajo
## arranca por DEBAJO del prisma), y anclar ahi hacia cualquiera de los dos lados hace que el alto
## crezca desde un borde que no tiene nada que ver con el codo.
##
## La cuenta sale entera de la posicion del prisma y del alto pedido — no de donde quedo la caja la
## pasada anterior — asi que aplicarla mil veces da siempre lo mismo y no hay deriva posible.
func _apply_entry_cross_section(collision: CollisionShape3D, shape_basis: Basis, length_index: int) -> Transform3D:
	var origin := collision.global_position
	var shape := collision.shape
	var directions: Array[Vector3] = [shape_basis.x.normalized(), shape_basis.y.normalized(),
			shape_basis.z.normalized()]
	var width_axis := global_basis.z.normalized()
	var width_index := -1
	var best := -1.0
	for i in directions.size():
		if i == length_index:
			continue
		var alignment := absf(directions[i].dot(width_axis))
		if alignment > best:
			best = alignment
			width_index = i
	if width_index < 0:
		return Transform3D(shape_basis, origin)
	shape_basis = _resize_shape_axis(shape, shape_basis, directions, width_index, entry_hitbox_width)
	var height_index := 3 - length_index - width_index
	if entry_hitbox_height <= 0.0:
		# Sin alto propio no se escribe metadata: la escena que nunca toco el knob queda intacta. Si
		# alguna vez lo uso, el dato ya esta y la caja vuelve exacto a donde la dejo la escena.
		if collision.has_meta(ENTRY_AUTHORED_POSITION_META):
			origin = _entry_shape_authored_origin(collision)
		return Transform3D(shape_basis, origin)
	if _shape_size_along(shape, height_index) < 0.0001:
		return Transform3D(shape_basis, origin)
	var authored := _entry_shape_authored_origin(collision)
	# Hacia donde se entra: el lado del eje del prisma en el que la escena puso esta caja.
	var out_dir := directions[height_index]
	if (authored - global_position).dot(out_dir) < 0.0:
		out_dir = -out_dir
	# El borde de adentro arranca en el prisma, asi que el centro va a media altura. Lo perpendicular
	# al alto (lo que la caja adelanta y su corrimiento lateral) se respeta como esta en la escena.
	var sideways := authored - global_position
	sideways -= out_dir * sideways.dot(out_dir)
	origin = global_position + sideways + out_dir * (entry_hitbox_height * 0.5)
	shape_basis = _resize_shape_axis(shape, shape_basis, directions, height_index, entry_hitbox_height)
	return Transform3D(shape_basis, origin)

## La posicion GLOBAL que la escena le dio a la forma, sin el corrimiento que le mete el alto.
##
## Se guarda en metadata del NODO y no en un Dictionary del script a proposito: un miembro nuevo de
## un script `@tool` queda en Nil en las instancias que ya estaban vivas hasta recargar la escena, y
## desde ahi todo revienta. La metadata sobrevive la recarga en caliente, se captura una sola vez —de
## los valores autorales, en la primera pasada tras cargar la escena— y despues ya no cambia.
func _entry_shape_authored_origin(collision: CollisionShape3D) -> Vector3:
	if not collision.has_meta(ENTRY_AUTHORED_POSITION_META):
		collision.set_meta(ENTRY_AUTHORED_POSITION_META, collision.position)
	var local: Vector3 = collision.get_meta(ENTRY_AUTHORED_POSITION_META)
	var parent := collision.get_parent() as Node3D
	return parent.global_transform * local if parent != null else local

## Estira el eje `index` de la forma hasta que MIDA `target` metros del mundo, escribiendo sobre la
## base global igual que el largo. `target` en 0 —o una forma que no mide en ese eje— la deja igual.
func _resize_shape_axis(shape: Shape3D, shape_basis: Basis, directions: Array[Vector3],
		index: int, target: float) -> Basis:
	if target <= 0.0:
		return shape_basis
	var size := _shape_size_along(shape, index)
	if size < 0.0001:
		return shape_basis
	var stretched := directions[index] * (target / size)
	match index:
		0: shape_basis.x = stretched
		1: shape_basis.y = stretched
		_: shape_basis.z = stretched
	return shape_basis

## Metros que mide `shape` a lo largo de su propio eje (0 = X, 1 = Y, 2 = Z) SIN contar la escala.
## Son las mismas tres formas que sabe medir el test de entrada (ver `_point_touches_shape`);
## cualquier otra devuelve 0 y no se estira, igual que hoy tampoco se dibuja ni agarra.
static func _shape_size_along(shape: Shape3D, index: int) -> float:
	var box := shape as BoxShape3D
	if box != null:
		if index == 0:
			return box.size.x
		return box.size.y if index == 1 else box.size.z
	var cylinder := shape as CylinderShape3D
	if cylinder != null:
		return cylinder.height if index == 1 else cylinder.radius * 2.0
	var sphere := shape as SphereShape3D
	if sphere != null:
		return sphere.radius * 2.0
	return 0.0

## Pinta cada caja de entrada de su color. En el editor siempre; jugando, solo con
## `show_entry_boxes_in_game` — es una ayuda para tunearlas, no algo que el jugador deba ver.
##
## El mesh cuelga del PROPIO CollisionShape3D, no del Area3D: asi moverlo, rotarlo o escalarlo lo
## arrastra solo, sin reconstruir nada ni tener que escuchar transforms. Lo unico que queda por
## avisar es el TAMANO del shape, y de eso se encarga su senal `changed`.
func _rebuild_entry_boxes() -> void:
	_paint_entry_box(entry_box(entry_area_back), entry_color_back, false)
	_paint_entry_box(entry_box(entry_area_front), entry_color_front, not bidirectional)

## Pinta TODAS las formas del lado, no solo la primera: el test de entrada tambien las mira a todas,
## asi que una que no se pintara seria una caja invisible que igual te agarra.
func _paint_entry_box(area: Area3D, color: Color, hidden: bool) -> void:
	if area == null:
		return
	var material := _preview_material(color, entry_box_alpha)
	for child in area.get_children():
		var collision := child as CollisionShape3D
		if collision == null:
			continue
		var previous := collision.get_node_or_null(NodePath(ENTRY_BOX_PREVIEW_NAME))
		if previous != null:
			previous.free()
		if hidden or collision.disabled or collision.shape == null:
			continue
		if not Engine.is_editor_hint() and not show_entry_boxes_in_game:
			continue
		# Arrastrar un handle de tamano en el editor cambia el Shape3D, no el nodo: sin esto el mesh
		# se queda con la forma vieja hasta reabrir la escena.
		if not collision.shape.changed.is_connected(_queue_entry_boxes_rebuild):
			collision.shape.changed.connect(_queue_entry_boxes_rebuild)
		var mesh := _mesh_for_shape(collision.shape)
		if mesh == null:
			continue
		var preview := MeshInstance3D.new()
		preview.name = ENTRY_BOX_PREVIEW_NAME
		preview.mesh = mesh
		preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		preview.set_surface_override_material(0, material)
		collision.add_child(preview)

## El mesh que calca la forma del shape. Detectar las detecta la fisica (cualquier forma sirve); esto
## es solo el pintado, y cubre caja y esfera. Una capsula funcionaria pero se veria invisible.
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

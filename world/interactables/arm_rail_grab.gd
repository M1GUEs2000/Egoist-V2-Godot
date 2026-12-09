@tool
class_name ArmRailGrab extends ArmInteractable
## Agarre de riel: una manija que cuelga de un carro montado en un riel curvo. El Brazo se engancha a
## la manija, el carro recorre el riel solo y al chocar contra el tope del final te suelta con la
## velocidad que llevabas. Sirve para doblar esquinas de 90 o de 180 grados.
##
## El cuerpo del jugador cuelga con el mismo pendulo que el ArmGrabPoint, pero DESDE DONDE SE ENGANCHO
## (PlayerArmGrab.hang_where_grabbed): no viaja hasta la manija, la cuerda mide lo que medía al
## engancharse y la velocidad de llegada se vuelve vaiven. Agarrarlo DE FRENTE —del lado hacia el que
## va el recorrido— te deja colgado sin que el carro arranque. Lo propio de esta pieza es la FISICA
## del carro y de la varilla:
## - El carro arranca desde quieto y acelera hasta la velocidad que le dio tu llegada.
## - La varilla es un pendulo colgado del carro: se queda atras al arrancar, se abre hacia afuera en la
##   curva, la tironeas con tu peso y se va para adelante en el choque. Con un tope de angulo, porque
##   se mueve poco.
## - Al final el carro CHOCA: rebota contra el tope y se asienta como un resorte amortiguado.
##
## Despues, o se queda donde termino (`stay_at_end`, y el final pasa a ser el inicio) o vuelve solo al
## inicio deslizandose. Mientras se mueve sin nadie, no se puede agarrar.
##
## Geometria, en ejes LOCALES: el riel es horizontal a la altura del nodo y su centro es el origen. Se
## entra por `-X * rail_radius` avanzando hacia -Z (el forward del proyecto); la curva gira hacia +X.
## Con 90 grados se sale hacia +X, con 180 hacia +Z. `mirrored` la espeja para doblar al otro lado.
## Con `entry_straight` el riel arranca `entry_straight_length` metros antes, en recta sobre +Z, y
## recien despues dobla: el lado de la entrada se lee desde lejos.
##
## Toda la pieza se arma por codigo como hijos internos: la trayectoria y la malla salen de los mismos
## knobs y nunca se desincronizan. La manija es la del modelo de Blender (`Agarre Curva.blend`),
## reconstruida como torno desde su perfil.

enum Turn { NINETY, HALF_TURN }
## HOLD: colgado sin viaje, por haberlo agarrado de frente.
enum State { IDLE, RIDE, SETTLE, WAIT, RETURN, HOLD }

## Metros que el jugador tiene que estar por DELANTE de la manija (hacia donde va el recorrido) para
## que el agarre cuente como de frente. Justo debajo sigue arrancando.
const CONTRARY_MARGIN := 0.1

## Cuanto dobla el riel.
@export var turn := Turn.HALF_TURN:
	set(value):
		turn = value
		_rebuild()
## Al terminar el recorrido el carro se QUEDA en el final, y el proximo agarre recorre el riel de
## vuelta. Apagado, vuelve solo al inicio despues de cada viaje.
@export var stay_at_end := false
## Espeja la curva: dobla hacia -X en vez de hacia +X.
@export var mirrored := false:
	set(value):
		mirrored = value
		_rebuild()

@export_group("Forma")
## Agrega un tramo RECTO antes de la curva, del lado de la entrada: marca por donde se entra.
@export var entry_straight := true:
	set(value):
		entry_straight = value
		_rebuild()
## Largo de ese tramo recto, en metros.
@export_range(0.5, 20.0, 0.05) var entry_straight_length := 3.0:
	set(value):
		entry_straight_length = value
		_rebuild()
## Radio de la curva del riel, en metros.
@export_range(0.5, 30.0, 0.05) var rail_radius := 3.0:
	set(value):
		rail_radius = value
		_rebuild()
## Grosor del riel (su seccion es cuadrada). El carro y los topes se dimensionan con el.
@export_range(0.05, 1.0, 0.01) var rail_thickness := 0.22:
	set(value):
		rail_thickness = value
		_rebuild()
## Largo de la varilla entre el carro y la manija.
@export_range(0.2, 6.0, 0.05) var rod_length := 1.5:
	set(value):
		rod_length = value
		_rebuild()
## Tamaño de la manija respecto del modelo de Blender (que mide 0.64 m de ancho).
@export_range(0.2, 4.0, 0.05) var handle_scale := 2.0:
	set(value):
		handle_scale = value
		_rebuild()

@export_group("Cuelgue")
## No se viaja hasta la manija: te quedas colgado a la distancia desde la que te enganchaste. Estos
## son los topes de ese largo — mas cerca que el minimo el cuerpo se meteria en la manija.
@export var min_rope_length := 1.3
@export var max_rope_length := 8.0
## El pendulo del cuerpo bajo la manija; mismos knobs que el ArmGrabPoint. El damping es mas bajo
## que el del grab point para que el vaiven de la llegada se lea.
@export_range(0.0, 60.0, 0.1) var swing_stiffness := 14.0
@export_range(0.0, 6.0, 0.05) var swing_inertia := 1.0
@export_range(0.0, 20.0, 0.1) var swing_damping := 1.5

@export_group("Recorrido")
## Rango de velocidades de LLEGADA: llegar a `entry_speed_min` o menos da el viaje lento, llegar a
## `entry_speed_max` o mas el rapido.
@export var entry_speed_min := 4.0
@export var entry_speed_max := 18.0
## Velocidad de crucero del carro para la llegada mas lenta y la mas rapida, m/s.
@export var ride_speed_min := 7.0
@export var ride_speed_max := 16.0
## Cuanto tarda en llegar a esa velocidad desde quieto, m/s². Bajo = arranque pesado.
@export var ride_acceleration := 28.0

@export_group("Salida")
## La velocidad del cuerpo al soltarse, multiplicada. 1 = sales exactamente a lo que ibas.
@export_range(0.0, 3.0, 0.05) var exit_speed_scale := 1.0
## Al salir por el choque o por soltar L1 la salida sube siempre: el angulo sobre el horizonte va del
## minimo (saliendo a `ride_speed_min` o menos) al maximo (a `ride_speed_max` o mas). Saltar lo ignora:
## la vertical la pone el salto.
@export_range(0.0, 89.0, 0.5) var exit_angle_min_degrees := 20.0
@export_range(0.0, 89.0, 0.5) var exit_angle_max_degrees := 35.0

@export_group("Camara")
## Durante el viaje manda una CAMARA PROPIA del riel, no la del jugador: un hijo `Camera3D` de la
## escena, `Camera90` para el de 90 y `Camera180` para la U. Siempre gira para mirarte; al soltarte
## se vuelve a la camara del jugador. Colgado de frente (sin viaje) no cambia.
##
## Quieta o RECORRIENDO: si la camara tiene un hermano `<nombre>Start` (`Camera180Start`), arranca
## en la pose de ese nodo y viaja hasta la suya por un arco AFUERA del riel, alrededor del centro de
## la curva, al paso del carro: en la recta de entrada espera en el inicio, y llega cuando el carro
## termina la curva. Sin `Start`, se queda donde esta.
##
## Se acomodan en la escena del riel (con su Preview), sin espejar y para el viaje de ida: un riel
## `mirrored` las espeja solo, y el viaje de vuelta (`stay_at_end`) las refleja al otro lado de la
## curva. El lente (fov) tambien es el de cada una. Ver `_start_ride_camera`.
##
## Altura sobre tus pies a la que mira la camara del riel.
@export_range(0.0, 3.0, 0.05) var camera_look_height := 1.5
## Entrar a la camara del riel es un CORTE; salir no: al soltarte se desliza hasta la del jugador en
## este tiempo y recien ahi le pasa el mando. La del jugador ya espera con el MISMO angulo que tenia
## la del riel (`_match_player_camera`). 0 = corte tambien al salir.
@export_range(0.0, 1.0, 0.05) var camera_exit_slide_seconds := 0.4
## Solo con el deslizamiento en 0 (o sin camara del riel): al volver a la camara del jugador, esta
## queda detras de tu salida, abierta hacia AFUERA de la curva este tanto. 0 = justo detras; 90 = de
## costado, perpendicular al riel.
@export_range(0.0, 90.0, 1.0) var camera_side_offset_degrees := 70.0
## Lo que tarda en girar hasta ese encuadre de salida.
@export_range(0.0, 2.0, 0.05) var camera_turn_seconds := 0.35

@export_group("Choque")
## Cuanto rebota el carro contra el tope: 0 = se clava, 1 = rebota con toda su velocidad.
@export_range(0.0, 1.0, 0.01) var crash_restitution := 0.3
## El resorte que lo devuelve contra el tope despues del rebote, y cuanto se apaga.
@export var crash_stiffness := 140.0
@export var crash_damping := 12.0
## Segundos que dura el asentamiento antes de quedar quieto.
@export var settle_time := 0.5

@export_group("Regreso")
## Segundos quieto en el final antes de volver (solo con `stay_at_end` apagado).
@export var return_delay := 0.5
## Velocidad y aceleracion del carro volviendo solo al inicio.
@export var return_speed := 5.0
@export var return_acceleration := 10.0

@export_group("Varilla")
## Cuanto tira la gravedad de la varilla hacia abajo. Alto = casi no se mueve.
@export var rod_gravity := 30.0
## Cuanto se apagan sus oscilaciones.
@export var rod_damping := 5.0
## Angulo maximo contra la vertical: se mueve, pero poco.
@export_range(0.0, 80.0, 0.5) var rod_max_angle_degrees := 28.0
## Cuanto le llega de la inercia del carro: 1 = fisica real, que en la curva la deja pegada al tope
## (la centrifuga de un riel de 3 m a 11 m/s ya le gana a la gravedad). Mas bajo = se mueve menos.
@export_range(0.0, 1.0, 0.01) var rod_inertia := 0.3
## Cuanto la inclina el peso del jugador colgado hacia donde el cuerpo se mece.
@export var rider_pull := 8.0
## El tiron al engancharse, hacia donde estaba el jugador.
@export var grab_tug := 3.0

## Perfil de la manija de `Agarre Curva.blend`: (radio, altura) de arriba hacia abajo, con la union
## a la varilla en y = 0. Se gira como torno de `HANDLE_SIDES` lados, igual que el modelo.
const HANDLE_PROFILE: Array[Vector2] = [
	Vector2(0.0, 0.0), Vector2(0.05, 0.0), Vector2(0.091, -0.08), Vector2(0.2, -0.12),
	Vector2(0.32, -0.14), Vector2(0.32, -0.18), Vector2(0.238, -0.23), Vector2(0.238, -0.26),
	Vector2(0.1, -0.31), Vector2(0.0, -0.41),
]
const HANDLE_SIDES := 12
## Donde se agarra la mano, en el perfil de la manija: el medio del disco.
const HANDLE_GRIP_Y := -0.2
## Grados de riel por tramo de la malla.
const RAIL_STEP_DEGREES := 6.0

var _state := State.IDLE
## Metros recorridos desde el inicio del riel, y velocidad del carro a lo largo de el (con signo).
var _s := 0.0
var _speed := 0.0
## Extremo en el que espera quieto (0 = inicio, 1 = final) y extremo al que va o en el que choco.
var _rest_end := 0
var _target_end := 1
var _timer := 0.0
var _ride_speed := 0.0
var _rider: Player
## Direccion de la varilla, del carro a la manija, y su velocidad de giro.
var _rod_dir := Vector3.DOWN
var _rod_velocity := Vector3.ZERO
var _carriage_previous_velocity := Vector3.ZERO
## La camara del riel que manda durante el viaje, su transform de la escena (se devuelve al
## terminar) y la camara a la que se vuelve.
var _ride_camera: Camera3D
var _ride_camera_home := Transform3D.IDENTITY
var _return_camera: Camera3D
## De donde a donde viaja la camara del riel en este viaje, en ejes locales y ya espejado/reflejado.
## Iguales si la camara no recorre.
var _ride_camera_from := Vector3.ZERO
var _ride_camera_to := Vector3.ZERO
## El lente de la camara del riel en la escena: el deslizamiento de salida lo lleva al del jugador.
var _ride_camera_fov := 75.0
## Segundos del deslizamiento de salida (negativo = no se esta deslizando) y desde donde arranco.
var _slide_elapsed := -1.0
var _slide_from := Transform3D.IDENTITY

var _rail: MeshInstance3D
var _carriage: MeshInstance3D
var _rod: MeshInstance3D
var _stops: Array[MeshInstance3D] = []
var _grip: Marker3D

func _ready() -> void:
	_build_nodes()
	super._ready()
	_rebuild()
	if Engine.is_editor_hint():
		return
	# Antes que el Player: el cuelgue lee la manija ya movida este frame.
	process_physics_priority = -10

## Solo se agarra quieto en un extremo y sin nadie colgado: mientras viaja o vuelve no hay manija
## que ofrecer.
func can_interact() -> bool:
	return super.can_interact() and _state == State.IDLE and _rider == null

func interact(by: Node) -> bool:
	if _state != State.IDLE or _rider != null or not super.interact(by):
		return false
	var player := by as Player
	if player == null:
		return true
	_rider = player
	var offset := player.global_position - _grip.global_position
	offset.y = 0.0
	# El tiron de engancharse: la manija se va un poco hacia donde estaba el jugador.
	if offset.length_squared() > 0.0001:
		_rod_velocity += offset.normalized() * grab_tug
	if not player.arm_grab.released.is_connected(_on_rider_released):
		player.arm_grab.released.connect(_on_rider_released)
	# Engancharse del lado hacia el que va el recorrido es agarrarlo de frente: te quedas colgado y
	# el carro no arranca. Solo te lleva si lo tomas desde atras.
	if offset.dot(_travel_direction()) > CONTRARY_MARGIN:
		_state = State.HOLD
	else:
		var ratio := 0.0
		if entry_speed_max > entry_speed_min:
			ratio = clampf(inverse_lerp(entry_speed_min, entry_speed_max,
					player.velocity.length()), 0.0, 1.0)
		_ride_speed = lerpf(ride_speed_min, ride_speed_max, ratio)
		_target_end = 1 - _rest_end
		_speed = 0.0
		_state = State.RIDE
		_start_ride_camera()
	player.arm_grab.hang_where_grabbed(self, _grip, min_rope_length, max_rope_length,
			swing_stiffness, swing_inertia, swing_damping)
	return true

## Como sale el cuerpo que se suelta en pleno viaje. La salida la CONTROLA el riel, no el vaiven: va
## por la tangente del riel en el punto del carro —al chocar, exactamente la salida de 90 o de 180—
## con la velocidad del carro, levantada entre `exit_angle_min_degrees` y `exit_angle_max_degrees`
## segun lo rapido que iba. Saltando solo cuenta el momentum horizontal.
##
## Sin viaje (colgado de frente, o el carro ya quieto) no hay recorrido que imponer: sale con lo que
## traia el cuerpo, `carried`.
func exit_velocity(carried: Vector3, jumping: bool) -> Vector3:
	if _state != State.RIDE or absf(_speed) < 0.01:
		var own := carried * exit_speed_scale
		return Vector3(own.x, 0.0, own.z) if jumping else own
	var direction := _travel_heading()
	var speed := absf(_speed) * exit_speed_scale
	if jumping:
		return direction * speed
	var ratio := 0.0
	if ride_speed_max > ride_speed_min:
		ratio = clampf(inverse_lerp(ride_speed_min, ride_speed_max, absf(_speed)), 0.0, 1.0)
	var angle := deg_to_rad(lerpf(exit_angle_min_degrees, exit_angle_max_degrees, ratio))
	return direction * cos(angle) * speed + Vector3.UP * sin(angle) * speed

## Hacia el centro de la curva desde el punto del carro, horizontal. En el tramo recto, hacia el lado
## al que va a doblar.
func _inward() -> Vector3:
	var inward := global_basis * _path_inward(_s)
	inward.y = 0.0
	return inward.normalized()

## Hacia donde MIRA la camara en el punto del carro: tu rumbo, girado `camera_side_offset_degrees`
## hacia el centro de la curva. Mirar hacia adentro es estar parada AFUERA: detras tuyo y abierta
## hacia el lado de afuera de la curva.
func _camera_facing() -> Vector3:
	var angle := deg_to_rad(camera_side_offset_degrees)
	return _travel_heading() * cos(angle) + _inward() * sin(angle)

## Al arrancar el viaje pasa a mandar la camara del riel de este tipo de curva. Sus poses se toman de
## la escena —espejadas si el riel lo esta, y reflejadas al otro lado de la curva si el viaje es de
## vuelta— y desde ahi la mueve solo el carro (`_place_ride_camera`).
func _start_ride_camera() -> void:
	var camera := get_node_or_null(^"Camera180" if turn == Turn.HALF_TURN else ^"Camera90") as Camera3D
	if camera == null or _rider == null:
		return
	_end_ride_camera()
	_return_camera = get_viewport().get_camera_3d()
	_ride_camera = camera
	_ride_camera_home = camera.transform
	_ride_camera_fov = camera.fov
	_ride_camera_to = _ride_point(camera.position)
	_ride_camera_from = _ride_camera_to
	var start := get_node_or_null(NodePath(String(camera.name) + "Start")) as Node3D
	if start != null:
		_ride_camera_from = _ride_point(start.position)
	_place_ride_camera()
	_show_camera(camera)

## Una posicion de camara de la escena llevada a este viaje. El reflejo del viaje de vuelta cambia la
## entrada por la salida, en ejes sin espejar: la U es simetrica respecto de X = 0 (x -> -x) y la de
## 90 respecto de su bisectriz (x <-> z). Despues se espeja si el riel lo esta.
func _ride_point(point: Vector3) -> Vector3:
	if _target_end == 0:
		point = Vector3(-point.x, point.y, point.z) if turn == Turn.HALF_TURN \
				else Vector3(point.z, point.y, point.x)
	if mirrored:
		point.x = -point.x
	return point

## La camara del riel en su lugar segun por donde va el carro, mirandote. Recorriendo, avanza por la
## curva al mismo paso que el carro: quieta en la recta de entrada, llega al terminar la curva.
func _place_ride_camera() -> void:
	if _ride_camera == null:
		return
	var progress := clampf((_s - _straight_length()) / (rail_radius * _sweep()), 0.0, 1.0)
	if _target_end == 0:
		progress = 1.0 - progress
	_ride_camera.position = _arc_lerp(_ride_camera_from, _ride_camera_to, progress)
	_aim_ride_camera()

## Entre dos posiciones de camara por un arco alrededor del centro de la curva (el origen del riel),
## girando HACIA DONDE VA EL CARRO —asi pasa por afuera de la curva y no la cruza por adentro—.
## Radio y altura se interpolan derecho.
func _arc_lerp(from: Vector3, to: Vector3, weight: float) -> Vector3:
	if from.is_equal_approx(to):
		return from
	var angle_from := _rail_angle(from)
	var angle_to := _rail_angle(to)
	# En el angulo del riel la ida siempre suma (con o sin espejo) y la vuelta resta.
	var sweep := fposmod(angle_to - angle_from, TAU) if _target_end == 1 \
			else -fposmod(angle_from - angle_to, TAU)
	var radius := lerpf(Vector2(from.x, from.z).length(), Vector2(to.x, to.z).length(), weight)
	var point := _local_point(angle_from + sweep * weight) * (radius / rail_radius)
	point.y = lerpf(from.y, to.y, weight)
	return point

## El angulo de una posicion alrededor del centro de la curva, medido como el de `_local_point`.
func _rail_angle(point: Vector3) -> float:
	return atan2(-point.z, -point.x * _side())

## La camara del riel mira tu punto de mira. Va en fisica, el mismo paso en el que te mueve el carro.
func _aim_ride_camera() -> void:
	if _ride_camera == null or not is_instance_valid(_rider):
		return
	var look := _rider.global_position + Vector3.UP * camera_look_height
	var to_look := look - _ride_camera.global_position
	if to_look.length_squared() > 0.0001 and absf(to_look.normalized().y) < 0.999:
		_ride_camera.look_at(look, Vector3.UP)

## Vuelve a la camara del jugador y deja la del riel como estaba en la escena.
## Con `slide` no corta: la camara del riel se DESLIZA hasta la del jugador en
## `camera_exit_slide_seconds` y recien ahi le pasa el mando (`_slide_ride_camera`). Sin `slide` —un
## viaje nuevo que arranca encima de un deslizamiento— corta en el acto.
func _end_ride_camera(slide := false) -> void:
	if _ride_camera == null:
		return
	if slide and camera_exit_slide_seconds > 0.0 and is_instance_valid(_return_camera):
		_slide_elapsed = 0.0
		_slide_from = _ride_camera.global_transform
		return
	if is_instance_valid(_return_camera):
		_show_camera(_return_camera)
	else:
		_ride_camera.current = false
	_ride_camera.transform = _ride_camera_home
	_ride_camera.fov = _ride_camera_fov
	_ride_camera = null
	_return_camera = null
	_slide_elapsed = -1.0

## El deslizamiento de salida: de donde estaba la camara del riel al soltarte hasta donde esta AHORA
## la del jugador —que se sigue moviendo detras tuyo—, con entrada y salida suaves; posicion, giro y
## lente. Al llegar, manda la del jugador y la del riel vuelve a su lugar de la escena.
func _slide_ride_camera(delta: float) -> void:
	_slide_elapsed += delta
	if not is_instance_valid(_return_camera):
		_end_ride_camera()
		return
	var weight := clampf(_slide_elapsed / camera_exit_slide_seconds, 0.0, 1.0)
	if weight >= 1.0:
		_end_ride_camera()
		return
	weight = smoothstep(0.0, 1.0, weight)
	var target := _return_camera.global_transform
	var turn_to := _slide_from.basis.get_rotation_quaternion().slerp(
			target.basis.get_rotation_quaternion(), weight)
	_ride_camera.global_transform = Transform3D(Basis(turn_to),
			_slide_from.origin.lerp(target.origin, weight))
	_ride_camera.fov = lerpf(_ride_camera_fov, _return_camera.fov, weight)

## Pone a dibujar `camera`. Con el pixelado la que dibuja es la del SubViewport, que copia a su
## FUENTE: hay que cambiarle la fuente (igual que StylizedCameraSwitch), que ademas deja `current`
## a la nueva en el viewport raiz — los VFX la buscan ahi. Sin pixelado, alcanza con `current`.
func _show_camera(camera: Camera3D) -> void:
	var output := get_tree().get_first_node_in_group("camera_output")
	if output != null and output.has_method(&"set_source_camera"):
		output.call(&"set_source_camera", camera)
	else:
		camera.make_current()

## Al volver a la camara del jugador, esta ya gira hacia detras de tu salida, en `camera_turn_seconds`.
## Mientras mandaba la del riel, la del jugador te siguio por detras: no viene corriendo de lejos.
func _camera_to_exit() -> void:
	var camera_rig := get_tree().get_first_node_in_group("camera_rig") as CameraRig
	if camera_rig != null:
		camera_rig.snap_behind(_camera_facing(), 0.0, camera_turn_seconds)

## Rumbo horizontal del carro ahora: la tangente del riel en su punto, hacia donde avanza.
func _travel_heading() -> Vector3:
	var direction := global_basis * _path_tangent(_s)
	if _speed < 0.0 or (_speed == 0.0 and _target_end == 0):
		direction = -direction
	direction.y = 0.0
	return direction.normalized()

## Hacia donde arrancaria el carro desde el extremo en el que espera, en mundo y horizontal.
func _travel_direction() -> Vector3:
	var local := _path_tangent(0.0) if _rest_end == 0 else -_path_tangent(_rail_length())
	var direction := global_basis * local
	direction.y = 0.0
	return direction.normalized()

## Al soltarte en pleno viaje —choque, L1, salto, dash o golpe— la camara se asienta en tu salida.
func _on_rider_released(point: Node3D) -> void:
	if point != self:
		return
	_rider = null
	var matched := _match_player_camera()
	_end_ride_camera(true)
	if _state == State.HOLD:
		_state = State.IDLE
	elif _state == State.RIDE and absf(_speed) > 0.01 and not matched:
		_camera_to_exit()

## Si la camara del riel se va a deslizar a la del jugador, la del jugador se planta YA detras tuyo
## mirando hacia donde miraba la del riel —mismo angulo— y en su lugar, sin viaje amortiguado: el
## deslizamiento llega a un encuadre quieto y el pase de mando no se nota. Devuelve si lo hizo.
func _match_player_camera() -> bool:
	if _ride_camera == null or camera_exit_slide_seconds <= 0.0:
		return false
	var camera_rig := get_tree().get_first_node_in_group("camera_rig") as CameraRig
	if camera_rig == null:
		return false
	camera_rig.snap_behind(-_ride_camera.global_basis.z, 0.0, 0.0)
	camera_rig.snap_position()
	return true

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or delta <= 0.0:
		return
	if _slide_elapsed >= 0.0:
		# Como el CameraRig, al que va a parar: la camara lenta no lo estira.
		_slide_ride_camera(World.unscaled_delta(delta))
	match _state:
		State.RIDE, State.RETURN:
			_drive(delta)
			if _state == State.RIDE and _slide_elapsed < 0.0:
				_place_ride_camera()
		State.SETTLE:
			_settle(delta)
		State.WAIT:
			_timer -= delta
			if _timer <= 0.0:
				_target_end = 0
				_speed = 0.0
				_state = State.RETURN
	_place(delta)

## El carro va hacia `_target_end` con su motor: acelera hasta la velocidad del viaje o del regreso.
## El jugador que suelta a mitad no lo frena — el carro termina el recorrido solo.
func _drive(delta: float) -> void:
	var direction := 1.0 if _target_end == 1 else -1.0
	var top := _ride_speed if _state == State.RIDE else return_speed
	var acceleration := ride_acceleration if _state == State.RIDE else return_acceleration
	_speed = move_toward(_speed, top * direction, acceleration * delta)
	_s += _speed * delta
	var end := _end_s(_target_end)
	if (_s - end) * direction >= 0.0:
		_s = end
		_crash()

## Llego al tope: suelta al jugador con lo que llevaba y rebota.
func _crash() -> void:
	if _rider != null:
		var rider := _rider
		_rider = null
		rider.arm_grab.release_carried(self)
	_speed = -_speed * crash_restitution
	_flash_until = World.now() + flash_duration
	_timer = settle_time
	_state = State.SETTLE

## Resorte amortiguado contra el tope: el rebote se aleja, vuelve, vuelve a golpear y se apaga.
func _settle(delta: float) -> void:
	var end := _end_s(_target_end)
	_speed += (-crash_stiffness * (_s - end) - crash_damping * _speed) * delta
	_s += _speed * delta
	var inward := -1.0 if _target_end == 1 else 1.0
	if (_s - end) * inward < 0.0:
		# Contra el tope: no se atraviesa, se rebota.
		_s = end
		_speed = -_speed * crash_restitution
	_timer -= delta
	if _timer > 0.0:
		return
	_s = end
	_speed = 0.0
	if stay_at_end or _target_end == 0:
		_rest_end = _target_end
		_state = State.IDLE
	else:
		_timer = return_delay
		_state = State.WAIT

func _end_s(end: int) -> float:
	return _rail_length() if end == 1 else 0.0

func _sweep() -> float:
	return PI if turn == Turn.HALF_TURN else PI * 0.5

func _straight_length() -> float:
	return entry_straight_length if entry_straight else 0.0

func _rail_length() -> float:
	return _straight_length() + rail_radius * _sweep()

func _side() -> float:
	return -1.0 if mirrored else 1.0

## Si a `s` metros del inicio el riel todavia es el tramo recto. Antes del inicio (s < 0, la punta
## de la malla) sigue siendo recta si hay tramo recto, y curva si no.
func _on_straight(s: float) -> bool:
	return entry_straight and s < _straight_length()

## Punto del riel a `s` metros del inicio, en ejes locales. El tramo recto llega al inicio de la curva
## desde +Z.
func _path_point(s: float) -> Vector3:
	var straight := _straight_length()
	if _on_straight(s):
		return _local_point(0.0) + Vector3.BACK * (straight - s)
	return _local_point((s - straight) / rail_radius)

## Tangente del riel hacia el final, a `s` metros del inicio, en ejes locales.
func _path_tangent(s: float) -> Vector3:
	if _on_straight(s):
		return _local_tangent(0.0)
	return _local_tangent((s - _straight_length()) / rail_radius)

## Hacia el centro de la curva a `s` metros del inicio, en ejes locales. En el tramo recto, el mismo
## lado que al empezar la curva.
func _path_inward(s: float) -> Vector3:
	var point := _local_point(0.0) if _on_straight(s) else _path_point(s)
	return -Vector3(point.x, 0.0, point.z).normalized()

## Punto del arco a `angle` radianes de su inicio, en ejes locales.
func _local_point(angle: float) -> Vector3:
	return Vector3(-cos(angle) * rail_radius * _side(), 0.0, -sin(angle) * rail_radius)

## Tangente del arco hacia el final, en ejes locales.
func _local_tangent(angle: float) -> Vector3:
	return Vector3(sin(angle) * _side(), 0.0, -cos(angle))

## Carro, varilla y manija en su lugar. Fuera del editor la varilla corre su pendulo.
func _place(delta: float) -> void:
	var tangent := (global_basis * _path_tangent(_s)).normalized()
	var carriage := global_transform * _path_point(_s)
	if delta > 0.0:
		_swing_rod(delta, tangent * _speed)
	_carriage.global_transform = Transform3D(
			Basis.looking_at(tangent, Vector3.UP).scaled_local(
					Vector3(1.8, 1.6, 2.4) * rail_thickness), carriage)
	var rod_end := carriage + _rod_dir * rod_length
	var up := -_rod_dir
	_rod.global_transform = Transform3D(_basis_along(up).scaled_local(
			Vector3(rail_thickness * 0.25, rod_length, rail_thickness * 0.25)),
			carriage.lerp(rod_end, 0.5))
	_body.global_transform = Transform3D(
			_basis_along(up, tangent).scaled_local(Vector3.ONE * handle_scale), rod_end)

## El pendulo de la varilla. Tres cosas la mueven: la gravedad, la inercia del carro (se queda atras
## al arrancar, se abre hacia afuera en la curva y se va para adelante en el choque) y el peso del
## jugador, que la inclina hacia donde se mece el cuerpo.
func _swing_rod(delta: float, carriage_velocity: Vector3) -> void:
	var carriage_acceleration := (carriage_velocity - _carriage_previous_velocity) / delta
	_carriage_previous_velocity = carriage_velocity
	var acceleration := (Vector3.DOWN * rod_gravity - carriage_acceleration * rod_inertia) / rod_length
	if _rider != null:
		var to_rider := _rider.global_position - _grip.global_position
		if to_rider.length_squared() > 0.0001:
			acceleration += (to_rider.normalized() - Vector3.DOWN) * rider_pull
	acceleration -= _rod_velocity * rod_damping
	_rod_velocity += acceleration * delta
	_rod_velocity -= _rod_dir * _rod_velocity.dot(_rod_dir)
	var swung := (_rod_dir + _rod_velocity * delta).normalized()
	var max_angle := deg_to_rad(rod_max_angle_degrees)
	var angle := swung.angle_to(Vector3.DOWN)
	if angle > max_angle:
		# Tope: la varilla no pasa de ahi y pierde lo que empujaba hacia afuera.
		swung = Vector3.DOWN.slerp(swung, max_angle / angle).normalized()
		var outward := swung - Vector3.DOWN * swung.dot(Vector3.DOWN)
		if outward.length_squared() > 0.0001:
			outward = outward.normalized()
			_rod_velocity -= outward * maxf(0.0, _rod_velocity.dot(outward))
	_rod_dir = swung

## Base con +Y a lo largo de `axis`. `forward` orienta la vuelta alrededor de ese eje.
static func _basis_along(axis: Vector3, forward := Vector3.FORWARD) -> Basis:
	var y := axis.normalized()
	var reference := forward if absf(forward.normalized().dot(y)) < 0.95 else Vector3.RIGHT
	var x := reference.cross(y).normalized()
	return Basis(x, y, x.cross(y))

# --- Armado -------------------------------------------------------------------------------------

## Crea las piezas como hijos INTERNOS: no se guardan en la escena ni en los niveles que la usan,
## asi que cambiar un knob nunca deja mallas viejas serializadas.
func _build_nodes() -> void:
	_rail = _internal_mesh("Rail")
	_carriage = _internal_mesh("Carriage")
	_carriage.mesh = BoxMesh.new()
	_rod = _internal_mesh("Rod")
	var rod_mesh := CylinderMesh.new()
	rod_mesh.top_radius = 0.5
	rod_mesh.bottom_radius = 0.5
	rod_mesh.height = 1.0
	rod_mesh.radial_segments = 8
	rod_mesh.rings = 1
	_rod.mesh = rod_mesh
	var stop_material := StandardMaterial3D.new()
	stop_material.albedo_color = Color(0.04, 0.04, 0.05)
	stop_material.roughness = 0.4
	for index in 2:
		var stop := _internal_mesh("Stop%d" % index)
		stop.mesh = BoxMesh.new()
		stop.material_override = stop_material
		_stops.append(stop)
	_body = _internal_mesh("Body")
	_body.mesh = _handle_mesh()
	_grip = Marker3D.new()
	_grip.name = "GrabPoint"
	_grip.position = Vector3(0.0, HANDLE_GRIP_Y, 0.0)
	_body.add_child(_grip)

func _internal_mesh(node_name: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	add_child(node, false, Node.INTERNAL_MODE_FRONT)
	return node

## Rehace el riel y los topes con los knobs actuales y deja el carro quieto en el inicio.
func _rebuild() -> void:
	if not is_node_ready():
		return
	_rail.mesh = _rail_mesh()
	var shared := _body.get_surface_override_material(0)
	for node: MeshInstance3D in [_rail, _carriage, _rod]:
		node.material_override = shared
	for index in 2:
		var s := 0.0 if index == 0 else _rail_length()
		var outward := _path_tangent(s) * (-1.0 if index == 0 else 1.0)
		var at := _path_point(s) + outward * rail_thickness * 2.0
		_stops[index].transform = Transform3D(
				Basis.looking_at(outward, Vector3.UP).scaled_local(Vector3.ONE * rail_thickness * 1.8),
				at)
	_state = State.IDLE
	_rest_end = 0
	_s = 0.0
	_speed = 0.0
	_rod_dir = Vector3.DOWN
	_rod_velocity = Vector3.ZERO
	_place(0.0)

## El riel: una seccion cuadrada barrida por el recorrido, un poco mas larga para que el carro nunca
## asome por la punta y los topes queden montados. El tramo recto es un solo segmento.
func _rail_mesh() -> ArrayMesh:
	var extra := rail_thickness * 2.0
	var samples: Array[float] = []
	var arc_from := -extra
	if entry_straight:
		samples.append(-extra)
		arc_from = _straight_length()
	var arc_to := _rail_length() + extra
	var steps := maxi(2, ceili(rad_to_deg((arc_to - arc_from) / rail_radius) / RAIL_STEP_DEGREES))
	for step in steps + 1:
		samples.append(lerpf(arc_from, arc_to, float(step) / steps))
	var half := rail_thickness * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var previous: Array[Vector3] = []
	var previous_center := Vector3.ZERO
	for s: float in samples:
		var center := _path_point(s)
		var radial := -_path_inward(s)
		var ring: Array[Vector3] = [
			center + radial * half + Vector3.UP * half, center - radial * half + Vector3.UP * half,
			center - radial * half - Vector3.UP * half, center + radial * half - Vector3.UP * half,
		]
		if not previous.is_empty():
			# La normal se mide desde el medio del segmento: el tramo recto es uno solo y largo.
			var segment_center := (center + previous_center) * 0.5
			for side in 4:
				var next := (side + 1) % 4
				var mid := (ring[side] + ring[next] + previous[side] + previous[next]) * 0.25
				_quad(st, previous[side], previous[next], ring[next], ring[side], mid - segment_center)
		else:
			_quad(st, ring[0], ring[1], ring[2], ring[3], -_path_tangent(s))
		previous = ring
		previous_center = center
	_quad(st, previous[0], previous[1], previous[2], previous[3], _path_tangent(arc_to))
	return st.commit()

## La manija del modelo: el perfil `HANDLE_PROFILE` girado en torno a Y, con caras planas.
static func _handle_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in HANDLE_PROFILE.size() - 1:
		var top := HANDLE_PROFILE[index]
		var bottom := HANDLE_PROFILE[index + 1]
		for side in HANDLE_SIDES:
			var a0 := TAU * side / HANDLE_SIDES
			var a1 := TAU * (side + 1) / HANDLE_SIDES
			var mid_angle := (a0 + a1) * 0.5
			# Normal de la cara: la del perfil (de arriba hacia abajo, hacia afuera) girada al medio.
			var tangent := bottom - top
			var normal := Vector3(-tangent.y * cos(mid_angle), tangent.x, -tangent.y * sin(mid_angle))
			_quad(st, _lathe(top, a0), _lathe(top, a1), _lathe(bottom, a1), _lathe(bottom, a0), normal)
	return st.commit()

static func _lathe(profile: Vector2, angle: float) -> Vector3:
	return Vector3(cos(angle) * profile.x, profile.y, sin(angle) * profile.x)

## Un cuadrilatero con normal plana. El orden de los vertices se corrige contra `normal`, asi la cara
## mira siempre hacia afuera (Godot toma como frente el giro horario).
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		normal: Vector3) -> void:
	var n := normal.normalized()
	var face := (b - a).cross(c - a)
	if face.length_squared() < 1e-10:
		face = (c - a).cross(d - a)
	if face.dot(n) > 0.0:
		# Antihorario visto desde afuera: se invierte para que quede horario.
		var swap := b
		b = d
		d = swap
	st.set_normal(n)
	for vertex: Vector3 in [a, b, c, a, c, d]:
		st.add_vertex(vertex)

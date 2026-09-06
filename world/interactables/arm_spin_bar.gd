@tool
class_name ArmSpinBar extends ArmBar
## Tubo de PUNTAS NEGRAS: las vueltas de gimnasta. Te agarras del largo con el Brazo y el tubo se
## comporta como un COLUMPIO.
##
## El giro arranca a la velocidad que le dio tu llegada (ver ArmBar) y sobre el actuan tres cosas:
## el rozamiento, que lo apaga de a poco; la gravedad, que frena la subida y acelera la bajada hasta
## dejarte colgando del punto mas bajo; y TU STICK, que bombea o frena. Empujar hacia donde vas
## levanta el giro, empujar al reves lo frena y, si insistis, lo da vuelta — asi que desde colgado se
## vuelve a levantar bombeando adelante y atras, como un columpio de verdad.
##
## `min_spins` son vueltas garantizadas: hasta cumplirlas ni el rozamiento ni la gravedad pueden
## frenarte por debajo de `spin_speed_min`.
##
## EL TUBO SE SOSTIENE CON EL BOTON: mientras mantengas L1 seguis girando, y soltarlo te larga por la
## tangente. Estar en el tubo es sostener la cuerda, no quedarse.
##
## Salir es entonces de dos formas, y no rinden lo mismo: SOLTAR te da la tangente sola, SALTAR te da
## la tangente MAS el salto de piso completo. Las dos conservan el momentum horizontal escalado por la
## intensidad que le quede al giro, asi que dejar que se apague CUESTA el impulso: esa es la razon
## para salir a tiempo o volver a bombear. Sin animacion todavia.
##
## La tangente no sale cruda: el tubo SOLO te escupe hacia adelante o hacia atras, elevado
## `exit_assist_degrees`. De donde del arco te sueltes decide cual de las dos, nunca si salis a plomo:
## soltarse arriba o abajo dejaba de rendir recorrido y era la forma de desperdiciar la vuelta.
## Ver `assist_exit`.
##
## Mientras girás la camara solo se ALEJA (`camera_zoom_out`) y sigue respondiendo al stick: no elige
## angulo, porque hasta que no te soltes no hay salida que mostrar. Al SOLTARTE gira hasta quedar
## detras de la direccion en la que te lanzo, abierta 70 grados, igual que el prisma. Ver
## `snap_camera_to_exit`.
##
## El dash esta prohibido mientras giras: el tubo es dueño del recorrido hasta que salgas.

@export_group("Giro")
## Grados por segundo llegando lento / llegando rapido. 360 = una vuelta entera por segundo.
@export var spin_speed_min := 200.0
@export var spin_speed_max := 700.0
## Invierte el sentido cuando el jugador llega sin velocidad util (agarre desde quieto). Con
## velocidad, el sentido lo decide hacia donde venia: el tubo no te frena para darte vuelta.
@export var spin_reversed := false

@export_group("Columpio")
## Vueltas garantizadas antes de que el frenado pueda con vos. Mientras queden, el giro no baja de
## `spin_speed_min` y la gravedad no lo frena.
@export var min_spins := 2.0
## Segundos en los que el rozamiento se come la MITAD de la velocidad. Mas bajo = se apaga antes;
## subirlo alarga las vueltas.
@export var spin_slowdown_halflife := 2.2
## Cuanto tira la gravedad del cuerpo colgado, en grados por segundo cuadrado. Es lo que frena la
## subida, acelera la bajada y termina dejandote colgando abajo. 0 = sin pendulo (el giro solo se
## apaga por rozamiento, sin importar donde estes).
@export var swing_gravity_degrees := 300.0
## Cuanto bombea o frena el stick, en grados por segundo cuadrado. 0 = el jugador no puede influir en
## el giro. Se mide igual que la gravedad, asi que compiten de igual a igual.
@export var steer_acceleration_degrees := 600.0

@export_group("Salida")
## Elevacion de las dos UNICAS salidas del tubo, en grados sobre el horizonte. El plano del giro es
## simetrico, asi que la de atras es la de adelante reflejada. En 0 el tubo te escupe en horizontal;
## en negativo, hacia el piso.
@export_range(-89.0, 89.0, 1.0) var exit_assist_degrees := 35.0

@export_group("Camara")
## Cuanto se ALEJA la camara mientras giras, como factor del encuadre normal. 1 = no se aleja;
## 1.4 = entra un 40% mas de mundo. Es lo unico que el giro le hace a la camara mientras dura: no
## elige angulo y el stick sigue siendo tuyo, la vuelta entra en cuadro porque la camara se abre.
##
## Entra y sale con el `spin_focus_blend_time` de la camara, junto con el foco que pasa al eje.
@export_range(1.0, 3.0, 0.05) var camera_zoom_out := 1.4
## Cuanto se abre la camara hacia un lateral de la SALIDA al soltarte. 0 = detras exacto, y el
## recorrido se hunde hacia el fondo de la pantalla; 70 lo deja cruzando el cuadro en diagonal.
## Mismo knob que el del prisma.
@export_range(-89.0, 89.0, 1.0) var camera_side_offset_degrees := 70.0
## Segundos que tarda ese giro. 0 lo planta de una, como hace el bloque de traversal (ahi el launch
## es instantaneo y hay que ver el destino YA); un valor chico lo reparte para que no sea un corte.
@export_range(0.0, 2.0, 0.05) var camera_turn_seconds := 0.2

func interact(by: Node) -> bool:
	if not super.interact(by):
		return false
	var player := by as Player
	if player == null:
		return true
	var speed := player.velocity.length()
	var ratio := entry_ratio(speed)
	var angular := deg_to_rad(lerpf(spin_speed_min, spin_speed_max, ratio)) * _spin_sign(player)
	player.arm_grab.spin(self, axis(), grab_center(player.global_position), orbit_radius_for(player.global_position),
			angular, exit_speed_for(ratio), TAU * maxf(0.0, min_spins), spin_slowdown_halflife,
			deg_to_rad(spin_speed_min), deg_to_rad(swing_gravity_degrees),
			deg_to_rad(steer_acceleration_degrees), deg_to_rad(spin_speed_max))
	return true

## Al SOLTARTE, pone la camara detras de la direccion en la que el tubo te acaba de lanzar, abierta
## `camera_side_offset_degrees` hacia el lateral que tengas mas cerca. Mismo gesto que el prisma,
## pero en el momento del lanzamiento: mientras girabas no habia nada que mostrar todavia —la salida
## depende de donde te sueltes— y recien al salir existe una direccion real que encarar.
##
## `direction` es la salida YA corregida por `assist_exit`, o sea por donde vas a viajar de verdad.
## `snap_behind` se queda solo con su horizontal.
##
## El lateral se abre hacia el lado mas cercano (`nearest_side`): los dos encuadran la misma salida,
## y con el lado fijo la camara cruzaba de largo para terminar en el espejo del que ya tenia al lado.
##
## Arranca desde donde la camara este mirando, asi que salir de frente o de costado cambia CUANTO
## gira, no cuanto tarda. Mientras dura manda el giro; despues el stick vuelve a ser tuyo.
func snap_camera_to_exit(direction: Vector3) -> void:
	if direction.length_squared() < 0.0001:
		return
	var camera_rig := get_tree().get_first_node_in_group("camera_rig") as CameraRig
	if camera_rig != null:
		camera_rig.snap_behind(direction, camera_side_offset_degrees, camera_turn_seconds, true)

## Sentido del giro: el que ya traia el jugador (su velocidad proyectada sobre la tangente). Sin
## velocidad util cae al default del tubo, `spin_reversed`.
func _spin_sign(player: Player) -> float:
	var tangent := tangent_at(player.global_position)
	if tangent != Vector3.ZERO:
		var along := player.velocity.dot(tangent)
		if absf(along) > 0.5:
			return signf(along)
	return -1.0 if spin_reversed else 1.0

## Convierte la tangente de salida en una de las DOS salidas del tubo, y devuelve otra unitaria.
##
## Del tubo no se sale para arriba ni para abajo: siempre adelante o atras, elevado
## `exit_assist_degrees`. Soltarse de un columpio es un instante y el arco pasa rapido, y con la
## tangente cruda medio cuadro de diferencia era salir disparado o salir escupido a plomo — una
## salida que no rinde recorrido y desperdicia la vuelta que te costo ganar.
##
## Cual de las dos NO la decide la pieza: sale para donde la tangente ya iba, o sea de que mitad del
## giro te soltaste. Lo unico que se fuerza es la elevacion.
func assist_exit(tangent: Vector3) -> Vector3:
	var horizontal := Vector3(tangent.x, 0.0, tangent.z)
	if horizontal.length_squared() < 0.0001:
		# Tangente a plomo: pasa en los costados del arco, a la altura del tubo, y ahi no hay mitad
		# del giro que mande. Cae a un lado fijo de la pieza en vez de dejar salir para arriba.
		horizontal = axis().cross(Vector3.UP)
		if horizontal.length_squared() < 0.0001:
			return tangent  # tubo con el eje vertical: su giro ya es horizontal, no hay que elevar nada
	horizontal = horizontal.normalized()
	return horizontal.rotated(horizontal.cross(Vector3.UP).normalized(),
			deg_to_rad(exit_assist_degrees))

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
## Salis SALTANDO en cualquier momento, y el salto conserva la tangente como momentum horizontal —
## escalada por la intensidad que le quede al giro. Dejar que se apague CUESTA el impulso: esa es la
## razon para saltar a tiempo o volver a bombear. Sin animacion todavia.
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

## Sentido del giro: el que ya traia el jugador (su velocidad proyectada sobre la tangente). Sin
## velocidad util cae al default del tubo, `spin_reversed`.
func _spin_sign(player: Player) -> float:
	var tangent := tangent_at(player.global_position)
	if tangent != Vector3.ZERO:
		var along := player.velocity.dot(tangent)
		if absf(along) > 0.5:
			return signf(along)
	return -1.0 if spin_reversed else 1.0

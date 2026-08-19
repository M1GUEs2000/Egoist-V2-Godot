@tool
class_name ArmBar extends ArmInteractable
## Base de las dos piezas del Brazo que se agarran DEL LARGO (ver ArmSpinBar, el tubo de las
## vueltas, y ArmCurvePrism, el prisma de la esquina). A diferencia del cilindro de pared: el punto de sujecion es la proyeccion del jugador sobre
## el eje, asi que agarrarlo cerca de una punta o del medio no es lo mismo.
##
## El largo de la pieza es su eje X local: rotalo en el editor y el giro rota con el.
##
## Las dos velocidades — con cuanto giras y con cuanto salis — se derivan de lo RAPIDO QUE LLEGAS,
## interpolando entre un minimo y un maximo. Llegar caminando da el minimo; llegar a toda velocidad,
## el maximo. Cada pieza declara sus cuatro numeros.

## Largo de la pieza, en metros. Solo define hasta donde podes agarrarte a lo largo del eje (el mesh es
## aparte): mas alla de las puntas, el punto de agarre se clampea a la punta.
@export var bar_length := 3.0
## Distancia del CUERPO al eje mientras gira. Es el radio de la vuelta: mas alto = vuelta
## mas ancha y mas lenta de leer.
@export var orbit_radius := 1.2

@export_group("Velocidad")
## Velocidad de llegada (m/s) que rinde el MINIMO de giro y de salida. Por debajo, todo es minimo.
@export var entry_speed_min := 4.0
## Velocidad de llegada (m/s) que rinde el MAXIMO. Por encima, todo es maximo (no escala infinito).
@export var entry_speed_max := 18.0
## Velocidad con la que salis despedido por la tangente, llegando lento / llegando rapido.
@export var exit_speed_min := 8.0
@export var exit_speed_max := 20.0

## Direccion del largo (su eje X local, ya normalizada).
func axis() -> Vector3:
	return global_basis.x.normalized()

## Punto del eje del que te agarras: la proyeccion del jugador sobre el largo, clampeada a las
## puntas. Es lo que hace que el agarre sea "del largo" y no de un punto fijo.
func grab_center(from: Vector3) -> Vector3:
	var half := maxf(0.0, bar_length * 0.5)
	var along := clampf((from - global_position).dot(axis()), -half, half)
	return global_position + axis() * along

## 0 = llegaste lento (o quieto), 1 = llegaste a `entry_speed_max` o mas rapido.
func entry_ratio(speed: float) -> float:
	if entry_speed_max <= entry_speed_min:
		return 1.0
	return clampf(inverse_lerp(entry_speed_min, entry_speed_max, speed), 0.0, 1.0)

func exit_speed_for(ratio: float) -> float:
	return lerpf(exit_speed_min, exit_speed_max, ratio)

## Direccion tangente en la que el jugador EMPEZARIA a girar con sentido positivo, desde donde esta
## parado. Las dos la usan para elegir el sentido del giro: el tubo negro sigue el que traia el
## jugador, el blanco el que apunta a su curva.
func tangent_at(from: Vector3) -> Vector3:
	var center := grab_center(from)
	var radial := from - center
	radial -= axis() * radial.dot(axis())
	if radial.length_squared() < 0.0001:
		radial = Vector3.DOWN - axis() * Vector3.DOWN.dot(axis())
	if radial.length_squared() < 0.0001:
		return Vector3.ZERO
	return axis().cross(radial.normalized()).normalized()

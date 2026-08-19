@tool
class_name ArmGrabPoint extends ArmInteractable
## Agarre de pared: cilindro que sale de la pared y del que el jugador se cuelga con el Brazo.
## Primero de los interactuables con forma propia (ver ArmInteractable para el area y el marcado).
##
## Se agarra de la BASE del cilindro — la punta libre, marcada por el nodo `GrabPoint`, que se mueve
## a ojo en el editor. Rango corto (1 m por default): hay que pasarle al lado, no se usa de lejos.
## Sirve para cortar una caida o un wall slide y quedarse ahi quieto leyendo la ruta.
##
## Salida: saltar (ver PlayerArmGrab.release_into_jump). No vence solo salvo que `max_hang_duration`
## lo diga, y colgarse no cuesta doble salto ni airdash.

## Hacia donde te despide el salto de salida: es la direccion en la que el cilindro SALE de la
## pared, o sea su -Z local (la misma convencion que la flecha del bloque de dash y Player.forward).
## Rotar el nodo en el editor rota tambien el rebote.
func outward() -> Vector3:
	return -global_basis.z.normalized()

## Metros que el jugador queda POR DEBAJO (y al costado, si lo movés en X/Z) del punto de agarre.
## Es el "cuelga de las manos": con 0 el cuerpo quedaria centrado en el cilindro.
@export var hang_offset := Vector3(0.0, -1.1, 0.0)
## Segundos del viaje desde donde estaba el jugador hasta quedar colgado. Es tiempo y no velocidad
## para que un agarre lejano no tarde de mas; 0 = enganche instantaneo.
@export var snap_duration := 0.12
## Segundos maximos colgado. 0 = indefinido (te quedas hasta que saltes).
@export var max_hang_duration := 0.0

## Donde queda el CUERPO del jugador al colgarse: el punto de agarre mas el offset del cuelgue.
func hang_position() -> Vector3:
	var grab := get_node_or_null("GrabPoint") as Node3D
	var anchor := grab.global_position if grab != null else global_position
	return anchor + hang_offset

## Ademas del feedback comun del interactuable (fogonazo + cooldown), cuelga al jugador. El agarre
## vive en el PLAYER (PlayerArmGrab): este nodo solo dice donde y con que tiempos.
func interact(by: Node) -> bool:
	if not super.interact(by):
		return false
	var player := by as Player
	if player != null:
		player.arm_grab.hang(self, hang_position(), outward(), snap_duration, max_hang_duration)
	return true

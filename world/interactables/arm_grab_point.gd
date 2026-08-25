@tool
class_name ArmGrabPoint extends ArmInteractable
## Agarre de pared: cilindro que sale de la pared y del que el jugador se cuelga con el Brazo.
## Primero de los interactuables con forma propia (ver ArmInteractable para el area y el marcado).
##
## Se agarra de la BASE del cilindro — la punta libre, marcada por el nodo `GrabPoint`, que se mueve
## a ojo en el editor. Rango corto (1 m por default): hay que pasarle al lado, no se usa de lejos.
## Sirve para cortar una caida o un wall slide y quedarse ahi leyendo la ruta.
##
## El cuerpo PENDE del punto, no queda clavado en el: si el agarre esta montado sobre algo que se
## mueve, el jugador se va con el, rezagado y balanceandose (ver el grupo Columpio).
##
## Salida: saltar (ver PlayerArmGrab.release_into_jump). No vence solo salvo que `max_hang_duration`
## lo diga, y colgarse no cuesta doble salto ni airdash.

## Hacia donde te despide el salto de salida: es la direccion en la que el cilindro SALE de la
## pared, o sea su -Z local (la misma convencion que la flecha del bloque de dash y Player.forward).
## Rotar el nodo en el editor rota tambien el rebote.
func outward() -> Vector3:
	return -global_basis.z.normalized()

## Metros que el jugador queda POR DEBAJO (y al costado, si lo movés en X/Z) del punto de agarre.
## Es el "cuelga de las manos": con 0 el cuerpo quedaria centrado en el cilindro. Su largo es la
## CUERDA del columpio y su direccion donde descansa el cuerpo cuando nada lo mueve.
@export var hang_offset := Vector3(0.0, -1.1, 0.0)
## Segundos del viaje desde donde estaba el jugador hasta quedar colgado. Es tiempo y no velocidad
## para que un agarre lejano no tarde de mas; 0 = enganche instantaneo.
@export var snap_duration := 0.12
## Segundos maximos colgado. 0 = indefinido (te quedas hasta que saltes).
@export var max_hang_duration := 0.0

@export_group("Columpio")
## El cuerpo no queda CLAVADO al punto: pende de el como de una cuerda. Si el agarre viaja —montado
## sobre una MovingPlatform, por ejemplo— el jugador viaja con el, pero rezagado y balanceandose, que
## es como se lee que lo estan llevando y no que esta pegado.
##
## Cuanto tira la cuerda de vuelta al reposo. Alto = el cuerpo se endereza rapido y casi no se va
## para el costado; bajo = se descuelga largo y tarda en volver.
@export_range(0.0, 60.0, 0.1) var swing_stiffness := 14.0
## Cuanto se rezaga el cuerpo mientras el punto viaja: es la inclinacion que se VE. 0 = el cuelgue
## vuelve a ser un clavo rigido y el cuerpo sigue al punto sin doblarse.
@export_range(0.0, 6.0, 0.05) var swing_inertia := 1.0
## Cuanto se apagan las oscilaciones. Bajo = el columpio sigue meciendose un rato largo despues de
## cada arranque o frenada; alto = se acomoda enseguida.
@export_range(0.0, 20.0, 0.1) var swing_damping := 3.0

## De donde PENDE el cuerpo: el nodo `GrabPoint` que se mueve a ojo en el editor. Se entrega el nodo
## y no su posicion porque el cuelgue lo sigue frame a frame — si el agarre esta montado sobre algo
## que se mueve, el jugador se va con el.
func grab_pivot() -> Node3D:
	var grab := get_node_or_null("GrabPoint") as Node3D
	return grab if grab != null else self

## Donde queda el CUERPO del jugador al colgarse EN REPOSO: el punto de agarre mas el offset del
## cuelgue. Con el columpio en marcha la posicion real se aparta de esta mientras el punto viaja.
func hang_position() -> Vector3:
	return grab_pivot().global_position + hang_offset

## Ademas del feedback comun del interactuable (fogonazo + cooldown), cuelga al jugador. El agarre
## vive en el PLAYER (PlayerArmGrab): este nodo solo dice donde y con que tiempos.
func interact(by: Node) -> bool:
	if not super.interact(by):
		return false
	var player := by as Player
	if player != null:
		player.arm_grab.hang(self, grab_pivot(), hang_offset, outward(), snap_duration,
				max_hang_duration, swing_stiffness, swing_inertia, swing_damping)
	return true

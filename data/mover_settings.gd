class_name MoverSettings extends Resource
## Perfil de un recorrido para un Mover (ver combat/mover.gd y obsidian/Plan Autoridad Vertical).
## Lo define QUIEN ataca (arma/ataque/enemigo), no el receptor: cada golpe lleva su propio perfil,
## asi un mismo ataque puede pedir un recorrido distinto al Player y al Enemy. Instancias .tres o
## subresources embebidas viven en data/ dentro de SwordTuning, MaceTuning, ArmTuning, etc.
##
## Un Mover SOLO mueve a su dueno. "Mover a ambos" = el ataque emite DOS MoverSettings, uno por
## cuerpo; no hay fisica compartida ni un target=BOTH dentro del componente.

## Bits de `stop_on`. DISTANCE es el limite de seguridad y siempre deberia estar prendido; FLOOR,
## WALL y HIT permiten que una coreografia termine antes por contacto.
const STOP_ON_DISTANCE := 1
const STOP_ON_FLOOR := 2
const STOP_ON_WALL := 4
## El duenio recibio un golpe. Conserva el bit 8 que antes se mostraba como "Enemy", para que
## todos los perfiles existentes mantengan exactamente su configuracion.
const STOP_ON_HIT := 8

enum Mode {
	TOTAL,
	PARTIAL,
}

## Cuando se reproduce el clip de animacion del paso respecto a este Mover. Solo tiene efecto en
## `player_travel` (el clip es la animacion del Player). DURING = animacion y mover arrancan juntos
## (default). BEFORE_MOVER = la animacion se reproduce primero, el mover arranca al terminar.
## AFTER_MOVER = el mover arranca primero, el clip y la ventana de dano arrancan al terminar.
enum AnimationTiming {
	BEFORE_MOVER,  ## La animacion se reproduce primero; el mover arranca al terminar el clip
	DURING,        ## Animacion y mover arrancan juntos (default)
	AFTER_MOVER,   ## El mover arranca primero; clip y ventana de dano arrancan al cerrar el mover
}

## Las cuatro direcciones que un recorrido puede tomar. Reemplazan al Vector3 crudo (2026-07-30):
## un vector obliga a pensar en ejes del mundo para decir algo tan simple como "hacia atras", y
## acepta valores que no significan nada — `(0,0,0)` mandaba el recorrido hacia arriba por el
## fallback del Mover, que fue exactamente el bug del empujon que no empujaba.
##
## FORWARD y BACK se resuelven SIEMPRE contra el facing del Player, tambien cuando el que se mueve
## es el enemigo. O sea que empujar a un enemigo lejos tuyo es FORWARD: "su atras" es "tu adelante",
## y asi el mismo perfil vale mires a donde mires.
enum Direction {
	UP,       ## Vertical del mundo, hacia arriba. Es el launcher.
	DOWN,     ## Vertical del mundo, hacia abajo. Es el spike y el plunge.
	FORWARD,  ## Horizontal, hacia donde mira el Player. Avances y empujones.
	BACK,     ## Horizontal, opuesto al facing del Player. Retrocesos.
}

## Si esta activo, este MoverSettings NO mueve el cuerpo: ignora direction/distance/speed/stop_on/
## mode/pusher por completo y solo aplica el Floater (float_duration/float_fall_scale) al terminar.
## Pensado para golpes que solo quieren "hang" sin recorrido, sin tener que simular eso con
## distance = 0 (que igual depende de un tick() de por medio).
@export var only_floater := false

## Hacia donde va el recorrido. La inclinacion sale aparte, en `pitch_degrees`.
@export var direction := Direction.UP
## Inclinacion del recorrido en grados sobre la horizontal: positivo sube, negativo baja. SOLO
## aplica a FORWARD y BACK — UP y DOWN ya son verticales puras y lo ignoran.
##
## Es lo que permite un remate en diagonal sin volver a los vectores: el knock de la Y cargada aerea
## era `(0, -0.5, 0.866)`, que hay que resolver con trigonometria para saber que son 30 grados hacia
## abajo. Aca es `-30`.
@export_range(-89.0, 89.0, 1.0) var pitch_degrees := 0.0
## Solo en el recorrido del Player: persigue en 3D al objetivo de ataque (lock duro, si no el soft)
## mientras viaja, en vez de ir recto por `direction`. Sin objetivo va recto. Es el tracking de los
## Movers de los combos de la Espada (Tutupa, 2026-11-12); el X cargado aereo tiene el suyo propio.
@export var tracking := false
## Con `tracking`: el recorrido termina al quedar a esta distancia del objetivo, para pegar ahi y no
## chocar contra su capsula. Con AFTER_MOVER el golpe sale en ese momento.
@export var tracking_stop_distance := 1.5
## Con `tracking`: false persigue solo en horizontal (el Player no deja el piso aunque el objetivo
## este en el aire, y el combo sigue en tierra); true persigue tambien en altura.
@export var tracking_vertical := true
## Con `tracking`: true = sin objetivo el Mover NO sale (el golpe pega en el lugar); false = va recto.
@export var tracking_requires_target := false

## Vector ya resuelto contra el facing, escrito en runtime por quien dispara el ataque
## (WeaponBase clona el perfil antes de escribirlo, nunca toca el .tres). NO es @export: no es
## tuning, es el resultado de resolver `direction` cuando existe un Player al que mirar.
var aimed_direction := Vector3.ZERO

## Traduce `direction` + `pitch_degrees` a un vector unitario. `player_forward` solo se usa para
## FORWARD y BACK; UP y DOWN no lo miran, asi que un cuerpo sin facing puede pasar Vector3.ZERO.
## Un facing degenerado cae a UP, que es el mismo fallback historico del Mover.
func direction_vector(player_forward: Vector3) -> Vector3:
	if direction == Direction.UP:
		return Vector3.UP
	if direction == Direction.DOWN:
		return Vector3.DOWN
	var flat := Vector3(player_forward.x, 0.0, player_forward.z)
	if flat.length_squared() < 0.0001:
		return Vector3.UP
	flat = flat.normalized()
	if direction == Direction.BACK:
		flat = -flat
	var pitch := deg_to_rad(pitch_degrees)
	return (flat * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
## Metros maximos del recorrido. Tope duro: aunque no se cumpla ninguna condicion de contacto, el
## Mover termina al recorrer esta distancia (razon DISTANCE).
@export var distance := 4.0
## Velocidad inicial del recorrido, en m/s.
@export var speed := 12.0
## Aceleracion en m/s^2: positiva acelera, negativa frena, 0 mantiene la velocidad constante.
@export var acceleration := 0.0
## Condiciones de fin combinables (flags). DISTANCE siempre actua como tope; FLOOR/WALL/HIT
## cortan antes por contacto. Ej.: un dash cargado usa DISTANCE|WALL (atraviesa enemigos, frena en
## pared); un launcher usa solo DISTANCE. HIT = el duenio recibio un golpe o, si el ataque que viaja
## con el recorrido lo avisa (Mover.notify_owner_landed_hit), el golpe del duenio conecto.
@export_flags("Distance:1", "Floor:2", "Wall:4", "Hit:8") var stop_on := STOP_ON_DISTANCE
## TOTAL ejecuta `move_and_slide` por su cuenta y toma el movimiento completo. PARTIAL solo controla
## Y dentro del tick normal del Player, para conservar contactos y movimiento horizontal.
@export var mode := Mode.TOTAL
## Solo PARTIAL y solo en el Player: cuanto conserva de su PROPIO movimiento horizontal (input,
## inercia, momentum, slides) mientras el Mover le maneja la vertical. 100 = todo (como siempre);
## 0 = queda quieto en horizontal y solo sube/baja. TOTAL lo ignora: ahi el Mover manda entero.
@export_range(0.0, 100.0, 1.0, "suffix:%") var partial_keep_movement_percent := 100.0
## Segundos de Floater que este cuerpo pide al TERMINAR el recorrido. 0 = no detona Floater.
@export var float_duration := 0.0
## fall_scale del Floater que se pide al terminar: 0.0 = hold total, 1.0 = gravedad normal,
## intermedio = deriva lenta (ver combat/floater.gd). Solo aplica si float_duration > 0.
@export_range(0.0, 1.0) var float_fall_scale := 0.0
## Solo en el Mover del Player: si esta prendido, el Floater (`float_duration` / `float_fall_scale`)
## solo se activa si el golpe conecto contra un objetivo; si el golpe fallo (whiff), no flota.
@export var floater_activated_on_hit := false

@export_group("Pusher del Player")
## Arco balistico opcional para el Player. Reemplaza este Mover lineal por un Pusher con los
## mismos datos que usa el enemigo; null conserva el recorrido normal.
@export var pusher: PushSettings
## Multiplicador de la duracion del golpe en que arranca el Pusher. 1.0 coincide con un Enemy
## Push At en 1.0; bajar este valor lo adelanta y subirlo por encima del valor enemigo lo retrasa.
## El rango llega a 2 para poder detonarlo DESPUES aun si Enemy Push At esta en 1.0.
@export_range(0.0, 2.0, 0.05) var pusher_at := 1.0

@export_group("Timing de animacion")
## Cuando se reproduce el clip de animacion respecto a este Mover. Solo tiene efecto en
## `player_travel` (el clip es la animacion del Player; el Enemy no tiene clip propio en el paso).
## BEFORE_MOVER = la animacion se reproduce primero, el mover arranca al terminar.
## DURING = animacion y mover arrancan juntos (default).
## AFTER_MOVER = el mover arranca primero, el clip y la ventana de dano arrancan al cerrar.
@export var animation_timing := AnimationTiming.DURING
## Si prendido, preserva la animacion que tenia el Player al iniciar el recorrido (sin tocarla ni
## revertirla) hasta que termine el mover por cualquier razon. Al terminar restaura lo que habia
## antes (locomocion, aire, salto...) en el siguiente tick fisico. No aplica si el recorrido es
## solo Floater (`only_floater = true`). Solo se usa en el Mover del Player.
@export var maintain_animation := false

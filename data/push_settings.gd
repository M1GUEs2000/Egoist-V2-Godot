class_name PushSettings extends Resource
## Parametros de un empujon aereo en arco. Lo define QUIEN ataca, no el enemigo: cada
## fuente de push lleva su propio arco. Las instancias .tres/embebidas viven en data/.
##
## MODELO CINEMATICO: `initial_speed` lanza el cuerpo en `angle_degrees` y `acceleration`
## modifica su velocidad vertical durante el vuelo. El piso, la pared, un golpe nuevo o los botes
## declarados deciden cuando termina el arco.

## Condiciones que detienen el impulso. Coinciden con MoverSettings para que ambos inspectores
## expresen la misma intencion.
const STOP_ON_FLOOR := 2
const STOP_ON_WALL := 4
const STOP_ON_HIT := 8

## Inclinacion inicial respecto de la horizontal. Negativo empuja hacia abajo; positivo levanta.
## +/-90 permite un push completamente vertical.
@export_range(-90.0, 90.0) var angle_degrees := 25.0
## Magnitud del impulso inicial, en m/s. El angulo reparte esta velocidad entre horizontal y Y.
@export var initial_speed := 15.112016
## Cambio de velocidad vertical, en m/s^2. Negativo curva hacia abajo; positivo hacia arriba.
@export var acceleration := -20.0
## Condiciones de fin combinables. Por defecto piso, pared y golpe nuevo cortan el push.
@export_flags("Floor:2", "Wall:4", "Hit:8") var stop_on := \
		STOP_ON_FLOOR | STOP_ON_WALL | STOP_ON_HIT
## Cuantas veces rebota contra el piso. 0 desactiva los rebotes. Si es mayor que 0, el arco debe
## aterrizar, consumir todos los botes y recien entonces slide.
@export_range(0, 8, 1) var floor_bounce_times := 0
## Porcentaje que pierde cada rebote de piso, YA DESDE EL PRIMERO. Escala el impulso inicial:
## 25 significa 75%, 56.25%, 42.2%...; 0 conserva todos los botes iguales al empujon original.
@export_range(0.0, 100.0, 1.0, "suffix:%") var floor_bounce_decay_percent := 25.0
## Cuantas veces rebota contra una pared, igual que contra el piso: el arco reinicia espejado contra
## la pared, escalado por `wall_bounce_decay_percent`. Agotados los rebotes, decide `Stop On Wall`.
## 0 = sin rebote de pared (como era antes del 2026-11-10).
@export_range(0, 8, 1) var wall_bounce_times := 1
## Porcentaje que pierde cada rebote de pared, YA DESDE EL PRIMERO (mismo modelo que el del piso).
@export_range(0.0, 100.0, 1.0, "suffix:%") var wall_bounce_decay_percent := 25.0
## Cuanto pierde de velocidad horizontal el slide por segundo, en m/s². Cuando llega a 0, termina
## el slide. 0 lo desactiva; 30 es el feel base.
@export var floor_slide_deceleration := 30.0
## Porcentaje que pierde cada repeticion SEGUIDA del mismo ataque conectando (ver
## AttackGlue._scaled_push_settings). La primera vez pushea entero; la segunda pierde este %,
## la tercera lo pierde otra vez sobre lo que quedaba, etc. Se reinicia apenas conecta un ataque
## de otro tipo. 0 desactiva el debilitamiento (apagado por pedido de Tutupa, 2026-10-28).
@export_range(0.0, 100.0, 1.0, "suffix:%") var repeat_push_decay_percent := 0.0

@export_group("Push especial")
## EL push especial (`data/weapons/sword/push_especial.tres`). Si esta puesto, este push conserva su
## arco (angulo, velocidad, aceleracion, rebotes) y toma de ahi TODO el grupo Cuspide: camara lenta,
## estrella, aberracion y Brazo-link. Asi hay un solo push especial en el juego y cada golpe solo dice
## hacia donde y que tan fuerte. Lo resuelve `with_especial()` al aplicarse; los `apex_*` propios de
## este push se ignoran mientras este puesto. La cuspide solo arranca si el arco sube.
@export var especial: PushSettings

@export_group("Cuspide")
## Segundos de CAMARA LENTA cuando el arco llega a la cuspide (la vertical pasa de subir a bajar).
## Solo el enemigo empujado va lento; el jugador sigue a velocidad normal y puede alcanzarlo. El
## mismo arco sigue corriendo en tiempo lento (avanza un poco y curva). Al terminar, el push se corta:
## cae a velocidad normal con su `airborne_gravity`, acelerando, conservando
## `apex_fall_forward_percent` del avance (la caida sale curva, no a plomo). Solo aplica
## una vez por push al dejar de subir. 0 = sin camara lenta.
@export_range(0.0, 3.0, 0.05, "suffix:s") var apex_slowmo_seconds := 0.0
## Permite abrir la ventana lenta desde el primer tick de un impulso horizontal.
## Vive en el perfil del golpe aunque el resto de la cuspide venga de `especial`.
@export var apex_allow_horizontal := false
## Que tan lento va el enemigo durante la camara lenta: 1 = normal, 0.25 = a un cuarto, 0 = clavado.
@export_range(0.0, 1.0, 0.05) var apex_slowmo_time_scale := 0.25
## Cuanto del avance que traia en la cuspide conserva al salir de la camara lenta, en %. 0 = cae
## recto a plomo; 100 = sigue con todo el avance (parabola larga). La gravedad curva el resto.
@export_range(0.0, 100.0, 1.0, "suffix:%") var apex_fall_forward_percent := 0.0

@export_group("VFX de entrada a camara lenta")
## One-shot al empezar la camara lenta, sobre el receptor y la fuente del push. Vacio = sin aviso.
@export var apex_vfx_scene: PackedScene
## Color del nucleo y borde de la estrella.
@export var apex_vfx_color := Color(1.0, 0.0, 0.65, 1.0)
## Escala uniforme de cada estrella.
@export_range(0.05, 4.0, 0.01) var apex_vfx_scale := 1.6
## Multiplicador de tamano SOLO en el enemigo; 2 = un 100% mas grande que en el jugador.
@export_range(0.1, 5.0, 0.1) var apex_vfx_target_scale_multiplier := 1.0
## Duracion exacta de las estrellas, en segundos. 0 = la duracion de la escena.
@export_range(0.0, 2.0, 0.01) var apex_vfx_duration := 0.0
## Aberracion cromatica al abrir la ventana. 0 = sin pulso de pantalla.
@export_range(0.0, 0.3, 0.001) var apex_aberration_amount := 0.0
## Intensidad HDR del aviso.
@export_range(0.0, 10.0, 0.1) var apex_vfx_brightness := 3.0
## Hueso del brazo desde el que nace la estrella, si el cuerpo tiene esqueleto.
@export var apex_vfx_bone: StringName = &"clavicle_l"
## Offset desde el cuerpo si el modelo no tiene ese hueso (capsulas y otros prototipos).
@export var apex_vfx_fallback_offset := Vector3(0.0, 1.0, 0.0)

@export_group("Brazo-link")
## Recorrido al pulsar el Brazo durante la estrella. Vacio = no abre ventana de Brazo-link.
@export var apex_arm_mover: MoverSettings
## Separacion final entre los cuerpos al atraer enemigo o jugador, en metros.
@export_range(0.1, 5.0, 0.1) var apex_arm_stop_distance := 1.2
## Rapidez con la que el antebrazo vuela al enemigo antes del tiron. El recorrido del Mover recien
## arranca cuando el puño llega: el Brazo se ve salir, agarrarlo y traerlo.
@export_range(5.0, 300.0, 1.0, "suffix:m/s") var apex_arm_reach_speed := 60.0

## Fuente de ESTA aplicacion del push. Solo runtime, debil para no retener cuerpos eliminados.
## AttackGlue duplica el perfil antes de enlazarla: el recurso compartido nunca guarda al atacante.
var apex_vfx_source: WeakRef

## Devuelve (velocidad horizontal, velocidad vertical inicial) en m/s.
func initial_velocity() -> Vector2:
	var angle := deg_to_rad(clampf(angle_degrees, -90.0, 90.0))
	var speed := maxf(0.0, initial_speed)
	return Vector2(speed * cos(angle), speed * sin(angle))

## Escala del rebote de piso `index` (0 = primero). Se aplica al impulso inicial.
##
## El exponente es `index + 1` y no `index`: TODO contacto con el piso cuesta energia, incluido el
## primero. Antes el primer bote salia en 1.0, o sea con el empujon original entero — y como el
## rebote no conserva la velocidad de llegada sino que reinicia el arco desde `initial_velocity()`,
## eso lo volvia un reset a fuerza completa en vez de un rebote. *(2026-08-04)*
func floor_bounce_scale(index: int) -> float:
	var retained := clampf(1.0 - floor_bounce_decay_percent * 0.01, 0.0, 1.0)
	return pow(retained, max(0, index) + 1)

## Escala del rebote de pared `index` (0 = primero), con el mismo `index + 1` que el del piso.
func wall_bounce_scale(index: int) -> float:
	var retained := clampf(1.0 - wall_bounce_decay_percent * 0.01, 0.0, 1.0)
	return pow(retained, max(0, index) + 1)

## Rumbo espejado contra una pared de normal `wall_normal`, a partir de la velocidad con la que el
## cuerpo llego (la de ANTES del move_and_slide: despues el motor ya le saco el tramo contra la
## pared). ZERO si no venia hacia la pared o no hay normal lateral.
static func wall_bounce_direction(arrival_velocity: Vector3, wall_normal: Vector3) -> Vector3:
	var planar := Vector3(arrival_velocity.x, 0.0, arrival_velocity.z)
	var normal := Vector3(wall_normal.x, 0.0, wall_normal.z)
	if planar.length_squared() < 0.0001 or normal.length_squared() < 0.0001:
		return Vector3.ZERO
	normal = normal.normalized()
	if planar.dot(normal) >= 0.0:
		return Vector3.ZERO
	return planar.bounce(normal).normalized()

## Vertical inicial para que un arco que sale de `from` con `planar_velocity` (la horizontal que ya
## le dio `initial_velocity`) pase por la altura de `target` al llegar a el en planta. Con rapidez
## horizontal h y distancia d sobre el rumbo, llega en T = d/h; para estar a `rise` metros de altura
## en ese instante con `acceleration` a hace falta vy = rise/T - a*T/2. Devuelve NAN si no hay T que
## resolver (push vertical, o un target que no queda por delante del rumbo): ahi manda el angulo.
## Lo usa el tiron del Brazo en los dos cuerpos (EnemyBase.push y PlayerPusher.start_pusher).
func aimed_vertical_speed(from: Vector3, target: Vector3, planar_velocity: Vector3) -> float:
	var planar := Vector2(planar_velocity.x, planar_velocity.z)
	var planar_speed := planar.length()
	if planar_speed < 0.01:
		return NAN
	var planar_distance := Vector2(target.x - from.x, target.z - from.z).dot(planar / planar_speed)
	if planar_distance < 0.05:
		return NAN
	var time := planar_distance / planar_speed
	return (target.y - from.y) / time - acceleration * time * 0.5

## Campos que el push especial le presta a cualquier push que lo apunte (grupo Cuspide entero).
const ESPECIAL_FIELDS: Array[StringName] = [
	&"apex_slowmo_seconds", &"apex_slowmo_time_scale", &"apex_fall_forward_percent",
	&"apex_vfx_scene", &"apex_vfx_color", &"apex_vfx_scale", &"apex_vfx_target_scale_multiplier",
	&"apex_vfx_duration", &"apex_aberration_amount", &"apex_vfx_brightness", &"apex_vfx_bone",
	&"apex_vfx_fallback_offset", &"apex_arm_mover", &"apex_arm_stop_distance", &"apex_arm_reach_speed",
]

## Este push con la cuspide de `especial` encima. Sin `especial` devuelve el mismo recurso; con el,
## una copia (el .tres compartido nunca se escribe).
func with_especial() -> PushSettings:
	if especial == null:
		return self
	var merged := duplicate() as PushSettings
	merged.especial = null
	for field in ESPECIAL_FIELDS:
		merged.set(field, especial.get(field))
	return merged

func stops_on(condition: int) -> bool:
	return (stop_on & condition) != 0

## Escala de fuerza para la N-esima repeticion SEGUIDA del mismo ataque (0 = primer uso, fuerza
## completa). Mismo modelo que floor_bounce_scale pero sin el +1 de exponente: ahi TODO contacto
## con el piso cuesta energia desde el primero; aca el primer uso pushea entero y recien el
## segundo pierde `repeat_push_decay_percent`.
func repeat_push_scale(streak_index: int) -> float:
	var retained := clampf(1.0 - repeat_push_decay_percent * 0.01, 0.0, 1.0)
	return pow(retained, max(0, streak_index))

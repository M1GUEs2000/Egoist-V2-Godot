class_name PlayerWallSlide extends Node
## Deslizamiento de pared por momentum: requiere input hacia la pared y contacto real.

## Emite en cada transición de `state`. Nadie depende de ella para funcionar: es el punto donde
## engancharse para debug, animación o sonido sin tener que adivinar el estado desde afuera.
signal state_changed(previous: State, next: State)

## La máquina de estados del muro. UN solo estado a la vez, y cada uno dice quién mueve el cuerpo.
## Antes el columpio y las pausas vivían como flags encima de las fases del slide (`_swing_ledge`,
## `_swing_free`, `_pending_jump`...) y cada `if` reconstruía en qué estado estabas combinándolos;
## eso permitía combinaciones imposibles (columpio con el carril capturado, enganchar un slide nuevo
## a mitad de la pausa del rebote). Acá cada una es un estado con nombre y sus transiciones pasan
## todas por `_change_state`.
##
##   NONE ──(pedido + pared)──▶ SLIDE ──(superficie + stick)──▶ IMPULSE
##   SLIDE/IMPULSE ──(salto con pausa)──▶ JUMP_PAUSE ──(vence)──▶ NONE (rebote)
##   NONE ──(Wall Bounce con pausa)──▶ JUMP_PAUSE
##   SLIDE ──(L1 a un filo)──▶ SWING ──(salto)──▶ SWING_PAUSE ──(vence)──▶ SWING_FREE
##   SWING ──(soltar con muro)──▶ SLIDE      SWING* ──(agarre / soltada)──▶ SLIDE / NONE
##   cualquiera ──(piso, dash, perder el muro, cancel)──▶ NONE
enum State {
	NONE,  ## Sin enganche.
	SLIDE,  ## Deslizando: la rampa y la caída (el sub-estado vive en `slide_phase`).
	IMPULSE,  ## Carril Wall Impulse: manda entero y la rampa no interviene.
	JUMP_PAUSE,  ## El rebote ya está resuelto y espera a que venza su pausa (ver `_pause_origin`).
	SWING,  ## Columpio al filo APOYADO en el muro: la cuerda sostiene la rapidez.
	SWING_PAUSE,  ## Pausa del salto del columpio: el arco resuelto pero congelado.
	SWING_FREE,  ## Despegado por el salto: colgás solo de la cuerda, sin muro.
}

## Sub-estado de la RAPIDEZ mientras hay rampa que correr (SLIDE y los tres del columpio). Va aparte
## de `state` porque es ortogonal: el columpio acelera y se drena con la misma rampa que el slide, y
## duplicar cada estado del columpio en versión rampa/caída no diría nada nuevo.
enum SlidePhase {
	RAMP,  ## Fase 1: acelera hacia el techo y la pared SOSTIENE (la gravedad no corre).
	FALLING,  ## Fase 2: tocó el techo o frenó; corre la gravedad y la rapidez se drena.
}

## Estado actual. Se lee desde afuera (animación, cámara, probes); las transiciones son de adentro y
## pasan por `_change_state`. Los probes lo escriben directo para fingir un slide.
var state := State.NONE
var slide_phase := SlidePhase.RAMP
## True con enganche vivo AL MURO. Medio proyecto la lee (cámara, sprint, Player, Brazo, probes). Es
## de SOLO LECTURA — para forzarla, mover `state`.
##
## La pausa del rebote cuenta si salió de un slide (seguís pegado al muro esperando salir), no si
## salió de un Wall Bounce (ahí nunca hubo slide). El columpio solo cuenta mientras se apoye en la
## pared: saltando ya estás en el aire colgado de una cuerda, y todo lo que consulta esto —cámara,
## sprint, animación, sangrado de momentum— tiene que verte aéreo.
var is_sliding: bool:
	get:
		match state:
			State.SLIDE, State.IMPULSE, State.SWING:
				return true
			State.JUMP_PAUSE:
				return _pause_origin != State.NONE
		return false
var wall_normal := Vector3.ZERO
## 0-1: dónde cae la rapidez del slide entre la más lenta posible (`wall_slide_initial_speed_min`,
## enganchar de frente sin sprint) y el techo actual (`_slide_power_ceiling`, el mismo "pleno" que
## miden el rebote y el brillo). En la caída baja solo con el drenaje lateral. Lo lee la animación
## para la cadencia del clip de pared. Solo lectura.
var slide_speed_frac: float:
	get:
		var speed := _impulse_velocity.length() if state == State.IMPULSE else _slide_speed
		var low := _body.tuning.wall_slide_initial_speed_min
		var high := _slide_power_ceiling()
		if high <= low + 0.001:
			return 1.0 if speed >= high else 0.0
		return clampf(inverse_lerp(low, high, speed), 0.0, 1.0)
## True cuando se cumplen TODAS las condiciones del enganche menos apretar el botón: pared válida,
## en el aire, empuje real contra ella y sin cooldown. Es lo que lee la animación — la pose contra
## la pared aparece por contacto, no por slide, así el jugador ve "acá te podés enganchar" ANTES de
## gastar el input. Mientras deslizás sigue en true (el contacto no desaparece por engancharse).
var can_attach := false
## Normal de la pared que se está tocando, haya slide o no. Deslizando es la misma que `wall_normal`;
## sin slide es lo único que orienta la pose de contacto, porque `wall_normal` solo vive con el slide.
var contact_normal := Vector3.ZERO
## True mientras el slide esta usando una WallImpulseSurface y ya capturo direccion. Solo lectura,
## igual que `is_sliding`.
var is_impulsing: bool:
	get:
		return state == State.IMPULSE \
				or (state == State.JUMP_PAUSE and _pause_origin == State.IMPULSE)
## True cuando el muro esta RINDIENDO DE MAS: impulsando por una superficie, o deslizando con el
## sprint puesto. Es la condicion que le agranda el alcance al Brazo y le acelera la cuerda (ver
## ArmTuning `wall_boost_bonus_percent`), y la que pinta de verde su volumen de debug.
##
## Las dos cosas cuentan lo mismo desde el punto de vista del Brazo: venis LANZADO, tenes menos
## tiempo para elegir a que engancharte y menos todavia para que la cuerda llegue. Por eso es una
## sola condicion y no dos casos con numeros propios.
##
## Implica `is_sliding` a proposito: despegado del muro no hay nada que potenciar, y sin esa base el
## salto del columpio (que deja la maquinaria viva pero ya te tiene en el aire) seguiria contando.
var is_boosted: bool:
	get:
		if not is_sliding or _body == null:
			return false
		return is_impulsing or _body.sprint.level > 0.0

## True mientras el columpio al filo esté vivo. Solo lectura: quien lo mira es el que decide NO
## cortar el slide por el entorno (ver update_after_move y el aterrizaje en Player).
var is_ledge_swinging: bool:
	get:
		return state == State.SWING or _is_swing_free

## El columpio despegado del muro por el salto (en su pausa o ya volando). Ahí no se presiona contra
## la pared, no se pide que haya pared y no hay piso de rapidez: lo único que sostiene es el eje.
var _is_swing_free: bool:
	get:
		return state == State.SWING_PAUSE or state == State.SWING_FREE

## True mientras la maquinaria del muro esté viva, se vea o no desde afuera como slide: incluye el
## columpio despegado. Deja afuera la pausa del Wall Bounce, que nunca tuvo slide detrás.
var _is_engaged: bool:
	get:
		return is_sliding or _is_swing_free

## Punto del que cuelga la cuerda mientras dura el columpio. Solo lectura: lo mira el tether del
## Brazo para dibujar de dónde estás sostenido (el arco no es un agarre, pero se ve como uno).
var ledge_swing_anchor: Vector3:
	get:
		return _swing_center


## El filo del que estás colgado. Lo mira el marcador del Brazo para quedarse clavado ahí en vez de
## seguir escaneando: una vez que te agarraste, el candidato dejó de ser una pregunta.
var ledge_swing_target: LedgeProbe:
	get:
		return _swing_ledge
## Direccion horizontal fija tomada del primer input tangencial valido en la pared actual.
var impulse_direction := Vector3.ZERO

var _body: Player
## Hasta cuándo vale el toque del botón de wall slide. El enganche NO es automático: pedirlo es
## parte de la ejecución. La ventana (`wall_slide_request_buffer`) deja pedirlo un instante antes
## de llegar al muro, así no hay que clavar el frame del contacto.
var _request_until := -999.0
var _ignore_until := -999.0
var _move_lock_until := -999.0
## Rumbo que el REBOTE le impone al encare, y hasta cuándo. Se guarda al saltar porque el salto
## termina en `cancel()` y ahí ya no queda rastro de hacia dónde saliste: durante el lock el jugador
## apunta a donde salta, pase lo que pase con el stick.
var _jump_facing := Vector3.ZERO
var _jump_facing_until := -999.0
var _grace_until := -999.0
## Rumbo unitario SOBRE EL PLANO DE LA PARED (puede tener componente vertical: deslizar de lado,
## trepar y todo lo intermedio son el mismo rumbo apuntando distinto). La RAPIDEZ va aparte
## (_slide_speed) a propósito: el sistema manda la rapidez y el input solo puede redirigir.
var _slide_direction := Vector3.ZERO
var _slide_speed := 0.0
## Caída acumulada por gravedad durante la fase 2, SEPARADA de la velocidad del slide. Van aparte
## para que la gravedad no contamine la lectura del slide: `_slide_speed` sigue siendo puro "cuánto
## te queda de rampa" y es lo que mide la potencia del rebote y el brillo.
var _fall_velocity := 0.0
## Rumbo real mientras una HelpingHandHold te lleva por la pared (ver `carry`), y el frame en que se
## anoto: vale solo ese frame, asi que soltarte lo apaga solo.
var _carried_velocity := Vector3.ZERO
var _carried_frame := -1
## Filo que armó el columpio: el que se usa si el arco muere sin llegar a ninguna cornisa.
var _swing_ledge: LedgeProbe
## Centro del giro: el filo mismo, proyectado al plano de la pared. La cuerda cuelga DEL punto, así
## que el arco arranca bajando y recorre largo antes de subir — es la vuelta entera lo que te lleva
## hasta la cornisa, no un atajo hacia ella.
var _swing_center := Vector3.ZERO
## Piso de rapidez del columpio: lo que la cuerda sostiene mientras estés POR DEBAJO del filo.
var _swing_speed := 0.0
## El filo quedó POR DEBAJO tuyo al engancharlo: el columpio es el ESPEJO del de siempre. En vez de
## pasar por debajo del punto y subir del otro lado, pasás por ENCIMA y bajás del otro lado. Se
## invierte todo lo que depende de la altura (dónde sostiene la cuerda, dónde cuenta el cruce) y el
## arco no termina colgado: al filo de abajo no se cuelga nadie (ver Ledge Grab).
var _swing_inverted := false
## Eje del giro = normal del PLANO en el que vive el arco. Arranca siendo la normal de la pared (el
## arco raspa el muro), y el salto lo inclina hacia donde saltaste: ahí el columpio deja de ser
## plano contra la pared y pasa a ser un péndulo de verdad en el aire.
var _swing_axis := Vector3.ZERO
## De qué lado del filo arrancó el arco, en HORIZONTAL. Cruzar al otro lado estando por arriba del
## punto es lo que suelta la cuerda sola: ahí dejaste de colgar del filo y le estás pasando por
## encima. Cruzar por debajo es el fondo del arco y no cuenta.
var _swing_side := Vector3.ZERO
## Datos de SWING_PAUSE: hasta cuándo dura, y con qué rapidez salís a SWING_FREE cuando vence. La
## rapidez se guarda aparte porque durante la pausa `_slide_speed` va a cero: es la única forma de
## que el arco no avance ni entregue velocidad sin apagar medio sistema.
var _swing_hold_until := -999.0
var _swing_launch_speed := 0.0
## Datos de JUMP_PAUSE: hasta cuándo el cuerpo queda clavado al muro antes de salir, y el rebote ya
## resuelto que lo espera. Mismo mecanismo que SWING_PAUSE: la velocidad se congela AL APRETAR y se
## aplica al vencer la pausa, así lo que sale es exactamente lo que el salto decidió y no algo
## recalculado un instante más tarde.
##
## `_pause_origin` es el estado del que salió la pausa: NONE (Wall Bounce), SLIDE o IMPULSE. No se
## vuelve a él —la pausa siempre termina en el rebote—, pero decide si mientras tanto seguís contando
## como pegado al muro (`is_sliding`) y en el carril (`is_impulsing`).
var _pause_origin := State.NONE
var _jump_hold_until := -999.0
var _pending_jump := Vector3.ZERO
var _pending_jump_normal := Vector3.ZERO
## Velocidad con la que el Wall Bounce recorre la pared durante su espera. En cero significa "clavado
## al muro", que es lo que hace el wall jump: un solo campo cubre los dos comportamientos.
var _pending_travel := Vector3.ZERO
## Techo al que apunta la rampa en ESTE enganche (sale del rango final según qué tan rasante llegaste).
var _slide_final_speed := 0.0
var _fall_hold_until := -999.0
var _impulse_velocity := Vector3.ZERO
var _impulse_surface: WallImpulseSurface
var _impulse_tuning: WallImpulseTuning
var _smoke: SmokeStylizedVFX
## Forma de la caja `WallSlideBox` del player: el ALCANCE del enganche asistido. NO reemplaza al
## contacto real — el slide de siempre (tocar la pared y pedirlo) sigue funcionando igual. Esta
## caja solo define desde qué distancia el botón te ACERCA al muro en vez de no hacer nada. Se
## toca entera desde el inspector: posición, rotación y `size` del BoxShape3D.
var _box_shape: CollisionShape3D

const ARROW_LENGTH := 2.0
var _arrow: MeshInstance3D
var _arrow_mesh: ImmediateMesh
var _arrow_material: StandardMaterial3D

func setup(body: Player) -> void:
	_body = body
	_smoke = body.get_node_or_null("WallSlideSmoke") as SmokeStylizedVFX
	_box_shape = body.get_node_or_null("WallSlideBox/CollisionShape3D") as CollisionShape3D
	_build_arrow()

## Única puerta de las transiciones. Lo que un estado deja al SALIR se limpia acá, así ningún camino
## de salida puede olvidarse de bajar sus datos: salir del columpio (a donde sea) suelta la cuerda,
## salir de la pausa descarta el rebote guardado. Lo que cada estado arma al ENTRAR lo hace quien lo
## pide, porque depende de con qué se entra (el filo, el salto, la velocidad de llegada).
func _change_state(next: State) -> void:
	if next == state:
		return
	var previous := state
	state = next
	if _is_swing_state(previous) and not _is_swing_state(next):
		_clear_swing()
	if previous == State.JUMP_PAUSE:
		_clear_pending_jump()
	state_changed.emit(previous, next)

static func _is_swing_state(value: State) -> bool:
	return value == State.SWING or value == State.SWING_PAUSE or value == State.SWING_FREE

## Tick del muro, antes del move. Cada estado tiene su tick y devuelve la velocidad horizontal que
## le entrega al motor; la vertical la escriben ellos mismos en `vertical_velocity`.
func apply_slide_velocity(horizontal_velocity: Vector3, input_dir: Vector3, delta: float) -> Vector3:
	if _body == null:
		return horizontal_velocity
	# El piso mata todo lo de pared, incluida una pausa a medio correr: aterrizar durante la espera
	# no puede dejarte un rebote guardado que salga después.
	if _body.is_on_floor():
		if state != State.NONE:
			cancel()
		return horizontal_velocity
	match state:
		State.NONE:
			return horizontal_velocity
		State.JUMP_PAUSE:
			# La pausa no mira el lock de ignorar: la puso el propio salto y tiene que poder vencer.
			return _tick_jump_pause(horizontal_velocity)
	if World.real_now() < _ignore_until:
		cancel()
		return horizontal_velocity
	match state:
		State.SLIDE:
			return _tick_slide(input_dir, delta)
		State.IMPULSE:
			return _tick_impulse(input_dir, delta)
		_:
			return _tick_swing(delta)

## SLIDE: la rampa, la caída, el freno y el giro con el stick. Es también la única puerta al carril:
## si la pared es una WallImpulseSurface y el stick da un rumbo, pasa a IMPULSE este mismo frame.
func _tick_slide(input_dir: Vector3, delta: float) -> Vector3:
	_update_wall_impulse(input_dir, wall_normal, delta)
	if state == State.IMPULSE:
		return _impulse_output()
	_tick_ramp(delta)
	_tick_fall(delta)
	_tick_input_brake(input_dir, delta)
	_steer_direction(input_dir, delta)
	return _slide_output()

## IMPULSE: Wall Impulse es un carril aparte con su propio acelerador, techo y altura sostenida:
## manda entero y la rampa del slide no interviene. Antes se mezclaban por suma, y eso hacía que el
## carril compitiera contra el drenaje del slide en vez de reemplazarlo.
func _tick_impulse(input_dir: Vector3, delta: float) -> Vector3:
	_update_wall_impulse(input_dir, wall_normal, delta)
	return _impulse_output()

func _impulse_output() -> Vector3:
	var impulse_horizontal := _impulse_velocity
	impulse_horizontal.y = 0.0
	return impulse_horizontal - wall_normal * _body.tuning.wall_slide_press_speed

## SWING / SWING_PAUSE / SWING_FREE: la rampa y la caída siguen corriendo (el arco acelera y se drena
## con ellas), pero el stick NO manda: el rumbo y la rapidez los decide el arco. Frenar le comería el
## vuelo, y peor, `_steer_direction` empieza reproyectando el rumbo contra el PLANO DE LA PARED — que
## después del salto es justo el plano al que el rumbo es perpendicular, así que lo aplastaba a casi
## nada. Tampoco se captura el carril: un columpio no se sube a un riel a mitad de arco.
func _tick_swing(delta: float) -> Vector3:
	_tick_ramp(delta)
	_tick_fall(delta)
	if _tick_ledge_swing():
		# El columpio se hizo cargo del cuerpo: o terminó en agarre (es de PlayerArmGrab), o se soltó
		# y le dejó el vuelo puesto como momentum. En los dos casos el slide no suma nada acá.
		return Vector3.ZERO
	return _slide_output()

## El rumbo sale inclinado hacia arriba (wall_slide_start_angle), así que tiene componente vertical:
## se entrega al motor por separado, más la caída acumulada. Acá vuelve solo la parte horizontal,
## más la presión contra la pared — sin ella el movimiento queda paralelo al muro, se pierde el
## contacto (is_on_wall) y el estado titila frame a frame.
func _slide_output() -> Vector3:
	_body.vertical_velocity = _slide_direction.y * _slide_speed + _fall_velocity
	var horizontal := _slide_direction * _slide_speed
	horizontal.y = 0.0
	if _is_swing_free:
		return horizontal  # despegado por el salto: presionar contra el muro anularía el despegue
	return horizontal - wall_normal * _body.tuning.wall_slide_press_speed

## FASE 1 — la rampa. Acelerás desde la velocidad inicial hacia la final a `wall_slide_acceleration`,
## y mientras tanto la pared te SOSTIENE: la gravedad no corre (_fall_velocity queda en cero), así
## que si el rumbo apunta hacia arriba subís limpio. Al tocar el techo se abre la fase 2.
func _tick_ramp(delta: float) -> void:
	if slide_phase != SlidePhase.RAMP:
		return
	var t := _body.tuning
	var accel := t.wall_slide_acceleration * _body.sprint_scale(PlayerSprint.WALL_SLIDE_ACCEL)
	_slide_speed = move_toward(_slide_speed, _slide_final_speed, accel * delta)
	if _slide_speed >= _slide_final_speed - 0.001:
		_slide_speed = _slide_final_speed
		_open_fall()

## Transicion RAMP → FALLING. La ventana de hold se arma SIEMPRE junto con el cambio de fase: antes
## los dos lugares que abren la caida (tocar el techo y frenar) repetian el par a mano, y ese par es
## justo lo que decide si el rebote todavia sale pleno.
func _open_fall() -> void:
	slide_phase = SlidePhase.FALLING
	_fall_hold_until = World.real_now() + _body.tuning.wall_slide_fall_hold_time

## FASE 2 — la caída. Arranca la gravedad y el slide NO se corta de golpe: aguanta
## `wall_slide_fall_hold_time` al 100% (ahí el wall jump sale pleno) y recién después se drena
## EXPONENCIALMENTE por vida media, así la potencia del rebote se degrada suave en vez de
## desplomarse al mínimo en dos frames. Si venías trepando, el mismo drenaje te apaga la subida:
## la trepada se agota sola y el arco se da vuelta sin ningún caso especial.
func _tick_fall(delta: float) -> void:
	if slide_phase != SlidePhase.FALLING:
		return
	var t := _body.tuning
	# `gravity` ya viene negativa; gravity_scale 1 = caída normal, 0 = no caés.
	_fall_velocity += t.gravity * t.wall_slide_gravity_scale * delta
	_fall_velocity = maxf(_fall_velocity, -t.wall_slide_max_fall_speed)
	if World.real_now() < _fall_hold_until:
		return
	# Vida media: cada `halflife` segundos queda la mitad. Independiente del framerate y, al ser
	# exponencial, nunca corta seco — sigue habiendo algo de slide aunque cuelgues mucho.
	_slide_speed *= pow(0.5, delta / maxf(0.01, t.wall_slide_fall_lateral_halflife))

## EL FRENO. Frena lo que apunta EN CONTRA DE TU RUMBO, y solo eso: pedir para atrás le come rapidez
## a la rampa y, como frenar abre la caída, te hace bajar antes. Adelante, arriba y abajo no frenan.
##
## Se mide contra `_slide_direction`, NO contra la normal de la pared. Medirlo contra la pared parece
## lo mismo mientras deslizás un solo muro, pero el input viene en coordenadas de cámara: al saltar
## al muro de enfrente, sostener "arriba" —que apuntaba al muro que dejaste— queda alineado con la
## normal del muro nuevo y frenaba a fondo sin que el jugador pidiera nada. Contra el rumbo, cada
## dirección del stick significa lo mismo en todas las paredes de la cadena.
##
## Frenar CIERRA la rampa (pasa a `SlidePhase.FALLING`) aunque no haya llegado al techo. Si no lo
## hiciera, la fase 1 te seguiría sosteniendo en el aire y frenar te dejaría flotando pegado al muro
## en vez de caer — justo lo contrario de lo que el freno promete.
func _tick_input_brake(input_dir: Vector3, delta: float) -> void:
	var flat := input_dir
	flat.y = 0.0
	if flat.length_squared() < 0.0001:
		return
	var lateral := _slide_direction
	lateral.y = 0.0
	if lateral.length_squared() < 0.0001:
		return
	# +1 = stick justo en contra del rumbo; 0 = perpendicular (hacia el muro o afuera); -1 = adelante.
	var against := -flat.normalized().dot(lateral.normalized())
	var t := _body.tuning
	# Solo frena lo que cae DENTRO del cono de atrás, y reescalado para que el borde del cono valga 0
	# y atrás puro valga 1. El cono no es cosmético: la cámara del slide no mira perpendicular al muro
	# sino corrida `wall_slide_yaw_offset` hacia el lado que vas dejando (ver CameraRig), así que
	# "arriba" en el stick SIEMPRE trae algo de componente hacia atrás. Sin el cono ese resto frena, y
	# sostener arriba entre muro y muro se sentía como un freno que el jugador nunca pidió.
	var edge := cos(deg_to_rad(clampf(t.wall_slide_brake_angle, 1.0, 179.0)))
	if against <= edge:
		return
	var authority := (against - edge) / maxf(0.001, 1.0 - edge)
	_slide_speed = maxf(0.0, _slide_speed - t.wall_slide_brake_back * authority * delta)
	if slide_phase == SlidePhase.RAMP:
		_open_fall()

## El input solo REDIRIGE el rumbo a lo largo de la pared, con la autoridad de
## `wall_slide_steer_control`; la rapidez la manda la rampa (y se la come el freno). Ese es el punto
## del rediseño: la salida del slide queda anclada a un techo conocido y encadenar converge.
##
## Solo elige el LADO: la componente del stick que no va a lo largo del muro se ignora acá porque ya
## la consumió _tick_input_brake. El giro trabaja SOLO sobre la parte horizontal del rumbo y la
## inclinación se reconstruye igual al final — el stick nunca toca la altura. Esa separación hace que
## `wall_slide_start_angle` sea la única fuente de subida — sin ella, girar hacia un objetivo
## horizontal iría aplanando la subida sola, y hacia dónde deslizás terminaría decidiendo cuánto
## subís.
func _steer_direction(input_dir: Vector3, delta: float) -> void:
	if _slide_direction.length_squared() < 0.0001:
		return
	_reproject_direction()
	var steer := _wall_tangent_vector(input_dir, wall_normal)
	if steer.length_squared() < 0.0001:
		return
	var climb := _slide_direction.y
	var lateral := _slide_direction
	lateral.y = 0.0
	if lateral.length_squared() < 0.0001:
		return
	lateral = lateral.normalized().move_toward(
			steer.normalized(), _body.tuning.wall_slide_steer_control * delta)
	if lateral.length_squared() < 0.0001:
		return
	_slide_direction = _rebuild_direction(lateral.normalized(), climb)

## Reproyecta el rumbo sobre la pared ACTUAL conservando su forma (el lado hacia el que va y cuánto
## sube). Hace falta en paredes curvas: conservar el vector mundial original iría metiendo velocidad
## CONTRA el muro y el deslice se frenaría solo, sin que ningún input lo pida.
func _reproject_direction() -> void:
	var lateral := _slide_direction
	lateral.y = 0.0
	if lateral.length_squared() < 0.0001:
		return
	var tangent := Vector3.UP.cross(wall_normal)
	tangent.y = 0.0
	if tangent.length_squared() < 0.0001:
		return
	tangent = tangent.normalized()
	if tangent.dot(lateral) < 0.0:
		tangent = -tangent
	_slide_direction = _rebuild_direction(tangent, _slide_direction.y)

## Rearma el rumbo unitario a partir de un lado horizontal y la altura que tenía: `climb` sobrevive
## intacto a cualquier giro, así la inclinación del enganche es lo único que decide cuánto subís.
func _rebuild_direction(lateral: Vector3, climb: float) -> Vector3:
	var flat := sqrt(maxf(0.0, 1.0 - climb * climb))
	return (lateral * flat + Vector3.UP * climb).normalized()

## Proyecta un vector del mundo (la velocidad con la que llegás, o el input) sobre la pared: queda
## SOLO lo que va a lo largo del muro. Lo que empuja contra la pared no aporta rumbo — antes se
## doblaba hacia arriba y era la trepada; ahora lo consume el freno (_tick_input_brake).
##
## Que el resultado sea siempre horizontal es lo que garantiza que el stick NO PUEDA SUBIRTE: la
## única inclinación del sistema la pone `wall_slide_start_angle` al enganchar.
func _wall_tangent_vector(v: Vector3, normal: Vector3) -> Vector3:
	var flat := v
	flat.y = 0.0
	var along := flat.slide(normal)
	along.y = 0.0
	return along

## Ya no recibe el input: la única decisión que lo miraba era soltarse del muro con el stick, y esa
## se fue. Lo que el stick todavía hace (elegir el lado, frenar) pasa por apply_slide_velocity.
func update_after_move(horizontal_velocity: Vector3) -> void:
	if _body == null:
		return
	# El contacto se recalcula entero cada frame: cada return de acá abajo significa "no hay pared
	# a la que engancharse ahora", y la animación tiene que apagarse igual que el slide.
	can_attach = false
	contact_normal = Vector3.ZERO
	# Va antes que todo, columpio incluido: chocar de frente corta el slide pase lo que pase.
	if _try_head_on_stop(horizontal_velocity):
		return
	# EXCEPCIÓN del columpio: colgado de la cuerda no te suelta nada del entorno — ni perder la
	# pared, ni rozar el piso, ni cuánto te alejaste del filo. Mientras el eje viva el contacto no
	# decide, y el plano de giro se queda con la última normal conocida. Lo que sí lo corta son
	# acciones del jugador (soltar el botón, saltar, dashear) y llegar a la cornisa.
	if is_ledge_swinging:
		# Saltando ya no hay contacto que anunciar: te despegaste, así que la pose contra la pared
		# tiene que apagarse igual que el resto del estado de slide.
		can_attach = state == State.SWING
		contact_normal = wall_normal if can_attach else Vector3.ZERO
		return
	if World.real_now() < _ignore_until or _body.is_on_floor():
		cancel()
		return

	var normal: Vector3 = _find_wall_normal()
	var has_wall := normal.length_squared() >= 0.0001 and _body.is_on_wall()
	# Enganche asistido: no llegaste a tocar la pared, pero la caja la ve y pediste el slide con el
	# botón. Entonces el pedido te ACERCA al muro en vez de perderse. Solo se consulta acá: con
	# contacto real el camino de siempre ya resolvió y esto ni se mira.
	# Solo se engancha desde NONE: en la pausa de un Wall Bounce el rebote ya es dueño del cuerpo, y
	# armar un slide debajo de él dejaba las dos cosas vivas a la vez.
	var can_engage := state == State.NONE
	var assisted := false
	if not has_wall and can_engage and _has_request():
		normal = _snap_to_box_wall()
		if normal.length_squared() >= 0.0001:
			has_wall = true
			assisted = true
	if not has_wall:
		# Contacto perdido: ventana de gracia (coyote) antes de cortar, así el estado no
		# titila en esquinas o micro-separaciones; se mantiene con la última normal conocida.
		if is_sliding and World.real_now() < _grace_until:
			# El slide sigue vivo con la última normal conocida, así que el contacto visual también:
			# si no, la pose parpadearía en cada micro-separación que la gracia existe para tapar.
			can_attach = true
			contact_normal = wall_normal
			_place_smoke(wall_normal)
			return
		_carry_impulse_into_air()
		cancel()
		return

	var push_speed := horizontal_velocity.dot(-normal)
	# Para ENGANCHAR hace falta empuje real contra la pared; ya deslizando se mantiene solo.
	# El enganche asistido no pasa por acá: el empuje es el precio de LLEGAR al muro, y al snap
	# ya lo pagaste con el botón. Cobrarlo igual dejaría al jugador pegado a la pared sin slide,
	# que es peor que no haberlo acercado.
	if not is_sliding and not assisted and push_speed < _body.tuning.wall_slide_min_push_speed:
		return
	# Desde acá el enganche está habilitado y solo falta el botón: es exactamente lo que la pose
	# contra la pared anuncia. Se marca ANTES del pedido a propósito — sin esto la animación
	# dependería del input y dejaría de ser un aviso previo.
	can_attach = true
	contact_normal = normal
	_place_smoke(normal)
	# ...y además pedirlo con el botón. Rozar una pared en el aire ya no te pega solo: el slide es
	# una acción que se ejecuta, no un estado en el que se cae. Se consume el pedido al enganchar
	# para que un toque valga UN enganche y no quede armado el resto de la ventana.
	if not is_sliding and (not can_engage or not _consume_request()):
		return

	var was_sliding := is_sliding
	wall_normal = normal
	_grace_until = World.real_now() + _body.tuning.wall_slide_release_grace
	if not was_sliding:
		# NONE → SLIDE: es el único camino de entrada al enganche. La sub-fase la siembra
		# _begin_slide (RAMP, o FALLING directo si la llegada no dejó rumbo).
		_change_state(State.SLIDE)
		_begin_slide(horizontal_velocity)
		_set_smoke(true)
	_set_impulse_surface(_find_wall_impulse_surface())
	_update_arrow()

## Arma la rampa al enganchar. Un solo numero (`frac`, que tan rasante llegaste medido contra
## `wall_slide_entry_speed_min/max`) elige a la vez el arranque Y el techo: llegar lanzado te da un
## tramo mas rapido y ademas apuntando mas alto. La RAPIDEZ es absoluta, no se le suma a la que traias — por eso
## encadenar paredes ya no acumula: entres con 5 o con 40, la rampa termina en el mismo techo.
## Lo que traias no se tira: define el rumbo y donde caes dentro de los dos rangos.
func _begin_slide(horizontal_velocity: Vector3) -> void:
	var t := _body.tuning
	# De la velocidad de llegada solo cuenta lo que va A LO LARGO del muro: llegar rasante desliza,
	# llegar de frente perpendicular no siembra rumbo y cae directo a la fase 2. Lo que empujaba
	# contra la pared ya no sube — el slide no trepa.
	var entry := _wall_tangent_vector(horizontal_velocity, wall_normal)
	var entry_speed := entry.length()
	# Re-sembrar la rampa NO cambia de estado: `apply_sprint_boost_entry` puede caer acá con el Wall
	# Impulse activo (un bloque de sprint pegado a una pared marcada), y ahí manda el riel. Los
	# números de la rampa se recalculan igual, pero quedan dormidos hasta que el carril muera con el
	# enganche. La transición a SLIDE la hace quien engancha, no esto.
	var keeps_rail := is_impulsing
	if not keeps_rail:
		slide_phase = SlidePhase.RAMP
	_fall_hold_until = -999.0
	_fall_velocity = 0.0
	if entry_speed <= 0.1:
		# Llegada sin velocidad util en ninguna direccion del plano: no hay rumbo que sembrar, asi
		# que se pasa directo a la fase de caida en vez de inventar uno.
		_slide_direction = Vector3.ZERO
		_slide_speed = 0.0
		_slide_final_speed = 0.0
		if not keeps_rail:
			_open_fall()
		return
	var frac := 1.0
	if t.wall_slide_entry_speed_max > t.wall_slide_entry_speed_min:
		frac = clampf(inverse_lerp(
				t.wall_slide_entry_speed_min, t.wall_slide_entry_speed_max, entry_speed), 0.0, 1.0)
	# El rumbo sale inclinado hacia arriba `wall_slide_start_angle`: es el "poquito para arriba" de
	# cada enganche, y la ÚNICA subida del sistema. Se fija acá y no se toca más — el stick puede
	# cambiar el lado, nunca la altura.
	# Corriendo el angulo es OTRO (sprint_wall_slide_start_angle) y se interpola contra el nivel en vez
	# de cambiar de golpe, asi enganchar a medio sprint da un arranque intermedio como el resto de los
	# canales. El stick sigue sin poder tocarlo: solo elige el lado, y hacia atras frena.
	var start_angle := lerpf(
			t.wall_slide_start_angle, t.sprint_wall_slide_start_angle, _body.sprint_level())
	var angle := deg_to_rad(clampf(start_angle, 0.0, 89.0))
	_slide_direction = (entry / entry_speed) * cos(angle) + Vector3.UP * sin(angle)
	_slide_speed = lerpf(t.wall_slide_initial_speed_min, t.wall_slide_initial_speed_max, frac) \
			* _body.sprint_scale(PlayerSprint.WALL_SLIDE_INITIAL)
	_slide_final_speed = lerpf(t.wall_slide_final_speed_min, t.wall_slide_final_speed_max, frac) \
			* _body.sprint_scale(PlayerSprint.WALL_SLIDE_FINAL)
	# Red de seguridad de tuning: con un final por debajo del inicial la rampa FRENARIA en vez de
	# acelerar, que no es lo que nadie espera al mover esos knobs. Se aplana a "no acelera".
	_slide_final_speed = maxf(_slide_final_speed, _slide_speed)

## Reproduce la entrada que habría tenido el slide si el sprint ya estuviera activo antes de tocar
## el muro. El bloque se detecta después de move_and_slide, así que primero recupera el boost
## horizontal de llegada y recién después vuelve a sembrar la rampa; _begin_slide aplica sobre esa
## llegada todos los canales WALL_SLIDE_* ahora que PlayerSprint ya está a nivel pleno.
func apply_sprint_boost_entry(horizontal_velocity: Vector3) -> void:
	if _body == null or not is_sliding:
		return
	var boosted_entry := horizontal_velocity
	boosted_entry.y = 0.0
	boosted_entry *= _body.sprint_scale(PlayerSprint.MOVE_SPEED)
	_begin_slide(boosted_entry)

## Toque del botón de wall slide. Solo ARMA el pedido: el enganche real lo resuelve
## update_after_move cuando además haya pared y empuje contra ella.
func request_slide() -> void:
	if _body == null:
		return
	_request_until = World.real_now() + _body.tuning.wall_slide_request_buffer

## True si hay un pedido vigente, SIN gastarlo. El enganche asistido lo consulta antes de mover el
## cuerpo: si el snap no encuentra pared, el pedido tiene que seguir vivo para el resto de su
## ventana — acercarse a un muro que no estaba no puede costarte el toque del botón.
func _has_request() -> bool:
	return World.real_now() < _request_until

## True si hay un pedido vigente, y lo gasta.
func _consume_request() -> bool:
	if World.real_now() >= _request_until:
		return false
	_request_until = -999.0
	return true

func try_wall_jump(input_dir: Vector3) -> bool:
	if _body == null:
		return false
	# Ya hay un rebote esperando en la pausa: el botón se consume y no pasa nada más. Sin esto, dar
	# salto durante la pausa recalculaba el rebote con la rampa ya en cero —o sea, el mínimo— y de
	# paso estiraba la espera. Machacar el botón no puede castigarte por haber saltado bien.
	if state == State.JUMP_PAUSE:
		return true
	var normal := wall_normal
	if is_ledge_swinging:
		# Colgado de la cuerda el salto es el wall jump de siempre —te DESPEGA del muro— pero sin
		# soltar el eje. Es la diferencia con el rebote normal: ahí salías disparado y listo, acá la
		# cuerda te retiene, convierte ese empuje hacia afuera en giro, y por eso terminás pasando
		# POR ENCIMA del punto en vez de alejarte de él.
		#
		# El plano del arco deja de ser la pared y pasa a contener el salto: eso es todo el truco.
		var radial := _body.global_position - _swing_center
		if radial.length_squared() < 0.0001:
			return true  # encima del eje no hay cuerda que tensar: el salto no tiene de qué agarrarse
		var rope := radial.normalized()
		# La cuerda NO SE ESTIRA: de la velocidad resultante se descarta lo que va a lo largo de ella
		# y sobrevive solo lo que gira. Lo de afuera del muro no se pierde, cambia de plano.
		# El ángulo es FIJO (`ledge_swing_jump_angle`), no el del rebote normal: salís igual vengas
		# como vengas. La rapidez del arco decide con cuánta FUERZA salís, nunca hacia dónde: se suma
		# a la potencia del tuning SOBRE LA MISMA DIRECCIÓN. Antes se sumaba como vector y el giro
		# te torcía la salida, así que el ángulo terminaba dependiendo de la velocidad.
		var t: ArmTuning = _body.arm.tuning
		var jump := _wall_jump_velocity(normal, -1.0, deg_to_rad(t.ledge_swing_jump_angle))
		var power := jump.length() + _slide_speed
		power *= t.ledge_swing_jump_power_percent * 0.01
		# El rumbo sale HORIZONTAL: la vertical del wall jump ya entro en la magnitud, y sumarla
		# tambien como direccion la contaria dos veces. A 90 grados esto es la normal exacta.
		var dir := jump
		dir.y = 0.0
		if dir.length_squared() < 0.0001:
			dir = normal
		var vel := dir.normalized() * power
		vel -= rope * vel.dot(rope)
		if vel.length_squared() < 0.0001:
			return true  # salto puramente radial: se lo comió la tensión entera
		_slide_speed = vel.length()
		_slide_direction = vel.normalized()
		# La salida queda EN ESPERA: el arco ya está resuelto (rumbo, eje, rapidez) pero no corre
		# hasta que la pausa termine. Así lo que sale después de la pausa es exactamente lo que el
		# salto decidió, y no algo recalculado con el estado de un segundo más tarde.
		_swing_launch_speed = _slide_speed
		_swing_hold_until = World.real_now() + t.ledge_swing_jump_pause
		# La cámara NO se toca acá: mientras la cuerda te sostenga se queda donde estaba. El arco da
		# vueltas, y cualquier encuadre que lo persiga gira con él; el único momento en que hay una
		# dirección que valga la pena mostrar es al soltarse (ver `release_ledge_swing`).
		_swing_axis = rope.cross(_slide_direction).normalized()
		# SWING / SWING_FREE → SWING_PAUSE. Volver a saltar ya despegado también re-arma la pausa.
		_change_state(State.SWING_PAUSE)
		_refresh_swing_side()  # el salto cambió el plano: el lado desde el que venís también cambia
		_body.spawn_traversal_bounce_vfx(_body.global_position - normal * 0.35, normal)
		# Sin `cancel()` ni locks a propósito: no salís del slide, seguís colgado del mismo filo.
		return true
	# WALL BOUNCE: no venías deslizando, solo tocás la pared y saltás. Es un gesto propio —de paso,
	# no el remate de una rampa ejecutada— así que tiene su pausa y su potencia aparte.
	var is_wall_bounce := not is_sliding
	if is_wall_bounce:
		if not _body.wall_bounce_enabled:
			return false
		# El slide puede haberse cortado justo este frame: si sigue habiendo pared
		# real, el salto igual es rebote hacia afuera, nunca un impulso vertical puro.
		if World.real_now() < _ignore_until or _body.is_on_floor():
			return false
		normal = _find_wall_normal() if _body.is_on_wall() else Vector3.ZERO
		# Enganche asistido, el mismo del slide: sin contacto real pero con la caja viendo un muro,
		# el salto te ACERCA a él y rebota. El recorrido y el lanzamiento leen `approach_velocity`,
		# que el snap no toca: sale el rebote de la velocidad con la que venías, no la del tp.
		var assisted := normal.length_squared() < 0.0001
		if assisted:
			normal = _probe_box_wall()
		if normal.length_squared() < 0.0001:
			return false
		# Solo rebota quien lo pide: el stick tiene que apuntar a la pared. Se mira ANTES del snap
		# para no acercar al jugador a un muro del que no va a rebotar.
		if not _stick_toward_wall(input_dir, normal):
			return false
		if assisted:
			normal = _snap_to_box_wall()
			if normal.length_squared() < 0.0001:
				return false
	return _start_jump(normal, is_wall_bounce)

## Despegue del Wall Bounce contra una PENDIENTE (PlayerFloorSlide): la ladera hace de muro, con
## su normal 3D. La pausa NO vive aca — la cumple el slide de pendiente, que te mantiene pegado a la
## ladera mientras tanto —, asi que esto es solo la mitad que despega: la reflexion de como venias
## deslizando (`approach_velocity`), con la potencia del Wall Bounce, sus locks y su estela.
func fire_slope_bounce(normal: Vector3) -> void:
	if _body == null or normal.length_squared() < 0.0001:
		return
	normal = normal.normalized()
	_fire_wall_jump(_wall_bounce_launch(normal), normal, false)

## Segunda mitad del salto contra el muro, ya con la normal resuelta: arma el recorrido y el
## lanzamiento, y los suelta al toque o despues de la pausa. La comparten el wall jump, el Wall
## Bounce y el Wall Bounce desde una pendiente.
func _start_jump(normal: Vector3, is_wall_bounce: bool) -> bool:
	# El Wall Bounce no sale del mismo molde que el wall jump: primero RECORRE la pared siguiendo el
	# rumbo con el que llegaste, y recién después despega, perpendicular pero heredando la
	# inclinación de ese recorrido. Las dos cosas se resuelven acá, al apretar.
	var travel := Vector3.ZERO
	var launch := Vector3.ZERO
	if is_wall_bounce:
		travel = _wall_bounce_travel(normal)
		launch = _wall_bounce_launch(normal)
	else:
		launch = _wall_jump_velocity(normal)
	# PAUSA: el rebote ya está resuelto, pero no te mueve todavía. En el wall jump el cuerpo se queda
	# clavado al muro; en el Wall Bounce recorre la pared (ver `_tick_jump_pause`). Congelar la
	# velocidad ACÁ y no recalcularla al soltar es lo que hace que salga exactamente el salto que
	# pediste: durante la espera la rampa no corre, así que recalcularla después entregaría el
	# mínimo justo por haber esperado.
	var t_pause := _body.tuning.wall_bounce_pause if is_wall_bounce \
			else _body.tuning.wall_slide_wall_jump_pause
	if t_pause > 0.0:
		# SLIDE / IMPULSE / NONE (Wall Bounce) → JUMP_PAUSE. El origen se guarda ANTES de cambiar.
		_pause_origin = state
		_change_state(State.JUMP_PAUSE)
		_pending_jump = launch
		_pending_jump_normal = normal
		_pending_travel = travel
		_jump_hold_until = World.real_now() + t_pause
		_slide_speed = 0.0
		_fall_velocity = 0.0
		# El golpe visual sale al APRETAR, no al despegar: es lo que hace legible la pausa — se ve
		# que rebotaste y recién después salís.
		_body.spawn_traversal_bounce_vfx(_body.global_position - normal * 0.35, normal)
		_hold_jump_facing(launch)  # durante la pausa ya encarás hacia donde vas a salir
		return true
	_fire_wall_jump(launch, normal, true)
	return true

## Aplica el rebote y cierra el slide. Sale del salto instantáneo y del vencimiento de la pausa, así
## los dos caminos entregan exactamente la misma velocidad, los mismos locks y el mismo encare.
## `spawn_vfx` es false cuando el golpe visual ya salió al apretar (ver la pausa en try_wall_jump).
func _fire_wall_jump(launch: Vector3, normal: Vector3, spawn_vfx: bool) -> void:
	# Suena al DESPEGAR, no al apretar: wall jump, Wall Bounce y Wall Bounce de pendiente.
	Sfx.play(_body, Sfx.Event.JUMP)
	# El rebote lo genera el propio momentum del jugador, así que su techo sí sube con el sprint
	# (a diferencia de un bloque de launch, que debe entregar siempre la misma distancia).
	_body.set_momentum(Vector3(launch.x, 0.0, launch.z), true)
	_body.vertical_velocity = launch.y
	if spawn_vfx:
		_body.spawn_traversal_bounce_vfx(_body.global_position - normal * 0.35, normal)
	# Los locks cuentan desde el DESPEGUE, no desde el botón: la pausa no se come el lock.
	_ignore_until = World.real_now() + _body.tuning.wall_slide_wall_jump_lock_time
	_move_lock_until = World.real_now() + _body.tuning.wall_slide_wall_jump_lock_time
	_hold_jump_facing(launch)
	cancel()
	# Trails de viento corporal con gradiente de brillo: salen al DESPEGAR, no al apretar.
	if _body.body_wind_trail != null:
		_body.body_wind_trail.burst()

## JUMP_PAUSE: la espera tiene el cuerpo tomado y al vencer suelta el rebote guardado (→ NONE, por
## el `cancel()` de `_fire_wall_jump`). Durante la espera la rampa, la caída, el freno y el carril no
## avanzan — el slide existe pero está congelado.
##
## Quién mueve el cuerpo mientras tanto lo dice `_pending_travel`: en cero (wall jump) queda clavado
## al muro, y con rumbo (Wall Bounce) recorre la pared. La vertical la pone el recorrido, así que en
## el wall jump sale cero sola y no hace falta un caso aparte.
func _tick_jump_pause(horizontal_velocity: Vector3) -> Vector3:
	if World.real_now() < _jump_hold_until:
		_slide_speed = 0.0
		_fall_velocity = 0.0
		_body.vertical_velocity = _pending_travel.y
		# El recorrido del Wall Bounce viaja por `velocity`, así que lo frena la geometría como a
		# cualquier movimiento: raspar hacia una esquina no te mete dentro del mundo. La presión
		# contra la pared sigue puesta, o el propio recorrido te despegaría del muro.
		return Vector3(_pending_travel.x, 0.0, _pending_travel.z) \
				- _pending_jump_normal * _body.tuning.wall_slide_press_speed
	_fire_wall_jump(_pending_jump, _pending_jump_normal, false)
	return horizontal_velocity  # la espera venció y el rebote ya salió

## Datos de JUMP_PAUSE. Lo llama `_change_state` al salir de la pausa, por el camino que sea.
func _clear_pending_jump() -> void:
	_pause_origin = State.NONE
	_pending_jump = Vector3.ZERO
	_pending_jump_normal = Vector3.ZERO
	_pending_travel = Vector3.ZERO
	_jump_hold_until = -999.0

## Rebote de wall jump desde un apoyo que no es la pared misma: hoy el agarre del Brazo
## (ver PlayerArmGrab, potencia plena). Rapidez y subida salen de los `max` del tuning escalados por
## `power_percent` (con sprint encima), pero el RUMBO lo elige el jugador: `aim` es el stick ya
## relativo a camara. Sin stick sale hacia `outward`, la direccion en la que el apoyo sale del muro.
##
## No reusa `_wall_jump_velocity` a proposito: ese reparte la salida entre alejarse del muro y seguir
## tu rumbo lateral, que es lo correcto deslizando. Colgado de un punto no hay rampa ni rumbo previo,
## y esa mezcla terminaba empujando contra la pared en vez de hacia donde apunta el jugador.
## `elevation_deg` >= 0 redistribuye la MISMA fuerza a ese ángulo sobre el horizonte, en vez del
## reparto h_max/v_max. Lo pide el empujón del dodge aéreo (ver PlayerDash.dodge).
## `sound` es lo que suena al salir: salto en todos los casos (rol, dash jump, stab, Brazo, bloque
## verde) menos el empujón del dodge aéreo, que es un dodge y suena a dash.
func launch_from_support(outward: Vector3, aim := Vector3.ZERO, power_percent := 100.0,
		elevation_deg := -1.0, sound: Sfx.Event = Sfx.Event.JUMP) -> void:
	if _body == null:
		return
	Sfx.play(_body, sound)
	var normal := outward.normalized() if outward.length_squared() > 0.0001 else Vector3.ZERO
	var direction := Vector3(aim.x, 0.0, aim.z)
	if direction.length_squared() < 0.0001:
		direction = Vector3(normal.x, 0.0, normal.z)
	if direction.length_squared() < 0.0001:
		direction = _body.forward()
	direction = direction.normalized()
	var t := _body.tuning
	var power_frac := maxf(0.0, power_percent) * 0.01  # el rebote del rol puede pasar el 100 %
	var h_speed := t.wall_slide_wall_jump_h_max * power_frac * _body.sprint_scale(PlayerSprint.WALL_JUMP_H)
	var v_speed := t.wall_slide_wall_jump_v_max * power_frac * _body.sprint_scale(PlayerSprint.WALL_JUMP_V)
	if elevation_deg >= 0.0:
		var power := Vector2(h_speed, v_speed).length()
		var elevation := deg_to_rad(elevation_deg)
		h_speed = power * cos(elevation)
		v_speed = power * sin(elevation)
	_body.set_momentum(direction * h_speed, true)
	_body.vertical_velocity = v_speed
	_body.spawn_traversal_bounce_vfx(_body.global_position - direction * 0.35, direction)
	_ignore_until = World.real_now() + _body.tuning.wall_slide_wall_jump_lock_time
	_move_lock_until = World.real_now() + _body.tuning.wall_slide_wall_jump_lock_time
	_hold_jump_facing(direction * h_speed + Vector3.UP * v_speed)
	cancel()

## Velocidad de lanzamiento del wall jump para una normal de pared dada: xz = empuje horizontal
## (dirección + rapidez), y = subida. La usan tanto el salto real como la flecha de debug, así nunca
## difieren.
##
## Todo sale de UNA fracción 0-1 (ver _wall_jump_power_frac): rapidez horizontal, subida y ángulo se
## interpolan con ella entre su mínimo y su máximo. Sin multiplicadores ni pisos por separado — por
## eso el rebote no puede escalar solo entre paredes: su techo es un número fijo, no algo que dependa
## de con cuánta velocidad llegaste.
## `forced_frac` 0-1 saltea la medicion de la rampa y usa esa potencia tal cual. Lo pide el agarre
## del Brazo, que sale SIEMPRE a rebote pleno (ver launch_from_support): colgado no hay rampa que
## medir, y medirla daria el minimo justo cuando el salto tiene que ser el mas fuerte.
## `forced_angle` en radianes fuerza el ángulo de salida y saltea el lerp. Lo pide el salto del
## columpio, que sale SIEMPRE perpendicular (90°) sin importar la potencia: ahí el ángulo no es una
## lectura de qué tan rasante venías, es lo que despega el arco del muro.
func _wall_jump_velocity(normal: Vector3, forced_frac := -1.0, forced_angle := -1.0) -> Vector3:
	var t := _body.tuning
	var frac := _wall_jump_power_frac(normal) if forced_frac < 0.0 else clampf(forced_frac, 0.0, 1.0)
	var along := _along_wall_velocity(normal)

	# Ángulo de salida medido DESDE LA CARA de la pared: a rebote pleno salís al `min_angle` (rasante,
	# nunca menos, para no rozar el muro); sin velocidad lateral salís perpendicular (90°, para atrás).
	var angle := lerpf(PI * 0.5, deg_to_rad(t.wall_slide_wall_jump_min_angle), frac)
	if forced_angle >= 0.0:
		angle = forced_angle
	var exit_dir := normal
	if along.length() > 0.001:
		# sin(angle) = componente hacia afuera del muro; cos(angle) = componente hacia tu rumbo.
		exit_dir = (normal * sin(angle) + along.normalized() * cos(angle)).normalized()

	var speeds := _wall_jump_speeds(frac)
	return exit_dir * speeds.x + Vector3.UP * speeds.y

## Cuánto empuja el rebote para una fracción 0-1: `x` = rapidez horizontal, `y` = subida. La
## comparten el wall jump y el Wall Bounce, que difieren en hacia DÓNDE salen pero no en con cuánta
## fuerza.
##
## Los rangos salen de la PARED si estás en un carril Wall Impulse, y del player si no. Un carril
## rápido tiene que poder tirarte más lejos que un muro común sin tocar el PlayerTuning; el ÁNGULO
## en cambio siempre lo manda el player, porque es forma de movimiento del personaje y no una
## propiedad de la superficie.
func _wall_jump_speeds(frac: float) -> Vector2:
	var t := _body.tuning
	var h_min := t.wall_slide_wall_jump_h_min
	var h_max := t.wall_slide_wall_jump_h_max
	var v_min := t.wall_slide_wall_jump_v_min
	var v_max := t.wall_slide_wall_jump_v_max
	if _impulse_tuning != null:
		h_min = _impulse_tuning.wall_jump_h_min
		h_max = _impulse_tuning.wall_jump_h_max
		v_min = _impulse_tuning.wall_jump_v_min
		v_max = _impulse_tuning.wall_jump_v_max
	# El sprint escala min y max a la vez, así el rango entero se corre sin deformarse (escalar solo
	# el max haría que correr cambie la FORMA de la progresión y no solo su magnitud).
	return Vector2(
			lerpf(h_min, h_max, frac) * _body.sprint_scale(PlayerSprint.WALL_JUMP_H),
			lerpf(v_min, v_max, frac) * _body.sprint_scale(PlayerSprint.WALL_JUMP_V))

## Velocidad del RECORRIDO del Wall Bounce: hacia dónde raspa la pared y a qué rapidez, antes de
## salir. El rumbo es tu velocidad proyectada sobre el plano del muro CON LA VERTICAL PUESTA — y no
## `_along_wall_velocity`, que la aplana: con esa medición un rumbo a 45° hacia arriba no existiría
## y todos los recorridos saldrían horizontales.
##
## Sin rumbo utilizable sube, y eso es lo que convierte chocar de frente contra un muro en trepar un
## toque: el gesto siempre tiene a dónde ir, aunque llegues perpendicular.
##
## La distancia sale de tu rapidez sobre el plano, entre `travel_min` y `travel_max`, interpolada por
## un rango de velocidad PROPIO y en m/s (`travel_speed_min`/`_max`). No comparte la saturación de la
## potencia a propósito: la potencia se mide contra el techo del slide porque compite con el wall
## jump, mientras que la distancia es una promesa métrica que hay que poder leer sobre el nivel.
## Se cubre entera en `wall_bounce_pause`: el tiempo es fijo y tuneable, lo que varía con la
## velocidad es cuánto terreno cubrís en él.
## Piso de angulo del Wall Bounce: un rumbo por debajo de `wall_bounce_min_exit_angle` se levanta
## HASTA ese angulo, conservando su rumbo horizontal.
##
## No es un recorte de la reflexion, es su unica excepcion, y nacio porque la reflexion pura tiene
## un agujero: la vertical es tangente a una pared vertical, o sea que `bounce` no la toca y llegar
## cayendo devolvia caer. El gesto se rompia justo en el momento en que mas se lo busca — venis
## cayendo y la pared, en vez de salvarte, te escupia mas abajo todavia.
##
## Por encima del piso la reflexion queda intacta: entras a 45 subiendo, salis a 45 subiendo; a 10,
## a 10; de frente, de frente. Solo lo que apuntaria por debajo se apoya en el. En cero el piso es
## el horizonte —lo minimo es salir recto— y subirlo convierte el gesto en uno de ganar altura.
##
## Corrige el ANGULO y CONSERVA el largo: la potencia que ya decidio quien llama no se toca, asi que
## mover el piso no cambia cuanto empuja el rebote, solo hacia donde. Sin nada horizontal sobre lo
## que apoyarse (caida a plomo contra el muro) devuelve `fallback`, que es la normal en el
## lanzamiento y arriba en el recorrido.
func _apply_min_angle(direction: Vector3, fallback: Vector3) -> Vector3:
	var flat := Vector3(direction.x, 0.0, direction.z)
	var flat_length := flat.length()
	var min_angle := deg_to_rad(_body.tuning.wall_bounce_min_exit_angle)
	if atan2(direction.y, flat_length) >= min_angle:
		return direction
	if flat_length < 0.0001:
		return fallback
	return (flat / flat_length * cos(min_angle) + Vector3.UP * sin(min_angle)) 			* direction.length()

func _wall_bounce_travel(normal: Vector3) -> Vector3:
	var t := _body.tuning
	# `approach_velocity` y no `velocity`, por lo mismo que la reflexión (ver `_wall_bounce_launch`):
	# la velocidad de después del move viene recortada contra la pared, así que llegar de frente y a
	# toda velocidad marcaría casi cero y daría siempre el recorrido más corto.
	var plane := _body.approach_velocity.slide(normal)
	var speed := plane.length()
	var direction := plane.normalized() if speed >= t.wall_bounce_travel_dir_min_speed else Vector3.UP
	# Mismo piso de angulo que el lanzamiento: llegar cayendo no puede hacerte BAJAR por el muro
	# durante la espera. Se corrige el rumbo, no la rapidez: la caida sigue contando para cuanto
	# terreno cubris, solo que lo cubris de costado (o trepando, si el piso esta arriba de cero) en
	# vez de hacia el pozo.
	direction = _apply_min_angle(direction, Vector3.UP)
	# Rango de velocidad EXPLÍCITO y en m/s, no el techo saturado del slide que usa la potencia: la
	# distancia es una promesa métrica que hay que poder leer en el nivel, y derivarla de dos knobs
	# de otro grupo obligaba a hacer la cuenta a mano para saber a qué rapidez daba cada metro.
	# También la despega del sprint: corriendo cubrís más porque llegás más rápido, no porque el
	# techo se te haya movido.
	var speed_max := maxf(t.wall_bounce_travel_speed_min + 0.001, t.wall_bounce_travel_speed_max)
	var frac := clampf(inverse_lerp(t.wall_bounce_travel_speed_min, speed_max, speed), 0.0, 1.0)
	var distance := lerpf(t.wall_bounce_travel_min, t.wall_bounce_travel_max, frac)
	return direction * (distance / maxf(0.01, t.wall_bounce_pause))

## Lanzamiento del Wall Bounce: REFLEJA tu rumbo en la pared, como una bola de billar. El ángulo de
## salida es el de entrada medido contra el muro — entrás a 45°, salís a 45°; a 10°, salís a 10° y
## seguís casi de largo; a 90° (de frente), salís a 90°, recto para atrás.
##
## La componente contra la pared se invierte y la tangencial se conserva entera, vertical incluida:
## por eso llegar subiendo hace salir subiendo sin que haga falta heredar la inclinación por
## separado. La reflexión ya la trae.
##
## Con UNA sola excepción: el piso de `wall_bounce_min_exit_angle` (ver `_apply_min_angle`). Nunca
## salís por debajo de ese ángulo, y en su default de cero eso significa que nunca salís hacia abajo. Es el único caso en que la pared no te devuelve lo que le
## diste, y está ahí porque llegar cayendo devolvía caer — el gesto se anulaba solo justo cuando
## más se lo necesita.
##
## Esto es a propósito lo contrario del wall jump, que reparte la salida con un ángulo propio
## (`min_angle`) y te la impone: ahí el rebote es una forma de movimiento del personaje. Acá el
## jugador dibuja la salida con CÓMO LLEGA, y la pared solo la devuelve.
##
## Ojo: a ángulos muy rasantes salís rasante de verdad, casi rozando el muro. Es lo pedido, no un
## bug — si al jugarlo raspa, el arreglo es subir `wall_bounce_min_exit_angle`, no
## tocar esta reflexión.
##
## Refleja `approach_velocity` y NO `velocity`: después de `move_and_slide` la velocidad ya viene
## deslizada, o sea que pegado a una pared su componente contra el muro vale cero. Reflejar eso
## devuelve el mismo vector tangente, y por eso salía SIEMPRE a ras del muro entrases como
## entrases: no había ángulo de incidencia que invertir.
func _wall_bounce_launch(normal: Vector3) -> Vector3:
	var t := _body.tuning
	var incoming := _body.approach_velocity
	var exit_dir := incoming.bounce(normal) if incoming.length_squared() > 0.0001 else Vector3.ZERO
	# Si llegaste sin nada contra la pared (rozándola en paralelo), la reflexión no tiene qué
	# invertir y devolvería el mismo rumbo pegado al muro. Ahí el despegue lo pone la normal.
	if exit_dir.length_squared() < 0.0001 or absf(incoming.normalized().dot(normal)) < 0.0001:
		exit_dir = normal
	exit_dir = _apply_min_angle(exit_dir.normalized(), normal)
	# La unidad de medida es el wall jump PLENO, y encima va un solo porcentaje que se mueve entre
	# `power_min` y `power_max` con tu rapidez de llegada. UNA sola fracción decide todo, como en el
	# resto del sistema.
	#
	# Deliberadamente NO pasa por `_wall_jump_power_frac`: esa mide la velocidad TANGENCIAL, que de
	# frente contra el muro vale cero. Con la reflexión eso cobraba dos veces —te devolvía el rebote
	# más débil justo cuando llegabas más fuerte— y es al revés de lo que promete un rebote.
	#
	# Sumarle una subida aparte, como hace el wall jump, torcería hacia arriba el ángulo que la
	# reflexión acaba de fijar, y ese ángulo es lo que este gesto promete respetar. Por eso la
	# potencia es la bolsa entera (empuje y subida combinados) puesta sobre la dirección reflejada.
	var speeds := _wall_jump_speeds(1.0)
	var percent := lerpf(t.wall_bounce_power_min_percent, t.wall_bounce_power_max_percent,
			_wall_bounce_power_frac())
	return exit_dir * Vector2(speeds.x, speeds.y).length() * percent * 0.01 \
			* (1.0 + _wall_bounce_overspeed_boost(normal))

## Boost extra (fracción, 0.1 = +10%) por llegar arriba de `travel_speed_max`. Mide la MISMA rapidez
## que el recorrido (sobre el plano del muro) para que "pasarse del máximo" signifique lo mismo en los
## dos knobs. Por debajo del techo vale 0; justo al pasarlo, el mínimo.
func _wall_bounce_overspeed_boost(normal: Vector3) -> float:
	var t := _body.tuning
	var over := _body.approach_velocity.slide(normal).length() - t.wall_bounce_travel_speed_max
	if over <= 0.0:
		return 0.0
	var frac := clampf(over / maxf(0.1, t.wall_bounce_overspeed_boost_range), 0.0, 1.0)
	return lerpf(t.wall_bounce_overspeed_boost_min_percent,
			t.wall_bounce_overspeed_boost_max_percent, frac) * 0.01

## Fracción 0-1 de potencia del Wall Bounce: tu rapidez DE LLEGADA contra el mismo techo saturado
## que usa el rebote del slide, así "pleno" significa lo mismo en los dos gestos.
##
## Mide la velocidad entera y no solo la tangencial: en un rebote reflejado, llegar de frente es
## llegar fuerte. La regla de dejar afuera la caída por gravedad —que existe para que colgarse de la
## pared no valga más que deslizarla bien— no hace falta acá: el bounce satura en el wall jump
## pleno, así que dejarse caer contra un muro no puede pasar de lo que ya vale el rebote legítimo.
func _wall_bounce_power_frac() -> float:
	var full := _slide_power_ceiling() \
			* _body.tuning.wall_slide_wall_jump_full_power_percent * 0.01
	return clampf(_body.approach_velocity.length() / maxf(0.001, full), 0.0, 1.0)

## Fracción 0-1 de potencia del rebote: tu velocidad a lo largo del muro medida contra el techo del
## slide, saturando en `full_power_percent` de ese techo. Esa saturación es lo que da la MESETA
## arriba: no hay que clavar un frame exacto para sacar el salto pleno, todo el tramo final de la
## rampa (y la ventana de hold que le sigue) ya entrega el 100%.
##
## Mide `_slide_speed` —la rampa— y NO la velocidad del cuerpo: así cuenta igual deslizar de costado
## que trepar (las dos son la misma rampa apuntando distinto), y deja afuera la caída por gravedad,
## que se acumula sola con el tiempo. Si la caída contara, colgarse de la pared valdría más que
## deslizarla bien: el incentivo al revés.
func _wall_jump_power_frac(normal: Vector3) -> float:
	var full := _slide_power_ceiling() \
			* _body.tuning.wall_slide_wall_jump_full_power_percent * 0.01
	var speed := 0.0
	# En la pausa se mide como el estado del que salió: es lo que muestra la flecha de debug mientras
	# esperás (el salto en sí ya se midió al apretar).
	var measured := _pause_origin if state == State.JUMP_PAUSE else state
	match measured:
		State.IMPULSE:
			# En el carril la rampa del slide está apagada (_slide_speed = 0): la velocidad real es la
			# del riel. Sin esto el rebote desde un Wall Impulse saldría siempre al mínimo.
			speed = _impulse_velocity.length()
		State.SLIDE, State.SWING, State.SWING_PAUSE, State.SWING_FREE:
			speed = _slide_speed
		_:
			# Re-agarre: el slide ya se cortó este frame y no hay rampa que leer, así que se cae a la
			# velocidad real sobre el plano del muro.
			speed = _along_wall_velocity(normal).length()
	return clampf(speed / maxf(0.001, full), 0.0, 1.0)

## Techo AHORA MISMO de la velocidad a lo largo del muro: el destino más alto al que puede llegar la
## rampa con el sprint actual, o el del Wall Impulse si estás en un carril más rápido. Es la unidad
## contra la que se miden tanto la potencia del rebote como el brillo, así que si cambia el tuning o
## entra el sprint, las dos cosas se mueven solas y "pleno" sigue significando lo mismo.
func _slide_power_ceiling() -> float:
	# En un carril el techo es SOLO el del carril, no el máximo de los dos: el riel tiene sus propios
	# rangos de rebote y su propia velocidad, así que "pleno" tiene que significar "vas a tope EN
	# ESTE riel". Tomar el mayor haría que en un carril lento nunca se llegue al rebote pleno.
	if _impulse_tuning != null:
		return _impulse_tuning.max_speed * _body.sprint_scale(PlayerSprint.WALL_IMPULSE)
	return _body.tuning.wall_slide_final_speed_max \
			* _body.sprint_scale(PlayerSprint.WALL_SLIDE_FINAL)

## Velocidad actual A LO LARGO del muro (sin componente contra la pared ni vertical): da el rumbo del
## rebote y su potencia.
func _along_wall_velocity(normal: Vector3) -> Vector3:
	var horizontal := _body.velocity
	horizontal.y = 0.0
	var along := horizontal.slide(normal)
	along.y = 0.0
	return along

## Durante el rebote el impulso de la pared manda: el input de movimiento queda
## bloqueado un instante para que aplastar hacia el muro no cancele el empuje.
func blocks_move_input() -> bool:
	return _body != null and World.real_now() < _move_lock_until and not _body.is_on_floor()

## El encare lo manda el slide (o el rebote que acaba de salir de él) y NO el stick. Va aparte del
## rumbo (`facing_direction`) porque el estado puede mandar sin tener rumbo nuevo que dar: pegado al
## muro sin rapidez seguís sin poder girar con el stick — lo único que el stick hace acá es frenarte.
func controls_facing() -> bool:
	return _body != null and (_is_engaged or World.real_now() < _jump_facing_until)

## Hacia dónde te dirigís de verdad, con su INCLINACIÓN puesta: es lo que encara el jugador mientras
## el slide manda. No es `_slide_direction` a secas — en la fase 2 el rumbo sigue apuntando hacia
## arriba y lo que baja es `_fall_velocity`, así que hay que sumarla: eso es lo que hace que el
## encare se vaya yendo hacia abajo solo, a medida que la caída se come la trepada.
##
## ZERO = no hay rumbo utilizable este frame (llegada sin velocidad, arco en pausa): el encare se
## queda donde está en vez de saltar a cualquier lado.
func facing_direction() -> Vector3:
	if _body == null:
		return Vector3.ZERO
	# El rebote gana mientras dure su lock: saliste hacia ahí y hacia ahí apuntás, aunque el slide ya
	# esté cancelado y el stick pida otra cosa.
	if World.real_now() < _jump_facing_until:
		return _jump_facing
	if not _is_engaged:
		return Vector3.ZERO
	# Llevado por la mano, el rumbo es el suyo: el del slide sigue cayendo a plomo por su cuenta.
	if _carried_frame == Engine.get_physics_frames() and _carried_velocity.length_squared() > 0.0001:
		return _carried_velocity.normalized()
	# Wall Impulse es un carril con su propia velocidad: ahí el rumbo real es el del riel.
	if is_impulsing:
		if _impulse_velocity.length_squared() < 0.0001:
			return Vector3.ZERO
		return _impulse_velocity.normalized()
	var aim := _slide_direction * _slide_speed
	aim.y = _slide_direction.y * _slide_speed + _fall_velocity
	if aim.length_squared() < 0.0001:
		return Vector3.ZERO
	return aim.normalized()

## La HelpingHandHold te esta llevando (la llama despues de ponerte en su arco): el slide no se corta,
## pero el rumbo real es el de la mano. El encare y la mira apuntan hacia ahi, y la caida no se
## acumula: al soltarte no arrastras la gravedad de todo el tramo que te llevo.
func carry(velocity: Vector3) -> void:
	_fall_velocity = 0.0
	# Solo lo que va a lo largo del muro: el empuje contra la pared giraria el encare hacia ella.
	_carried_velocity = velocity.slide(wall_normal) if wall_normal.length_squared() > 0.0001 else velocity
	_carried_frame = Engine.get_physics_frames()

## La HelpingHandHold te suelta en pleno slide: el slide sigue, pero arranca con el rumbo y la rapidez
## con que te solto (a lo largo del muro), ya en la fase de caida. Asi la salida de la mano no se
## pierde contra la rampa propia del slide, y se drena igual que cualquier slide.
func launch_along(velocity: Vector3) -> void:
	if not is_sliding or is_impulsing:
		return
	var along := velocity.slide(wall_normal) if wall_normal.length_squared() > 0.0001 else velocity
	if along.length_squared() < 0.0001:
		return
	_slide_direction = along.normalized()
	_slide_speed = along.length()
	_slide_final_speed = maxf(_slide_final_speed, _slide_speed)
	_fall_velocity = 0.0
	_open_fall()

## Fija el rumbo que el encare va a sostener mientras dure el lock del rebote. Lo llaman los dos
## saltos (el de pared y el de un apoyo del Brazo) con la velocidad de salida entera, inclinación
## incluida: apuntás hacia donde saltás, no hacia donde apunta el stick.
func _hold_jump_facing(launch: Vector3) -> void:
	if launch.length_squared() < 0.0001:
		return
	_jump_facing = launch.normalized()
	_jump_facing_until = World.real_now() + _body.tuning.wall_slide_wall_jump_lock_time

## Engancha el filo como EJE en vez de como destino: el slide no se corta, el rumbo pasa a girar
## alrededor del punto igual que una cuerda. Lo llama el Brazo cuando el L1 sobre un ledge llega
## deslizando (ver Ledge Grab > Columpio desde el wall slide).
##
## SLIDE → SWING (o SWING → SWING re-apuntado a otro filo). Desde el carril o la pausa del rebote no
## hay columpio: ahí el rumbo lo manda otra cosa y la cuerda quedaría armada sin nadie que la corra.
func start_ledge_swing(ledge: LedgeProbe) -> void:
	if state != State.SLIDE and state != State.SWING:
		return
	if ledge == null or _slide_direction.length_squared() < 0.0001:
		return
	# La rapidez del columpio sale de un RANGO ABSOLUTO, igual que la rampa del slide: con qué
	# rapidez llegaste elige el punto dentro del rango, no se suma a lo que traías. El threshold es
	# dónde "llegar deslizándose" pasa a ser "llegar corriendo" y el columpio sale pleno.
	var t := _body.arm.tuning
	var frac := clampf(_slide_speed / maxf(0.001, t.ledge_swing_speed_threshold), 0.0, 1.0)
	_swing_ledge = ledge
	_swing_center = ledge.anchor
	_swing_axis = wall_normal  # el arco arranca EN el plano de la pared; el salto lo inclina
	_swing_inverted = ledge.anchor.y < _body.global_position.y
	_aim_swing_toward_camera()
	_change_state(State.SWING)
	_refresh_swing_side()
	_swing_speed = lerpf(t.ledge_swing_speed_min, t.ledge_swing_speed_max, frac)
	_slide_speed = _swing_speed

## El SENTIDO del giro se decide una sola vez, al enganchar: el arco sale hacia el lado de la pared al
## que apunta la cámara (en wall slide la cámara mira a lo largo del muro, hacia donde vas). Después
## `_tick_ledge_swing` solo sigue girando para el mismo lado.
##
## Antes se elegía comparando la tangente con `_slide_direction`, que lleva la inclinación de arranque
## del slide pero NO la caída (va aparte, en `_fall_velocity`): enganchando por encima del punto, o
## después de bajar deslizando, la tangente "parecida" era la que volvía para atrás y el arco salía
## para el lado contrario.
##
## El sentido se mide en el extremo donde la cuerda sostiene (el fondo; la cima en el espejo): ahí la
## tangente es horizontal, así que vale igual estés donde estés del círculo al engancharte.
func _aim_swing_toward_camera() -> void:
	var along := Vector3.UP.cross(wall_normal)
	along.y = 0.0
	if along.length_squared() < 0.0001:
		return
	along = along.normalized()
	var heading := Vector3(_slide_direction.x, 0.0, _slide_direction.z)
	var camera_rig := _body.get_tree().get_first_node_in_group("camera_rig") as CameraRig
	if camera_rig != null:
		var camera_forward := camera_rig.control_forward()
		if absf(camera_forward.dot(along)) > 0.05:
			heading = camera_forward
	var wanted := along * signf(heading.dot(along))
	if wanted.length_squared() < 0.0001:
		return  # sin lado claro: queda el rumbo que traías
	var hold := Vector3.UP if _swing_inverted else Vector3.DOWN
	var sense := 1.0 if _swing_axis.cross(hold).dot(wanted) >= 0.0 else -1.0
	var radial := _body.global_position - _swing_center
	radial -= _swing_axis * radial.dot(_swing_axis)
	if radial.length_squared() < 0.0001:
		return
	_slide_direction = _swing_axis.cross(radial.normalized()) * sense

## El columpio: el rumbo del slide es la tangente al filo desde donde estás parado AHORA. La rapidez
## la sigue mandando la rampa, así que el arco se apaga solo cuando el slide se drena.
##
## Tres finales, y ninguno necesita reloj: llegar a la altura del filo hace el agarre de verdad ahí
## donde el arco te dejó, quedarse sin rapidez cae al viaje recto de siempre, y quedarse sin pared
## termina el slide y con él el columpio. Devuelve true cuando terminó en agarre — ahí el cuerpo ya
## es de PlayerArmGrab y el slide no entrega velocidad ninguna.
func _tick_ledge_swing() -> bool:
	var tuning: ArmTuning = _body.arm.tuning
	# El filo se fue al otro mundo a mitad de arco: no hay de que columpiarse. Se suelta con el vuelo
	# que llevaba, igual que al soltar el boton.
	if _swing_ledge != null and not LedgeProbe.is_still_there(_swing_ledge.collider):
		release_ledge_swing()
		return true
	# SWING_PAUSE: clavado contra el muro, sin arco, sin caída y sin buscar cornisa. Va antes que todo
	# lo demás justo por eso — durante la pausa el columpio existe pero no avanza.
	if state == State.SWING_PAUSE:
		if World.real_now() < _swing_hold_until:
			_slide_speed = 0.0
			_fall_velocity = 0.0
			return false
		# SWING_PAUSE → SWING_FREE: salís con todo lo que el salto había guardado.
		_slide_speed = _swing_launch_speed
		_swing_launch_speed = 0.0
		_swing_hold_until = -999.0
		_change_state(State.SWING_FREE)
	var exclude: Array[RID] = [_body.get_rid()]
	# ¿Hay filo justo donde llegarían las manos? Ese es el agarre: el punto NO es el que se apuntó,
	# es donde el arco terminó dejándote sobre la cornisa. El espejo no agarra: su filo esta abajo.
	if not _swing_inverted:
		if _body.global_position.distance_to(_swing_ledge.hang_position(tuning)) <= tuning.ledge_climb_capture_distance:
			_finish_swing(_swing_ledge)
			return true
		var hands := _body.global_position + Vector3.UP * tuning.ledge_hang_drop
		var reached := LedgeProbe.probe_at(_body.get_world_3d().direct_space_state, hands, wall_normal,
				tuning, exclude)
		if reached != null:
			_finish_swing(reached)
			return true
	# "Del otro lado" del punto en altura: por encima en el columpio de siempre, por debajo en el
	# espejo. Es el lado donde la cuerda ya no sostiene.
	var height := _body.global_position.y - _swing_center.y
	var past_point := height < 0.0 if _swing_inverted else height > 0.0
	# Te pasaste POR ARRIBA del filo: cruzaste su vertical estando más alto que él. Ahí ya no colgás
	# del punto, le estás pasando por encima, y no queda nada que te sostenga — la cuerda se suelta
	# sola aunque sigas apretando y salís por la tangente que traías. En el espejo es al revés:
	# cruzar su vertical POR DEBAJO.
	#
	# La vertical se cruza DOS veces por vuelta, y la del lado de la cuerda no cuenta a propósito:
	# es el fondo del arco (o la cima, en el espejo), justo el tramo donde la cuerda sí sostiene. Sin
	# esa condición el columpio se moriría en el primer medio arco.
	if past_point and _horizontal_offset().dot(_swing_side) < -tuning.ledge_swing_release_margin:
		release_ledge_swing()
		# true = el slide ya no entrega velocidad este frame: la soltada le pasó el vuelo al cuerpo.
		return true
	# El arco es PURO: lo dibuja la cuerda y nada más. La caída acumulada se descarta en vez de
	# sumarse encima — con un radio grande el arco dura mucho, y esa caída crecía hasta arrancarte
	# del círculo antes de completar la vuelta. Es lo que se leía como "en los arcos grandes me
	# suelto y no llego nunca".
	_fall_velocity = 0.0
	# Se acabó el MURO, o el que quedó ya no es el mismo: mientras el arco se apoye en la pared, te
	# sostiene esa pared y en el ÁNGULO en el que te agarraste.
	#
	# En SWING_FREE esto no corre: ahí ya te despegaste a propósito y lo único que te sostiene es la
	# cuerda, así que perder el muro es el objetivo y no el final.
	#
	# Si el filo sigue POR ENCIMA tuyo no te larga: pasás a colgar de su cuerda (el agarre del aire)
	# con la velocidad que traías, y desde ahí recogés cuerda y trepás. Si ya lo pasaste por arriba,
	# o es el espejo (del filo de abajo no se cuelga nadie), se suelta y salís por la tangente.
	if state == State.SWING and not _has_swing_wall():
		if not _swing_inverted and _body.global_position.y < _swing_center.y:
			_finish_swing(_swing_ledge)
		else:
			release_ledge_swing()
		return true
	if state == State.SWING and not past_point:
		# Con pared, la cuerda SOSTIENE: la rapidez no baja del piso, así que la vuelta no se muere
		# a mitad de camino y podés recorrer todo lo que el muro dé.
		_slide_speed = maxf(_slide_speed, _swing_speed)
	elif slide_phase == SlidePhase.RAMP:
		# Al pasar la altura del punto la cuerda deja de sostener y el arco empieza a apagarse. Sin
		# esto la rampa seguiría acelerando y el columpio no terminaba nunca: la rapidez tiene que
		# poder caer para que el drenaje llegue al piso y entregue el agarre.
		_open_fall()
	var radial := _body.global_position - _swing_center
	radial -= _swing_axis * radial.dot(_swing_axis)  # el giro vive en el plano del eje
	if _slide_speed < 0.5 or radial.length_squared() < 0.04:
		if _swing_inverted:
			release_ledge_swing()  # el espejo se apaga soltando: del filo de abajo no se cuelga
		else:
			_finish_swing(_swing_ledge)  # sin vuelo (o encima del eje): el viaje recto de siempre
		return true
	var tangent := _swing_axis.cross(radial.normalized())
	if tangent.dot(_slide_direction) < 0.0:
		tangent = -tangent  # se sigue girando para el lado que ya se iba
	_slide_direction = tangent
	return false

## ¿Sigue habiendo pared donde columpiarse? Se pregunta con un rayo y NO con el contacto físico: el
## arco se despega y vuelve a acercarse todo el tiempo, así que medirlo por contacto lo cortaría en
## cada micro-separación. Lo que importa es si el muro TODAVÍA ESTÁ, no si lo estás tocando.
func _has_swing_wall() -> bool:
	# ponytail: alcance y tolerancia fijos — son "hay muro acá al lado" y "mira para el mismo lado",
	# no tuneables de feel. Si alguna pared curva pide más, salen a ArmTuning.
	const REACH := 1.0
	const MIN_ALIGN := 0.5  # ~60° de tolerancia contra la normal del agarre
	var exclude: Array[RID] = [_body.get_rid()]
	var from := _body.global_position
	var params := PhysicsRayQueryParameters3D.create(from, from - wall_normal * REACH,
			World.LAYER_WORLD, exclude)
	var hit := _body.get_world_3d().direct_space_state.intersect_ray(params)
	if hit.is_empty():
		return false
	# El ÁNGULO cuenta igual que el muro: doblar a una cara que mira para otro lado pierde el agarre.
	# Sin esto el arco seguiría vivo pegado a una pared perpendicular a la que te agarraste.
	return (hit.normal as Vector3).dot(wall_normal) >= MIN_ALIGN

## Soltar la cuerda CONSERVA el rumbo, la suelte el botón o el propio arco al pasarte del filo:
## salís exactamente por donde ibas girando. No hay ángulo de salida que te corrija — la tangente ya
## es la trayectoria que veías, y torcerla se leía como un tirón justo al salir.
## La rapidez sale del arco y solo la recorta el techo de salida, y solo si saliste saltando.
##
## SWING* → NONE si no queda muro que te sostenga, SWING → SLIDE si todavía lo hay.
func release_ledge_swing() -> void:
	if not is_ledge_swinging:
		return
	var free := _is_swing_free
	if free or not _has_swing_wall():
		# El slide NO va a sobrevivir a esto: estás en el aire, o se acabó el muro, y en cuanto
		# termine el frame `update_after_move` lo corta. Así que el vuelo se le entrega al CUERPO
		# como momentum. Sin esto la velocidad del arco moría junto con el slide y la soltada se
		# leía como haber soltado el botón: te quedabas sin nada justo al salir.
		var speed := _slide_speed
		if free:
			speed = minf(speed, _body.arm.tuning.ledge_swing_exit_speed_max)
		var launch := _slide_direction.normalized() * speed if _slide_direction.length_squared() > 0.0001 else Vector3.ZERO
		_body.set_momentum(Vector3(launch.x, 0.0, launch.z), true)
		_body.vertical_velocity = launch.y + _fall_velocity
		# Recién ACÁ se toca la cámara, y una sola vez: mientras la cuerda te sostenía el rumbo daba
		# vueltas y no había nada que valiera la pena encuadrar. La soltada sí es una dirección —la
		# tangente con la que salís— así que la cámara se planta en el lado opuesto y desde ahí ves
		# el vuelo alejarse. No sigue nada después: el stick vuelve a mandar de inmediato.
		var camera_rig := _body.get_tree().get_first_node_in_group("camera_rig") as CameraRig
		if camera_rig != null and launch.length_squared() > 0.0001:
			camera_rig.snap_behind(launch, _body.arm.tuning.ledge_swing_exit_camera_offset,
					_body.arm.tuning.ledge_swing_exit_camera_seconds, true)
		cancel()  # el columpio se limpia al salir del estado (ver _change_state)
		return
	# Con pared el slide sigue vivo y ya lleva puesto el rumbo que el arco dejó: no hay nada que
	# traspasar, entregarle momentum encima sería contar el vuelo dos veces.
	_change_state(State.SLIDE)

## Datos del columpio. Lo llama `_change_state` al salir de los estados SWING*, por el camino que sea.
func _clear_swing() -> void:
	_swing_ledge = null
	_swing_center = Vector3.ZERO
	_swing_axis = Vector3.ZERO
	_swing_side = Vector3.ZERO
	_swing_speed = 0.0
	_swing_inverted = false
	_swing_hold_until = -999.0
	_swing_launch_speed = 0.0

## Dónde estás parado respecto del filo, ignorando la altura. Es la medida de "de qué lado" y la
## única que define el cruce.
func _horizontal_offset() -> Vector3:
	var offset := _body.global_position - _swing_center
	offset.y = 0.0
	return offset

## Fija el lado del que venís AHORA. Se llama al enganchar y otra vez al saltar: el salto inclina el
## plano del arco, así que el lado contra el que se mide el cruce también se muda.
func _refresh_swing_side() -> void:
	var side := _horizontal_offset()
	if side.length_squared() < 0.0001:
		# Justo debajo del filo no hay lado que leer: lo elige el rumbo que llevás.
		side = Vector3(_slide_direction.x, 0.0, _slide_direction.z)
	_swing_side = side.normalized() if side.length_squared() > 0.0001 else Vector3.ZERO

## SWING* → SLIDE, y el agarre se hace cargo del cuerpo (no hay vuelo que traspasar). Se pasa por
## SLIDE a propósito: el agarre ve que venías deslizando, pone el golpe de rebote y corta el slide.
func _finish_swing(ledge: LedgeProbe) -> void:
	_change_state(State.SLIDE)
	if not _body.arm_grab.catch_ledge(ledge):
		_body.arm_grab.grab_ledge(ledge, false)

## Cualquier estado → NONE. Lo que cada estado deja al salir lo limpia `_change_state` (el columpio,
## el rebote en pausa); acá se baja todo lo del enganche en sí.
func cancel() -> void:
	_change_state(State.NONE)
	slide_phase = SlidePhase.RAMP
	wall_normal = Vector3.ZERO
	can_attach = false
	contact_normal = Vector3.ZERO
	_slide_direction = Vector3.ZERO
	_slide_speed = 0.0
	_slide_final_speed = 0.0
	_fall_hold_until = -999.0
	_fall_velocity = 0.0
	impulse_direction = Vector3.ZERO
	_impulse_velocity = Vector3.ZERO
	_impulse_tuning = null
	_set_impulse_surface(null)
	_set_smoke(false)
	_update_arrow()

func _carry_impulse_into_air() -> void:
	if _body == null or not is_impulsing or _impulse_velocity.length_squared() < 0.0001:
		return
	# Igual que el wall jump: la velocidad del carril es del jugador, su techo acompaña al sprint.
	_body.add_momentum(_impulse_velocity, true)

## El humo sale del muro, donde pisan los pies del wall run: el centro de la capsula menos su radio
## hacia la pared, a `wall_slide_smoke_height` sobre los pies.
func _place_smoke(normal: Vector3) -> void:
	if _smoke == null:
		return
	var radius := 0.4
	var body_shape := _body.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if body_shape != null and body_shape.shape is CapsuleShape3D:
		radius = (body_shape.shape as CapsuleShape3D).radius
	_smoke.global_position = _body.global_position - normal * radius \
			+ Vector3.UP * _body.tuning.wall_slide_smoke_height

func _set_smoke(active: bool) -> void:
	if _smoke == null:
		return
	if active and not _smoke.emitting:
		_smoke.restart()
		_smoke.emitting = true
	elif not active and _smoke.emitting:
		# Como PushSmoke: corta la emision, no las nubes que ya estan disolviendose.
		_smoke.emitting = false

## Flecha de debug creada por código (top_level, se dibuja en espacio de mundo). Arranca oculta.
func _build_arrow() -> void:
	_arrow_mesh = ImmediateMesh.new()
	_arrow_material = StandardMaterial3D.new()
	_arrow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_arrow_material.albedo_color = Color(1.0, 0.85, 0.15)
	_arrow_material.no_depth_test = true  # visible a través de la geometría, es ayuda de tuning
	_arrow = MeshInstance3D.new()
	_arrow.mesh = _arrow_mesh
	_arrow.material_override = _arrow_material
	_arrow.top_level = true
	_arrow.visible = false
	_body.add_child(_arrow)

## Mientras deslizás (y con el toggle prendido) apunta al ángulo de lanzamiento del wall jump ahora
## mismo. Reusa _wall_jump_velocity, así la flecha muestra exactamente hacia dónde vas a salir.
func _update_arrow() -> void:
	if _arrow == null:
		return
	var show_arrow := is_sliding and _body.tuning.wall_slide_show_jump_arrow
	_arrow.visible = show_arrow
	if not show_arrow:
		return
	var launch := _wall_jump_velocity(wall_normal)
	var dir := launch.normalized() if launch.length_squared() > 0.0001 else wall_normal
	_arrow.global_position = _body.global_position + Vector3.UP
	var tip := dir * ARROW_LENGTH
	var side := dir.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized() * 0.25
	var back := tip - dir * 0.5
	_arrow_mesh.clear_surfaces()
	_arrow_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	_arrow_mesh.surface_add_vertex(Vector3.ZERO)  # arranca en el player
	_arrow_mesh.surface_add_vertex(tip)
	_arrow_mesh.surface_add_vertex(tip)           # punta de flecha
	_arrow_mesh.surface_add_vertex(back + side)
	_arrow_mesh.surface_add_vertex(tip)
	_arrow_mesh.surface_add_vertex(back - side)
	_arrow_mesh.surface_end()

## Acerca el cuerpo hasta la pared que ve la caja y devuelve su normal, o ZERO si no hay ninguna.
##
## El desplazamiento NO es movimiento del jugador: es reposicionar. Por eso usa `move_and_collide`
## y no toca `velocity` ni `vertical_velocity` — la rampa del slide se arma después con la
## velocidad que YA traías, que es lo que decide el techo del tramo y la fuerza del rebote. Si el
## acercamiento sembrara velocidad, engancharse de lejos pagaría más que llegar bien, y todo el
## modelo de rangos absolutos (ver la bóveda) se daría vuelta.
##
## El alcance sale del `size` de la caja: agrandarla en el inspector es lo único que hace falta
## para asistir desde más lejos. Si no hay pared en ese tramo, la posición se restaura entera.
## El stick apunta a la pared: dentro de `wall_bounce_stick_max_angle` de la direccion hacia el muro.
func _stick_toward_wall(input_dir: Vector3, normal: Vector3) -> bool:
	var stick := Vector3(input_dir.x, 0.0, input_dir.z)
	var into_wall := Vector3(-normal.x, 0.0, -normal.z)
	if stick.length_squared() < 0.0001 or into_wall.length_squared() < 0.0001:
		return false
	# Estricto: a 90 el stick paralelo a la pared (cos ~ 0) no cuenta como "hacia ella".
	return stick.normalized().dot(into_wall.normalized()) \
			> cos(deg_to_rad(_body.tuning.wall_bounce_stick_max_angle)) + 0.001

func _snap_to_box_wall() -> Vector3:
	var normal := _probe_box_wall()
	if normal.length_squared() < 0.0001:
		return Vector3.ZERO
	# Media caja en horizontal: es exactamente lo que la caja sobresale del cuerpo hacia el muro.
	var box := _box_shape.shape as BoxShape3D
	var reach := maxf(box.size.x, box.size.z) * 0.5
	if not assist_snap(-normal * reach):
		return Vector3.ZERO
	return normal

## La MISMA caja del enganche asistido, consultada contra `mask`. Devuelve el `get_rest_info` crudo
## (normal, collider, collider_id...) o vacío. Es pública porque la caja es una sola para los tres
## gestos que asisten: slide, Wall Bounce y el rebote en enemigos (PlayerEnemyBounce la consulta
## contra `LAYER_ENEMY`: la caja tocando la cápsula del enemigo es su alcance asistido).
func probe_assist_box(mask: int) -> Dictionary:
	if _box_shape == null or not (_box_shape.shape is BoxShape3D):
		return {}
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _box_shape.shape
	params.transform = _box_shape.global_transform
	params.collision_mask = mask
	params.exclude = [_body.get_rid()]
	return _body.get_world_3d().direct_space_state.get_rest_info(params)

## Media diagonal de la caja: lo más lejos que puede estar algo que la caja ve. El acercamiento se
## frena en el primer contacto, así que pedir de más no sobrepasa nada.
func assist_reach() -> float:
	if _box_shape == null or not (_box_shape.shape is BoxShape3D):
		return 0.0
	return (_box_shape.shape as BoxShape3D).size.length() * 0.5

## Acerca el cuerpo `motion` hasta el primer contacto. Es REPOSICIONAR, no movimiento del jugador:
## usa `move_and_collide` y no toca `velocity`, `vertical_velocity` ni `approach_velocity` — todo lo
## que se resuelve después (la rampa, el rebote, su potencia) sale de la velocidad con la que
## venías ANTES del tp. Si el acercamiento sembrara velocidad, engancharse de lejos pagaría más que
## llegar bien.
##
## Sin contacto, o si lo primero que toca no es `target` (cuando se pide uno), la posición se
## restaura entera y devuelve false.
func assist_snap(motion: Vector3, target: Object = null) -> bool:
	var before := _body.global_position
	# En el aire el Player y los enemigos no chocan (EnemyBase._sync_player_air_pass): el snap del
	# rebote si tiene que tocar la capsula, asi que levanta esa excepcion solo para este move.
	var excepted := target as PhysicsBody3D
	if excepted != null and not _body.get_collision_exceptions().has(excepted):
		excepted = null
	if excepted != null:
		_body.remove_collision_exception_with(excepted)
	var collision := _body.move_and_collide(motion)
	if excepted != null:
		_body.add_collision_exception_with(excepted)
	if collision == null or (target != null and collision.get_collider() != target):
		# La caja vio algo que el cuerpo no alcanza a tocar (una cornisa por encima o por debajo de
		# la cápsula, u otra cosa en el medio): sin contacto real no hay gesto, así que no queda movido.
		_body.global_position = before
		return false
	# La cámara tiene que ignorar este tramo: el jugador no lo recorrió, apareció ahí. Sin esto el
	# follow lo persigue y el enganche asistido se lee como un tirón de cámara.
	_absorb_camera_teleport(_body.global_position - before)
	return true

## Le pasa el corrimiento del snap a la cámara para que no lo siga. Por grupo, como el resto del
## proyecto: el wall slide no tiene por qué conocer el árbol donde vive el rig.
func _absorb_camera_teleport(offset: Vector3) -> void:
	var rig := _body.get_tree().get_first_node_in_group("camera_rig") as CameraRig
	if rig != null:
		rig.absorb_teleport(offset)

## Consulta la caja contra el mundo y devuelve la normal horizontal del muro más cercano.
## Se usa la forma, no las señales del Area3D: el Area avisa que hay contacto pero no da normal,
## y la normal es justo lo que orienta el slide entero (rumbo, freno, ángulo del rebote). Por eso
## la caja va con `monitoring` apagado — es el contenedor editable de la forma, no un detector.
func _probe_box_wall() -> Vector3:
	var rest := probe_assist_box(World.LAYER_WORLD)
	if rest.is_empty():
		return Vector3.ZERO
	var normal: Vector3 = rest.get("normal", Vector3.ZERO)
	# Piso y techo no son pared: el mismo filtro que usa el contacto real.
	if absf(normal.y) > 0.2:
		return Vector3.ZERO
	normal.y = 0.0
	if normal.length_squared() < 0.0001:
		return Vector3.ZERO
	return normal.normalized()

## Choque DE FRENTE: pegado al muro (slide, carril o columpio) te topas con otra pared casi
## perpendicular a la del slide (`wall_slide_head_on_max_angle`) y contra tu rumbo. El slide se corta
## en seco: hitstop corto y caida recta, sin nada de la velocidad horizontal que traias.
func _try_head_on_stop(horizontal_velocity: Vector3) -> bool:
	if state != State.SLIDE and state != State.IMPULSE and state != State.SWING:
		return false
	var travel := Vector3(_slide_direction.x, 0.0, _slide_direction.z)
	if travel.length_squared() < 0.0001:
		travel = Vector3(horizontal_velocity.x, 0.0, horizontal_velocity.z)
	if travel.length_squared() < 0.0001:
		return false  # cayendo derecho por el muro no hay rumbo con el que chocar
	travel = travel.normalized()
	var max_dot := sin(deg_to_rad(_body.tuning.wall_slide_head_on_max_angle))
	for index in range(_body.get_slide_collision_count()):
		var collision := _body.get_slide_collision(index)
		if collision == null:
			continue
		var collider := collision.get_collider() as CollisionObject3D
		if collider != null and (collider.collision_layer & World.LAYER_WORLD) == 0:
			continue
		var normal := collision.get_normal()
		if absf(normal.y) > 0.2:
			continue  # piso o techo, no pared
		normal.y = 0.0
		normal = normal.normalized()
		if absf(normal.dot(wall_normal)) > max_dot:
			continue  # no es perpendicular: es el mismo muro, o uno que sigue su linea
		if normal.dot(travel) > -0.5:
			continue  # la rozas de costado, no le vas de frente
		_stop_head_on()
		return true
	return false

func _stop_head_on() -> void:
	cancel()  # tambien limpia el columpio (ver _change_state)
	_body.bump_velocity = Vector3.ZERO
	_body.set_momentum(Vector3.ZERO)
	_body.locomotion.set_air_velocity(Vector3.ZERO)
	_body.cancel_jump_arc()
	_body.vertical_velocity = 0.0
	var frames := _body.tuning.wall_slide_head_on_hitstop_frames
	if frames > 0:
		GameManager.hit_stop(frames / 60.0, _body.tuning.hitstop_curve)

func _find_wall_normal() -> Vector3:
	for index in range(_body.get_slide_collision_count()):
		var collision := _body.get_slide_collision(index)
		if collision == null:
			continue
		var collider := collision.get_collider() as CollisionObject3D
		if collider != null and (collider.collision_layer & World.LAYER_WORLD) == 0:
			continue
		var normal := collision.get_normal()
		if absf(normal.y) > 0.2:
			continue
		normal.y = 0.0
		if normal.length_squared() >= 0.0001:
			return normal.normalized()
	return Vector3.ZERO
func _find_wall_impulse_surface() -> WallImpulseSurface:
	for index in range(_body.get_slide_collision_count()):
		var collision := _body.get_slide_collision(index)
		if collision == null:
			continue
		var collider := collision.get_collider() as CollisionObject3D
		if collider != null and (collider.collision_layer & World.LAYER_WORLD) == 0:
			continue
		var normal := collision.get_normal()
		if absf(normal.y) <= 0.2:
			var surface := _wall_impulse_surface_for(collider)
			if surface != null:
				return surface
	return null

func _wall_impulse_surface_for(collider: CollisionObject3D) -> WallImpulseSurface:
	if collider == null:
		return null
	for child in collider.get_children():
		if child is WallImpulseSurface:
			return child as WallImpulseSurface
	return null

func _set_impulse_surface(surface: WallImpulseSurface) -> void:
	if surface == _impulse_surface:
		return
	if _impulse_surface != null:
		_impulse_surface.set_impulse_active(false)
	_impulse_surface = surface
	# Al pasar de la curva marcada a una pared recta sin marcador, el carril sigue vivo:
	# conserva rumbo, velocidad y altura hasta que el wall slide pierda contacto por completo.
	if is_impulsing:
		if surface != null and surface.tuning != null:
			_impulse_tuning = surface.tuning
			surface.set_impulse_active(true)
		return
	# Solo se llega aca con el carril apagado (el `if is_impulsing` de arriba retorna siempre), asi
	# que no hay fase que bajar: el `is_impulsing = false` que habia era una escritura muerta que
	# solo parecia significar algo.
	impulse_direction = Vector3.ZERO
	_impulse_velocity = Vector3.ZERO
	_impulse_tuning = null

func _update_wall_impulse(input_dir: Vector3, normal: Vector3, delta: float) -> void:
	# La pared toma SOLO el primer input que tenga componente a lo largo del muro.
	# Input directo hacia/afuera de la pared no define rumbo porque no es horizontal tangencial.
	var captured_now := false
	if not is_impulsing:
		if _impulse_surface == null or _impulse_surface.tuning == null:
			return
		var tangent_input := input_dir.slide(normal)
		tangent_input.y = 0.0
		if tangent_input.length_squared() < 0.0001:
			return
		impulse_direction = tangent_input.normalized()
		_change_state(State.IMPULSE)  # SLIDE → IMPULSE: el primer rumbo del stick captura el carril
		captured_now = true
		_impulse_tuning = _impulse_surface.tuning
		# El carril manda: la rampa del slide se apaga para que no curve el rumbo capturado.
		_slide_speed = 0.0
		_slide_final_speed = 0.0
		_impulse_velocity = impulse_direction * _impulse_tuning.initial_speed
		_impulse_surface.set_impulse_active(true)
	if _impulse_tuning == null:
		return
	# El primer input elige el SENTIDO, pero en una curva el vector debe seguir la tangente
	# local de la pared. Si conservaramos el vector mundial original, cada cambio de normal
	# proyectaria parte de la velocidad contra el muro y el player se frenaria.
	var wall_tangent := Vector3.UP.cross(normal)
	wall_tangent.y = 0.0
	if wall_tangent.length_squared() > 0.0001:
		wall_tangent = wall_tangent.normalized()
		if wall_tangent.dot(impulse_direction) < 0.0:
			wall_tangent = -wall_tangent
		impulse_direction = wall_tangent
	# El angulo gira la tangente alrededor de la normal: 0 = horizontal; negativo apunta
	# hacia abajo y positivo hacia arriba. La vertical se entrega al motor por separado.
	var travel_direction := impulse_direction.rotated(
			normal, deg_to_rad(_impulse_tuning.angle_degrees)).normalized()
	# El sprint escala el carril entero (arranque, aceleración y techo) con un solo canal: la pared
	# sigue mandando la forma del riel, el sprint solo decide qué tan rápido lo recorrés.
	var impulse_scale := _body.sprint_scale(PlayerSprint.WALL_IMPULSE)
	if captured_now:
		_impulse_velocity = travel_direction * _impulse_tuning.initial_speed * impulse_scale
	else:
		# La curvatura solo ROTA el rumbo, nunca lo frena: se conserva la rapidez actual sobre
		# la tangente nueva y la aceleracion trabaja solo sobre la magnitud. (Perseguir con
		# move_toward un vector objetivo recorta la cuerda del giro y en curva sostenida la
		# rapidez decae sin que ningun input lo pida.)
		var speed := move_toward(_impulse_velocity.length(),
				_impulse_tuning.max_speed * impulse_scale,
				_impulse_tuning.acceleration * impulse_scale * delta)
		_impulse_velocity = travel_direction * speed
	_body.vertical_velocity = _impulse_velocity.y
	# El emisor visual sigue el punto de contacto cada frame; no queda abandonado en el origen
	# de una pared curva o larga.
	if _impulse_surface != null:
		_impulse_surface.set_impulse_active(true, _body.global_position, normal)

class_name PlayerArmGrab extends Node
## Agarre del Brazo: el jugador queda sostenido por un punto del mundo hasta que sale. Se instancia
## por codigo en Player._ready, como Floater/Mover/Pusher.
##
## Es autoridad TOTAL sobre el cuerpo mientras dura, igual que el Pusher: Player._physics_process
## corta antes de locomocion, gravedad, wall slide y momentum. Por eso el agarre no pelea con ningun
## otro sistema — simplemente los suspende. Como mueve `global_position` a mano (no `move_and_slide`),
## tampoco colisiona: el recorrido tiene que estar libre, igual que el de un Mover.
##
## Tres formas, un solo motor:
## - HANG: colgado de un punto (ArmGrabPoint, el cilindro de pared). Cuelga del NODO y no de una
##   posicion congelada: si el agarre viaja, el jugador viaja con el, columpiandose.
## - ORBIT: girando alrededor del eje de un tubo. Con presupuesto de angulo infinito son las vueltas
##   de gimnasta (ArmSpinBar); con presupuesto fijo es la curva que te escupe sola (ArmCurvePrism).
## - LEDGE_*: colgado de un borde DETECTADO en la geometria del nivel (ver LedgeProbe; no hay nodos
##   colocados a mano), con impulso, cuerda regulable y pendulo contra muro. LEDGE_CLIMB
##   conserva la autoridad durante la subida corta.
##
## El GIRO SE SOSTIENE con el boton: mientras mantengas L1 seguis en la pieza, y soltarlo te larga.
## Es la misma mano que la cuerda —la tiraste y la estas sosteniendo—, asi que quedarse en un tubo
## dejo de ser gratis. El filo tambien requiere mantener L1; HANG conserva su contrato (ver
## `release_on_input_release`).
##
## Salidas: soltar el boton (el spin y la curva), saltar (HANG y el spin) o automatica al terminar el
## angulo (la curva). Saltar desde un agarre rinde el salto de piso completo (ver
## Player.jump_from_support), pero conserva los recursos aereos que el jugador tenia al engancharse.

## Se agarro / se solto. `point` es el nodo involucrado (util para VFX o HUD mas adelante).
signal grabbed(point: Node3D)
signal released(point: Node3D)

enum Mode {
	NONE, HANG, ORBIT,
	LEDGE_IMPULSE, ## Impulso inicial: recoge solo la holgura ganada.
	LEDGE_ROPE, ## Cuerda: subir, bajar y bombear.
	LEDGE_JUMP, ## Rebote sujeto: conserva ancla y largo, sin recapturar al despegar.
	LEDGE_HOLD, ## Agarrado al filo: shimmy con el stick, botones para subir y bajar.
	LEDGE_CLIMB, ## Subida final sobre la plataforma.
}
## Como termina la sujecion: por salto del jugador, o sola al agotar el angulo (la curva blanca).
enum Exit { JUMP, AUTO }

var _mode := Mode.NONE
var _point: Node3D
var _exit := Exit.JUMP

## Techo de la velocidad de giro del cuelgue (unidades de direccion por segundo). Es una red de
## seguridad contra un pivote que pegue un salto enorme en un frame, no un knob de feel.
const MAX_SWING_SPEED := 12.0

# --- HANG ---
## De QUE nodo cuelga el jugador. Se guarda el NODO y no un punto fijo del mundo: el ancla se
## recalcula cada frame, asi que un agarre que viaja (el interruptor pegado a una MovingPlatform) se
## lleva al jugador con el en vez de dejarlo colgado del aire donde estaba al engancharse.
var _hang_pivot: Node3D
## El cuelgue en reposo, en coordenadas de MUNDO: su largo es la cuerda y su direccion es hacia donde
## descansa el cuerpo. Sale del `hang_offset` del ArmGrabPoint.
var _rest_offset := Vector3.DOWN
## Direccion ACTUAL de la cuerda, del pivote hacia el cuerpo. Es lo unico que se integra: la posicion
## sale siempre de pivote + direccion * largo, asi la cuerda nunca se estira.
var _swing_dir := Vector3.DOWN
## Velocidad de la punta de la cuerda, siempre perpendicular a `_swing_dir` (giro puro).
var _swing_velocity := Vector3.ZERO
## Cuanto tira la cuerda de vuelta al reposo, cuanto se rezaga el cuerpo cuando el pivote viaja y
## cuanto se apagan las oscilaciones. Los pone el ArmGrabPoint.
var _swing_stiffness := 14.0
var _swing_inertia := 1.0
var _swing_damping := 3.0
## Posicion del pivote el frame anterior: de ahi sale su velocidad, que es lo que inclina el cuelgue.
var _pivot_previous := Vector3.ZERO
## Velocidad del pivote de este frame. Ademas de inclinar el cuelgue la consume la camara, que
## encuadra el viaje mientras estas colgado (ver `CameraRig._update_grab_travel_yaw`).
var _pivot_velocity := Vector3.ZERO
## Velocidad real del cuerpo colgado este frame (viaje del pivote mas el vaiven). Es lo que se lleva
## al soltarse de un riel (ver `release_carried`).
var _hang_body_velocity := Vector3.ZERO
## La cuerda del cuelgue se trepa y se mece con el stick, como la del filo (ver `_steer_rope`). Solo
## en el cuelgue que sale de donde te enganchaste (el riel); el grab point es un punto fijo.
var _rope_adjustable := false
var _rope_min := 0.05
var _rope_max := INF
## Viaje corto desde donde estaba el jugador hasta el punto: sin esto el agarre teletransporta y no
## se lee de donde vino. Es tiempo, no velocidad, para que un agarre lejano no tarde una eternidad.
var _snap_elapsed := 0.0
var _snap_duration := 0.12
var _snap_from := Vector3.ZERO
var _expires_at := INF
## Hacia donde empuja el apoyo al soltarse: hace de normal de pared para el wall jump de salida
## (ver PlayerWallSlide.launch_from_support). En el cilindro de agarre es hacia donde sale del muro.
var _outward := Vector3.ZERO

# --- ORBIT ---
## Base del plano de giro (perpendicular al eje del tubo): la posicion es centro + (u·cos + v·sin)·r.
var _u := Vector3.ZERO
var _v := Vector3.ZERO
var _center := Vector3.ZERO
var _radius := 1.0
var _angle := 0.0
## Radianes por segundo, CON signo: el signo es el sentido del giro.
var _angular_speed := 0.0
## Radianes que quedan por recorrer. INF = gira hasta que el jugador salte (el tubo negro).
var _angle_budget := INF
## Velocidad con la que sale despedido por la tangente al soltarse.
var _exit_speed := 0.0
## Vueltas del tubo negro (ver spin): el giro es un PENDULO que nunca se apaga. Su velocidad la
## decide solo la altura — `_spin_top_speed` en la cuspide, `_spin_bottom_speed` en el punto mas
## bajo (rad/s, sin signo). 0 en los dos = orbita comun (el prisma), a velocidad constante.
var _spin_top_speed := 0.0
var _spin_bottom_speed := 0.0
## Lo que la LLEGADA le suma al pendulo, como energia (rad²/s²): engancharte mas rapido de lo que el
## pendulo da en ese punto no se pierde de golpe, se gasta con vida media `_spin_energy_half_life`
## (ver `spin` y `_spin_speed`).
var _spin_extra_energy := 0.0
var _spin_energy_half_life := 0.0

# --- LEDGE ---
## Punto fijo detectado en la geometria. `_point` conserva el collider para validar su existencia.
var _ledge: LedgeProbe
var _ledge_velocity := Vector3.ZERO
var _ledge_rope_length := 0.0
## Lo que se movio el cuerpo a lo largo del filo en el ultimo tick del shimmy, en m/s. Cero si el stick
## estaba quieto o el paso choco. Solo lo lee la animacion (ver `ledge_shimmy_velocity`).
var _shimmy_velocity := Vector3.ZERO
## Los quiebres de la cuerda, del ancla hacia el jugador. Vacio = cuerda recta desde el ancla.
## El ultimo es el pivote que de verdad manda el giro (ver `_wrap_rope`).
var _rope_wraps: PackedVector3Array = PackedVector3Array()
## Por cada quiebre, hacia que lado se dobla la cuerda en el (normal del plano pivote-quiebre-cuerpo al
## nacer). Cuando el doblez se invierte la cuerda se enderezo — pasaste la esquina — y el quiebre se suelta.
var _rope_wrap_bends: PackedVector3Array = PackedVector3Array()
## Donde estaba el extremo de la cuerda en el ultimo enrollado. Entre esa posicion (libre) y la de
## ahora (tapada) se busca la ESQUINA real. INF = no hay frame anterior: el quiebre cae donde pega el rayo.
var _wrap_last_body := Vector3.INF
# --- LEDGE LEASH ---
## La CORREA: cuerda floja atada a un filo a tu altura o mas abajo. No es un modo del agarre — el
## jugador sigue siendo dueño de su cuerpo; la cuerda solo frena al llegar a `_leash_length` (en el
## piso) o, en el aire, se tensa y pasa a colgar como siempre (ver constrain_leash). null = no hay.
var _leash_ledge: LedgeProbe
var _leash_length := 0.0
## El ultimo `_move_ledge_body` choco contra algo que mira hacia arriba: colgado, eso es pisar suelo.
var _ledge_floor_hit := false
## Desde que inclinacion una cara cuenta como piso (componente vertical de su normal).
const FLOOR_NORMAL_MIN_UP := 0.7
# --- LEDGE REACH ---
## Filo al que la cuerda esta VIAJANDO (null = no hay cuerda en vuelo). Mientras vive, el jugador
## sigue siendo dueno de su cuerpo: la cuerda todavia no lo agarro, asi que gravedad, locomocion y
## momentum siguen corriendo como si nada. Nada de lo que el filo dispara pasa hasta que llegue.
var _reach_ledge: LedgeProbe
## El interactuable al que vuela la cuerda. Excluyente con `_reach_ledge`: la cuerda va a UNA cosa.
var _reach_interactable: ArmInteractable
## El enemigo al que vuela la cuerda del golpe de combate. Excluyente con los otros dos destinos.
var _reach_enemy: EnemyBase
## La cuerda al enemigo salio sin alcance (`enemy_reach_range`): vuela hasta este punto fijo, no
## engancha y se recoge. INF = la cuerda va al enemigo de verdad.
var _reach_miss_point := Vector3.INF
## La cuerda del TAP de empujon vuela a este punto de superficie y al llegar te tira hacia el (ver
## PlayerArm.connect_tap_push). INF = no hay. Excluyente con los otros destinos.
var _reach_push_point := Vector3.INF
## El enemigo ENGANCHADO: el puño ya llego y la cuerda sigue tendida hasta `_hook_until` (la ventana
## del golpe, ver `_hook_holds`). Despues se recoge como siempre.
var _hooked_enemy: EnemyBase
var _hook_until := 0.0
## Brazo-link (ver start_link_reach): el puño SALE hacia el enemigo enganchado. Reloj del Player al
## lanzarlo (-INF = no hay enlace) y lo que tarda en llegar.
var _link_reach_from := -INF
var _link_reach_seconds := 0.0
## Rapidez de la punta de la cuerda. Arranca en `ledge_reach_speed` y crece con
## `ledge_reach_acceleration`, igual que el viaje del cuerpo.
var _reach_speed := 0.0
## Metros que la punta ya recorrio, y los que tenia que recorrer. La distancia se congela al soltar
## la cuerda: el jugador se sigue moviendo mientras vuela, y remedirla cada frame haria que alejarse
## del filo alargara el vuelo para siempre.
var _reach_travelled := 0.0
var _reach_distance := 0.0
## Cuanto rinde de mas esta cuerda por haber salido con el muro empujando. Se CONGELA al lanzarla y
## no se recalcula: la cuerda salio rapida, llega rapida. Recalcularla la haria frenar en el aire al
## despegarte del muro, justo cuando ya no podes hacer nada al respecto.
var _reach_boost := 1.0
## Multiplicador SOLO de la aceleracion de esta cuerda (la del enemigo: `enemy_reach_acceleration_scale`).
## Se congela al lanzarla, como `_reach_boost`.
var _reach_accel_scale := 1.0
## CARGA de la cuerda (ver `_begin_charge`): hasta este instante del reloj del Player la punta no
## sale del muñon. -INF = esta cuerda no carga.
var _charge_until := -INF
var _charge_duration := 0.0
## La carga ya termino y la punta vuela a `reach_charge_shot_speed` constante, sin aceleracion.
var _charge_shot := false
## Pausa al terminar la carga (`hitstop_arm_*_frames`): el disparo sale
## cuando pasa este instante en tiempo REAL, porque el hitstop congela el reloj del Player. -1 = la
## pausa todavia no arranco.
var _charge_pause_ends_usec := -1
## El reloj de la carga, en el muñon. Opcional: sin escena en el tuning no hay reloj.
var _charge_indicator: SweetSpotIndicator

var _ledge_climb_from := Vector3.ZERO
var _ledge_climb_to := Vector3.ZERO
var _ledge_climb_elapsed := 0.0
var _ledge_climb_duration := 0.0
## La trepada se probo antes de arrancar y no entra: se hace el INTENTO (un tiron corto hacia arriba)
## y se vuelve al cuelgue. Comparte el modo LEDGE_CLIMB para heredar sus reglas (cinta apagada, L1
## libre, salto consumido) sin repetirlas.
var _ledge_climb_blocked := false
## Cuando salio el ultimo intento de trepada que no entraba. Un segundo salto dentro de
## `ledge_blocked_boost_window` es el impulso recto (ver `_boost_up_from_ledge`).
var _ledge_blocked_tap_at := -INF

var _player: Player
## Cinta visual entre el ancla del interactuable y el torso. No procesa sola: `tick` le pasa los
## extremos ya resueltos por el agarre para que nunca quede un frame atras del recorrido.
var _tether: VfxTether
## El antebrazo que vuela en la punta de la cuerda (ver PlayerArmForearm). Opcional: sin el, la
## cuerda nace del torso como antes.
var _forearm: PlayerArmForearm
## Speedlines activas del disparo en vuelo: se sincronizan frame a frame con el puño real.
var _reach_speedlines: VfxBrazoSpeedlines

func setup(player: Player) -> void:
	_player = player
	_forearm = player.get_node_or_null(^"%ArmForearm") as PlayerArmForearm
	if _forearm != null:
		_forearm.retracted.connect(_on_forearm_retracted)
	var tuning := player.arm.tuning
	if tuning != null and tuning.reach_charge_indicator_scene != null:
		_charge_indicator = tuning.reach_charge_indicator_scene.instantiate() as SweetSpotIndicator
		if _charge_indicator != null:
			# Cuelga de un Node, no de un Node3D: su posicion es de mundo y se pone cada frame.
			_charge_indicator.reveal_delay = 0.0  # un filo cercano carga menos que el delay del arma
			_charge_indicator.scale = Vector3.ONE * tuning.reach_charge_indicator_scale
			add_child(_charge_indicator)
	if tuning == null or not tuning.grab_tether_enabled:
		return
	_tether = VfxTether.new()
	add_child(_tether)
	_tether.configure_arm(tuning)
	_tether.set_colors(tuning.grab_tether_braid_color, tuning.grab_tether_core_color)

## Refresca la cinta cuando NO hay agarre — con uno vivo `tick` ya la actualizó este frame. Existe
## solo por el columpio al filo, que cuelga de la misma cuerda pero no pasa por `tick`. Lo llama el
## Brazo cada frame (ver PlayerArm._process).
func sync_tether() -> void:
	if _mode == Mode.NONE:
		_update_tether()

func is_grabbing() -> bool:
	return _mode != Mode.NONE

## El antebrazo todavia esta volviendo al muñon. Mientras sea true el Brazo no se puede usar
## (ver PlayerArm._input): hay que esperar a que encaje.
func is_arm_returning() -> bool:
	return _forearm != null and _forearm.is_retracting()

## Sujeto ahora mismo de `point` (lo usa el bloque de traversal para soltarte antes de empujarte).
func is_grabbing_point(point: Node3D) -> bool:
	return _mode != Mode.NONE and _point == point

func is_orbiting() -> bool:
	return _mode == Mode.ORBIT

## Tangente cruda del giro en este instante (unitaria, Vector3.ZERO fuera de la orbita): la salida
## antes de que la pieza la corrija. La usa la flecha de salida del tubo negro (ArmSpinBar).
func orbit_tangent() -> Vector3:
	return _tangent() if _mode == Mode.ORBIT else Vector3.ZERO

func is_on_ledge() -> bool:
	return _mode in [Mode.LEDGE_IMPULSE, Mode.LEDGE_ROPE, Mode.LEDGE_JUMP,
			Mode.LEDGE_HOLD, Mode.LEDGE_CLIMB]

## El eje del tubo mientras das vueltas en uno (ArmSpinBar), o Vector3.INF si el foco de la camara
## sigue siendo el jugador. Girando, la camara mira el TUBO y el jugador da vueltas dentro del cuadro:
## seguir el cuerpo haria girar el encuadre con el, que marea y no deja leer la vuelta. La curva del
## prisma no lo pide — dura un codo y ya se planta detras de su salida (ver ArmCurvePrism).
func spin_focus() -> Vector3:
	if _mode != Mode.ORBIT or not (_point is ArmSpinBar):
		return Vector3.INF
	return _center

## Cuanto se aleja la camara mientras das vueltas en un tubo, como factor de su encuadre normal, o
## 1.0 (sin zoom) fuera del giro. Lo declara la PIEZA (`ArmSpinBar.camera_zoom_out`), no el tuning de
## camara: cuanto conviene abrirse depende del radio de la vuelta y del espacio que la rodea, y eso
## es cosa de cada tubo del nivel.
func spin_zoom() -> float:
	var bar := _point as ArmSpinBar
	if _mode != Mode.ORBIT or bar == null:
		return 1.0
	return bar.camera_zoom_out

## True mientras estas COLGADO de un punto (no girando). Es el estado que la camara encuadra distinto
## cuando el punto viaja.
func is_hanging() -> bool:
	return _mode == Mode.HANG

## A que velocidad viaja el punto del que colgas. Cero colgado de algo quieto, o fuera del cuelgue.
## La camara la usa para saber si hay un viaje que encuadrar y hacia donde va.
func hang_travel_velocity() -> Vector3:
	if _mode != Mode.HANG:
		return Vector3.ZERO
	# El riel encuadra por su cuenta: gira la camara hacia su salida mientras dura el recorrido (ver
	# ArmRailGrab._snap_camera), y el encuadre de viaje no tiene que pelearle.
	if _point is ArmRailGrab:
		return Vector3.ZERO
	return _pivot_velocity

## Cuelga al jugador de `pivot`, el NODO del que pende: el cuerpo lo sigue a donde vaya, asi que un
## agarre montado sobre algo que se mueve se lleva al jugador con el. `rest_offset` es el cuelgue en
## reposo en coordenadas de mundo — su largo es la cuerda y su direccion donde descansa el cuerpo.
## `outward` es hacia donde lo despide el salto de salida. `max_duration` 0 = colgado indefinido.
##
## Los tres ultimos son el columpio (ver `_advance_swing`): con `inertia` en 0 el cuelgue vuelve a
## ser el clavo rigido de antes.
func hang(point: Node3D, pivot: Node3D, rest_offset: Vector3, outward: Vector3,
		snap_duration: float, max_duration: float, stiffness: float, inertia: float,
		damping: float) -> void:
	if _player == null or pivot == null:
		return
	_begin(point, Mode.HANG, Exit.JUMP)
	_hang_pivot = pivot
	spawn_grab_star(pivot.global_position)
	_rest_offset = rest_offset if rest_offset.length_squared() > 0.0001 else Vector3.DOWN
	_swing_stiffness = maxf(0.0, stiffness)
	_swing_inertia = maxf(0.0, inertia)
	_swing_damping = maxf(0.0, damping)
	_swing_dir = _rest_offset.normalized()
	_swing_velocity = Vector3.ZERO
	_hang_body_velocity = Vector3.ZERO
	_rope_adjustable = false
	_pivot_previous = pivot.global_position
	_outward = outward
	_snap_from = _player.global_position
	_snap_elapsed = 0.0
	_snap_duration = maxf(0.0, snap_duration)
	_expires_at = World.real_now() + max_duration if max_duration > 0.0 else INF

## Cuelga de `pivot` DESDE DONDE ESTA el jugador: no viaja hasta el objeto. La cuerda mide la
## distancia al engancharse (entre `min_length` y `max_length`) y arranca inclinada hacia donde
## estabas, con tu velocidad convertida en vaiven: si llegaste lanzado, te columpias. La usa el riel
## (ArmRailGrab).
func hang_where_grabbed(point: Node3D, pivot: Node3D, min_length: float, max_length: float,
		stiffness: float, inertia: float, damping: float) -> void:
	if _player == null or pivot == null:
		return
	var offset := _player.global_position - pivot.global_position
	var incoming := _player.velocity
	var length := clampf(offset.length(), maxf(0.05, min_length), maxf(min_length, max_length))
	var direction := offset.normalized() if offset.length_squared() > 0.0001 else Vector3.DOWN
	# Snap corto: solo se nota si el largo quedo recortado por los topes.
	hang(point, pivot, Vector3.DOWN * length, Vector3.ZERO, 0.12, 0.0, stiffness, inertia, damping)
	if _mode != Mode.HANG:
		return
	_rope_adjustable = true
	_rope_min = maxf(0.05, min_length)
	_rope_max = maxf(_rope_min, max_length)
	_swing_dir = direction
	_swing_velocity = ((incoming - direction * incoming.dot(direction)) / length).limit_length(
			MAX_SWING_SPEED)

## Pone al jugador a girar alrededor del eje de un tubo. `axis` es la direccion del largo del tubo,
## `center` el punto del eje del que se agarro y `radius` a que distancia del eje orbita el cuerpo.
## `angular_speed` lleva el signo del sentido; `angle_budget` en radianes (INF = hasta que salte).
## `start_radial` fuerza DONDE arranca el recorrido, medido desde el eje: con Vector3.ZERO arranca
## donde esta parado el jugador (las vueltas del tubo negro), y con una direccion concreta arranca
## siempre en el mismo punto sin importar de donde vengas (la esquina del tubo blanco). En ese
## segundo caso `snap_duration` es el viaje hasta la entrada del recorrido.
func orbit(point: Node3D, axis: Vector3, center: Vector3, radius: float, angular_speed: float,
		angle_budget: float, exit_speed: float, exit_mode: Exit,
		start_radial := Vector3.ZERO, snap_duration := 0.0) -> void:
	if _player == null or axis.length_squared() < 0.0001:
		return
	_begin(point, Mode.ORBIT, exit_mode)
	var normalized_axis := axis.normalized()
	_center = center
	spawn_grab_star(center)
	_radius = maxf(0.05, radius)
	_angular_speed = angular_speed
	_angle_budget = angle_budget
	_exit_speed = exit_speed
	_spin_top_speed = 0.0
	_spin_bottom_speed = 0.0
	_spin_extra_energy = 0.0
	var anchor_from := _player.global_position
	if start_radial.length_squared() > 0.0001:
		anchor_from = center + start_radial.normalized() * _radius
	var basis_vectors := plane_basis(normalized_axis, center, anchor_from)
	_u = basis_vectors[0]
	_v = basis_vectors[1]
	_angle = 0.0
	_snap_from = _player.global_position
	_snap_elapsed = 0.0
	_snap_duration = maxf(0.0, snap_duration)
	if _snap_duration <= 0.0:
		_player.global_position = _orbit_position()

## Vueltas del tubo negro: la orbita se vuelve una vuelta de GIMNASTA. Bajando acelera, abajo va a
## `bottom_speed`, subiendo frena y en la cuspide pasa lento a `top_speed` — pero pasa: el giro no
## se apaga nunca, gira mientras se sostenga el boton. La velocidad sale solo de la altura (ver
## `_pendulum_speed`), asi que el ritmo es siempre el mismo y el stick no lo toca.
##
## `direction` es el sentido del giro (+1 / -1); `top_speed` y `bottom_speed` en rad/s.
##
## LA LLEGADA SE CONSERVA: `entry_speed` (rad/s, la rapidez con la que llegaste sobre el radio) es
## la velocidad con la que arranca el giro si supera a la del pendulo en ese punto. El sobrante se
## guarda como energia y se gasta con vida media `energy_half_life` hasta quedar en el pendulo de
## siempre. Sin esto, engancharte por ARRIBA te clavaba de una en la velocidad de la cuspide: un
## frenazo justo al entrar. Llegando lento no cambia nada.
func spin(point: Node3D, axis: Vector3, center: Vector3, radius: float, direction: float,
		exit_speed: float, top_speed: float, bottom_speed: float, entry_speed := 0.0,
		energy_half_life := 0.0) -> void:
	orbit(point, axis, center, radius, 0.0, INF, exit_speed, Exit.JUMP)
	if _mode != Mode.ORBIT:
		return
	_spin_top_speed = maxf(0.0, top_speed)
	_spin_bottom_speed = maxf(_spin_top_speed, bottom_speed)
	var pendulum := _pendulum_speed(_angle)
	var arrival := minf(maxf(0.0, entry_speed), _spin_bottom_speed)
	_spin_extra_energy = maxf(0.0, arrival * arrival - pendulum * pendulum)
	_spin_energy_half_life = maxf(0.0, energy_half_life)
	_angular_speed = _spin_speed(_angle) * (-1.0 if direction < 0.0 else 1.0)

## Lanza la cuerda hacia el filo. Es lo UNICO que hace el apreton: la cuerda vuela y, recien cuando
## su punta toca el borde, se resuelve que pasa (cuelgue, columpio o empujon — ver
## PlayerArm.connect_ledge). Hasta entonces el jugador cae y se mueve como si no hubiera apretado.
##
## Lanzarla desde el AIRE suspende la caida un instante (`ledge_reach_air_float_*`): es el tiempo de
## leer que la cuerda salio. Al conectar se corta, aunque le sobrara. Con la carga prendida no hay
## flote: el brazo carga y sale disparado (ver `_begin_charge`), y el flote queda para los taps.
func start_ledge_reach(ledge: LedgeProbe) -> void:
	if _player == null or ledge == null or ledge.collider == null:
		return
	_reach_ledge = ledge
	_hooked_enemy = null
	_begin_grab_reach()

## Lo mismo hacia un interactuable: el objeto no se activa al apretar sino cuando la punta lo toca.
## Mismo vuelo y mismo corte que el filo — para el brazo son la misma cuerda.
func start_interactable_reach(interactable: ArmInteractable) -> void:
	if _player == null or interactable == null:
		return
	_reach_interactable = interactable
	_hooked_enemy = null
	_begin_grab_reach()

## El agarre (filo o interactuable) no flota mientras carga: el flote del Brazo es de los taps.
func _begin_grab_reach() -> void:
	var tuning: ArmTuning = _player.arm.tuning
	if _can_charge():
		_begin_reach(0.0, 0.0)
	else:
		_begin_reach(tuning.ledge_reach_air_float_duration, tuning.ledge_reach_air_float_fall_scale)

## La cuerda del golpe de combate: el antebrazo vuela hasta el enemigo y el golpe conecta cuando
## llega (ver PlayerArm.connect_enemy). Su flote en el aire NO se corta al llegar: es el que te
## sostiene mientras lo traes. Una cuerda nueva reemplaza al enganche anterior.
func start_enemy_reach(enemy: EnemyBase) -> void:
	if _player == null or enemy == null:
		return
	_clear_reach()
	_hooked_enemy = null
	_reach_enemy = enemy
	var tuning: ArmTuning = _player.arm.tuning
	# Fuera de alcance la punta va a un punto CONGELADO al largo maximo, sobre la linea al enemigo: la
	# cuerda tiene que verse quedarse corta, no perseguirlo.
	var origin := _tether_anchor_on_player()
	var to_enemy := _enemy_anchor(enemy) - origin
	if to_enemy.length() > tuning.enemy_reach_range:
		_reach_miss_point = origin + to_enemy.normalized() * tuning.enemy_reach_range
	_begin_reach(tuning.enemy_reach_air_float_duration, tuning.enemy_reach_air_float_fall_scale,
			1.0, maxf(0.0, tuning.enemy_reach_acceleration_scale))

## La cuerda del tap de empujon (ver PlayerArm._tap_push): reemplaza a la cuerda que estaba volando
## al filo y va al punto. Como la del enemigo, soltar L1 no la corta: el tap ES soltar. Vuela mas
## rapido que la del filo (`tap_push_reach_speed_percent`), y por eso tambien carga menos.
func start_push_reach(point: Vector3) -> void:
	if _player == null or not point.is_finite():
		return
	_clear_reach()
	_hooked_enemy = null
	_reach_push_point = point
	var tuning: ArmTuning = _player.arm.tuning
	_begin_reach(tuning.ledge_reach_air_float_duration, tuning.ledge_reach_air_float_fall_scale,
			maxf(0.0, tuning.tap_push_reach_speed_percent) * 0.01)

## La cuerda vuela hacia un enemigo: el golpe todavia no conecto.
func is_reaching_enemy() -> bool:
	return _reach_enemy != null

## Arranca cualquier cuerda del Brazo. `speed_scale` escala velocidad y aceleracion juntas;
## `accel_scale` solo la aceleracion (la cuerda al enemigo). Con la carga prendida la punta no sale
## todavia: carga en el muñon y el estallido sale con el disparo.
func _begin_reach(air_float_duration: float, air_float_fall_scale: float,
		speed_scale := 1.0, accel_scale := 1.0) -> void:
	var tuning: ArmTuning = _player.arm.tuning
	_reach_boost = tuning.wall_boost_scale(_player.wall_slide.is_boosted) * speed_scale
	_reach_accel_scale = accel_scale
	_reach_speed = maxf(0.0, tuning.ledge_reach_speed) * _reach_boost
	_reach_travelled = 0.0
	_reach_distance = _tether_anchor_on_player().distance_to(_reach_target_position())
	if _player.is_airborne():
		_player.floater.start_float(air_float_duration, air_float_fall_scale)
	if _can_charge():
		_begin_charge()
	else:
		_spawn_reach_burst(_reach_travel_time(_reach_distance, _reach_speed,
				maxf(0.0, tuning.ledge_reach_acceleration) * _reach_boost * _reach_accel_scale))

## TODA cuerda del Brazo carga — agarre, tap de empujon y golpe al enemigo, en el piso y en el aire,
## deslizando una pared incluido (ahi la cuerda que llega arma el columpio, ver
## PlayerArm.connect_ledge). Con el columpio YA armado no se recarga: la cuerda esta tendida.
func _can_charge() -> bool:
	return _player.arm.tuning.reach_charge_enabled and not _player.wall_slide.is_ledge_swinging

## El brazo se queda en el muñon cargando lo que hubiera tardado la cuerda normal en llegar, menos lo
## que tarda el disparo: el total es el de siempre. La carga no toca el cuerpo: el flote, si lo hay,
## es el de la cuerda (los taps), y el bono del muro empujando ya entra en `_reach_speed`.
func _begin_charge() -> void:
	var tuning: ArmTuning = _player.arm.tuning
	var shot_time := _reach_distance / maxf(1.0, tuning.reach_charge_shot_speed)
	var travel_time := _reach_travel_time(_reach_distance, _reach_speed,
			maxf(0.0, tuning.ledge_reach_acceleration) * _reach_boost * _reach_accel_scale)
	_charge_duration = maxf(0.0, travel_time - shot_time)
	if _reach_enemy != null:
		_charge_duration *= maxf(0.0, tuning.enemy_reach_charge_scale)  # el golpe carga menos
	_charge_until = World.real_now() + _charge_duration
	_charge_shot = false
	_charge_pause_ends_usec = -1

## Segundos que tarda en recorrer `distance` algo que arranca a `speed` y acelera a `acceleration`.
static func _reach_travel_time(distance: float, speed: float, acceleration: float) -> float:
	if distance <= 0.0:
		return 0.0
	if acceleration <= 0.0:
		return distance / maxf(speed, 0.001)
	return (-speed + sqrt(speed * speed + 2.0 * acceleration * distance)) / acceleration

## El brazo esta cargando en el muñon: la cuerda todavia no salio.
func is_charging() -> bool:
	return _charge_until > -INF and not _charge_shot

## Termino la carga: el juego entero se queda quieto los frames de esta cuerda (ver
## `_charge_pause_frames`) antes de que salga el disparo. El primer frame vencido pide el hitstop;
## el disparo espera a que pase en tiempo real.
func _charge_pause_done() -> bool:
	if _charge_pause_ends_usec < 0:
		var frames: int = _charge_pause_frames()
		if frames <= 0:
			return true
		var duration: float = frames / 60.0
		_charge_pause_ends_usec = Time.get_ticks_usec() + int(duration * 1000000.0)
		GameManager.hit_stop(duration, null)
		return false
	return Time.get_ticks_usec() >= _charge_pause_ends_usec

## Cuantos frames pausa la cuerda que esta cargando, segun a que va. Se decide al terminar la carga:
## el tap que reemplaza a la cuerda del agarre ya es tap para entonces.
func _charge_pause_frames() -> int:
	var tuning: PlayerTuning = _player.tuning
	if _reach_push_point.is_finite():
		return tuning.hitstop_arm_tap_frames
	if _reach_enemy != null or _reach_miss_point.is_finite():
		return tuning.hitstop_arm_enemy_frames
	if _reach_ledge != null and _player.wall_slide.is_sliding:
		return tuning.hitstop_arm_swing_frames
	return tuning.hitstop_arm_hold_frames

## Termino la carga: sale el disparo, con el estallido que la cuerda normal tiene al apretar.
func _fire_charge() -> void:
	_charge_shot = true
	_reach_speed = maxf(1.0, _player.arm.tuning.reach_charge_shot_speed)
	if _charge_indicator != null:
		_charge_indicator.hide_indicator()
	_spawn_reach_burst(_reach_distance / _reach_speed)

## Adonde apunta la punta AHORA. Se recalcula cada frame en vez de congelarse al lanzar: un
## interruptor montado sobre una plataforma se mueve mientras la cuerda vuela.
func _reach_target_position() -> Vector3:
	if _reach_ledge != null:
		return _reach_ledge.anchor
	if is_instance_valid(_reach_interactable):
		# Al MARCADOR y no al centro del cuerpo: la punta tiene que llegar donde el jugador vio el
		# circulo. El fogonazo de la activacion si sale del cuerpo, que es otra cosa.
		return _reach_interactable.marker_position(_tether_anchor_on_player())
	if _reach_push_point.is_finite():
		return _reach_push_point
	if _reach_miss_point.is_finite():
		return _reach_miss_point
	if is_instance_valid(_reach_enemy):
		return _enemy_anchor(_reach_enemy)
	return _tether_anchor_on_player()

## Donde se engancha la cuerda en un enemigo: a la altura del torso, la misma que en el jugador.
func _enemy_anchor(enemy: EnemyBase) -> Vector3:
	return enemy.global_position + Vector3.UP * _player.arm.tuning.grab_tether_player_offset_y

## Hay cuerda en vuelo: ya apretaste, pero todavia no se agarro nada.
func is_reaching() -> bool:
	return _reach_ledge != null or _reach_interactable != null or _reach_enemy != null \
			or _reach_push_point.is_finite()

## El filo al que apunta la cuerda en vuelo, para que el marcador no se re-escanee mientras viaja.
func ledge_reach_target() -> LedgeProbe:
	return _reach_ledge

## El interactuable al que vuela la cuerda, para que el marcador tampoco se re-escanee mientras viaja.
func interactable_reach_target() -> ArmInteractable:
	return _reach_interactable

## Avanza la punta de la cuerda. Lo llama Player._physics_process ANTES del gate del agarre, asi el
## frame en el que conecta ya corre con el agarre puesto en vez de perder uno.
func tick_reach(delta: float) -> void:
	if not is_reaching():
		return
	# Lo que la cuerda persigue puede irse mientras vuela (el filo se descarga, el interruptor se
	# esconde o entra en cooldown). Sin destino no hay a que llegar: la cuerda se cae.
	if _reach_ledge != null and not is_instance_valid(_reach_ledge.collider):
		_clear_reach()
		return
	# Un objeto liberado compara igual a null: `!= null` no lo detecta. typeof sigue en TYPE_OBJECT
	# aunque este liberado, y es TYPE_NIL solo si de verdad no hay nada.
	if typeof(_reach_interactable) == TYPE_OBJECT and not is_instance_valid(_reach_interactable):
		_clear_reach()
		return
	# Un tiro fallido no depende del enemigo: la punta va a un punto fijo y vuelve igual.
	if typeof(_reach_enemy) == TYPE_OBJECT and not _reach_miss_point.is_finite() \
			and (not is_instance_valid(_reach_enemy) or not _reach_enemy.can_receive_hit()):
		_clear_reach()
		return
	var tuning: ArmTuning = _player.arm.tuning
	if is_charging():
		if World.real_now() < _charge_until:
			return
		if not _charge_pause_done():
			return
		_fire_charge()
	if not _charge_shot:
		_reach_speed += maxf(0.0, tuning.ledge_reach_acceleration) * _reach_boost * _reach_accel_scale * delta
	_reach_travelled += _reach_speed * delta
	if _reach_travelled < _reach_distance:
		return
	# Llego al filo antes de saber si el apreton era tap o mantener: espera a que se decida. Si era
	# tap, la cuerda se cambia al empujon (ver PlayerArm._tap_push) sin haber agarrado nada.
	if _reach_ledge != null and _player.arm.is_tap_undecided():
		return
	var ledge := _reach_ledge
	var interactable := _reach_interactable
	var enemy := _reach_enemy
	var missed := _reach_miss_point.is_finite()
	var push_point := _reach_push_point
	_finish_reach_speedlines()
	_clear_reach()
	if missed:
		return  # sin alcance: la cuerda se queda corta y se recoge sola (ver _update_tether)
	if push_point.is_finite():
		_player.floater.cancel_float()  # el jalon impone su propia vertical
		_player.arm.connect_tap_push(push_point)
		return
	if enemy != null:
		# El flote de la cuerda al enemigo NO se corta: te sostiene mientras lo traes.
		_hooked_enemy = enemy
		_hook_until = World.now() + _player.arm.hit_window()
		_player.arm.connect_enemy(enemy)
		return
	# El flote era para el vuelo de la cuerda: llegando ya no hace falta y estorbaria al empujon,
	# que impone su propia vertical.
	_player.floater.cancel_float()
	if ledge != null:
		_player.arm.connect_ledge(ledge)
	else:
		_player.arm.connect_interactable(interactable)

## Corta la cuerda antes de que llegue (soltar L1, otro L1, stun, respawn). No hay trayecto que
## devolver ni impulso que dar: nunca llego a agarrarse nada. La cuerda a un ENEMIGO no se corta
## por aca: es un tap (apretar y soltar), y soltar L1 no puede matar el golpe que ya salio.
func cancel_ledge_reach() -> bool:
	if not is_reaching() or is_reaching_enemy() or _reach_push_point.is_finite():
		return false
	_clear_reach()
	return true

func _clear_reach() -> void:
	_cancel_reach_speedlines()
	if _charge_until > -INF and _charge_indicator != null:
		_charge_indicator.hide_indicator()
	_charge_until = -INF
	_charge_duration = 0.0
	_charge_shot = false
	_charge_pause_ends_usec = -1
	_reach_ledge = null
	_reach_interactable = null
	_reach_enemy = null
	_reach_miss_point = Vector3.INF
	_reach_push_point = Vector3.INF
	_reach_speed = 0.0
	_reach_travelled = 0.0
	_reach_distance = 0.0
	_reach_boost = 1.0
	_reach_accel_scale = 1.0

## Desde abajo: impulso unico y cuerda que sostiene si no alcanza. A tu altura o mas abajo: correa.
func grab_ledge(ledge: LedgeProbe, apply_impulse: bool = true) -> void:
	if _player == null or ledge == null or ledge.collider == null:
		return
	var tuning: ArmTuning = _player.arm.tuning
	# Un filo a tu altura o POR DEBAJO no te acerca: la cuerda queda floja y seguis moviendote (la
	# correa). El empujon hacia el es del TAP (ver PlayerArm._tap_push).
	if apply_impulse and ledge.is_below(_player.global_position.y, tuning):
		start_leash(ledge, maxf(tuning.ledge_rope_max_length,
				_player.global_position.distance_to(_leash_pivot(ledge))))
		return
	var incoming := _player.velocity
	_begin(ledge.collider, Mode.LEDGE_IMPULSE if apply_impulse else Mode.LEDGE_ROPE, Exit.JUMP)
	_ledge = ledge
	var to_ledge := ledge.hang_position(tuning) - _player.global_position
	_ledge_velocity = incoming
	if apply_impulse:
		_ledge_velocity += to_ledge.normalized() * tuning.ledge_pull_impulse
	_clear_rope_wraps()
	_ledge_rope_length = maxf(tuning.ledge_hang_drop,
			_player.global_position.distance_to(_ledge_pivot()))

## Ata la CORREA al filo: cuerda floja de `length` metros. No toma el cuerpo — solo lo frena o lo
## cuelga cuando la cuerda se tensa (ver constrain_leash).
func start_leash(ledge: LedgeProbe, length: float) -> void:
	if _player == null or ledge == null or ledge.collider == null:
		return
	_leash_ledge = ledge
	_leash_length = maxf(_player.arm.tuning.ledge_hang_drop, length)
	_clear_rope_wraps()
	grabbed.emit(ledge.collider)

func is_leashed() -> bool:
	return _leash_ledge != null

## El filo de la correa, para que el marcador se quede en el mientras dure.
func leash_ledge() -> LedgeProbe:
	return _leash_ledge

## Corta la correa (soltar L1, stun, respawn). No le da nada al jugador: ya era dueño de su cuerpo.
func end_leash() -> void:
	if _leash_ledge == null:
		return
	var point := _leash_ledge.collider
	_leash_ledge = null
	_clear_rope_wraps()
	_clear_tether()
	released.emit(point)

## La correa despues del move del jugador (ver Player._physics_process). Floja no hace nada. Pasado el
## largo hay dos respuestas, y la frontera entre ellas es lo que evita que la cuerda tiemble:
## - **Colgar**: solo en el AIRE y con el cuerpo al menos `leash_hang_min_drop` por DEBAJO del filo.
##   Quedas colgado como en cualquier agarre, con lo que traias menos lo que tiraba hacia afuera.
## - **Frenar**: en el piso, o en el aire todavia cerca de la altura del filo. La cuerda no te toma: te
##   devuelve al largo y te quita lo que empujaba hacia afuera, y seguis siendo dueño del cuerpo.
## Colgado, la cuerda se afloja al pasar POR ENCIMA del filo o al pisar suelo (ver _tick_ledge): como
## colgar pide estar bastante mas abajo, entre una cosa y la otra queda un margen y no rebota.
func constrain_leash() -> void:
	if _leash_ledge == null:
		return
	if not LedgeProbe.is_still_there(_leash_ledge.collider):
		end_leash()
		return
	# La correa tampoco atraviesa el mundo: se quiebra igual que la cuerda tensa, y desde el ultimo
	# quiebre se mide cuanto queda y por debajo de que se cuelga. Sin esto la cuerda floja cruzaba el
	# bloque en recta y, al tensarse, el quiebre aparecia de golpe en medio de una cara.
	if not _wrap_rope():
		end_leash()  # tope de quiebres: la correa no se extiende mas, el antebrazo vuelve
		return
	var pivot := _rope_pivot()
	var free := _rope_free_length(_leash_length)
	var offset := _player.global_position - pivot
	var distance := offset.length()
	if distance <= free:
		return
	var outward := offset / distance
	var below := pivot.y - _player.global_position.y
	var grounded := World.on_solid_floor(_player)
	if not grounded and below >= _player.arm.tuning.leash_hang_min_drop:
		_hang_from_leash(outward)
		return
	if grounded:
		# En el piso se frena SOLO en planta: corregir hacia el filo (que suele estar abajo) metia el
		# cuerpo contra el suelo, el choque se comia el movimiento y la cuerda no frenaba nada.
		var flat_offset := Vector3(offset.x, 0.0, offset.z)
		var flat_reach := sqrt(maxf(0.0, free * free - offset.y * offset.y))
		if flat_offset.length() <= flat_reach:
			return
		outward = flat_offset.normalized()
		_player.move_and_collide(outward * flat_reach - flat_offset)
	else:
		_player.move_and_collide(pivot + outward * free - _player.global_position)
	var outgoing := maxf(0.0, _player.velocity.dot(outward))
	if outgoing <= 0.0:
		return
	# Lo que tiraba hacia afuera se pierde contra la cuerda: el momentum en planta y la vertical. La
	# locomocion no hace falta tocarla — se recalcula del stick cada frame y la posicion ya quedo al largo.
	_player.bump_velocity -= Vector3(outward.x, 0.0, outward.z) * outgoing
	_player.vertical_velocity -= outward.y * outgoing

## La correa se tenso en el aire bastante por debajo del filo: pasa a ser la cuerda de siempre.
func _hang_from_leash(outward: Vector3) -> void:
	var ledge := _leash_ledge
	var length := _leash_length
	var incoming := _player.velocity
	_leash_ledge = null  # sin released: la cuerda sigue, solo se tenso
	_begin(ledge.collider, Mode.LEDGE_ROPE, Exit.JUMP)
	_ledge = ledge
	_ledge_velocity = incoming - outward * maxf(0.0, incoming.dot(outward))
	# Los quiebres de la correa SIGUEN: tensarse no endereza la cuerda.
	_ledge_rope_length = length

## Colgado, la cuerda se AFLOJA: el cuerpo vuelve al jugador con lo que traia y queda la correa. Pasa
## al pasar por encima del filo (sigue en el aire) o al pisar suelo (`grounded`: sigue caminando).
## La correa vuelve a su largo entero: floja, la cuerda se da sola hasta el tope.
func _slacken_rope(grounded: bool) -> void:
	var ledge := _ledge
	var travel := _ledge_velocity
	# Aflojarse tampoco desenrolla: la cuerda sigue doblada en las mismas esquinas.
	var wraps := _rope_wraps
	var bends := _rope_wrap_bends
	var last_body := _wrap_last_body
	_reset_grab()  # sin _clear_tether ni released: la cuerda sigue, solo se aflojo
	_rope_wraps = wraps
	_rope_wrap_bends = bends
	_wrap_last_body = last_body
	_player.set_momentum(Vector3(travel.x, 0.0, travel.z))
	if grounded:
		_player.vertical_velocity = -1.0
		_player.air_state = Player.AirState.GROUNDED
	else:
		_player.vertical_velocity = travel.y
		_player.air_state = Player.AirState.AIRBORNE
	_leash_ledge = ledge
	_leash_length = _player.arm.tuning.ledge_rope_max_length

## La cuerda floja: de la punta (el filo) al muñon, con ondas que corren y una panza hacia abajo,
## las dos proporcionales a cuanta cuerda sobra. Tirante es una recta.
func _draw_leash_tether() -> void:
	var tuning: ArmTuning = _player.arm.tuning
	# Los tramos enrollados van tirantes de esquina a esquina; solo el ultimo, el que llega a la mano,
	# serpentea con lo que sobra de cuerda.
	var points := _rope_draw_path()
	var anchor := points[points.size() - 1]
	var near := _tether_visual_origin()
	var span := near - anchor
	var slack := clampf(1.0 - span.length() / maxf(0.01, _rope_free_length(_leash_length)), 0.0, 1.0)
	var side := span.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
	var time: float = World.now() * tuning.leash_wave_speed
	var segments := maxi(3, tuning.leash_segments)
	# Sin el primer punto (ya esta: el filo o el ultimo quiebre) ni el ultimo (_draw_tether agrega el muñon).
	for index in range(1, segments):
		var t := float(index) / float(segments)
		var envelope := sin(PI * t)  # las puntas quedan clavadas: el filo y la mano
		var wave: float = sin(TAU * tuning.leash_wave_frequency * t - time) * tuning.leash_wave_amplitude
		points.append(anchor + span * t + (side * wave + Vector3.DOWN * tuning.leash_sag) * envelope * slack)
	_draw_tether(points)

## Base del plano de giro para un tubo: `u` apunta del eje al jugador (el giro arranca donde esta
## parado, sin saltos al enganchar) y `v` la completa. Es `static` porque el tubo la necesita ANTES
## de llamar a orbit(), para saber cuanto le falta girar hasta su direccion de salida
## (ver ArmCurvePrism): las dos cuentas tienen que salir de la MISMA base o no coinciden.
static func plane_basis(axis: Vector3, center: Vector3, from: Vector3) -> Array[Vector3]:
	var normalized_axis := axis.normalized()
	var radial := from - center
	radial -= normalized_axis * radial.dot(normalized_axis)
	if radial.length_squared() < 0.0001:
		radial = Vector3.DOWN - normalized_axis * Vector3.DOWN.dot(normalized_axis)
	if radial.length_squared() < 0.0001:
		radial = normalized_axis.cross(Vector3.RIGHT)
	var u := radial.normalized()
	return [u, normalized_axis.cross(u).normalized()]

## Comun a las dos formas: limpia la autoridad vertical en curso y congela el cuerpo. Si el jugador
## llegaba saltando o flotando, ese arco muere aca (si no, al soltarse reaparece la vertical vieja).
func _begin(point: Node3D, mode: Mode, exit_mode: Exit) -> void:
	_point = point
	_mode = mode
	_exit = exit_mode
	_expires_at = INF
	_hooked_enemy = null  # el agarre nuevo se queda con la cuerda
	_player.cancel_jump_arc()
	_player.floater.cancel_float()
	_player.dash.cancel()
	_player.bump_velocity = Vector3.ZERO
	_player.vertical_velocity = 0.0
	_player.velocity = Vector3.ZERO
	# Enganchar DESDE un wall slide se lee como rebotar la pared: el arco ya te despega solo, asi que
	# lo que falta es el golpe visual del wall jump. El impulso no se toca — el recorrido es de la pieza.
	if _player.wall_slide.is_sliding:
		var outward := _player.wall_slide.wall_normal
		_player.spawn_traversal_bounce_vfx(_player.global_position - outward * 0.35, outward)
		_player.wall_slide.cancel()
	grabbed.emit(point)

## Corre en lugar de TODO el resto del ciclo fisico (ver Player._physics_process): nada de gravedad,
## locomocion ni momentum mientras dure.
func tick(delta: float) -> void:
	if _mode == Mode.NONE:
		return
	# Lo que sostiene se fue: borrado, o pasado al otro mundo (su WorldMembership le apago la
	# colision). Colgado de eso el jugador quedaria agarrado de aire, asi que se suelta y cae con lo
	# que traia. Vale para todo agarre: filo, punto, tubo o riel de una pieza de un solo mundo.
	if not LedgeProbe.is_still_there(_point):
		release()
		return
	_player.velocity = Vector3.ZERO
	_player.vertical_velocity = 0.0
	match _mode:
		Mode.HANG:
			_tick_hang(delta)
		Mode.ORBIT:
			_tick_orbit(delta)
		Mode.LEDGE_IMPULSE, Mode.LEDGE_ROPE, Mode.LEDGE_JUMP:
			_tick_ledge(delta)
		Mode.LEDGE_HOLD:
			_tick_ledge_hold(delta)
		Mode.LEDGE_CLIMB:
			_tick_ledge_climb(delta)
	_update_tether()

## Dibuja la cinta con las posiciones que el agarre acaba de resolver ESTE frame. El cuelgue nace
## del pivote real (que puede viajar con una plataforma); los tubos y prismas nacen del punto del eje
## donde el jugador se engancho. Asi la cuerda siempre dice de que objeto estas sostenido.
##
## Sin agarre la cinta no siempre se apaga: el columpio al filo vive en PlayerWallSlide y no pasa por
## acá, pero cuelga de la misma cuerda y tiene que verse igual.
func _update_tether() -> void:
	if _tether == null:
		return
	if _player == null:
		_clear_tether()
		return
	var origin := _center
	if _mode == Mode.NONE:
		if is_reaching():
			_draw_reach_tether()
			return
		if is_leashed():
			_draw_leash_tether()
			return
		if _hook_holds():
			_draw_hook_tether()
			return
		# Llevado por una Helping Hand hold: no es un agarre, pero el que sostiene la bola es el Brazo,
		# y se tiene que ver la cuerda de la bola hasta el muñon (ver HelpingHandHold).
		if _player.holder != null:
			_draw_tether(PackedVector3Array([_player.holder.ball_position()]))
			return
		if not _player.wall_slide.is_ledge_swinging:
			_clear_tether()
			return
		origin = _player.wall_slide.ledge_swing_anchor
	elif _mode == Mode.HANG and is_instance_valid(_hang_pivot):
		origin = _hang_pivot.global_position
	elif _mode == Mode.LEDGE_HOLD or _mode == Mode.LEDGE_CLIMB:
		# Agarrado al filo con las manos (shimmy) y subiendo, el Brazo ya no sostiene nada: vuelve al
		# muñon. Si dash te devuelve a la cuerda, la rama de abajo lo saca de nuevo.
		_clear_tether()
		return
	elif is_on_ledge() and _ledge != null:
		# La cuerda del filo puede venir quebrada contra el mundo: se dibuja por su recorrido real,
		# o la cinta cruzaria por dentro del bloque que la esta doblando.
		_draw_tether(_rope_draw_path())
		return
	_draw_tether(PackedVector3Array([origin]))

## La cuerda sigue tendida al enemigo enganchado durante la ventana del golpe. Despues se suelta y se
## recoge como latigo (igual que al soltar un filo) mientras el push lanza a uno hacia el otro: el
## tiron SE VE en esa recogida.
func _hook_holds() -> bool:
	if _hooked_enemy == null:
		_link_reach_from = -INF
		return false
	if is_instance_valid(_hooked_enemy) and World.now() < _hook_until:
		return true
	_hooked_enemy = null
	_link_reach_from = -INF
	return false

## La cuerda al enemigo enganchado. En el Brazo-link el puño todavia puede estar volando: se dibuja
## solo el tramo recorrido, como la cuerda en vuelo.
func _draw_hook_tether() -> void:
	var anchor := _enemy_anchor(_hooked_enemy)
	if _link_reach_from > -INF and _link_reach_seconds > 0.0:
		var progress := clampf((World.real_now() - _link_reach_from) / _link_reach_seconds, 0.0, 1.0)
		if progress < 1.0:
			_draw_tether(PackedVector3Array([_tether_visual_origin().lerp(anchor, progress)]))
			return
	_draw_tether(PackedVector3Array([anchor]))

## Brazo-link (ver PlayerArm._try_brazo_link): el antebrazo vuela al enemigo a `speed` y queda
## enganchado hasta `end_link_reach`, que lo recoge como latigo mientras el otro llega. Devuelve los
## segundos (reloj del Player) que tarda el puño en llegar: el tiron espera ese tiempo.
func start_link_reach(enemy: EnemyBase, speed: float) -> float:
	if _player == null or not is_instance_valid(enemy):
		return 0.0
	_clear_reach()
	if _forearm != null:
		_forearm.dock()  # corta una vuelta en curso: el puño sale de nuevo desde el muñon
	Sfx.play(_player, Sfx.Event.ARM_REACH)
	_hooked_enemy = enemy
	_hook_until = INF
	_link_reach_seconds = _tether_visual_origin().distance_to(_enemy_anchor(enemy)) / maxf(1.0, speed)
	_link_reach_from = World.real_now()
	return _link_reach_seconds

## Termina el Brazo-link: el enganche se suelta y la cuerda se recoge sola en el proximo dibujo.
func end_link_reach() -> void:
	if _link_reach_from == -INF:
		return
	_link_reach_from = -INF
	_hook_until = 0.0

## La cuerda EN VUELO: solo se dibuja el tramo que su punta ya recorrio. El vinculo con el filo
## recien existe cuando llega — antes seria mentir sobre un agarre que no hay. El progreso sale del
## vuelo real (medido desde el torso); lo que se dibuja arranca en el muñon.
func _draw_reach_tether() -> void:
	if is_charging():
		_draw_charge()
		return
	var target := _reach_target_position()
	if _forearm != null:
		# Al objetivo real: con la punta recien salida, mirar a la punta seria mirar al propio corte.
		_forearm.aim_at(target)
	var from := _tether_visual_origin()
	var progress := 1.0
	if _reach_distance > 0.0:
		progress = clampf(_reach_travelled / _reach_distance, 0.0, 1.0)
	if is_instance_valid(_reach_speedlines):
		_reach_speedlines.sync_flight(from, target, progress)
	_draw_tether(PackedVector3Array([from.lerp(target, progress)]))

## La carga: no hay cuerda todavia. El antebrazo queda pegado al muñon apuntando al objetivo y el
## reloj del sweet spot se contrae hasta coincidir justo cuando sale el disparo.
func _draw_charge() -> void:
	if _forearm != null:
		_forearm.dock()  # corta una vuelta en curso: el brazo ya esta cargando el tiro siguiente
		_forearm.aim_at(_reach_target_position())
	if _tether != null:
		_tether.clear_tether()
	if _charge_indicator == null:
		return
	var tuning: ArmTuning = _player.arm.tuning
	var held := _charge_duration - maxf(0.0, _charge_until - World.real_now())
	_charge_indicator.global_position = _tether_visual_origin()
	# Sin ventana propia: la "ventana" es el instante del disparo, asi que el aro llega al interior
	# justo al terminar la carga y el disparo lo apaga ahi mismo.
	_charge_indicator.update_charge(held, _charge_duration, 1.0, tuning.reach_charge_indicator_color, true)

## Dibuja la cinta desde la PUNTA (`far[0]`, lo que te sostiene) pasando por los quiebres hasta el
## muñon. Si hay antebrazo, el puño va en la punta y la cinta termina en su corte.
func _draw_tether(far: PackedVector3Array) -> void:
	_probe_rope("draw", far)
	if _forearm != null:
		# El muñon mira al tramo de cuerda que sale de el: el objetivo, o el ultimo quiebre.
		_forearm.aim_at(far[far.size() - 1])
	var near := _tether_visual_origin()
	var path := far.duplicate()
	path.append(near)
	_probe_double(path)
	if _forearm != null:
		path[0] = _forearm.fly_to(path[0], path[0] - path[1])
	_tether.update_tether_path(path, 1.0)

## Apaga la cuerda. Con el antebrazo afuera no se apaga de golpe: arranca la vuelta y desde ahi la
## cinta la dibuja el antebrazo hasta que encaja (ver PlayerArmForearm.retract).
func _clear_tether() -> void:
	_probe_rope("clear", PackedVector3Array())
	if _forearm != null and _player != null and _forearm.retract(_tether, _player.arm.tuning):
		return
	if _tether != null:
		_tether.clear_tether()

## El antebrazo encajo en el muñon: el estallido del Brazo, el mismo de la salida. Sin escena en
## `burst_vfx_scene` cae al estallido del wall bounce en fucsia, como estaba antes.
func _on_forearm_retracted(at: Vector3, aim: Vector3) -> void:
	var tuning: ArmTuning = _player.arm.tuning
	var host := _player.get_parent()
	if tuning.burst_vfx_scene != null:
		# Cuelga del Player, no del nivel: el antebrazo encaja en el muñon y el estallido tiene que
		# seguir ahi aunque el cuerpo se mueva, no quedarse flotando donde encajo.
		VfxInjector.spawn_impact_recolored(tuning.burst_vfx_scene, _player, at,
				tuning.retract_snap_vfx_scale, tuning.burst_core_color, tuning.burst_edge_color,
				tuning.retract_snap_vfx_brightness)
		return
	VfxInjector.spawn_impact_recolored(_player.tuning.traversal_bounce_vfx,
			host if host != null else _player, at, tuning.retract_snap_vfx_scale,
			World.COLOR_ARM_INTERACT, World.COLOR_ARM_INTERACT_EMISSION,
			tuning.retract_snap_vfx_brightness, aim)

## La cuerda sale: las speedlines a lo largo de la cuerda o, sin escena, el estallido del Brazo en el
## muñon, de donde se la ve nacer. `shot_time` son los segundos que tarda el puño en llegar.
func _spawn_reach_burst(shot_time: float) -> void:
	Sfx.play(_player, Sfx.Event.ARM_REACH)  # toda cuerda que sale, cargada o no
	var tuning: ArmTuning = _player.arm.tuning
	var host := _player.get_parent()
	if tuning.reach_speedlines_vfx_scene != null:
		_spawn_reach_speedlines(host if host != null else _player, shot_time)
		return
	if tuning.burst_vfx_scene == null:
		return
	VfxInjector.spawn_impact_recolored(tuning.burst_vfx_scene, host if host != null else _player,
			_tether_visual_origin(), tuning.reach_burst_scale, tuning.burst_core_color,
			tuning.burst_edge_color, tuning.reach_burst_brightness)

## Las speedlines siguen al puño durante el vuelo (`sync_flight`) y quedan clavadas en el mundo al
## llegar para apagar su cola (`finish_flight`).
func _spawn_reach_speedlines(parent: Node, shot_time: float) -> void:
	_cancel_reach_speedlines()
	var tuning: ArmTuning = _player.arm.tuning
	var target := _reach_target_position()
	if _forearm != null:
		_forearm.aim_at(target)
	var vfx := tuning.reach_speedlines_vfx_scene.instantiate()
	parent.add_child(vfx)
	vfx.set("width", tuning.reach_speedlines_width)
	vfx.set("tail_speed", tuning.reach_speedlines_tail_speed)
	VfxInjector.apply_look(vfx, true, tuning.burst_core_color, tuning.burst_edge_color,
			tuning.reach_speedlines_brightness)
	if vfx.has_signal("finished"):
		vfx.connect("finished", vfx.queue_free, CONNECT_ONE_SHOT)
	if vfx is VfxBrazoSpeedlines:
		var speedlines := vfx as VfxBrazoSpeedlines
		speedlines.launch_driven(_tether_visual_origin(), target)
		_reach_speedlines = speedlines
	elif vfx.has_method("launch"):
		vfx.call("launch", _tether_visual_origin(), target, shot_time)
	else:
		vfx.queue_free()

func _finish_reach_speedlines() -> void:
	if not is_instance_valid(_reach_speedlines):
		_reach_speedlines = null
		return
	var target := _reach_target_position()
	if _forearm != null:
		_forearm.aim_at(target)
	_reach_speedlines.sync_flight(_tether_visual_origin(), target, 1.0)
	_reach_speedlines.finish_flight()
	_reach_speedlines = null

func _cancel_reach_speedlines() -> void:
	if is_instance_valid(_reach_speedlines):
		_reach_speedlines.cancel_flight()
	_reach_speedlines = null

## El puño se agarro de algo: la estrella del Brazo en `at`. Devuelve false si `ArmTuning` no tiene
## escena, para que el llamador decida si cae a otro efecto.
func spawn_grab_star(at: Vector3) -> bool:
	var tuning: ArmTuning = _player.arm.tuning
	if tuning.grab_star_vfx_scene == null:
		return false
	var host := _player.get_parent()
	VfxInjector.spawn_impact_recolored(tuning.grab_star_vfx_scene, host if host != null else _player,
			at, tuning.grab_star_scale, tuning.burst_core_color, tuning.burst_edge_color,
			tuning.grab_star_brightness)
	return true

## La estrella del agarre sobre el puño (el hold al enemigo listo, ver PlayerArm._pulse_hold_star).
## Cuelga del Player para acompañarlo; se devuelve para que el llamador la corte al soltar.
func spawn_arm_star() -> Node:
	var tuning: ArmTuning = _player.arm.tuning
	if tuning.grab_star_vfx_scene == null:
		return null
	var at := _tether_anchor_on_player()
	if _forearm != null:  # origen en el codo y +Y hacia el puño: la estrella va en los nudillos
		at = _forearm.global_position \
				+ _forearm.global_basis.y.normalized() * _forearm.fist_reach
	return VfxInjector.spawn_impact_recolored(tuning.grab_star_vfx_scene, _player, at,
			tuning.grab_star_scale, tuning.burst_core_color, tuning.burst_edge_color,
			tuning.grab_star_brightness)

## De donde SE VE salir la cuerda: colgado, las MANOS (el maniqui se alinea con la cuerda alrededor
## de ellas, ver PlayerAnimationController.rope_grip); si no, el corte del muñon del Brazo, o el torso
## si no hay antebrazo. Solo dibujo: el vuelo y los alcances se miden desde `_tether_anchor_on_player`.
func _tether_visual_origin() -> Vector3:
	var animation := _player.get_node_or_null("AnimationController") as PlayerAnimationController
	if animation != null and animation.rope_grip() != Vector3.INF:
		return animation.rope_grip()
	if _forearm != null:
		return _forearm.split_point()
	return _tether_anchor_on_player()

## Donde la cinta llega al cuerpo. Es tambien de donde SALE la cuerda al lanzarla, asi que la
## distancia que tiene que volar se mide desde el mismo punto que se dibuja.
func _tether_anchor_on_player() -> Vector3:
	return _player.global_position + Vector3.UP * _player.arm.tuning.grab_tether_player_offset_y

func _tick_hang(delta: float) -> void:
	if World.real_now() >= _expires_at or not is_instance_valid(_hang_pivot):
		release()
		return
	# El rebote de salida sigue al punto: si lo que lleva el agarre gira, el wall jump sale hacia
	# donde el cilindro apunta AHORA y no hacia donde apuntaba al engancharse.
	var grab := _point as ArmGrabPoint
	if grab != null:
		_outward = grab.outward()
	if _rope_adjustable:
		_steer_rope(delta)
	_advance_swing(delta)
	var target := _hang_pivot.global_position + _swing_dir * _rope_length()
	_snap_elapsed += delta
	var snapping := _snap_duration > 0.0 and _snap_elapsed < _snap_duration
	if snapping:
		target = _snap_from.lerp(target, _snap_elapsed / _snap_duration)
	# El viaje del enganche no es velocidad del cuerpo: soltarse en pleno snap se lleva solo la del pivote.
	if snapping:
		_hang_body_velocity = _pivot_velocity
	elif delta > 0.0:
		_hang_body_velocity = (target - _player.global_position) / delta
	_player.global_position = target

## El cuelgue es un PENDULO, no un clavo. Tres fuerzas sobre la direccion de la cuerda:
##
## - **La cuerda** (`stiffness`): tira hacia el reposo. Sola devuelve el cuerpo bajo el punto.
## - **El rezago** (`inertia`): el cuerpo se queda atras mientras el pivote viaja, asi que la cuerda
##   se inclina en contra del movimiento. Es lo que hace que una plataforma que arranca te lleve
##   colgando de costado en vez de arrastrarte rigido, y es la parte que se VE.
## - **El rozamiento** (`damping`): apaga las oscilaciones; sin el el columpio no para nunca.
##
## El rezago se mide contra la VELOCIDAD del pivote y no contra su aceleracion: un pendulo de verdad
## solo se inclina mientras acelera y vuelve a la vertical en pleno viaje, y eso deja de leerse
## apenas la plataforma agarra ritmo. Medido asi la inclinacion se SOSTIENE todo el trayecto, que es
## como se cuenta que te estan llevando. Es feel, no fisica.
##
## Se integra la DIRECCION y no la posicion: el cuerpo sale siempre de pivote + direccion * largo,
## asi que la cuerda no se estira por mucho que acelere lo que te lleva.
func _advance_swing(delta: float) -> void:
	if delta <= 0.0:
		return
	var pivot := _hang_pivot.global_position
	_pivot_velocity = (pivot - _pivot_previous) / delta
	_pivot_previous = pivot
	var rest_dir := _rest_offset.normalized()
	var accel := (rest_dir - _swing_dir) * _swing_stiffness
	accel -= _pivot_velocity * (_swing_inertia / _rope_length())
	accel -= _swing_velocity * _swing_damping
	_swing_velocity += accel * delta
	# Giro puro: lo que empuja a lo largo de la cuerda estiraria el cuelgue, asi que se descarta.
	_swing_velocity -= _swing_dir * _swing_velocity.dot(_swing_dir)
	_swing_velocity = _swing_velocity.limit_length(MAX_SWING_SPEED)
	var swung := _swing_dir + _swing_velocity * delta
	_swing_dir = swung.normalized() if swung.length_squared() > 0.0001 else rest_dir

## Colgado de la cuerda los GATILLOS la mueven: L2 (`wall_slide`) TREPA y R2 (`meter_button`) DA
## CUERDA. +1 trepa, -1 baja; los dos juntos o ninguno, 0. El stick queda entero para balancearse.
## Vale para los dos cuelgues: el del filo y el de un punto del Brazo.
func _rope_climb_input() -> float:
	var climb := 0.0
	if Input.is_action_pressed("wall_slide"):
		climb += 1.0
	if Input.is_action_pressed("meter_button"):
		climb -= 1.0
	return climb

## La cuerda del cuelgue con los mismos gestos que la del filo: L2 TREPA y R2 DA CUERDA
## (`ledge_rope_climb_speed` / `ledge_rope_descend_speed`, ver `_rope_climb_input`), y el stick te
## mece hacia cualquier lado (`ledge_rope_sway_acceleration`).
func _steer_rope(delta: float) -> void:
	var tuning: ArmTuning = _player.arm.tuning
	var climb := _rope_climb_input()
	if climb != 0.0:
		var speed := tuning.ledge_rope_climb_speed if climb > 0.0 else tuning.ledge_rope_descend_speed
		var length := clampf(_rope_length() - climb * speed * delta, _rope_min, _rope_max)
		# El cuelgue mueve el cuerpo sin colisionar: dar cuerda contra el piso lo meteria adentro.
		var grow := length - _rope_length()
		if grow <= 0.0 or not _player.test_move(_player.global_transform, _swing_dir * grow):
			_rest_offset = Vector3.DOWN * length
	var sway := _player.locomotion.camera_relative(_player.locomotion.read_move_input())
	_swing_velocity += sway * tuning.ledge_rope_sway_acceleration / _rope_length() * delta

## Largo de la cuerda: el del `hang_offset` del punto. Nunca cero, o la direccion no diria nada.
func _rope_length() -> float:
	return maxf(0.05, _rest_offset.length())

## Impulso balistico y cuerda unilateral: acercarse acorta el cuelgue; alejarse lo tensa.
## Toda correccion pasa por la capsula, nunca atraviesa el mundo.
func _tick_ledge(delta: float) -> void:
	if _ledge == null or delta <= 0.0:
		release()
		return
	var tuning: ArmTuning = _player.arm.tuning
	var aim := _player.locomotion.camera_relative(_player.locomotion.read_move_input())
	# Trepar y dar cuerda son de los gatillos; el stick solo mece (y bombea con B).
	var climb := _rope_climb_input()
	var wall := _ledge_contact_normal()
	var swinging := Input.is_action_pressed("dodge") and wall != Vector3.ZERO
	# La cuerda se quiebra contra el mundo ANTES de resolver el giro: el pivote y el largo libre de
	# este frame salen de ahi, no del ancla.
	if not _wrap_rope():
		release()  # tope de quiebres: la cuerda no se extiende mas, el antebrazo vuelve
		return
	var pivot := _rope_pivot()
	var offset := _player.global_position - pivot
	var distance := offset.length()
	# El largo es TOTAL (filo -> quiebres -> cuerpo); lo enrollado ya esta gastado. Trepando colgado de
	# una esquina se llega hasta `ledge_hang_drop` por debajo de ELLA, igual que bajo el filo.
	var spent := _rope_spent()
	if not swinging and climb != 0.0:
		var speed := tuning.ledge_rope_climb_speed if climb > 0.0 else tuning.ledge_rope_descend_speed
		_ledge_rope_length = clampf(_ledge_rope_length - climb * speed * delta,
				spent + tuning.ledge_hang_drop, maxf(tuning.ledge_rope_max_length, spent + distance))
	elif _mode == Mode.LEDGE_IMPULSE:
		_ledge_rope_length = minf(_ledge_rope_length, spent + maxf(tuning.ledge_hang_drop, distance))
	if swinging:
		_mode = Mode.LEDGE_ROPE
		var tangent := Vector3.UP.cross(wall).normalized()
		var push := aim.dot(tangent)
		# Como un columpio de plaza: empujar EN el sentido en que ya vas rinde mas cuanto mas rapido
		# vas. Contra el movimiento rinde lo de siempre (frenar no se vuelve mas facil).
		var boost := 1.0
		if push * _ledge_velocity.dot(tangent) > 0.0:
			boost += tuning.ledge_pendulum_speed_gain * _ledge_velocity.length()
		_ledge_velocity += tangent * push * tuning.ledge_pendulum_acceleration * boost * delta
	elif _mode == Mode.LEDGE_ROPE:
		# Colgado, el stick te mece HACIA DONDE APUNTE. Sin boton y sin pedir muro: es acomodarse, no
		# la tecnica. Antes solo valia la tangente del filo porque el otro eje recogia y daba cuerda;
		# eso paso a los gatillos y el stick quedo entero para balancearse.
		#
		# La fuerza es la de `ledge_rope_sway_acceleration`, bien por debajo del bombeo con B, y el
		# amortiguado de la cuerda se la come rapido: mece un poco y no te cruza medio nivel.
		_ledge_velocity += aim * tuning.ledge_rope_sway_acceleration * delta
	_ledge_velocity.y += _player.tuning.gravity * delta
	_ledge_velocity *= exp(-(tuning.ledge_pendulum_damping if swinging else tuning.ledge_rope_damping) * delta)
	var target := _player.global_position + _ledge_velocity * delta
	var free := _rope_free_length(_ledge_rope_length)
	var radial := target - pivot
	if radial.length() > free:
		target = pivot + radial.normalized() * free
	# Colgado, pasar por ENCIMA de lo que te sostiene afloja la cuerda: dejas de colgar y volas con lo
	# que traias, atado por la correa. Lo que te sostiene es el PIVOTE (el filo, o la esquina donde se
	# quebro la cuerda), no el filo: colgado de una esquina mas alta que el, medir contra el filo te
	# soltaba apenas te enganchabas. El impulso inicial no: ese viaje va hacia el filo y lo topa.
	if target.y > pivot.y and _mode != Mode.LEDGE_IMPULSE:
		_slacken_rope(false)
		return
	target.y = minf(target.y, pivot.y)
	_ledge_floor_hit = false
	_move_ledge_body(target - _player.global_position)
	# Colgado, pisar suelo (llegar arriba por poco, o dar cuerda hasta el piso) te devuelve el cuerpo:
	# seguis caminando atado. El impulso inicial no: suele arrancar desde el piso.
	if _ledge_floor_hit and _mode != Mode.LEDGE_IMPULSE:
		_slacken_rope(true)
		return
	radial = _player.global_position - pivot
	if radial.length() >= free - 0.01:
		var direction := radial.normalized()
		_ledge_velocity -= direction * maxf(0.0, _ledge_velocity.dot(direction))
	_face_swing()
	var to_hold := _ledge.hang_position(tuning) - _player.global_position
	var returning := _mode != Mode.LEDGE_JUMP or (_ledge_velocity.y <= 0.0 and _ledge_velocity.dot(to_hold) > 0.0)
	if not swinging and returning and climb >= 0.0 and to_hold.length() <= tuning.ledge_climb_capture_distance:
		_capture_ledge()
	elif _mode == Mode.LEDGE_IMPULSE and _ledge_velocity.y <= 0.0:
		_mode = Mode.LEDGE_ROPE
	elif _mode == Mode.LEDGE_JUMP and _ledge_velocity.y <= 0.0 \
			and (to_hold.length() > tuning.ledge_climb_capture_distance or _ledge_velocity.dot(to_hold) > 0.0):
		_mode = Mode.LEDGE_ROPE

## Entrada desde el arco de wall slide: captura sin otro impulso ni jalon por encima.
func catch_ledge(ledge: LedgeProbe) -> bool:
	if ledge == null or not is_instance_valid(ledge.collider):
		return false
	if _player.global_position.distance_to(ledge.hang_position(_player.arm.tuning)) > _player.arm.tuning.ledge_climb_capture_distance:
		return false
	if _player.test_move(_player.global_transform, ledge.hang_position(_player.arm.tuning) - _player.global_position):
		return false
	grab_ledge(ledge, false)
	return _capture_ledge()

func is_holding_ledge() -> bool:
	return _mode == Mode.LEDGE_HOLD

## El filo del que estas agarrado, o null fuera de LEDGE_HOLD. Lo lee la animacion: encara el maniqui
## a la pared y pega manos y pies (el cuerpo fisico conserva su encare, ver `_face_block_ledge`).
func grabbed_ledge() -> LedgeProbe:
	return _ledge if _mode == Mode.LEDGE_HOLD else null

## Velocidad del shimmy de este frame, o Vector3.ZERO fuera de LEDGE_HOLD. Su signo contra el filo dice
## hacia que lado se recorre el borde.
func ledge_shimmy_velocity() -> Vector3:
	return _shimmy_velocity if _mode == Mode.LEDGE_HOLD else Vector3.ZERO

## Columpio al filo desde el wall slide: el punto de la cuerda a `distance` metros del muñon, hacia el
## filo, donde cierra la mano izquierda (ver RopeGripHandIK). Vector3.INF si no hay columpio al filo.
func ledge_swing_grip_point(distance: float) -> Vector3:
	if _player == null or _mode != Mode.NONE or not _player.wall_slide.is_ledge_swinging:
		return Vector3.INF
	var near := _tether_visual_origin()
	var rope := _player.wall_slide.ledge_swing_anchor - near
	if rope.length() < 0.01:
		return Vector3.INF
	return near + rope.normalized() * minf(distance, rope.length())

## Colgado de la cuerda del Brazo: de un punto (HANG) o de un filo (LEDGE_ROPE / LEDGE_JUMP). Lo lee
## la animacion (quieto, trepando o balanceandose).
func is_hanging_from_arm() -> bool:
	return _mode == Mode.HANG or _mode == Mode.LEDGE_ROPE or _mode == Mode.LEDGE_JUMP

## De donde cuelga el cuerpo AHORA (el pivote, o el ultimo quiebre de la cuerda del filo), o
## Vector3.INF si no cuelga de la cuerda. Lo lee la animacion: el maniqui se alinea con esa recta.
func hang_rope_pivot() -> Vector3:
	if _mode == Mode.HANG and is_instance_valid(_hang_pivot):
		return _hang_pivot.global_position
	if (_mode == Mode.LEDGE_ROPE or _mode == Mode.LEDGE_JUMP) and _ledge != null:
		return _rope_pivot()
	if _mode == Mode.NONE and _player.wall_slide.is_ledge_swinging:
		return _player.wall_slide.ledge_swing_anchor
	# Llevado por una Helping Hand hold: cuelga de la bola que sostiene la mano.
	if _mode == Mode.NONE and _player.holder != null:
		return _player.holder.ball_position()
	return Vector3.INF

## Largo actual de la cuerda colgado, o 0 fuera de esos dos estados. Su variacion es el trepar.
func arm_rope_length() -> float:
	match _mode:
		Mode.HANG:
			return _rope_length()
		Mode.LEDGE_ROPE, Mode.LEDGE_JUMP:
			return _ledge_rope_length
	return 0.0

func _capture_ledge() -> bool:
	var target := _ledge.hang_position(_player.arm.tuning)
	# No cambiar de estado si un obstaculo impide alcanzar la pose.
	if _player.test_move(_player.global_transform, target - _player.global_position):
		return false
	_move_ledge_body(target - _player.global_position)
	_ledge_velocity = Vector3.ZERO
	_ledge_rope_length = _player.arm.tuning.ledge_hang_drop
	_clear_rope_wraps()
	_mode = Mode.LEDGE_HOLD
	_shimmy_velocity = Vector3.ZERO
	_face_block_ledge()
	return true

## Agarrado a un bloque de traversal el cuerpo lo ENCARA: es de lo que te colgas para pegarle, y el
## golpe sale hacia donde miras. Los filos del mundo no lo piden — ahi no hay nada que golpear.
func _face_block_ledge() -> void:
	if _ledge is BlockLedgeProbe:
		_player.locomotion.set_facing(_ledge.inward())

## Agarrado al filo el STICK NO SUBE NI BAJA: lo unico que hace es recorrer el borde. Subir y bajar
## son botones —saltar monta la plataforma (ver `try_jump_from_grab`), dash vuelve a la cuerda— y esa
## division es a proposito: el stick ya esta ocupado por el shimmy, y mientras te movias a lo largo
## del filo cualquier componente hacia la pared te montaba o te descolgaba sin pedirlo.
##
## Por eso este estado tampoco espera al neutral para nada: no hay gesto de stick que pueda montar
## solo, asi que agarrarse ya es estar agarrado.
func _tick_ledge_hold(delta: float) -> void:
	var tuning: ArmTuning = _player.arm.tuning
	var aim := _player.locomotion.camera_relative(_player.locomotion.read_move_input())
	if Input.is_action_pressed("dodge"):
		_mode = Mode.LEDGE_ROPE
		_tick_ledge(delta)
		return
	_shimmy_velocity = Vector3.ZERO
	var step := aim.dot(_ledge.tangent) * tuning.ledge_traverse_speed * delta
	var moved := _ledge.step_along(_player.get_world_3d().direct_space_state, step, tuning, [_player.get_rid()])
	if moved == null:
		return
	var target := moved.hang_position(tuning)
	if not _player.test_move(_player.global_transform, target - _player.global_position):
		if delta > 0.0:
			_shimmy_velocity = (target - _player.global_position) / delta
		_move_ledge_body(target - _player.global_position)
		_ledge = moved
		_point = moved.collider
		_face_block_ledge()

func _ledge_pivot() -> Vector3:
	return _leash_pivot(_ledge)

## De donde cuelga la cuerda de un filo: el ancla corrida hacia afuera de la pared.
func _leash_pivot(ledge: LedgeProbe) -> Vector3:
	return ledge.anchor + ledge.outward * _player.arm.tuning.ledge_hang_wall_clearance

## Cuanto se despega un quiebre de la cara que lo produjo. Sin esto el rayo del frame siguiente
## vuelve a golpear la misma pared en el mismo punto y la cuerda se quiebra infinitas veces.
const ROPE_WRAP_SKIN := 0.06
## Techo de quiebres. La cuerda es corta y el mundo es convexo casi siempre: mas que esto es
## geometria rara y no vale el costo en rayos.
const ROPE_MAX_WRAPS := 20

## Pasos de la busqueda de la esquina entre el frame anterior y el actual: cada uno parte el tramo a la
## mitad, asi que 6 dejan el quiebre a 1/64 de lo que se movio el cuerpo en un frame.
const ROPE_CORNER_STEPS := 6
## Si desde el quiebre recien puesto la cuerda vuelve a pegar en el mundo a menos de esto, es la OTRA
## cara de la misma esquina: el quiebre se despega tambien de ella en vez de sumar otro encima.
const ROPE_CORNER_REACH := 0.3
## Un quiebre nuevo pegado al pivote es la misma esquina vista otra vez, no una nueva.
const ROPE_WRAP_MIN_SPAN := 0.1

## La cuerda NO atraviesa el mundo: donde toca geometria se QUIEBRA, y a partir de ese quiebre el
## giro pasa a colgar de ahi. Vale tensa (colgado del filo) y floja (la correa): es la misma cuerda.
## Es lo que hace que columpiarse contra un bloque te acorte el arco y te tire hacia otro lado, y que
## al tirarte de una plataforma con la correa la cuerda se apoye en su borde y cuelgues de ahi.
##
## Enrolla y desenrolla en el mismo tick, y en ese orden importa: primero se suelta un quiebre que
## ya no hace falta, despues se agrega el que haga falta ahora. Al reves, un quiebre recien puesto
## se soltaria en el mismo frame.
##
## Devuelve false si la cuerda necesita un quiebre mas y ya tiene ROPE_MAX_WRAPS: el llamador la suelta.
func _wrap_rope() -> bool:
	var anchor := _rope_ray_origin()
	if not anchor.is_finite():
		return true
	var space := _player.get_world_3d().direct_space_state
	# Del TORSO, no de los pies: parado, el rayo a los pies termina en el piso y la cuerda se quebraba
	# contra el suelo que pisas.
	var body := _tether_anchor_on_player()
	# DESENROLLAR: la esquina deja de sostener cuando la cuerda se ENDEREZA en ella (pasaste del otro
	# lado: la superaste trepando, saltando o volviendo). Solo con linea de vision se soltaba apenas el
	# doblez era menor que el despegue del quiebre, y se volvia a quebrar al frame siguiente.
	while _rope_wraps.size() > 0:
		var last := _rope_wraps.size() - 1
		var previous := _rope_wraps[last - 1] if last > 0 else anchor
		var wrap_point := _rope_wraps[last]
		var bend := _rope_wrap_bends[last]
		var current := (wrap_point - previous).cross(body - wrap_point)
		# Con algo TAPANDO la recta del quiebre anterior al cuerpo el quiebre no se suelta nunca. El
		# plano del doblez gira cuando rodeas la esquina, y pasado un cuarto de vuelta el signo decia
		# "se enderezo" con el obstaculo todavia en medio: la cuerda salia recta del filo a vos
		# atravesandolo, y al frame siguiente se volvia a quebrar en otro lado (se veian dos cuerdas).
		if not _rope_hit(space, previous, body).is_empty():
			if current.dot(bend) > 0.0:
				_rope_wrap_bends[last] = current  # el doblez sigue al cuerpo mientras gira
			break
		# Libre y todavia doblado para el mismo lado: el quiebre sigue hasta que la cuerda se enderece.
		if bend.length_squared() > 0.000001 and current.dot(bend) > 0.0:
			break
		_probe_wrap("-", _rope_wraps[last])
		_rope_wraps.remove_at(last)
		_rope_wrap_bends.remove_at(last)
	_tighten_rope(space, anchor, body)
	# ENROLLAR: donde la cuerda entra al mundo es el quiebre nuevo, buscado en la esquina real.
	var last_body := _wrap_last_body
	_wrap_last_body = body
	for _attempt in ROPE_MAX_WRAPS + 1:
		var count := _rope_wraps.size()
		var pivot := _rope_wraps[count - 1] if count > 0 else anchor
		var corner := _rope_corner(space, pivot, last_body, body)
		if not corner.is_finite():
			return true
		if count > 0 and corner.distance_to(pivot) < ROPE_WRAP_MIN_SPAN:
			return true
		# DESLIZAR: si el tramo anterior al ultimo quiebre ve libre la esquina nueva, el contacto solo
		# se corrio por la MISMA arista (una arista inclinada o una roca redonda): el quiebre se mueve
		# ahi en vez de sumar otro. Sin esto la cuerda apilaba quiebres en zigzag sobre una sola arista,
		# llegaba al tope en un balanceo y desde ahi atravesaba el mundo.
		if count > 0:
			var before := _rope_wraps[count - 2] if count > 1 else anchor
			if _rope_hit(space, before, corner).is_empty():
				_probe_wrap("~", corner)
				_rope_wraps[count - 1] = corner
				_rope_wrap_bends[count - 1] = (corner - before).cross(body - corner)
				continue
		if count >= ROPE_MAX_WRAPS:
			# TOPE: la cuerda necesita otro quiebre y no le quedan. No se extiende mas: se suelta.
			if DEBUG_ROPE_PROBE:
				print("[ROPE f%d] TOPE de %d quiebres: se suelta" % [Engine.get_physics_frames(), ROPE_MAX_WRAPS])
			return false
		_probe_wrap("+", corner)
		_rope_wraps.append(corner)
		_rope_wrap_bends.append((corner - pivot).cross(body - corner))
	return true

## TENSAR: un quiebre del MEDIO sobra si su vecino de atras ve libre a su vecino de adelante. La cuerda
## tirante busca el camino mas corto: sobre una roca convexa se resbala hacia arriba en vez de quedar
## enrollada. Sin esto solo se soltaba el ULTIMO quiebre, y rodear la roca de la que colgas la
## enrollaba en espiral una vuelta entera: el ultimo tramo pasaba debajo del ancla y se veian dos
## cuerdas. El ultimo quiebre no se toca aca: lo suelta el doblez (ver _wrap_rope), que no parpadea.
func _tighten_rope(space: PhysicsDirectSpaceState3D, anchor: Vector3, body: Vector3) -> void:
	var index := 0
	while index < _rope_wraps.size() - 1:
		var before := _rope_wraps[index - 1] if index > 0 else anchor
		var after := _rope_wraps[index + 1]
		if not _rope_hit(space, before, after).is_empty() or not _rope_hit(space, after, before).is_empty():
			index += 1
			continue
		_probe_wrap("x", _rope_wraps[index])
		_rope_wraps.remove_at(index)
		_rope_wrap_bends.remove_at(index)
		# El que quedo en su lugar ahora dobla respecto de otro vecino: su doblez se recalcula.
		_rope_wrap_bends[index] = (after - before).cross(body - after)
		index = maxi(index - 1, 0)

## La esquina donde la recta `pivot`→`body` entra al mundo, ya despegada de sus caras. INF = libre.
## Si el frame anterior (`last_body`) se veia libre, la esquina esta entre las dos posiciones: se
## parte el tramo a la mitad hasta dar con el borde. Sin eso el rayo pega donde la recta de ESTE
## frame entra al bloque, que puede ser el medio de una cara, y el cuerpo pegaba un tiron hacia ahi.
##
## El rayo se tira DESDE EL CUERPO hacia el pivote (ver `_rope_blocked_from`): lo que se busca es la
## arista de la que la cuerda SALE hacia vos, no donde entra al bloque mirando desde el pivote.
func _rope_corner(space: PhysicsDirectSpaceState3D, pivot: Vector3, last_body: Vector3,
		body: Vector3) -> Vector3:
	var hit := _rope_blocked_from(space, body, pivot)
	if hit.is_empty():
		return Vector3.INF
	var normal: Vector3 = hit.normal
	var point: Vector3 = hit.position
	if last_body.is_finite() and _rope_blocked_from(space, last_body, pivot).is_empty():
		var clear := last_body
		var blocked := body
		for _step in ROPE_CORNER_STEPS:
			var middle := clear.lerp(blocked, 0.5)
			var probe := _rope_blocked_from(space, middle, pivot)
			if probe.is_empty():
				clear = middle
			else:
				blocked = middle
				hit = probe
		normal = hit.normal
		# La esquina queda entre la ultima recta LIBRE y donde pego la tapada: el quiebre va sobre la
		# libre, justo frente al golpe. Despegarlo solo por la normal de la cara lo dejaba del lado
		# equivocado del borde (debajo de el, contra la cara) y la cuerda se seguia quebrando ahi.
		var on_clear := Geometry3D.get_closest_point_to_segment(hit.position as Vector3, pivot, clear)
		var away := on_clear - (hit.position as Vector3)
		if away.length_squared() > 0.000001:
			normal = (normal + away.normalized()).normalized()
		point = on_clear
	# El quiebre cuelga del filo de la cara, no de la cara: separarlo lo deja justo afuera y deja de
	# re-golpear lo mismo.
	point += normal * ROPE_WRAP_SKIN
	var other := _rope_hit(space, point, body)
	if not other.is_empty() and (other.position as Vector3).distance_to(point) < ROPE_CORNER_REACH:
		point += (other.normal as Vector3) * ROPE_WRAP_SKIN
	return point

## El primer golpe de la recta cuerpo -> pivote, MIRANDO DESDE EL CUERPO. Colgado de un quiebre la
## cuerda baja pegada a la cara del bloque: el rayo desde el pivote entraba a esa cara a centimetros
## del quiebre, se descartaba como la misma esquina y el segundo quiebre no nacia nunca. Desde el
## cuerpo el primer golpe es la arista de la que la cuerda sale hacia vos, que es donde va el quiebre.
## Si el cuerpo arranca dentro de algo (el rayo no ve caras desde adentro) cae al rayo desde el pivote.
func _rope_blocked_from(space: PhysicsDirectSpaceState3D, body: Vector3, pivot: Vector3) -> Dictionary:
	var hit := _rope_hit(space, body, pivot)
	if hit.is_empty():
		hit = _rope_hit(space, pivot, body)
	return hit

## El rayo de la cuerda contra el mundo solido. Vacio = libre.
func _rope_hit(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	if from.distance_squared_to(to) < 0.0004:
		return {}
	var exclude: Array[RID] = [_player.get_rid()]
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, World.LAYER_WORLD, exclude))

## PROBE TEMPORAL de la "cuerda doble" (pedido de Tutupa, 2026-11-10): deja en el log cada cambio de
## lo que dibuja la cuerda y cada quiebre que nace o se suelta. Se borra al cerrar el bug.
const DEBUG_ROPE_PROBE := true
var _probe_last := ""

func _probe_rope(tag: String, far: PackedVector3Array) -> void:
	if not DEBUG_ROPE_PROBE or _player == null:
		return
	var key := "%s mode=%s leash=%s wraps=%d pts=%d swing=%s retract=%s" % [tag, Mode.keys()[_mode],
			is_leashed(), _rope_wraps.size(), far.size(), _player.wall_slide.is_ledge_swinging,
			_forearm != null and _forearm.is_retracting()]
	if key == _probe_last:
		return
	_probe_last = key
	var points := PackedStringArray()
	for point in far:
		points.append(_probe_vec(point))
	print("[ROPE f%d] %s far=[%s] body=%s" % [Engine.get_physics_frames(), key, ", ".join(points),
			_probe_vec(_player.global_position)])

func _probe_wrap(sign_tag: String, point: Vector3) -> void:
	if not DEBUG_ROPE_PROBE or _player == null:
		return
	print("[ROPE f%d] %squiebre %s (quedan %d) body=%s" % [Engine.get_physics_frames(), sign_tag,
			_probe_vec(point), _rope_wraps.size(), _probe_vec(_player.global_position)])

## Alarma de "cuerda doble": dos tramos NO vecinos de lo que se dibuja pasan a menos de
## PROBE_DOUBLE_GAP uno del otro (la cinta se ve dos veces en el mismo lugar). Avisa al empezar y al
## terminar, no cada frame.
const PROBE_DOUBLE_GAP := 0.3
var _probe_double_on := false

func _probe_double(path: PackedVector3Array) -> void:
	if not DEBUG_ROPE_PROBE or _player == null:
		return
	var worst := INF
	var worst_at := Vector2i(-1, -1)
	# Distancia A LO LARGO de la cuerda: dos tramos pegados en el espacio pero tambien en el recorrido
	# (la panza de la correa, un quiebre cerrado) no son una cuerda doble.
	var along := PackedFloat32Array([0.0])
	for i in range(path.size() - 1):
		along.append(along[i] + path[i].distance_to(path[i + 1]))
	for i in range(path.size() - 1):
		for j in range(i + 2, path.size() - 1):
			if along[j] - along[i + 1] < 1.0:
				continue
			var pair := Geometry3D.get_closest_points_between_segments(path[i], path[i + 1], path[j], path[j + 1])
			var gap := pair[0].distance_to(pair[1])
			if gap < worst:
				worst = gap
				worst_at = Vector2i(i, j)
	var doubled := worst < PROBE_DOUBLE_GAP
	if doubled == _probe_double_on:
		return
	_probe_double_on = doubled
	if not doubled:
		print("[ROPE f%d] DOBLE termino" % Engine.get_physics_frames())
		return
	var points := PackedStringArray()
	for point in path:
		points.append(_probe_vec(point))
	print("[ROPE f%d] DOBLE: tramos %d y %d a %.2f m | mode=%s leash=%s wraps=%d path=[%s]" % [
			Engine.get_physics_frames(), worst_at.x, worst_at.y, worst, Mode.keys()[_mode], is_leashed(),
			_rope_wraps.size(), ", ".join(points)])

static func _probe_vec(v: Vector3) -> String:
	return "(%.2f, %.2f, %.2f)" % [v.x, v.y, v.z]

func _clear_rope_wraps() -> void:
	if DEBUG_ROPE_PROBE and _rope_wraps.size() > 0 and _player != null:
		print("[ROPE f%d] quiebres borrados (%d)" % [Engine.get_physics_frames(), _rope_wraps.size()])
	_rope_wraps = PackedVector3Array()
	_rope_wrap_bends = PackedVector3Array()
	_wrap_last_body = Vector3.INF

## Por debajo de esta rapidez horizontal el balanceo no gira al jugador. Existe por los EXTREMOS del
## arco, donde la velocidad pasa por cero y su direccion no dice nada: sin el piso, el cuerpo hace
## trompos alrededor del punto muerto en vez de encarar el lado al que vuelve.
const SWING_FACE_MIN_SPEED := 0.5

## Colgado de la cuerda el cuerpo ENCARA hacia donde se balancea, no hacia la pared. Es lo que deja
## que el columpio entregue un wall slide decente: al llegar al muro ya venis mirando hacia donde
## viajas, que es el rumbo con el que el slide engancha.
##
## Se aplica desde aca y no por `Player._apply_state_facing` porque durante el agarre la locomocion
## esta suspendida: el agarre es la autoridad del cuerpo, y el encare es parte de eso.
func _face_swing() -> void:
	var flat := Vector3(_ledge_velocity.x, 0.0, _ledge_velocity.z)
	if flat.length() < SWING_FACE_MIN_SPEED:
		return  # punto muerto del arco: se conserva el encare que traias
	_player.locomotion.set_facing(flat)

## De donde nace la cuerda que hoy esta tendida: el filo del que colgas, o el de la correa. INF = no hay.
func _rope_anchor() -> Vector3:
	if _ledge != null:
		return _ledge_pivot()
	if _leash_ledge != null:
		return _leash_pivot(_leash_ledge)
	return Vector3.INF

## De donde salen los rayos del enrollado: el FILO MISMO, apenas por encima y afuera de su arista.
## No sale del pivote del cuelgue (`_rope_anchor`): ese va corrido `ledge_hang_wall_clearance` hacia
## afuera A LA ALTURA del filo, y apenas el cuerpo bajaba de esa altura el rayo pegaba en la pared del
## propio filo. La cuerda gastaba sus quiebres bajando por esa pared y nunca llegaba al borde por el
## que te tiraste: lo atravesaba. La cuerda real sale de la arista y se apoya sobre la plataforma.
func _rope_ray_origin() -> Vector3:
	var ledge := _ledge if _ledge != null else _leash_ledge
	if ledge == null:
		return Vector3.INF
	return ledge.anchor + (ledge.outward + Vector3.UP) * ROPE_WRAP_SKIN

## El pivote que manda AHORA: el ultimo quiebre, o el ancla si la cuerda va derecha.
func _rope_pivot() -> Vector3:
	if _rope_wraps.size() > 0:
		return _rope_wraps[_rope_wraps.size() - 1]
	return _rope_anchor()

## Cuerda que se comieron los quiebres, del ancla al ultimo.
func _rope_spent() -> float:
	var spent := 0.0
	var previous := _rope_anchor()
	for wrap_point: Vector3 in _rope_wraps:
		spent += previous.distance_to(wrap_point)
		previous = wrap_point
	return spent

## Cuerda que queda LIBRE desde el pivote actual: `total` menos lo que se comieron los quiebres.
## Por eso enrollarse contra un bloque acorta el arco en vez de solo torcerlo.
func _rope_free_length(total: float) -> float:
	return maxf(0.1, total - _rope_spent())

## El recorrido de la cuerda para DIBUJARLA: nace en el filo mismo (no en el pivote corrido hacia
## afuera, que es una cuenta del giro y no un punto que el jugador vea), pasa por cada quiebre y
## termina donde el llamador enganche el cuerpo.
func _rope_draw_path() -> PackedVector3Array:
	var ledge := _ledge if _ledge != null else _leash_ledge
	var path := PackedVector3Array([ledge.anchor])
	path.append_array(_rope_wraps)
	return path

## Consulta de capsula corta: una normal recordada del wall run NO prueba contacto actual.
func _ledge_contact_normal() -> Vector3:
	if _ledge == null:
		return Vector3.ZERO
	for direction: Vector3 in [_ledge.inward(), _ledge.tangent, -_ledge.tangent, _ledge.outward]:
		var collision := KinematicCollision3D.new()
		if not _player.test_move(_player.global_transform,
				direction * _player.arm.tuning.ledge_wall_contact_distance, collision):
			continue
		var layer := PhysicsServer3D.body_get_collision_layer(collision.get_collider_rid())
		var normal := collision.get_normal()
		if layer & World.LAYER_WORLD != 0 and absf(normal.y) <= 0.2:
			return Vector3(normal.x, 0.0, normal.z).normalized()
	return Vector3.ZERO

func _move_ledge_body(motion: Vector3) -> void:
	for slide in range(3):
		if motion.length_squared() < 0.000001:
			break
		var collision := _player.move_and_collide(motion)
		if collision == null:
			break
		var normal := collision.get_normal()
		if normal.dot(Vector3.UP) >= FLOOR_NORMAL_MIN_UP:
			_ledge_floor_hit = true
		_ledge_velocity = _ledge_velocity.slide(normal)
		motion = collision.get_remainder().slide(normal)

## EMPUJON del tap (ver PlayerArm._tap_push). No es un viaje y no es un riel: el brazo te tira UNA
## vez y desde ahi volas por tu cuenta con la gravedad y el control de siempre. Por eso no toma
## autoridad y el aterrizaje no esta garantizado — quedarse corto o pasarse son resultados validos.
##
## Sale a `angle_deg` hacia arriba y la fuerza crece con la DISTANCIA: se despeja del tiro parabolico
## que caeria justo en `target`, con la gravedad real del player, y `overshoot_percent` le suma margen.
## SE SUMA a lo que ya traias, no lo pisa: por eso no usa `Player.bump`, que pisa el momentum a
## proposito (ese contrato es de los bloques). False si el punto esta justo debajo de los pies.
## La excepcion es la vertical: `vertical_ignore_percent` descarta esa parte de la que traias antes de
## sumar el jalon, para que una caida rapida no se lo coma.
func push_toward(target: Vector3, angle_deg: float, overshoot_percent: float,
		max_speed: float, vertical_ignore_percent := 0.0) -> bool:
	var offset := target - _player.global_position
	var horizontal := Vector3(offset.x, 0.0, offset.z)
	var distance := horizontal.length()
	if distance < 0.0001:
		return false  # justo debajo de los pies: no hay hacia donde empujar
	var angle := deg_to_rad(clampf(angle_deg, 1.0, 89.0))
	# Cuanto CAE el tiro respecto de la recta que sale con este angulo. Con el borde por debajo
	# siempre es positivo, pero un borde a tu altura y pegado puede quedar POR ENCIMA de esa recta:
	# ahi el angulo no da para alcanzarlo y la cuenta se iria a infinito o a raiz negativa. El piso
	# lo convierte en "jalon a fondo", que es la respuesta honesta — sale con todo y el techo de
	# rapidez decide cuanto es todo.
	var drop := maxf(distance * tan(angle) - offset.y, 0.01)
	var speed := sqrt(absf(_player.tuning.gravity) * distance * distance
			/ (2.0 * pow(cos(angle), 2.0) * drop))
	speed *= maxf(0.0, overshoot_percent) * 0.01
	# El tope recorta el JALON, no el resultado: lo que traias encima se suma despues y lo vuelve a
	# pasar. Es a proposito — el techo es de la fuerza del brazo, no de que tan rapido podes ir.
	speed = minf(speed, maxf(0.0, max_speed))
	_player.add_momentum(horizontal / distance * (speed * cos(angle)))
	_player.vertical_velocity *= 1.0 - clampf(vertical_ignore_percent, 0.0, 100.0) * 0.01
	_player.vertical_velocity += speed * sin(angle)
	# Sin esto el piso se come el tirón vertical cuando el jalón sale estando parado en un borde.
	_player.air_state = Player.AirState.AIRBORNE
	return true

## Saltar agarrado al filo. Sin stick, o con el stick hacia el filo, se sube (la trepada decide si
## entra o si es el intento). Hacia un costado o hacia atras, suelta el filo y rebota contra la
## pared HACIA DONDE APUNTA EL STICK, sin cuerda. Sin pared contra la que apoyarse no hay rebote: el
## salto se consume y seguis agarrado.
func _jump_from_ledge_hold() -> void:
	var tuning: ArmTuning = _player.arm.tuning
	var input := _player.locomotion.read_move_input()
	var aim := _player.locomotion.camera_relative(input)
	# Del bloque de traversal no se sube (arriba no hay piso) ni hace falta pared real: el bloque ES el
	# apoyo. Saltar te suelta con el rebote del wall jump hacia donde apunta el stick; sin stick, hacia
	# afuera del bloque.
	if _ledge is BlockLedgeProbe:
		var outward := _ledge.outward
		release()
		_player.wall_slide.launch_from_support(outward, aim, tuning.ledge_wall_jump_power_percent)
		return
	if not _player.locomotion.has_move_input(input) or _ledge.wants_climb(aim, tuning):
		_start_ledge_climb()
		return
	var normal := _ledge_contact_normal()
	if normal == Vector3.ZERO:
		return
	release()
	_player.wall_slide.launch_from_support(normal, aim, tuning.ledge_wall_jump_power_percent)

## Segundo tap de un doble tap sobre un filo que no se puede trepar: el primero ya hizo el intento
## (y sigue en curso o acaba de volver al cuelgue), este llega dentro de la ventana.
func _wants_ledge_blocked_boost() -> bool:
	if not (is_holding_ledge() or (_mode == Mode.LEDGE_CLIMB and _ledge_climb_blocked)):
		return false
	var tuning: ArmTuning = _player.arm.tuning
	return tuning.ledge_blocked_boost_height > 0.0 \
			and World.real_now() - _ledge_blocked_tap_at <= tuning.ledge_blocked_boost_window

## Suelta el filo y sale RECTO hacia arriba: sin rumbo horizontal, ni el del stick ni el que traias.
## La rapidez se despeja de la altura pedida con la gravedad real del player, igual que el jalon al
## del tap (`push_toward`).
func _boost_up_from_ledge() -> void:
	var tuning: ArmTuning = _player.arm.tuning
	_ledge_blocked_tap_at = -INF
	_ledge_climb_blocked = false
	release()
	_player.set_momentum(Vector3.ZERO)
	_player.vertical_velocity = sqrt(2.0 * absf(_player.tuning.gravity) * tuning.ledge_blocked_boost_height)
	_player.air_state = Player.AirState.AIRBORNE

## Trepada corta al final del recorrido. Sigue bajo la misma autoridad total para que gravedad,
## locomocion y wall slide no peleen el desplazamiento; la cuerda se retrae hasta soltar arriba.
func _start_ledge_climb() -> void:
	_mode = Mode.LEDGE_CLIMB
	_ledge_velocity = Vector3.ZERO
	_exit = Exit.AUTO
	_ledge_climb_from = _player.global_position
	_ledge_climb_to = _ledge.climb_position(_player.arm.tuning)
	_ledge_climb_elapsed = 0.0
	_ledge_climb_blocked = not _can_climb()
	if _ledge_climb_blocked:
		_ledge_blocked_tap_at = World.real_now()
	_ledge_climb_duration = maxf(0.01, _player.arm.tuning.ledge_climb_blocked_duration
			if _ledge_climb_blocked else _player.arm.tuning.ledge_climb_duration)

## Prueba la trepada con la capsula real antes de arrancarla, por los MISMOS dos tramos que recorre
## `_tick_ledge_climb`: sacar los pies por encima del filo y entrar en la plataforma. El segundo
## barrido termina con el cuerpo parado en el destino, asi que tambien dice si ahi se cabe de pie.
## Ademas tiene que haber piso donde pararse: sin eso un muro fino es un filo y la subida te tira
## del otro lado.
func _can_climb() -> bool:
	var from := _player.global_transform
	var above := Vector3(from.origin.x, _ledge_climb_to.y, from.origin.z)
	if _player.test_move(from, above - from.origin):
		return false  # techo: no hay lugar para asomar por encima del filo
	if _player.test_move(Transform3D(from.basis, above), _ledge_climb_to - above):
		return false  # algo en el camino o en el lugar donde quedarias parado
	var floor_hit := _player.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(_ledge_climb_to + Vector3.UP * 0.1,
			_ledge_climb_to + Vector3.DOWN * (_player.arm.tuning.ledge_climb_up + 0.2),
			World.LAYER_WORLD, [_player.get_rid()]))
	return not floor_hit.is_empty()

## El intento que no entra: sube `ledge_climb_blocked_rise` y vuelve, en una campana. Choca como
## cualquier movimiento del agarre, asi que con el techo pegado apenas se mueve. Termina en el
## cuelgue exacto de donde salio, con el shimmy disponible otra vez.
func _tick_ledge_climb_blocked() -> void:
	var weight := clampf(_ledge_climb_elapsed / _ledge_climb_duration, 0.0, 1.0)
	var rise: float = _player.arm.tuning.ledge_climb_blocked_rise
	var target: Vector3 = _ledge_climb_from + Vector3.UP * (rise * sin(weight * PI))
	_move_ledge_body(target - _player.global_position)
	if weight >= 1.0:
		_move_ledge_body(_ledge_climb_from - _player.global_position)
		_ledge_climb_blocked = false
		_mode = Mode.LEDGE_HOLD
		_shimmy_velocity = Vector3.ZERO
		_exit = Exit.JUMP
		_ledge_velocity = Vector3.ZERO

func _tick_ledge_climb(delta: float) -> void:
	if _ledge == null:
		release()
		return
	_ledge_climb_elapsed += delta
	if _ledge_climb_blocked:
		_tick_ledge_climb_blocked()
		return
	var weight := clampf(_ledge_climb_elapsed / _ledge_climb_duration, 0.0, 1.0)
	# Primero sacar los pies por encima del filo; despues entrar en la plataforma.
	var above := Vector3(_ledge_climb_from.x, _ledge_climb_to.y, _ledge_climb_from.z)
	var target := _ledge_climb_from.lerp(above, minf(weight * 2.0, 1.0))
	if weight > 0.5:
		target = above.lerp(_ledge_climb_to, (weight - 0.5) * 2.0)
	var before := _player.global_position
	_move_ledge_body(target - before)
	if _player.global_position.distance_to(target) > 0.05:
		# Techo u obstaculo: volver al cuelgue, sin teleportar ni completar dentro del muro.
		_mode = Mode.LEDGE_HOLD
		_shimmy_velocity = Vector3.ZERO
		_exit = Exit.JUMP
		_ledge_velocity = Vector3.ZERO
		return
	if weight >= 1.0:
		release()

## Avanza el giro y, si el presupuesto de angulo se agota (la curva blanca), suelta sola por la
## tangente. El spin negro nunca lo agota: gira hasta que el jugador salta.
func _tick_orbit(delta: float) -> void:
	# Viaje hasta la entrada del recorrido (solo cuando el objeto la fija, ver orbit): recien
	# cuando el jugador llego ahi arranca el giro, asi la trayectoria es siempre la misma.
	if _snap_duration > 0.0 and _snap_elapsed < _snap_duration:
		_snap_elapsed += delta
		_player.global_position = _snap_from.lerp(_orbit_position(),
				minf(1.0, _snap_elapsed / _snap_duration))
		return
	var step := _angular_speed * delta
	if _spin_bottom_speed > 0.0:
		# Pendulo: velocidad a mitad de paso (punto medio), para que el ritmo no dependa del framerate
		# en la bajada rapida. El sentido no cambia nunca.
		var direction := -1.0 if _angular_speed < 0.0 else 1.0
		# El sobrante de la llegada se va gastando (vida media); en 0 de vida media no dura nada.
		if _spin_extra_energy > 0.0:
			_spin_extra_energy = 0.0 if _spin_energy_half_life <= 0.0 \
					else _spin_extra_energy * pow(0.5, delta / _spin_energy_half_life)
			if _spin_extra_energy < 0.0001:
				_spin_extra_energy = 0.0
		step = direction * _spin_speed(_angle + step * 0.5) * delta
		_angle += step
		_angular_speed = direction * _spin_speed(_angle)
	else:
		if _angle_budget < INF:
			if absf(step) >= _angle_budget:
				step = signf(step) * _angle_budget
			_angle_budget -= absf(step)
		_angle += step
	_player.global_position = _orbit_position()
	if _angle_budget <= 0.0:
		_release_along_tangent()

## Velocidad del giro del tubo negro en `angle` (rad/s, sin signo), solo por la ALTURA del cuerpo
## respecto del eje — conservacion de energia de un pendulo: v² = v_cuspide² + (v_abajo² −
## v_cuspide²) · (1 − altura) / 2, con altura entre −1 (abajo del tubo) y 1 (encima).
##
## Bajando acelera, subiendo frena, y en la cuspide queda en `_spin_top_speed`: nunca en cero, asi
## que siempre pasa por arriba. Con el eje inclinado el recorrido de alturas se achica y el contraste
## tambien; con el eje vertical gira parejo a la velocidad del medio.
func _pendulum_speed(angle: float) -> float:
	var height := Vector3.UP.dot(_u * cos(angle) + _v * sin(angle))
	var top_sq := _spin_top_speed * _spin_top_speed
	var bottom_sq := _spin_bottom_speed * _spin_bottom_speed
	return sqrt(top_sq + (bottom_sq - top_sq) * (1.0 - height) * 0.5)

## Velocidad real del tubo negro en `angle`: el pendulo mas lo que queda de la llegada (energias que
## se suman), con tope en la velocidad de abajo: la llegada te ahorra el frenazo, no te hace girar
## mas rapido de lo que el tubo gira nunca.
func _spin_speed(angle: float) -> float:
	var pendulum := _pendulum_speed(angle)
	if _spin_extra_energy <= 0.0:
		return pendulum
	return minf(sqrt(pendulum * pendulum + _spin_extra_energy), maxf(pendulum, _spin_bottom_speed))

## El radio NO cambia durante el recorrido: te agarraste a esta distancia del eje y a esta distancia
## salis. Por eso donde te suelta la pieza depende de donde la enganchaste (ver ArmCurvePrism).
func _orbit_position() -> Vector3:
	return _center + (_u * cos(_angle) + _v * sin(_angle)) * _radius

## Direccion tangente al giro en el angulo actual: es por donde sale despedido el jugador.
func _tangent() -> Vector3:
	var raw := (-_u * sin(_angle) + _v * cos(_angle)) * signf(_angular_speed)
	return raw.normalized() if raw.length_squared() > 0.0001 else Vector3.ZERO

## Suelta y le entrega al cuerpo la velocidad de la tangente (horizontal por el canal de momentum,
## que es el mismo del wall jump y el rebote; vertical por la autoridad del player).
func _release_along_tangent() -> void:
	var tangent := _tangent()
	# Antes de soltar, porque `release()` limpia `_point` (y la altura sale de donde estabas).
	var bar := _point as ArmSpinBar
	var radial := _u * cos(_angle) + _v * sin(_angle)
	release()
	if tangent == Vector3.ZERO or _exit_speed <= 0.0:
		return
	var exit_speed := _exit_speed
	# El tubo corrige la tangente hacia sus salidas utiles antes de que se vuelva velocidad: soltarse
	# medio cuadro tarde deja de ser la diferencia entre salir disparado y salir escupido al piso. Y
	# la altura recorta la fuerza: soltarse en la cuspide, lo mas lento del pendulo, rinde menos que
	# soltarse abajo (ver ArmSpinBar.exit_speed_scale).
	if bar != null:
		tangent = bar.assist_exit(tangent)
		exit_speed *= bar.exit_speed_scale(radial)
	var exit_velocity := tangent * exit_speed
	_player.bump_velocity = Vector3(exit_velocity.x, 0.0, exit_velocity.z)
	_player.vertical_velocity = exit_velocity.y

## Soltaste el boton con un agarre puesto. Del GIRO te larga —por la tangente y con la velocidad que
## declare la pieza, exactamente la misma salida que si se hubiera agotado el angulo (ver
## `_release_along_tangent`)—, asi que cuanto rinde soltarse es cosa del prisma o del tubo y no de
## este codigo.
##
## La cuerda requiere L1; agarrado al filo o montando la plataforma ya no hace falta mantenerlo.
func release_on_input_release() -> bool:
	if is_leashed():
		end_leash()  # la correa se sostiene con el boton
		return true
	if is_holding_ledge() or _mode == Mode.LEDGE_CLIMB:
		return false
	if is_on_ledge():
		var travel := _ledge_velocity
		release()
		_player.set_momentum(Vector3(travel.x, 0.0, travel.z))
		_player.vertical_velocity = travel.y
		return true
	var rail := _point as ArmRailGrab
	if _mode == Mode.HANG and rail != null:
		release_carried(rail)
		return true
	if _mode != Mode.ORBIT:
		return false
	_release_along_tangent()
	return true

## Suelta del riel (ArmRailGrab) llevandose la velocidad que el cuerpo tenia colgado: la del carro
## mas el vaiven. La pide el riel al chocar contra su tope y el propio agarre al soltar L1 o saltar.
## Como sale lo decide el riel (`ArmRailGrab.exit_velocity`); saltando solo se lleva el momentum,
## porque la vertical la pone el salto.
func release_carried(point: Node3D, jumping := false) -> void:
	if _mode != Mode.HANG or _point != point:
		return
	var carried := _hang_body_velocity
	var rail := point as ArmRailGrab
	release()
	var exit := rail.exit_velocity(carried, jumping) if rail != null else carried
	_player.set_momentum(Vector3(exit.x, 0.0, exit.z))
	if not jumping:
		_player.vertical_velocity = exit.y

## Suelta sin darle nada al jugador: la vertical queda en 0 y cae. La usan el vencimiento del
## cuelgue y cualquier cancelacion externa (stun, respawn).
func release() -> void:
	_clear_reach()  # una cuerda en vuelo tampoco sobrevive al stun ni al respawn
	end_leash()  # ni la correa
	if _mode == Mode.NONE:
		return
	var point := _point
	_reset_grab()
	_clear_tether()
	released.emit(point)

## Vacia el estado del agarre sin tocar la cuerda dibujada ni avisar. Lo comparten release() y el
## aflojarse de la cuerda (que sigue atada como correa).
func _reset_grab() -> void:
	_mode = Mode.NONE
	_point = null
	_hang_pivot = null
	_ledge = null
	_clear_rope_wraps()
	_swing_velocity = Vector3.ZERO
	_pivot_velocity = Vector3.ZERO
	_angle_budget = INF

## Salida por dash: solo desde el CUELGUE. Girando (spin o curva) el dash esta prohibido — el tubo
## es dueño del recorrido hasta que termina, asi que devuelve false y el dodge se descarta.
## Al soltarse, los recursos aereos quedan exactamente como estaban antes del agarre.
func release_into_dash() -> bool:
	if _mode != Mode.HANG:
		return false
	release()
	return true

## Consume el salto del agarre. En pared conserva la cuerda; sin contacto usa salto de apoyo.
## HANG y ORBIT conservan sus salidas propias. Ninguna entrada recarga recursos aereos.
func try_jump_from_grab() -> bool:
	if _wants_ledge_blocked_boost():
		_boost_up_from_ledge()
		return true
	if _mode == Mode.LEDGE_CLIMB:
		return true
	if _mode == Mode.NONE or _exit == Exit.AUTO:
		return false
	# Agarrado al filo, el stick elige la salida del salto: sin input o hacia el filo SUBE; hacia un
	# costado o hacia atras es un wall jump LIBRE hacia alla. El salto sujeto sigue siendo de la cuerda.
	if is_holding_ledge():
		_jump_from_ledge_hold()
		return true
	if is_on_ledge():
		var normal := _ledge_contact_normal()
		if normal != Vector3.ZERO:
			# El apoyo da la velocidad, pero el agarre sigue siendo la autoridad del cuerpo.
			_player.wall_slide.launch_from_support(normal, normal,
					_player.arm.tuning.ledge_wall_jump_power_percent)
			_ledge_velocity = _player.bump_velocity + Vector3.UP * _player.vertical_velocity
			_player.set_momentum(Vector3.ZERO)
			_player.vertical_velocity = 0.0
			_mode = Mode.LEDGE_JUMP
		else:
			# Salto normal de piso, mas grande cuanto mas rapido va el pendulo: de 100 % (quieto) a
			# 100 % + `ledge_rope_jump_speed_bonus_percent` a `ledge_rope_jump_full_bonus_speed`.
			var tuning: ArmTuning = _player.arm.tuning
			var travel := _ledge_velocity
			var speed_frac := clampf(travel.length() / maxf(0.01, tuning.ledge_rope_jump_full_bonus_speed), 0.0, 1.0)
			release()
			_player.set_momentum(Vector3(travel.x, 0.0, travel.z))
			_player.jump_from_support(1.0, Vector3.ZERO,
					1.0 + tuning.ledge_rope_jump_speed_bonus_percent * 0.01 * speed_frac)
		return true
	var rail := _point as ArmRailGrab
	if _mode == Mode.HANG and rail != null:
		# Saltar del riel conserva el viaje: el momentum del carro mas el salto de piso completo.
		release_carried(rail, true)
		_player.jump_from_support(1.0)
		return true
	var was_orbit := _mode == Mode.ORBIT
	var outward := _outward
	if was_orbit:
		_release_along_tangent()
	else:
		release()
	if was_orbit or outward == Vector3.ZERO:
		# Girando, o colgado de un tubo (que no tiene pared que rebotar): salto de piso completo.
		_player.jump_from_support(1.0)
	else:
		# El rumbo del rebote lo pone el stick (ya relativo a camara, igual que cualquier salto);
		# sin stick sale hacia afuera del apoyo.
		_player.wall_slide.launch_from_support(outward,
				_player.locomotion.camera_relative(_player.locomotion.read_move_input()))
	return true

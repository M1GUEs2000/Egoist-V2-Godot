class_name CameraRig extends Node3D
## Cámara isométrica con follow + damping + rotación horizontal por stick (ex CameraFollow.cs).
## pitch/distance/damping viven en `tuning` (CameraTuning): arrastrás los valores en el .tres
## (incluso en play) y ves el cambio al instante. La proyección (orto/perspectiva) se decide en
## la Camera3D hija, este script no la pisa.
##
## Rotación: el yaw real es `tuning.center_yaw + _yaw_offset`. El stick (camera_left/right)
## mueve `_yaw_offset` libremente (360°, sin clamp): la cámara puede rodear por completo al
## personaje y se queda donde el jugador la dejó — no hay recentrado automático.
##
## Lock-on: mientras `target.lock_on.is_locked`, el stick deja de rotar la cámara (lo usa
## LockOn.cycle_target vía Player._unhandled_input) y el yaw se congela en el que ya tenía (no
## orbita a la espalda del jugador); la distancia hace zoom in/out según la separación
## jugador-target (`lock_zoom_min_distance`/`lock_zoom_max_distance` entre
## `lock_zoom_near_separation`/`lock_zoom_far_separation`), mientras el punto de mira se corre
## del jugador hacia el target según `tuning.lock_focus_weight` — encuadra a los dos, como en
## Dark Souls.
##
## Wall slide: mientras el jugador está pegado a una pared el stick no rota la cámara; el yaw se
## acomoda solo a la normal del muro corrida `wall_slide_yaw_offset` grados hacia el lado que va
## quedando atrás, para ver a lo largo del carril en vez de la pared de frente (ver `_update_wall_yaw`).
##
## Seguimiento vertical: el punto de mira sigue al target en Y solo dentro de
## `tuning.vertical_follow_limit` metros desde la última altura "asentada" (`_vertical_anchor`,
## que mide siempre la altura del JUGADOR — también con lock activo — y se re-ancla solo mientras
## el target está dentro del tope). Pasado el tope se congela: el
## jugador sale de cuadro en vertical en vez de que la cámara lo persiga sin fin. `CameraVerticalZone`
## puede apilar un tope distinto por área (`push_vertical_limit`/`pop_vertical_limit`).
##
## Foco en agarres: mientras estas en wall slide, la camara hace un RECORRIDO COMPLETO hacia el
## ArmInteractable que tenes por delante en esa misma pared. Arranca detras tuyo, mirando a lo largo
## del carril, y termina PLANTADA SOBRE LOS DOS: perpendicular a la pared y centrada entre vos y el
## agarre. Visto desde arriba es una traslacion a lo largo del muro mientras la camara rota hasta
## quedar de frente — el pitch no se toca en ningun momento.
##
## Tres cosas movidas por una sola proximidad: el punto de mira (que se va al medio entre ambos), el
## yaw (que rota hasta `wall_focus_yaw_offset`, 0 = perpendicular, ver `_update_wall_yaw`) y la
## distancia (la que haga falta para que los dos entren, ver `_focus_fit_distance`). Esa proximidad
## se mide contra la distancia que habia AL ENGANCHAR — no contra un rango fijo del tuning — asi el
## recorrido se hace entero venga el agarre de lejos o de cerca, y se completa con un
## `wall_focus_settle_fraction` de camino todavia por delante, para que el encuadre de llegada dure
## un tramo y no un frame. Ver `_pick_wall_focus`.
##
## Ese recorrido es SOLO de camara: el marco con el que se lee el stick se queda en el angulo del
## carril (ver `control_forward`), asi el rumbo y el encare del jugador siguen siendo los del wall
## slide mientras la camara se va a mostrar el agarre.
##
## Shake: `add_trauma(strength)` acumula trauma (0-1) que decae solo; el temblor se aplica a la
## POSICIÓN LOCAL de la Camera3D hija, nunca al rig — `_move_to` lerpea la posición del rig, así que
## un offset ahí se realimentaría en el damping (desviaría la cámara en vez de sacudirla) y el
## `look_at` giraría con el temblor. Ver `_update_shake`.

const MANUAL_PITCH_LIMIT := 85.0
const CAMERA_FLOOR_CLEARANCE := 0.33
const CAMERA_FLOOR_MIN_NORMAL_Y := 0.707
## Por debajo de esto la pared esta casi de frente en pantalla y el ladeo sostiene su ultimo lado.
const WALL_ROLL_SIDE_MIN := 0.2

@export var target: Node3D
@export var tuning: CameraTuning

@onready var _camera: Camera3D = $Camera3D

enum SprintFovPhase { NONE, RESET, OPEN }

enum WhipPhase { NONE, OUT, RETURN }

var _snapped := false
var _base_fov := 0.0
## Multiplicador visual suavizado. El sprint de gameplay sigue respondiendo inmediatamente.
var _sprint_fov_scale := 1.0
var _sprint_fov_phase := SprintFovPhase.NONE
var _sprint_fov_phase_elapsed := 0.0
var _sprint_fov_phase_from := 1.0
var _sprint_fov_signal_connected := false
## Peso 0..1 del aumento gradual de FOV al alcanzar velocidades de landing roll.
var _roll_speed_fov_weight := 0.0
var _yaw_offset := 0.0
var _pitch_offset := 0.0
## Yaw con el que se LEE EL STICK de movimiento, en grados. Es el mismo `_yaw_offset` salvo mientras
## el encuadre de pared se desvía hacia un agarre: ese desvío es puramente de cámara, así que acá se
## queda el ángulo del carril. Ver `control_forward`.
var _control_yaw_offset := 0.0
## El encuadre de pared corrió el yaw este frame y por eso lleva su propio yaw de control. Fuera de
## ahí el marco de control ES el de la cámara y los dos se vuelven a igualar.
var _wall_yaw_active := false
## Grados que el foco de evento le torció al yaw este frame. Se guarda porque ese giro no vive en
## `_yaw_offset` (se aplica sobre el yaw final) y el marco de control sí lo sigue: el control gira
## con él como siempre, y lo único que queda afuera es el desvío del encuadre de pared.
var _event_yaw_delta := 0.0
## Giro GRADUAL hacia la salida de una pieza (ver snap_behind con `seconds`): grados que le faltan,
## con signo, y a cuantos grados por segundo se gastan. En 0 no hay giro pendiente y el yaw es del
## stick como siempre.
var _behind_remaining := 0.0
var _behind_rate := 0.0
var _traversal_snap_pending := false
var _yaw_step_input_held := false
var _vertical_anchor := 0.0
var _vertical_anchor_set := false
var _vertical_overrides: Array[float] = []
var _manual_height_offset := 0.0
var _manual_height_idle_time := 0.0
## Ladeo de wall slide (ver `_update_wall_roll`): cuanto entro (0..1), hacia que lado (-1/+1, 0 =
## sin pared) y ese lado suavizado, para cruzar de un lado al otro sin salto.
var _wall_roll_blend := 0.0
var _wall_roll_side := 0.0
var _wall_roll_side_smooth := 0.0
## Vaiven de pisadas del wall run (ver `_update_wall_steps`): la ultima fase del clip y cuanto entro.
var _wall_step_phase := 0.0
var _wall_step_blend := 0.0
var _animation_controller: PlayerAnimationController
## Lado del muro hacia el que se corre la cámara en wall slide (-1/+1; 0 = todavía sin rumbo).
var _wall_side := 0.0
## Cuán vertical es el movimiento sobre la pared (0 = lateral, 1 = caída seca → encuadre 2D).
var _wall_vertical_blend := 0.0
## Agarre que la cámara está mostrando durante el wall slide (null = solo el jugador).
var _wall_focus_target: ArmInteractable = null
## Foco del giro en tubo: el ultimo eje mirado y cuanto pesa contra el jugador (0 = el jugador).
var _spin_focus_point := Vector3.ZERO
var _spin_focus_blend := 0.0
## Cuanto pide alejarse el tubo del que estas colgado. Se conserva al soltarte, igual que el punto de
## foco, para que el blend de vuelta se haga contra el mismo valor con el que entro y no pegue un
## salto de tamano a mitad de camino.
var _spin_zoom := 1.0
## Zoom de evento (ver request_zoom): quien lo pidio, a que distancia deja la camara, cuanto sube el
## punto de mira y cuanto pesa (0-1). Los valores se conservan al soltarlo para que la salida vuelva
## desde los mismos.
var _event_zoom_source: Node
var _event_zoom_distance := 0.0
var _event_zoom_focus_height := 0.0
var _event_zoom_blend := 0.0
## Último punto mirado del agarre. Se conserva al perder el target para que el foco se retire desde
## donde estaba en vez de saltar al centro. El bool lo acompaña porque Vector3.ZERO es una posición
## válida (el origen del mundo), no un "todavía nada".
var _wall_focus_point := Vector3.ZERO
var _wall_focus_point_set := false
## Cuan ACTIVO está el foco (0-1). Es solo la transición de entrada/salida; cuánto se corre el
## encuadre lo decide el peso, que se multiplica por esto.
var _wall_focus_blend := 0.0
## Qué tanto del recorrido llevás hecho (0 = recién enganchado, 1 = encima del agarre). Es lo que
## mueve las cuatro piezas del foco.
var _wall_focus_proximity := 0.0
## Corrimiento actual del latigazo, en metros de mundo. Se SUMA a la posición del follow; nunca se
## mezcla con ella. Ver `_tick_whip`.
var _whip_offset := Vector3.ZERO
## En qué mitad del gesto está. La ida y el regreso son fases separadas porque tienen tiempos
## distintos — esa asimetría ES el latigazo.
var _whip_phase := WhipPhase.NONE
var _whip_direction := Vector3.ZERO
var _whip_reach := 0.0
var _whip_elapsed := 0.0
## Posición que dicta el follow, sin el latigazo encima. Existe separada de `global_position` porque
## el latigazo es aditivo: si se sumara al estado que el lerp realimenta, el damping se lo comería y
## en vez de sacudir la cámara la desviaría (el mismo motivo por el que el shake va en la Camera3D).
var _follow_position := Vector3.ZERO
## Lo que queda por comerse del ultimo reposicionamiento absorbido (ver absorb_teleport). Se drena
## en `_move_to` a lo largo de `wall_slide_snap_absorb_time` en vez de aplicarse de una.
var _teleport_absorb := Vector3.ZERO
## Hacia dónde viene yendo la CÁMARA, suavizado. Es la dirección del latigazo: durante el wall slide
## la cámara se traslada a lo largo del muro siguiendo el recorrido, y esa traslación es la que tiene
## inercia cuando frenás. Suavizado y no el paso del último frame, para que un frame raro (el propio
## agarre pega al jugador al punto y salta el encuadre) no le dé vuelta el rumbo.
var _follow_heading := Vector3.ZERO
## Velocidad del jugador en los dos últimos frames. Hace falta porque el agarre pone `velocity` en
## CERO antes de emitir `grabbed`, así que en el handler ya no queda rastro de con cuánto ni hacia
## dónde llegaste; y son dos porque según el orden del árbol el rig puede haber corrido antes o
## después del player en el frame del agarre.
var _player_velocity_last := Vector3.ZERO
var _player_velocity_prev := Vector3.ZERO
var _arm_grab_connected := false
var _respawn_signal_connected := false
## Distancia que había entre el jugador y el agarre en el frame en que se enganchó. Es la referencia
## contra la que se mide el avance: por eso el recorrido se completa siempre, aparezca el objeto
## lejos o cerca, en vez de escalarse contra un rango fijo del tuning.
var _wall_focus_travel_distance := 0.0
## Los dos puntos que el encuadre tiene que contener, con la corrección del tope vertical YA aplicada.
## Los usa `_focus_fit_distance`: medir contra las posiciones reales lo haría pelearse con
## `vertical_follow_limit` — el tope deja salir al jugador de cuadro a propósito, y el fit lo estaría
## metiendo de vuelta alejando la cámara.
var _wall_focus_framed_player := Vector3.ZERO
var _wall_focus_framed_grab := Vector3.ZERO
## Foco de EVENTO: la cámara se va un rato a mirar algo del mundo que acaba de responderte (hoy: la
## plataforma móvil que se prende). Es aparte del foco de pared —ese sale de la geometría y no lo
## pide nadie— porque este lo dispara un sistema puntual y tiene principio y fin.
## Lado hacia el que se abre el encuadre del viaje colgado (+1 / -1). Se elige al arrancar el viaje
## y se conserva hasta soltarse: revisarlo haría saltar la cámara de un lado al otro en cada extremo
## de una plataforma que va y vuelve. 0 = no hay encuadre de viaje puesto.
var _grab_travel_side := 0.0
var _grab_travel_override_timer := 0.0

var _event_focus_node: Node3D = null
## Último punto mirado. Se conserva durante la vuelta para que el foco se retire desde donde estaba
## en vez de saltar; el bool lo acompaña porque Vector3.ZERO es una posición válida.
var _event_focus_point := Vector3.ZERO
var _event_focus_point_set := false
## Segundos del viaje de ida (y de la vuelta, que usa el mismo tiempo).
var _event_focus_travel := 1.0
## Lo que queda de la espera parado sobre el objeto, una vez llegado.
var _event_focus_hold := 0.0
## Cuánto del camino lleva hecho (0 = en el jugador, 1 = encima del objeto).
var _event_focus_blend := 0.0
## Sacudida pendiente (0-1). Lo suman las fuentes con `add_trauma`, decae solo en `_update_shake`.
var _trauma := 0.0
var _shake_time := 0.0
## Cache de los Terrain3D que limitan la altura de la camara (ver `_terrains`).
var _terrain_nodes: Array[Terrain3D] = []
var _terrain_scene: Node = null
var _terrain_scan_time := -INF
var _shake_noise: FastNoiseLite

## Separación en el campo de ruido entre los dos ejes del temblor. Sin esto ambos se muestrean
## sobre la misma curva y la cámara tiembla en diagonal en vez de en todas direcciones.
const SHAKE_NOISE_AXIS_OFFSET := 137.0

## Trauma por debajo del cual la sacudida se corta seca. El decaimiento exponencial nunca llega a
## cero solo: sin este piso la cámara queda temblando sub-milímetro para siempre.
const SHAKE_CUTOFF := 0.002

## Cada cuanto se vuelve a buscar un Terrain3D mientras la escena no tiene ninguno.
const TERRAIN_RESCAN_SECONDS := 1.0

## Rapidez mínima (m/s) sobre la pared para que haya un "hacia dónde vas" con el que elegir agarre.
## Por debajo se sostiene el que ya estaba: recién enganchado no hay rumbo del que deducirlo.
const WALL_FOCUS_MIN_SPEED := 1.0

## Cuánto más largo es el rango para SOSTENER un agarre que para elegirlo. Sin esta histéresis el
## encuadre parpadea cuando la distancia oscila sobre el límite.
const WALL_FOCUS_KEEP_SCALE := 1.35

## Rapidez mínima a lo largo del muro para (re)definir el lado del encuadre de wall slide.
const WALL_SIDE_MIN_SPEED := 0.5

## Con qué rapidez `_follow_heading` sigue al rumbo real de la cámara. Bajo a propósito: el rumbo
## tiene que sobrevivir al frame del agarre, que salta el encuadre y daría una dirección espuria.
const FOLLOW_HEADING_SMOOTHING := 6.0

func _ready() -> void:
	add_to_group("camera_rig")  # CameraVerticalZone y request_shake me encuentran por grupo
	_base_fov = _camera.fov
	_shake_noise = FastNoiseLite.new()
	# Ruido continuo, no random por frame: un valor nuevo cada frame no es un temblor, es epilepsia.
	_shake_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_shake_noise.seed = randi()
	# El default de FastNoiseLite es 0.01, o sea que avanzar 1.0 en el tiempo recorre 1/100 del campo:
	# el ruido salía casi constante y la cámara derivaba en vez de temblar. Con 1.0 quien manda la
	# velocidad del temblor es `shake_frequency`, que es lo tuneable.
	_shake_noise.frequency = 1.0
	# El export de nodo puede llegar null (referencia rota / escena instanciada por código):
	# fallback al grupo "player", que es el cableado nativo de Godot.
	if target == null:
		target = get_tree().get_first_node_in_group("player") as Node3D

func _physics_process(delta: float) -> void:
	delta = World.unscaled_delta(delta)  # sigue al Player, que la camara lenta no frena
	if target == null or tuning == null:
		return
	_apply_orthographic_size()
	var player := target as Player
	if player != null:
		_player_velocity_prev = _player_velocity_last
		_player_velocity_last = player.velocity
		_connect_arm_grab_signal(player)
		_connect_respawn_signal(player)
	_tick_whip(delta)
	_connect_sprint_fov_signal(player)
	_update_sprint_fov(delta, player)
	if tuning.manual_orbit:
		_update_orbit_pitch(delta)
		_manual_height_offset = 0.0
	else:
		_update_manual_height(delta, player)
	var enemy: EnemyBase = null
	if player != null and player.lock_on.is_locked:
		enemy = player.lock_on.current_target
	_wall_yaw_active = false
	_event_yaw_delta = 0.0
	_event_zoom_blend = move_toward(_event_zoom_blend, 1.0 if _event_zoom_source != null else 0.0,
			delta / maxf(0.001, tuning.event_zoom_blend_time))
	if enemy != null:
		_update_locked(delta, enemy)
	else:
		_update_free(delta, player)
	_update_wall_roll(delta, player)
	_update_wall_steps(delta, player)
	_traversal_snap_pending = false
	# Fuera del encuadre de pared el marco de control ES el de la cámara: se vuelven a igualar acá
	# y no en cada camino que escribe el yaw, que son varios (stick, behind, viaje colgado, lock).
	if not _wall_yaw_active:
		_control_yaw_offset = _yaw_offset

## El FOV es feedback visual del nivel de sprint, no una propiedad permanente del CameraTuning ni
## de la escena. Entrada y salida tienen tiempos propios; un bloque nuevo durante una cadena abre
## un pulso RESET -> OPEN para que cada impacto vuelva a leerse aunque el sprint ya estuviera pleno.
func _update_sprint_fov(delta: float, player: Player) -> void:
	var roll_fov_scale := _tick_roll_speed_fov_scale(delta, player)
	var block_boost_active := player != null and player.sprint != null \
			and player.sprint.is_block_boost_active()
	var target_scale := player.sprint_scale(PlayerSprint.CAMERA_FOV) if player != null else 1.0
	var full_bonus := player.tuning.sprint_fov_bonus * 0.01 if player != null else 0.0
	# El impacto abre/cierra rapido, pero luego la energia visual vuelve LINEALMENTE a neutral con el
	# mismo reloj que gobierna el boost y las afterimages. Mantener contacto deja el ratio en 1;
	# encadenar otro bloque lo reinicia sin introducir un segundo timer que pueda desincronizarse.
	if block_boost_active:
		target_scale = lerpf(1.0, 1.0 + full_bonus,
				player.sprint.block_boost_remaining_ratio())
	if _sprint_fov_phase != SprintFovPhase.NONE and not is_equal_approx(target_scale, 1.0):
		_tick_sprint_fov_pulse(delta, target_scale)
		_camera.fov = _base_fov * _sprint_fov_scale * roll_fov_scale * GameManager.punch_pulse_fov_scale()
		return
	_sprint_fov_phase = SprintFovPhase.NONE
	if block_boost_active:
		_sprint_fov_scale = target_scale
		_camera.fov = _base_fov * _sprint_fov_scale * roll_fov_scale * GameManager.punch_pulse_fov_scale()
		return
	var duration := maxf(0.01, tuning.sprint_fov_impact_seconds \
			if not is_equal_approx(target_scale, 1.0) else tuning.sprint_fov_release_seconds)
	var scale_speed := absf(full_bonus) / duration
	_sprint_fov_scale = target_scale if is_zero_approx(scale_speed) else move_toward(
			_sprint_fov_scale, target_scale, scale_speed * delta)
	_camera.fov = _base_fov * _sprint_fov_scale * roll_fov_scale * GameManager.punch_pulse_fov_scale()

## Aumento gradual del FOV (+5 % en 0.2 s por default) cuando el jugador alcanza las velocidades de
## landing roll (`landing_roll_min_speed` horizontal o `landing_roll_min_fall_speed` de caida).
func _tick_roll_speed_fov_scale(delta: float, player: Player) -> float:
	var at_roll_speed := false
	if player != null and player.tuning != null and tuning.roll_speed_fov_bonus_percent > 0.0:
		var vel := player.velocity
		var planar_speed := Vector2(vel.x, vel.z).length()
		var fall_speed := maxf(0.0, -vel.y)
		at_roll_speed = planar_speed >= player.tuning.landing_roll_min_speed \
				or fall_speed >= player.tuning.landing_roll_min_fall_speed
	var target := 1.0 if at_roll_speed else 0.0
	var duration := maxf(0.01, tuning.roll_speed_fov_blend_seconds)
	_roll_speed_fov_weight = move_toward(_roll_speed_fov_weight, target, delta / duration)
	var smooth := _roll_speed_fov_weight * _roll_speed_fov_weight * (3.0 - 2.0 * _roll_speed_fov_weight)
	return 1.0 + tuning.roll_speed_fov_bonus_percent * 0.01 * smooth

func _on_block_boost_activated() -> void:
	_sprint_fov_phase_elapsed = 0.0
	_sprint_fov_phase_from = _sprint_fov_scale
	_sprint_fov_phase = SprintFovPhase.RESET \
			if absf(_sprint_fov_scale - 1.0) > 0.001 else SprintFovPhase.OPEN

## El agarre avisa por señal en vez de que el rig lo pollee: el latigazo es un EVENTO puntual, no un
## estado. Conexión perezosa igual que la del sprint, porque `arm_grab` lo crea el Player en su
## `_ready` y puede no existir todavía cuando el rig arranca.
func _connect_arm_grab_signal(player: Player) -> void:
	if _arm_grab_connected or player.arm_grab == null:
		return
	player.arm_grab.grabbed.connect(_on_arm_grabbed)
	_arm_grab_connected = true

func _connect_respawn_signal(player: Player) -> void:
	if _respawn_signal_connected or player == null:
		return
	player.respawned.connect(_on_player_respawned)
	_respawn_signal_connected = true

func _connect_sprint_fov_signal(player: Player) -> void:
	if _sprint_fov_signal_connected or player == null or player.sprint == null:
		return
	player.sprint.block_boost_activated.connect(_on_block_boost_activated)
	_sprint_fov_signal_connected = true

func _tick_sprint_fov_pulse(delta: float, target_scale: float) -> void:
	_sprint_fov_phase_elapsed += delta
	if _sprint_fov_phase == SprintFovPhase.RESET:
		var reset_duration := maxf(0.01, tuning.sprint_fov_retrigger_reset_seconds)
		var reset_t := clampf(_sprint_fov_phase_elapsed / reset_duration, 0.0, 1.0)
		var smooth_reset := reset_t * reset_t * (3.0 - 2.0 * reset_t)
		_sprint_fov_scale = lerpf(_sprint_fov_phase_from, 1.0, smooth_reset)
		if reset_t >= 1.0:
			_sprint_fov_phase = SprintFovPhase.OPEN
			_sprint_fov_phase_elapsed = 0.0
			_sprint_fov_phase_from = 1.0
		return
	var open_duration := maxf(0.01, tuning.sprint_fov_impact_seconds)
	var open_t := clampf(_sprint_fov_phase_elapsed / open_duration, 0.0, 1.0)
	var snappy_open := 1.0 - pow(1.0 - open_t, 3.0)
	_sprint_fov_scale = lerpf(1.0, target_scale, snappy_open)
	if open_t >= 1.0:
		_sprint_fov_phase = SprintFovPhase.NONE

## En ortogonal, mover la camara no cambia el tamano en pantalla: el zoom lo controla `size`.
## Se actualiza en fisica para que editar el Resource durante play cambie el encuadre al instante.
##
## Girando en un tubo se abre por lo que pida la pieza (`ArmSpinBar.camera_zoom_out`). Es lo unico
## que el giro le hace al encuadre mientras dura: la camara no elige angulo y el stick sigue siendo
## tuyo, la vuelta entra en cuadro porque la camara se aleja. Va montado sobre `_spin_focus_blend`,
## el mismo 0-1 que corre el foco al eje del tubo, asi que el zoom y el foco entran y salen juntos;
## y como ese blend nunca corta —ni al engancharte ni al soltarte— el tamano tampoco pega un salto.
func _apply_orthographic_size() -> void:
	if _camera.projection == Camera3D.PROJECTION_ORTHOGONAL and tuning.orthographic_size > 0.0:
		_camera.size = tuning.orthographic_size * lerpf(1.0, _spin_zoom, _spin_focus_blend)

func _update_orbit_pitch(delta: float) -> void:
	var tilt := Input.get_axis("camera_down", "camera_up")
	if absf(tilt) > tuning.input_deadzone:
		_pitch_offset = clampf(tuning.pitch + _pitch_offset + tilt * tuning.pitch_speed * delta,
				-MANUAL_PITCH_LIMIT, MANUAL_PITCH_LIMIT) - tuning.pitch

func _orbit_pitch() -> float:
	if not tuning.manual_orbit:
		return tuning.pitch
	return clampf(tuning.pitch + _pitch_offset, -MANUAL_PITCH_LIMIT, MANUAL_PITCH_LIMIT)

## Solo se busca piso debajo de los pies y en la vertical de la camara. La oclusion
## resuelve los objetos que se cruzan en la linea de vision.
func _camera_floor_height(camera_position: Vector3, feet_y: float) -> float:
	var probe_top := feet_y + 0.05
	if camera_position.y >= probe_top + CAMERA_FLOOR_CLEARANCE:
		return camera_position.y
	var from := Vector3(camera_position.x, probe_top, camera_position.z)
	var to := camera_position - Vector3.UP * CAMERA_FLOOR_CLEARANCE
	var ray := PhysicsRayQueryParameters3D.create(from, to, World.LAYER_WORLD)
	ray.hit_back_faces = false
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return camera_position.y
	var normal: Vector3 = hit["normal"]
	if normal.y < CAMERA_FLOOR_MIN_NORMAL_Y:
		return camera_position.y
	var ground: Vector3 = hit["position"]
	return maxf(camera_position.y, ground.y + CAMERA_FLOOR_CLEARANCE)

## Altura minima que le impone el Terrain3D a la camara (-INF si no hay terreno debajo). Se lee del
## MAPA DE ALTURAS y no de la fisica: la colision del terreno es dinamica (solo existe alrededor de la
## camara que sigue el addon) y el rayo de `_camera_floor_height` solo busca por debajo de los pies
## del jugador, asi que con el jugador en un valle y la camara detras de una loma nadie la frenaba.
## Se mide el centro y cuatro puntos a `terrain_clearance`, para que una ladera empinada pegada a la
## camara no entre por el near plane.
func _terrain_floor_height(camera_position: Vector3) -> float:
	var result := -INF
	var radius := tuning.terrain_clearance
	var offsets: Array[Vector3] = [Vector3.ZERO, Vector3(radius, 0.0, 0.0), Vector3(-radius, 0.0, 0.0),
			Vector3(0.0, 0.0, radius), Vector3(0.0, 0.0, -radius)]
	for terrain: Terrain3D in _terrains():
		if terrain.data == null:
			continue
		for offset: Vector3 in offsets:
			var height: float = terrain.data.get_height(camera_position + offset)
			if not is_nan(height):  # NAN = hueco o fuera de las regiones del terreno
				result = maxf(result, height + radius)
	return result

## Los Terrain3D de la escena actual. Se cachean: recorrer el arbol cada frame es caro. Se vuelven a
## buscar al cambiar de escena, si alguno se libero, o cada segundo mientras no haya ninguno (un
## nivel que se carga despues del rig).
func _terrains() -> Array[Terrain3D]:
	var scene := get_tree().current_scene
	var stale := scene != _terrain_scene
	# Por indice y sin tipar: asignar una instancia liberada a una variable tipada es error en runtime.
	for i in _terrain_nodes.size():
		if not is_instance_valid(_terrain_nodes[i]):
			stale = true
			break
	if not stale and _terrain_nodes.is_empty():
		stale = World.real_now() - _terrain_scan_time >= TERRAIN_RESCAN_SECONDS
	if stale:
		_terrain_scene = scene
		_terrain_scan_time = World.real_now()
		_terrain_nodes.clear()
		if scene != null:
			for node: Node in scene.find_children("*", "Terrain3D", true, false):
				_terrain_nodes.append(node as Terrain3D)
	return _terrain_nodes

func _update_free(delta: float, player: Player) -> void:
	var follow_point := target.global_position
	follow_point.y = _clamp_vertical(follow_point.y, delta) + tuning.target_height
	# Girando un tubo del Brazo el foco pasa al EJE: la camara se queda quieta y el jugador da vueltas
	# dentro del cuadro. El punto viaja en los dos sentidos (`spin_focus_blend_time`), nunca corta: ni
	# al engancharse ni al soltarse. Al soltar se queda el ultimo eje y el blend hace el regreso.
	var spin_focus := player.arm_grab.spin_focus() if player != null else Vector3.INF
	var spinning := not is_inf(spin_focus.x)
	if spinning:
		_spin_focus_point = spin_focus
		_spin_zoom = player.arm_grab.spin_zoom()
	_spin_focus_blend = move_toward(_spin_focus_blend, 1.0 if spinning else 0.0,
			delta / maxf(0.001, tuning.spin_focus_blend_time))
	if _spin_focus_blend > 0.001:
		follow_point = follow_point.lerp(_spin_focus_point, _spin_focus_blend)
	# El foco se resuelve PRIMERO: el ángulo del encuadre de pared se cierra según la proximidad al
	# agarre, así que `_update_wall_yaw` necesita el valor de este frame, no el del anterior.
	follow_point = _apply_wall_focus(delta, player, follow_point)
	_advance_event_focus(delta)
	# El viaje colgado manda mientras la plataforma se mueve, pero el stick puede seguir tocando la
	# camara (con espera antes de volver al rumbo); pausada la plataforma, el yaw vuelve del todo al
	# stick.
	var behind_turn := _update_behind_yaw(delta)
	var grab_travel := not behind_turn and _update_grab_travel_yaw(delta, player)
	var wall_frame := not behind_turn and not grab_travel and _update_wall_yaw(delta, player)
	if not behind_turn and not grab_travel and not wall_frame:
		_update_yaw_offset(delta)
	# El encuadre de movimiento recupera el pitch base con el damping normal del rig.
	if _traversal_snap_pending or behind_turn or wall_frame or spinning \
			or (grab_travel and _grab_travel_override_timer <= 0.0):
		_pitch_offset = 0.0
	# El foco de evento entra DESPUES del yaw normal y lo tuerce: la camara no se va del jugador, orbita
	# a su alrededor hasta ponerse de espaldas al objeto que hay que mirar.
	var yaw := _apply_event_focus_yaw(tuning.center_yaw + _yaw_offset, follow_point)
	_event_yaw_delta = wrapf(yaw - (tuning.center_yaw + _yaw_offset), -180.0, 180.0)
	var focus_amount := _wall_focus_proximity * _wall_focus_blend
	var distance := lerpf(tuning.distance, tuning.wall_focus_distance, focus_amount)
	# El zoom del tubo, por las dos vias: en ortogonal el encuadre lo manda `size` y moverse no
	# cambia nada (ver _apply_orthographic_size); en perspectiva es al reves, `size` se ignora y
	# alejarse es lo unico que abre el plano. El proyecto tiene camaras de las dos clases, asi que
	# el zoom se aplica en los dos lados y en cada camara surte efecto el que corresponde.
	distance *= lerpf(1.0, _spin_zoom, _spin_focus_blend)
	distance = _apply_event_zoom(distance)
	# Solo la DIRECCIÓN del orbital: la distancia se decide abajo, después de saber si hace falta
	# alejarse para que entren los dos.
	var orbit := Basis(Vector3.RIGHT, deg_to_rad(-_orbit_pitch())) * Vector3.BACK
	var direction := (Basis(Vector3.UP, deg_to_rad(yaw)) * orbit).normalized()
	# `wall_focus_distance` es un PISO, no la distancia final: si a esa distancia el jugador y el agarre
	# no entran los dos, la cámara se aleja lo necesario. Sin esto el encuadre "muestra a los dos" solo
	# vale mientras estén cerca, y en un tramo largo uno se va de pantalla.
	if _wall_focus_blend > 0.001 and _wall_focus_point_set:
		distance = maxf(distance, _focus_fit_distance(follow_point, direction, focus_amount))
	follow_point += _event_focus_lift()
	# La cámara no se corre a lo largo del muro por su cuenta: se traslada porque el PUNTO DE MIRA se
	# fue hacia el medio entre vos y el agarre, y el rig se planta a distancia fija de ese punto.
	var camera_point := follow_point + direction * distance + Vector3.UP * _manual_height_offset
	_move_to(camera_point, follow_point, delta)

## Encuadra jugador + target: mantiene el yaw libre actual (no orbita a la espalda del jugador)
## y hace zoom in/out según la separación jugador-target, orbitando el punto de mira entre ambos
## (ver `lock_focus_weight`).
func _update_locked(delta: float, enemy: EnemyBase) -> void:
	var separation := enemy.global_position.distance_to(target.global_position)
	var zoom_t := clampf(inverse_lerp(tuning.lock_zoom_near_separation, tuning.lock_zoom_far_separation, separation), 0.0, 1.0)
	var lock_distance := _apply_event_zoom(
			lerpf(tuning.lock_zoom_min_distance, tuning.lock_zoom_max_distance, zoom_t))
	var yaw := tuning.center_yaw + _yaw_offset
	var offset := Basis(Vector3.UP, deg_to_rad(yaw)) \
			* (Basis(Vector3.RIGHT, deg_to_rad(-_orbit_pitch())) * Vector3(0.0, 0.0, lock_distance))
	var focus := target.global_position.lerp(enemy.global_position, tuning.lock_focus_weight) \
			+ Vector3.UP * tuning.target_height
	# El ancla vertical mide SIEMPRE la altura del jugador, nunca la del punto de mira: si se
	# anclara al lerp, un target alto la dejaría arriba y al soltar el lock el jugador quedaría
	# fuera del tope con el ancla ya congelada (la cámara no volvía a bajar nunca).
	focus.y += _clamp_vertical(target.global_position.y, delta) - target.global_position.y
	focus += _event_focus_lift()
	_move_to(focus + offset + Vector3.UP * _manual_height_offset, focus, delta)

## Corre el punto de mira hacia el agarre que tenés por delante en la pared, para que lo veas venir.
## Esta función resuelve la PROXIMIDAD del recorrido y el punto de mira; el yaw y la distancia la
## consumen después (`_update_wall_yaw` y `_update_free`), en ese orden.
##
## El corrimiento crece con la proximidad, de `wall_focus_weight_far` a `wall_focus_weight_near`.
## Con `_near` en 0.5 el punto de mira termina en el MEDIO entre vos y el agarre: es lo que planta la
## cámara sobre los dos al final del recorrido, y lo que hace que se traslade a lo largo del muro
## (el rig se para a distancia fija de ese punto, así que moverlo mueve la cámara).
func _apply_wall_focus(delta: float, player: Player, follow_point: Vector3) -> Vector3:
	if tuning == null or not tuning.wall_focus_enabled:
		return follow_point
	var on_wall := player != null and tuning.wall_slide_frame_enabled and player.wall_slide.is_sliding
	var previous := _wall_focus_target
	_wall_focus_target = _pick_wall_focus(player) if on_wall else null
	if _wall_focus_target != null:
		_wall_focus_point = _wall_focus_target.marker_position(player.global_position)
		_wall_focus_point_set = true
		# Al enganchar un agarre NUEVO se congela lo que te separa de él: esa es la vara contra la que se
		# mide el avance, y es lo que hace que el recorrido salga entero sin importar si lo enganchaste
		# de lejos o de cerca. El piso evita que uno a quemarropa haga el barrido en dos frames.
		if previous != _wall_focus_target:
			_wall_focus_travel_distance = maxf(
				target.global_position.distance_to(_wall_focus_point),
				tuning.wall_focus_travel_min_distance)
			# Y el avance vuelve a cero: en una pared con dos agarres el foco encadena de uno al otro sin
			# que el blend llegue a apagarse, y sin este reset el segundo heredaría la proximidad del
			# primero y saldría con el recorrido ya terminado.
			_wall_focus_proximity = 0.0
		# El avance nunca retrocede: si te frenás o rebotás a mitad de camino el encuadre se queda donde
		# llegó en vez de desandar el barrido, que se lee como que la cámara duda.
		_wall_focus_proximity = maxf(_wall_focus_proximity, _focus_proximity(target.global_position))
	# El blend es solo la transición: al perder el agarre baja a 0 y el foco se retira suave, pero la
	# proximidad se conserva para que no dé un tirón de distancia en el camino de vuelta.
	_wall_focus_blend = move_toward(_wall_focus_blend, 1.0 if _wall_focus_target != null else 0.0,
			tuning.wall_focus_blend_speed * delta)
	if _wall_focus_blend <= 0.001:
		_wall_focus_proximity = 0.0  # foco apagado: el próximo agarre arranca su recorrido de cero
		return follow_point
	if not _wall_focus_point_set:
		return follow_point
	var weight := lerpf(tuning.wall_focus_weight_far, tuning.wall_focus_weight_near,
			_wall_focus_proximity) * _wall_focus_blend
	# Misma cuenta vertical que el lock-on: el ancla mide SIEMPRE la altura del jugador, y el foco se
	# corre después. Anclarlo al punto mezclado dejaría la cámara arriba con un agarre alto y, al
	# soltar la pared, el jugador quedaría fuera del tope con el ancla ya congelada.
	var toward := _wall_focus_point
	toward.y += follow_point.y - (target.global_position.y + tuning.target_height)
	_wall_focus_framed_player = Vector3(target.global_position.x, follow_point.y,
			target.global_position.z)
	_wall_focus_framed_grab = toward
	# Sin tope en metros: con `wall_focus_weight_near` en 0.5 el punto de mira converge al MEDIO entre
	# los dos, así que no hay hacia dónde descentrarse, y lo que garantiza que entren los dos es la
	# distancia calculada en `_focus_fit_distance`, no un recorte del corrimiento.
	return follow_point.lerp(toward, weight)

## Cuánto del camino al agarre ya recorriste, de 0 (recién enganchado) a 1 (encima).
##
## Se mide contra `_wall_focus_travel_distance` — lo que te separaba del objeto cuando lo enganchó —
## y NO contra `wall_focus_range`. Esa es la diferencia que hace que el recorrido se vea siempre
## entero: contra un rango fijo, un agarre que aparecía a mitad de rango arrancaba con la proximidad
## ya en 0.6 y el gesto se veía empezado por la mitad. Con smoothstep para que arranque y termine
## suave en vez de a velocidad constante, que se lee como un tirón.
func _focus_proximity(from: Vector3) -> float:
	if _wall_focus_travel_distance <= 0.0:
		return 1.0
	var t := clampf(1.0 - from.distance_to(_wall_focus_point) / _wall_focus_travel_distance, 0.0, 1.0)
	# El recorrido termina ANTES de que llegues: el encuadre de llegada tiene que durar un tramo, no
	# un frame. Con `wall_focus_settle_fraction` en 0.3 el giro se completa cuando te queda un 30% de
	# camino, y ese último tramo lo hacés con la cámara ya plantada sobre vos y el agarre.
	var travel := 1.0 - tuning.wall_focus_settle_fraction
	t = 1.0 if travel <= 0.0 else clampf(t / travel, 0.0, 1.0)
	# Smoothstep para que el giro arranque y termine suave en vez de a velocidad constante, que se lee
	# como un tirón al enganchar.
	return t * t * (3.0 - 2.0 * t)

## Distancia mínima a la que tiene que estar la cámara para que el jugador Y el agarre entren los dos
## en cuadro. Proyecta a cada uno sobre los ejes de pantalla y despeja la distancia que hace caer al
## más exigente justo adentro, con `wall_focus_fit_margin` de aire.
##
## Solo aplica en perspectiva: en ortogonal el encuadre lo decide `size` y alejar la cámara no achica
## nada, así que devolver 0 deja intacto el comportamiento de las escenas ortogonales.
func _focus_fit_distance(focus: Vector3, direction: Vector3, amount: float) -> float:
	if _camera.projection != Camera3D.PROJECTION_PERSPECTIVE or amount <= 0.0:
		return 0.0
	var forward := -direction
	var right := forward.cross(Vector3.UP)
	if right.length_squared() < 0.0001:
		return 0.0
	right = right.normalized()
	var up := right.cross(forward).normalized()
	var half_v := tan(deg_to_rad(_camera.fov * 0.5))
	if half_v <= 0.0:
		return 0.0
	var aspect := 1.0
	var viewport := _camera.get_viewport()
	if viewport != null:
		var rect := viewport.get_visible_rect().size
		if rect.y > 0.0:
			aspect = rect.x / rect.y
	var half_h := half_v * aspect
	var needed := 0.0
	for point: Vector3 in [_wall_focus_framed_player, _wall_focus_framed_grab]:
		var offset := point - focus
		# Profundidad respecto del plano de la cámara: lo que queda por delante del punto de mira ya
		# está más cerca de ella y exige menos distancia, y restar `depth` es lo que lo contempla.
		var depth := offset.dot(forward)
		needed = maxf(needed, absf(offset.dot(right)) * tuning.wall_focus_fit_margin / half_h - depth)
		needed = maxf(needed, absf(offset.dot(up)) * tuning.wall_focus_fit_margin / half_v - depth)
	# Se pide entera solo con el foco a pleno: a media transición el encuadre todavía es el de pared, y
	# meterle la distancia completa daría un tirón hacia atrás justo al enganchar.
	return needed * amount

## El agarre que la cámara va a mostrar: de los ArmInteractable de ESTA pared, el más cercano de los
## que están hacia donde vas. Nada se autoriza por nivel — el candidato sale de la normal del muro y
## de tu velocidad, así que poner el objeto en la pared es todo el trabajo de diseño.
func _pick_wall_focus(player: Player) -> ArmInteractable:
	if player == null or tuning.wall_focus_range <= 0.0:
		return null
	var normal := player.wall_slide.wall_normal
	if normal.length_squared() < 0.0001:
		return null
	# "Hacia dónde vas" es la velocidad proyectada sobre el plano de la pared, no la horizontal: en
	# una caída seca el rumbo es hacia abajo, y un agarre debajo tuyo es justo el que querés ver.
	var heading := player.velocity.slide(normal)
	if heading.length_squared() < WALL_FOCUS_MIN_SPEED * WALL_FOCUS_MIN_SPEED:
		return _wall_focus_target if _keeps_wall_focus(_wall_focus_target, player, normal) else null
	heading = heading.normalized()
	var from := player.global_position
	var best: ArmInteractable = null
	var best_distance := INF
	for node in get_tree().get_nodes_in_group("arm_interactable"):
		var candidate := node as ArmInteractable
		if candidate == null:
			continue
		var to := candidate.global_position - from
		var distance := to.length()
		if distance > tuning.wall_focus_range or distance < 0.001:
			continue
		if absf(to.dot(normal)) > tuning.wall_focus_plane_margin:
			continue  # está cerca en línea recta, pero no es de esta pared
		if to.dot(heading) < -tuning.wall_focus_back_tolerance:
			continue  # quedó claramente atrás: mostrarlo sería mirar para el otro lado
		if distance < best_distance:
			best_distance = distance
			best = candidate
	if best != null:
		return best
	# Nada nuevo adelante: el que estaba se sostiene hasta quedar claramente lejos. Si no, el foco se
	# apagaría en el frame en que le pasás por al lado, justo cuando lo vas a agarrar.
	return _wall_focus_target if _keeps_wall_focus(_wall_focus_target, player, normal) else null

## Si un agarre ya elegido sigue mereciendo el cuadro. Sostenerlo cuesta menos que elegirlo (rango
## ampliado por `WALL_FOCUS_KEEP_SCALE`) y no se le exige estar por delante: pasártelo no es motivo
## para soltarlo de golpe.
func _keeps_wall_focus(candidate: ArmInteractable, player: Player, normal: Vector3) -> bool:
	if candidate == null or not is_instance_valid(candidate) or not candidate.is_inside_tree():
		return false
	var to := candidate.global_position - player.global_position
	if to.length() > tuning.wall_focus_range * WALL_FOCUS_KEEP_SCALE:
		return false
	return absf(to.dot(normal)) <= tuning.wall_focus_plane_margin

## Desplaza solo la posición de la cámara: el punto de mira no cambia y el jugador queda centrado.
## Al soltar el control vuelve al encuadre base tras una pausa, o inmediatamente al desplazarse.
func _update_manual_height(delta: float, player: Player) -> void:
	var input := Input.get_axis("camera_down", "camera_up")
	if not is_zero_approx(input):
		_manual_height_idle_time = 0.0
		_manual_height_offset = clampf(
			_manual_height_offset + input * tuning.manual_height_speed * delta,
			-tuning.manual_height_limit,
			tuning.manual_height_limit
		)
		return

	var is_moving := player != null and Vector2(player.velocity.x, player.velocity.z).length_squared() > 0.01
	if is_moving:
		_manual_height_idle_time = tuning.manual_height_return_delay
	else:
		_manual_height_idle_time += delta
	if _manual_height_idle_time >= tuning.manual_height_return_delay:
		_manual_height_offset = move_toward(
			_manual_height_offset,
			0.0,
			tuning.manual_height_return_speed * delta
		)

## Absorbe un reposicionamiento del jugador que la cámara NO tiene que leer como movimiento: el
## mismo corrimiento se le aplica al estado del follow, así conserva su offset relativo y el salto
## no se ve. Sin esto el damping igual lo suavizaría, pero el tirón existiría — el follow arranca
## persiguiendo metros que el jugador nunca recorrió.
##
## Se llama DESPUÉS de mover el cuerpo, con el desplazamiento que realmente ocurrió. Lo usa el
## enganche asistido del wall slide (ver `PlayerWallSlide._snap_to_box_wall`).
##
## Suma al estado que el lerp realimenta y no a `global_position`: metido ahí lo comería el
## damping del frame siguiente en vez de compensar, que es el mismo motivo por el que el latigazo
## va aparte (ver `_move_to`).
func absorb_teleport(offset: Vector3) -> void:
	if offset.is_zero_approx():
		return
	if tuning.wall_slide_snap_absorb_time <= 0.0:
		_follow_position += offset
		return
	_teleport_absorb += offset

## En el proximo frame la camara se planta en su lugar de seguimiento, sin el viaje amortiguado
## hasta ahi. Lo usa una camara de pieza que se desliza de vuelta a esta (`ArmRailGrab`): junto con
## `snap_behind` de una, el destino del deslizamiento ya esta quieto en su encuadre final.
func snap_position() -> void:
	_snapped = false

## El respawn es un salto de mundo, no un movimiento del personaje: el rig conserva su offset
## respecto al Player y reinicia el ancla vertical para que el limite de traversal no lo frene.
func _on_player_respawned(offset: Vector3) -> void:
	if offset.is_zero_approx():
		return
	_follow_position += offset
	global_position += offset
	_teleport_absorb = Vector3.ZERO
	_vertical_anchor += offset.y
	_vertical_anchor_set = true
	_whip_offset = Vector3.ZERO
	_whip_phase = WhipPhase.NONE
	if target != null and global_position.distance_squared_to(target.global_position) > 0.0001:
		look_at(target.global_position, Vector3.UP)

## Devuelve de a poco el reposicionamiento que `absorb_teleport` dejo pendiente. Se suma ANTES de
## tomar `previous`, asi no ensucia el rumbo del latigazo: es compensacion, no recorrido de camara.
func _drain_teleport_absorb(delta: float) -> void:
	if _teleport_absorb.is_zero_approx():
		_teleport_absorb = Vector3.ZERO
		return
	var step := _teleport_absorb * clampf(delta / maxf(0.001, tuning.wall_slide_snap_absorb_time),
			0.0, 1.0)
	_follow_position += step
	_teleport_absorb -= step

func _move_to(desired: Vector3, look_at_point: Vector3, delta: float) -> void:
	_drain_teleport_absorb(delta)
	var previous := _follow_position
	if _snapped:
		_follow_position = _follow_position.lerp(desired, clampf(tuning.damping * delta, 0.0, 1.0))
	else:
		_follow_position = desired  # primer frame: sin swoop desde el origen
		_snapped = true
		previous = _follow_position
	# Rumbo de la cámara, para que el latigazo salga en la dirección en la que ELLA venía yendo. El
	# umbral descarta el jitter de estar casi quieta, que daría una dirección al azar.
	var step := _follow_position - previous
	if step.length_squared() > 0.0000001:
		var heading := step.normalized()
		if _follow_heading.is_zero_approx():
			_follow_heading = heading
		else:
			var blend := clampf(FOLLOW_HEADING_SMOOTHING * delta, 0.0, 1.0)
			_follow_heading = _follow_heading.lerp(heading, blend).normalized()
	# El latigazo se SUMA acá y no antes: `_follow_position` es el estado que el lerp realimenta, y un
	# corrimiento metido ahí lo absorbería el damping en vez de sacudir la cámara.
	global_position = _follow_position + _whip_offset
	# El pulso de golpe puede pedir centrar un punto (el parry): el giro se suma al final, sin tocar
	# la posicion, asi entra y sale con su propia curva.
	look_at_point = GameManager.punch_pulse_look(look_at_point)
	if global_position.distance_squared_to(look_at_point) > 0.0001:
		look_at(look_at_point, Vector3.UP)
	_update_shake(delta)
	_apply_floor_constraint(look_at_point)

## Piso de la camara: el rayo bajo los pies (solo con orbita manual) y, SIEMPRE, el Terrain3D.
func _apply_floor_constraint(look_at_point: Vector3) -> void:
	var camera_position := _camera.global_position
	var floor_y := camera_position.y
	if tuning.manual_orbit:
		floor_y = _camera_floor_height(camera_position, target.global_position.y)
	floor_y = maxf(floor_y, _terrain_floor_height(camera_position))
	if floor_y <= camera_position.y:
		return
	global_position.y += floor_y - camera_position.y
	var to_focus := look_at_point - global_position
	if Vector2(to_focus.x, to_focus.z).length_squared() > 0.0001:
		look_at(look_at_point, Vector3.UP)
	_camera.global_position.y = floor_y

## Recorre el gesto: primero la IDA, corta y seca, después el REGRESO, largo. Son dos fases con su
## propio reloj y no un resorte, justamente porque un resorte va y vuelve en la misma escala de tiempo
## y eso se lee como un paneo de ida y vuelta, no como un latigazo.
func _tick_whip(delta: float) -> void:
	if _whip_phase == WhipPhase.NONE:
		return
	_whip_elapsed += delta
	if _whip_phase == WhipPhase.OUT:
		var out_duration := maxf(0.001, tuning.grab_whip_out_seconds)
		var out_t := clampf(_whip_elapsed / out_duration, 0.0, 1.0)
		# Ease-out cúbico: arranca a toda velocidad y frena contra el tope. Es la forma del golpe —
		# con una rampa lineal la salida no se siente disparada.
		_whip_offset = _whip_direction * _whip_reach * (1.0 - pow(1.0 - out_t, 3.0))
		if out_t >= 1.0:
			_whip_phase = WhipPhase.RETURN
			_whip_elapsed = 0.0
		return
	var duration := maxf(0.001, tuning.grab_whip_return_seconds)
	var t := clampf(_whip_elapsed / duration, 0.0, 1.0)
	# Smoothstep: el regreso despega y se asienta suave, sin arrancar de golpe ni clavar al llegar.
	_whip_offset = _whip_direction * _whip_reach * (1.0 - t * t * (3.0 - 2.0 * t))
	if t >= 1.0:
		_whip_phase = WhipPhase.NONE
		_whip_offset = Vector3.ZERO

## Dispara el latigazo al engancharte: la cámara sale hacia donde venías y vuelve. Solo en los agarres
## (`ArmGrabPoint`), porque son los que te frenan en seco; en los tubos seguís en movimiento colgado y
## no hay frenazo del que heredar inercia.
func _on_arm_grabbed(point: Node3D) -> void:
	if tuning == null or not tuning.grab_whip_enabled or not (point is ArmGrabPoint):
		return
	var player := target as Player
	if player == null:
		return
	# DIRECCIÓN: hacia dónde venía yendo la cámara, no el jugador. En wall slide la cámara se traslada
	# a lo largo del muro siguiendo el recorrido, y es esa traslación la que tiene inercia al frenar;
	# usar la del jugador mandaba el latigazo contra la pared, que se lee como un tirón de zoom.
	if _follow_heading.is_zero_approx():
		return
	# MAGNITUD: con cuánta velocidad llegaste. Ya la puso en cero el agarre, así que sale de la
	# cacheada: la mayor de los dos últimos frames, porque el rig puede haber corrido antes o después
	# del player.
	var speed := maxf(_player_velocity_last.length(), _player_velocity_prev.length())
	if speed <= 0.001:
		return
	var direction := _follow_heading
	var t := 1.0
	if tuning.grab_whip_max_speed > tuning.grab_whip_min_speed:
		t = clampf(inverse_lerp(tuning.grab_whip_min_speed, tuning.grab_whip_max_speed, speed),
				0.0, 1.0)
	var reach := lerpf(tuning.grab_whip_min_distance, tuning.grab_whip_max_distance, t)
	if reach <= 0.0:
		return
	# Arranca el gesto de cero aunque hubiera uno en curso: dos agarres seguidos dan dos latigazos
	# limpios, no uno montado sobre el otro a mitad de regreso.
	_whip_direction = direction
	_whip_reach = reach
	_whip_elapsed = 0.0
	_whip_phase = WhipPhase.OUT

## Tope de seguimiento vertical activo: el de la zona más reciente si hay alguna apilada,
## si no el default del tuning.
func _current_vertical_limit() -> float:
	return _vertical_overrides.back() if not _vertical_overrides.is_empty() else tuning.vertical_follow_limit

## Sigue a `true_y` mientras esté a `limit` metros o menos del ancla; más allá, la cámara deja de
## subir/bajar y el target se va de cuadro en vertical. Pasado el tope el ancla no se congela seca:
## deriva hacia `true_y` a `vertical_recover_speed` m/s, así un tramo corto (launcher, Brazo) se
## frena igual pero una caída larga termina recuperando el encuadre en vez de dejar la cámara
## clavada para siempre. Con `vertical_recover_speed = 0` vuelve a congelarse sin retorno.
func _clamp_vertical(true_y: float, delta: float) -> float:
	if not _vertical_anchor_set:
		_vertical_anchor = true_y
		_vertical_anchor_set = true
	var limit := _current_vertical_limit()
	if limit <= 0.0:
		_vertical_anchor = true_y
		return true_y
	var excursion := true_y - _vertical_anchor
	if absf(excursion) <= limit:
		_vertical_anchor = true_y
	elif tuning.vertical_recover_speed > 0.0:
		# Se cede solo lo que sobra del tope: el ancla nunca adelanta al target ni cruza de lado.
		var slack := absf(excursion) - limit
		_vertical_anchor += signf(excursion) * minf(tuning.vertical_recover_speed * delta, slack)
	return clampf(true_y, _vertical_anchor - limit, _vertical_anchor + limit)

## Apila un tope distinto (lo usa `CameraVerticalZone` al entrar el jugador). Con zonas anidadas
## manda la más reciente; al salir de la de más adentro, vuelve a la anterior.
func push_vertical_limit(limit: float) -> void:
	_vertical_overrides.append(limit)

func pop_vertical_limit(limit: float) -> void:
	_vertical_overrides.erase(limit)

## Qué está pidiendo la sacudida. La fuerza de cada una es un PORCENTAJE de `shake_amplitude` y vive
## en el CameraTuning, no en quien la pide: así los dos valores se tunean juntos y comparables, y un
## arma no necesita saber cuántos metros tiembla la cámara.
enum ShakeSource { ATTACK_HIT, PUSH, PUSH_EMPOWERED }

## Atajo para las fuentes de sacudida: encuentra el rig por grupo y le suma trauma. Vive acá y no en
## cada consumidor para que el lookup por grupo no se duplique golpe a golpe.
static func request_shake(source: Node, kind: ShakeSource) -> void:
	if source == null or not source.is_inside_tree():
		return
	var rig := source.get_tree().get_first_node_in_group("camera_rig") as CameraRig
	if rig != null:
		rig.add_trauma(kind)

## Zoom de evento: un gesto pide dejar la camara a `distance` metros del punto de mira mientras dura,
## mirando `focus_height` metros por encima del origen del jugador (la pelvis, no los pies). Hoy lo
## pide el Stab_State de la Espada. Uno a la vez; el ultimo pedido manda. Lo suelta `release_zoom`
## del mismo `source`.
static func request_zoom(source: Node, distance: float, focus_height := 0.0) -> void:
	var rig := _find_rig(source)
	if rig != null and distance > 0.0:
		rig._event_zoom_source = source
		rig._event_zoom_distance = distance
		rig._event_zoom_focus_height = focus_height

static func release_zoom(source: Node) -> void:
	var rig := _find_rig(source)
	if rig != null and rig._event_zoom_source == source:
		rig._event_zoom_source = null

static func _find_rig(source: Node) -> CameraRig:
	if source == null or not source.is_inside_tree():
		return null
	return source.get_tree().get_first_node_in_group("camera_rig") as CameraRig

## Lleva la distancia de la camara a la del zoom de evento, con su blend de entrada y salida.
func _apply_event_zoom(distance: float) -> float:
	if _event_zoom_blend <= 0.0:
		return distance
	return lerpf(distance, _event_zoom_distance, _event_zoom_blend)

## Ajusta la altura del punto de mira desde `target_height` hacia la pedida por el zoom de evento,
## con el mismo blend (0 = conserva `target_height`).
func _event_focus_lift() -> Vector3:
	if _event_zoom_blend <= 0.0 or _event_zoom_focus_height <= 0.0:
		return Vector3.ZERO
	return Vector3.UP * (_event_zoom_focus_height - tuning.target_height) * _event_zoom_blend

## Suma sacudida pendiente. Es ADITIVO con tope en 1: dos impactos seguidos se refuerzan en vez de
## pisarse (un golpe que pushea a tres enemigos pide tres veces y sacude más), pero el clamp evita
## que una cadena larga mande la cámara a la estratósfera.
func add_trauma(kind: ShakeSource) -> void:
	if tuning == null or not tuning.shake_enabled:
		return
	var strength := tuning.shake_attack_hit_strength
	match kind:
		ShakeSource.PUSH:
			strength = tuning.shake_push_strength
		ShakeSource.PUSH_EMPOWERED:
			strength = tuning.shake_push_empowered_strength
	_trauma = clampf(_trauma + maxf(0.0, strength), 0.0, 1.0)

## Convierte el trauma en un corrimiento de la Camera3D hija, en su plano X/Y local (= el plano de
## la pantalla, porque la cámara no tiene rotación propia y el rig ya hizo el `look_at`). En Z no se
## mueve: la proyección es ortogonal y acercarla no cambia nada en pantalla.
##
## La amplitud es LINEAL sobre el trauma y el decaimiento es EXPONENCIAL, y las dos cosas van juntas
## a propósito: es lo que separa la fuerza de la duración. Con amplitud al cuadrado un pedido chico
## (0.05) se aplasta a 0.0025 y no se ve; con decaimiento lineal ese mismo 0.05 se agota en 12 ms, o
## sea menos de un frame. Exponencial, en cambio, el 5% y el 15% duran lo mismo y solo se
## diferencian en cuánto sacuden — que es lo que "5%" quiere decir.
func _update_shake(delta: float) -> void:
	if _trauma <= 0.0:
		if _camera.position != Vector3.ZERO:
			_camera.position = Vector3.ZERO
		return
	_trauma *= exp(-tuning.shake_decay * delta)
	if _trauma < SHAKE_CUTOFF:
		_trauma = 0.0
		_camera.position = Vector3.ZERO
		return
	_shake_time += delta * tuning.shake_frequency
	var amount := _trauma * tuning.shake_amplitude
	_camera.position = Vector3(
		_shake_noise.get_noise_2d(_shake_time, 0.0) * amount,
		_shake_noise.get_noise_2d(_shake_time, SHAKE_NOISE_AXIS_OFFSET) * amount,
		0.0
	)

## Lleva el yaw libre a quedar detras del jugador en el sentido opuesto a `direction`.
## `side_offset_degrees` abre el encuadre hacia un lateral sin cambiar la direccion que muestra;
## 0 mantiene el detras exacto. En encuadre libre tambien recupera el pitch base. `_move_to`
## interpola la posicion con el damping de siempre.
##
## `nearest_side` elige entre abrir el lateral hacia un lado o hacia el otro segun cual exija MENOS
## giro desde donde la camara ya esta. Los dos muestran la misma direccion, solo espejada, asi que
## con el signo fijo la camara a veces cruzaba de largo para llegar a un encuadre equivalente. Lo
## pide el tubo, donde el jugador llega desde cualquier lado; el prisma NO, porque su trayectoria es
## fija y su lateral es una decision de diseno de la pieza, no del rumbo.
##
## `seconds` es en cuanto tiempo llega: 0 lo planta de una (el bloque de traversal, donde el launch
## es instantaneo y hay que ver el destino YA), y con un valor el giro se reparte parejo en ese
## tiempo. El prisma le pasa lo que dura su recorrido, asi la camara termina de girar justo cuando
## te suelta en vez de cortar al enganchar.
func snap_behind(direction: Vector3, side_offset_degrees: float = 0.0, seconds: float = 0.0,
		nearest_side := false) -> void:
	var horizontal := Vector3(-direction.x, 0.0, -direction.z)
	if horizontal.length_squared() < 0.0001 or tuning == null:
		return
	_traversal_snap_pending = true
	var base_yaw := rad_to_deg(atan2(horizontal.x, horizontal.z))
	var yaw := base_yaw + side_offset_degrees
	if nearest_side:
		# El lateral se abre hacia el lado que ya tenias cerca, no siempre hacia el mismo lado
		# absoluto. Con el signo fijo, llegar por el lado contrario mandaba la camara a cruzar de
		# largo para terminar mostrando lo mismo espejado: el giro se leia como que se fue al lado
		# que no era.
		var mirrored := base_yaw - side_offset_degrees
		var turn := absf(wrapf(yaw - tuning.center_yaw - _yaw_offset, -180.0, 180.0))
		var mirrored_turn := absf(wrapf(mirrored - tuning.center_yaw - _yaw_offset,
				-180.0, 180.0))
		if mirrored_turn < turn:
			yaw = mirrored
	var offset := wrapf(yaw - tuning.center_yaw, -180.0, 180.0)
	if seconds <= 0.0:
		_behind_remaining = 0.0
		_yaw_offset = offset
		return
	# Por el camino corto: girar 350 grados para llegar a lo mismo que con 10 al reves se lee como que
	# la camara se fue de paseo.
	_behind_remaining = wrapf(offset - _yaw_offset, -180.0, 180.0)
	_behind_rate = absf(_behind_remaining) / seconds

## Gasta el giro gradual pendiente. Devuelve true mientras dure: ahi manda el, no el stick, igual que
## hacen el viaje colgado y el encuadre de pared. Es lineal en TIEMPO, no en angulo — el giro dura lo
## que dura el recorrido de la pieza, sea corto o largo el arco.
func _update_behind_yaw(delta: float) -> bool:
	if absf(_behind_remaining) < 0.01:
		_behind_remaining = 0.0
		return false
	var step := minf(_behind_rate * delta, absf(_behind_remaining)) * signf(_behind_remaining)
	_yaw_offset = wrapf(_yaw_offset + step, -180.0, 180.0)
	_behind_remaining -= step
	return true

## Se va a mirar `node` un rato y vuelve sola: el punto de mira viaja del jugador al objeto en
## `travel_seconds`, se queda `hold_seconds` parado ahí y regresa con el mismo viaje. Lo usa la
## plataforma móvil al prenderse, para que el jugador VEA que su tap hizo efecto aunque la plataforma
## esté lejos. Llamarlo de nuevo redirige el foco al objeto nuevo sin cortar el gesto.
##
## Sigue al nodo, no a una posición: si el objeto se mueve mientras lo mirás, el encuadre lo
## acompaña. La cámara **no viaja** hasta el objeto: se queda a su distancia de siempre del jugador y
## ORBITA a su alrededor hasta quedar de espaldas al objeto, que es lo que lo pone en el centro de la
## pantalla. Es un giro, no un viaje — el jugador nunca sale del cuadro y no hay ida y vuelta que
## esperar. Solo toca el yaw: la distancia, el pitch y el damping son los de siempre. Durante un
## lock-on de combate (`_update_locked`) no aplica: ahí manda el enemigo.
func focus_on_node(node: Node3D, travel_seconds: float, hold_seconds: float) -> void:
	if node == null:
		return
	_event_focus_node = node
	_event_focus_travel = maxf(0.05, travel_seconds)
	_event_focus_hold = maxf(0.0, hold_seconds)

## Corta el foco de evento: la cámara vuelve al jugador desde donde esté, sin esperar la espera.
func clear_event_focus() -> void:
	_event_focus_node = null
	_event_focus_hold = 0.0

## Avanza el foco de evento y toma la posición del objeto de este frame. Solo lleva el reloj: el
## encuadre lo aplica `_apply_event_focus_yaw`. El avance es lineal en TIEMPO (el giro dura lo que se
## pidió, esté el objeto cerca o lejos) y la curva se aplica recién al mezclar, para que la cámara
## arranque y frene suave en vez de saltar en los dos extremos.
func _advance_event_focus(delta: float) -> void:
	var focusing := _event_focus_node != null and is_instance_valid(_event_focus_node)
	if focusing:
		_event_focus_point = _event_focus_node.global_position
		_event_focus_point_set = true
		_event_focus_blend = move_toward(_event_focus_blend, 1.0, delta / _event_focus_travel)
		# La espera recién corre una vez LLEGADO: así el tiempo de sostén es el que se pidió y no se
		# lo come el giro, venga la cámara de cerca o de lejos.
		if _event_focus_blend >= 1.0:
			_event_focus_hold -= delta
			if _event_focus_hold <= 0.0:
				_event_focus_node = null
	else:
		_event_focus_node = null
		_event_focus_blend = move_toward(_event_focus_blend, 0.0, delta / _event_focus_travel)
		if _event_focus_blend <= 0.0:
			_event_focus_point_set = false

## Tuerce el yaw hasta que la cámara quede DE ESPALDAS al objeto enfocado. La cámara sigue plantada a
## su distancia de siempre del jugador, así que esto la hace orbitar a su alrededor en vez de
## viajar hasta el objeto: el jugador nunca sale del cuadro y el objeto entra por el fondo, detrás de
## él. Es la diferencia entre "la cámara se fue a mirar allá" y "la cámara giró para mostrarte qué
## prendiste" — lo segundo no te desubica de dónde estás parado.
##
## El yaw que llega es el normal (stick o encuadre de pared) y se mezcla contra el del objeto, así
## que al apagarse el foco la cámara vuelve sola a donde el stick la había dejado.
func _apply_event_focus_yaw(yaw: float, from: Vector3) -> float:
	if not _event_focus_point_set or _event_focus_blend <= 0.001:
		return yaw
	var to_focus := _event_focus_point - from
	# Se mira solo el plano: subir o bajar la cámara es trabajo del pitch, que el foco no toca.
	var horizontal := Vector3(-to_focus.x, 0.0, -to_focus.z)
	if horizontal.length_squared() < 0.0001:
		return yaw
	var focus_yaw := rad_to_deg(atan2(horizontal.x, horizontal.z))
	var eased := smoothstep(0.0, 1.0, _event_focus_blend)
	# Por el camino CORTO: con la diferencia cruda, un objeto justo a tus espaldas manda la cámara a
	# dar la vuelta larga en vez de girar los pocos grados que faltan.
	return yaw + wrapf(focus_yaw - yaw, -180.0, 180.0) * eased

## Encuadre del viaje colgado: mientras pendés de un `ArmGrabPoint` que se está moviendo (el que
## lleva una MovingPlatform, por ejemplo), el yaw se planta a `grab_travel_yaw_offset` grados del
## RUMBO del viaje. Con 0 la cámara iría detrás y el recorrido se hundiría hacia el fondo; con 90 lo
## verías de perfil puro. En el medio el viaje cruza el cuadro en diagonal, que es lo que deja leer a
## la vez hacia dónde vas y cuánto te falta.
##
## El stick sigue vivo mientras tanto: tocarlo mueve la cámara como siempre y reinicia
## `grab_travel_override_hold`; recién cuando pasa esa espera sin tocar el stick la cámara vuelve
## sola al ángulo del viaje. Con la plataforma PAUSADA (velocidad por debajo de
## `grab_travel_min_speed`, incluida una subida/bajada a plomo sin rumbo horizontal) el encuadre no
## aplica nada: la cámara queda del todo libre, como si no estuvieras colgado.
##
## Funciona **en cualquier dirección**: el rumbo sale de la velocidad real del punto, así que un
## tramo en diagonal encuadra su diagonal.
##
## Devuelve false si no aplica (yaw normal, stick libre). Es SOLO el cuelgue: girando de un tubo,
## de una esquina o colgado de la cuerda del columpio, el recorrido lo resuelve el `snap_behind` de
## la pieza y la cámara no persigue nada mientras dura.
func _update_grab_travel_yaw(delta: float, player: Player) -> bool:
	if player == null or tuning == null or not tuning.grab_travel_frame_enabled:
		_grab_travel_side = 0.0
		_grab_travel_override_timer = 0.0
		return false
	var side_degrees := tuning.grab_travel_yaw_offset
	if not player.arm_grab.is_hanging():
		_grab_travel_side = 0.0
		_grab_travel_override_timer = 0.0
		return false
	var travel := player.arm_grab.hang_travel_velocity()
	travel.y = 0.0
	# Plataforma pausada (o viaje vertical a plomo, sin rumbo horizontal): la cámara queda libre,
	# como si el cuelgue no encuadrara nada. El lado se olvida para elegirse de nuevo cuando arranque.
	if travel.length() <= tuning.grab_travel_min_speed:
		_grab_travel_side = 0.0
		_grab_travel_override_timer = 0.0
		return false
	var travel_dir := travel.normalized()
	if _grab_travel_side == 0.0:
		# Se elige el lado que menos giro exige desde donde está la cámara, así el encuadre entra sin
		# latigazo. Una vez elegido no se revisa: el lado se conserva todo el viaje, o un tramo de ida
		# y vuelta haría saltar la cámara de un lado al otro en cada extremo.
		var alignment := travel_dir.cross(Vector3.UP).dot(_camera_direction())
		_grab_travel_side = signf(alignment) if not is_zero_approx(alignment) else 1.0
	# El stick manda mientras se lo toque: cada input reinicia la espera y pisa el ángulo del viaje
	# por ese frame, igual que el yaw libre de siempre.
	var input := Input.get_axis("camera_left", "camera_right")
	if absf(input) > tuning.input_deadzone:
		_yaw_offset = wrapf(_yaw_offset - input * tuning.yaw_speed * delta, -180.0, 180.0)
		_grab_travel_override_timer = tuning.grab_travel_override_hold
		return true
	if _grab_travel_override_timer > 0.0:
		_grab_travel_override_timer = maxf(0.0, _grab_travel_override_timer - delta)
		return true
	# La cámara se para DETRÁS del rumbo (así el viaje se aleja de ella) y de ahí se abre hacia el
	# costado por el ángulo pedido, que es lo que lo pone en diagonal.
	var camera_dir := (-travel_dir).rotated(Vector3.UP,
			deg_to_rad(side_degrees) * _grab_travel_side)
	var target_offset := wrapf(rad_to_deg(atan2(camera_dir.x, camera_dir.z)) - tuning.center_yaw,
			-180.0, 180.0)
	# Por el camino corto, igual que el encuadre de pared: sin envolver la diferencia, un cruce por
	# ±180 manda la cámara a dar la vuelta larga alrededor del jugador.
	var diff := wrapf(target_offset - _yaw_offset, -180.0, 180.0)
	_yaw_offset = wrapf(_yaw_offset + diff * clampf(tuning.grab_travel_yaw_damping * delta, 0.0, 1.0),
			-180.0, 180.0)
	return true

## Encuadre de wall slide: mientras el jugador está pegado a una pared, el yaw deja de salir del
## stick y se planta en la normal del muro corrida `wall_slide_yaw_offset` grados hacia el lado que
## el jugador va DEJANDO ATRÁS — así la pared queda en diagonal y ve hacia donde se mueve, en vez
## de tener el muro plano de frente. El lado sale de la velocidad a lo largo del muro (en Wall
## Impulse, del rumbo capturado); si no hay tangente clara todavía se conserva el último lado, así
## el encuadre no salta de un lado al otro al arrancar. Devuelve false si no aplica (yaw normal).
func _update_wall_yaw(delta: float, player: Player) -> bool:
	if player == null or not tuning.wall_slide_frame_enabled or not player.wall_slide.is_sliding:
		_wall_side = 0.0
		_wall_vertical_blend = 0.0
		return false
	var normal := player.wall_slide.wall_normal
	if normal.length_squared() < 0.0001:
		return false
	var wall_tangent := Vector3.UP.cross(normal)
	wall_tangent.y = 0.0
	if wall_tangent.length_squared() < 0.0001:
		return false
	wall_tangent = wall_tangent.normalized()

	var horizontal := player.velocity
	horizontal.y = 0.0
	var side_speed := horizontal.slide(normal).dot(wall_tangent)
	# Movimiento sobre el plano de la pared: cuánto de lo que hacés es recorrido lateral y cuánto
	# es pura caída/subida. Por debajo del mínimo el encuadre se sostiene como está (un tramo casi
	# quieto no debe hacer bailar el ángulo).
	var motion := Vector2(absf(side_speed), absf(player.velocity.y))
	if motion.length() > tuning.wall_slide_motion_min_speed:
		if absf(side_speed) > WALL_SIDE_MIN_SPEED:
			_wall_side = signf(side_speed)
		# 0 = recorrido puramente lateral → `wall_slide_yaw_offset`.
		# 1 = caída/subida vertical seca → `wall_slide_vertical_yaw_offset` (encuadre 2D).
		_wall_vertical_blend = clampf(motion.angle() / (PI * 0.5), 0.0, 1.0)
	if _wall_side == 0.0:
		# Todavía sin rumbo (típico de una caída seca recién enganchada): se elige el lado que
		# menos giro exige desde donde está la cámara, así el encuadre entra sin latigazo.
		var alignment := wall_tangent.dot(_camera_direction())
		_wall_side = -signf(alignment) if not is_zero_approx(alignment) else 1.0

	# Ángulo de partida: el del wall slide, abierto o cerrado según cuán vertical sea tu movimiento.
	var slide_angle := lerpf(tuning.wall_slide_yaw_offset,
			tuning.wall_slide_vertical_yaw_offset, _wall_vertical_blend)
	# Y rota hacia `wall_focus_yaw_offset` a medida que llegás al agarre. El destino es 0 por default:
	# la cámara PERPENDICULAR al carril, de frente a la pared. Junto con el punto de mira, que para
	# entonces está en el medio entre los dos, eso la deja plantada sobre ambos — que es el final del
	# recorrido. Un destino negativo la haría cruzar al otro lado del carril.
	var focus_angle := lerpf(slide_angle, tuning.wall_focus_yaw_offset,
			_wall_focus_proximity * _wall_focus_blend)
	_yaw_offset = _approach_wall_yaw(_yaw_offset, focus_angle, normal, wall_tangent, delta)
	# El yaw de CONTROL se persigue igual pero contra el ángulo del carril, sin el desvío del foco:
	# ese recorrido es de cámara y nada más. Si entrara acá, el mismo stick pasaría a significar otra
	# dirección de mundo a medida que la cámara gira, el jugador giraría solo, y con él el cono del
	# Brazo — que es lo que dejaba de ver el filo justo cuando la cámara te mostraba el agarre.
	_control_yaw_offset = _approach_wall_yaw(_control_yaw_offset, slide_angle, normal, wall_tangent,
			delta)
	_wall_yaw_active = true
	return true

## Ladeo de wall slide: mientras deslizas, la Camera3D hija rota sobre su eje de vista
## `wall_slide_roll_degrees`, con la parte de arriba de la imagen hacia afuera de la pared. Va en la
## hija y no en el rig para que el `look_at` del rig no lo borre. Entra y sale en
## `wall_slide_roll_seconds` con smoothstep. El lado sale de donde queda la pared en pantalla; si la
## pared queda casi de frente se sostiene el ultimo lado, y si cambia de lado el ladeo cruza suave en
## vez de saltar.
func _update_wall_roll(delta: float, player: Player) -> void:
	var sliding := player != null and player.wall_slide.is_sliding
	var seconds := maxf(0.001, tuning.wall_slide_roll_seconds)
	if sliding:
		var across := global_basis.x.dot(player.wall_slide.wall_normal)
		if absf(across) > WALL_ROLL_SIDE_MIN or _wall_roll_side == 0.0:
			# La normal apunta de la pared hacia vos: pared a la derecha = normal hacia la izquierda.
			_wall_roll_side = -signf(across) if not is_zero_approx(across) else 1.0
		if is_zero_approx(_wall_roll_blend):
			_wall_roll_side_smooth = _wall_roll_side
	_wall_roll_blend = move_toward(_wall_roll_blend, 1.0 if sliding else 0.0, delta / seconds)
	_wall_roll_side_smooth = move_toward(_wall_roll_side_smooth, _wall_roll_side, 2.0 * delta / seconds)
	if is_zero_approx(_wall_roll_blend):
		_wall_roll_side = 0.0
	_camera.rotation.z = deg_to_rad(tuning.wall_slide_roll_degrees) * _wall_roll_side_smooth \
			* smoothstep(0.0, 1.0, _wall_roll_blend)

## Vaiven de pisadas: corriendo por la pared, la imagen se MECE de lado a lado
## `wall_slide_step_sway_degrees` al compas del clip de wall run (un ida y vuelta por ciclo = dos
## pisadas, `PlayerAnimationController.wall_run_step_phase`). El pivote es un punto de la imagen:
## `wall_slide_step_pivot` 1 = el borde de ABAJO al centro, que queda quieto mientras arriba va y
## viene; 0 = el centro de la imagen. Para eso la Camera3D hija gira sobre su eje de vista y a la vez
## se corre lo justo para que el pivote no se mueva (rotar alrededor de un eje que pasa por el
## pivote). La altura del pivote sale del encuadre: medio `size` en ortogonal, y en perspectiva la
## mitad del alto visible a la distancia del jugador. Se SUMA al ladeo de pared (y la corrida va en
## su marco ya ladeado) y a la posicion local que dejo el shake de este frame (que la vuelve a cero
## cuando no tiembla). Entra y sale en `wall_slide_roll_seconds`; al dejar de correr se sostiene la
## ultima fase mientras se apaga.
func _update_wall_steps(delta: float, player: Player) -> void:
	var phase := -1.0
	if player != null:
		if _animation_controller == null:
			_animation_controller = player.get_node_or_null(^"AnimationController") \
					as PlayerAnimationController
		if _animation_controller != null:
			phase = _animation_controller.wall_run_step_phase()
	if phase >= 0.0:
		_wall_step_phase = phase
	_wall_step_blend = move_toward(_wall_step_blend, 1.0 if phase >= 0.0 else 0.0,
			delta / maxf(0.001, tuning.wall_slide_roll_seconds))
	if is_zero_approx(_wall_step_blend):
		return
	var cycle := (_wall_step_phase + tuning.wall_slide_step_phase_offset) * TAU
	var angle := deg_to_rad(tuning.wall_slide_step_sway_degrees) * sin(cycle) \
			* smoothstep(0.0, 1.0, _wall_step_blend)
	var half_height := _camera.size * 0.5
	if _camera.projection != Camera3D.PROJECTION_ORTHOGONAL:
		half_height = _camera.global_position.distance_to(target.global_position) \
				* tan(deg_to_rad(_camera.fov) * 0.5)
	var pivot := half_height * tuning.wall_slide_step_pivot
	# Camara en (0, pivote) respecto del pivote; girada `angle` queda en (-sin, cos) * pivote.
	var shift := Vector3(-sin(angle) * pivot, (cos(angle) - 1.0) * pivot, 0.0)
	_camera.position += Basis(Vector3.BACK, _camera.rotation.z) * shift
	_camera.rotation.z += angle

## Un paso del yaw de pared hacia `offset_degrees` grados de apertura sobre la normal del muro. Lo
## comparten el yaw de la cámara y el de control: son el mismo movimiento contra dos ángulos.
func _approach_wall_yaw(current: float, offset_degrees: float, normal: Vector3,
		wall_tangent: Vector3, delta: float) -> float:
	var offset_angle := deg_to_rad(offset_degrees)
	# La cámara se para sobre la normal, corrida a lo largo del muro por el seno del ángulo: en 0 el
	# corrimiento desaparece y queda justo sobre la normal, mirando la pared de frente.
	var camera_dir := (normal * cos(offset_angle)
			- wall_tangent * _wall_side * sin(offset_angle)).normalized()
	var target_offset := wrapf(rad_to_deg(atan2(camera_dir.x, camera_dir.z)) - tuning.center_yaw,
			-180.0, 180.0)
	# Por el camino corto: la diferencia se envuelve antes de interpolar, si no un cruce por ±180
	# manda la cámara a dar la vuelta larga alrededor del jugador.
	var diff := wrapf(target_offset - current, -180.0, 180.0)
	return wrapf(current + diff * clampf(tuning.wall_slide_yaw_damping * delta, 0.0, 1.0),
			-180.0, 180.0)

## Hacia dónde es "adelante" PARA EL STICK, en el plano del suelo. Es el forward de la cámara salvo
## mientras el encuadre de pared se desvía hacia un agarre: ahí se queda en el ángulo del carril, así
## el foco mueve la cámara sin torcer ni el rumbo ni el encare del jugador (ver `_update_wall_yaw`).
## Lo consume PlayerLocomotion.camera_relative.
func control_forward() -> Vector3:
	var yaw := deg_to_rad(tuning.center_yaw + _control_yaw_offset + _event_yaw_delta)
	return -Vector3(sin(yaw), 0.0, cos(yaw))

## Dirección horizontal en la que está parada la cámara respecto al target, según el yaw actual.
func _camera_direction() -> Vector3:
	var yaw := deg_to_rad(tuning.center_yaw + _yaw_offset)
	return Vector3(sin(yaw), 0.0, cos(yaw))

func _update_yaw_offset(delta: float) -> void:
	var input := Input.get_axis("camera_left", "camera_right")
	if tuning.yaw_snap_steps > 0:
		var step := 360.0 / float(tuning.yaw_snap_steps)
		# Al salir de lock-on o wall slide, vuelve a la esquina isometrica mas cercana.
		_yaw_offset = wrapf(snappedf(_yaw_offset, step), -180.0, 180.0)
		if absf(input) <= tuning.input_deadzone:
			_yaw_step_input_held = false
			return
		if not _yaw_step_input_held:
			_yaw_offset = wrapf(_yaw_offset - signf(input) * step, -180.0, 180.0)
			_yaw_step_input_held = true
		return
	if absf(input) > tuning.input_deadzone:
		# wrapf solo mantiene el número acotado (-180..180); la rotación es libre, sin tope.
		_yaw_offset = wrapf(_yaw_offset - input * tuning.yaw_speed * delta, -180.0, 180.0)

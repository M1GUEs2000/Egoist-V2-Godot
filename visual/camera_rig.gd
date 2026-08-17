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
## Shake: `add_trauma(strength)` acumula trauma (0-1) que decae solo; el temblor se aplica a la
## POSICIÓN LOCAL de la Camera3D hija, nunca al rig — `_move_to` lerpea la posición del rig, así que
## un offset ahí se realimentaría en el damping (desviaría la cámara en vez de sacudirla) y el
## `look_at` giraría con el temblor. Ver `_update_shake`.

@export var target: Node3D
@export var tuning: CameraTuning

@onready var _camera: Camera3D = $Camera3D

enum SprintFovPhase { NONE, RESET, OPEN }

var _snapped := false
var _base_fov := 0.0
## Multiplicador visual suavizado. El sprint de gameplay sigue respondiendo inmediatamente.
var _sprint_fov_scale := 1.0
var _sprint_fov_phase := SprintFovPhase.NONE
var _sprint_fov_phase_elapsed := 0.0
var _sprint_fov_phase_from := 1.0
var _sprint_fov_signal_connected := false
var _yaw_offset := 0.0
var _yaw_step_input_held := false
var _vertical_anchor := 0.0
var _vertical_anchor_set := false
var _vertical_overrides: Array[float] = []
var _manual_height_offset := 0.0
var _manual_height_idle_time := 0.0
## Lado del muro hacia el que se corre la cámara en wall slide (-1/+1; 0 = todavía sin rumbo).
var _wall_side := 0.0
## Cuán vertical es el movimiento sobre la pared (0 = lateral, 1 = caída seca → encuadre 2D).
var _wall_vertical_blend := 0.0
## Sacudida pendiente (0-1). Lo suman las fuentes con `add_trauma`, decae solo en `_update_shake`.
var _trauma := 0.0
var _shake_time := 0.0
var _shake_noise: FastNoiseLite

## Separación en el campo de ruido entre los dos ejes del temblor. Sin esto ambos se muestrean
## sobre la misma curva y la cámara tiembla en diagonal en vez de en todas direcciones.
const SHAKE_NOISE_AXIS_OFFSET := 137.0

## Trauma por debajo del cual la sacudida se corta seca. El decaimiento exponencial nunca llega a
## cero solo: sin este piso la cámara queda temblando sub-milímetro para siempre.
const SHAKE_CUTOFF := 0.002

## Rapidez mínima a lo largo del muro para (re)definir el lado del encuadre de wall slide.
const WALL_SIDE_MIN_SPEED := 0.5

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
	if target == null or tuning == null:
		return
	_apply_orthographic_size()
	var player := target as Player
	_connect_sprint_fov_signal(player)
	_update_sprint_fov(delta, player)
	_update_manual_height(delta, player)
	var enemy: EnemyBase = null
	if player != null and player.lock_on.is_locked:
		enemy = player.lock_on.current_target
	if enemy != null:
		_update_locked(delta, enemy)
	else:
		_update_free(delta, player)
	_update_shake(delta)

## El FOV es feedback visual del nivel de sprint, no una propiedad permanente del CameraTuning ni
## de la escena. Entrada y salida tienen tiempos propios; un bloque nuevo durante una cadena abre
## un pulso RESET -> OPEN para que cada impacto vuelva a leerse aunque el sprint ya estuviera pleno.
func _update_sprint_fov(delta: float, player: Player) -> void:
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
		_camera.fov = _base_fov * _sprint_fov_scale
		return
	_sprint_fov_phase = SprintFovPhase.NONE
	if block_boost_active:
		_sprint_fov_scale = target_scale
		_camera.fov = _base_fov * _sprint_fov_scale
		return
	var duration := maxf(0.01, tuning.sprint_fov_impact_seconds \
			if not is_equal_approx(target_scale, 1.0) else tuning.sprint_fov_release_seconds)
	var scale_speed := absf(full_bonus) / duration
	_sprint_fov_scale = target_scale if is_zero_approx(scale_speed) else move_toward(
			_sprint_fov_scale, target_scale, scale_speed * delta)
	_camera.fov = _base_fov * _sprint_fov_scale

func _on_block_boost_activated() -> void:
	_sprint_fov_phase_elapsed = 0.0
	_sprint_fov_phase_from = _sprint_fov_scale
	_sprint_fov_phase = SprintFovPhase.RESET \
			if absf(_sprint_fov_scale - 1.0) > 0.001 else SprintFovPhase.OPEN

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
func _apply_orthographic_size() -> void:
	if _camera.projection == Camera3D.PROJECTION_ORTHOGONAL and tuning.orthographic_size > 0.0:
		_camera.size = tuning.orthographic_size

func _update_free(delta: float, player: Player) -> void:
	if not _update_wall_yaw(delta, player):
		_update_yaw_offset(delta)
	var yaw := tuning.center_yaw + _yaw_offset
	var offset := Basis(Vector3.UP, deg_to_rad(yaw)) \
			* (Basis(Vector3.RIGHT, deg_to_rad(-tuning.pitch)) * Vector3(0.0, 0.0, tuning.distance))
	var follow_point := target.global_position
	follow_point.y = _clamp_vertical(follow_point.y, delta)
	_move_to(follow_point + offset + Vector3.UP * _manual_height_offset, follow_point, delta)

## Encuadra jugador + target: mantiene el yaw libre actual (no orbita a la espalda del jugador)
## y hace zoom in/out según la separación jugador-target, orbitando el punto de mira entre ambos
## (ver `lock_focus_weight`).
func _update_locked(delta: float, enemy: EnemyBase) -> void:
	var separation := enemy.global_position.distance_to(target.global_position)
	var zoom_t := clampf(inverse_lerp(tuning.lock_zoom_near_separation, tuning.lock_zoom_far_separation, separation), 0.0, 1.0)
	var lock_distance := lerpf(tuning.lock_zoom_min_distance, tuning.lock_zoom_max_distance, zoom_t)
	var yaw := tuning.center_yaw + _yaw_offset
	var offset := Basis(Vector3.UP, deg_to_rad(yaw)) \
			* (Basis(Vector3.RIGHT, deg_to_rad(-tuning.pitch)) * Vector3(0.0, 0.0, lock_distance))
	var focus := target.global_position.lerp(enemy.global_position, tuning.lock_focus_weight)
	# El ancla vertical mide SIEMPRE la altura del jugador, nunca la del punto de mira: si se
	# anclara al lerp, un target alto la dejaría arriba y al soltar el lock el jugador quedaría
	# fuera del tope con el ancla ya congelada (la cámara no volvía a bajar nunca).
	focus.y += _clamp_vertical(target.global_position.y, delta) - target.global_position.y
	_move_to(focus + offset + Vector3.UP * _manual_height_offset, focus, delta)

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

func _move_to(desired: Vector3, look_at_point: Vector3, delta: float) -> void:
	if _snapped:
		global_position = global_position.lerp(desired, clampf(tuning.damping * delta, 0.0, 1.0))
	else:
		global_position = desired  # primer frame: sin swoop desde el origen
		_snapped = true
	if global_position.distance_squared_to(look_at_point) > 0.0001:
		look_at(look_at_point, Vector3.UP)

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

## Fuerza el yaw libre para que la camara quede detras del jugador en el sentido opuesto a
## `direction` (lo usa TraversalBlock al activar launch/dash, para que el jugador siempre vea
## hacia donde lo mandan). Solo mueve `_yaw_offset`; `_move_to` interpola la posicion con el
## damping de siempre, no es un teletransporte de camara.
func snap_behind(direction: Vector3) -> void:
	var horizontal := Vector3(-direction.x, 0.0, -direction.z)
	if horizontal.length_squared() < 0.0001 or tuning == null:
		return
	var yaw := rad_to_deg(atan2(horizontal.x, horizontal.z))
	_yaw_offset = wrapf(yaw - tuning.center_yaw, -180.0, 180.0)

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

	var offset_angle := deg_to_rad(lerpf(tuning.wall_slide_yaw_offset,
			tuning.wall_slide_vertical_yaw_offset, _wall_vertical_blend))
	# La cámara se para sobre la normal y se corre hacia -movimiento: queda detrás del recorrido.
	var camera_dir := (normal * cos(offset_angle)
			- wall_tangent * _wall_side * sin(offset_angle)).normalized()
	var target_offset := wrapf(rad_to_deg(atan2(camera_dir.x, camera_dir.z)) - tuning.center_yaw,
			-180.0, 180.0)
	# Por el camino corto: la diferencia se envuelve antes de interpolar, si no un cruce por ±180
	# manda la cámara a dar la vuelta larga alrededor del jugador.
	var diff := wrapf(target_offset - _yaw_offset, -180.0, 180.0)
	_yaw_offset = wrapf(_yaw_offset + diff * clampf(tuning.wall_slide_yaw_damping * delta, 0.0, 1.0),
			-180.0, 180.0)
	return true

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
			_yaw_offset = wrapf(_yaw_offset + signf(input) * step, -180.0, 180.0)
			_yaw_step_input_held = true
		return
	if absf(input) > tuning.input_deadzone:
		# wrapf solo mantiene el número acotado (-180..180); la rotación es libre, sin tope.
		_yaw_offset = wrapf(_yaw_offset + input * tuning.yaw_speed * delta, -180.0, 180.0)

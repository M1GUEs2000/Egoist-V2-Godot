class_name Mover extends Node
## Primitiva vertical universal #2 (ver obsidian/Plan Autoridad Vertical). Desplaza a su dueno por
## la trayectoria de un MoverSettings y, al terminar, puede pedirle un Floater al mismo cuerpo. Es
## hijo de Player y de EnemyBase (se instancia por codigo en su _ready); cada instancia solo mueve a
## SU dueno. La coordinacion de ambos cuerpos vive en el ataque, que emite una solicitud por cuerpo
## (no existe target=BOTH aca).
##
## El cuerpo lo maneja llamando tick(delta) en su bucle de fisica mientras is_moving() (mismo patron
## que el viejo launcher.tick_launch): el Mover fija velocity y hace move_and_slide, asi corta la
## gravedad normal durante el recorrido. Al terminar emite mover_finished(reason) y, si el settings
## pide Floater, lo detona en su propio cuerpo.

## Termino con exito: recorrio la distancia o encontro una condicion habilitada en `stop_on`.
signal mover_finished(reason: int)   # Mover.FinishReason
## Se aborto antes de terminar (stun, muerte, reemplazo, regla del ataque).
signal mover_cancelled(reason: int)  # Mover.CancelReason

## Por que termino el recorrido con exito. Se corresponde con los flags stop_on de MoverSettings.
enum FinishReason {
	DISTANCE,  # recorrio toda la `distance` (tope de seguridad)
	FLOOR,     # toco piso (stop_on FLOOR)
	WALL,      # choco pared (stop_on WALL)
	HIT,       # el duenio recibio un golpe (stop_on HIT)
	BLOCKED,   # la geometria le corto el paso y el recorrido dejo de avanzar (ver _tick_blocked)
}

## Por que se aborto el recorrido antes de completarse.
enum CancelReason {
	STUN,        # el dueno entro en stun
	DEATH,       # el dueno murio
	SUPERSEDED,  # otro Mover del mismo cuerpo lo reemplazo
	ATTACK_RULE, # una regla del ataque lo corto
}

## Fraccion del avance INTENTADO en el frame por debajo de la cual se considera que el recorrido no
## avanza. No es cero puro: un roce contra geometria deja un desplazamiento minusculo que igual es
## estar trabado.
const BLOCKED_PROGRESS_RATIO := 0.1
## Frames consecutivos sin avance que hacen falta para cortar. Mas de uno para no matar un recorrido
## por un solo frame de contacto (un borde, un escalon) del que el cuerpo sale enseguida.
const BLOCKED_FRAMES := 3

var _body: CharacterBody3D  # Player o EnemyBase.
var _floater: Floater       # Floater del mismo cuerpo, para el hang al terminar.
var _hurtbox: Hurtbox       # La fuente comun de impactos recibidos por el duenio.
var _settings: MoverSettings
var _active := false
var _dir := Vector3.UP
var _speed := 0.0
var _traveled := 0.0
var _partial_will_reach := false
var _frame_intent := 0.0    # metros que este frame pretendia avanzar (para detectar el bloqueo)
var _blocked_frames := 0
var _owner_hit_landed := false
var _pending_hit_floater_duration := 0.0
var _pending_hit_floater_fall_scale := 0.0

func setup(body: CharacterBody3D, floater: Floater) -> void:
	_body = body
	_floater = floater
	# Las armas entregan los impactos al Hurtbox. El Mover se engancha aqui para que Stop On Hit
	# sea una regla propia del componente, sin cambios en armas, ataques ni recursos.
	_hurtbox = _body.get_node_or_null("Hurtbox") as Hurtbox
	if _hurtbox != null:
		_hurtbox.hit.connect(_on_owner_hit)

## Arranca el recorrido descrito por `settings`. Un Mover nuevo reemplaza al anterior del mismo
## cuerpo (el que se va emite mover_cancelled(SUPERSEDED)).
func start_mover(settings: MoverSettings) -> void:
	if settings == null:
		return
	if _active:
		_active = false
		mover_cancelled.emit(CancelReason.SUPERSEDED)
	# Un Mover nuevo se lleva la ventana del anterior: cada paso de una secuencia declara la suya
	# y la cierra por su propia condicion, asi que nunca hay dos abiertas a la vez.
	_end_maintain_animation()
	_owner_hit_landed = false
	_pending_hit_floater_duration = 0.0
	_pending_hit_floater_fall_scale = 0.0
	if settings.only_floater:
		_settings = null
		mover_finished.emit(FinishReason.DISTANCE)
		if settings.float_duration > 0.0 and _floater != null:
			if settings.floater_activated_on_hit:
				_pending_hit_floater_duration = settings.float_duration
				_pending_hit_floater_fall_scale = settings.float_fall_scale
			else:
				_floater.start_float(settings.float_duration, settings.float_fall_scale)
		return
	_settings = settings
	# `aimed_direction` la escribe quien dispara el ataque, que es el único que conoce el facing del
	# Player (ver MoverSettings.direction_vector). Sin resolver —un launcher que EnemyBase arma solo—
	# se calcula acá, que alcanza porque UP y DOWN no necesitan facing.
	if settings.aimed_direction.length_squared() > 0.0001:
		_dir = settings.aimed_direction.normalized()
	else:
		_dir = settings.direction_vector(Vector3.ZERO)
	_speed = settings.speed
	_traveled = 0.0
	_frame_intent = 0.0
	_blocked_frames = 0
	_active = true
	# La ventana se abre con el RECORRIDO, no con el clip: el clip del golpe suele terminar mucho
	# antes (el plunge son 0.3 s de tramo sobre ~2 s de caida) y es justo ese hueco el que hay que
	# cubrir para que el esqueleto no se caiga al loop de aire a mitad del viaje.
	if settings.maintain_animation:
		_begin_maintain_animation()

## Aborta el recorrido en curso con una CancelReason. No detona el Floater de `settings`.
func cancel_mover(reason: int) -> void:
	if not _active:
		return
	# El golpe entra por la regla de ataque del duenio. Si este perfil eligio Stop On Hit,
	# termina como condicion propia del Mover y corta tambien la velocidad que dejo en el cuerpo.
	# El bit es el historico 8, por lo que los .tres existentes no requieren migracion.
	if reason == CancelReason.ATTACK_RULE \
			and (_settings.stop_on & MoverSettings.STOP_ON_HIT):
		_body.velocity = Vector3.ZERO
		_finish(FinishReason.HIT)
		return
	_active = false
	_owner_hit_landed = false
	_pending_hit_floater_duration = 0.0
	mover_cancelled.emit(reason)
	_end_maintain_animation()

func _on_owner_hit(_from: Node, _damage: float) -> void:
	if not _active or _settings == null:
		return
	if not (_settings.stop_on & MoverSettings.STOP_ON_HIT):
		return
	_body.velocity = Vector3.ZERO
	_finish(FinishReason.HIT)

## El golpe que viaja con este recorrido CONECTO (el duenio pego, no recibio). Con stop_on HIT
## termina igual que al recibir un golpe. Lo llama el ataque dueno del recorrido: el Hurtbox solo
## avisa los golpes recibidos. Hoy: X cargado aereo de la Espada.
func notify_owner_landed_hit() -> void:
	_owner_hit_landed = true
	_on_owner_hit(null, 0.0)

## Registra que el golpe del duenio conecto (sin cortar el recorrido): habilita el Floater de
## `floater_activated_on_hit` al cerrar el Mover, o lo dispara ya si quedo pendiente tras un
## `only_floater` / Mover corto / `AFTER_MOVER`.
func mark_owner_landed_hit() -> void:
	_owner_hit_landed = true
	if _pending_hit_floater_duration <= 0.0 or _floater == null:
		return
	var duration := _pending_hit_floater_duration
	var fall_scale := _pending_hit_floater_fall_scale
	_pending_hit_floater_duration = 0.0
	if _body != null and _body.has_method("request_float"):
		_body.call("request_float", duration, fall_scale)
	else:
		_floater.start_float(duration, fall_scale)

## Descarta un Floater pendiente de `floater_activated_on_hit` cuando la ventana de dano o la rutina
## cerraron sin conectar, para que un whiff no herede float al golpe siguiente.
func clear_pending_hit_floater() -> void:
	_pending_hit_floater_duration = 0.0

func is_moving() -> bool:
	return _active

## Reorienta el recorrido en curso sin reiniciarlo: velocidad y distancia recorrida se conservan. Lo
## usa el tracking del X cargado aereo de la Espada, que persigue al objetivo mientras viaja.
func steer(direction: Vector3) -> void:
	if _active and direction.length_squared() > 0.0001:
		_dir = direction.normalized()

## Termina el recorrido en curso como si hubiera cumplido su distancia (Floater final incluido). Lo
## usa el tracking de los combos al llegar al objetivo.
func arrive() -> void:
	if _active:
		_finish(FinishReason.DISTANCE)

## True mientras este recorrido sostenga la pose del golpe (ver la seccion maintain_animation). Lo
## consulta el arma para saber que el golpe sigue vivo VISUALMENTE aunque su ventana de dano haya
## cerrado, y no apagarle la estela a mitad del viaje.
func maintains_animation() -> bool:
	return _active and _settings != null and _settings.maintain_animation

func is_total() -> bool:
	return _active and _settings != null and _settings.mode == MoverSettings.Mode.TOTAL

func is_partial() -> bool:
	return _active and not is_total()

## Fraccion (0..1) del movimiento horizontal propio que el cuerpo conserva mientras corre un
## recorrido PARTIAL (`MoverSettings.partial_keep_movement_percent`). Fuera de PARTIAL, 1.
func partial_movement_keep() -> float:
	if not is_partial():
		return 1.0
	return clampf(_settings.partial_keep_movement_percent, 0.0, 100.0) * 0.01

func blocks_jump() -> bool:
	return is_partial() and _dir.y < -0.0001

## Un frame de recorrido. Lo llama el cuerpo mientras is_moving(). Acelera (accel puede ser 0),
## avanza por `_dir` a la velocidad del frame (recortada para clavar la distancia exacta), y corta
## si cumplio la distancia o toco una condicion de `stop_on`. HIT entra por cancel_mover(), que es
## la ruta comun por la que el duenio procesa un golpe recibido.
func tick(delta: float) -> void:
	if not _active or _body == null or delta <= 0.0:
		return
	var frame_speed := _prepare_step(delta)
	var before := _body.global_position
	_body.velocity = _dir * frame_speed
	World.move_and_slide(_body)
	var progress := maxf(0.0, (_body.global_position - before).dot(_dir))
	_traveled += progress
	if _partial_will_reach or _traveled >= _settings.distance:
		_finish(FinishReason.DISTANCE)
		return
	if (_settings.stop_on & MoverSettings.STOP_ON_FLOOR) and _body.is_on_floor():
		_finish(FinishReason.FLOOR)
		return
	if (_settings.stop_on & MoverSettings.STOP_ON_WALL) and _body.is_on_wall():
		_finish(FinishReason.WALL)
		return
	_tick_blocked(progress)

## Paso parcial para el Player: el Mover decide solo Y y el cuerpo conserva su propio
## move_and_slide, contactos y velocidad horizontal. Se usa para plunge/hop, nunca para trayectorias
## diagonales ni horizontales.
func apply_partial_vertical(delta: float, current_vertical_velocity: float) -> float:
	if not is_partial() or delta <= 0.0:
		return current_vertical_velocity
	var frame_speed := _prepare_step(delta)
	return _dir.y * frame_speed

## Devuelve true si el recorrido termino este frame: en PARTIAL la vertical vive en el cuerpo, asi
## que es el cuerpo quien la corta (ver _finish).
func finish_partial_vertical(before: Vector3) -> bool:
	if not is_partial() or _body == null:
		return false
	var progress := maxf(0.0, (_body.global_position - before).dot(_dir))
	_traveled += progress
	if _partial_will_reach or _traveled >= _settings.distance:
		_finish(FinishReason.DISTANCE)
		return true
	if (_settings.stop_on & MoverSettings.STOP_ON_FLOOR) and _body.is_on_floor():
		_finish(FinishReason.FLOOR)
		return true
	if (_settings.stop_on & MoverSettings.STOP_ON_WALL) and _body.is_on_wall():
		_finish(FinishReason.WALL)
		return true
	_tick_blocked(progress)
	return not _active

## Corta el recorrido cuando la geometria le tapa el paso. `distance` es el unico tope de un perfil
## que solo declara STOP_ON_DISTANCE, y mide metros RECORRIDOS: contra un techo el cuerpo no avanza,
## la cuenta no sube nunca y el recorrido no termina jamas. En el Player eso congela el frame entero
## (un Mover TOTAL hace `return` en _physics_process), que es como se veia el bug: un launcher contra
## un techo dejaba al player pasmado hasta que otra autoridad lo rescataba. El techo no es un caso
## aparte de pared o piso: cualquier obstaculo que anule el avance cierra el recorrido igual.
func _tick_blocked(progress: float) -> void:
	if progress >= _frame_intent * BLOCKED_PROGRESS_RATIO:
		_blocked_frames = 0
		return
	_blocked_frames += 1
	if _blocked_frames < BLOCKED_FRAMES:
		return
	# Solo en TOTAL, que es donde el Mover es dueno de `velocity`: en PARTIAL la horizontal es del
	# Player y pisarla le robaria el frame.
	if is_total():
		_body.velocity = Vector3.ZERO
	_finish(FinishReason.BLOCKED)

func _prepare_step(delta: float) -> float:
	_speed += _settings.acceleration * delta
	if _speed < 0.0:
		_speed = 0.0
	var remaining := maxf(0.0, _settings.distance - _traveled)
	var frame_speed := _speed
	_partial_will_reach = frame_speed * delta >= remaining
	if _partial_will_reach:
		frame_speed = remaining / delta
	_frame_intent = frame_speed * delta
	return frame_speed

func _finish(reason: int) -> void:
	_active = false
	# El recorrido termina EN SECO. El ultimo frame deja en el cuerpo la velocidad del viaje (hasta
	# `speed` entera, segun cuanto recorte el clamp de distancia), y el Floater de abajo la escala en
	# vez de frenarla: con fall_scale 0.3 una subida a 20 m/s seguia trepando metros de mas, y "a
	# veces" porque ese resto cambia frame a frame. En TOTAL la velocidad es del Mover y se corta
	# aca; en PARTIAL la vertical es del Player y la corta el, con el true de finish_partial_vertical.
	if _settings.mode == MoverSettings.Mode.TOTAL:
		_body.velocity = Vector3.ZERO
	mover_finished.emit(reason)
	if _settings.float_duration > 0.0 and _floater != null:
		if not _settings.floater_activated_on_hit or _owner_hit_landed:
			_floater.start_float(_settings.float_duration, _settings.float_fall_scale)
		else:
			_pending_hit_floater_duration = _settings.float_duration
			_pending_hit_floater_fall_scale = _settings.float_fall_scale
	_end_maintain_animation()

# ---- maintain_animation ----
#
# El Mover es dueno de la VENTANA, no de la pose: la abre al arrancar el recorrido y la cierra al
# terminar por cualquier razon (piso, distancia, pared, golpe, cancelacion). Quien congela el
# esqueleto es el AnimationController del duenio, que es el unico que sabe cuando termino el clip
# del golpe y cual era su ultimo frame visible.
#
# Un cuerpo sin estos hooks (los enemigos, que no tienen la cascada de capas del Player)
# simplemente no participa: `maintain_animation` es tuning del Mover del Player.

func _begin_maintain_animation() -> void:
	if _body.has_method("begin_maintain_animation"):
		_body.call("begin_maintain_animation")

func _end_maintain_animation() -> void:
	if _body.has_method("end_maintain_animation"):
		_body.call("end_maintain_animation")

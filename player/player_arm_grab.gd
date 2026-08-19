class_name PlayerArmGrab extends Node
## Agarre del Brazo: el jugador queda sostenido por un punto del mundo hasta que sale. Se instancia
## por codigo en Player._ready, como Floater/Mover/Pusher.
##
## Es autoridad TOTAL sobre el cuerpo mientras dura, igual que el Pusher: Player._physics_process
## corta antes de locomocion, gravedad, wall slide y momentum. Por eso el agarre no pelea con ningun
## otro sistema — simplemente los suspende. Como mueve `global_position` a mano (no `move_and_slide`),
## tampoco colisiona: el recorrido tiene que estar libre, igual que el de un Mover.
##
## Dos formas, un solo motor:
## - HANG: quieto en un punto (ArmGrabPoint, el cilindro de pared).
## - ORBIT: girando alrededor del eje de un tubo. Con presupuesto de angulo infinito son las vueltas
##   de gimnasta (ArmSpinBar); con presupuesto fijo es la curva que te escupe sola (ArmCurvePrism).
##
## Salidas: saltar (HANG y el spin) o automatica al terminar el angulo (la curva). Saltar desde un
## agarre rinde el salto de piso completo (ver Player.jump_from_support), pero conserva los recursos
## aereos que el jugador tenia al engancharse.

## Se agarro / se solto. `point` es el nodo involucrado (util para VFX o HUD mas adelante).
signal grabbed(point: Node3D)
signal released(point: Node3D)

enum Mode { NONE, HANG, ORBIT }
## Como termina la sujecion: por salto del jugador, o sola al agotar el angulo (la curva blanca).
enum Exit { JUMP, AUTO }

var _mode := Mode.NONE
var _point: Node3D
var _exit := Exit.JUMP

# --- HANG ---
var _anchor := Vector3.ZERO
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
## Frenado del giro (solo el tubo negro, ver spin). 0 = el giro no pierde intensidad.
var _spin_halflife := 0.0
## Radianes que faltan de las vueltas GARANTIZADAS: mientras queden, el giro no baja de
## `_spin_floor_speed` por mucho que decaiga.
var _min_angle_left := 0.0
var _spin_floor_speed := 0.0
## Radianes que faltan de la primera vuelta: durante ella el stick no puede alterar el columpio.
var _input_lock_angle_left := 0.0
## Aceleracion de PENDULO (rad/s^2): la gravedad tirando del cuerpo colgado. Solo entra una vez
## cumplidas las vueltas garantizadas — antes frenaria la primera subida.
var _pendulum_accel := 0.0
## Cuanto acelera o frena el stick el giro (rad/s^2). Es el bombeo del jugador.
var _steer_accel := 0.0
## Techo de velocidad del giro (rad/s): ni el bombeo ni la caida lo superan.
var _spin_max_speed := 0.0
## Velocidad del giro al engancharse. La salida por la tangente se escala contra ella: si dejaste
## que el giro se apague, ya no queda impulso que llevarse.
var _spin_reference_speed := 0.0

var _player: Player

func setup(player: Player) -> void:
	_player = player

func is_grabbing() -> bool:
	return _mode != Mode.NONE

func is_orbiting() -> bool:
	return _mode == Mode.ORBIT

## Cuelga al jugador quieto en `anchor` (posicion global ya resuelta por el punto). `outward` es
## hacia donde lo despide el salto de salida. `max_duration` 0 = colgado indefinido.
func hang(point: Node3D, anchor: Vector3, outward: Vector3, snap_duration: float,
		max_duration: float) -> void:
	if _player == null:
		return
	_begin(point, Mode.HANG, Exit.JUMP)
	_anchor = anchor
	_outward = outward
	_snap_from = _player.global_position
	_snap_elapsed = 0.0
	_snap_duration = maxf(0.0, snap_duration)
	_expires_at = World.now() + max_duration if max_duration > 0.0 else INF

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
	_radius = maxf(0.05, radius)
	_angular_speed = angular_speed
	_angle_budget = angle_budget
	_exit_speed = exit_speed
	_spin_halflife = 0.0
	_min_angle_left = 0.0
	_spin_floor_speed = 0.0
	_input_lock_angle_left = 0.0
	_pendulum_accel = 0.0
	_steer_accel = 0.0
	_spin_max_speed = 0.0
	_spin_reference_speed = 0.0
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

## Vueltas del tubo negro: la orbita se vuelve un COLUMPIO. Tres fuerzas sobre la misma velocidad
## angular: el rozamiento (`halflife`, vida media), la gravedad tirando del cuerpo (`pendulum_accel`)
## y el bombeo del jugador (`steer_accel`, el stick). El giro se apaga solo y termina colgando del
## punto mas bajo, de donde se sale saltando — o se vuelve a levantar bombeando.
##
## `min_angle` son las vueltas garantizadas: mientras queden radianes de esa cuota el giro no baja de
## `floor_speed` y la gravedad no lo frena, asi que agarrarse siempre rinde el mismo minimo de
## vueltas por lento que llegues.
func spin(point: Node3D, axis: Vector3, center: Vector3, radius: float, angular_speed: float,
		exit_speed: float, min_angle: float, halflife: float, floor_speed: float,
		pendulum_accel: float, steer_accel: float, max_speed: float) -> void:
	orbit(point, axis, center, radius, angular_speed, INF, exit_speed, Exit.JUMP)
	if _mode != Mode.ORBIT:
		return
	_min_angle_left = maxf(0.0, min_angle)
	_spin_halflife = maxf(0.0, halflife)
	_spin_floor_speed = maxf(0.0, floor_speed)
	_input_lock_angle_left = TAU
	_pendulum_accel = maxf(0.0, pendulum_accel)
	_steer_accel = maxf(0.0, steer_accel)
	_spin_max_speed = maxf(0.0, max_speed)
	_spin_reference_speed = absf(angular_speed)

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
	_player.cancel_jump_arc()
	_player.floater.cancel_float()
	_player.dash.cancel()
	_player.bump_velocity = Vector3.ZERO
	_player.vertical_velocity = 0.0
	_player.velocity = Vector3.ZERO
	grabbed.emit(point)

## Corre en lugar de TODO el resto del ciclo fisico (ver Player._physics_process): nada de gravedad,
## locomocion ni momentum mientras dure.
func tick(delta: float) -> void:
	if _mode == Mode.NONE:
		return
	if not is_instance_valid(_point):
		release()
		return
	_player.velocity = Vector3.ZERO
	_player.vertical_velocity = 0.0
	if _mode == Mode.HANG:
		_tick_hang(delta)
		return
	_tick_orbit(delta)

func _tick_hang(delta: float) -> void:
	if World.now() >= _expires_at:
		release()
		return
	_snap_elapsed += delta
	var target := _anchor
	if _snap_duration > 0.0 and _snap_elapsed < _snap_duration:
		target = _snap_from.lerp(_anchor, _snap_elapsed / _snap_duration)
	_player.global_position = target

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
	if _spin_halflife > 0.0:
		_apply_swing_dynamics(delta)
	var step := _angular_speed * delta
	if _angle_budget < INF:
		if absf(step) >= _angle_budget:
			step = signf(step) * _angle_budget
		_angle_budget -= absf(step)
	_angle += step
	_min_angle_left = maxf(0.0, _min_angle_left - absf(step))
	_input_lock_angle_left = maxf(0.0, _input_lock_angle_left - absf(step))
	_player.global_position = _orbit_position()
	if _angle_budget <= 0.0:
		_release_along_tangent()

## Las tres fuerzas del columpio, todas sobre la misma velocidad angular:
##
## - **Rozamiento**: exponencial por vida media, igual que el drenaje del wall slide (nunca corta
##   seco y no depende del framerate).
## - **Gravedad**: la componente de "abajo" a lo largo de la tangente. Sola hace lo que hace un
##   pendulo — frena la subida, acelera la bajada y termina dejando al jugador colgando del punto
##   mas bajo. No entra hasta cumplir las vueltas garantizadas.
## - **Stick**: la componente del input a lo largo de la MISMA tangente. Empujar hacia donde vas
##   bombea el giro; empujar al reves lo frena, y si insistis lo da vuelta. Es la unica forma de
##   volver a levantar un columpio que ya se apago.
##
## Que gravedad y stick se midan igual (proyeccion sobre la tangente) es lo que hace que bombear se
## sienta como un columpio de verdad y no como un acelerador.
func _apply_swing_dynamics(delta: float) -> void:
	_angular_speed *= pow(0.5, delta / _spin_halflife)
	var tangent := -_u * sin(_angle) + _v * cos(_angle)
	if _min_angle_left <= 0.0 and _pendulum_accel > 0.0:
		_angular_speed += _pendulum_accel * Vector3.DOWN.dot(tangent) * delta
	if _input_lock_angle_left <= 0.0 and _steer_accel > 0.0:
		var aim := _player.locomotion.camera_relative(_player.locomotion.read_move_input())
		if aim.length_squared() > 0.0001:
			_angular_speed += _steer_accel * aim.normalized().dot(tangent) * delta
	if _spin_max_speed > 0.0:
		_angular_speed = clampf(_angular_speed, -_spin_max_speed, _spin_max_speed)
	# El piso solo sostiene las vueltas garantizadas, y respeta el sentido en el que se este girando
	# (con el stick al reves el giro puede haberse dado vuelta).
	if _min_angle_left > 0.0 and absf(_angular_speed) < _spin_floor_speed:
		var direction := signf(_angular_speed) if absf(_angular_speed) > 0.0001 else 1.0
		_angular_speed = direction * _spin_floor_speed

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
	release()
	if tangent == Vector3.ZERO or _exit_speed <= 0.0:
		return
	# Lo que queda de impulso: si dejaste que el columpio se apague, la tangente ya no rinde. Con el
	# giro entero (o mas rapido por bombeo) rinde la velocidad de salida completa.
	var intensity := 1.0
	if _spin_reference_speed > 0.0:
		intensity = clampf(absf(_angular_speed) / _spin_reference_speed, 0.0, 1.0)
	var exit_velocity := tangent * _exit_speed * intensity
	_player.bump_velocity = Vector3(exit_velocity.x, 0.0, exit_velocity.z)
	_player.vertical_velocity = exit_velocity.y

## Suelta sin darle nada al jugador: la vertical queda en 0 y cae. La usan el vencimiento del
## cuelgue y cualquier cancelacion externa (stun, respawn).
func release() -> void:
	if _mode == Mode.NONE:
		return
	var point := _point
	_mode = Mode.NONE
	_point = null
	_angle_budget = INF
	released.emit(point)

## Salida por dash: solo desde el CUELGUE. Girando (spin o curva) el dash esta prohibido — el tubo
## es dueño del recorrido hasta que termina, asi que devuelve false y el dodge se descarta.
## Al soltarse, los recursos aereos quedan exactamente como estaban antes del agarre.
func release_into_dash() -> bool:
	if _mode != Mode.HANG:
		return false
	release()
	return true

## Salida por salto (cuelgue y spin; la curva sale sola y devuelve false). Conserva los recursos
## aereos que el jugador tenia al engancharse.
##
## Son dos saltos distintos porque son dos fantasias distintas:
## - CUELGUE: rebote de wall jump a potencia PLENA hacia afuera del apoyo (ver
##   PlayerWallSlide.launch_from_support). Estas pegado a la pared, salis como si la rebotaras.
## - SPIN: la vuelta ya te dio la direccion, asi que se conserva la tangente como momentum y encima
##   sale el salto de piso completo (Player.jump_from_support).
func release_into_jump() -> bool:
	if _mode == Mode.NONE or _exit == Exit.AUTO:
		return false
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

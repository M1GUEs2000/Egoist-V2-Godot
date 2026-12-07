class_name PlayerFloorSlide extends Node
## Deslizamiento de suelo por plataforma. Se engancha al pisar una plataforma que tenga un
## nodo FloorSlideSurface (con su FloorSlideTuning) llevando suficiente velocidad. En plataforma
## plana es hielo (baja friccion, poco control segun steer_control); si esta inclinada empuja
## cuesta abajo como un tobogan. Modulo inyectable hermano de PlayerWallSlide: mismo contrato
## setup(body) y mismas dos fases (apply_slide_velocity antes de move_and_slide, update_after_move
## despues). Mientras desliza el modulo es el dueño del horizontal del jugador.
##
## Tiene DOS vias de entrada, con la misma maquinaria:
## 1. Por plataforma — pisar una FloorSlideSurface con su .tres (hielo / tobogan).
## 2. Por exceso de velocidad (`momentum_tuning`) — el REGULADOR: si el jugador toca suelo por
##    encima de `PlayerTuning.momentum_slide_enter_speed`, patina hasta volver a `move_speed` en vez
##    de frenar de golpe (el `min_enter_speed` de momentum_tuning no se lee).
##    Es lo que evita salir disparado tras encadenar impulsos. Solo actua en suelo: en el aire no
##    interviene, y se re-engancha cada vez que se toca piso arriba del umbral.
## 3. Por pendiente (`slope_tuning`) — tocar suelo mas empinado que `min_slope_angle` (lo que antes
##    no te sostenia y solo caias). Desliza POR EL PLANO de la ladera acelerando cuesta abajo hasta
##    `max_speed`, y al llegar a suelo pisable le pasa la velocidad al regulador. Saltar ahi es el
##    Wall Bounce contra la pendiente (Player._on_jump -> PlayerWallSlide.try_slope_bounce).

## Tuning del slide por exceso de velocidad. Se usa cuando NO hay FloorSlideSurface bajo los pies.
## Null = sin regulador (el exceso solo se drena por momentum_bleed_*).
@export var momentum_tuning: FloorSlideTuning
## Tuning del slide por pendiente (ver via 3). Null = las pendientes empinadas se caen como antes.
@export var slope_tuning: FloorSlideTuning

## Presion contra la ladera (m/s) mientras se desliza: sin ella la velocidad queda paralela al plano
## y cualquier bache del terreno despega el contacto. Es plomeria, no feel: por eso no es knob.
const SLOPE_PRESS_SPEED := 3.0
## Coyote del contacto con la ladera (s): el relieve del terreno te separa un pelo en cada bache y
## el slide no puede titilar ni volcar el momentum por eso.
const SLOPE_RELEASE_GRACE := 0.12
## Alcance del snap a la ladera (m, a lo largo de -normal). Con el terreno curvando hacia abajo y a
## 35 m/s el cuerpo sale despedido del plano; esto lo devuelve si la ladera sigue ahi debajo.
const SLOPE_SNAP_DISTANCE := 1.0
## Por encima de esto (|normal.y| <= 0.2) la superficie es pared: es del wall slide, no de aca.
const WALL_NORMAL_Y := 0.2

var is_sliding := false
## True mientras el slide activo es el de pendiente (via 3). Implica `is_sliding`.
var is_slope_sliding := false
## Normal de la ladera que se esta deslizando (3D). ZERO sin slide de pendiente.
var slope_normal := Vector3.ZERO

var _body: Player
var _tuning: FloorSlideTuning
var _slide_velocity := Vector3.ZERO
var _floor_normal := Vector3.UP
## True cuando el slide activo entro por exceso de velocidad y no por plataforma. Solo este corta
## al volver a move_speed: el de plataforma sigue mientras la plataforma este abajo.
var _is_momentum_slide := false
var _slope_grace_until := -999.0
## Wall Bounce pedido sobre la ladera: cuando sale (World.real_now). < 0 = ninguno. Mientras espera
## seguis deslizando pegado: la pausa del rebote es el slide mismo, no un despegue.
var _bounce_at := -1.0
## True mientras se sigue deslizando en piso pisable DESPUES de bajar una ladera: el llano no te
## devuelve a correr, mantenes el desliz hasta frenar a move_speed con `flat_friction`.
var _is_runout := false
var _smoke: SmokeStylizedVFX

func setup(body: Player) -> void:
	_body = body
	_smoke = body.get_node_or_null("SlopeSlideSmoke") as SmokeStylizedVFX

## Antes de move_and_slide: mientras desliza integra pendiente + steering + friccion y devuelve
## la velocidad horizontal a usar este frame (reemplaza al horizontal normal). Si no desliza,
## deja pasar el horizontal sin tocar.
func apply_slide_velocity(horizontal_velocity: Vector3, input_dir: Vector3, delta: float) -> Vector3:
	if _body == null or not is_sliding or _tuning == null:
		return horizontal_velocity
	if is_slope_sliding:
		if _bounce_at >= 0.0 and World.real_now() >= _bounce_at:
			return _fire_bounce()
		return _tick_slope(input_dir, delta)
	if _is_runout:
		return _tick_runout(input_dir, delta)

	# Pendiente: la componente horizontal de la normal apunta cuesta arriba, asi que -ella es
	# cuesta abajo. En plataforma plana la normal es vertical y esto se anula solo.
	var downhill := Vector3(_floor_normal.x, 0.0, _floor_normal.z)
	if downhill.length_squared() > 0.0001:
		_slide_velocity += downhill.normalized() * _tuning.slope_accel * delta

	# Volante: el input arrastra el slide hacia move_speed en su direccion, escalado por
	# steer_control (0 = el input no pesa nada = hielo puro).
	if input_dir.length_squared() > 0.0001 and _tuning.steer_control > 0.0:
		var drive := input_dir.normalized() * _body.tuning.move_speed
		_slide_velocity = _slide_velocity.move_toward(
				drive, _tuning.steer_accel * _tuning.steer_control * delta)

	_slide_velocity = _slide_velocity.move_toward(Vector3.ZERO, _tuning.friction * delta)
	_slide_velocity = _slide_velocity.limit_length(_tuning.max_speed)
	_slide_velocity.y = 0.0
	return _slide_velocity

## Velocidad a partir de la cual el regulador engancha en suelo comun. INF sin regulador. Es el
## techo del rol al aterrizar (PlayerLandingRoll): por encima manda el slide.
func momentum_enter_speed() -> float:
	return _body.tuning.momentum_slide_enter_speed if momentum_tuning != null else INF

## Despues de move_and_slide: engancha/desengancha segun el suelo real bajo el jugador.
func update_after_move(horizontal_velocity: Vector3, _input_dir: Vector3) -> void:
	if _body == null:
		return
	# Via 3 primero: una ladera empinada NO es piso para el motor (is_on_floor da false), asi que
	# tiene que resolverse antes de que el corte por "no hay piso" la mate.
	if _update_slope():
		return
	if _is_runout:
		_update_runout()
		return
	if not _body.is_on_floor():
		_end_slide(true)
		return
	# La plataforma manda sobre el regulador: si hay superficie, desliza con SU tuning.
	var surface := _surface_under_floor()
	var surface_tuning: FloorSlideTuning = surface.tuning if surface != null else null
	var tuning_here: FloorSlideTuning = surface_tuning if surface_tuning != null else momentum_tuning
	if tuning_here == null:
		_end_slide(true)
		return

	_tuning = tuning_here
	_floor_normal = _body.get_floor_normal()

	if is_sliding:
		# Fin del regulador: ya devolvio al jugador a su velocidad de correr, suelta el horizontal.
		# carry=false porque no queda exceso que volcar — set_momentum(0) es lo mismo que cortar.
		if _is_momentum_slide and _slide_velocity.length() <= _momentum_exit_speed():
			_end_slide(false)
		return

	var speed := Vector2(horizontal_velocity.x, horizontal_velocity.z).length()
	if speed < _enter_speed(_tuning):
		return
	_slide_velocity = Vector3(horizontal_velocity.x, 0.0, horizontal_velocity.z)
	_is_momentum_slide = surface_tuning == null
	if _is_momentum_slide:
		# El slide pasa a ser dueño del horizontal: si el exceso siguiera vivo en bump_velocity,
		# se sumaria encima del slide Y drenaria en paralelo (dos frenos sobre la misma velocidad,
		# el bug que ya tuvo el wall slide). El excedente vuelve al salir, via _end_slide/jump.
		_body.bump_velocity = Vector3.ZERO
	is_sliding = true

## Engancha el regulador con una velocidad dada en vez de leerla del horizontal del Player. Lo usa
## el landing roll al terminar: el rol pisa el horizontal cada frame con el suyo, asi que
## `update_after_move` nunca ve esa velocidad. Mismo umbral que la via normal
## (`momentum_slide_enter_speed`); por debajo no engancha y se sale corriendo como siempre.
func engage_momentum(velocity: Vector3) -> bool:
	if is_sliding or momentum_tuning == null or _body == null or not _body.is_on_floor():
		return false
	var planar := Vector3(velocity.x, 0.0, velocity.z)
	if planar.length() < _enter_speed(momentum_tuning):
		return false
	_tuning = momentum_tuning
	_floor_normal = _body.get_floor_normal()
	_slide_velocity = planar
	_is_momentum_slide = true
	# Mismo motivo que en update_after_move: el slide es dueño del horizontal.
	_body.bump_velocity = Vector3.ZERO
	is_sliding = true
	return true

## Salto desde el slide: conserva jump_momentum_keep del slide como momentum en el aire. Lo
## llama Player._on_jump cuando el jugador salta estando en slide.
func launch_into_jump() -> void:
	if is_sliding and _tuning != null:
		_body.set_momentum(_slide_velocity * _tuning.jump_momentum_keep)
	cancel()

## Fin natural del slide (se acabo la plataforma o despego sin saltar): vuelca el EXCESO sobre
## move_speed como momentum para no frenar de golpe. cancel() directo (los cortes externos por
## stun/dash/launch/bump) no arrastra momentum: esos setean el suyo.
func _end_slide(carry: bool) -> void:
	if is_sliding and carry and _tuning != null:
		var excess := _slide_velocity.length() - _body.tuning.move_speed
		if excess > 0.0:
			_body.set_momentum(_slide_velocity.normalized() * excess)
	cancel()

func cancel() -> void:
	is_sliding = false
	is_slope_sliding = false
	slope_normal = Vector3.ZERO
	_slope_grace_until = -999.0
	_bounce_at = -1.0
	_is_runout = false
	_set_smoke(false)
	_is_momentum_slide = false
	_slide_velocity = Vector3.ZERO
	_tuning = null
	_floor_normal = Vector3.UP

## Velocidad a la que el regulador suelta el horizontal. Normalmente es `move_speed` (te devolvio
## a correr normal), pero si el umbral de entrada quedo POR DEBAJO de move_speed manda el umbral:
## si no, el slide engancharia y se cortaria en el frame siguiente por estar ya bajo move_speed,
## que se ve exactamente igual que no entrar nunca. El margen evita reenganchar el mismo frame.
func _momentum_exit_speed() -> float:
	return minf(_body.tuning.move_speed, _enter_speed(_tuning) * 0.98)

## Umbral de entrada de un tuning: el regulador lo lee de PlayerTuning; plataformas y pendiente,
## del min_enter_speed de su propio FloorSlideTuning.
func _enter_speed(tuning: FloorSlideTuning) -> float:
	if tuning == momentum_tuning:
		return _body.tuning.momentum_slide_enter_speed
	return tuning.min_enter_speed

func _surface_under_floor() -> FloorSlideSurface:
	for index in range(_body.get_slide_collision_count()):
		var collision := _body.get_slide_collision(index)
		if collision == null:
			continue
		if collision.get_normal().y <= 0.5:  # solo colisiones de suelo, no paredes
			continue
		var collider := collision.get_collider()
		if collider == null:
			continue
		for child in (collider as Node).get_children():
			if child is FloorSlideSurface:
				return child
	return null

## True si el slide de pendiente (ladera o su desliz en el llano) manda el encare.
func controls_facing() -> bool:
	return is_slope_sliding or _is_runout

## Rumbo horizontal del slide de pendiente, para el encare. ZERO sin slide de pendiente o quieto.
func slope_direction() -> Vector3:
	if not controls_facing():
		return Vector3.ZERO
	var flat := Vector3(_slide_velocity.x, 0.0, _slide_velocity.z)
	return flat.normalized() if flat.length_squared() > 0.0001 else Vector3.ZERO

## Via 3, despues del move. Devuelve true si el frame lo resolvio la pendiente (el resto de
## update_after_move no corre). Engancha con contacto real, sostiene durante el coyote y, al
## acabarse la ladera, le pasa la velocidad al regulador (piso) o la vuelca como momentum (aire).
func _update_slope() -> bool:
	if slope_tuning == null:
		return false
	# El rebote es del muro: durante su pausa y su lock la ladera no te vuelve a agarrar, o el
	# slide pisaria la salida del Wall Bounce el mismo frame en que la arma.
	var wall := _body.wall_slide
	if wall.state != PlayerWallSlide.State.NONE or wall.blocks_move_input():
		if is_slope_sliding:
			cancel()
		return false
	var normal := _slope_contact_normal()
	if normal == Vector3.ZERO and is_slope_sliding:
		normal = _snap_to_slope()
	if normal != Vector3.ZERO:
		if not is_slope_sliding:
			_begin_slope(normal)
		# Reproyecta sobre la ladera ACTUAL conservando la rapidez: el terreno curva y la velocidad
		# del plano viejo se clavaria contra el nuevo (o se despegaria de el).
		var speed := _slide_velocity.length()
		var along := _slide_velocity.slide(normal)
		_slide_velocity = along.normalized() * speed if along.length_squared() > 0.0001 else Vector3.ZERO
		slope_normal = normal
		_slope_grace_until = World.real_now() + SLOPE_RELEASE_GRACE
		_set_smoke(true)
		_place_smoke()
		return true
	if not is_slope_sliding:
		return false
	# Se acabo la ladera con el rebote pedido: sale YA (en el proximo tick), no se pierde el salto
	# por haberlo apretado justo antes del final.
	if _bounce_at >= 0.0:
		_bounce_at = minf(_bounce_at, World.real_now())
		return true
	if not _body.is_on_floor() and World.real_now() < _slope_grace_until:
		return true
	_finish_slope()
	return not is_sliding  # pasado al regulador: el resto del update ya no tiene nada que decidir

## Entra a la pendiente. Arranca con la velocidad de llegada proyectada sobre la ladera, CON la
## caida: caer sobre una pendiente ya te pone a deslizar con lo que traias. El slide pasa a ser
## dueño de todo el movimiento, asi que el momentum suelto se absorbe (si no, se sumaria encima y
## drenaria en paralelo — el mismo bug que ya tuvo el regulador).
func _begin_slope(normal: Vector3) -> void:
	var arrival := _body.approach_velocity
	if is_sliding:
		arrival = _slide_velocity  # venias en el regulador/hielo: sigue esa velocidad, no la del motor
	_slide_velocity = arrival.slide(normal).limit_length(slope_tuning.max_speed)
	_body.bump_velocity = Vector3.ZERO
	_tuning = slope_tuning
	_is_momentum_slide = false
	_is_runout = false  # del llano a otra ladera: vuelve a mandar la pendiente
	is_slope_sliding = true
	is_sliding = true

## Tick de la pendiente, antes del move. Acelera cuesta abajo (mas cuanto mas empinada), deja que el
## stick corra el slide de costado sin poder frenarlo ni subirlo, y entrega la velocidad 3D: la
## vertical va a `vertical_velocity`, la horizontal se devuelve. La presion contra la ladera sostiene
## el contacto.
func _tick_slope(input_dir: Vector3, delta: float) -> Vector3:
	var n := slope_normal
	var downhill := Vector3.DOWN.slide(n)
	if downhill.length_squared() > 0.0001:
		downhill = downhill.normalized()
		var steepness := sqrt(maxf(0.0, 1.0 - n.y * n.y))  # seno de la inclinacion
		_slide_velocity += downhill * _tuning.slope_accel * steepness * delta
		# Volante: solo la componente de costado. Lo que el stick pide cuesta arriba o abajo no
		# cuenta — la ladera manda la rapidez, el jugador elige la linea.
		var across := input_dir.slide(n)
		across -= downhill * across.dot(downhill)
		if across.length_squared() > 0.0001 and _tuning.steer_control > 0.0:
			var down_part := downhill * _slide_velocity.dot(downhill)
			var side := _slide_velocity - down_part
			side = side.move_toward(across.normalized() * _body.tuning.move_speed,
					_tuning.steer_accel * _tuning.steer_control * delta)
			_slide_velocity = down_part + side
	_slide_velocity = _slide_velocity.move_toward(Vector3.ZERO, _tuning.friction * delta)
	_slide_velocity = _slide_velocity.limit_length(_tuning.max_speed)
	var out := _slide_velocity - n * SLOPE_PRESS_SPEED
	_body.vertical_velocity = out.y
	return Vector3(out.x, 0.0, out.z)

## Se acabo la ladera. En piso pisable SEGUIS DESLIZANDO (`_is_runout`): toda la rapidez pasa al
## llano y frena con `flat_friction` hasta move_speed. En el aire, el exceso sale como momentum y la
## caida que traias queda en la vertical.
func _finish_slope() -> void:
	var speed := _slide_velocity.length()
	var flat := Vector3(_slide_velocity.x, 0.0, _slide_velocity.z)
	var vertical := _slide_velocity.y
	is_slope_sliding = false
	slope_normal = Vector3.ZERO
	_bounce_at = -1.0
	if _body.is_on_floor() and flat.length_squared() > 0.0001 \
			and speed > _body.tuning.move_speed:
		# Toda la rapidez pasa al piso, no solo la horizontal: lo que bajaste de la ladera es lo que
		# te lleva al llegar abajo.
		_slide_velocity = flat.normalized() * speed
		_floor_normal = _body.get_floor_normal()
		_is_runout = true
		return
	_set_smoke(false)
	_slide_velocity = flat
	_end_slide(true)
	if not _body.is_on_floor():
		_body.vertical_velocity = vertical

## Normal de la ladera bajo el jugador tras el move: contacto con el mundo mas empinado que
## `min_slope_angle` pero sin llegar a pared. ZERO si no hay.
func _slope_contact_normal() -> Vector3:
	var max_y := cos(deg_to_rad(slope_tuning.min_slope_angle))
	# Parado en piso pisable no hay ladera que te lleve: rozar con el costado la base de un cerro
	# caminando por el llano no puede arrancarte un slide.
	if _body.is_on_floor() and _body.get_floor_normal().y >= max_y:
		return Vector3.ZERO
	var best := Vector3.ZERO
	for index in range(_body.get_slide_collision_count()):
		var collision := _body.get_slide_collision(index)
		if collision == null:
			continue
		var collider := collision.get_collider() as CollisionObject3D
		if collider != null and (collider.collision_layer & World.LAYER_WORLD) == 0:
			continue
		var normal := collision.get_normal()
		if normal.y <= WALL_NORMAL_Y or normal.y >= max_y:
			continue
		# Varias a la vez (pliegue del terreno): la menos empinada es la que te sostiene.
		if best == Vector3.ZERO or normal.y > best.y:
			best = normal
	return best

## Salto sobre la ladera = Wall Bounce contra ella. El golpe visual sale AL APRETAR, como en el muro;
## despues seguis deslizando pegado `wall_bounce_pause` y recien ahi despega (ver _fire_bounce).
## True si el salto queda consumido (tambien si ya habia un rebote esperando: machacar no suma).
func request_slope_bounce() -> bool:
	if _body == null or not _body.wall_bounce_enabled or not is_slope_sliding:
		return false
	if _bounce_at < 0.0:
		_bounce_at = World.real_now() + maxf(0.0, _body.tuning.wall_bounce_pause)
		_body.spawn_traversal_bounce_vfx(_body.global_position - slope_normal * 0.35, slope_normal)
	return true

## Vence la pausa: suelta la ladera y lanza el Wall Bounce con la velocidad que traias deslizando.
## Devuelve el horizontal del despegue (el rebote lo dejo en bump_velocity).
func _fire_bounce() -> Vector3:
	var normal := slope_normal
	cancel()
	_body.wall_slide.fire_slope_bounce(normal)
	return _body.bump_velocity

## La ladera sigue debajo pero el cuerpo se separo (terreno que curva hacia abajo, velocidad alta):
## lo baja hasta tocarla, como el floor snap del motor, que en superficies de mas de 45 no actua.
## Devuelve la normal de la ladera alcanzada, o ZERO si no hay ladera al alcance.
func _snap_to_slope() -> Vector3:
	if _body.is_on_floor() or slope_normal == Vector3.ZERO:
		return Vector3.ZERO
	var hit := _body.move_and_collide(-slope_normal * SLOPE_SNAP_DISTANCE, true)
	if hit == null:
		return Vector3.ZERO
	var collider := hit.get_collider() as CollisionObject3D
	if collider != null and (collider.collision_layer & World.LAYER_WORLD) == 0:
		return Vector3.ZERO
	var normal := hit.get_normal()
	if normal.y <= WALL_NORMAL_Y or normal.y >= cos(deg_to_rad(slope_tuning.min_slope_angle)):
		return Vector3.ZERO
	_body.global_position += hit.get_travel()
	return normal

## Humo en los pies, contra la ladera: el centro de la capsula menos su radio hacia la pendiente.
func _place_smoke(normal: Vector3 = Vector3.ZERO) -> void:
	if _smoke == null:
		return
	var radius := 0.4
	var body_shape := _body.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if body_shape != null and body_shape.shape is CapsuleShape3D:
		radius = (body_shape.shape as CapsuleShape3D).radius
	if normal == Vector3.ZERO:
		normal = slope_normal
	_smoke.global_position = _body.global_position - normal * radius

func _set_smoke(active: bool) -> void:
	if _smoke == null:
		return
	if active and not _smoke.emitting:
		_smoke.restart()
		_smoke.emitting = true
	elif not active and _smoke.emitting:
		_smoke.emitting = false  # corta la emision, no las nubes que ya se estan disolviendo

## Desliz en el llano tras la ladera, despues del move: sigue mientras haya piso y rapidez de sobra.
## Caerse de un borde vuelca el exceso como momentum; frenar a move_speed te devuelve a correr.
func _update_runout() -> void:
	if not _body.is_on_floor():
		_end_slide(true)
		return
	_floor_normal = _body.get_floor_normal()
	if _slide_velocity.length() <= _body.tuning.move_speed:
		_end_slide(false)
		return
	_place_smoke(_floor_normal)

## Tick del desliz en el llano. Frena con `flat_friction`; en pendientes suaves (las que se caminan)
## la gravedad sigue empujando cuesta abajo y frena cuesta arriba. El stick solo GIRA el rumbo, sin
## cambiar la rapidez: el desliz no se acelera ni se frena con el input.
func _tick_runout(input_dir: Vector3, delta: float) -> Vector3:
	var downhill := Vector3(_floor_normal.x, 0.0, _floor_normal.z)
	if downhill.length_squared() > 0.0001:
		_slide_velocity += downhill * _tuning.slope_accel * delta
	var speed := _slide_velocity.length()
	var flat_input := Vector3(input_dir.x, 0.0, input_dir.z)
	if speed > 0.001 and flat_input.length_squared() > 0.0001 and _tuning.steer_control > 0.0:
		var heading := _slide_velocity / speed
		var max_turn := _tuning.steer_accel * _tuning.steer_control * delta / maxf(speed, 1.0)
		var angle := heading.signed_angle_to(flat_input.normalized(), Vector3.UP)
		_slide_velocity = heading.rotated(Vector3.UP, clampf(angle, -max_turn, max_turn)) * speed
	_slide_velocity = _slide_velocity.move_toward(Vector3.ZERO, _tuning.flat_friction * delta)
	_slide_velocity = _slide_velocity.limit_length(_tuning.max_speed)
	_slide_velocity.y = 0.0
	return _slide_velocity

class_name LedgeProbe extends RefCounted
## Borde agarrable DETECTADO en la geometria del nivel, no declarado a mano. Reemplaza al viejo
## nodo colocado por el diseñador: cualquier filo del mundo (LAYER_WORLD) es candidato, asi que un
## nivel nuevo trae ledges sin poner un solo nodo.
##
## Un borde es "una pared casi vertical que se termina en un tope dentro de una banda de altura
## respecto de los pies del jugador". Se resuelve con dos rayos:
##
## 1. **El rayo de pared**: horizontal hacia la geometria. Da el punto de la cara y su normal
##    (`outward`). Sin pared vertical no hay borde.
## 2. **El rayo del filo**: hacia ABAJO desde encima de la banda, corrido `lip_depth` adentro de la
##    pared. Lo primero que golpea es el tope. Si la pared sigue subiendo (es un muro alto y no un
##    filo) el rayo arranca dentro del solido y no devuelve nada — el muro se descarta solo, sin
##    tener que medir su altura.
##
## El recorrido lateral NO se conoce de antemano: el nodo viejo declaraba su largo, aca el filo se
## re-sondea a cada paso del shimmy (ver `step_along`). Eso es lo que deja doblar esquinas y lo que
## define un extremo — el extremo es simplemente el primer paso donde ya no hay filo.
##
## Es un RefCounted y NO un nodo: describe una lectura del mundo de ESTE frame. Lo unico persistente
## es `collider`, el cuerpo del que se cuelga (PlayerArmGrab lo usa como `_point`).

## Punto sobre el filo, en la cara de la pared: donde se apoyarian las manos.
var anchor := Vector3.ZERO
## Normal horizontal de la pared, hacia afuera. Es el rebote del wall jump de salida.
var outward := Vector3.ZERO
## Direccion del recorrido del filo (horizontal, perpendicular a `outward`).
var tangent := Vector3.ZERO
## Cuerpo del que cuelga el jugador. Si desaparece, el agarre se suelta.
var collider: Node3D

## Una sola esfera para todos los chequeos de espacio libre: el sondeo corre varias veces por frame
## y no hay razon para alocar una forma nueva en cada consulta.
static var _clearance_shape := SphereShape3D.new()
## La caja que mide el lugar libre ENCIMA del filo (ver `_has_headroom`). Misma razon que la esfera.
static var _headroom_shape := BoxShape3D.new()

## Cuantos topes prueba el rayo del filo antes de rendirse. Lo primero que toca bajando puede no ser
## el filo (una viga, un techo inclinado, algo apoyado arriba): en vez de descartar la pared entera,
## el rayo sigue bajando desde ahi y prueba el siguiente tope.
const LIP_MAX_TRIES := 4
## Cuanto por debajo del tope rechazado retoma el rayo del filo. Arranca dentro de ese solido y,
## como los rayos ignoran las caras traseras, lo atraviesa hasta el tope siguiente.
const LIP_RESUME_SKIN := 0.02
## Cuanto por encima del tope arranca la caja de lugar libre, para que un tope apenas desparejo
## (rocas, piso con relieve) no cuente como obstaculo.
const HEADROOM_SKIN := 0.1
## Cuanto sale la caja de lugar libre hacia AFUERA de la pared: es donde van los brazos al colgarse.
const HEADROOM_OUTWARD := 0.25
## Hasta donde mira hacia arriba el chequeo de lugar libre para saber si el filo quedo DENTRO de un
## solido trimesh (una roca apoyada encima). Tiene que superar lo mas alto que se apoye sobre un filo.
const HEADROOM_SEARCH := 30.0

## En cuantos pasos se camina el filo al correr el agarre hacia adelante (ver `_slide_toward_reach`).
## Es la RESOLUCION del paseo, no su largo: hasta donde llega lo deciden el borde y el alcance del
## brazo. Subirlo solo gasta rayos.
const REACH_WALK_STEPS := 12

## Grabador de rayos para el debug (`ArmTuning.debug_scan_rays`). Mientras esta prendido, cada rayo
## que tira el sondeo se anota tal cual salio: de donde a donde llego y si golpeo. Se graba en
## `cast` y no se recalcula aparte, asi que lo dibujado es literalmente lo que se midio.
static var _recording := false
## Pares (desde, hasta): el hasta es el impacto si golpeo, o la punta del rayo si no.
static var recorded_segments := PackedVector3Array()
## Uno por par de `recorded_segments`: 1 si golpeo, 0 si no.
static var recorded_hits := PackedByteArray()

## Normal de la superficie superior en el filo. Los filos sinteticos usan un plano horizontal.
var _top_normal: Vector3 = Vector3.UP

func inward() -> Vector3:
	return -outward

## Pose colgada: bajo el filo y separado de la pared para que la capsula no quede metida adentro.
func hang_position(tuning: ArmTuning) -> Vector3:
	return anchor + outward * tuning.ledge_hang_wall_clearance + Vector3.DOWN * tuning.ledge_hang_drop

## Donde flota el circulo de lock-on: despegado de la pared lo justo para no hacer z-fighting.
func marker_position(tuning: ArmTuning) -> Vector3:
	return anchor + outward * tuning.ledge_marker_outward_offset + Vector3.UP * 0.08

## Destino de la trepada: arriba del filo y hacia adentro de la plataforma.
func climb_position(tuning: ArmTuning) -> Vector3:
	var forward: Vector3 = inward() * tuning.ledge_climb_forward
	var rise: float = maxf(0.0, _top_rise(forward))
	return anchor + forward + Vector3.UP * (rise + tuning.ledge_climb_up)

## El stick apunta contra la pared lo suficiente como para que el salto trepe en vez de rebotar.
func wants_climb(aim: Vector3, tuning: ArmTuning) -> bool:
	if aim.length_squared() < 0.0001:
		return false
	var planar := Vector3(aim.x, 0.0, aim.z)
	if planar.length_squared() < 0.0001:
		return false
	return planar.normalized().dot(inward()) >= tuning.ledge_climb_input_threshold

## Este filo esta "a tu altura o por debajo", o sea que se le puede pasar POR ENCIMA en vez de tener
## que subirlo. Decide si agarrarlo es la correa (cuerda floja que te deja moverte, ver
## PlayerArmGrab.start_leash) en vez del impulso hacia el filo, y si el tap lo toma parado en el piso.
func is_below(feet_y: float, tuning: ArmTuning) -> bool:
	return anchor.y <= feet_y + tuning.ledge_hop_max_rise

## Paso lateral del shimmy: vuelve a sondear el filo `distance` metros mas alla sobre la tangente.
## Devuelve null cuando ahi ya no hay borde — ESE es el extremo del recorrido, y por eso no hace
## falta que nadie declare cuanto mide. Un filo que dobla se sigue mientras el giro entre en
## `ledge_shimmy_max_turn_degrees`; mas que eso es otra pared, no la misma cornisa.
func step_along(space: PhysicsDirectSpaceState3D, distance: float, tuning: ArmTuning,
		exclude: Array[RID]) -> LedgeProbe:
	if is_zero_approx(distance):
		return self
	var candidate := anchor + tangent * distance
	var found := probe_at(space, candidate, outward, tuning, exclude)
	if found == null:
		return null
	if found.outward.dot(outward) < cos(deg_to_rad(tuning.ledge_shimmy_max_turn_degrees)):
		return null
	# Continuidad de signo: al doblar una esquina la tangente nueva podria salir invertida y el
	# shimmy se leeria como que el stick cambia de sentido solo.
	if found.tangent.dot(tangent) < 0.0:
		found.tangent = -found.tangent
	return found

## Barrido del lock-on. En el piso y en el aire barre la CAJA de adelante (ver `_scan_box`);
## deslizando una pared, la semiesfera de pared. Devuelve null si no hay ningun filo.
static func scan(player: Player, tuning: ArmTuning) -> LedgeProbe:
	return scan_volume(player, tuning, player.wall_slide.is_sliding)

## El barrido de UN volumen elegido a mano: la semiesfera con `wall` prendido, la caja si no. Lo
## normal es `scan`, que elige segun estes deslizando; esto existe para que el debug de rayos pueda
## barrer los dos a la vez.
static func scan_volume(player: Player, tuning: ArmTuning, wall: bool) -> LedgeProbe:
	var space := player.get_world_3d().direct_space_state
	var exclude: Array[RID] = [player.get_rid()]
	if not wall:
		return _scan_box(player, tuning, space, exclude)
	# La MIRA y no el forward del cuerpo: deslizando una pared el rumbo se va hacia abajo y el
	# abanico tiene que irse con el (ver Player.aim_forward). El cuerpo no puede inclinarse, la mira
	# si.
	var aim := player.aim_forward()
	if aim.length_squared() < 0.0001:
		return null
	aim = aim.normalized()
	# El marco del volumen: `side` es su eje lateral y `up_axis` su vertical. El volumen es SIEMPRE el
	# mismo (media apertura horizontal y vertical del tuning) y lo unico que cambia es hacia donde
	# apunta — se lo rota rigido con la mira en vez de deformarlo.
	#
	# Girar el abanico alrededor de Vector3.UP, que es lo obvio, NO hace eso: con la mira inclinada
	# describe un cono alrededor de la vertical, asi que los rayos de los bordes quedan a otra altura
	# que el central y la apertura real se encoge por el coseno de la inclinacion. Ahi es donde el
	# area se ladeaba y se angostaba en vez de simplemente mirar hacia abajo.
	var side := aim.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		return null  # mira a plomo: no hay lateral que definir, ni pared vertical que sondear
	side = side.normalized()
	var up_axis := side.cross(aim).normalized()
	# Deslizando manda un volumen APARTE: una semiesfera con su propio alcance y su propia apertura,
	# que puede pasar de 90 grados (ver ArmTuning "Ledges: lock-on en pared"). Es otro volumen y no
	# la caja agrandada porque en la pared el rumbo cambia rapido y el filo que queres suele quedar
	# muy abierto respecto de donde apuntas.
	var half_angle: float = tuning.wall_ledge_lock_half_angle
	var reach: float = tuning.wall_ledge_lock_max_range
	# Y con el muro empujando el volumen se estira: venis lanzado y el filo que servia ya te quedo
	# atras para cuando lo tenes a tiro (ver PlayerWallSlide.is_boosted).
	reach *= tuning.wall_boost_scale(player.wall_slide.is_boosted)
	var vertical_half: float = tuning.wall_ledge_lock_vertical_half_angle
	var feet := player.global_position
	var best: LedgeProbe = null
	var best_score := INF
	# El volumen de pared barre en LOS DOS EJES y con su propia densidad. Es la diferencia que hace
	# que abrirlo sirva: los rayos se reparten sobre la apertura, asi que un volumen ancho barrido con
	# pocos rayos deja huecos de decenas de grados y termina encontrando MENOS filos.
	var rays := maxi(1, tuning.wall_ledge_scan_rays)
	var rings := maxi(1, tuning.wall_ledge_scan_rings)
	# El barrido vertical ya cubre las alturas, asi que cada rayo sale de UNA sola altura (el centro
	# de la banda) en vez de repetirse por cada muestra: si no, el costo seria el producto de los tres.
	var samples := 1
	for ring in range(rings):
		var pitch_offset := 0.0
		if rings > 1:
			pitch_offset = (float(ring) / float(rings - 1) * 2.0 - 1.0) * vertical_half
		for index in range(rays):
			# Abanico simetrico: el rayo 0 es el centro, los demas se abren de a pares hacia los
			# lados. Se abre alrededor de `up_axis`, o sea DENTRO del volumen: todos los rayos
			# comparten la inclinacion de la mira y la separacion entre ellos es exactamente la del
			# tuning. Con una apertura mayor a 90 los rayos de los extremos salen hacia atras, que es
			# justo lo que un volumen asi tiene que barrer.
			var offset := 0.0
			if rays > 1:
				offset = (float(index) / float(rays - 1) * 2.0 - 1.0) * half_angle
			var direction := aim.rotated(up_axis, deg_to_rad(offset))
			if not is_zero_approx(pitch_offset):
				direction = direction.rotated(side, deg_to_rad(pitch_offset))
			var found := probe_forward(space, feet, direction, tuning, exclude, reach, samples)
			if found == null:
				continue
			var to := found.anchor - feet
			if to.length_squared() < 0.0001 or to.length() > reach:
				continue
			# El volumen de pared tiene sus DOS aperturas, pero medidas de una forma que puede pasar de
			# 90: cada angulo se lee en su propio plano contra la mira (`atan2` contra la profundidad, no
			# contra la distancia), asi que va de -180 a 180 en vez de quedar topado en el cuarto de
			# vuelta. Con las dos en 90 esto es exactamente la semiesfera de adelante.
			var lateral := to.dot(side)
			var vertical := to.dot(up_axis)
			var depth := to.dot(aim)
			if absf(rad_to_deg(atan2(lateral, depth))) > tuning.wall_ledge_lock_half_angle:
				continue
			if absf(rad_to_deg(atan2(vertical, depth))) > tuning.wall_ledge_lock_vertical_half_angle:
				continue
			# Por default gana el mas alineado con TU RUMBO, medido en 3D. Rankear por el angulo
			# horizontal solo elige siempre el filo que tenes justo encima: ese no se aparta nada a los
			# costados, asi que da casi cero por mas que este a 90 grados de elevacion, y le gana al que
			# tenes en diagonal al frente.
			#
			# `wall_ledge_lock_vertical_bias` estira lo que el candidato se aparta en vertical
			# antes de medir, asi que subirlo hunde todavia mas a los de arriba y abajo.
			var biased := aim * depth + side * lateral \
					+ up_axis * (vertical * tuning.wall_ledge_lock_vertical_bias)
			var score := rad_to_deg(aim.angle_to(biased)) if biased.length_squared() > 0.0001 else 0.0
			if score < best_score:
				best = found
				best_score = score
	# Deslizando, los rayos no pueden traer un filo lejano de la pared que estas tocando: `side` es
	# exactamente su normal (la mira vive en el plano del muro, asi que `aim.cross(UP)` da la normal),
	# o sea que el abanico tiene sus POLOS sobre ella y lo que un rayo entra al muro es `|sin θ|`, con
	# θ moviendose de a un paso angular. Alcanzar un filo a `reach` sobre esa misma pared pide un rayo
	# a menos de `asin(radio / reach)` grados del paralelo, y con la apertura ABIERTA —que es para lo
	# que existe la semiesfera— ningun rayo de la grilla cae ahi: todos entran de golpe y mueren contra
	# el muro a un metro tuyo, devolviendo una y otra vez el filo que tenes justo encima.
	#
	# Por eso el alcance NO se busca con mas rayos: se CAMINA el filo que ya tenemos, con el mismo
	# `step_along` del shimmy, que re-sondea la geometria real y sabe donde se termina el borde.
	return _slide_toward_reach(space, best, feet, aim, tuning, exclude, reach)

## Cuanto ANTES del marcador se corta la linea de vision (ver `_sight_blocked`).
const SIGHT_MARGIN := 0.25

## El frente de la caja del lock-on: el forward HORIZONTAL del cuerpo. La caja no se inclina ni sigue
## a la camara o al stick: apunta siempre adonde mira el jugador. Vector3.ZERO si no hay frente.
static func lock_box_forward(player: Player) -> Vector3:
	var forward := player.forward()
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		return Vector3.ZERO
	return forward.normalized()

## `point` leido en el marco de la caja: x hacia la derecha, y hacia arriba desde los pies, z hacia
## adelante. En ese marco la caja es un rango simple en cada eje (ver `lock_box_contains`).
static func lock_box_local(point: Vector3, feet: Vector3, forward: Vector3) -> Vector3:
	var to := point - feet
	return Vector3(to.dot(forward.cross(Vector3.UP)), to.y, to.dot(forward))

static func lock_box_contains(local: Vector3, tuning: ArmTuning) -> bool:
	return absf(local.x) <= tuning.ledge_lock_box_width * 0.5 \
			and local.z >= 0.0 and local.z <= tuning.ledge_lock_box_length \
			and local.y >= tuning.ledge_lock_box_bottom \
			and local.y <= tuning.ledge_lock_box_bottom + tuning.ledge_lock_box_height

## La caja TOCA a `bounds`, la caja de un interactuable. Alcanza con rozarla, igual que antes con el
## cono: un objeto se ofrece apenas el borde de la caja le llega, sin tener que quedar adentro entero.
##
## A lo alto es un cruce de intervalos. En planta son dos rectangulos, uno girado con el jugador y el
## otro alineado al mundo, asi que se resuelve por ejes separadores: si en alguno de los cuatro ejes
## (los dos del mundo y los dos de la caja) las sombras no se pisan, no se tocan.
static func lock_box_touches(bounds: AABB, feet: Vector3, forward: Vector3,
		tuning: ArmTuning) -> bool:
	var bottom := feet.y + tuning.ledge_lock_box_bottom
	if bounds.end.y < bottom or bounds.position.y > bottom + tuning.ledge_lock_box_height:
		return false
	var flat_forward := Vector2(forward.x, forward.z)
	var flat_right := Vector2(-forward.z, forward.x)  # forward.cross(UP) en planta
	var half_width := tuning.ledge_lock_box_width * 0.5
	var half_length := tuning.ledge_lock_box_length * 0.5
	var box_center := Vector2(feet.x, feet.z) + flat_forward * half_length
	var bounds_center := Vector2(bounds.get_center().x, bounds.get_center().z)
	var bounds_half := Vector2(bounds.size.x, bounds.size.z) * 0.5
	var gap := bounds_center - box_center
	for axis: Vector2 in [Vector2(1.0, 0.0), Vector2(0.0, 1.0), flat_right, flat_forward]:
		var box_radius := absf(axis.dot(flat_right)) * half_width \
				+ absf(axis.dot(flat_forward)) * half_length
		var bounds_radius := absf(axis.x) * bounds_half.x + absf(axis.y) * bounds_half.y
		if absf(axis.dot(gap)) > box_radius + bounds_radius:
			return false
	return true

## El barrido de la caja. Los rayos salen PARALELOS hacia adelante desde una grilla sobre la cara de
## atras de la caja —`ledge_scan_rays` carriles a lo ancho por `ledge_probe_samples` alturas— y son
## tan largos como ella. Asi la caja se barre pareja: un abanico que nace del jugador deja sin cubrir
## justo las esquinas de adelante, que es lo que la diferencia de un cono.
##
## La banda donde puede estar el tope del filo es la altura de la caja y nada mas. Gana el filo mas
## centrado a lo ancho.
static func _scan_box(player: Player, tuning: ArmTuning, space: PhysicsDirectSpaceState3D,
		exclude: Array[RID]) -> LedgeProbe:
	var forward := lock_box_forward(player)
	if forward == Vector3.ZERO:
		return null
	var right := forward.cross(Vector3.UP)
	var feet := player.global_position
	var bottom := tuning.ledge_lock_box_bottom
	var top := bottom + tuning.ledge_lock_box_height
	var half_width := tuning.ledge_lock_box_width * 0.5
	var lanes := maxi(1, tuning.ledge_scan_rays)
	var samples := maxi(1, tuning.ledge_probe_samples)
	# De donde sale la cuerda (el mismo ancla que PlayerArm._tether_origin).
	var eye := feet + Vector3.UP * tuning.grab_tether_player_offset_y
	var best: LedgeProbe = null
	var best_score := INF
	for lane in range(lanes):
		var lateral := 0.0
		if lanes > 1:
			lateral = (float(lane) / float(lanes - 1) * 2.0 - 1.0) * half_width
		for sample in range(samples):
			var weight := float(sample) / float(samples - 1) if samples > 1 else 0.5
			var origin := feet + right * lateral + Vector3.UP * lerpf(bottom, top, weight)
			var hit := cast(space, _ray(origin, origin + forward * tuning.ledge_lock_box_length,
					exclude))
			if hit.is_empty():
				continue
			var found := _resolve_lip(space, hit, feet.y + bottom, feet.y + top, tuning, exclude)
			if found == null:
				continue
			var local := lock_box_local(found.anchor, feet, forward)
			if not lock_box_contains(local, tuning):
				continue
			var score := absf(local.x)
			if score < best_score \
					and not _sight_blocked(space, eye, found.marker_position(tuning), exclude):
				best = found
				best_score = score
			# Un carril se queda con su primer filo, igual que cada rayo del cono de antes: las alturas
			# de arriba solo vuelven a encontrar el mismo borde.
			break
	return best

## Hay mundo entre la cuerda y el filo. Los carriles de los costados salen a metros del jugador y
## pueden arrancar detras de una pared que el tiene al lado: sin esto se marcarian filos que la cuerda
## solo alcanzaria atravesando el muro. Se mide contra el MARCADOR, que queda afuera de la cara del
## filo, asi que la propia pared del filo no tapa la linea.
static func _sight_blocked(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3,
		exclude: Array[RID]) -> bool:
	var span := to - from
	var distance := span.length()
	if distance <= SIGHT_MARGIN:
		return false
	var end := from + span / distance * (distance - SIGHT_MARGIN)
	return not cast(space, _ray(from, end, exclude)).is_empty()

## Corre el agarre a lo largo del filo, hacia donde vas, hasta donde el brazo todavia llega.
##
## `wall_ledge_lock_reach_bias` es CUANTO de ese recorrido se toma: en 0% el agarre queda donde lo
## dejo el barrido (el filo de encima tuyo) y en 100% se va al punto mas lejano del borde que siga
## dentro del alcance. Es un punto sobre el MISMO filo, no otro candidato: caminarlo es la unica forma
## de llegar lejos pegado a un muro, porque ahi los rayos no pueden (ver `scan`).
##
## Cada paso pasa por `step_along`, asi que hereda todo lo del shimmy: sigue la geometria de verdad,
## dobla esquinas mientras el giro entre en `ledge_shimmy_max_turn_degrees` y devuelve null en el
## extremo del borde. El recorrido se corta ahi o cuando el punto siguiente ya no entra en `reach`.
static func _slide_toward_reach(space: PhysicsDirectSpaceState3D, start_probe: LedgeProbe, feet: Vector3,
		aim: Vector3, tuning: ArmTuning, exclude: Array[RID], reach: float) -> LedgeProbe:
	if start_probe == null:
		return start_probe
	var bias := clampf(tuning.wall_ledge_lock_reach_bias * 0.01, 0.0, 1.0)
	if is_zero_approx(bias):
		return start_probe
	# El lado hacia el que se camina es el que coincide con tu rumbo: "el mas lejano" es el mas lejano
	# HACIA DONDE VAS, no el mas lejano a secas — el de atras esta igual de lejos y no te sirve.
	var direction := 1.0 if start_probe.tangent.dot(aim) >= 0.0 else -1.0
	# La resolucion del paseo. Mas fino solo cuesta rayos: lo que decide hasta donde se llega es el
	# borde y el alcance, no esto.
	var step: float = reach / float(REACH_WALK_STEPS)
	var chain: Array[LedgeProbe] = [start_probe]
	var walker := start_probe
	for _index in range(REACH_WALK_STEPS):
		# `step_along` ya deja la tangente del paso nuevo alineada con la del anterior, asi que el
		# sentido se conserva solo al doblar una esquina y no hay que recalcularlo.
		var next := walker.step_along(space, direction * step, tuning, exclude)
		if next == null:
			break  # extremo del filo
		if (next.anchor - feet).length() > reach:
			break  # el brazo ya no llega hasta ahi
		chain.append(next)
		walker = next
	return chain[int(round(bias * float(chain.size() - 1)))]

## Busca un filo mirando hacia `direction` desde los pies. Muestrea varias alturas porque un solo
## rayo solo encuentra las paredes que existen a ESA altura: un escalon bajo y una cornisa alta
## necesitan origenes distintos.
##
## La banda de altura VIAJA CON EL RAYO: se mide desde donde el rayo tocó la pared, no desde los
## pies. Con la mira horizontal el rayo no sube ni baja y la banda es la de siempre; con la mira
## inclinada baja junto con él, que es lo que deja alcanzar un filo por debajo tuyo sin ensanchar la
## banda ni deformar el alcance.
##
## `reach` es el largo de los rayos: el alcance de la semiesfera de pared, que es el unico volumen
## que barre asi (la caja normal tira rayos paralelos, ver `_scan_box`).
##
## `samples` son las alturas de origen a probar; en 0 manda `ledge_probe_samples`. El volumen de
## pared pasa 1 porque su abanico ya barre en vertical: repetir cada rayo por cada altura haria que
## el costo fuera el producto de los tres numeros.
static func probe_forward(space: PhysicsDirectSpaceState3D, feet: Vector3, direction: Vector3,
		tuning: ArmTuning, exclude: Array[RID], reach: float, samples := 0) -> LedgeProbe:
	if samples <= 0:
		samples = tuning.ledge_probe_samples
	samples = maxi(1, samples)
	for index in range(samples):
		# Con una sola muestra se sale del MEDIO de la banda y no de su piso: es la altura que mejor
		# representa "de donde sale el brazo" cuando no hay barrido de alturas que hacer.
		var weight := float(index) / float(maxi(1, samples - 1)) if samples > 1 else 0.5
		var height: float = lerpf(tuning.ledge_probe_min_height, tuning.ledge_probe_max_height, weight)
		var origin := feet + Vector3.UP * height
		var hit := cast(space, _ray(origin, origin + direction * reach, exclude))
		if hit.is_empty():
			continue
		# Cuanto bajo (o subio) el rayo hasta tocar la pared. Es 0 exacto con la mira horizontal, asi
		# que el caso de siempre no cambia en nada.
		var shift: float = (hit.get("position", origin) as Vector3).y - origin.y
		var found := _resolve_lip(space, hit, feet.y + tuning.ledge_probe_min_height + shift,
				feet.y + tuning.ledge_probe_max_height + shift, tuning, exclude)
		if found != null:
			return found
	return null

## Re-sondea el filo alrededor de `near`, con la pared mirando hacia `outward_hint`. Es lo que usa
## el shimmy: el rayo de pared sale de AFUERA hacia adentro, a la altura del cuelgue, para que la
## misma cara se vuelva a encontrar aunque el filo haya subido o bajado un poco.
static func probe_at(space: PhysicsDirectSpaceState3D, near: Vector3, outward_hint: Vector3,
		tuning: ArmTuning, exclude: Array[RID]) -> LedgeProbe:
	var back: float = tuning.ledge_probe_back_distance
	var origin: Vector3 = near + outward_hint * back + Vector3.DOWN * (tuning.ledge_hang_drop * 0.5)
	var hit := cast(space, _ray(origin, origin - outward_hint * (back * 2.0), exclude))
	if hit.is_empty():
		return null
	# La banda se mide contra el filo que se venia siguiendo y NO contra el jugador: el shimmy no
	# puede invalidarse porque el cuerpo colgado esta mas abajo que al engancharse. La tolerancia es
	# cuanto puede subir o bajar el filo de un paso al otro — es lo que deja recorrer una cornisa
	# escalonada sin soltarse, y lo que corta cuando el paso siguiente es otra altura distinta.
	return _resolve_lip(space, hit, near.y - tuning.ledge_shimmy_height_tolerance,
			near.y + tuning.ledge_shimmy_height_tolerance, tuning, exclude)

## De un impacto contra una pared al filo de arriba. Aca vive la definicion de borde valido:
## pared casi vertical, tope con pendiente admitida, canto dentro de la banda y espacio libre.
static func _resolve_lip(space: PhysicsDirectSpaceState3D, wall_hit: Dictionary, min_y: float,
		max_y: float, tuning: ArmTuning, exclude: Array[RID]) -> LedgeProbe:
	var wall_normal: Vector3 = wall_hit.get("normal", Vector3.ZERO)
	if absf(wall_normal.y) > 0.2:
		return null  # piso o techo: el mismo filtro de pared que usa el wall slide
	var wall_horizontal: Vector3 = Vector3(wall_normal.x, 0.0, wall_normal.z)
	if wall_horizontal.length_squared() < 0.0001:
		return null
	var wall_outward: Vector3 = wall_horizontal.normalized()
	var wall_point: Vector3 = wall_hit.get("position", Vector3.ZERO)

	var wall_body := wall_hit.get("collider") as Node3D
	if not _is_anchorable(wall_body):
		return null

	# Rayo del filo: desde encima de la banda hacia abajo, corrido adentro de la pared. Si el tope que
	# toca no sirve, sigue bajando desde ahi: el filo puede estar debajo de lo primero que encuentra.
	var min_top_y_normal: float = maxf(0.01, tuning.ledge_top_min_flatness)
	var sample_rise: float = tuning.ledge_lip_depth * sqrt(1.0 - min_top_y_normal * min_top_y_normal) \
			/ min_top_y_normal
	var wall_up: Vector3 = Vector3.UP.slide(wall_normal)
	var top_start: Vector3 = wall_point - wall_outward * tuning.ledge_lip_depth
	top_start.y = max_y + maxf(tuning.ledge_lip_probe_margin, sample_rise + LIP_RESUME_SKIN)
	var top_end: Vector3 = top_start
	top_end.y = maxf(min_y, wall_point.y) - sample_rise - LIP_RESUME_SKIN
	for _try in LIP_MAX_TRIES:
		if top_end.y >= top_start.y:
			return null
		var top_hit := cast(space, _ray(top_start, top_end, exclude))
		if top_hit.is_empty():
			return null
		var top_point: Vector3 = top_hit.get("position", Vector3.ZERO)
		top_start.y = top_point.y - LIP_RESUME_SKIN
		var top_normal: Vector3 = top_hit.get("normal", Vector3.ZERO)
		var top_dot_up_wall: float = top_normal.dot(wall_up)
		if top_normal.y < min_top_y_normal or top_dot_up_wall <= 0.0001:
			continue

		# La muestra esta adentro de la pared. Intersectar ambos planos ubica el canto incluso
		# cuando la tapa sube o baja desde ahi, o la pared esta un poco inclinada.
		var edge: Vector3 = wall_point \
				+ wall_up * (top_normal.dot(top_point - wall_point) / top_dot_up_wall)
		if edge.y < min_y or edge.y > max_y or edge.y <= wall_point.y:
			continue

		var probe := LedgeProbe.new()
		probe.anchor = edge
		probe.outward = wall_outward
		probe.tangent = Vector3.UP.cross(wall_outward).normalized()
		probe.collider = wall_body
		probe._top_normal = top_normal
		if not probe._has_hanging_wall(space, tuning, exclude):
			continue
		if not probe._has_body_clearance(space, tuning, exclude):
			continue
		# Al final porque es el mas caro (una caja y cuatro rayos).
		if not probe._has_headroom(space, tuning, exclude):
			continue  # algo apoyado o flotando justo encima: eso no es un filo
		return probe
	return null

## Un filo sirve solo si va a SEGUIR ESTANDO AHI. El agarre congela un punto del espacio, asi que
## todo lo que se mueva miente: colgarte de una plataforma que viaja te deja pegado al aire que ella
## dejo atras. No se corrige el agarre para que siga al cuerpo — directamente no es candidato.
##
## Lo que vive en UN mundo si es candidato mientras este en el actual: es solido y se ve. Cuando se
## va del mundo, el agarre se suelta (ver `is_still_there`, que PlayerArmGrab mira cada frame).
static func _is_anchorable(body: Node3D) -> bool:
	if body == null:
		return false
	if body is RigidBody3D:
		return false  # cualquier cosa que la fisica pueda empujar
	var platform := body as Platform
	if platform != null and (platform.enable_move or platform.enable_spin or platform.enable_fall):
		return false
	return is_still_there(body)

## El cuerpo del filo sigue en ESTE mundo. Falso apenas su WorldMembership lo pasa al otro (y le
## apaga la colision): colgado de el, el jugador estaria agarrado de aire.
static func is_still_there(body: Node3D) -> bool:
	if not is_instance_valid(body):
		return false
	var membership := membership_of(body)
	return membership == null or membership.is_active

## El WorldMembership que manda sobre `body`. NO es siempre hijo directo del cuerpo que golpea el
## rayo: en las piezas generadas (islas de AreaScatter3D, niveles de Blender) el modulo cuelga del
## nodo de la pieza y la colision es un StaticBody3D nieto. Antes se buscaba solo como hijo directo,
## y en esas piezas no se encontraba nunca: un filo de un solo mundo pasaba por neutro y el agarre
## seguia firme despues del cambio. Se sube por los padres hasta el primero que lo tenga.
##
## ponytail: se busca el hijo por nombre, que es como esta puesto en todo el proyecto. Si alguna
## escena lo renombra, sale a un grupo o a una interfaz.
static func membership_of(body: Node) -> WorldMembership:
	var scene_root: Node = body.get_tree().current_scene if body.is_inside_tree() else null
	var node: Node = body
	while node != null and node != scene_root:
		var membership := node.get_node_or_null(^"WorldMembership") as WorldMembership
		if membership != null:
			return membership
		node = node.get_parent()
	return null

## Bajo el filo tiene que seguir habiendo pared: sin eso no es una cornisa, es el canto de una
## repisa flotante y el cuerpo quedaria colgado del aire.
func _has_hanging_wall(space: PhysicsDirectSpaceState3D, tuning: ArmTuning,
		exclude: Array[RID]) -> bool:
	var depth: float = tuning.ledge_hang_drop * 0.6
	var origin: Vector3 = anchor + outward * tuning.ledge_probe_back_distance + Vector3.DOWN * depth
	var hit := cast(space, _ray(origin,
			origin - outward * (tuning.ledge_probe_back_distance * 2.0), exclude))
	var normal: Vector3 = hit.get("normal", Vector3.ZERO)
	return absf(normal.y) <= 0.2 and normal.dot(outward) > 0.0

## Desnivel del plano superior para un desplazamiento horizontal desde el canto.
func _top_rise(offset: Vector3) -> float:
	return -_top_normal.dot(offset) / _top_normal.y

## Encima del filo tiene que haber lugar para las manos: una caja apoyada sobre el tope, desde un
## poco afuera de la pared (los brazos) hasta `ledge_headroom_depth` hacia adentro, y
## `ledge_headroom_height` de alto. Si algo de LAYER_WORLD la toca —un objeto apoyado en el borde, una
## viga, un techo bajo— eso no es un filo. Es una caja y no un rayo para que tampoco se cuele lo fino.
## En 0 de alto no se chequea.
func _has_headroom(space: PhysicsDirectSpaceState3D, tuning: ArmTuning,
		exclude: Array[RID]) -> bool:
	var height: float = tuning.ledge_headroom_height
	if height <= 0.0:
		return true
	var depth: float = tuning.ledge_headroom_depth
	var width: float = tuning.ledge_clearance_radius * 2.0
	# El fondo de la caja acompaña el tope: una subida libre no invade el espacio de las manos.
	# La altura normal de la caja equivale al margen vertical que comprueban los rayos.
	var normal_height: float = height * _top_normal.y
	_headroom_shape.size = Vector3(width, normal_height, depth + HEADROOM_OUTWARD)
	var surface_tangent: Vector3 = (tangent + Vector3.UP * _top_rise(tangent)).normalized()
	var surface_outward: Vector3 = surface_tangent.cross(_top_normal)
	var center: Vector3 = anchor + Vector3.UP * HEADROOM_SKIN + _top_normal * (normal_height * 0.5) \
			+ surface_outward * ((HEADROOM_OUTWARD - depth) * 0.5)
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _headroom_shape
	params.transform = Transform3D(Basis(surface_tangent, _top_normal, surface_outward), center)
	params.collision_mask = World.LAYER_WORLD
	params.exclude = exclude
	if not space.intersect_shape(params, 1).is_empty():
		return false
	# La caja solo ve lo que CRUZA su superficie. Los niveles de Blender colisionan con trimesh
	# (ConcavePolygonShape3D), que es una cascara sin "adentro": una roca apoyada sobre el filo que
	# envuelva la caja entera no la toca, y los rayos no ven sus caras traseras. Se resuelve con dos
	# rayos de caras delanteras por punto:
	# 1. Hacia ARRIBA: el piso de lo primero que hay encima. Mas cerca que el alto pedido = no entra.
	# 2. Hacia ABAJO, desde ese piso (o desde lejos) hasta el filo: si pega en un TECHO sin haber
	#    cruzado ningun piso, el punto esta DENTRO de un solido apoyado sobre el filo.
	for inward_offset: float in [tuning.ledge_lip_depth, depth]:
		var offset: Vector3 = inward() * inward_offset
		var from: Vector3 = anchor + offset + Vector3.UP * (_top_rise(offset) + HEADROOM_SKIN)
		var ceiling_y: float = from.y + HEADROOM_SEARCH
		var up_hit := cast(space, _ray(from, from + Vector3.UP * HEADROOM_SEARCH, exclude))
		if not up_hit.is_empty():
			ceiling_y = (up_hit.get("position", from) as Vector3).y
			if ceiling_y - from.y < height:
				return false
		var down_from := Vector3(from.x, ceiling_y - LIP_RESUME_SKIN, from.z)
		if not cast(space, _ray(down_from, from, exclude)).is_empty():
			return false
	return true

## La pose colgada tiene que estar libre. El agarre mueve `global_position` a mano (no colisiona),
## asi que si esto no se chequea aca el jugador se mete dentro de la geometria.
func _has_body_clearance(space: PhysicsDirectSpaceState3D, tuning: ArmTuning,
		exclude: Array[RID]) -> bool:
	_clearance_shape.radius = tuning.ledge_clearance_radius
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _clearance_shape
	params.transform = Transform3D(Basis.IDENTITY, hang_position(tuning) + Vector3.UP * tuning.ledge_clearance_radius)
	params.collision_mask = World.LAYER_WORLD
	params.exclude = exclude
	return space.intersect_shape(params, 1).is_empty()

## Empieza a grabar los rayos (ver `recorded_segments`). Lo de antes se descarta.
static func begin_ray_record() -> void:
	recorded_segments.clear()
	recorded_hits.clear()
	_recording = true

static func end_ray_record() -> void:
	_recording = false

## `intersect_ray` con el grabador de debug enganchado. Todo rayo del lock-on pasa por aca.
static func cast(space: PhysicsDirectSpaceState3D, params: PhysicsRayQueryParameters3D) -> Dictionary:
	var hit := space.intersect_ray(params)
	if _recording:
		recorded_segments.append(params.from)
		recorded_segments.append(params.to if hit.is_empty() else hit.position as Vector3)
		recorded_hits.append(0 if hit.is_empty() else 1)
	return hit

static func _ray(from: Vector3, to: Vector3, exclude: Array[RID]) -> PhysicsRayQueryParameters3D:
	var params := PhysicsRayQueryParameters3D.create(from, to, World.LAYER_WORLD, exclude)
	params.hit_back_faces = false
	return params

class_name AttackMovement extends Node
## Movimiento de un golpe: quien recorre que, cuando, y con cuanto bono de RT. Vive como nodo hijo de
## su glue (`AttackGlue`, lo crea ella en `_ready`) y es el unico dueno del AttackMovementProfile
## activo.
##
## Un arma NUNCA escribe la velocidad de nadie (ver obsidian/Mover y Floater): declara MoverSettings
## / FloaterSettings dentro de un AttackMovementProfile y el dueno de cada cuerpo los aplica. Este
## nodo es el que traduce ese dato a pedidos concretos —`request_mover`/`request_pusher` del
## atacante, el `request_mover` del objetivo golpeado, ambos por duck typing— y el que sabe en QUE
## momento se cobra cada slot:
##
##   BEFORE_DAMAGE  el recorrido del objetivo sale antes del dano (lo cobra la ventana vertical)
##   ON_HIT         sale al conectar (lo cobra WeaponBase._on_hit)
##   WINDOW_END     sale al cerrar la ventana de dano (lo cobra `run_window_end_travel`)
##
## Por eso el arma no tiene que pedir nada por gesto: agregar o sacar un Mover es poner o vaciar un
## slot en el inspector. Un perfil nuevo reemplaza al anterior y el id de rutina lo hace caducar solo.
##
## `_attacker` es un Node generico (Player o EnemyBase): las dos clases no comparten herencia, asi
## que el puñado de puntos de contacto reales (`request_mover`, `forward`) se resuelven por
## duck-typing, igual que ya hace `_move_enemy` con el objetivo golpeado.

var _weapon: AttackGlue
var _attacker: Node

## Perfil de movimiento del ataque en curso (ver data/attack_movement_profile.gd). Uno solo: la
## rutina activa es su unica duena, y el id de rutina define cuando caduca. Reemplaza los ids
## sueltos que cada arma guardaba por gesto para reconectar sus Movers y Floaters.
var _profile: AttackMovementProfile
var _profile_routine_id := -1
## Si el gesto en curso pago RT. Se guarda al armar el movimiento y no se vuelve a leer el input:
## los slots diferidos (proyectil, hang del enemigo por golpe) tienen que cobrarse con la misma
## variante con la que arranco el golpe, aunque el jugador suelte el boton a mitad de la rutina.
var _profile_with_meter := false
## El recorrido se cobra una sola vez al cerrar; una cancelacion tambien lo quema, para no dejar
## disparos tardios de un recorrido abortado.
var _profile_travel_done := false
## Perfil de movimiento diferido para AnimationTiming.BEFORE_MOVER: el paso reproduce el clip y la
## ventana de dano sin tocar al Player; al cerrar la ventana, `run_window_end_travel` arranca el
## mover con este perfil. Se limpia al cobrarlo o al cancelar.
var _deferred_player_travel: MoverSettings
## Duracion base del empujon diferido por AFTER_MOVER (ver `arm_deferred_push`). -1 = nada diferido.
var _deferred_push_duration := -1.0

func setup(weapon: AttackGlue, attacker: Node) -> void:
	_weapon = weapon
	_attacker = attacker

## Estado que `WeaponBase.begin_routine()` tiene que dejar limpio. El perfil NO se borra aca a
## proposito: caduca solo por id de rutina, que es lo que deja que un hook tardio se descarte sin
## tener que acordarse de limpiarlo en cada salida.
func reset_for_new_routine() -> void:
	_deferred_player_travel = null
	_deferred_push_duration = -1.0

func is_current() -> bool:
	return _profile != null and _weapon.is_routine_current(_profile_routine_id)

func with_meter() -> bool:
	return _profile_with_meter

## Arma el movimiento de un gesto desde su perfil. Lo que pasa en el acto (recorrido del Player, hang
## de inicio) sale aca; todo lo diferido —recorrido del Enemy en cualquiera de sus tres momentos,
## hang del enemigo por golpe, proyectil— lo cobra este mismo nodo cuando llega su momento, leyendo
## el perfil activo.
##
## `with_meter_input` es el eje RT: elige si los bonos porcentuales del perfil entran o valen 1.0. No
## cambia QUE hace el golpe salvo por `rt_only`, que es el unico caso donde el recorrido existe solo
## con barra.
##
## `profile` en null es un caso valido y esperado: significa "este golpe no mueve a nadie".
##
## Devuelve true solo si realmente arranco un recorrido del Player. El arma lo necesita para saber
## si tiene que esperar un `mover_finished`: darlo por hecho mirando `player_travel != null` deja el
## bookkeeping colgado cuando el recorrido no sale (perfil `rt_only` sin barra, facing degenerado, o
## un recorrido diferido a WINDOW_END, que todavia no arranco).
##
## `start_player_now` en false arma el perfil sin tocar al Player. Lo usan las ventanas verticales,
## que arrancan el recorrido ellas mismas tras su propio delay (ver run_vertical_window_from_profile).
func run(profile: AttackMovementProfile, routine_id: int, with_meter_input := false,
		start_player_now := true, duration := 0.0) -> bool:
	_profile = profile
	_profile_routine_id = routine_id
	_profile_with_meter = with_meter_input
	_profile_travel_done = false
	# El empujoncito de impacto es de ESTE paso: se limpia siempre y se rearma solo si lo declara.
	_weapon.arm_player_hit_travel(null)
	if profile == null:
		return false
	if not is_payable(profile, with_meter_input):
		return false
	if profile.player_hit_travel != null:
		_weapon.arm_player_hit_travel(_resolve_mover(profile.player_hit_travel, with_meter_input,
				0.0, 0.0, 0.0, profile.rt_player_hang_bonus))
	# El empujon se arma aunque `start_player_now` sea false: eso solo difiere el recorrido del
	# PLAYER (lo usa la ventana vertical, que lo arranca ella misma tras su delay), y el push es del
	# enemigo. Sin duracion la base es el swing del arma, que es lo que usaban los gestos sueltos.
	#
	# AFTER_MOVER: el golpe (clip + ventana) recien sale al cerrar el Mover, asi que el empujon se
	# arma ahi (`arm_deferred_push`). Armado ahora, su espera corria durante el recorrido: si el
	# Mover tardaba mas que `enemy_push_at`, el push quedaba armado antes de abrir la ventana y
	# `begin_damage_window` lo borraba — el golpe pegaba sin push. *(2026-11-12)*
	_deferred_push_duration = -1.0
	var defers_push := profile.player_travel != null and start_player_now \
			and profile.player_travel.animation_timing == MoverSettings.AnimationTiming.AFTER_MOVER
	if profile.enemy_push != null and not defers_push:
		var base := duration if duration > 0.0 else _weapon.swing_time()
		_arm_enemy_push(profile, base)
	# El Pusher del Player vive dentro de SU MoverSettings: asi comparte el perfil de movimiento
	# del golpe, pero su arco no se confunde con el Mover lineal ni con el Push del Enemy.
	if profile.player_travel != null and profile.player_travel.pusher != null:
		var player_push_base := duration if duration > 0.0 else _weapon.swing_time()
		_weapon.arm_player_pusher(profile.player_travel,
				player_push_base * profile.player_travel.pusher_at)
	if not start_player_now:
		return false
	var started := false
	if not profile.player_travel_at_window_end:  # si no, lo arranca run_window_end_travel
		started = _start_player_travel(profile, with_meter_input)
	if defers_push and profile.enemy_push != null:
		var push_base := duration if duration > 0.0 else _weapon.swing_time()
		if started:
			_deferred_push_duration = push_base
		else:
			# El runner cae a DURING si el Mover no salio: el push se arma ya, como siempre.
			_arm_enemy_push(profile, push_base)
	return started

## Arma el empujon que `run` difirio por AFTER_MOVER, con el clip que sale ahora. Lo llama el runner
## despues de abrir la ventana diferida (abrirla borra el push armado, por eso va despues).
func arm_deferred_push() -> void:
	if _deferred_push_duration < 0.0 or not is_current() or _profile.enemy_push == null:
		return
	var base := _deferred_push_duration
	_deferred_push_duration = -1.0
	_arm_enemy_push(_profile, base)

## El empujon del perfil y, si lo declara, su explosion: los dos sobre la misma base de duracion.
func _arm_enemy_push(profile: AttackMovementProfile, base: float) -> void:
	_weapon.arm_push(profile.enemy_push, base * profile.enemy_push_at)
	if profile.push_has_explosion:
		_weapon.arm_push_explosion(profile.push_explosion_radius, base * profile.push_explosion_at)

## `rt_only`: el movimiento se escribe en la base pero solo se cobra con RT. Un perfil que no se paga
## no mueve a nadie, ni al Player ni al Enemy.
func is_payable(profile: AttackMovementProfile, with_meter_input: bool) -> bool:
	return not profile.rt_only or with_meter_input

func _start_player_travel(profile: AttackMovementProfile, with_meter_input: bool) -> bool:
	var started := false
	if profile.player_travel != null:
		# Un perfil con Pusher ya se programo arriba. No iniciar tambien el Mover lineal: ambos
		# escribirian velocity y la curva perderia su trayectoria.
		if profile.player_travel.pusher != null:
			return true
		var travel := resolve_player_travel(profile, with_meter_input)
		# `tracking_requires_target`: un Mover que va a buscar al enemigo no sale si no hay a quien
		# buscar; el golpe cae a DURING y pega en el lugar. *(2026-11-12)*
		if travel != null and travel.tracking and travel.tracking_requires_target \
				and not (_attacker.has_method("has_tracking_target")
						and _attacker.call("has_tracking_target")):
			travel = null
		if travel != null:
			_request_attacker_mover(travel)
			started = true
	# Solo si el recorrido NO arrancó. El Mover es dueño de la vertical, pero solo MIENTRAS recorre:
	# un Mover de 0.08 s con un hang de 0.3 s dejaba 0.22 s de Floater aplicándose igual, y con
	# `repeat` cada vuelta corría el vencimiento otro paso más adelante. El aviso de
	# _warn_if_hang_is_shadowed describía una garantía que el código no daba.
	#
	# Se mira `started` y no `player_travel != null` a propósito: un perfil cuyo recorrido no salió
	# —`rt_only` sin barra, facing degenerado— es un golpe que no viaja, y ahí el hang sí corresponde.
	return started

## Le pide su recorrido al ATACANTE. Un enemigo no puede usar `request_mover` para eso: su gate exige
## que ya este quebrado o en el aire (esta pensado para cuando LO golpean). Si el atacante declara
## `request_attack_mover` (el recorrido de quien pega, ver GroundedEnemy) se lo pide a el; si no,
## el Player y el resto siguen con `request_mover` como siempre.
func _request_attacker_mover(travel: MoverSettings) -> void:
	if _attacker.has_method("request_attack_mover"):
		_attacker.call("request_attack_mover", travel)
	else:
		_attacker.call("request_mover", travel)

## AnimationTiming.BEFORE_MOVER: la animacion y la ventana de dano ya corrieron, asi que el recorrido
## del Player espera al cierre de la ventana. Lo pide el runner al armar el paso.
func defer_player_travel() -> void:
	if not is_current() or _profile.player_travel == null:
		return
	_deferred_player_travel = resolve_player_travel(_profile, _profile_with_meter)

## Multiplicador de un bono porcentual del perfil: 1.0 sin RT, 1 + bono/100 con RT. Mismo modelo que
## PlayerSprint.scale — el bono se aplica en el consumidor y nunca sobre el .tres, asi el valor base
## sigue leyendose tal cual en el inspector. Se recorta en 0 para que un -100 apague el canal en vez
## de invertirlo (una duracion o una distancia negativas no significan nada).
func _rt_scale(bonus_percent: float, with_meter_input: bool) -> float:
	if not with_meter_input:
		return 1.0
	return maxf(0.0, 1.0 + bonus_percent * 0.01)

## Clona el recorrido y resuelve lo que solo existe en runtime: la direccion contra el facing (que
## el gesto ya fijo al objetivo lockeado) y los bonos de RT. Se clona SIEMPRE, para no mutar el
## recurso compartido del .tres. Devuelve null si el facing quedo degenerado en un recorrido
## horizontal, porque ahi la direccion seria una mentira.
func resolve_player_travel(profile: AttackMovementProfile,
		with_meter_input: bool) -> MoverSettings:
	return _resolve_mover(profile.player_travel, with_meter_input,
			profile.rt_travel_distance_bonus, profile.rt_travel_speed_bonus,
			profile.rt_travel_acceleration_bonus, profile.rt_player_hang_bonus)

## Resolucion comun a los dos cuerpos: el enum de direccion se traduce con el facing del Player
## (tambien para el Enemy — "su atras" es "tu adelante", ver MoverSettings.Direction) y los bonos de
## RT se aplican sobre la copia. El hang viaja en `float_duration`, asi que su bono entra acá y no en
## una rama aparte: no hay dos lugares donde un golpe pueda colgar.
func _resolve_mover(settings: MoverSettings, with_meter_input: bool, distance_bonus: float,
		speed_bonus: float, acceleration_bonus: float, hang_bonus: float) -> MoverSettings:
	if settings == null:
		return null
	# Si el ataque ya escribió una dirección (un dash que apunta a un objetivo concreto, que no es
	# ninguna de las cuatro nombradas), se respeta. Si no, se traduce el enum contra el facing.
	var aimed := settings.aimed_direction
	if aimed.length_squared() < 0.0001:
		aimed = settings.direction_vector(_attacker.call("forward"))
	if aimed.length_squared() < 0.0001:
		return null
	var resolved := settings.duplicate() as MoverSettings
	resolved.aimed_direction = aimed
	resolved.distance *= _rt_scale(distance_bonus, with_meter_input)
	resolved.speed *= _rt_scale(speed_bonus, with_meter_input)
	resolved.acceleration *= _rt_scale(acceleration_bonus, with_meter_input)
	resolved.float_duration *= _rt_scale(hang_bonus, with_meter_input)
	return resolved

## Mover del Enemy que el perfil activo pide en ESTE momento, o null. Un perfil de otra rutina ya
## caduco y no cobra nada, y uno `rt_only` sin barra tampoco.
func _profile_enemy_travel(at: AttackMovementProfile.EnemyTravelAt) -> MoverSettings:
	if not is_current():
		return null
	if _profile.enemy_travel_at != at:
		return null
	if not is_payable(_profile, _profile_with_meter):
		return null
	return _resolve_enemy_travel(_profile)

## Recorrido del Enemy resuelto contra el facing del PLAYER: FORWARD lo aleja de vos y BACK lo trae,
## mires a donde mires. Los tres bonos de recorrido RT son compartidos con el Player; el hang sigue
## separado porque los dos cuerpos pueden sostenerse tiempos distintos.
func _resolve_enemy_travel(profile: AttackMovementProfile) -> MoverSettings:
	return _resolve_mover(profile.enemy_travel, _profile_with_meter,
			profile.rt_travel_distance_bonus, profile.rt_travel_speed_bonus,
			profile.rt_travel_acceleration_bonus, profile.rt_enemy_hang_bonus)

## Recorrido del Enemy que la ventana vertical cobra antes del dano. Se entrega SIN resolver (tal
## cual el .tres) porque esa ventana lo pasa directo a `EnemyBase.request_mover` con su propio stun.
func enemy_travel_before_damage(profile: AttackMovementProfile) -> MoverSettings:
	if profile.enemy_travel_at != AttackMovementProfile.EnemyTravelAt.BEFORE_DAMAGE:
		return null
	return profile.enemy_travel

## True si el paso vigente saca al Enemy AL CONECTAR. Es la pregunta que separa "este golpe lo
## empuja" de "este golpe lo sostiene": un arma no puede aplicarle su hold aereo generico a un
## enemigo que este mismo golpe ya esta moviendo, porque el Floater le pelea al Mover.
##
## Es ON_HIT y no "tiene enemy_travel a secas" a proposito. Un recorrido en WINDOW_END todavia no
## salio, y el hold es justamente lo que mantiene al objetivo en su lugar hasta que salga — es el
## caso del plunge y del spike del combo aereo, que dependen de eso.
##
## Se pregunta por PASO, no por gesto: dentro de una misma secuencia los golpes que sostienen y el
## que remata son pasos distintos con perfiles distintos.
func moves_enemy_on_hit() -> bool:
	if not is_current():
		return false
	if _profile.enemy_travel == null:
		return false
	if _profile.enemy_travel_at != AttackMovementProfile.EnemyTravelAt.ON_HIT:
		return false
	return is_payable(_profile, _profile_with_meter)

## Recorrido ON_HIT: el enemigo que acaba de conectar se mueve DESPUES del dano. Lo llama
## WeaponBase._on_hit para cualquier golpe del arma, asi que un spike se prende y se apaga solo
## desde el inspector. Devuelve true si hubo Mover que pedir.
func request_enemy_travel_on_hit(hurtbox: Hurtbox) -> bool:
	var settings := _profile_enemy_travel(AttackMovementProfile.EnemyTravelAt.ON_HIT)
	if settings == null:
		return false
	_move_enemy(hurtbox.owner_node, settings)
	return true

## Cierre de la ventana de dano: arranca lo que el perfil dejo esperando a este momento — el
## recorrido del Player si lo difirio, y el del Enemy sobre TODO lo golpeado en la ventana. Es el
## plunge: arrancarlos durante el swing saca al objetivo del alcance del propio golpe.
## Tambien cobra el mover diferido de AnimationTiming.BEFORE_MOVER: la animacion ya termino,
## ahora arranca el desplazamiento del Player.
func run_window_end_travel(window_hits: Array[Hurtbox]) -> void:
	if not is_current():
		return
	var profile := _profile
	var paid := _profile_with_meter
	if not is_payable(profile, paid):
		return
	var started_deferred_player := false
	if profile.player_travel_at_window_end:
		# Se ignora el retorno: el gesto que difiere su recorrido ya no esta esperando el swing, y
		# el cierre lo avisa igual el handler de mover_finished.
		started_deferred_player = _start_player_travel(profile, paid) or started_deferred_player
	# BEFORE_MOVER: el mover del Player se difirio al cierre de la ventana de dano (la animacion
	# ya corrio). Arranca aca, despues de que el hitbox cerro y los hooks WINDOW_END ya corrieron.
	if _deferred_player_travel != null:
		_attacker.call("request_mover", _deferred_player_travel)
		_deferred_player_travel = null
		started_deferred_player = true
	if started_deferred_player and not window_hits.is_empty():
		var attacker_mover: Variant = _attacker.get("mover")
		if attacker_mover is Mover:
			(attacker_mover as Mover).mark_owner_landed_hit()
	var settings := _profile_enemy_travel(AttackMovementProfile.EnemyTravelAt.WINDOW_END)
	if settings == null:
		return
	for hurtbox in window_hits.duplicate():
		if is_instance_valid(hurtbox):
			_move_enemy(hurtbox.owner_node, settings)

## Le pide un Mover a un cuerpo golpeado, por duck typing (el dummy de pruebas no es EnemyBase).
## Si el perfil pide alinear, el objetivo se sube/baja a la altura del Player ANTES de arrancar,
## pero solo si el Mover realmente va a poder entrar: alinear a un enemigo entero seria
## teletransportarlo y dejarlo ahi parado.
func _move_enemy(target: Node, settings: MoverSettings) -> void:
	if not is_instance_valid(target) or not target.has_method("request_mover"):
		return
	if _profile.enemy_travel_aligns_y:
		if not _enemy_can_take_travel(target):
			return
		if target is Node3D and _attacker is Node3D:
			(target as Node3D).global_position.y = (_attacker as Node3D).global_position.y
	if target is EnemyBase:
		(target as EnemyBase).request_mover(settings)
	else:
		target.call("request_mover", settings)

## Mismas condiciones que EnemyBase.can_accept_vertical_control, por duck typing.
func _enemy_can_take_travel(target: Node) -> bool:
	if target.has_method("is_airborne") and not target.call("is_airborne"):
		return false
	if target.has_method("is_stunned") and not target.call("is_stunned"):
		return false
	return true

## True si el golpe en curso se hace cargo de la vertical del Player por su cuenta. Lo consultan el
## corte de momentum aereo y el air-hit-stall generico para no pisarle el Mover/Floater propio.
func overrides_air_hit() -> bool:
	return is_current() and _profile.overrides_air_hit

## El recorrido del Player cerro bien. Devuelve true la PRIMERA vez que se pregunta por un perfil
## vigente: es lo que deja que el orquestador cobre los slots diferidos una sola vez.
func consume_travel_completion() -> bool:
	if not is_current() or _profile_travel_done:
		return false
	_profile_travel_done = true
	return true

## Recorrido abortado (stun, muerte, Mover nuevo, regla del ataque): quema los slots diferidos sin
## cobrarlos. El hang del enemigo NO se toca: sigue vivo mientras dure la rutina del golpe.
func discard_deferred_travel() -> void:
	_profile_travel_done = true
	_deferred_player_travel = null

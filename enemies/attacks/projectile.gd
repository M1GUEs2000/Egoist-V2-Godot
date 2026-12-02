class_name Projectile extends Area3D
## Proyectil aislado: viaja, homing opcional, ignora al tirador y aplica dano.
##
## Parryable: el arma del player lo puede deflectar mid-flight (ver try_parry). El deflect es PURO —
## da vuelta el proyectil contra quien lo tiro y nada mas; no abre el estado VULNERABLE cian del
## parry melee. El castigo sale del propio impacto: al llegarle, el tirador come el dano y el stun
## de su tiro por el pipeline de poise de siempre. Knobs en data/deflect_tuning.tres.

## El agarre jalo al Player (ver `player_pull_speed`). Lo escucha el RangedAttack que lo disparo
## para sostenerlo despues del tiron (hold del agarre).
signal player_pulled(hurtbox: Hurtbox)
## Contacto visual: punto recortado a la malla y dirección del proyectil antes de consumirlo.
signal impact_effect(target: Node3D, point: Vector3, direction: Vector3)
## El agarre conecto contra otro enemigo: el RangedAttack que lo disparo lo jala y lo sostiene. Solo
## con `player_pull_locked`, el agarre que no se suelta.
signal enemy_pulled(enemy: EnemyBase, pull_speed: float, stop_distance: float)

## Variante de world switch: si pega al jugador, voltea el mundo de todos ademas del dano.
@export var world_switch_on_player_hit := false
## Si false el proyectil no se puede parriar: no arma su hurtbox y el arma del player lo atraviesa.
@export var parryable := true
## Que le pasa al proyectil al ser parriado. Si es null se carga el .tres compartido en _ready.
@export var deflect_tuning: DeflectTuning
## Launcher opcional del Enemy impactado. Null conserva el proyectil normal; si existe, se pide
## antes del daño con preserve_next_hit para que ese mismo impacto no cancele el ascenso.
@export var enemy_mover: MoverSettings
## Push balistico opcional del Enemy impactado: arco propio con angulo, botes y slide, en vez de la
## velocidad lineal del mover. Se pide DESPUES del daño, porque el gate de push exige el poise ya
## quebrado (ver _push_enemy). null = sin push.
##
## Es ALTERNATIVA a `enemy_mover`, no acumulativo: si estan los dos, `EnemyBase.push` cancela el
## Mover que se acaba de pedir (su arco balistico es dueño de la trayectoria). Poner uno u otro.
@export var enemy_pusher: PushSettings
## La direccion del golpe sale de la TRAYECTORIA del proyectil, no de la linea que lo une con quien
## lo tiro. Decide hacia donde retrocede el golpeado (`_apply_stun_knockback`), hacia donde se
## inclina, sobre que eje ragdollea y de que lado salen las chispas.
##
## Prenderlo en todo proyectil cuyo tirador no represente el golpe: una onda que sale de costado,
## un tiro con homing, o cualquiera deflectado (ahi el "atacante" pasa a ser el player aunque el
## proyectil venga de enfrente). Apagado, la direccion se deduce del tirador como en el melee.
@export var hit_direction_from_trajectory := false
## ATRAVIESA: en vez de morir en el primer impacto sigue viaje y puede cobrarle a varios cuerpos en
## linea. Cada uno cobra UNA sola vez (ver `_pierced`); el mundo lo sigue frenando igual, una pared
## no la atraviesa nadie. Existe para la onda de corte de la Espada, cuya forma ancha promete varios
## objetivos: un proyectil que muere en el primero desmiente lo que se ve.
@export var pierce := false

@export_group("Agarre")
## Si pega al Player, lo jala hacia el tirador a esta velocidad, en m/s (verbo `pull_toward` del
## Player, por duck typing). 0 = no jala. Lo corta el propio jugador saltando o dasheando.
@export_range(0.0, 200.0, 0.5, "suffix:m/s") var player_pull_speed := 0.0
## Distancia al tirador a la que el tiron deja al Player, en metros: frena frente a el, no encima.
@export_range(0.0, 10.0, 0.1, "suffix:m") var player_pull_stop_distance := 1.2

@export_group("VFX de impacto")
## Efecto que se instancia en cada cuerpo al que este proyectil le cobra. null = sin VFX, que es el
## default y el caso de los tiros enemigos. Contrato: one_shot/play()/finished (ver VfxInjector).
##
## Existe para que la ONDA DE CORTE de la Espada (tap X direccional) remate igual que un golpe de
## hoja: es el mismo corte, solo que sale volando. Sin esto la onda atravesaba enemigos sin dejar
## marca y el tap se sentia mas flojo que el melee aunque hiciera mas daño.
@export var hit_vfx_scene: PackedScene
## Escala del VFX de impacto al instanciarse.
@export var hit_vfx_scale := 1.0
## Cuanto se HUNDE el efecto en el cuerpo golpeado: 0 lo deja donde entro el proyectil (sobre la piel
## de la mesh), 1 lo manda al centro. Mismo criterio que WeaponTuning.hit_vfx_inset.
@export_range(0.0, 1.0) var hit_vfx_inset := 0.45

## El tiron no se suelta: el Player queda sin input hasta que lo sueltan (`pull_toward` locked). Lo
## prende el RangedAttack que lo dispara (`grab_locks_player`), no la escena del proyectil.
var player_pull_locked := false
## Cuanto adelanta el homing hacia donde VA a estar el objetivo: 0 = donde esta, 1 = intercepcion
## completa con su velocidad horizontal (ver `lead_point`). Lo pone el RangedAttack que lo dispara
## (`lead_target`); tras un deflect no adelanta.
var target_lead := 0.0

var _speed := 0.0
var _turn_rate := 0.0
var _damage := 0.0
## Golpes que le saca a un EnemyBase (su vida se mide en hits, no en el _damage del player).
var _enemy_hits := 1.0
var _stun: StunSettings
var _player_stun_push_speed := 0.0
var _player_stun_push_vertical_speed := 0.0
var _die_at := -999.0
var _velocity := Vector3.ZERO
var _target: Node3D
var _shooter: Node3D
var _deflected := false
var _hurtbox: Hurtbox
## Instance ids de lo que ya cobro, solo con `pierce`. Se anota el CUERPO (o el `owner_node` de la
## hurtbox), nunca la hurtbox: un mismo enemigo entra por las dos puertas —`body_entered` por su
## CharacterBody y `area_entered` por su Hurtbox— y sin esto cobraria dos veces por atravesarlo una.
var _pierced: Array[int] = []
var _consumed := false

func _ready() -> void:
	add_to_group("projectile")
	collision_layer = 0
	collision_mask = World.LAYER_PLAYER | World.LAYER_ENEMY | World.LAYER_HURTBOX | World.LAYER_WORLD
	monitorable = false
	if deflect_tuning == null:
		deflect_tuning = load("res://data/deflect_tuning.tres") as DeflectTuning
	if deflect_tuning == null:
		deflect_tuning = DeflectTuning.new()  # fallback defensivo si falta el .tres
	_resolve_hurtbox()
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

## El proyectil vive en collision_layer = 0: el Hitbox del arma (mask = LAYER_HURTBOX) no lo ve.
## Para que se pueda parriar necesita su propia superficie golpeable, y se arma por codigo porque
## los proyectiles se instancian por codigo (RangedAttack._build_projectile), no desde un .tscn.
## Si un projectile_scene ya trae su Hurtbox, se respeta ese.
func _resolve_hurtbox() -> void:
	for child in get_children():
		if child is Hurtbox:
			_hurtbox = child as Hurtbox
			return
	if not parryable:
		return
	var sphere := SphereShape3D.new()
	sphere.radius = deflect_tuning.hurtbox_radius
	var shape := CollisionShape3D.new()
	shape.shape = sphere
	_hurtbox = Hurtbox.new()
	_hurtbox.name = "Hurtbox"
	_hurtbox.add_child(shape)
	add_child(_hurtbox)

func launch(origin: Vector3, direction: Vector3, target: Node3D, shooter: Node3D,
		speed: float, turn_rate: float, damage: float, lifetime: float, stun: StunSettings = null,
		player_stun_push_speed := 0.0, player_stun_push_vertical_speed := 0.0) -> void:
	global_position = origin
	_target = target
	_shooter = shooter
	_speed = speed
	_turn_rate = turn_rate
	_damage = damage
	_stun = stun
	_player_stun_push_speed = player_stun_push_speed
	_player_stun_push_vertical_speed = player_stun_push_vertical_speed
	_velocity = direction.normalized() * speed
	_die_at = World.now() + lifetime
	_face_velocity()

## Lo pregunta el Hitbox del arma antes de aplicar dano (ver Hitbox._on_area_entered): true = golpe
## parriado, el arma no hace dano y el proyectil sigue vivo, ya redirigido. Solo el player deflecta —
## la hoja de un enemigo que roce el proyectil lo deja pasar — y solo una vez por proyectil.
func try_parry(source: Node, _hit_direction: Vector3 = Vector3.ZERO) -> bool:
	if not parryable or _deflected or not (source is Player):
		return false
	_deflect(source as Player)
	return true

## Da vuelta el proyectil: el player pasa a ser el tirador (y por eso lo empieza a ignorar) y el
## enemigo que lo disparo pasa a ser el objetivo del homing. Si el tirador ya murio, el rebote sale
## igual — de vuelta por donde vino, recto — en vez de comerse el parry sin efecto.
func _deflect(player: Player) -> void:
	var shooter := _shooter
	_deflected = true
	_shooter = player
	_target = shooter if is_instance_valid(shooter) else null
	_speed *= deflect_tuning.speed_multiplier
	_damage *= deflect_tuning.damage_multiplier
	_enemy_hits *= deflect_tuning.damage_multiplier
	_turn_rate = deflect_tuning.turn_rate
	_die_at = World.now() + deflect_tuning.lifetime
	var direction := -_velocity.normalized()
	if _target != null:
		var to_shooter := _aim_point(_target) - global_position
		if to_shooter.length_squared() > 0.0001:
			direction = to_shooter.normalized()
	_velocity = direction * _speed
	_face_velocity()

func _physics_process(delta: float) -> void:
	if World.now() >= _die_at:
		queue_free()
		return
	# is_instance_valid y no != null: tras un deflect el objetivo es el tirador, que puede morir
	# (o ser liberado) mientras el rebote viaja hacia el.
	if is_instance_valid(_target) and _turn_rate > 0.0:
		var lead := 0.0 if _deflected else target_lead
		var desired := lead_point(global_position, _aim_point(_target), planar_velocity(_target),
				_speed, lead) - global_position
		if desired.length_squared() > 0.0001:
			var new_dir := _velocity.normalized().slerp(desired.normalized(), clampf(deg_to_rad(_turn_rate) * delta, 0.0, 1.0))
			_velocity = new_dir.normalized() * _speed
	global_position += _velocity * delta
	_face_velocity()

## Reclama el impacto contra `target`. false = ya le cobro a ese cuerpo atravesandolo y este contacto
## no vale. Sin `pierce` siempre reclama: el proyectil muere en el primero, no hay repeticion posible.
func _claim_hit(target: Node) -> bool:
	if not pierce:
		return true
	var id := target.get_instance_id()
	if _pierced.has(id):
		return false
	_pierced.append(id)
	return true

## Cierra el impacto. El que atraviesa sigue viaje; el normal muere donde pego, como siempre.
func _consume_on_hit() -> void:
	if not pierce:
		_consumed = true
		queue_free()

func _on_body_entered(body: Node3D) -> void:
	if _consumed:
		return
	# El tirador puede haber muerto (o sido liberado) con el proyectil en vuelo: castear o pasar
	# una referencia liberada frena el juego. Sin tirador, el golpe sigue siendo de nadie.
	if not is_instance_valid(_shooter):
		_shooter = null
	if _is_shooter(body):
		return
	if not _claim_hit(body):
		return
	if body.has_method("try_defensive_parry") \
			and body.call("try_defensive_parry", _shooter, _velocity.normalized()):
		_consume_on_hit()
		return
	if body.has_method("take_damage"):
		_declare_hit_direction(body)
		_prepare_enemy_launcher(body)
		body.call("take_damage", _damage)
		if _stun != null and body.has_method("receive_stun"):
			if body is Player:
				var impact_dir := _velocity
				impact_dir.y = 0.0
				body.receive_stun(
						_stun,
						PlayerStun.Mode.PUSH,
						impact_dir.normalized() if impact_dir.length_squared() > 0.0001 else _velocity.normalized(),
						_player_stun_push_speed,
						_player_stun_push_vertical_speed)
			else:
				body.call("receive_stun", _stun)
		_push_enemy(body)
		_pull_player(body)
		if world_switch_on_player_hit and body is Player:
			WorldManager.switch_world(global_position)
		_spawn_hit_vfx(body)
		_consume_on_hit()
	elif body is EnemyBase:
		var enemy := body as EnemyBase
		var enemy_shooter := _shooter as EnemyBase
		_declare_hit_direction(enemy)
		_prepare_enemy_launcher(enemy)
		enemy.take_hit_from_enemy(_enemy_damage(), _velocity.normalized(), _stun, enemy_shooter)
		_push_enemy(enemy)
		_pull_enemy(enemy)
		_spawn_hit_vfx(enemy)
		_consume_on_hit()
	else:
		# El mundo frena a todos: `pierce` atraviesa cuerpos, no paredes.
		# ponytail: sin tipar, ver World.on_solid_floor — castear a CollisionObject3D descarta al GridMap.
		var collider = body
		if collider != null and collider.collision_layer & World.LAYER_WORLD:
			queue_free()

## Lo que le saca a un EnemyBase. Tirado por un enemigo pega su `_damage`, el mismo del Player:
## `projectile_damage` de cada capsula ya es igual a su melee (5 / 8 / 13), asi el tiro pesa lo que
## pesa su capsula (Tutupa, 2026-11-04; antes era 1 fijo). Deflectado por el Player sigue en hits.
func _enemy_damage() -> float:
	return _damage if _shooter is EnemyBase else _enemy_hits

func _on_area_entered(area: Area3D) -> void:
	if _consumed:
		return
	# El tirador puede haber muerto (o sido liberado) con el proyectil en vuelo: castear o pasar
	# una referencia liberada frena el juego. Sin tirador, el golpe sigue siendo de nadie.
	if not is_instance_valid(_shooter):
		_shooter = null
	if _is_shooter(area):
		return
	var hurtbox := area as Hurtbox
	if hurtbox == null:
		return
	if hurtbox.owner_node == self:
		return  # mi propia superficie parryable: el proyectil no se dispara a si mismo
	if not _claim_hit(hurtbox.owner_node):
		return
	if hurtbox.owner_node != null and hurtbox.owner_node.has_method("try_defensive_parry") \
			and hurtbox.owner_node.call("try_defensive_parry", _shooter, _velocity.normalized()):
		_consume_on_hit()
		return
	var enemy_shooter := _shooter as EnemyBase
	var enemy_target := hurtbox.owner_node as EnemyBase
	if enemy_shooter != null and enemy_target != null \
			and not EnemyBase.can_damage_enemy(enemy_shooter, enemy_target):
		queue_free()
		return
	var amount := _enemy_damage() if hurtbox.owner_node is EnemyBase else _damage
	_declare_hit_direction(hurtbox.owner_node)
	_prepare_enemy_launcher(hurtbox.owner_node)
	hurtbox.receive_hit(_shooter, amount, _velocity.normalized(), _stun)
	_push_enemy(hurtbox.owner_node)
	if _pull_player(hurtbox.owner_node):
		player_pulled.emit(hurtbox)
	_pull_enemy(hurtbox.owner_node)
	_spawn_hit_vfx(hurtbox.owner_node)
	_consume_on_hit()

## Remata el impacto donde se ve el cuerpo, no donde esta el proyectil. El proyectil se detecta por
## su Area3D, que es generosa: el contacto crudo cae fuera de la silueta y el efecto sale flotando al
## lado. Se recorta contra la caja de las meshes visibles y despues se hunde por `hit_vfx_inset`.
##
## El efecto cuelga del GOLPEADO para que viaje con el: un enemigo empujado o lanzado dejaria el
## remate flotando atras. Y encara la VELOCIDAD del proyectil, que aca hace de tangente del corte —
## por donde iba el filo de la onda al entrar (en el melee esa direccion sale de la estela).
func _spawn_hit_vfx(target: Node) -> void:
	if hit_vfx_scene == null and not impact_effect.has_connections():
		return
	var host := target as Node3D
	if host == null:
		return
	var bounds := VfxInjector.visible_bounds(host, global_position)
	var center := bounds.get_center()
	var contact := VfxInjector.clamp_to_bounds(global_position, bounds)
	var at := contact.lerp(center, clampf(hit_vfx_inset, 0.0, 1.0))
	var aim := _velocity.normalized() if _velocity.length_squared() > 0.000001 else Vector3.ZERO
	VfxInjector.spawn_impact(hit_vfx_scene, host, at, hit_vfx_scale, false, Color.WHITE,
			Color.WHITE, 1.0, aim)
	impact_effect.emit(host, at, aim)

## Le avisa al golpeado que este golpe viaja, asi su retroceso, inclinacion y ragdoll salen por la
## trayectoria en vez de por la linea hacia el tirador. Tiene que correr ANTES del daño: el stun se
## aplica dentro del mismo `receive_hit` y ya se lleva la direccion puesta.
func _declare_hit_direction(target: Node) -> void:
	if not hit_direction_from_trajectory or not (target is EnemyBase):
		return
	(target as EnemyBase).override_next_hit_direction(_velocity)

## Launcher del Enemy impactado. Corre ANTES del daño a proposito: le pasa el `_stun` entrante a
## `request_mover`, que consulta el poise que el golpe va a cobrar enseguida (would_break, sin
## consumirlo) en vez de exigirlo ya quebrado. `preserve_next_hit` evita que ese mismo impacto le
## cancele el ascenso.
func _prepare_enemy_launcher(target: Node) -> void:
	if enemy_mover == null or not (target is EnemyBase):
		return
	(target as EnemyBase).request_mover(enemy_mover, _stun, false, true)

## Push del Enemy impactado. Corre DESPUES del daño y el stun, al reves que el launcher de arriba:
## el gate de `EnemyBase.push` es `_breaks_poise()` SIN stun, o sea que solo mira si la reserva YA
## esta quebrada — no tiene la consulta predictiva de `request_mover`. Adelantarlo al impacto lo
## dejaba fallando en silencio contra cualquier enemigo con poise intacto, que es el caso normal.
## Es el mismo orden que el push del melee (WeaponBase._on_hit -> _push_target).
func _push_enemy(target: Node) -> void:
	if enemy_pusher == null or not (target is EnemyBase):
		return
	# Sin velocidad no hay hacia donde empujar. Antes caia a Vector3.FORWARD, que es una direccion
	# del mundo sin relacion con el disparo: el mismo tipo de fallback que miente y que ya habia
	# causado el empujon que no empujaba (ver MoverSettings.Direction).
	if _velocity.length_squared() < 0.0001:
		return
	(target as EnemyBase).push(_velocity.normalized(), enemy_pusher)

## Agarre: el Player impactado es jalado hacia el tirador. El punto destino es el tirador corrido
## `player_pull_stop_distance` hacia el Player, para que llegue frente a el y no dentro. Sin verbo
## (`pull_toward`) en el golpeado no pasa nada, como el resto de los verbos duck-typed.
## Devuelve true si pidio el tiron.
func _pull_player(target: Node) -> bool:
	if player_pull_speed <= 0.0 or not (target is Player) or not is_instance_valid(_shooter):
		return false
	if not target.has_method("pull_toward"):
		return false
	var from_shooter := (target as Node3D).global_position - _shooter.global_position
	from_shooter.y = 0.0
	var stop_point := _shooter.global_position
	if from_shooter.length_squared() > 0.0001:
		stop_point += from_shooter.normalized() * player_pull_stop_distance
	target.call("pull_toward", stop_point, player_pull_speed, player_pull_locked)
	return true

func _pull_enemy(target: Node) -> void:
	if player_pull_speed > 0.0 and player_pull_locked and not _deflected and target is EnemyBase:
		enemy_pulled.emit(target, player_pull_speed, player_pull_stop_distance)

func _is_shooter(node: Node) -> bool:
	if not is_instance_valid(_shooter) or node == null:
		return false
	return node == _shooter or _shooter.is_ancestor_of(node)

## Donde un tiro a `speed` que sale de `origin` encuentra a un blanco que esta en `point` y sigue a
## `velocity` constante (intercepcion: |point + velocity·t - origin| = speed·t, el t positivo mas
## chico). `lead` escala el adelanto: 0 = `point`, 1 = la intercepcion entera. Si el blanco escapa
## mas rapido que el tiro no hay solucion y apunta a `point`.
static func lead_point(origin: Vector3, point: Vector3, velocity: Vector3, speed: float,
		lead: float) -> Vector3:
	if lead <= 0.0 or speed <= 0.0 or velocity.length_squared() < 0.0001:
		return point
	var to := point - origin
	var a := velocity.length_squared() - speed * speed
	var b := 2.0 * to.dot(velocity)
	var c := to.length_squared()
	var t := -1.0
	if absf(a) < 0.0001:
		if b < 0.0:
			t = -c / b
	else:
		var disc := b * b - 4.0 * a * c
		if disc >= 0.0:
			var root := sqrt(disc)
			var t1 := (-b - root) / (2.0 * a)
			var t2 := (-b + root) / (2.0 * a)
			t = minf(t1, t2) if minf(t1, t2) > 0.0 else maxf(t1, t2)
	if t <= 0.0:
		return point
	return point + velocity * t * lead

## Velocidad horizontal de un blanco que se mueve como CharacterBody3D; cero para lo demas. Sin la
## vertical a proposito: un salto es una parabola, y adelantarlo en linea recta apunta al cielo.
static func planar_velocity(node: Node3D) -> Vector3:
	var body := node as CharacterBody3D
	if body == null:
		return Vector3.ZERO
	return Vector3(body.velocity.x, 0.0, body.velocity.z)

## Se apunta al torso, no a los pies: el origen del tiro tambien sale a la altura del pecho.
func _aim_point(node: Node3D) -> Vector3:
	return node.global_position + Vector3.UP * 0.8

func _face_velocity() -> void:
	if _velocity.length_squared() > 0.0001:
		look_at(global_position + _velocity.normalized(), Vector3.UP)

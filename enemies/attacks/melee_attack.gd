class_name MeleeAttack extends AttackGlue
## Combo melee del enemigo: la misma mano orbital de la Espada, pero corriendo sobre el motor
## generico de AttackGlue (AttackSequenceRunner/AttackMovement) en vez de una corutina propia.
## La banda del combo base y las de `attack_options` solo deciden cuando la IA puede elegir cada
## gesto; el dano existe exclusivamente si BladeHitbox toca un Hurtbox. Pasos, dano y stun viven en
## AttackSequence dentro de `data/enemies/attacks/`.

## Se abre/cierra junto con `_parry_window_open`; `EnemyBase.set_parry_telegraph` la escucha para
## pintar el cuerpo en verde mientras dura (ver setup()).
signal parry_window_changed(open: bool)
## Arranca la carga de un ataque (`duration` en segundos, `color` del aro; transparente = el del tuning). Quien dibuja el telegraph escucha esto y
## `charge_ended`; el ataque no sabe como se ve su carga.
signal charge_started(duration: float, color: Color)
## La carga termino: el golpe sale ya, o se cancelo (stun, muerte, rutina nueva).
signal charge_ended

## `AttackStep.choreography` del paso que da una vuelta entera.
const SPIN_CHOREOGRAPHY := &"vuelta"

@export_group("Seleccion por distancia")
## Distancia minima del combo base. Las variantes declaran su propia banda.
@export var min_attack_range := 0.0
## Distancia maxima del combo base. La IA solo decide; el dano sigue siendo contacto fisico.
@export var attack_range := 1.8
## Peso relativo del combo base cuando comparte banda con una variante.
@export_range(0.0, 20.0, 0.1) var selection_weight := 1.0
## Gestos melee adicionales con banda, peso, carga y movimiento propios.
@export var attack_options: Array[EnemyMeleeAttackOption] = []

@export_group("Ejecucion")
@export var attack_damage := 10.0
@export var attack_cooldown := 1.0
## Duracion (s) del tween visual de cada swing/estocada. Independiente del `step_time` de
## `combo_sequence`: ese decide el ritmo total del paso (swing + hueco antes del siguiente), esto
## decide cuanto tarda la mano en recorrer su arco.
@export var attack_swing_time := 0.25
## Segundos de recovery tras completar el combo entero.
@export var attack_combo_recovery := 0.2
## La secuencia de golpes del combo: un AttackStep por swing/estocada, con su AttackClip
## (hitbox_open/hitbox_close), damage_scale y stun propios. Ver data/enemies/attacks/.
@export var combo_sequence: AttackSequence
## Segundos de ventana de parry, contados desde el inicio del swing/estocada (no centrada).
@export var parry_window_duration := 0.25
@export var stun: StunSettings
## Radio de la mano orbital. Igual que WeaponTuning.hand_radius de la Espada.
@export var hand_radius := 1.0
## Altura de la mano respecto al origen del enemigo, en metros.
@export var hand_height := 0.9
## Pose lateral de reposo de la mano, en grados.
@export var hand_rest_yaw := -80.0
## Arco de los dos primeros swings del combo, en grados.
@export var combo_swing_angle := 140.0
## Metros extra que se extiende la mano durante las estocadas 3 y 4.
@export var thrust_reach := 0.8
## Escala del radio de la hoja (`BladeHitbox`, si es esfera) en los pasos con
## `requires_previous_hit`: los remates de un golpe que ya conecto. El dash que eleva barre metros
## con la hoja y no falla; los golpes de arriba la dejan quieta y el elevado queda a ~2 m, afuera.
## Con esto el remate alcanza lo que el golpe que lo habilito alcanzo. 1 = la hoja de siempre.
@export_range(1.0, 4.0, 0.05) var follow_up_blade_scale := 1.0

@export_group("Efectos")
## Arma de la que el enemigo toma sus efectos: la slash card de cada animacion (`slash_by_clip`) y
## el impacto al conectar (`hit_vfx_*`). Por defecto la Espada del Player: el enemigo pega con su
## mismo combo terrestre, asi que dibuja los mismos cortes. Vacio = sin efectos.
@export var vfx_tuning: WeaponTuning = preload("res://data/weapons/sword/sword_tuning.tres")
## Opacidad de la slash card que el enemigo toma prestada del Player (`slash_by_clip`), mas baja
## para que su corte se lea como amenaza sin tapar la pelea. Un paso con su propia carta
## (`AttackStep.slash`) conserva la opacidad que trae esa escena.
@export_range(0.0, 1.0, 0.01) var slash_opacity := 0.5
## true = la slash card de cada golpe se escala para que su borde exterior llegue justo hasta donde
## llega la hoja (`BladeHitbox` con la mano en reposo, `hand_radius`), en vez de usar la `scale` de
## su SlashPlacement. Asi el corte que se ve es el alcance real: agrandar la hoja agranda la carta.
## Apagado (el de siempre) = la `scale` del `.tres` manda.
@export var slash_fits_blade := false

## Delegar en `is_chain_playing()` (AttackGlue) evita un bool propio que se pueda desincronizar
## del runner: GroundedEnemy lo lee por duck typing (`attack.get("is_attacking")`).
var is_attacking: bool:
	get:
		return is_in_opening_windup or is_chain_playing()
## True solo mientras dura el paso en curso (swing o estocada). Entre pasos es false: ahi es donde
## la IA puede corregir su orientacion (ver GroundedEnemy.combo_turn_speed).
var is_in_swing := false
## El primer golpe de un reactivo sostiene esta fase tras mostrar la pose inicial. El visual usa
## esta senal para pausar su clip de ataque sin adivinar tiempos ni estados de IA.
var is_in_opening_windup := false

var _owner: EnemyBase
var _target: Node3D
var _last_attack := -999.0
var _parry_window_open := false
var _parried_this_swing := false
var _last_parry_point := Vector3.ZERO
var _swing_tween: Tween
var _thrust_from := Quaternion.IDENTITY
var _current_sequence: AttackSequence
## Invalida la corutina de tracking de `is_in_swing`/parry de un paso anterior si uno nuevo arranca.
var _step_track_id := 0
## Ultimo clip de ataque que arranco: de su nombre sale la slash card del swing. Se consume al abrir
## la ventana, asi una ventana sin clip nuevo no repite el arco anterior.
var _last_clip: AttackClip
## Carta propia del paso en curso (`AttackStep.slash`); pisa la que el arma le da a su animacion.
var _pending_slash: SlashPlacement
## Arco de slash del swing en curso: el impacto se cruza perpendicular a el, como en el Player.
var _slash_arc: Node3D
## Metros desde el eje del enemigo hasta el borde exterior de la hoja en reposo (slash_fits_blade).
var _blade_reach := 0.0
## Radio exterior de cada escena de slash a escala 1, medido una vez de su malla.
static var _arc_radius_by_scene := {}
## Esfera propia de la hoja (duplicada: la del .tscn la comparten todas las instancias) y su radio
## de escena, para `follow_up_blade_scale`.
var _blade_sphere: SphereShape3D
var _blade_base_radius := 0.0

@onready var _hand: Node3D = $Hand
@onready var _pivot: Node3D = $Hand/Pivot

func _ready() -> void:
	super._ready()
	_hand.position = Vector3.UP * hand_height
	_reset_hand()
	_blade_reach = _measure_blade_reach()
	var blade_shape := _blade_hitbox.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if blade_shape != null and blade_shape.shape is SphereShape3D:
		_blade_sphere = blade_shape.shape.duplicate() as SphereShape3D
		blade_shape.shape = _blade_sphere
		_blade_base_radius = _blade_sphere.radius

func apply_step_hit_profile(step: AttackStep) -> void:
	super.apply_step_hit_profile(step)
	_set_blade_scale(follow_up_blade_scale if step.requires_previous_hit else 1.0)

func reset_hit_profile() -> void:
	super.reset_hit_profile()
	_set_blade_scale(1.0)

func _set_blade_scale(factor: float) -> void:
	if _blade_sphere != null:
		_blade_sphere.radius = _blade_base_radius * factor

func setup(body: EnemyBase) -> void:
	_owner = body
	_configure_engine(body)
	_blade_hitbox.source = body
	_blade_hitbox.damage = attack_damage
	_blade_hitbox.stun = stun
	_blade_hitbox.can_be_parried = false
	_blade_hitbox.landed.connect(register_step_hit.unbind(1))
	_blade_hitbox.landed.connect(_spawn_hit_vfx.unbind(1))
	visual_clip_started.connect(func(clip: AttackClip) -> void: _last_clip = clip)
	parry_window_changed.connect(body.set_parry_telegraph)
	# Nada corre `_can_continue()` por fuera de la secuencia (a diferencia del `_run_combo` viejo,
	# que lo chequeaba el mismo cada frame): un stun o la muerte a mitad de combo cancelan la
	# rutina activa por señal, no por polling.
	body.stun_started.connect(_on_owner_disrupted.unbind(1))
	var health := body.get_node_or_null("Health") as Health
	if health != null:
		health.died.connect(_on_owner_disrupted)

func _on_owner_disrupted() -> void:
	if is_attacking:
		cancel_routines()

func try_attack(target: Node3D, opening_windup := 0.0) -> bool:
	if not _can_start_attack():
		return false
	var distance := _flat_distance_to(target)
	if selection_weight_at_distance(distance) <= 0.0:
		return false
	var option := _choose_option(distance)
	var sequence := option.sequence if option != null else combo_sequence
	if sequence == null or sequence.steps.is_empty():
		return false
	_target = target
	var own_windup := option.windup if option != null else 0.0
	_run_melee_sequence(_owner.charge_time(maxf(own_windup, opening_windup)), sequence, option)
	return true

## Dash aereo fuera del sorteo: lo pide el esquive saltando (`GroundedEnemy.evade_leap_*`) con el
## enemigo ya en el aire, donde `try_attack` no deja atacar. Sin carga, banda ni cooldown: sale el
## lunge aereo de `option` hacia el objetivo y corre su `lunge_air_sequence`.
func try_air_dash(target: Node3D, option: EnemyMeleeAttackOption) -> bool:
	if _owner == null or target == null or is_attacking:
		return false
	if option == null or option.lunge_air_sequence == null or option.lunge_air_sequence.steps.is_empty():
		return false
	if not _owner.can_receive_hit() or _owner.is_stunned():
		return false
	_target = target
	_run_air_dash(option)
	return true

func _run_air_dash(option: EnemyMeleeAttackOption) -> void:
	var id := begin_routine()
	_current_sequence = option.lunge_air_sequence
	if _owner.has_method("begin_air_attack_lunge"):
		_owner.call("begin_air_attack_lunge", _target.global_position, option.lunge_max_distance,
				option.lunge_stop_distance, _owner.attack_time(option.lunge_duration),
				_owner.attack_time(option.lunge_air_hang))
	await run_attack_sequence(&"melee", option.lunge_air_sequence, false, false, 0, false)
	if is_routine_current(id):
		_last_attack = World.now()
		_current_sequence = null

func can_attack_at_distance(distance: float) -> bool:
	return _selection_weight_in_band(distance) > 0.0

func selection_weight_at_distance(distance: float, ready_only := false) -> float:
	if ready_only and not _can_start_attack():
		return 0.0
	return _selection_weight_in_band(distance)

func max_attack_range() -> float:
	var result := attack_range
	for option in attack_options:
		if option != null and option.sequence != null and option.selection_weight > 0.0:
			result = maxf(result, option.max_distance)
	return result

func spacing_range() -> float:
	return attack_range

## Mayor alcance al que vale la pena acercarse desde `distance`. Las bandas cuyo minimo queda
## mas lejos que el agente se ignoran: acercarse nunca puede volverlas legales.
func approach_range_from(distance: float) -> float:
	var result := attack_range if min_attack_range <= distance and attack_range < distance else 0.0
	for option in attack_options:
		if option == null or option.sequence == null or option.selection_weight <= 0.0 \
				or option.min_distance > distance or option.max_distance >= distance:
			continue
		result = maxf(result, option.max_distance)
	return result

func active_sequence() -> AttackSequence:
	return _current_sequence if _current_sequence != null else combo_sequence

## Detecta si este ataque esta en su ventana de parry (mid-swing) y, si si, lo consume: corta la
## hoja y devuelve true. NO aplica el stun — de eso se encarga EnemyBase.resolve_parry (necesita el
## arma del player para el poise). Lo llama GroundedEnemy.try_parry al recibir un golpe en ventana.
## Un swing que ya conecto no se parrea: el golpe llego primero, y un parry nunca viene con daño.
func try_parry() -> bool:
	if not is_parry_window_open() or not is_chain_playing() or _owner == null 			or _blade_hitbox.has_landed():
		return false
	_parried_this_swing = true
	# Capturado ANTES del reset: _reset_hand() vuelve la mano (y la hitbox) a la pose de reposo,
	# asi que este es el ultimo instante en que la posicion refleja el CHOQUE real de las armas.
	_last_parry_point = _blade_hitbox.global_position
	_set_parry_window_open(false)
	_blade_hitbox.end_swing()
	_reset_hand()
	return true

## Corta el golpe cuando el Player lo parrea defensivamente en su ventana RT (incluso si la ventana
## ofensiva del swing ya habia cerrado al momento del contacto).
func on_defensive_parried() -> bool:
	if not is_attacking and not is_chain_playing() and not _blade_hitbox.monitoring:
		return false
	_parried_this_swing = true
	_last_parry_point = _blade_hitbox.global_position
	_set_parry_window_open(false)
	end_damage_window()
	_reset_hand()
	return true

## La ventana de parry del swing en curso esta abierta y nadie la consumio todavia.
func is_parry_window_open() -> bool:
	return _parry_window_open and not _parried_this_swing

## Punto de contacto de ESTA arma en el ultimo parry resuelto (mundo). Lo lee
## GroundedEnemy.try_parry para que WeaponBase pueda nacer el VFX del parry donde CHOCARON las dos
## armas en vez del centro del cuerpo (ver WeaponBase._parry_vfx_point).
func parry_contact_point() -> Vector3:
	return _last_parry_point

func _set_parry_window_open(open: bool) -> void:
	if _parry_window_open == open:
		return
	_parry_window_open = open
	_blade_hitbox.set_parryable(open)
	parry_window_changed.emit(open)

func _run_melee_sequence(opening_windup: float, sequence: AttackSequence,
		option: EnemyMeleeAttackOption) -> void:
	var id := begin_routine()
	_current_sequence = sequence
	is_in_opening_windup = opening_windup > 0.0
	if is_in_opening_windup:
		charge_started.emit(opening_windup,
				option.charge_color if option != null else Color.TRANSPARENT)
	var windup_elapsed := 0.0
	while windup_elapsed < opening_windup:
		if not is_routine_current(id):
			is_in_opening_windup = false
			charge_ended.emit()
			return
		await get_tree().physics_frame
		windup_elapsed += get_physics_process_delta_time()
	if opening_windup > 0.0:
		charge_ended.emit()
	is_in_opening_windup = false
	if not is_routine_current(id):
		return
	if _begin_option_lunge(option) and option.lunge_air_sequence != null:
		sequence = option.lunge_air_sequence
		_current_sequence = sequence
	await run_attack_sequence(&"melee", sequence, false, false, 0, false)
	if is_routine_current(id):
		_last_attack = World.now()
		_current_sequence = null

func _can_start_attack() -> bool:
	return _owner != null and _owner.can_attack() and not is_attacking \
			and World.now() - _last_attack >= _owner.attack_time(attack_cooldown)

func _selection_weight_in_band(distance: float) -> float:
	var total := selection_weight if distance >= min_attack_range and distance <= attack_range else 0.0
	for option in attack_options:
		if option != null and option.sequence != null and option.contains_distance(distance):
			total += option.selection_weight
	return maxf(0.0, total)

## `null` representa el combo base. Solo se llama despues de comprobar que el peso total es > 0.
func _choose_option(distance: float) -> EnemyMeleeAttackOption:
	var base_weight := selection_weight \
			if distance >= min_attack_range and distance <= attack_range else 0.0
	var roll := randf() * _selection_weight_in_band(distance)
	if roll < base_weight:
		return null
	roll -= base_weight
	for option in attack_options:
		if option == null or option.sequence == null or not option.contains_distance(distance):
			continue
		if roll < option.selection_weight:
			return option
		roll -= option.selection_weight
	return null

func _flat_distance_to(target: Node3D) -> float:
	var offset := target.global_position - _owner.global_position
	offset.y = 0.0
	return offset.length()

## Arranca el lunge de la opcion. Devuelve true si salio AEREO (ver
## `EnemyMeleeAttackOption.lunge_air_enabled`): ahi la opcion corre su `lunge_air_sequence`.
func _begin_option_lunge(option: EnemyMeleeAttackOption) -> bool:
	if option == null or option.lunge_max_distance <= 0.0 or _target == null:
		return false
	if option.lunge_air_enabled and _target_is_airborne(option.lunge_air_min_height) \
			and _owner.has_method("begin_air_attack_lunge"):
		if _owner.call("begin_air_attack_lunge", _target.global_position,
				option.lunge_max_distance, option.lunge_stop_distance,
				_owner.attack_time(option.lunge_duration), _owner.attack_time(option.lunge_air_hang)):
			return true
	if _owner.has_method("begin_attack_lunge"):
		var duration: float = _owner.attack_time(option.lunge_duration)
		var tracking := _tracks_lunge_target(option)
		var aim := _target.global_position
		if tracking:
			aim += Projectile.planar_velocity(_target) * duration * option.lunge_track_lead
		_owner.call("begin_attack_lunge", aim, option.lunge_max_distance,
				option.lunge_stop_distance, duration,
				option.lunge_pass_distance if option.lunge_pass_through else -1.0)
		if tracking and _owner.has_method("track_attack_lunge"):
			_owner.call("track_attack_lunge", _target, option.lunge_track_turn_rate,
					option.lunge_stop_distance)
	return false

## El lunge sigue al blanco solo contra otro enemigo: contra el Player la direccion queda fija al
## salir, para que se pueda esquivar (pedido de Tutupa 2026-10-28).
func _tracks_lunge_target(option: EnemyMeleeAttackOption) -> bool:
	return option.lunge_track_turn_rate > 0.0 and _target != null \
			and not _target.is_in_group(&"player")

## El objetivo salto: sin piso bajo los pies y al menos `min_height` por encima de los del
## atacante. Las dos cosas: parado en una cornisa alta no cuenta, y un saltito a ras tampoco.
func _target_is_airborne(min_height: float) -> bool:
	if not is_instance_valid(_target):
		return false
	if _target.global_position.y - _owner.global_position.y < min_height:
		return false
	var body := _target as CharacterBody3D
	return body == null or not World.on_solid_floor(body)

# ---- Efectos: los mismos del Player (WeaponBase), con la carta mas tenue ----

## Un paso con `slash` propio lo deja anotado para su swing, como WeaponBase.
func begin_sequence_step_damage_window(step: AttackStep, duration: float,
		runs_profile_hooks: bool, clip: AttackClip) -> void:
	_pending_slash = step.resolved_slash()
	# Un paso sin animacion (AttackClip de nombre vacio) nunca emite `visual_clip_started`, asi que
	# su carta propia se perdia: el clip del paso ya trae la ventana, alcanza con anotarlo.
	if clip != null and clip.clip == &"":
		_last_clip = clip
	super.begin_sequence_step_damage_window(step, duration, runs_profile_hooks, clip)

## Al abrir la hoja sale la slash card del paso, o si no trae, la de su animacion en el arma, igual
## que en el Player (WeaponBase._begin_swing_slash): barre lo que el clip tiene abierto el hitbox.
func _on_damage_window_opened() -> void:
	var clip := _last_clip
	var own := _pending_slash
	_last_clip = null
	_pending_slash = null
	_slash_arc = null
	if clip == null or _owner == null:
		return
	var placement := own
	if placement == null and vfx_tuning != null:
		placement = vfx_tuning.slash_by_clip.get(clip.clip) as SlashPlacement
	if placement == null or placement.scene == null:
		return
	var window := clip.open_seconds(clip.duration) if clip.duration > 0.0 else 0.0
	_slash_arc = _spawn_slash(placement, window, clip.play_backwards, own == null)

## Mismo armado que WeaponBase._spawn_slash, contra el cuerpo del enemigo en vez del Player.
## `borrowed` = la carta es la del Player: se atenua con `slash_opacity`.
func _spawn_slash(placement: SlashPlacement, window_time: float, flip: bool,
		borrowed: bool) -> Node3D:
	var arc := placement.scene.instantiate() as Node3D
	if arc == null:
		return null
	if "sweep_time" in arc and window_time > 0.0:
		arc.set("sweep_time", window_time * placement.sweep_scale)
	if borrowed and "opacity" in arc:
		arc.set("opacity", slash_opacity)
	# Se cuelga antes de ubicarla: su _ready arma las capas, y recien ahi se le puede medir el radio.
	if placement.follow_player:
		_owner.add_child(arc)
	else:
		_owner.get_parent().add_child(arc)
	var size := placement.scale
	if slash_fits_blade and _blade_reach > 0.0:
		var radius := _arc_outer_radius(placement.scene, arc)
		if radius > 0.0:
			size = _blade_reach / radius
	var local := Transform3D(Basis.from_euler(placement.rotation_degrees * (PI / 180.0)),
			placement.offset)
	local = local.scaled_local(Vector3(-1.0 if placement.mirror != flip else 1.0, 1.0, 1.0) * size)
	if placement.follow_player:
		arc.transform = local
	else:
		arc.global_transform = _owner.global_transform * local
	return arc

## Borde exterior de la hoja medido desde el eje del enemigo, con la mano en reposo: la caja de cada
## shape del BladeHitbox llevada al espacio de la mano, donde afuera es -Z.
func _measure_blade_reach() -> float:
	var reach := 0.0
	for child in _blade_hitbox.get_children():
		var shape := child as CollisionShape3D
		if shape == null or shape.shape == null:
			continue
		var to_hand := _pivot.transform * _blade_hitbox.transform * shape.transform
		var box := to_hand * shape.shape.get_debug_mesh().get_aabb()
		reach = maxf(reach, -box.position.z)
	return reach

## Radio exterior del arco a escala 1, en su plano (XZ). Se mide de las mallas que el arco dejo
## visibles, recien colgado y todavia sin escalar, y se guarda por escena.
static func _arc_outer_radius(scene: PackedScene, arc: Node3D) -> float:
	if _arc_radius_by_scene.has(scene):
		return _arc_radius_by_scene[scene] as float
	var radius := 0.0
	var to_arc := arc.global_transform.affine_inverse()
	for node in arc.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if not mesh.visible or mesh.mesh == null:
			continue
		var box := to_arc * mesh.global_transform * mesh.get_aabb()
		radius = maxf(radius, maxf(maxf(absf(box.position.x), absf(box.end.x)),
				maxf(absf(box.position.z), absf(box.end.z))))
	_arc_radius_by_scene[scene] = radius
	return radius

## El impacto que pinta el Player al conectar, ahora sobre quien recibe el golpe del enemigo. Nace
## donde toco la hoja recortado contra lo que se ve del cuerpo, hundido `hit_vfx_inset` hacia su
## centro, y cuelga del golpeado para viajar con el si sale empujado.
func _spawn_hit_vfx(hurtbox: Hurtbox) -> void:
	if vfx_tuning == null or vfx_tuning.hit_vfx_scene == null or hurtbox == null:
		return
	var host := hurtbox.owner_node as Node3D
	if host == null:
		return
	var bounds := VfxInjector.visible_bounds(host, hurtbox.global_position)
	var center := bounds.get_center()
	for child in hurtbox.get_children():
		var shape := child as CollisionShape3D
		if shape != null and not shape.disabled:
			center = shape.global_position
			break
	var contact := VfxInjector.clamp_to_bounds(_blade_hitbox.global_position, bounds)
	var point := contact.lerp(center, clampf(vfx_tuning.hit_vfx_inset, 0.0, 1.0))
	VfxInjector.spawn_impact(vfx_tuning.hit_vfx_scene, host, point, vfx_tuning.hit_vfx_scale,
			false, Color.WHITE, Color.WHITE, 1.0, _hit_vfx_aim())

## Con el arco vivo el impacto se cruza perpendicular a la carta (su Y local), como en el Player;
## sin arco, hacia donde encara el enemigo.
func _hit_vfx_aim() -> Vector3:
	if is_instance_valid(_slash_arc):
		return _slash_arc.global_basis.y.normalized()
	return -_owner.global_basis.z if _owner != null else Vector3.ZERO

# ---- Ganchos que AttackGlue/AttackSequenceRunner piden overrideados ----

func swing_time() -> float:
	return attack_swing_time

func combo_recovery() -> float:
	return attack_combo_recovery

func attack_speed() -> float:
	return _owner.attack_speed if _owner != null else 1.0

func default_hit_damage() -> float:
	return attack_damage

func default_hit_stun() -> StunSettings:
	return stun

## Un enemigo no alimenta el combo global del Player (ver AttackGlue.registers_combo_hit).

## Arranca el swing/estocada del paso (misma coreografia terrestre de Sword: swing, swing,
## estocada, estocada) y trackea `is_in_swing`/la ventana de parry por la duracion real del paso.
func on_sequence_step(step: AttackStep, chain_step: int, _finisher: bool, duration: float) -> void:
	_parried_this_swing = false
	if step.choreography == SPIN_CHOREOGRAPHY:
		_play_spin(duration)
	else:
		_set_combo_start_pose(chain_step)
		_play_combo_step(chain_step)
	_track_step_window(duration)

## `is_in_swing` y la ventana de parry ya no se leen de un `progress` calculado a mano frame a
## frame: se derivan de la misma `duration` que ya resolvio el runner para este paso, en una
## corutina propia que un paso nuevo invalida por id.
func _track_step_window(duration: float) -> void:
	_step_track_id += 1
	var id := _step_track_id
	is_in_swing = true
	# La ventana arranca al inicio mismo del paso (no centrada): dura parry_window_duration
	# segundos desde el frame 0 del swing/estocada.
	var open_at := 0.0
	var close_at := minf(duration, parry_window_duration)
	await wait_seconds(open_at)
	if id != _step_track_id:
		return
	if not _parried_this_swing:
		_set_parry_window_open(true)
	await wait_seconds(maxf(0.0, close_at - open_at))
	if id != _step_track_id:
		return
	_set_parry_window_open(false)
	await wait_seconds(maxf(0.0, duration - close_at))
	if id != _step_track_id:
		return
	is_in_swing = false

## Lo que hay que soltar al arrancar una rutina nueva (stun/muerte a mitad de combo, o el proximo
## `try_attack`): invalida el tracking de `is_in_swing`/parry en curso y devuelve la mano a reposo.
func _on_routine_begin() -> void:
	_step_track_id += 1
	_current_sequence = null
	is_in_opening_windup = false
	if _owner != null and _owner.has_method("cancel_attack_lunge"):
		_owner.call("cancel_attack_lunge")
	_kill_swing_tween()
	_reset_hand()
	_set_parry_window_open(false)
	is_in_swing = false

## Misma coreografía terrestre de Sword: swing, swing, estocada, estocada.
func _play_combo_step(step: int) -> void:
	var half := deg_to_rad(combo_swing_angle * 0.5)
	match step:
		1:
			_play_swing(Quaternion(Vector3.UP, -half), Quaternion(Vector3.UP, half))
		2:
			_play_swing(Quaternion(Vector3.UP, half), Quaternion(Vector3.UP, -half))
		_:
			_play_thrust()

func _set_combo_start_pose(step: int) -> void:
	if step == 1:
		_hand.quaternion = Quaternion(Vector3.UP, -deg_to_rad(combo_swing_angle * 0.5))
	elif step == 2:
		_hand.quaternion = Quaternion(Vector3.UP, deg_to_rad(combo_swing_angle * 0.5))
	else:
		_hand.quaternion = _hand_rest()
		_set_hand_radius(hand_radius)

## La hoja da una vuelta entera alrededor del cuerpo mientras dura el paso.
func _play_spin(duration: float) -> void:
	_kill_swing_tween()
	_set_hand_radius(hand_radius)
	_swing_tween = create_tween()
	_swing_tween.tween_method(_set_spin_angle, 0.0, TAU, duration)
	_swing_tween.tween_callback(_reset_hand)

func _set_spin_angle(angle: float) -> void:
	_hand.quaternion = Quaternion(Vector3.UP, angle)

func _play_thrust() -> void:
	_kill_swing_tween()
	_thrust_from = _hand_rest()
	_swing_tween = create_tween()
	_swing_tween.tween_method(_set_thrust_progress, 0.0, 1.0, attack_swing_time / maxf(0.05, attack_speed()))
	_swing_tween.tween_callback(_reset_hand)

func _set_thrust_progress(progress: float) -> void:
	_hand.quaternion = _thrust_from.slerp(Quaternion.IDENTITY, minf(1.0, progress * 2.0))
	_set_hand_radius(hand_radius + thrust_reach * sin(progress * PI))

func _play_swing(from: Quaternion, to: Quaternion) -> void:
	_kill_swing_tween()
	_hand.quaternion = from
	_swing_tween = create_tween()
	_swing_tween.tween_property(_hand, "quaternion", to, attack_swing_time / maxf(0.05, attack_speed()))
	_swing_tween.tween_callback(_reset_hand)

func _hand_rest() -> Quaternion:
	return Quaternion(Vector3.UP, deg_to_rad(hand_rest_yaw))

func _set_hand_radius(radius: float) -> void:
	_pivot.position = Vector3(0.0, 0.0, -radius)

func _reset_hand() -> void:
	_hand.quaternion = _hand_rest()
	_set_hand_radius(hand_radius)

func _kill_swing_tween() -> void:
	if _swing_tween != null and _swing_tween.is_valid():
		_swing_tween.kill()

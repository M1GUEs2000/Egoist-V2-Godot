class_name Sword extends WeaponBase
## Espada (bóveda: Armas/Espada): tap = combo de 4 + rama espera + sweet spot;
## Y cargado = tajos proyectados. X cargado = dash ofensivo (gasta 1 barra).
## Swings 100% procedurales (tweens de quaternion sobre la Hand), SIN AnimationPlayer.
## Los combos son DATOS: SwordTuning.ground_combo / air_combo los declaran paso por paso y el motor
## de WeaponBase (run_attack_sequence) los recorre. Acá quedan los especiales y los arcos de mano.
# ponytail: personalidades X/Y como funcs aquí; extraer strategy cuando exista la 2ª arma.

const AttackProbeDebug := preload("res://combat/attack_probe_debug.gd")

# Clips UAL2 del plan de la bóveda (Animacion Espada) — nombres verificados contra el .glb.
const ANIM_REGULAR_A := &"Sword_Regular_A"
const ANIM_REGULAR_B := &"Sword_Regular_B"
const ANIM_REGULAR_C := &"Sword_Regular_C"
const ANIM_DASH := &"Sword_Dash"
const ANIM_HEAVY := &"Sword_Heavy_Combo"
# Sword_Launcher (golpe vertical terrestre) no es constante: lo declara el AttackClip de cada gesto.
# El recorte del descenso neutro Y vive en su AttackClip.

## El paso en curso dispara la onda circular y no el tajo (`choreography = &"ring_wave"`). Se anota en
## on_sequence_step porque el disparo llega diferido (`projectile_at`) y sin el paso.
var _ring_wave_step := false
## La onda del paso en curso sale al aterrizar si el golpe es un slam.
var _ring_wave_slam := false
## La onda del slam quedo armada en el aire: sale cuando el Mover del Player frena contra el piso
## (`_on_player_mover_finished` con FLOOR), no a un tiempo fijo del clip.
var _ring_wave_on_landing := false
var _charged_x_dash_id := 0
var _charged_x_dash_connected := false
var _charged_x_dash_direction := Vector3.FORWARD
var _charged_x_dash_window_active := false
## Objetivo del X cargado aereo (hard o soft), capturado al soltar la carga. El recorrido lo
## persigue; null = recto.
var _charged_x_target: Node3D
## `_charged_x_hits` es el `_already_hit` del hitbox (share_already_hit).
var _charged_x_hits: Array[Hurtbox] = []
## Donde estaba el barrido el frame anterior: cada frame barre desde ahi hasta donde esta ahora.
var _charged_x_sweep_from := Vector3.ZERO
var _air_charged_x_sweep := CapsuleShape3D.new()
## X cargado de SUELO (corte pasante, ver `_begin_ground_charged_x_window`). Reusa la esfera del
## dash aereo, pero no se corta en el primer impacto: le pega una vez a cada Hurtbox del
## camino. `_ground_charged_x_hits` es el MISMO array que `_already_hit` del hitbox (share_already_hit),
## asi el Area3D y el barrido no pueden cobrar dos veces al mismo enemigo.
var _ground_charged_x_id := 0
var _ground_charged_x_active := false
var _ground_charged_x_sweet := false
var _ground_charged_x_hits: Array[Hurtbox] = []
var _ground_charged_x_stun: StunSettings
## Dash aereo: el objetivo es un lock-on duro, y entonces solo a el se lo atraviesa.
var _charged_x_marked := false
var _charged_x_dash_sweet := false
var _directional_x_effect_routine := -1
var _extension_aim_active := false
var _extension_target: Node3D
var _extension_vfx: VfxLightBlade
var _extension_growing := false
var _extension_reach := 0.0
var _extension_rt := false
var _extension_tip_triggered := false
var _extension_tip_active := false
var _extension_push_direction := Vector3.FORWARD
var _extension_rest_pose: Transform3D
var _extension_local_pommel: Vector3
var _thrust_sphere := SphereShape3D.new()
var _extension_box := BoxShape3D.new()
var _extension_tip_sphere := SphereShape3D.new()
var _heavy_extension_capsule := CapsuleShape3D.new()
var _heavy_extension_active := false
var _heavy_blade_rest_position: Vector3
## Routine ID de la corrida de tap atras + Y aereo (plunge). Al terminarse, se solicita al Player un
## congelamiento que lo mantiene suspendido hasta pisar o cancelar con dash.
var _plunge_routine_id := -1
## Lo que toco la estocada de Atrás + X con RT: son los enganchados del agarre.
var _back_x_grab_targets: Array[Hurtbox] = []
# Estiramiento del hitbox del hachazo aéreo (ver air_finisher_hitbox_v_scale): la cápsula de
# la hoja se alarga mientras dura el golpe. Shape propio duplicado en setup() (el .tscn comparte
# el recurso entre instancias). El disco aéreo ya no existe (2026-08-03): en aire golpea la
# hoja real, así que el alcance extra sale de la propia hoja. Una cápsula por hoja (light y heavy):
# se estiran las dos, solo pega la que esté prendida.
var _blade_capsules: Array[CapsuleShape3D] = []
var _blade_base_heights: Array[float] = []
## Hoja del golpe que viene: false = light (X), true = heavy (Y). La elige cada entrada de ataque
## segun su boton (`_use_blade`) y se aplica al empezar el paso siguiente (apply_step_hit_profile):
## asi un Y a mitad de un golpe de X no le cambia la hitbox al golpe que ya esta saliendo.
var _heavy_blade := false
## El paso difiere el golpe hasta el cierre del Mover. La sonda puede cerrar el recorrido antes.
var _dash_impact_probe := false
var _dash_impact_scan_id := 0
var _attack_probe_debug: AttackProbeDebug

@onready var _vertical_hitbox: Hitbox = $VerticalHitbox
@onready var _charged_x_dash_hitbox: Hitbox = $ChargedXDashHitbox
@onready var _charged_x_dash_shape: CollisionShape3D = $ChargedXDashHitbox/CollisionShape3D
@onready var _charged_x_dash_sweep: ShapeCast3D = $ChargedXDashSweep
@onready var _light_blade_shape: CollisionShape3D = $Hand/Pivot/BladeHitbox/CollisionShape3D
@onready var _heavy_blade_shape: CollisionShape3D = $Hand/Pivot/BladeHitbox/HeavyCollisionShape3D
@onready var _thrust_hitbox: Hitbox = $ThrustHitbox
@onready var _thrust_shape: CollisionShape3D = $ThrustHitbox/CollisionShape3D
@onready var _extension_tip_hitbox: Hitbox = $ExtensionTipHitbox
@onready var _extension_tip_shape: CollisionShape3D = $ExtensionTipHitbox/CollisionShape3D
@onready var _sword_pivot: Node3D = $Hand/Pivot
@onready var _blade_pommel: Marker3D = $Hand/Pivot/BladeMesh/Pommel
@onready var _blade_tip: Marker3D = $Hand/Pivot/BladeMesh/TrailTip
## Los dos modelos de hoja: la verde es la Espada de siempre (X) y la rosa de obsidiana sale en todo
## golpe de Y (ver _show_blade).
@onready var _blade_light_model: Node3D = $Hand/Pivot/BladeMesh/EspadaVerde
@onready var _blade_heavy_model: Node3D = $Hand/Pivot/BladeMesh/EspadaRosa
## La hoja que se VE ahora: true = la rosa. Vuelve a la verde cuando el gesto de Y termina.
var _shown_heavy := false

func setup(player: Player) -> void:
	super.setup(player)
	setup_vertical_hitbox(_vertical_hitbox, _t().vertical_hitbox_deals_damage, tuning.stun)
	# El golpe vertical terrestre (cargado Y) SI se parria: clavarlo en un enemigo atacando cuenta como
	# parry (usa parry_poise_charged_y). setup_vertical_hitbox lo deja en false; lo reactivamos aca.
	_vertical_hitbox.can_be_parried = true
	_charged_x_dash_hitbox.source = player
	_charged_x_dash_hitbox.can_be_parried = true
	_charged_x_dash_hitbox.contact_filter = _accept_charged_x_contact
	(_charged_x_dash_shape.shape as SphereShape3D).radius = _t().charged_x_dash_hit_radius
	_charged_x_dash_hitbox.landed.connect(_on_charged_x_dash_hit)

	# El spike del Enemy en la Y cargada aerea ya no se engancha acá: es `enemy_travel` en ON_HIT
	# dentro de su perfil, y lo cobra WeaponBase._on_hit para cualquier golpe del arma.
	_blade_hitbox.landed.connect(_on_aerial_normal_hit)
	_thrust_hitbox.source = player
	_thrust_hitbox.share_already_hit(_shared_dedup)
	_thrust_hitbox.contact_filter = _accept_thrust_contact
	_thrust_hitbox.landed.connect(_on_hit.bind(_thrust_hitbox))
	_thrust_hitbox.parried.connect(_on_parried)
	_extension_tip_hitbox.source = player
	_extension_tip_hitbox.contact_filter = _accept_extension_tip_contact
	_extension_tip_hitbox.landed.connect(_on_extension_tip_hit)
	_extension_tip_hitbox.parried.connect(_on_parried)

	# Shape propio para el estiramiento del finisher aéreo: cada hoja duplica su cápsula
	# (el .tscn comparte el recurso entre instancias).
	for blade_shape_node: CollisionShape3D in [_light_blade_shape, _heavy_blade_shape]:
		if blade_shape_node != null and blade_shape_node.shape is CapsuleShape3D:
			var capsule := (blade_shape_node.shape as CapsuleShape3D).duplicate() as CapsuleShape3D
			blade_shape_node.shape = capsule
			_blade_capsules.append(capsule)
			_blade_base_heights.append(capsule.height)
	_heavy_blade_rest_position = _heavy_blade_shape.position
	_apply_blade()

## Los cargados de secuencia conservan la politica de aire de cada paso.
func is_charged_move_active() -> bool:
	return (is_chain_playing() and current_kind() in [&"charged_y_projectile", &"charged_x"]) \
			or attack_movement_overrides_air_hit()

## Los especiales aereos de tap X manejan su propio float/Mover (lo declara `overrides_air_hit` en
## su perfil). Evitan que el air-hit-stall generico reemplace el hang propio del gesto.
func register_weapon_hit(hurtbox: Hurtbox, died: bool, cuts_air_momentum := true,
		triggers_player_float := true, hit_stun: StunSettings = null) -> void:
	if attack_movement_overrides_air_hit():
		super.register_weapon_hit(hurtbox, died, false, false, hit_stun)
		return
	super.register_weapon_hit(hurtbox, died, cuts_air_momentum, triggers_player_float, hit_stun)

func _spawn_hit_vfx(hurtbox: Hurtbox) -> void:
	super(hurtbox)
	if not (hurtbox.owner_node is EnemyBase):
		return
	var arc := _slash_arc as VfxSlashArc if is_instance_valid(_slash_arc) \
			and _card_blade.is_active() else null
	var direction := VfxBloodSpray.arc_sweep_direction(arc)
	if direction.is_zero_approx() and _trail != null:
		direction = _trail.sweep_direction()
	if _window_hitbox == _thrust_hitbox and current_kind() == &"tap_forward_x":
		direction = -_thrust_hitbox.global_basis.z
	if direction.is_zero_approx():
		direction = attacker_forward()
	var normal := arc.global_basis.y if arc != null else Vector3.ZERO
	_spawn_blood(hurtbox.owner_node as Node3D, _hit_vfx_point(hurtbox), direction, normal)

func _spawn_blood(target: Node3D, point: Vector3, direction: Vector3,
		normal := Vector3.ZERO) -> void:
	if not (target is EnemyBase):
		return
	# Todo el abanico abre hacia el lado del enemigo opuesto al jugador.
	var away := target.global_position - _player.global_position
	away.y = 0.0
	if away.is_zero_approx():
		away = direction
	var parent := get_tree().current_scene
	if parent == null:
		parent = target.get_parent()
	VfxBloodSpray.spawn(SwordTuning.BLOOD_VFX, parent, point, away, normal)

func _on_ring_wave_hit(hurtbox: Hurtbox, _died: bool, wave: SwordRingWave) -> void:
	var point := _body_center(hurtbox, AABB(hurtbox.global_position, Vector3.ZERO))
	var direction := point - wave.global_position
	direction.y = 0.0
	if direction.is_zero_approx():
		direction = attacker_forward()
	_spawn_blood(hurtbox.owner_node as Node3D, point, direction, Vector3.UP)

func tap(slot: World.Slot) -> void:
	_tap_combo(slot)

func hold(slot: World.Slot, _level: int) -> void:
	_use_blade(slot)
	if slot == World.Slot.X:
		_hold_x()
	else:
		_hold_y()

## Preview del HUD. X cargado paga una barra con descuento de sweet spot; Y cargado cuesta la barra
## entera en aire y suelo. El gesto tap atras + Y no pasa por aca: es un tap y sigue siendo gratis.
func charged_meter_cost(slot: World.Slot, held_time: float) -> float:
	if _player == null:
		return 0.0
	var full := _player.tuning.meter_charged_cost
	if slot == World.Slot.X:
		return full * tuning.meter_cost_scale(tuning.in_sweet_spot(held_time))
	return full

## Tap atras relativo al target lockeado seguido de Y. Solo terrestre: en el aire el gesto no existe
## y cae al Y neutro aereo, que es el plunge.
func try_lock_back_y_launcher() -> bool:
	if is_attack_input_locked() or lock_back_y_launcher_window() <= 0.0:
		return false
	_use_blade(World.Slot.Y)
	cancel_routines()
	reset_hit_profile()
	_run_enemy_only_launcher()
	return true

func lock_back_y_launcher_window() -> float:
	return 0.0 if _player.is_airborne() else _t().tap_back_y_window

## Tap adelante relativo al target lockeado seguido de Y. En el aire: sin RT, el golpe de push
## horizontal; con RT, el Corte Dash.
func try_lock_forward_y_push() -> bool:
	if is_attack_input_locked() or lock_forward_y_push_window() <= 0.0:
		return false
	_use_blade(World.Slot.Y)
	cancel_routines()
	reset_hit_profile()
	if _player.is_airborne():
		_run_air_forward_y()
	else:
		_run_forward_y_push()
	return true

## La ventana es la misma en tierra y aire (`tap_forward_y_window`).
func lock_forward_y_push_window() -> float:
	return _t().tap_forward_y_window

## Tap adelante relativo al target lockeado seguido de X: extension recta.
func try_lock_forward_x_static_spin() -> bool:
	if is_attack_input_locked() or _t().tap_forward_x_window <= 0.0:
		return false
	_use_blade(World.Slot.X)
	cancel_routines()
	reset_hit_profile()
	_run_sword_extension(_try_spend_tap_x_meter())
	return true

func lock_forward_x_static_spin_window() -> float:
	return _t().tap_forward_x_window

## Tap atras relativo al target lockeado seguido de X: estocada con estallido.
func try_lock_back_x_retreat() -> bool:
	if is_attack_input_locked() or _t().tap_back_x_window <= 0.0:
		return false
	_use_blade(World.Slot.X)
	cancel_routines()
	reset_hit_profile()
	_run_tap_back_x_burst(_try_spend_tap_x_meter())
	return true

func lock_back_x_retreat_window() -> float:
	return _t().tap_back_x_window

## X + Salto: el launcher del Y cargado de suelo, sin sweet spot. Reemplaza al tap X que ya salio en
## el press. RT (meter_button) es el `with_meter` de la secuencia: paga barra, prende el brillo y
## aplica los bonos `rt_*` y los `repeat_with_meter` del paso.
func try_x_jump() -> bool:
	if is_attack_input_locked() or _t().x_jump_window <= 0.0 or _t().x_jump_sequence == null \
			or _player.is_airborne():
		return false
	_use_blade(World.Slot.X)
	cancel_routines()
	reset_hit_profile()
	_begin_launcher()
	var with_meter := _try_spend_x_jump_meter()
	if with_meter:
		_play_tap_x_meter_flash(_t().x_jump_sequence)
	run_attack_sequence(&"x_jump", _t().x_jump_sequence, with_meter)
	return true

func x_jump_window() -> float:
	return _t().x_jump_window

func _try_spend_x_jump_meter() -> bool:
	if not Input.is_action_pressed("meter_button"):
		return false
	return _player.meter.spend_bars(_t().x_jump_meter_cost)

func directional_special_is_active() -> bool:
	return _is_directional_x() and (is_chain_playing() or _window_hitbox == _thrust_hitbox
			or _directional_x_effect_routine == current_routine_id())

func is_attack_input_locked() -> bool:
	return super() or directional_special_is_active()

func _is_directional_x() -> bool:
	return current_kind() in [&"tap_forward_x", &"tap_back_x"]

func cancel_routines() -> void:
	_stop_charged_x_dash()
	_stop_ground_charged_x()
	_stop_extension_growth()
	_close_extension_tip()
	super.cancel_routines()

# ---- Hojas light (X) / heavy (Y) ----

## Velocidad de la hoja vigente: el runner divide por esto pasos, ventanas y recovery. La lee al
## arrancar cada paso, justo antes de apply_step_hit_profile, asi que ya ve la hoja del press nuevo.
func attack_speed() -> float:
	var bonus := _t().heavy_speed_bonus if _heavy_blade else _t().light_speed_bonus
	return maxf(0.05, 1.0 + bonus / 100.0)

## Cada paso arranca con el perfil de dano del paso y encima la hoja de su boton: prende su shape y
## escala su dano.
func apply_step_hit_profile(step: AttackStep) -> void:
	super.apply_step_hit_profile(step)
	_apply_blade()
	_blade_hitbox.damage *= _t().heavy_damage_scale if _heavy_blade else _t().light_damage_scale

func _use_blade(slot: World.Slot) -> void:
	_heavy_blade = slot == World.Slot.Y

## El push de un golpe de Y congela `heavy_push_hitstop_scale` veces lo del de X.
func _push_hitstop_scale() -> float:
	return _t().heavy_push_hitstop_scale if _heavy_blade else 1.0

## La card de Y sale con su color y su opacidad (heavy_slash_*); la de X queda como su escena.
func _style_slash(arc: Node3D) -> void:
	if not _heavy_blade:
		return
	arc.set("tint_color", _t().heavy_slash_tint)
	arc.set("opacity", _t().heavy_slash_opacity)

## Prende solo la shape de la hoja vigente. Diferido: un paso puede arrancar desde una señal de
## fisica (advance_on_hit) y ahi el motor no deja tocar `disabled` en el acto.
func _apply_blade() -> void:
	_light_blade_shape.set_deferred(&"disabled", _heavy_blade)
	_heavy_blade_shape.set_deferred(&"disabled", not _heavy_blade)
	_show_blade(_heavy_blade)

## Muestra la hoja verde (X) o la rosa (Y) y le avisa a la estela, que pinta blur y rayas con los
## markers y el color de esa hoja. Va con la shape: un Y a mitad de un golpe de X no cambia la hoja
## del golpe que ya esta saliendo.
func _show_blade(heavy: bool) -> void:
	_shown_heavy = heavy
	if _blade_light_model != null:
		_blade_light_model.visible = not heavy
	if _blade_heavy_model != null:
		_blade_heavy_model.visible = heavy
	if _trail != null:
		_trail.set_heavy(heavy)

# ---- Tap: combo de 4 compartido por X/Y ----

## Combo terrestre (bóveda Armas): tap tap tap tap → swing, swing, estocada, estocada.
## tap tap (espera) tap tap → los golpes 3-4 pasan a vueltas completas.
##
## La forma de las dos cadenas —cuántos golpes, con qué clip, cuánto pega cada uno, dónde ramifican
## y qué Mover sale en qué beat— vive en SwordTuning.ground_combo / air_combo. Acá quedan solo los
## arcos procedurales de la mano, que son lo único que todavía no es dato.
func on_combo_tap_consumed(slot: int) -> void:
	if slot >= 0:
		_use_blade(slot as World.Slot)

func on_combo_wait_branch_started(slot: int) -> void:
	var t := _t()
	if t.wait_branch_vfx_scene == null or _player == null:
		return
	var host := get_tree().current_scene
	if host == null:
		return
	var color := t.wait_branch_vfx_y_color if slot == World.Slot.Y else t.wait_branch_vfx_x_color
	VfxInjector.spawn_impact_recolored(t.wait_branch_vfx_scene, host,
			_player.global_position + t.wait_branch_vfx_offset, t.wait_branch_vfx_scale,
			color, color, t.wait_branch_vfx_emission)

func _tap_combo(slot := World.Slot.X) -> void:
	var airborne := _player.is_airborne()
	# Y neutro aereo = plunge (con y sin lock-on; RT no cambia nada).
	if airborne and slot == World.Slot.Y:
		if not is_attack_input_locked():
			_use_blade(slot)
			run_attack_sequence(&"tap_back_y_air_plunge", _t().tap_back_y_air_plunge_sequence)
		return
	var use_heavy_ground := not airborne and slot == World.Slot.Y and _t().heavy_ground_combo != null
	var kind: StringName = &"air" if airborne else &"ground"
	if try_queue_combo(kind, slot):
		return
	if is_attack_input_locked():
		return
	_use_blade(slot)
	reset_hit_profile()
	var sequence: AttackSequence = _t().air_combo if airborne else _t().ground_combo
	var alternate_sequence: AttackSequence
	if not airborne:
		if use_heavy_ground:
			sequence = _t().heavy_ground_combo
		alternate_sequence = _t().ground_combo if use_heavy_ground else _t().heavy_ground_combo
	# El tope solo existe pegado a la pared (0 en todo lo demás): ver wall_slide_chain_cap.
	run_attack_sequence(kind, sequence, false, false,
			wall_slide_chain_cap(), true, alternate_sequence)

## Lo único que un paso NO puede declarar como dato: mecánicas propias de la Espada. El dibujo del
## golpe salió entero de acá — lo pone el AttackClip del paso.
##
## `step.choreography` quedó como etiqueta de FAMILIA de golpe, no como nombre de un tween: dice si
## el paso es terrestre (sostiene al Player en el aire mientras dura el combo, para que un combo
## empezado en el borde no te tire) o si es el finisher aéreo (estira los hitboxes en V).
func on_sequence_step(step: AttackStep, _chain_step: int, _finisher: bool,
		duration: float) -> void:
	_dash_impact_probe = step.choreography == &"dash_impact"
	_dash_impact_scan_id += 1
	_ring_wave_step = step.choreography == &"ring_wave"
	_ring_wave_slam = _ring_wave_step and step.slam
	_ring_wave_on_landing = false
	match step.choreography:
		&"ground_swing_l", &"ground_swing_r", &"ground_thrust", &"ground_spin":
			_player.hold_airborne_for_attack()
		&"air_finisher":
			_run_finisher_v_stretch(duration)
		&"air_y_plunge":
			_hold_stationary_air_y(duration)
		&"air_charged_x_dash":
			# Siempre persigue (hard o soft).
			_charged_x_dash_sweet = sweet_spot
			_charged_x_marked = _player.lock_on.is_locked
			_charged_x_target = _player.lock_on.attack_target()
			_face_charged_x_target()
		&"ground_charged_x_dash":
			_ground_charged_x_sweet = sweet_spot

## El Push direccional se arma al abrir la ventana de la hoja de luz o del estallido.
func sequence_step_movement_profile(step: AttackStep) -> AttackMovementProfile:
	var profile := super(step)
	if not _is_directional_x() or profile == null or profile.enemy_push == null:
		return profile
	var primary := profile.duplicate() as AttackMovementProfile
	primary.enemy_push = null
	return primary

## Los X cargados (suelo y aire) usan un hitbox propio que dura lo que dura su recorrido. La
## secuencia sigue siendo dueña del clip, daño, stun y del Mover; Sword solo reemplaza la ventana.
func begin_sequence_step_damage_window(step: AttackStep, duration: float,
		runs_profile_hooks: bool, clip: AttackClip) -> void:
	if _is_directional_x():
		note_step_slash(step, duration, clip)
		_run_directional_x_windows(step, duration, runs_profile_hooks, clip)
		return
	match step.choreography:
		&"air_charged_x_dash":
			note_step_slash(step, duration, clip)
			_begin_air_charged_x_window(step)
		&"ground_charged_x_dash":
			note_step_slash(step, duration, clip)
			_begin_ground_charged_x_window(step)
		_:
			super.begin_sequence_step_damage_window(step, duration, runs_profile_hooks, clip)

## El efecto tiene su propia ventana, así que la estocada sola no puede cobrar su Push.
func _run_directional_x_windows(step: AttackStep, duration: float, runs_profile_hooks: bool,
		clip: AttackClip) -> void:
	var t := _t()
	var delay := t.tap_x_effect_delay_rt if _swing_paid_meter else t.tap_x_effect_delay
	var routine := current_routine_id()
	var push: PushSettings = step.movement.enemy_push if step.movement != null else null
	var effect_duration := duration if clip == null else clip.open_seconds(duration)
	if current_kind() == &"tap_forward_x":
		var min_duration := _scene_float(SwordTuning.EXTENSION_VFX, &"grow_time", 0.15)
		if _swing_paid_meter:
			min_duration += t.extension_rt_tip_duration
		effect_duration = maxf(effect_duration, min_duration)
	effect_duration = maxf(effect_duration, 2.0 / Engine.physics_ticks_per_second)
	var grabs := current_kind() == &"tap_back_x" and _swing_paid_meter
	_directional_x_effect_routine = routine
	_back_x_grab_targets.clear()
	begin_damage_window(minf(duration, delay), false, clip)
	await wait_seconds(delay)
	if not is_routine_current(routine):
		return
	if _window_hitbox != null:
		end_damage_window()
	if grabs:
		# Agarre: sin estocada conectada no hay explosion. `_directional_x_effect_routine` sigue
		# puesto mientras dura, asi el input queda bloqueado (directional_special_is_active).
		var targets: Array[Hurtbox] = _back_x_grab_targets.duplicate()
		_back_x_grab_targets.clear()
		if targets.is_empty():
			_directional_x_effect_routine = -1
			return
		var stun := step.stun if step.stun != null else tuning.stun
		if not await _hold_tap_back_x_grab(targets, stun, routine):
			return
	_directional_x_effect_routine = -1
	_thrust_hitbox.damage = _blade_hitbox.damage
	_thrust_hitbox.stun = _blade_hitbox.stun
	begin_damage_window(effect_duration, runs_profile_hooks, null, _thrust_hitbox)
	arm_push(push, 0.0)
	if push != null and step.movement.push_has_explosion:
		arm_push_explosion(step.movement.push_explosion_radius,
				effect_duration * step.movement.push_explosion_at)
	if not grabs:
		return
	# Cierre del agarre: al terminar la explosion el Player queda flotando un instante.
	await wait_seconds(effect_duration)
	if is_routine_current(routine) and _player.is_airborne():
		_player.floater.start_float(t.tap_back_x_rt_end_float, 0.0)

## Anota lo que toca la estocada (no la explosion) de Atrás + X con RT para engancharlo.
func register_step_hit(hurtbox: Hurtbox) -> void:
	super(hurtbox)
	if current_kind() == &"tap_back_x" and _swing_paid_meter \
			and _directional_x_effect_routine == current_routine_id() \
			and _window_hitbox != _thrust_hitbox and hurtbox not in _back_x_grab_targets:
		_back_x_grab_targets.append(hurtbox)

## Atrás + X con RT: el agarre, como el de la capsula fuerte (RangedAttack._hold_grabbed). Clava al
## Player y a los enganchados donde estan (en el aire flotan) durante `tap_back_x_rt_grab_duration`
## y les pega `tap_back_x_rt_grab_ticks` veces, el ultimo justo al terminar. false = se corto (dash,
## stun, otro ataque): la explosion no sale.
func _hold_tap_back_x_grab(targets: Array[Hurtbox], stun: StunSettings, routine: int) -> bool:
	var t := _t()
	var duration := t.tap_back_x_rt_grab_duration
	var ticks := maxi(1, t.tap_back_x_rt_grab_ticks)
	_player.locomotion.cancel_lunge()
	_player.locomotion.lock_facing(duration)
	_player.locomotion.lock_movement(duration)
	_player.bump_velocity = Vector3.ZERO
	_player.mover.cancel_mover(Mover.CancelReason.ATTACK_RULE)
	if _player.is_airborne():
		_player.floater.cancel_float()
		_player.request_float(duration, 0.0)
	# La estocada queda extendida mientras dura el agarre.
	var animation := _player.get_node_or_null("AnimationController") as PlayerAnimationController
	if animation != null:
		animation.hold_attack_pose()
	for hurtbox in targets:
		var enemy := hurtbox.owner_node as EnemyBase if is_instance_valid(hurtbox) else null
		if enemy != null:
			enemy.hold_in_place(duration)
	var completed := true
	for i in ticks:
		await wait_seconds(duration / ticks)
		if not is_routine_current(routine):
			completed = false
			break
		for hurtbox in targets:
			if is_instance_valid(hurtbox) and hurtbox.can_receive_hit():
				# Cada golpe del agarre es la misma explosion azul, en chico y sobre el enganchado.
				if t.tap_back_x_rt_grab_tick_vfx_radius > 0.0:
					VfxInjector.spawn_impact(SwordTuning.THRUST_BURST_VFX, get_tree().current_scene,
							hurtbox.global_position, t.tap_back_x_rt_grab_tick_vfx_radius)
				_dash_extra_hit(hurtbox, t.tap_back_x_rt_grab_tick_damage, stun)
	for hurtbox in targets:
		var enemy := hurtbox.owner_node as EnemyBase if is_instance_valid(hurtbox) else null
		if enemy != null:
			enemy.release_hold()
	_player.end_maintain_animation()
	if not completed:
		_player.floater.cancel_float()
	return completed

func _on_damage_window_opened() -> void:
	if _window_hitbox == _thrust_hitbox:
		if current_kind() == &"tap_forward_x":
			_open_extension_blade()
		else:
			_open_thrust_burst()
		return
	if current_kind() == &"tap_forward_x":
		_window_connected = false
		_pending_slash = null
		_last_clip = null
		_begin_extension_aim()
		return
	super()
	if current_kind() == &"tap_forward_y_extension":
		_extend_heavy_hitbox()

func _begin_card_swing() -> void:
	super()
	_card_blade.track_hitbox(_blade_hitbox)

func _on_damage_window_closed() -> void:
	_end_extension_aim()
	_stop_extension_growth()
	_close_extension_tip()
	if is_instance_valid(_extension_vfx):
		# Mantiene la pose del disparo aunque la hitbox se reutilice en otro ataque.
		var pose := _extension_vfx.global_transform
		_extension_vfx.top_level = true
		_extension_vfx.global_transform = pose
		_extension_vfx.release()
		_extension_vfx = null
	if _directional_x_effect_routine == current_routine_id():
		# Se conserva el Floater pendiente y el resultado de hit/whiff hasta cerrar el efecto.
		stop_trail()
		return
	if _heavy_extension_active:
		_heavy_extension_active = false
		_heavy_blade_shape.set_deferred(&"shape", _blade_capsules[1])
		_heavy_blade_shape.set_deferred(&"position", _heavy_blade_rest_position)
	super()

## Alarga solo hacia la punta. La capsula extendida sigue el mismo swing que la hoja.
func _extend_heavy_hitbox() -> void:
	var reach := _t().tap_forward_y_rt_extra_reach
	var axis := _heavy_blade_shape.basis.y
	_heavy_extension_capsule.radius = _blade_capsules[1].radius
	_heavy_extension_capsule.height = _blade_base_heights[1] + reach / axis.length()
	_heavy_blade_shape.set_deferred(&"shape", _heavy_extension_capsule)
	_heavy_blade_shape.set_deferred(&"position",
			_heavy_blade_rest_position - axis.normalized() * reach * 0.5)
	_heavy_extension_active = true

func _begin_extension_aim() -> void:
	# Usa el soporte del arma junto al jugador, sin que la cabeza de una carta lo desplace.
	_extension_aim_active = true
	_extension_rest_pose = _sword_pivot.transform
	card_swing_started.emit()
	_extension_local_pommel = _sword_pivot.to_local(_blade_pommel.global_position)
	_extension_target = _player.lock_on.attack_target()
	_update_extension_aim()

func _end_extension_aim() -> void:
	if not _extension_aim_active:
		return
	_extension_aim_active = false
	_sword_pivot.transform = _extension_rest_pose
	card_swing_ended.emit()
	_extension_target = null

func _open_extension_blade() -> void:
	var t := _t()
	var reach := t.extension_x_rt_reach if _swing_paid_meter else t.extension_reach
	_extension_growing = true
	_extension_reach = reach
	_extension_rt = _swing_paid_meter
	_extension_tip_triggered = false
	_apply_extension_hitbox_length(0.05)
	_thrust_shape.shape = _extension_box
	_begin_extension_aim()
	# La hitbox top_level y el efecto conservan la pose de salida en el mundo.
	var forward := -_thrust_hitbox.global_basis.z
	forward.y = 0.0
	_extension_push_direction = forward.normalized() if forward.length_squared() > 0.0001 \
			else _player.forward()
	_end_extension_aim()
	_extension_vfx = SwordTuning.EXTENSION_VFX.instantiate() as VfxLightBlade
	_extension_vfx.length = reach
	_extension_vfx.hold_time = -1.0
	_thrust_hitbox.add_child(_extension_vfx)
	_extension_vfx.finished.connect(_extension_vfx.queue_free, CONNECT_ONE_SHOT)
	_extension_vfx.play()

func _apply_extension_hitbox_length(length: float) -> void:
	var width := _t().extension_hit_width
	var clamped := maxf(length, 0.05)
	_extension_box.size = Vector3(width, width, clamped)
	_thrust_shape.position = Vector3(0.0, 0.0, -clamped * 0.5)

func _step_extension_growth() -> void:
	if not _extension_growing:
		return
	if _window_hitbox != _thrust_hitbox or not is_instance_valid(_extension_vfx):
		_stop_extension_growth()
		return
	var t := _t()
	var len_now := _extension_vfx.current_length()
	# En RT, el tubo se detiene antes de la punta para que la bola decida el push vertical 90°.
	var shaft_cap := maxf(0.05, _extension_reach - t.extension_rt_tip_radius) if _extension_rt \
			else _extension_reach
	_apply_extension_hitbox_length(minf(len_now, shaft_cap))
	_thrust_hitbox.refresh_debug_gizmo()
	if _extension_vfx.is_grown():
		_extension_growing = false
		if _extension_rt and not _extension_tip_triggered:
			_open_extension_tip()

func _stop_extension_growth() -> void:
	_extension_growing = false
	_extension_rt = false
	_extension_tip_triggered = false

func _open_extension_tip() -> void:
	var t := _t()
	_extension_tip_triggered = true
	_extension_tip_active = true
	var tip_position := _thrust_hitbox.to_global(Vector3(0.0, 0.0, -_extension_reach))
	_extension_tip_hitbox.global_transform = Transform3D(_thrust_hitbox.global_basis, tip_position)
	_extension_tip_sphere.radius = t.extension_rt_tip_radius
	_extension_tip_shape.shape = _extension_tip_sphere
	_extension_tip_shape.position = Vector3.ZERO
	_extension_tip_hitbox.damage = _thrust_hitbox.damage
	_extension_tip_hitbox.stun = _thrust_hitbox.stun
	_extension_tip_hitbox.begin_swing(false)
	var vfx_scale := t.extension_rt_tip_vfx_scale if t.extension_rt_tip_vfx_scale > 0.0 \
			else t.extension_rt_tip_radius
	VfxInjector.spawn_impact(SwordTuning.THRUST_BURST_VFX, get_tree().current_scene,
			tip_position, vfx_scale)

func _close_extension_tip() -> void:
	if not _extension_tip_active:
		return
	_extension_tip_active = false
	_extension_tip_hitbox.end_swing()

func _accept_thrust_contact(hurtbox: Hurtbox) -> bool:
	return not (_extension_tip_active and _extension_tip_hitbox.has_hit(hurtbox))

func _accept_extension_tip_contact(hurtbox: Hurtbox) -> bool:
	return not _thrust_hitbox.has_hit(hurtbox)

func _on_extension_tip_hit(hurtbox: Hurtbox, died: bool) -> void:
	var tip_push := _t().extension_rt_tip_push
	var saved_push := _armed_push
	if tip_push != null:
		_armed_push = tip_push
	_on_hit(hurtbox, died, _extension_tip_hitbox)
	_armed_push = saved_push

static func _scene_float(scene: PackedScene, prop: StringName, fallback: float) -> float:
	if scene == null:
		return fallback
	var state := scene.get_state()
	if state == null or state.get_node_count() == 0:
		return fallback
	for i in state.get_node_property_count(0):
		if state.get_node_property_name(0, i) == prop:
			return float(state.get_node_property_value(0, i))
	return fallback

func attacker_forward() -> Vector3:
	if _window_hitbox == _thrust_hitbox and current_kind() == &"tap_forward_x":
		return _extension_push_direction
	return super()

func _open_thrust_burst() -> void:
	var t := _t()
	_thrust_hitbox.global_transform = _player.global_transform.orthonormalized()
	_thrust_sphere.radius = t.thrust_burst_radius
	_thrust_shape.shape = _thrust_sphere
	_thrust_shape.position = Vector3(0.0, t.thrust_height, -t.thrust_burst_offset)
	VfxInjector.spawn_impact(SwordTuning.THRUST_BURST_VFX, get_tree().current_scene,
			_thrust_shape.global_position, t.thrust_burst_radius)

## El pomo queda en su posicion de reposo relativa al jugador. La hoja y el rayo giran juntos.
func _update_extension_aim() -> void:
	var pose := _sword_pivot.get_parent_node_3d().global_transform * _extension_rest_pose
	var pommel := pose * _extension_local_pommel
	var blade_axis := -pose.basis.z.normalized()
	var direction := _player.forward()
	if is_instance_valid(_extension_target):
		var aim := _player.lock_on.aim_point(_extension_target)
		var enemy := _extension_target as EnemyBase
		if enemy != null and is_instance_valid(enemy.hurtbox):
			aim = _body_center(enemy.hurtbox, AABB(aim, Vector3.ZERO))
		var offset := aim - pommel
		if offset.length_squared() > 0.0001:
			direction = offset.normalized()
	var turn := Basis(Quaternion(blade_axis, direction))
	_sword_pivot.global_transform = Transform3D(turn * pose.basis,
			pommel + turn * (pose.origin - pommel))
	var up := _player.forward() if absf(direction.dot(Vector3.UP)) > 0.99 else Vector3.UP
	_thrust_hitbox.global_transform = Transform3D(Basis.looking_at(direction, up),
			_blade_tip.global_position)

## X cargado de suelo: la ventana dura lo que dura el RECORRIDO, no el clip. El Mover del paso ya
## arranco (AnimationTiming DURING corre antes que la ventana) y sostiene la pose de Sword_Dash
## mientras viaja; esto abre el hitbox y el barrido y los cierra cuando el Mover termina, por
## distancia o por pared.
##
## Mientras dura, el Player deja de chocar con los enemigos (como el dash ofensivo): sin eso el
## `move_and_slide` del Mover se frenaria contra el primer cuerpo y lo contaria como pared.
func _begin_ground_charged_x_window(step: AttackStep) -> void:
	_ground_charged_x_id += 1
	var id := _ground_charged_x_id
	_ground_charged_x_hits.clear()
	_ground_charged_x_stun = step.stun if step.stun != null else tuning.stun
	if _ground_charged_x_sweet and _ground_charged_x_stun != null:
		# Sweet spot: el stun del corte es EXACTAMENTE la espera hasta el launcher. Copia en runtime,
		# nunca se toca el .tres.
		var wait := _t().dash_ground_sweet_delay
		_ground_charged_x_stun = _ground_charged_x_stun.duplicate()
		_ground_charged_x_stun.grounded = wait
		_ground_charged_x_stun.airborne = wait
	_charged_x_dash_direction = _player.forward()
	_charged_x_dash_hitbox.damage = _blade_hitbox.damage
	_charged_x_dash_hitbox.stun = _ground_charged_x_stun
	_charged_x_dash_hitbox.share_already_hit(_ground_charged_x_hits)
	_ground_charged_x_active = true
	_player.collision_mask &= ~World.LAYER_ENEMY
	_charged_x_dash_sweep.enabled = true
	_charged_x_sweep_from = _charged_x_dash_sweep.global_position
	_charged_x_dash_hitbox.begin_swing()
	emit_trail()
	while id == _ground_charged_x_id and _player.mover.is_moving():
		await get_tree().physics_frame
	if id != _ground_charged_x_id:
		return
	_end_ground_charged_x()

func _stop_ground_charged_x() -> void:
	if not _ground_charged_x_active:
		return
	_ground_charged_x_id += 1
	_end_ground_charged_x()

func _end_ground_charged_x() -> void:
	_ground_charged_x_active = false
	_charged_x_dash_sweep.enabled = false
	# Diferido: el corte puede cancelarse DESDE una señal de area (al Player le pegan a mitad del
	# recorrido) y ahi Godot no deja tocar `monitoring`. El id evita que este cierre atrasado apague
	# el swing de un corte nuevo que arranque en el mismo frame.
	_end_ground_charged_x_swing.call_deferred(_ground_charged_x_id)
	if _player != null:
		_player.collision_mask |= World.LAYER_ENEMY
	stop_trail()

func _end_ground_charged_x_swing(id: int) -> void:
	if id == _ground_charged_x_id and not _ground_charged_x_active:
		_charged_x_dash_hitbox.end_swing()

## Un enemigo cortado por el X cargado de suelo. `damage_already_applied` viene del Area3D (el
## hitbox ya cobro daño y parry); el barrido llega sin cobrar y lo hace aca, igual que el dash aereo.
## A diferencia de aquel, NO corta el recorrido: el Player sigue de largo hacia el siguiente.
func _apply_ground_charged_x_contact(hurtbox: Hurtbox, died := false,
		damage_already_applied := false) -> void:
	if not damage_already_applied:
		# Mismo filtro que Hitbox.register_contact: un enemigo del otro mundo o ya muerto no es impacto.
		if hurtbox in _ground_charged_x_hits or not hurtbox.can_receive_hit():
			return
		_ground_charged_x_hits.append(hurtbox)
		var parry_target := hurtbox.owner_node
		var hit_direction := (hurtbox.global_position - _charged_x_dash_hitbox.global_position).normalized()
		if _charged_x_dash_hitbox.can_be_parried and parry_target != null \
				and parry_target.has_method("try_parry") \
				and parry_target.call("try_parry", _player, hit_direction):
			_charged_x_dash_hitbox.parried.emit(hurtbox)
			return
		_charged_x_dash_hitbox.about_to_hit.emit(hurtbox)
		died = hurtbox.receive_hit(_player, _charged_x_dash_hitbox.damage, hit_direction,
				_ground_charged_x_stun)
	mark_sequence_step_hit()
	ComboTracker.register_hit()
	register_weapon_hit(hurtbox, died, false, false, _ground_charged_x_stun)
	# El tajo de impacto de cada enemigo cortado: sale potenciado (rojo y alargado) porque el golpe
	# es cargado, que es lo que lo marca como "te pego el cargado".
	_spawn_hit_vfx(hurtbox)
	CameraRig.request_shake(self, CameraRig.ShakeSource.ATTACK_HIT)
	if _ground_charged_x_sweet and not died:
		_dash_ground_sweet_slashes(hurtbox, _charged_x_dash_hitbox.damage, _ground_charged_x_stun)

## Sweet spot del Dash de suelo: `dash_ground_sweet_delay` despues de cortarlo, al enemigo le caen
## `dash_ground_sweet_slashes` slashes seguidos, cada uno con `dash_ground_sweet_slash_damage_scale`
## del daño del corte. El timer es de CADA enemigo y no depende de la rutina: empezar otro ataque no
## los cancela.
func _dash_ground_sweet_slashes(hurtbox: Hurtbox, cut_damage: float, stun: StunSettings) -> void:
	var t := _t()
	var damage := cut_damage * t.dash_ground_sweet_slash_damage_scale
	await get_tree().create_timer(t.dash_ground_sweet_delay, false, true).timeout
	for index in t.dash_ground_sweet_slashes:
		if not is_instance_valid(hurtbox) or not hurtbox.can_receive_hit():
			return
		if index > 0 and t.dash_ground_sweet_slash_interval > 0.0:
			await get_tree().create_timer(t.dash_ground_sweet_slash_interval, false, true).timeout
			if not is_instance_valid(hurtbox) or not hurtbox.can_receive_hit():
				return
		if not _dash_extra_hit(hurtbox, damage, stun):
			return

## Un golpe del Dash fuera de su ventana (los slashes del sweet spot de suelo, las pasadas del de
## aire): cobra daño y stun y da el mismo feedback que un corte. Devuelve false si lo mato.
func _dash_extra_hit(hurtbox: Hurtbox, damage: float, stun: StunSettings) -> bool:
	var direction := hurtbox.global_position - _player.global_position
	direction = direction.normalized() if direction.length_squared() > 0.0001 else _player.forward()
	var died := hurtbox.receive_hit(_player, damage, direction, stun)
	ComboTracker.register_hit()
	register_weapon_hit(hurtbox, died, false, false, stun)
	_spawn_hit_vfx(hurtbox)
	CameraRig.request_shake(self, CameraRig.ShakeSource.ATTACK_HIT)
	return not died

## X cargado AEREO: solo el recorrido. La ventana dura lo que dura el Mover del paso, con la pose de
## Sword_Dash congelada; persigue al objetivo. Le pega al PRIMER enemigo que toca, lo atraviesa y sigue.
func _begin_air_charged_x_window(step: AttackStep) -> void:
	_charged_x_dash_id += 1
	var id := _charged_x_dash_id
	_charged_x_dash_connected = false
	_charged_x_hits.clear()
	_charged_x_dash_hitbox.damage = _blade_hitbox.damage
	_charged_x_dash_hitbox.stun = step.stun if step.stun != null else tuning.stun
	_charged_x_dash_hitbox.share_already_hit(_charged_x_hits)
	_charged_x_dash_direction = _player.forward()
	_charged_x_dash_window_active = true
	# Como en el de suelo: sin esto el cuerpo del enemigo frenaria al Mover (lo cuenta como pared)
	# antes de que la esfera del hitbox llegue a tocar su Hurtbox.
	_player.collision_mask &= ~World.LAYER_ENEMY
	_charged_x_sweep_from = _charged_x_dash_shape.global_position
	_charged_x_dash_hitbox.begin_swing(false)
	emit_trail()
	while id == _charged_x_dash_id and _charged_x_dash_window_active and _player.mover.is_moving():
		await get_tree().physics_frame
	if id != _charged_x_dash_id or not _charged_x_dash_window_active:
		return
	_sweep_air_charged_x()
	if id == _charged_x_dash_id and _charged_x_dash_window_active:
		_close_charged_x_dash_window()

## El Area3D cubre contactos normales; este barrido cubre el trayecto rapido del recorrido para
## que no pueda atravesar una Hurtbox entre dos ticks de fisica.
func _physics_process(_delta: float) -> void:
	# Terminado el gesto de Y, en mano vuelve la verde.
	if _shown_heavy and not is_gesture_running():
		_show_blade(false)
	if _extension_aim_active:
		_update_extension_aim()
	if _extension_growing:
		_step_extension_growth()
	if _ground_charged_x_active:
		_sweep_ground_charged_x()
		return
	if not _charged_x_dash_window_active:
		return
	if _charged_x_dash_connected:
		return
	_update_charged_x_tracking()
	_sweep_air_charged_x()

## El volumen exacto de una esfera trasladada en línea recta es una cápsula. Una consulta cubre
## el tramo entero, incluidos los dos extremos y los objetivos que quedan detrás de otro collider.
func _sweep_air_charged_x() -> void:
	if _charged_x_dash_connected:
		return
	var from := _charged_x_sweep_from
	var to := _charged_x_dash_shape.global_position
	var motion := to - from
	_charged_x_sweep_from = to
	if motion.is_zero_approx():
		return
	var direction := motion.normalized()
	var radius := (_charged_x_dash_shape.shape as SphereShape3D).radius
	_air_charged_x_sweep.radius = radius
	_air_charged_x_sweep.height = 2.0 * radius + motion.length()
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _air_charged_x_sweep
	query.transform = Transform3D(Basis(Quaternion(Vector3.UP, direction)), (from + to) * 0.5)
	query.collision_mask = World.LAYER_HURTBOX
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var contacts: Array[Hurtbox] = []
	for result in get_world_3d().direct_space_state.intersect_shape(query):
		var hurtbox := result.get("collider") as Hurtbox
		if hurtbox != null and _accept_charged_x_contact(hurtbox):
			contacts.append(hurtbox)
	var probe := _begin_attack_probe_debug()
	if probe != null:
		probe.add_shape(query.shape, query.transform, not contacts.is_empty())
		probe.add_segment(from, to, not contacts.is_empty())
		probe.end_capture()
	contacts.sort_custom(func(a: Hurtbox, b: Hurtbox) -> bool:
		return a.global_position.dot(direction) < b.global_position.dot(direction))
	var id := _charged_x_dash_id
	for hurtbox in contacts:
		if id != _charged_x_dash_id or not _charged_x_dash_window_active or _charged_x_dash_connected:
			return
		if is_instance_valid(hurtbox):
			_charged_x_dash_hitbox.register_contact(hurtbox)

## El corte de suelo cobra a todos los que toca en el frame.
func _sweep_ground_charged_x() -> void:
	var from := _charged_x_sweep_from
	_aim_charged_x_sweep()
	var probe := _begin_attack_probe_debug()
	var contact := false
	for index in _charged_x_dash_sweep.get_collision_count():
		var hurtbox := _charged_x_dash_sweep.get_collider(index) as Hurtbox
		if hurtbox == null or hurtbox.owner_node == _player:
			continue
		if probe != null:
			contact = contact or hurtbox.can_receive_hit()
		_apply_ground_charged_x_contact(hurtbox)
	if probe != null:
		probe.add_sphere_sweep(_charged_x_dash_sweep.shape as SphereShape3D,
				_charged_x_sweep_from, from, contact)
		probe.end_capture()

## Barre HACIA ATRAS, del punto actual al del frame anterior: cubre solo el tramo ya recorrido, asi
## no se saltea una Hurtbox a alta velocidad y no le suma alcance al radio del hitbox.
func _aim_charged_x_sweep() -> void:
	var here := _charged_x_dash_sweep.global_position
	_charged_x_dash_sweep.target_position = _charged_x_dash_sweep.global_transform.basis.inverse() \
			* (_charged_x_sweep_from - here)
	_charged_x_sweep_from = here
	_charged_x_dash_sweep.force_shapecast_update()

## Tracking del X cargado aereo (si su secuencia tiene `tracking`): el recorrido apunta en 3D al
## objetivo capturado al soltar la carga. Sin objetivo sigue recto. Un bloque de traversal se
## persigue hasta su nucleo (`LockOn.aim_point`), no hasta su pie.
func _update_charged_x_tracking() -> void:
	if _charged_x_target == null or not is_instance_valid(_charged_x_target):
		return
	var to_target := _player.lock_on.aim_point(_charged_x_target) - _player.global_position
	if to_target.length_squared() < 0.0001:
		return
	_charged_x_dash_direction = to_target.normalized()
	_player.mover.steer(_charged_x_dash_direction)
	_face_flat(_charged_x_dash_direction)

## Antes de que arranque el Mover del paso: encara al objetivo, asi el FORWARD del recorrido ya sale
## hacia el y el tracking solo corrige la altura.
func _face_charged_x_target() -> void:
	if _charged_x_target != null and is_instance_valid(_charged_x_target):
		_face_flat(_player.lock_on.aim_point(_charged_x_target) - _player.global_position)

func _face_flat(direction: Vector3) -> void:
	var horizontal := Vector3(direction.x, 0.0, direction.z)
	if horizontal.length_squared() > 0.0001:
		_player.locomotion.set_facing(horizontal.normalized())

func _on_charged_x_dash_hit(hurtbox: Hurtbox, died: bool) -> void:
	if _ground_charged_x_active:
		_apply_ground_charged_x_contact(hurtbox, died, true)
		return
	_apply_charged_x_dash_contact(hurtbox, died)

func _accept_charged_x_contact(hurtbox: Hurtbox) -> bool:
	if hurtbox.owner_node == _player:
		return false
	if _ground_charged_x_active:
		return true
	return _charged_x_dash_window_active and not _charged_x_dash_connected \
			and (not _charged_x_marked or _is_charged_x_target(hurtbox))

## Primer enemigo del X cargado aereo: le cobra el golpe y apaga el hitbox. El recorrido sigue.
func _apply_charged_x_dash_contact(hurtbox: Hurtbox, died: bool) -> void:
	_charged_x_dash_connected = true
	mark_sequence_step_hit()
	# Esta ventana propia no pasa por WeaponBase._on_hit: cobra el Floater ON_HIT del perfil aquí.
	if not _charged_x_dash_sweet and not died:
		request_profile_enemy_travel(hurtbox)
	ComboTracker.register_hit()
	register_weapon_hit(hurtbox, died, false, false, _charged_x_dash_hitbox.stun)
	_spawn_hit_vfx(hurtbox)
	CameraRig.request_shake(self, CameraRig.ShakeSource.ATTACK_HIT)
	_end_charged_x_hitbox_mid_window.call_deferred(_charged_x_dash_id)
	# No frena en el enemigo, lo atraviesa (no avisa al Mover). El tracking ya se apago con
	# `_charged_x_dash_connected`, asi que no da la vuelta para volver a buscarlo.
	if _charged_x_dash_sweet and not died:
		_run_dash_air_sweet.call_deferred(hurtbox)

func _is_charged_x_target(hurtbox: Hurtbox) -> bool:
	if _charged_x_target == null or not is_instance_valid(_charged_x_target):
		return true
	return hurtbox.owner_node == _charged_x_target or _charged_x_target.is_ancestor_of(hurtbox)

## Sweet spot del Dash aereo: el Player atraviesa al enemigo `dash_air_sweet_passes` veces, ida y
## vuelta sobre la linea por la que llego, y cada pasada pega (la primera es el golpe del recorrido).
## Con un numero par termina del lado donde empezo, frente al enemigo y mirandolo.
##
## Las pasadas no son un Mover: son posiciones fijas a cada lado del enemigo, recorridas en
## `dash_air_sweet_pass_time`, con Player y enemigo flotando mientras dura.
##
## Es Finisher: si un golpe lo deja en 0, la muerte queda retenida (`PlayerFinisher.pin`) hasta
## que terminan TODAS las pasadas, aunque la rutina del paso ya haya cerrado. Si no, moriria a
## mitad del ida y vuelta y lo que hace al morir (el impulso del `LiftOrbEnemy`) se lo pisarian
## las pasadas que quedan.
func _run_dash_air_sweet(hurtbox: Hurtbox) -> void:
	if not is_instance_valid(hurtbox):
		return
	var health := hurtbox.health
	if health != null:
		_player.finisher.pin(health)
	var t := _t()
	var routine := current_routine_id()
	var enemy := hurtbox.owner_node as EnemyBase
	var center := hurtbox.global_position
	var start := _player.global_position
	var axis := Vector3(center.x - start.x, 0.0, center.z - start.z)
	axis = axis.normalized() if axis.length_squared() > 0.0001 else _player.forward()
	var height := start.y
	var near := Vector3(center.x, height, center.z) - axis * t.dash_air_sweet_overshoot
	var far := Vector3(center.x, height, center.z) + axis * t.dash_air_sweet_overshoot
	var total := t.dash_air_sweet_passes * t.dash_air_sweet_pass_time
	_player.mover.cancel_mover(Mover.CancelReason.ATTACK_RULE)
	_player.floater.start_float(total + 0.1, 0.0)
	if enemy != null:
		enemy.request_float(total + t.dash_air_sweet_end_float, 0.0)
	var damage := _charged_x_dash_hitbox.damage
	var stun := _charged_x_dash_hitbox.stun
	for pass_index in t.dash_air_sweet_passes:
		var from := _player.global_position
		var to := far if pass_index % 2 == 0 else near
		var hit_done := pass_index == 0
		var elapsed := 0.0
		while elapsed < t.dash_air_sweet_pass_time:
			await get_tree().physics_frame
			if not is_routine_current(routine) or not is_instance_valid(hurtbox):
				_end_dash_air_sweet(health)
				return
			elapsed += get_physics_process_delta_time()
			var k := clampf(elapsed / t.dash_air_sweet_pass_time, 0.0, 1.0)
			_player.collision_mask &= ~World.LAYER_ENEMY
			_player.velocity = Vector3.ZERO
			_player.global_position = from.lerp(to, k)
			_face_flat(to - from)
			if not hit_done and k >= 0.5:
				hit_done = true
				if not hurtbox.can_receive_hit() or not _dash_extra_hit(hurtbox, damage, stun):
					_end_dash_air_sweet(health)
					return
	_face_flat(center - _player.global_position)
	_player.floater.start_float(t.dash_air_sweet_end_float, t.dash_air_sweet_end_fall_scale)
	_end_dash_air_sweet(health)

## Suelta la retencion DESPUES del float de cierre: si el enemigo muere al liberarse y algo lo
## eleva (un `bump`), corta ese float en vez de que el float lo pise.
func _end_dash_air_sweet(health: Health) -> void:
	if _player != null:
		_player.collision_mask |= World.LAYER_ENEMY
		if is_instance_valid(health):
			_player.finisher.unpin(health)

## Apaga solo el Area3D, con la ventana todavia abierta. Diferido por la misma razon que
## `_end_charged_x_dash_swing`.
func _end_charged_x_hitbox_mid_window(id: int) -> void:
	if id == _charged_x_dash_id and not _ground_charged_x_active:
		_charged_x_dash_hitbox.end_swing()

func _close_charged_x_dash_window(deferred := false) -> void:
	_charged_x_dash_window_active = false
	_charged_x_dash_sweep.enabled = false
	if deferred:
		_end_charged_x_dash_swing.call_deferred(_charged_x_dash_id)
	else:
		_charged_x_dash_hitbox.end_swing()
	if _player != null:
		_player.collision_mask |= World.LAYER_ENEMY
	stop_trail()

## Cierre diferido del hitbox (el contacto llega desde una señal de area). El id evita que apague
## el swing de un X cargado nuevo que arranque en el mismo frame.
func _end_charged_x_dash_swing(id: int) -> void:
	if id == _charged_x_dash_id and not _charged_x_dash_window_active and not _ground_charged_x_active:
		_charged_x_dash_hitbox.end_swing()

func _stop_charged_x_dash() -> void:
	if not _charged_x_dash_window_active:
		return
	_charged_x_dash_id += 1
	_close_charged_x_dash_window()

func sequence_step_vertical_hitbox(step: AttackStep) -> Hitbox:
	return _vertical_hitbox if step.uses_vertical_hitbox else null

# ---- Personalidad X: cargado ----

## X cargado (Dash). En SUELO es el corte pasante (`charged_x_ground_sequence`): un Mover hacia
## adelante que atraviesa a todos los enemigos; con sweet spot les caen los tajos extra
## (`dash_ground_sweet_`). En el AIRE (`charged_x_air_sequence`) persigue al objetivo hard o soft y
## lo atraviesa; con sweet spot lo cruza ida y vuelta (`dash_air_sweet_`).
func _hold_x() -> void:
	cancel_routines()
	reset_hit_profile()
	if not _player.meter.spend_charged(1, true, tuning.meter_cost_scale(sweet_spot)):
		# Sin barra no nace el cargado: conserva el fallback historico a un golpe normal.
		_tap_combo()
		return
	_face_locked_target()
	run_attack_sequence(&"charged_x", _charged_x_sequence(), sweet_spot, true)

func _charged_x_sequence() -> AttackSequence:
	return _t().charged_x_air_sequence if _player.is_airborne() else _t().charged_x_ground_sequence

# ---- Y cargada: tajo recto en tierra y aire ----

func _hold_y() -> void:
	cancel_routines()
	reset_hit_profile()
	if not _player.meter.spend_charged(1, false):
		_tap_combo(World.Slot.Y)
		return
	_face_locked_target()
	run_attack_sequence(&"charged_y_projectile", _t().charged_y_projectile_sequence, sweet_spot, true)

## Atrás + Y terrestre. Su secuencia mueve al enemigo y deja al jugador en su sitio.
## is_gesture_locked() bloquea el input mientras dure el auto_chain.
##
## El push del perfil sale SIEMPRE, con RT y sin RT: el primer golpe del gesto empuja hacia arriba
## y punto. Lo que paga RT son los pasos que la secuencia declara con `repeat_with_meter`.
func _run_enemy_only_launcher() -> void:
	_begin_launcher()
	run_attack_sequence(&"tap_back_y_ground",
			_t().tap_back_y_ground_sequence,
			_try_spend_tap_back_y_meter())

## Mismo boton que el resto de los taps direccionales (RT = gasto de meter). Sin barra el launcher
## sale igual —con su push incluido— y solo se pierden los pasos que la secuencia declara con
## `repeat_with_meter`: no hay fallback a otro golpe porque el gesto ya es gratis de base.
func _try_spend_tap_back_y_meter() -> bool:
	if not Input.is_action_pressed("meter_button"):
		return false
	return _player.meter.spend_bars(_t().tap_back_y_meter_cost)

## Adelante + Y aereo. Sin RT: el golpe de push horizontal (`tap_neutral_y_air_sequence`, ex Y
## neutro). Con RT: el Corte Dash (`tap_back_y_air_sequence`, ex Atras + Y + RT), que sigue cobrando
## `tap_back_y_meter_cost`. Los nombres de los exports quedan por compatibilidad del .tres.
func _run_air_forward_y() -> void:
	var with_meter := _try_spend_tap_back_y_meter()
	if not with_meter:
		run_attack_sequence(&"tap_neutral_y_air", _t().tap_neutral_y_air_sequence)
		return
	_face_locked_target()
	_player.locomotion.lock_facing(tuning.swing_time)
	_player.locomotion.lock_movement(tuning.swing_time)
	_player.bump_velocity = Vector3.ZERO
	_plunge_routine_id = _routine_id
	run_attack_sequence(&"tap_back_y",
			_t().tap_back_y_air_sequence, true)

func _run_forward_y_push() -> void:
	var powered := _try_spend_forward_y_meter()
	# El RT alarga la hitbox. El runner conserva los pasos del swing sin RT.
	_face_locked_target()
	_player.locomotion.lock_facing(tuning.swing_time)
	_player.locomotion.lock_movement(tuning.swing_time)
	_player.bump_velocity = Vector3.ZERO
	var kind: StringName = &"tap_forward_y_extension" if powered else &"tap_forward_y"
	run_attack_sequence(kind,
			_t().tap_forward_y_ground_sequence,
			false, powered)

func _try_spend_forward_y_meter() -> bool:
	if not Input.is_action_pressed("meter_button"):
		return false
	return _player.meter.spend_bars(_t().tap_forward_y_meter_cost)

func _run_sword_extension(with_meter: bool) -> void:
	_face_locked_target()
	_player.locomotion.cancel_lunge()
	_player.locomotion.lock_facing(tuning.swing_time)
	_player.locomotion.lock_movement(tuning.swing_time)
	_player.bump_velocity = Vector3.ZERO
	_player.mover.cancel_mover(Mover.CancelReason.ATTACK_RULE)
	run_attack_sequence(&"tap_forward_x", _t().tap_extension_sequence, with_meter)

func _run_tap_back_x_burst(with_meter: bool) -> void:
	_face_locked_target()
	_player.locomotion.cancel_lunge()
	_player.locomotion.lock_facing(tuning.swing_time)
	_player.locomotion.lock_movement(tuning.swing_time)
	_player.bump_velocity = Vector3.ZERO
	if with_meter:
		_play_tap_x_meter_flash(_t().tap_back_x_burst_sequence)
	run_attack_sequence(&"tap_back_x", _t().tap_back_x_burst_sequence, with_meter)

## Sostiene al jugador durante el swing inicial del plunge.
func _hold_stationary_air_y(duration: float) -> void:
	_face_locked_target()
	_player.dash.cancel()
	_player.locomotion.cancel_lunge()
	_player.locomotion.lock_facing(duration)
	_player.locomotion.lock_movement(duration)
	_player.bump_velocity = Vector3.ZERO
	_player.mover.cancel_mover(Mover.CancelReason.ATTACK_RULE)
	_player.floater.cancel_float()
	_player.request_float(duration, 0.0)

func _apply_air_whiff_fall() -> void:
	if current_kind() not in [&"tap_neutral_y_air", &"tap_back_y_air_plunge", &"tap_forward_y_extension"]:
		super()

## `meter_button` (RT) solo mejora el tap si esta presionado cuando llega X dentro de la ventana
## direccional. El gasto ocurre antes de iniciar la rutina: si no alcanza el meter, el gesto conserva
## su variante normal y gratis.
##
## Es el MISMO boton que carga el sprint (ver PlayerSprint): sostenerlo moviendose cobra las dos
## cosas, el drenaje del sprint y este costo. Es coherente —el boton significa "gasto meter"— pero
## nadie lo tuneo como costo unico todavia.
func _try_spend_tap_x_meter() -> bool:
	if not Input.is_action_pressed("meter_button"):
		return false
	var cost := _t().tap_x_meter_cost
	if not _player.meter.spend_bars(cost):
		return false
	return true

## El brillo de un tap direccional pagado usa el mismo reloj que el runner: cambiar pasos,
## repeticiones o RT Animation Speed Bonus cambia automaticamente su duracion, sin otro slider que
## pueda quedar desincronizado. X e Y comparten el feedback visual de gasto de meter.
func _play_tap_x_meter_flash(sequence: AttackSequence) -> void:
	_player.play_combat_flash(_t().tap_x_meter_flash_color, _t().tap_x_meter_flash_energy,
			automatic_sequence_duration(sequence, true))

## La onda del slam espera al impacto con el piso: el Mover DOWN del paso frena con FLOOR y recien
## ahi nace el anillo. Si el recorrido se corta de otra forma (stun, pared, otro Mover) no sale.
func _on_player_mover_finished(reason: int) -> void:
	super(reason)
	if not _ring_wave_on_landing:
		return
	_ring_wave_on_landing = false
	if reason == Mover.FinishReason.FLOOR:
		_fire_ring_wave()

func _on_player_mover_cancelled(reason: int) -> void:
	_ring_wave_on_landing = false
	super(reason)

func _fire_attack_projectile(enemy_mover: MoverSettings, enemy_pusher: PushSettings = null) -> void:
	if _ring_wave_step:
		if _ring_wave_slam and not _player.is_on_floor():
			_ring_wave_on_landing = true
			return
		_fire_ring_wave()
		return
	_fire_tap_x_meter_projectile(enemy_mover, enemy_pusher)

## El proyectil heavy: un anillo que nace en el Player y se expande (SwordRingWave). Como el tajo, la
## Espada solo decide donde nace; la forma es de la escena.
func _fire_ring_wave() -> void:
	var scene := _t().ring_wave_scene
	if scene == null:
		return
	var wave := scene.instantiate() as SwordRingWave
	if wave == null:
		push_warning("ring_wave_scene no tiene un SwordRingWave de raiz")
		return
	var parent := get_tree().current_scene
	if parent == null:
		parent = _player.get_parent()
	if parent == null:
		wave.free()  # instanciada y sin arbol donde colgarla: se libera o queda huerfana
		return
	parent.add_child(wave)
	wave.landed.connect(_on_ring_wave_hit.bind(wave))
	wave.launch(_player.global_position + Vector3.UP * _t().ring_wave_height, _player,
			_t().ring_wave_slam_radius,
			_t().ring_wave_duration, _t().ring_wave_damage, tuning.stun)

## La onda de corte recta de los pasos con proyectil. La Espada solo decide desde donde y hacia donde sale: la forma,
## el hitbox y el look son de la escena (`tap_x_meter_projectile_scene`), que antes se armaba a mano
## aca —esfera + emission— contra el contrato de VFX del proyecto.
func _fire_tap_x_meter_projectile(enemy_mover: MoverSettings, enemy_pusher: PushSettings = null) -> void:
	var scene := _t().tap_x_meter_projectile_scene
	if scene == null or _t().tap_x_meter_projectile_lifetime <= 0.0:
		return
	var projectile := scene.instantiate() as Projectile
	# La escena declara un Projectile o no hay disparo: el vuelo, el homing y el deflect son suyos.
	if projectile == null:
		push_warning("tap_x_meter_projectile_scene no tiene un Projectile de raiz")
		return
	projectile.enemy_mover = enemy_mover
	projectile.enemy_pusher = enemy_pusher
	projectile.scale = Vector3.ONE * _t().tap_x_meter_projectile_scale
	var parent := get_tree().current_scene
	if parent == null:
		parent = _player.get_parent()
	if parent == null:
		projectile.free()  # instanciada y sin arbol donde colgarla: se libera o queda huerfana
		return
	parent.add_child(projectile)
	projectile.impact_effect.connect(_spawn_blood)
	var direction := _player.forward()
	direction.y = 0.0
	var target: Node3D
	if _player.lock_on.has_visible_target():
		target = _player.lock_on.current_target
	if target != null and is_instance_valid(target):
		direction = target.global_position - _player.global_position
	if direction.length_squared() < 0.0001:
		direction = Vector3.FORWARD
	direction = direction.normalized()
	var origin := _player.global_position + direction * _t().tap_x_meter_projectile_forward_offset \
			+ Vector3.UP * _t().tap_x_meter_projectile_height
	projectile.launch(origin, direction, target, _player, _t().tap_x_meter_projectile_speed,
			_t().tap_x_meter_projectile_turn_rate, _t().tap_x_meter_projectile_damage,
			_t().tap_x_meter_projectile_lifetime, tuning.stun)

## Parte de control comun a las dos variantes del launcher. El clip lo pone la AttackSequence de cada
## una (uses_vertical_hitbox = true en su paso), asi que aca ya no queda dibujo: solo encarar al
## objetivo y los locks de facing/movimiento antes de correr la secuencia. *(2026-08-04)*
func _begin_launcher() -> void:
	_face_locked_target()
	_player.locomotion.lock_facing(tuning.swing_time)
	_player.locomotion.lock_movement(tuning.swing_time)
	_player.bump_velocity = Vector3.ZERO

## El launcher no hereda el facing del tap atras: con lock-on siempre barre hacia el objetivo.
## Se proyecta al suelo porque look_at no debe inclinar al Player aunque el enemigo este arriba.
func _face_locked_target() -> void:
	if _player.lock_on.is_targetless_locked:
		_player.locomotion.set_facing(_player.lock_on.locked_direction)
		return
	if not _player.lock_on.has_visible_target():
		return
	var target := _player.lock_on.current_target
	if target == null or not is_instance_valid(target):
		return
	var toward_target := target.global_position - _player.global_position
	toward_target.y = 0.0
	if toward_target.length_squared() > 0.0001:
		_player.locomotion.set_facing(toward_target)

## Misma secuencia y repeticiones que se usan al soltar el cargado.
func charged_duration(slot: World.Slot) -> float:
	_use_blade(slot)
	var t := _t()
	if slot == World.Slot.Y:
		return automatic_sequence_duration(t.charged_y_projectile_sequence, sweet_spot)
	return automatic_sequence_duration(_charged_x_sequence(), sweet_spot)

func on_attack_movement_started(routine_id: int) -> void:
	super(routine_id)
	if _dash_impact_probe:
		_run_dash_impact(routine_id, _dash_impact_scan_id)

func _on_attack_movement_ended() -> void:
	_dash_impact_scan_id += 1
	super()

func _run_dash_impact(routine_id: int, scan_id: int) -> void:
	var extra_reach := _t().tap_forward_y_rt_extra_reach if current_kind() == &"tap_forward_y_extension" else 0.0
	await get_tree().physics_frame
	var radius := _player_radius()
	while is_routine_current(routine_id) and scan_id == _dash_impact_scan_id \
			and _player.mover.is_moving():
		var direction := _player.velocity.normalized() if _player.velocity.length_squared() > 0.01 \
				else _player.forward()
		var reach := _player.velocity.length() / Engine.physics_ticks_per_second * 2.0 + extra_reach
		var from := _player.global_position
		var probe_origin := from + Vector3.UP
		var probe := _begin_attack_probe_debug() if reach > 0.0 else null
		var travelled := 0.0
		while travelled < reach:
			var next := minf(reach, travelled + radius * 0.5)
			var center := probe_origin + direction * next
			var hurtboxes := _enemy_hurtboxes_at(center, radius, probe)
			if probe != null:
				probe.add_segment(probe_origin + direction * travelled, center, not hurtboxes.is_empty())
			if not hurtboxes.is_empty():
				if probe != null:
					probe.end_capture()
				# El alcance extra adelanta la deteccion, sin adelantar al jugador.
				_player.global_position = from + direction * maxf(0.0, travelled - extra_reach)
				_face_flat(hurtboxes[0].global_position - _player.global_position)
				# Al cerrar el Mover sale el golpe diferido del paso (AFTER_MOVER).
				_player.mover.notify_owner_landed_hit()
				return
			travelled = next
		if probe != null:
			probe.end_capture()
		await get_tree().physics_frame

## Radio de la capsula del Player: el dash se frena con el cuerpo justo tocando al enemigo.
func _player_radius() -> float:
	for child in _player.get_children():
		if child is CollisionShape3D and (child as CollisionShape3D).shape is CapsuleShape3D:
			return ((child as CollisionShape3D).shape as CapsuleShape3D).radius
	return 0.5

func _begin_attack_probe_debug() -> AttackProbeDebug:
	if not AttackProbeDebug.enabled:
		return null
	if _attack_probe_debug == null:
		_attack_probe_debug = AttackProbeDebug.new()
		_attack_probe_debug.name = "SwordAttackProbes"
		add_child(_attack_probe_debug)
	_attack_probe_debug.begin_capture()
	return _attack_probe_debug

## Hurtboxes de enemigos golpeables dentro de la esfera consultada.
func _enemy_hurtboxes_at(center: Vector3, radius: float, probe: AttackProbeDebug) -> Array[Hurtbox]:
	var found: Array[Hurtbox] = []
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, center)
	query.collision_mask = World.LAYER_HURTBOX
	query.collide_with_areas = true
	query.collide_with_bodies = false
	for result in _player.get_world_3d().direct_space_state.intersect_shape(query, 32):
		var hurtbox := result.get("collider") as Hurtbox
		if hurtbox != null and hurtbox.owner_node != _player and hurtbox.owner_node is EnemyBase \
				and hurtbox.can_receive_hit():
			found.append(hurtbox)
	if probe != null:
		probe.add_shape(query.shape, query.transform, not found.is_empty())
	return found

## Horizontal perpendicular al recorrido (hacia la izquierda de la marcha).
## Golpe aéreo NORMAL (no cargado) conectado: suspende al enemigo en el aire con un hold puro
## (Floater, sin recorrido) mientras dura el juggle — simétrico al air-hit-float del jugador. Sin
## esto, pegarle en plena caída no lo frena: solo lo sostenía el Mover/hang del launcher, ya vencido
## (ver obsidian/Plan Autoridad Vertical). Cada golpe renueva el tiempo (el Floater usa max), así el
## enemigo queda "pegado" durante el combo y cae al dejar de golpearlo. request_float ya exige que el
## enemigo esté aéreo y quebrado, así que un golpe en tierra o a un objetivo entero no hace nada.
func _on_aerial_normal_hit(hurtbox: Hurtbox, _died: bool) -> void:
	# El hold depende de que el ENEMIGO esté en el aire (lo valida request_float), no de dónde esté
	# el jugador: el juggle común es pegarle al enemigo cayendo desde el piso. Un golpe a un enemigo
	# en tierra no hace nada: request_float exige aéreo + quebrado.
	#
	# Se excluye el golpe que YA está sacando al enemigo, porque el Floater le pelearía al Mover. Se
	# pregunta por PASO y no por gesto: la Y cargada aérea son tres golpes, y los dos primeros TIENEN
	# que sostener al enemigo o el remate le pega al aire.
	if profile_moves_enemy_on_hit():
		return
	var f := _t().air_hit_enemy_floater
	if f == null or f.duration <= 0.0:
		return
	var target: Node = hurtbox.owner_node
	if target is EnemyBase:
		(target as EnemyBase).request_float(f.duration, f.fall_scale)
	elif target.has_method("request_float"):
		target.call("request_float", f.duration, f.fall_scale)

# ---- Coreografía (la pone la animación: cada paso trae su AttackClip) ----

## Los dos combos (bóveda Armas) ahora son datos; esto queda como mapa de lo que declara el .tres:
##
##   Terrestre  X X X X            → swing, swing, estocada, estocada
##              X X (espera) X X   → los golpes 3-4 pasan a vueltas + empuje en el último
##   Aéreo      X X X              → diagonal, diagonal, hachazo (spikea al suelo)
##              X (espera) X X     → diagonal, vuelta, vuelta (empuja hacia adelante)
##              X X (espera) X     → diagonal, diagonal, PLUNGE: vos y el golpeado bajan juntos
##
## Los tres recorridos del aéreo —el hop de la primera vuelta, el spike del finisher y el plunge—
## viven en el AttackMovementProfile del paso que los emite. El spike y el plunge salen en
## WINDOW_END porque arrancarlos durante el swing saca al objetivo del alcance del propio golpe.

## Estira el hitbox del finisher aéreo mientras dura el golpe y lo restaura al cerrar.
## Sin disco aéreo, el alcance extra del hachazo sale de alargar la cápsula de la hoja (su eje
## corre a lo largo de la hoja, así que el estirón extiende el alcance del corte).
## La restauración es incondicional e idempotente: aunque un cargado cancele el combo a
## mitad, el timer devuelve el shape base igual (no contamina el golpe siguiente).
func _run_finisher_v_stretch(duration: float) -> void:
	var s := _t().air_finisher_hitbox_v_scale
	if s <= 1.0 or _blade_capsules.is_empty():
		return
	for index in _blade_capsules.size():
		_blade_capsules[index].height = _blade_base_heights[index] * s
	await wait_seconds(duration)
	_restore_finisher_hitboxes()

func _restore_finisher_hitboxes() -> void:
	for index in _blade_capsules.size():
		_blade_capsules[index].height = _blade_base_heights[index]

func _t() -> SwordTuning:
	return tuning as SwordTuning

func _default_tuning() -> WeaponTuning:
	return SwordTuning.new()

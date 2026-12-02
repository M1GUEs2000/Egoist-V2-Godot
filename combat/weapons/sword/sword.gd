class_name Sword extends WeaponBase
## Espada (bóveda: Armas/Espada): tap = combo de 4 + rama espera + sweet spot;
## Y cargado = tajos proyectados. X cargado = dash ofensivo (gasta 1 barra).
## Swings 100% procedurales (tweens de quaternion sobre la Hand), SIN AnimationPlayer.
## Los combos son DATOS: SwordTuning.ground_combo / air_combo los declaran paso por paso y el motor
## de WeaponBase (run_attack_sequence) los recorre. Acá quedan los especiales y los arcos de mano.
# ponytail: personalidades X/Y como funcs aquí; extraer strategy cuando exista la 2ª arma.

## El menu de pausa cambio la variante de un gesto (ver set_loadout_choice).
signal loadout_changed(slot: StringName, index: int)

const AttackProbeDebug := preload("res://combat/attack_probe_debug.gd")

## Gestos que el menu de pausa deja cambiar, en el orden en que los muestra: id -> etiqueta. La
## opcion 0 es siempre "Actual" (la secuencia de siempre del SwordTuning); las demas salen del array
## `<id>_options` del tuning. En los cargados una variante reemplaza al gesto entero (ver
## `_charged_variant`), no solo su secuencia.
## Filas del menu de pausa: el TIPO de cada boton en suelo y en aire. Los taps direccionales y el
## cargado de ese boton derivan de el (LOADOUT_GESTURES): no se eligen sueltos.
const LOADOUT_SLOTS := {
	&"x_ground": "X  (suelo)",
	&"x_air": "X  (aire)",
	&"y_ground": "Y  (suelo)",
	&"y_air": "Y  (aire)",
}
## Gestos que heredan el tipo de cada fila. Cada gesto corre la variante de su `<gesto>_options` (en
## SwordTuning) que se llama igual que el tipo elegido; si no tiene una con ese nombre, la "Actual".
const LOADOUT_GESTURES := {
	&"x_ground": [&"charged_x_ground"],
	&"x_air": [&"charged_x_air"],
	&"y_ground": [&"tap_forward_y_ground", &"tap_back_y_ground"],
	&"y_air": [&"tap_back_y_air"],
}
const LOADOUT_CURRENT_LABEL := "Actual"
## Donde queda guardado lo elegido en el menu de pausa, para la proxima corrida. Por NOMBRE de la
## opcion y no por indice: reordenar o agregar variantes en el tuning no cambia lo elegido.
const LOADOUT_SAVE_PATH := "user://sword_loadout.cfg"
const LOADOUT_SAVE_SECTION := "loadout"

# Clips UAL2 del plan de la bóveda (Animacion Espada) — nombres verificados contra el .glb.
const ANIM_REGULAR_A := &"Sword_Regular_A"
const ANIM_REGULAR_B := &"Sword_Regular_B"
const ANIM_REGULAR_C := &"Sword_Regular_C"
const ANIM_DASH := &"Sword_Dash"
const ANIM_HEAVY := &"Sword_Heavy_Combo"
# Sword_Launcher (golpe vertical terrestre) dejo de ser constante: los dos gestos que lo usan
# (Y cargada suelo y tap atras+Y suelo) lo declaran en su AttackClip. Ver data/sword_ground_charged_y.tres
# y data/sword_tap_back_y_ground.tres.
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
## Este X cargado aereo es sweet spot y termina en Stab_State si conecta (ver SwordStab). Se decide al
## soltar la carga: `sweet_spot` se limpia en el press siguiente.
var _charged_x_stab_armed := false
var _stab: SwordStab
## X cargado de SUELO (corte pasante, ver `_begin_ground_charged_x_window`). Reusa la esfera del
## dash aereo, pero no se corta en el primer impacto: le pega una vez a cada Hurtbox del
## camino. `_ground_charged_x_hits` es el MISMO array que `_already_hit` del hitbox (share_already_hit),
## asi el Area3D y el barrido no pueden cobrar dos veces al mismo enemigo.
var _ground_charged_x_id := 0
var _ground_charged_x_active := false
var _ground_charged_x_sweet := false
var _ground_charged_x_hits: Array[Hurtbox] = []
var _ground_charged_x_stun: StunSettings
## El X cargado en curso es el tipo "Dash" del menu (choreography `*_charged_x_dash`): el mismo
## recorrido que el Actual, con otros sweet spots (ver el grupo `dash_` del tuning).
var _charged_x_dash_type := false
## Dash aereo: el objetivo es un lock-on duro, y entonces solo a el se lo atraviesa.
var _charged_x_marked := false
var _charged_x_dash_sweet := false
var _directional_x_effect_routine := -1
var _extension_aim_active := false
var _extension_target: Node3D
var _extension_vfx: VfxLightBlade
var _extension_push_direction := Vector3.FORWARD
var _extension_rest_pose: Transform3D
var _extension_local_pommel: Vector3
var _thrust_sphere := SphereShape3D.new()
var _extension_box := BoxShape3D.new()
var _heavy_extension_capsule := CapsuleShape3D.new()
var _heavy_extension_active := false
var _heavy_blade_rest_position: Vector3
## Routine ID de la corrida de tap atras + Y aereo (plunge). Al terminarse, se solicita al Player un
## congelamiento que lo mantiene suspendido hasta pisar o cancelar con dash.
var _plunge_routine_id := -1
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
## Tipo elegido en el menu de pausa por fila (id de LOADOUT_SLOTS -> indice; 0 = "Actual").
## Vive en el arma y no en el tuning: el .tres es compartido y no se muta en runtime. Persiste entre
## corridas en LOADOUT_SAVE_PATH (ver `_load_loadout`).
var _loadout_choice := {}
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
@onready var _sword_pivot: Node3D = $Hand/Pivot
@onready var _blade_pommel: Marker3D = $Hand/Pivot/BladeMesh/Pommel
@onready var _blade_tip: Marker3D = $Hand/Pivot/BladeMesh/TrailTip

func setup(player: Player) -> void:
	super.setup(player)
	_load_loadout()
	setup_vertical_hitbox(_vertical_hitbox, _t().vertical_hitbox_deals_damage, tuning.stun)
	# El golpe vertical terrestre (cargado Y) SI se parria: clavarlo en un enemigo atacando cuenta como
	# parry (usa parry_poise_charged_y). setup_vertical_hitbox lo deja en false; lo reactivamos aca.
	_vertical_hitbox.can_be_parried = true
	_charged_x_dash_hitbox.source = player
	_charged_x_dash_hitbox.can_be_parried = true
	_charged_x_dash_hitbox.contact_filter = _accept_charged_x_contact
	(_charged_x_dash_shape.shape as SphereShape3D).radius = _t().charged_x_dash_hit_radius
	_charged_x_dash_hitbox.landed.connect(_on_charged_x_dash_hit)
	_stab = SwordStab.new()
	_stab.name = "Stab"
	add_child(_stab)
	_stab.setup(player, _t())

	# El spike del Enemy en la Y cargada aerea ya no se engancha acá: es `enemy_travel` en ON_HIT
	# dentro de su perfil, y lo cobra WeaponBase._on_hit para cualquier golpe del arma.
	_blade_hitbox.landed.connect(_on_aerial_normal_hit)
	_thrust_hitbox.source = player
	_thrust_hitbox.share_already_hit(_shared_dedup)
	_thrust_hitbox.landed.connect(_on_hit.bind(_thrust_hitbox))
	_thrust_hitbox.parried.connect(_on_parried)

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
	return (is_chain_playing() and current_kind() in [&"charged_y_projectile", &"charged_variant"]) \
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

## Tap atras relativo al target lockeado seguido de Y.
func try_lock_back_y_launcher() -> bool:
	if is_attack_input_locked() or _t().tap_back_y_window <= 0.0:
		return false
	_use_blade(World.Slot.Y)
	cancel_routines()
	reset_hit_profile()
	if _player.is_airborne():
		_run_air_back_y_plunge()
	else:
		_run_enemy_only_launcher()
	return true

func lock_back_y_launcher_window() -> float:
	return _t().tap_back_y_window

## Tap adelante relativo al target lockeado seguido de Y.
func try_lock_forward_y_push() -> bool:
	if is_attack_input_locked() or lock_forward_y_push_window() <= 0.0:
		return false
	_use_blade(World.Slot.Y)
	cancel_routines()
	reset_hit_profile()
	_run_forward_y_push()
	return true

func lock_forward_y_push_window() -> float:
	return 0.0 if _player.is_airborne() else _t().tap_forward_y_window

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
	if _stab != null:
		_stab.end()
	_stop_charged_x_dash()
	_stop_ground_charged_x()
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

# ---- Variantes por gesto (menu de pausa) ----

func loadout_slots() -> Array[StringName]:
	var slots: Array[StringName] = []
	slots.assign(LOADOUT_SLOTS.keys())
	return slots

func loadout_label(slot: StringName) -> String:
	return LOADOUT_SLOTS.get(slot, String(slot))

## Tipos de la fila, con "Actual" primero: los nombres de las variantes de todos sus gestos, sin
## repetir (un tipo puede existir solo para el cargado, por ejemplo).
func loadout_option_names(slot: StringName) -> PackedStringArray:
	var names := PackedStringArray([LOADOUT_CURRENT_LABEL])
	for gesture: StringName in LOADOUT_GESTURES.get(slot, []):
		for move in _loadout_options(gesture):
			var move_name := move.display_name if move != null and move.display_name != "" else "?"
			if not names.has(move_name):
				names.append(move_name)
	return names

func loadout_choice(slot: StringName) -> int:
	return _loadout_choice.get(slot, 0)

func set_loadout_choice(slot: StringName, index: int) -> void:
	index = clampi(index, 0, loadout_option_names(slot).size() - 1)
	if loadout_choice(slot) == index:
		return
	_loadout_choice[slot] = index
	_save_loadout()
	loadout_changed.emit(slot, index)

## Recupera lo elegido en la corrida anterior. Una opcion que ya no existe en el tuning vuelve a
## "Actual" sin ruido: el archivo es del jugador, no del proyecto.
func _load_loadout() -> void:
	var config := ConfigFile.new()
	if config.load(LOADOUT_SAVE_PATH) != OK:
		return
	for slot in loadout_slots():
		var saved: Variant = config.get_value(LOADOUT_SAVE_SECTION, String(slot), "")
		if not saved is String or saved == "":
			continue
		var index := loadout_option_names(slot).find(saved)
		if index > 0:
			_loadout_choice[slot] = index

func _save_loadout() -> void:
	var config := ConfigFile.new()
	for slot in loadout_slots():
		config.set_value(LOADOUT_SAVE_SECTION, String(slot),
				loadout_option_names(slot)[loadout_choice(slot)])
	var error := config.save(LOADOUT_SAVE_PATH)
	if error != OK:
		push_warning("No se pudo guardar la eleccion de la Espada en %s (%s)"
				% [LOADOUT_SAVE_PATH, error_string(error)])

func _loadout_options(slot: StringName) -> Array[SwordMove]:
	var options: Array[SwordMove] = []
	var declared: Variant = _t().get(String(slot) + "_options")
	if declared is Array:
		options.assign(declared)
	return options

## La secuencia que corre el gesto: su variante con el nombre del tipo elegido en su fila, o `current`
## (la del tuning) si se eligio "Actual" o el gesto no tiene variante de ese tipo.
func _loadout_sequence(gesture: StringName, current: AttackSequence) -> AttackSequence:
	var slot := _loadout_slot_of(gesture)
	var index := loadout_choice(slot)
	if index <= 0:
		return current
	var chosen := loadout_option_names(slot)[index]
	for move in _loadout_options(gesture):
		if move != null and move.display_name == chosen and move.sequence != null:
			return move.sequence
	return current

## La fila del menu de la que deriva el gesto.
func _loadout_slot_of(gesture: StringName) -> StringName:
	for slot: StringName in LOADOUT_GESTURES:
		if LOADOUT_GESTURES[slot].has(gesture):
			return slot
	return &""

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
	if airborne and slot == World.Slot.Y:
		if not is_attack_input_locked():
			_use_blade(slot)
			run_attack_sequence(&"tap_neutral_y_air", _t().tap_neutral_y_air_sequence)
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
			_run_finisher_v_stretch()
		&"air_y_plunge":
			_hold_stationary_air_y(duration)
		&"air_charged_x":
			_charged_x_dash_type = false
			_charged_x_dash_sweet = sweet_spot
			_face_charged_x_target()
		&"ground_charged_x":
			_charged_x_dash_type = false
		&"air_charged_x_dash":
			# El Dash corre como variante del menu, sin pasar por `_hold_x`: arma aca lo que aquel
			# arma al soltar la carga. Siempre persigue (hard o soft); sin stab.
			_charged_x_dash_type = true
			_charged_x_dash_sweet = sweet_spot
			_charged_x_stab_armed = false
			_charged_x_marked = _player.lock_on.is_locked
			_charged_x_target = _player.lock_on.attack_target()
			_face_charged_x_target()
		&"ground_charged_x_dash":
			_charged_x_dash_type = true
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
		&"air_charged_x", &"air_charged_x_dash":
			note_step_slash(step, duration, clip)
			_begin_air_charged_x_window(step)
		&"ground_charged_x", &"ground_charged_x_dash":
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
	effect_duration = maxf(effect_duration, 2.0 / Engine.physics_ticks_per_second)
	_directional_x_effect_routine = routine
	begin_damage_window(minf(duration, delay), false, clip)
	await wait_seconds(delay)
	if not is_routine_current(routine):
		return
	if _window_hitbox != null:
		end_damage_window()
	_directional_x_effect_routine = -1
	_thrust_hitbox.damage = _blade_hitbox.damage
	_thrust_hitbox.stun = _blade_hitbox.stun
	begin_damage_window(effect_duration, runs_profile_hooks, null, _thrust_hitbox)
	arm_push(push, 0.0)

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
	_extension_box.size = Vector3(t.extension_hit_width, t.extension_hit_width, reach)
	_thrust_shape.shape = _extension_box
	_thrust_shape.position = Vector3(0.0, 0.0, -reach * 0.5)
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
		var wait := _t().dash_ground_sweet_delay if _charged_x_dash_type \
				else _t().ground_charged_x_sweet_launch_delay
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
		if _charged_x_dash_type:
			_dash_ground_sweet_slashes(hurtbox, _charged_x_dash_hitbox.damage, _ground_charged_x_stun)
		else:
			_launch_ground_charged_x_sweet(hurtbox.owner_node)

## Sweet spot del Dash de suelo: `dash_ground_sweet_delay` despues de cortarlo, al enemigo le caen
## `dash_ground_sweet_slashes` slashes seguidos, cada uno con `dash_ground_sweet_slash_damage_scale`
## del daño del corte. Igual que el launcher del Actual, el timer es de CADA enemigo y no depende de
## la rutina: empezar otro ataque no los cancela.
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

## Sweet spot del X cargado de suelo: el enemigo espera stuneado `ground_charged_x_sweet_launch_delay`
## y sale disparado hacia arriba con el humo del push. El timer es de CADA enemigo y arranca al
## cortarlo, asi salen en el orden en que los atravesaste. No depende de la rutina del arma: el
## gesto ya termino cuando salen los ultimos, y empezar otro ataque no puede cancelarlos.
##
## Es un LAUNCHER de verdad, en el mismo orden que el de la Y cargada: primero el recorrido y, ya en
## el aire, el stun. Ese stun aereo es el que dispara la animacion de launcher (stun aereo, acostado).
func _launch_ground_charged_x_sweet(target: Node) -> void:
	var settings := _t().ground_charged_x_sweet_launch
	var stun := _t().ground_charged_x_sweet_launch_stun
	if settings == null or target == null:
		return
	# El launcher es parte del gesto aunque salga despues de su rutina: si el corte lo dejo en 0
	# (Finisher), sigue retenido durante la espera y la subida, y muere al terminar de subir.
	var enemy := target as EnemyBase
	var held_health: Health = enemy.health if enemy != null else null
	if held_health != null:
		_player.finisher.pin(held_health)
	await get_tree().create_timer(_t().ground_charged_x_sweet_launch_delay, false, true).timeout
	if not is_instance_valid(target):
		return
	if enemy == null:
		if target.has_method("request_mover"):
			target.call("request_mover", settings, stun)
		return
	if enemy.is_dead():
		_player.finisher.unpin(held_health)
		return
	# El stun del corte dura justo la espera, asi que puede haber vencido en este mismo frame. El
	# premio no puede depender de eso ni del poise que haya recuperado: se lo re-stunea en el piso
	# para que el Mover entre por el gate de autoridad vertical (`can_accept_vertical_control`).
	if stun != null and not enemy.is_stunned():
		enemy.apply_stun(stun.duration_for(false))
	if not enemy.request_mover(settings, stun, false, false, true):
		_player.finisher.unpin(held_health)
		return
	if stun != null:
		# Ya en el aire: el stun aereo lo acuesta y pone la animacion de launcher.
		enemy.apply_stun(stun.duration_for(true))
	while is_instance_valid(enemy) and not enemy.is_dead() and enemy.mover.is_moving():
		await get_tree().physics_frame
	_player.finisher.unpin(held_health)

## X cargado AEREO (con o sin sweet spot, cada uno con su secuencia): solo el recorrido. La ventana
## dura lo que dura el Mover del paso, con la pose de Sword_Dash congelada; si la secuencia tiene
## `tracking` persigue al objetivo. Le pega al PRIMER enemigo que toca y nada mas.
func _begin_air_charged_x_window(step: AttackStep) -> void:
	_charged_x_dash_id += 1
	var id := _charged_x_dash_id
	_charged_x_dash_connected = false
	_charged_x_hits.clear()
	# El stab no hace daño: lo hacen el salto y los ataques que salen de el.
	_charged_x_dash_hitbox.damage = 0.0 if _charged_x_stab_armed else _blade_hitbox.damage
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
	if _extension_aim_active:
		_update_extension_aim()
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
			and (not _charged_x_dash_type or not _charged_x_marked or _is_charged_x_target(hurtbox))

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
	if _charged_x_dash_type:
		# Dash: no frena en el enemigo, lo atraviesa (no avisa al Mover). El tracking ya se apago
		# con `_charged_x_dash_connected`, asi que no da la vuelta para volver a buscarlo.
		if _charged_x_dash_sweet and not died:
			_run_dash_air_sweet.call_deferred(hurtbox)
		return
	# Con stop_on Hit en el Mover del paso, el dash frena en el enemigo; sin Hit sigue de largo.
	_player.mover.notify_owner_landed_hit()
	if _charged_x_stab_armed and not died:
		# Diferido: corre despues de que el golpe y el cierre del Mover terminen de repartir sus
		# Floaters/Movers, y el stab los pisa con los suyos.
		_begin_stab.call_deferred(hurtbox)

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
func _run_dash_air_sweet(hurtbox: Hurtbox) -> void:
	if not is_instance_valid(hurtbox):
		return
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
				_end_dash_air_sweet()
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
					_end_dash_air_sweet()
					return
	_face_flat(center - _player.global_position)
	_end_dash_air_sweet()
	_player.floater.start_float(t.dash_air_sweet_end_float, t.dash_air_sweet_end_fall_scale)

func _end_dash_air_sweet() -> void:
	if _player != null:
		_player.collision_mask |= World.LAYER_ENEMY

func _begin_stab(hurtbox: Hurtbox) -> void:
	if is_instance_valid(hurtbox):
		_stab.begin(hurtbox)

func is_stabbing() -> bool:
	return _stab != null and _stab.is_active()

## X dentro del Stab_State. El stick se lee contra el enemigo clavado, no contra el lock-on: atras
## (alejandose) = spike, adelante (hacia el) = lo saca hacia arriba y adelante, neutro o de costado =
## el combo aereo desde el golpe A.
func try_stab_x() -> bool:
	if not is_stabbing():
		return false
	var t := _t()
	var to_enemy := _stab.direction_to_enemy()
	var kind: StringName = &"air"
	var sequence := t.air_combo
	var input := _player.locomotion.read_move_input()
	if _player.locomotion.has_move_input(input):
		var dot := _player.locomotion.camera_relative(input).normalized().dot(to_enemy)
		if dot <= -t.stab_direction_dot and t.stab_back_x_sequence != null:
			kind = &"stab_back_x"
			sequence = t.stab_back_x_sequence
		elif dot >= t.stab_direction_dot and t.stab_forward_x_sequence != null:
			kind = &"stab_forward_x"
			sequence = t.stab_forward_x_sequence
	_stab.end_for_attack()
	_use_blade(World.Slot.X)
	cancel_routines()
	reset_hit_profile()
	_face_flat(to_enemy)
	if kind == &"air":
		run_attack_sequence(kind, sequence, false, false, wall_slide_chain_cap())
		return true
	_player.locomotion.lock_facing(tuning.swing_time)
	_player.locomotion.lock_movement(tuning.swing_time)
	run_attack_sequence(kind, sequence)
	return true

## Salto dentro del Stab_State: el cuerpo lo saca SwordStab.jump; aca se cobra el golpe al enemigo y
## su empujon hacia el lado contrario del salto.
func try_stab_jump(aim: Vector3) -> bool:
	if not is_stabbing():
		return false
	var hurtbox := _stab.hurtbox()
	var push_direction := _stab.jump(aim)
	cancel_routines()
	_hit_stab_enemy(hurtbox, push_direction)
	return true

## Golpe del salto del stab: daño y stun de `stab_jump_stun`, y despues el push (el push exige el
## stun previo, ver EnemyBase.push).
func _hit_stab_enemy(hurtbox: Hurtbox, push_direction: Vector3) -> void:
	if hurtbox == null or not is_instance_valid(hurtbox) or not hurtbox.can_receive_hit():
		return
	var t := _t()
	var stun := t.stab_jump_stun
	var damage := stun.damage if stun != null and stun.damage >= 0.0 else _blade_hitbox.damage
	var died := hurtbox.receive_hit(_player, damage, push_direction, stun)
	ComboTracker.register_hit()
	register_weapon_hit(hurtbox, died, false, false, stun)
	_spawn_hit_vfx(hurtbox)
	CameraRig.request_shake(self, CameraRig.ShakeSource.ATTACK_HIT)
	var target := hurtbox.owner_node
	if not died and t.stab_jump_enemy_push != null and target != null and target.has_method("push"):
		target.call("push", push_direction, t.stab_jump_enemy_push)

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

## En SUELO, X cargado es el corte pasante (`ground_charged_x_sequence`): un Mover hacia adelante
## que atraviesa a todos los enemigos y termina por distancia o pared; con sweet spot cada enemigo
## cortado sale disparado hacia arriba a su propio tiempo.
##
## En el AIRE es solo el recorrido: `charged_x_sequence`, o `charged_x_sweet_sequence` con sweet
## spot. Si la secuencia tiene `tracking` persigue al objetivo hard o soft; le pega al primer enemigo.
func _hold_x() -> void:
	cancel_routines()
	reset_hit_profile()
	var variant := _charged_x_variant()
	if variant != null:
		_run_charged_x_variant(variant)
		return
	var grounded := not _player.is_airborne()
	var air_sequence := _t().charged_x_sequence
	if sweet_spot and _t().charged_x_sweet_sequence != null:
		air_sequence = _t().charged_x_sweet_sequence
	# Aire con tracking: captura un solo objetivo al soltar la carga (hard primero, soft como
	# asistencia) y lo sigue durante el recorrido aunque cambie el stick. Sin objetivo va recto.
	_charged_x_target = null
	_charged_x_stab_armed = not grounded and sweet_spot and _t().stab_enabled
	if not grounded and air_sequence != null and air_sequence.tracking:
		_charged_x_target = _player.lock_on.attack_target()
	var cost_scale := tuning.meter_cost_scale(sweet_spot)
	if not _player.meter.spend_charged(1, true, cost_scale):
		# Sin barra no nace el cargado: conserva el fallback historico a un golpe normal.
		_tap_combo()
		return
	if grounded:
		_ground_charged_x_sweet = sweet_spot
		run_attack_sequence(&"charged_x", _t().ground_charged_x_sequence, sweet_spot, true)
		return
	run_attack_sequence(&"charged_x", air_sequence, sweet_spot, true)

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
			_loadout_sequence(&"tap_back_y_ground", _t().tap_back_y_ground_sequence),
			_try_spend_tap_back_y_meter())

## Mismo boton que el resto de los taps direccionales (RT = gasto de meter). Sin barra el launcher
## sale igual —con su push incluido— y solo se pierden los pasos que la secuencia declara con
## `repeat_with_meter`: no hay fallback a otro golpe porque el gesto ya es gratis de base.
func _try_spend_tap_back_y_meter() -> bool:
	if not Input.is_action_pressed("meter_button"):
		return false
	return _player.meter.spend_bars(_t().tap_back_y_meter_cost)

## El plunge base baja aunque falle el golpe. RT conserva la variante equipada.
func _run_air_back_y_plunge() -> void:
	var with_meter := _try_spend_tap_back_y_meter()
	if not with_meter:
		run_attack_sequence(&"tap_back_y_air_plunge", _t().tap_back_y_air_plunge_sequence)
		return
	_face_locked_target()
	_player.locomotion.lock_facing(tuning.swing_time)
	_player.locomotion.lock_movement(tuning.swing_time)
	_player.bump_velocity = Vector3.ZERO
	_plunge_routine_id = _routine_id
	run_attack_sequence(&"tap_back_y",
			_loadout_sequence(&"tap_back_y_air", _t().tap_back_y_air_sequence), true)

func _run_forward_y_push() -> void:
	var powered := _try_spend_forward_y_meter()
	# El RT alarga la hitbox. El runner conserva los pasos del swing sin RT.
	_face_locked_target()
	_player.locomotion.lock_facing(tuning.swing_time)
	_player.locomotion.lock_movement(tuning.swing_time)
	_player.bump_velocity = Vector3.ZERO
	var kind: StringName = &"tap_forward_y_extension" if powered else &"tap_forward_y"
	run_attack_sequence(kind,
			_loadout_sequence(&"tap_forward_y_ground", _t().tap_forward_y_ground_sequence),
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
	var sequence := _charged_x_variant()
	if sequence == null:
		if not _player.is_airborne():
			sequence = t.ground_charged_x_sequence
		elif sweet_spot and t.charged_x_sweet_sequence != null:
			sequence = t.charged_x_sweet_sequence
		else:
			sequence = t.charged_x_sequence
	return automatic_sequence_duration(sequence, sweet_spot)

func _charged_x_variant() -> AttackSequence:
	var id: StringName = &"charged_x_air" if _player.is_airborne() else &"charged_x_ground"
	return _loadout_sequence(id, null)

func _run_charged_x_variant(sequence: AttackSequence) -> void:
	if not _player.meter.spend_charged(1, true, tuning.meter_cost_scale(sweet_spot)):
		_tap_combo()
		return
	_face_locked_target()
	run_attack_sequence(&"charged_variant", sequence, sweet_spot, true)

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
func _run_finisher_v_stretch() -> void:
	var s := _t().air_finisher_hitbox_v_scale
	if s <= 1.0 or _blade_capsules.is_empty():
		return
	for index in _blade_capsules.size():
		_blade_capsules[index].height = _blade_base_heights[index] * s
	await wait_seconds(tuning.air_step_time)
	_restore_finisher_hitboxes()

func _restore_finisher_hitboxes() -> void:
	for index in _blade_capsules.size():
		_blade_capsules[index].height = _blade_base_heights[index]

func _t() -> SwordTuning:
	return tuning as SwordTuning

func _default_tuning() -> WeaponTuning:
	return SwordTuning.new()

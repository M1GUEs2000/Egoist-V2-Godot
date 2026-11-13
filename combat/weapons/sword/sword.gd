class_name Sword extends WeaponBase
## Espada (bóveda: Armas/Espada): tap = combo de 4 + rama espera + sweet spot;
## Y cargado = golpe vertical / Y cargada aérea. X cargado = dash ofensivo (gasta 1 barra).
## Swings 100% procedurales (tweens de quaternion sobre la Hand), SIN AnimationPlayer.
## Los combos son DATOS: SwordTuning.ground_combo / air_combo los declaran paso por paso y el motor
## de WeaponBase (run_attack_sequence) los recorre. Acá quedan los especiales y los arcos de mano.
# ponytail: personalidades X/Y como funcs aquí; extraer strategy cuando exista la 2ª arma.

## El menu de pausa cambio la variante de un gesto (ver set_loadout_choice).
signal loadout_changed(slot: StringName, index: int)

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
	&"x_ground": [&"tap_forward_x_ground", &"tap_back_x_ground", &"charged_x_ground"],
	&"x_air": [&"tap_forward_x_air", &"tap_back_x_air", &"charged_x_air"],
	&"y_ground": [&"tap_forward_y_ground", &"tap_back_y_ground", &"charged_y_ground"],
	&"y_air": [&"tap_forward_y_air", &"tap_back_y_air", &"charged_y_air"],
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
# El recorte 2.40-2.70 de Sword_Heavy_Combo para el plunge dejo de ser constante: es el
# start_time/end_time del AttackClip de su paso (data/sword_tap_back_y_air.tres).

var _aerial_charged_y_active := false
## Un cargado elegido en el menu de pausa esta corriendo (ver `_run_charged_variant`). Igual que la
## Y cargada aerea: el resto del arma no le corta el momentum aereo.
var _charged_variant_active := false
## El paso en curso dispara la onda circular y no el tajo (`choreography = &"ring_wave"`). Se anota en
## on_sequence_step porque el disparo llega diferido (`projectile_at`) y sin el paso.
var _ring_wave_step := false
## La onda del paso en curso sale de un slam: usa `ring_wave_slam_radius` en vez de `ring_wave_radius`.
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
## Este X cargado aereo es sweet spot y termina en Stab_State si conecta (ver SwordStab). Se decide al
## soltar la carga: `sweet_spot` se limpia en el press siguiente.
var _charged_x_stab_armed := false
var _stab: SwordStab
## X cargado de SUELO (corte pasante, ver `_begin_ground_charged_x_window`). Reusa el hitbox y el
## barrido del dash aereo, pero no se corta en el primer impacto: le pega una vez a cada Hurtbox del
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
## El torbellino del Y cargado "Dash" esta girando (ver `_run_whirlwind`).
var _whirlwind_active := false
## Rutina X direccional cuyo movimiento/vueltas aun bloquean la ejecucion del hold.
var _directional_x_routine_id := -1
var _directional_x_animation_done := true
## Routine ID de la corrida de tap atras + Y aereo (plunge). Al terminarse, se solicita al Player un
## congelamiento que lo mantiene suspendido hasta pisar o cancelar con dash.
var _plunge_routine_id := -1
var _directional_x_mover_pending := false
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
## Ventana de un paso `dash_impact`, guardada hasta el contacto: la hoja no pega durante el recorrido
## (ver `_run_dash_impact`). `_dash_impact_step` en null = no hay ventana esperando.
var _dash_impact_step: AttackStep = null
var _dash_impact_clip: AttackClip = null
var _dash_impact_duration := 0.0
var _dash_impact_hooks := true
var _dash_impact_requested_at := 0.0
## El dash ya detecto al enemigo antes de que el paso pidiera su ventana (Mover AFTER_MOVER).
var _dash_impact_contact := false

@onready var _vertical_hitbox: Hitbox = $VerticalHitbox
@onready var _charged_x_dash_hitbox: Hitbox = $ChargedXDashHitbox
@onready var _charged_x_dash_shape: CollisionShape3D = $ChargedXDashHitbox/CollisionShape3D
@onready var _charged_x_dash_sweep: ShapeCast3D = $ChargedXDashSweep
@onready var _light_blade_shape: CollisionShape3D = $Hand/Pivot/BladeHitbox/CollisionShape3D
@onready var _heavy_blade_shape: CollisionShape3D = $Hand/Pivot/BladeHitbox/HeavyCollisionShape3D

func setup(player: Player) -> void:
	super.setup(player)
	_load_loadout()
	setup_vertical_hitbox(_vertical_hitbox, _t().ground_charged_y_deals_damage, tuning.stun)
	# El golpe vertical terrestre (cargado Y) SI se parria: clavarlo en un enemigo atacando cuenta como
	# parry (usa parry_poise_charged_y). setup_vertical_hitbox lo deja en false; lo reactivamos aca.
	_vertical_hitbox.can_be_parried = true
	_charged_x_dash_hitbox.source = player
	_charged_x_dash_hitbox.can_be_parried = true
	(_charged_x_dash_shape.shape as SphereShape3D).radius = _t().charged_x_dash_hit_radius
	_charged_x_dash_hitbox.landed.connect(_on_charged_x_dash_hit)
	_stab = SwordStab.new()
	_stab.name = "Stab"
	add_child(_stab)
	_stab.setup(player, _t())

	# El spike del Enemy en la Y cargada aerea ya no se engancha acá: es `enemy_travel` en ON_HIT
	# dentro de su perfil, y lo cobra WeaponBase._on_hit para cualquier golpe del arma.
	_blade_hitbox.landed.connect(_on_aerial_normal_hit)

	# Shape propio para el estiramiento del finisher aéreo: cada hoja duplica su cápsula
	# (el .tscn comparte el recurso entre instancias).
	for blade_shape_node: CollisionShape3D in [_light_blade_shape, _heavy_blade_shape]:
		if blade_shape_node != null and blade_shape_node.shape is CapsuleShape3D:
			var capsule := (blade_shape_node.shape as CapsuleShape3D).duplicate() as CapsuleShape3D
			blade_shape_node.shape = capsule
			_blade_capsules.append(capsule)
			_blade_base_heights.append(capsule.height)
	_apply_blade()

## La Y cargada aérea usa el MISMO hitbox que los taps: sin este flag, su auto-launch se comería
## el corte de momentum del air-hit-stall.
func is_charged_move_active() -> bool:
	return _aerial_charged_y_active or _charged_variant_active \
			or attack_movement_overrides_air_hit()

## Los especiales aereos de tap X manejan su propio float/Mover (lo declara `overrides_air_hit` en
## su perfil). Evitan que el air-hit-stall generico reemplace el hang propio del gesto.
func register_weapon_hit(hurtbox: Hurtbox, died: bool, cuts_air_momentum := true,
		triggers_player_float := true, hit_stun: StunSettings = null) -> void:
	if attack_movement_overrides_air_hit():
		super.register_weapon_hit(hurtbox, died, false, false, hit_stun)
		return
	super.register_weapon_hit(hurtbox, died, cuts_air_momentum, triggers_player_float, hit_stun)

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

## Tap atras relativo al target lockeado seguido de Y. No consume meter y puede salir tanto
## en suelo como en aire porque reutiliza el launcher terrestre y sus Movers.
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

## Tap adelante relativo al target lockeado seguido de Y. Reusa la vuelta final de la rama
## X X espera X X y solicita su propio Mover horizontal para el Player; el push solo sale en aire.
func try_lock_forward_y_push() -> bool:
	if is_attack_input_locked() or _t().tap_forward_y_window <= 0.0:
		return false
	_use_blade(World.Slot.Y)
	cancel_routines()
	reset_hit_profile()
	_run_forward_y_push()
	return true

func lock_forward_y_push_window() -> float:
	return _t().tap_forward_y_window

## Tap adelante relativo al target lockeado seguido de X. Hace la vuelta final sin avance,
## retroceso ni push.
func try_lock_forward_x_static_spin() -> bool:
	if is_attack_input_locked() or _t().tap_forward_x_window <= 0.0:
		return false
	_use_blade(World.Slot.X)
	cancel_routines()
	reset_hit_profile()
	_begin_directional_x()
	_run_forward_x_static_spin(_try_spend_tap_x_meter())
	return true

func lock_forward_x_static_spin_window() -> float:
	return _t().tap_forward_x_window

## Tap atras relativo al target lockeado seguido de X. Reusa la animacion del launcher, pero
## solo mueve al Player hacia atras: no activa hitbox vertical ni lanza al Enemy.
func try_lock_back_x_retreat() -> bool:
	if is_attack_input_locked() or _t().tap_back_x_window <= 0.0:
		return false
	_use_blade(World.Slot.X)
	cancel_routines()
	reset_hit_profile()
	_begin_directional_x()
	_run_back_x_retreat(_try_spend_tap_x_meter())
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
	return _directional_x_routine_id == _routine_id \
			and (not _directional_x_animation_done or _directional_x_mover_pending)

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

func _begin_directional_x() -> void:
	_directional_x_routine_id = _routine_id
	_directional_x_animation_done = false
	_directional_x_mover_pending = false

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
	# Entrada de ataque: devuelve el hitbox a su daño base. Sin esto, el bono de daño de un tap
	# direccional RT previo (ver _apply_tap_x_meter_damage) seguiría vivo en el combo siguiente.
	var airborne := _player.is_airborne()
	var use_heavy_ground := not airborne and slot == World.Slot.Y and _t().heavy_ground_combo != null
	var use_heavy_air := airborne and slot == World.Slot.Y and _t().heavy_air_combo != null
	var kind: StringName = &"air" if airborne else &"ground"
	if try_queue_combo(kind, slot):
		return
	if is_attack_input_locked():
		return
	_use_blade(slot)
	reset_hit_profile()
	var sequence: AttackSequence
	if airborne:
		sequence = _t().heavy_air_combo if use_heavy_air else _t().air_combo
	else:
		sequence = _t().heavy_ground_combo if use_heavy_ground else _t().ground_combo
	var alternate_sequence: AttackSequence
	if airborne:
		alternate_sequence = _t().air_combo if use_heavy_air else _t().heavy_air_combo
	else:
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
		_duration: float) -> void:
	_ring_wave_step = step.choreography == &"ring_wave"
	_ring_wave_slam = _ring_wave_step and step.slam
	_ring_wave_on_landing = false
	match step.choreography:
		&"ground_swing_l", &"ground_swing_r", &"ground_thrust", &"ground_spin":
			_player.hold_airborne_for_attack()
		&"air_finisher":
			_run_finisher_v_stretch()
		&"air_charged_x":
			_charged_x_dash_type = false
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
		&"dash_impact":
			_run_dash_impact()

## Los X cargados (suelo y aire) usan un hitbox propio que dura lo que dura su recorrido. La
## secuencia sigue siendo dueña del clip, daño, stun y del Mover; Sword solo reemplaza la ventana.
func begin_sequence_step_damage_window(step: AttackStep, duration: float,
		runs_profile_hooks: bool, clip: AttackClip) -> void:
	match step.choreography:
		&"air_charged_x", &"air_charged_x_dash":
			note_step_slash(step, duration, clip)
			_begin_air_charged_x_window(step)
		&"ground_charged_x", &"ground_charged_x_dash":
			note_step_slash(step, duration, clip)
			_begin_ground_charged_x_window(step)
		&"dash_impact":
			_defer_dash_impact_window(step, duration, runs_profile_hooks, clip)
		_:
			super.begin_sequence_step_damage_window(step, duration, runs_profile_hooks, clip)

## La ventana de un `dash_impact` no se abre al arrancar el paso: queda guardada y la abre el contacto
## (`_open_dash_impact_window`). Sin contacto no se abre nunca: el dash se pierde sin golpe. Una hoja
## que siguiera abierta del paso anterior se cierra aca para que no pegue durante el recorrido.
func _defer_dash_impact_window(step: AttackStep, duration: float, runs_profile_hooks: bool,
		clip: AttackClip) -> void:
	end_damage_window()
	_dash_impact_step = step
	_dash_impact_clip = clip
	_dash_impact_duration = duration
	_dash_impact_hooks = runs_profile_hooks
	_dash_impact_requested_at = World.now_for(_player)
	if _dash_impact_contact:
		_open_dash_impact_window()

## Abre la ventana guardada por lo que le queda al paso (nunca menos de dos ticks, para que el chequeo
## diferido de solapes de `Hitbox.begin_swing` alcance a ver al enemigo).
func _open_dash_impact_window() -> void:
	if _dash_impact_step == null:
		return
	var step := _dash_impact_step
	_dash_impact_step = null
	var elapsed := World.now_for(_player) - _dash_impact_requested_at
	var remaining := maxf(_dash_impact_duration - elapsed, 2.0 / Engine.physics_ticks_per_second)
	super.begin_sequence_step_damage_window(step, remaining, _dash_impact_hooks, _dash_impact_clip)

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
		# Mismo gate que Hitbox._on_area_entered: un enemigo del otro mundo o ya muerto no es impacto.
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
	_charged_x_dash_sweep.enabled = true
	_charged_x_sweep_from = _charged_x_dash_sweep.global_position
	_charged_x_dash_hitbox.begin_swing()
	emit_trail()
	while id == _charged_x_dash_id and _charged_x_dash_window_active and _player.mover.is_moving():
		await get_tree().physics_frame
	if id != _charged_x_dash_id or not _charged_x_dash_window_active:
		return
	_close_charged_x_dash_window()

## El Area3D cubre contactos normales; este barrido cubre el trayecto rapido del recorrido para
## que no pueda atravesar una Hurtbox entre dos ticks de fisica.
func _physics_process(_delta: float) -> void:
	if _ground_charged_x_active:
		_sweep_ground_charged_x()
		return
	if not _charged_x_dash_window_active:
		return
	if _charged_x_dash_connected:
		return
	_update_charged_x_tracking()
	_aim_charged_x_sweep()
	for index in _charged_x_dash_sweep.get_collision_count():
		var hurtbox := _charged_x_dash_sweep.get_collider(index) as Hurtbox
		if hurtbox == null or hurtbox.owner_node == _player:
			continue
		_apply_charged_x_dash_contact(hurtbox)

## Mismo barrido anti-tunneling que el aereo, pero cobra a TODOS los que toca en el frame.
func _sweep_ground_charged_x() -> void:
	_aim_charged_x_sweep()
	for index in _charged_x_dash_sweep.get_collision_count():
		var hurtbox := _charged_x_dash_sweep.get_collider(index) as Hurtbox
		if hurtbox == null or hurtbox.owner_node == _player:
			continue
		_apply_ground_charged_x_contact(hurtbox)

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
	_apply_charged_x_dash_contact(hurtbox, died, true)

## Primer enemigo del X cargado aereo: le cobra el golpe y apaga el hitbox. El recorrido sigue.
func _apply_charged_x_dash_contact(hurtbox: Hurtbox, died := false,
		damage_already_applied := false) -> void:
	if _charged_x_dash_connected:
		return
	# Dash con lock-on duro: solo cuenta el marcado; los demas se atraviesan sin golpe. (Si el Area3D
	# ya les cobro el daño, igual se deja pasar: el recorrido no se frena por ellos.)
	if _charged_x_dash_type and _charged_x_marked and not _is_charged_x_target(hurtbox):
		return
	if not damage_already_applied:
		# Mismo gate que Hitbox._on_area_entered: ya cobrado, del otro mundo o muerto.
		if hurtbox in _charged_x_hits or not hurtbox.can_receive_hit():
			return
		_charged_x_hits.append(hurtbox)
		var parry_target := hurtbox.owner_node
		var hit_direction := (hurtbox.global_position - _charged_x_dash_hitbox.global_position).normalized()
		if _charged_x_dash_hitbox.can_be_parried and parry_target != null 				and parry_target.has_method("try_parry") 				and parry_target.call("try_parry", _player, hit_direction):
			_charged_x_dash_hitbox.parried.emit(hurtbox)
			return
		_charged_x_dash_hitbox.about_to_hit.emit(hurtbox)
		died = hurtbox.receive_hit(_player, _charged_x_dash_hitbox.damage, hit_direction,
				_charged_x_dash_hitbox.stun)
	mark_sequence_step_hit()
	ComboTracker.register_hit()
	register_weapon_hit(hurtbox, died, false, false, _charged_x_dash_hitbox.stun)
	_spawn_hit_vfx(hurtbox)
	CameraRig.request_shake(self, CameraRig.ShakeSource.ATTACK_HIT)
	_charged_x_dash_connected = true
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
	var variant := _charged_variant(World.Slot.X)
	if variant != null:
		_run_charged_variant(World.Slot.X, variant)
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

# ---- Personalidad Y: golpe vertical / cargada aérea ----

func _hold_y() -> void:
	# Entrada de ataque: invalida la rutina en curso y desarma su push. Sin esto, el push que
	# arma el finisher de la rama espera sobrevive y el golpe vertical empuja en vez de mover.
	cancel_routines()
	reset_hit_profile()
	var variant := _charged_variant(World.Slot.Y)
	if variant != null:
		_run_charged_variant(World.Slot.Y, variant)
		return
	# En el aire: Y cargada aérea (movimiento propio + spike/rebote), no el golpe terrestre.
	if _player.is_airborne():
		_aerial_charged_y()
		return
	# Golpe vertical terrestre (ex AttackLauncher: solo desde el suelo — ya garantizado acá).
	# Cuesta 1 barra como cualquier cargado: elevar al enemigo abre el juggle entero, no puede ser
	# el único cargado gratis del arma.
	if not _player.meter.spend_charged(1, false):
		# ponytail: sin barra no hay launcher — cae al tap terrestre normal, igual que la Y aérea.
		_tap_combo()
		return
	_run_ground_launcher(sweet_spot)

## Launcher cargado: eleva al Player y al Enemy. Los dos Movers salen de su perfil; la ventana los
## reparte en su momento (el del Enemy antes del dano, el del Player con el hitbox).
##
## `with_meter` es el modificador comun del secuenciador: en taps significa RT y en un cargado
## significa haber soltado en sweet spot. Asi el mismo `repeat_with_meter` puede declarar el
## segundo golpe sin crear otra AttackSequence ni otro flag solo para este launcher.
func _run_ground_launcher(with_meter := false) -> void:
	_begin_launcher()
	# paid_meter siempre true: el launcher cuesta barra en las dos ramas, sea sweet spot o no.
	run_attack_sequence(&"charged_y_ground", _t().ground_charged_y_sequence, with_meter, true)

## Tap atras + Y: comparte el hitbox vertical con el launcher cargado, pero su secuencia deja vacio
## el slot del Player, asi que solo sube el Enemy. Es AttackSequence aparte para poder tunearlo sin
## arrastrar al cargado. El paso corre por el mismo runner que ground_charged_y_sequence: el lock de
## input lo da is_gesture_locked() mientras dure el auto_chain, sin candado propio. *(2026-08-04)*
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
	return _player.meter.spend_bars(_t().tap_back_y_ground_meter_cost)

## En aire, tap atras + Y es un plunge: el hachazo conserva alcance y, al cerrarse, ambos cuerpos
## bajan. Los dos recorridos son WINDOW_END en el perfil del paso, asi que los arranca el cierre de
## la ventana de dano y no esta rutina. En whiff el Player cae igual (move de compromiso): su
## recorrido no depende de haber conectado.
##
## El recorte del hachazo y el estiramiento en V de los hitboxes tambien son dato: el clip del paso y
## su `choreography`. Aca queda encarar al objetivo y los locks.
func _run_air_back_y_plunge() -> void:
	_face_locked_target()
	_player.locomotion.lock_facing(tuning.swing_time)
	_player.locomotion.lock_movement(tuning.swing_time)
	_player.bump_velocity = Vector3.ZERO
	_plunge_routine_id = _routine_id
	run_attack_sequence(&"tap_back_y",
			_loadout_sequence(&"tap_back_y_air", _t().tap_back_y_air_sequence),
			_try_spend_tap_back_y_meter())

## Tap adelante + Y: la misma vuelta final de la rama espera. En suelo solo avanza el Player; en aire
## ademas empuja al Enemy. Las dos cosas viven en el `movement` del paso de cada tramo, que es por lo
## que el gesto esta partido en dos secuencias: con una sola, el empujon del aire salia tambien en
## piso. El Mover se orienta en FORWARD contra el facing que estos locks acaban de fijar.
func _run_forward_y_push() -> void:
	_face_locked_target()
	_player.locomotion.lock_facing(tuning.swing_time)
	_player.locomotion.lock_movement(tuning.swing_time)
	_player.bump_velocity = Vector3.ZERO
	var airborne := _player.is_airborne()
	# El array terrestre tambien declara pasos exclusivos de RT. Si se forzara false en suelo,
	# esos pasos nunca podrian salir aunque el jugador tuviera y gastara meter.
	var with_meter := _try_spend_forward_y_meter()
	var sequence: AttackSequence = \
			_loadout_sequence(&"tap_forward_y_air", _t().tap_forward_y_air_sequence) if airborne \
			else _loadout_sequence(&"tap_forward_y_ground", _t().tap_forward_y_ground_sequence)
	if with_meter:
		_play_tap_x_meter_flash(sequence)
	run_attack_sequence(&"tap_forward_y", sequence, with_meter)

## RT es el boton de gasto de meter para este gesto tanto en suelo como en aire. Cada
## AttackSequence decide cuales pasos adicionales salen con `repeat_with_meter`.
func _try_spend_forward_y_meter() -> bool:
	if not Input.is_action_pressed("meter_button"):
		return false
	return _player.meter.spend_bars(_t().tap_forward_y_meter_cost)

## Tap adelante + X: vueltas puras, sin Mover ni proyectil. En aire sostiene a ambos cuerpos
## con el Floater propio. RT solo usa la cantidad mejorada.
func _run_forward_x_static_spin(with_meter := false) -> void:
	var id := _routine_id
	var airborne := _player.is_airborne()
	_face_locked_target()
	_player.locomotion.lock_facing(tuning.swing_time)
	_player.locomotion.lock_movement(tuning.swing_time)
	_player.bump_velocity = Vector3.ZERO
	_player.mover.cancel_mover(Mover.CancelReason.ATTACK_RULE)
	if with_meter:
		_apply_tap_x_meter_damage(_forward_x_meter_damage_bonus(airborne))
	# El gesto entero es datos: clip, vueltas (`repeat`) y el perfil de movimiento viven en la
	# secuencia del tramo. Acá queda lo que no es dato — encarar al objetivo, los locks y el meter.
	#
	# Cada vuelta abre su propia ventana de daño y cuenta su register_hit. Antes era UN clip estirado
	# a `swing_time * spins` con UNA ventana: se veían las vueltas pero el enemigo cobraba una vez.
	var sequence: AttackSequence = \
			_loadout_sequence(&"tap_forward_x_air", _t().tap_forward_x_air_sequence) if airborne \
			else _loadout_sequence(&"tap_forward_x_ground", _t().tap_forward_x_ground_sequence)
	if with_meter:
		_play_tap_x_meter_flash(sequence)
	await run_attack_sequence(&"tap_forward_x", sequence, with_meter)
	if is_routine_current(id):
		_finish_directional_x(id)

## Tap atras + X: en suelo conserva el clip del launcher y retrocede siempre, mas lejos y mas rapido
## con RT. En aire son vueltas en el sitio y el retroceso es `rt_only`: solo aparece pagando barra,
## y ahi ademas cuelga al cerrarlo y dispara.
##
## Todo eso es dato desde el 2026-07-30 (clip, retroceso, vueltas, proyectil): vive en la secuencia
## del tramo. Aca queda lo que no es dato — encarar al objetivo, los locks y el meter.
func _run_back_x_retreat(with_meter := false) -> void:
	var id := _routine_id
	var airborne := _player.is_airborne()
	_face_locked_target()
	_player.locomotion.lock_facing(tuning.swing_time)
	_player.locomotion.lock_movement(tuning.swing_time)
	_player.bump_velocity = Vector3.ZERO
	if with_meter:
		_apply_tap_x_meter_damage(_back_x_meter_damage_bonus(airborne))
	var sequence: AttackSequence = \
			_loadout_sequence(&"tap_back_x_air", _t().tap_back_x_air_sequence) if airborne \
			else _loadout_sequence(&"tap_back_x_ground", _t().tap_back_x_ground_sequence)
	if with_meter:
		_play_tap_x_meter_flash(sequence)
	if airborne and _is_dash_plunge(sequence):
		await _run_dash_plunge(sequence, with_meter)
	else:
		await run_attack_sequence(&"tap_back_x", sequence, with_meter)
	if is_routine_current(id):
		_finish_directional_x(id)

## Tap atras + X aereo del tipo "Dash": plunge junto con el enemigo y, con RT, ya en el piso, el
## launcher que lo vuelve a subir. El runner no espera aterrizajes entre pasos, asi que el gesto
## corre en dos tramos: el primer paso, y el resto cuando el Player toca el suelo. El segundo tramo
## sigue en la misma rutina, asi que cualquier otro ataque lo cancela igual.
func _is_dash_plunge(sequence: AttackSequence) -> bool:
	return sequence != null and not sequence.steps.is_empty() \
			and sequence.steps[0].choreography == &"dash_plunge"

func _run_dash_plunge(sequence: AttackSequence, with_meter: bool) -> void:
	var plunge: AttackSequence = sequence.duplicate()
	plunge.steps = sequence.steps.slice(0, 1)
	await run_attack_sequence(&"tap_back_x", plunge, with_meter)
	if not with_meter or sequence.steps.size() < 2:
		return
	var id := current_routine_id()
	while not _player.is_on_floor():
		await get_tree().physics_frame
		if not is_routine_current(id):
			return
	var rest: AttackSequence = sequence.duplicate()
	rest.steps = sequence.steps.slice(1)
	_face_locked_target()
	await run_attack_sequence(&"tap_back_x", rest, with_meter, false, 0, false)

func _forward_x_meter_damage_bonus(airborne: bool) -> float:
	return _t().tap_forward_x_air_meter_damage_bonus if airborne \
			else _t().tap_forward_x_ground_meter_damage_bonus

func _back_x_meter_damage_bonus(airborne: bool) -> float:
	return _t().tap_back_x_air_meter_damage_bonus if airborne \
			else _t().tap_back_x_ground_meter_damage_bonus

## Bono de dano de la variante RT, sobre el 1.0 base que `reset_hit_profile()` deja en el hitbox.
## La hoja es la unica fuente de dano de los taps, tambien en aire. Quien lo limpia es la entrada
## del ataque SIGUIENTE, que llama `reset_hit_profile()`: por eso el bono no se puede filtrar aunque
## la rutina se cancele a mitad. Mismo recorte en 0 que los bonos del perfil (AttackMovement._rt_scale).
func _apply_tap_x_meter_damage(bonus_percent: float) -> void:
	var damage_scale := maxf(0.0, 1.0 + bonus_percent * 0.01)
	if is_equal_approx(damage_scale, 1.0):
		return
	_blade_hitbox.damage *= damage_scale

## Bookkeeping del gesto direccional: si el golpe desplaza al Player, el gesto sigue contando como
## activo (retiene el hold de carga) hasta que ese recorrido cierre. Ahora que el movimiento lo pide
## el runner de la secuencia y no el gesto, el aviso llega por este hook.
##
## Se confia en que WeaponBase solo lo llama cuando el recorrido ARRANCO, y no en
## `player_travel != null`: un perfil `rt_only` sin barra —el caso exacto de atras X aereo— o un
## facing degenerado dejan el recorrido sin salir, y esperarlo colgaria el gesto para siempre.
func on_attack_movement_started(routine_id: int) -> void:
	if _directional_x_routine_id == routine_id:
		_directional_x_mover_pending = true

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

## El recorrido del Player cerro (bien o cancelado): el gesto direccional deja de retenerlo. El
## hang diferido y el disparo del proyectil los cobra WeaponBase desde el perfil activo.
func _on_attack_movement_ended() -> void:
	_complete_directional_x_mover(_routine_id)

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
	wave.launch(_player.global_position + Vector3.UP * _t().ring_wave_height, _player,
			_t().ring_wave_slam_radius if _ring_wave_slam else _t().ring_wave_radius,
			_t().ring_wave_duration, _t().ring_wave_damage, tuning.stun)

func _finish_directional_x(routine_id: int) -> void:
	if _directional_x_routine_id != routine_id or not is_routine_current(routine_id):
		return
	_directional_x_animation_done = true
	if not _directional_x_mover_pending:
		_directional_x_routine_id = -1

func _complete_directional_x_mover(routine_id: int) -> void:
	if _directional_x_routine_id != routine_id or not is_routine_current(routine_id):
		return
	_directional_x_mover_pending = false
	if _directional_x_animation_done:
		_directional_x_routine_id = -1

## La onda de corte del tap X + RT. La Espada solo decide desde donde y hacia donde sale: la forma,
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

## Y cargada en el aire: gasta 1 barra (como la X cargada). Golpes seguidos con las animaciones del
## combo aéreo y un remate que saca al enemigo en diagonal hacia abajo — tres golpes normalmente,
## cinco si se soltó dentro del sweet spot. El precio en barra es el mismo en las dos.
func _aerial_charged_y() -> void:
	if not _player.meter.spend_charged(1, false):
		# ponytail: sin barra no hay move de compromiso — cae al tap aéreo normal.
		_tap_combo()
		return
	_run_aerial_charged_y(sweet_spot)

## Toda la coreografía es el .tres; acá solo queda ELEGIR cuál y sostener la bandera que le dice al
## resto del arma que este gesto está corriendo (la lee is_charged_move_active para no cortarle el
## momentum aéreo). El sweet spot cae a la secuencia normal si no declaró la suya, en vez de no
## sacar nada: un slot vacío apaga el premio, no el golpe.
##
## `_aerial_charged_y_active` se apaga aunque la secuencia la corten a mitad: run_attack_sequence
## retorna al invalidarse la rutina, y el await de acá resume igual.
## La misma eleccion de secuencia (y de `with_meter`) que hacen _hold_x / _hold_y al salir.
func charged_duration(slot: World.Slot) -> float:
	# Se pregunta mientras se carga ese boton: el cargado que viene usa su hoja (y su velocidad).
	_use_blade(slot)
	var variant := _charged_variant(slot)
	if _is_whirlwind(variant):
		return _whirlwind_duration(sweet_spot)
	if variant != null:
		return automatic_sequence_duration(variant, sweet_spot)
	var t := _t()
	var grounded := not _player.is_airborne()
	var sequence: AttackSequence
	var with_meter := sweet_spot
	if slot == World.Slot.X:
		if grounded:
			sequence = t.ground_charged_x_sequence
		elif sweet_spot and t.charged_x_sweet_sequence != null:
			sequence = t.charged_x_sweet_sequence
		else:
			sequence = t.charged_x_sequence
	elif grounded:
		sequence = t.ground_charged_y_sequence
	else:
		with_meter = false
		sequence = t.aerial_charged_y_sequence
		if sweet_spot and t.aerial_charged_y_sweet_sequence != null:
			sequence = t.aerial_charged_y_sweet_sequence
	return automatic_sequence_duration(sequence, with_meter)

func _run_aerial_charged_y(is_sweet_spot: bool) -> void:
	var t := _t()
	var sequence := t.aerial_charged_y_sequence
	if is_sweet_spot and t.aerial_charged_y_sweet_sequence != null:
		sequence = t.aerial_charged_y_sweet_sequence
	_aerial_charged_y_active = true
	# paid_meter: la barra ya se cobro en _aerial_charged_y, que es el unico que llama aca.
	await run_attack_sequence(&"charged_y_air", sequence, false, true)
	_aerial_charged_y_active = false

# ---- Cargados elegidos en el menu de pausa ----

## La variante del cargado de `slot` (suelo o aire segun donde esta el Player) elegida en el menu de
## pausa, o null con "Actual".
func _charged_variant(slot: World.Slot) -> AttackSequence:
	var id := "charged_x_" if slot == World.Slot.X else "charged_y_"
	id += "air" if _player.is_airborne() else "ground"
	return _loadout_sequence(StringName(id), null)

## Una variante reemplaza al cargado entero: nada de corte pasante, stab ni launcher, solo su
## secuencia. El sweet spot entra como `with_meter`, asi que el premio lo declara la secuencia
## (`repeat_with_meter`). Cobra lo mismo que el cargado "Actual" de su boton, y sin barra cae al tap.
func _run_charged_variant(slot: World.Slot, sequence: AttackSequence) -> void:
	var paid := _player.meter.spend_charged(1, true, tuning.meter_cost_scale(sweet_spot)) \
			if slot == World.Slot.X else _player.meter.spend_charged(1, false)
	if not paid:
		_tap_combo()
		return
	_face_locked_target()
	_charged_variant_active = true
	if _is_whirlwind(sequence):
		await _run_whirlwind(sequence.steps[0], sweet_spot)
	else:
		await run_attack_sequence(&"charged_variant", sequence, sweet_spot, true)
	_charged_variant_active = false

# ---- Torbellino: Y cargado "Dash" ----

func _is_whirlwind(sequence: AttackSequence) -> bool:
	return sequence != null and not sequence.steps.is_empty() and sequence.steps[0] != null \
			and sequence.steps[0].choreography == &"whirlwind"

func _whirlwind_duration(sweet: bool) -> float:
	return _t().whirl_duration + (_t().whirl_sweet_extra_duration if sweet else 0.0)

## Mientras gira no sale otro ataque: el torbellino es el gesto entero.
func is_attack_input_locked() -> bool:
	return _whirlwind_active or super.is_attack_input_locked()

## El Player se vuelve un torbellino `whirl_duration` segundos (mas `whirl_sweet_extra_duration` con
## sweet spot). Avanza con un Mover que se re-apunta cada frame:
##   suelo sin SS  recto hacia adelante
##   aire sin SS   persigue al objetivo (hard o soft) en 3D
##   con SS        el stick; en el aire, relativo a la camara con su inclinacion (sube y baja)
## Sin SS, cada enemigo que toca recibe un golpe y sale empujado perpendicular al recorrido. Con SS
## (y un radio `whirl_sweet_radius_scale` mas grande) se queda pegado: recibe un golpe cada
## `whirl_sweet_tick` y al final sale con el mismo push.
func _run_whirlwind(step: AttackStep, sweet: bool) -> void:
	var t := _t()
	var routine := current_routine_id()
	var airborne := _player.is_airborne()
	var duration := _whirlwind_duration(sweet)
	var radius := t.whirl_radius * (t.whirl_sweet_radius_scale if sweet else 1.0)
	apply_step_hit_profile(step)
	var damage := _blade_hitbox.damage
	var stun := step.stun if step.stun != null else tuning.stun
	var target: Node3D = _player.lock_on.attack_target() if airborne and not sweet else null
	var direction := _player.forward()
	var travel := MoverSettings.new()
	travel.direction = MoverSettings.Direction.FORWARD
	travel.aimed_direction = direction
	travel.speed = t.whirl_speed
	travel.distance = t.whirl_speed * duration + 1.0
	travel.stop_on = 0
	_player.mover.start_mover(travel)
	_player.collision_mask &= ~World.LAYER_ENEMY
	_whirlwind_active = true
	var hit: Array[Hurtbox] = []
	var stuck := {}  # Hurtbox -> Vector2(lado: +1 izquierda / -1 derecha, altura relativa al Player)
	var elapsed := 0.0
	var next_card := 0.0
	var next_tick := t.whirl_sweet_tick
	while elapsed < duration:
		await get_tree().physics_frame
		if not is_routine_current(routine) or _player.is_stunned():
			break
		elapsed += get_physics_process_delta_time()
		direction = _whirlwind_direction(direction, airborne, sweet, target)
		_player.mover.steer(direction)
		if not _player.mover.is_moving():
			_player.mover.start_mover(travel)
		if elapsed >= next_card:
			next_card += t.whirl_card_interval
			_spawn_whirlwind_card(step)
		for hurtbox in _whirlwind_overlaps(radius):
			if hurtbox in hit:
				continue
			hit.append(hurtbox)
			if not _dash_extra_hit(hurtbox, damage, stun):
				continue
			if sweet:
				var offset: Vector3 = hurtbox.owner_node.global_position - _player.global_position
				var side := 1.0 if _whirlwind_side(direction).dot(offset) >= 0.0 else -1.0
				stuck[hurtbox] = Vector2(side, offset.y)
			else:
				_whirlwind_push(hurtbox, direction)
		if sweet:
			var tick := elapsed >= next_tick
			if tick:
				next_tick += t.whirl_sweet_tick
			for hurtbox: Hurtbox in stuck.keys():
				if not is_instance_valid(hurtbox) or not hurtbox.can_receive_hit():
					stuck.erase(hurtbox)
					continue
				var body := hurtbox.owner_node as Node3D
				# Pegado al COSTADO del torbellino, del lado por el que lo agarro: gira con el recorrido.
				var pin: Vector2 = stuck[hurtbox]
				body.global_position = _player.global_position \
						+ _whirlwind_side(direction) * pin.x * t.whirl_sweet_side_distance + Vector3.UP * pin.y
				if body is CharacterBody3D:
					(body as CharacterBody3D).velocity = Vector3.ZERO
				if tick and not _dash_extra_hit(hurtbox, damage * t.whirl_sweet_tick_damage_scale, stun):
					stuck.erase(hurtbox)
	for hurtbox: Hurtbox in stuck.keys():
		if is_instance_valid(hurtbox) and hurtbox.can_receive_hit():
			_whirlwind_push(hurtbox, direction)
	_whirlwind_active = false
	if _player.mover.is_moving():
		_player.mover.cancel_mover(Mover.CancelReason.ATTACK_RULE)
	_player.collision_mask |= World.LAYER_ENEMY
	if airborne and t.whirl_air_end_float > 0.0:
		_player.floater.start_float(t.whirl_air_end_float, 0.1)

## Hacia donde avanza el torbellino este frame. Sin input con sweet spot sigue hacia donde iba.
func _whirlwind_direction(current: Vector3, airborne: bool, sweet: bool, target: Node3D) -> Vector3:
	if not sweet:
		if airborne and target != null and is_instance_valid(target):
			var to_target := _player.lock_on.aim_point(target) - _player.global_position
			if to_target.length_squared() > 0.0001:
				_face_flat(to_target)
				return to_target.normalized()
		return current
	var input := _player.locomotion.read_move_input()
	if not _player.locomotion.has_move_input(input):
		return current
	var wanted := _player.locomotion.camera_relative(input)
	if airborne:
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			var forward := -camera.global_basis.z
			var right := camera.global_basis.x
			right.y = 0.0
			wanted = forward.normalized() * input.y + right.normalized() * input.x
	if wanted.length_squared() < 0.0001:
		return current
	_face_flat(wanted)
	return wanted.normalized()

## Dash que frena al impactar (taps del tipo "Dash", choreography `dash_impact`). A la velocidad del
## recorrido el Player cruza al enemigo entre dos ticks de fisica y la hoja no llega a tocarlo. Cada
## tick se mira el tramo que viene: si ahi hay un enemigo, el Player queda pegado delante de el, el
## Mover se corta como Stop On Hit y RECIEN AHI se abre la hoja (la ventana del paso estaba guardada,
## ver `_defer_dash_impact_window`); el golpe la cobra con todos los hooks del paso (push, hang,
## `requires_previous_hit`). Sin contacto la hoja no se abre: el dash se pierde.
func _run_dash_impact() -> void:
	var id := _routine_id
	_dash_impact_step = null
	_dash_impact_contact = false
	await get_tree().physics_frame
	var radius := _player_radius()
	while is_routine_current(id) and _player.mover.is_moving():
		var direction := _player.velocity.normalized() if _player.velocity.length_squared() > 0.01 \
				else _player.forward()
		var reach := _player.velocity.length() / Engine.physics_ticks_per_second * 2.0
		var from := _player.global_position
		var travelled := 0.0
		while travelled < reach:
			var next := minf(reach, travelled + radius * 0.5)
			var hurtboxes := _enemy_hurtboxes_at(from + direction * next, radius)
			if not hurtboxes.is_empty():
				_player.global_position = from + direction * travelled
				_face_flat(hurtboxes[0].global_position - _player.global_position)
				_player.mover.notify_owner_landed_hit()
				_dash_impact_contact = true
				_open_dash_impact_window()
				return
			travelled = next
		await get_tree().physics_frame
	# El dash termino sin contacto (o el ataque se corto): la ventana guardada no se abre.
	if is_routine_current(id):
		_dash_impact_step = null

## Radio de la capsula del Player: el dash se frena con el cuerpo justo tocando al enemigo.
func _player_radius() -> float:
	for child in _player.get_children():
		if child is CollisionShape3D and (child as CollisionShape3D).shape is CapsuleShape3D:
			return ((child as CollisionShape3D).shape as CapsuleShape3D).radius
	return 0.5

## Hurtboxes de enemigos dentro del radio del torbellino.
func _whirlwind_overlaps(radius: float) -> Array[Hurtbox]:
	return _enemy_hurtboxes_at(_player.global_position, radius)

## Hurtboxes de enemigos golpeables dentro de una esfera a la altura del torso (`center` son los pies).
func _enemy_hurtboxes_at(center: Vector3, radius: float) -> Array[Hurtbox]:
	var found: Array[Hurtbox] = []
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, center + Vector3.UP)
	query.collision_mask = World.LAYER_HURTBOX
	query.collide_with_areas = true
	query.collide_with_bodies = false
	for result in _player.get_world_3d().direct_space_state.intersect_shape(query, 32):
		var hurtbox := result.get("collider") as Hurtbox
		if hurtbox != null and hurtbox.owner_node != _player and hurtbox.owner_node is EnemyBase \
				and hurtbox.can_receive_hit():
			found.append(hurtbox)
	return found

## Horizontal perpendicular al recorrido (hacia la izquierda de la marcha).
func _whirlwind_side(travel_direction: Vector3) -> Vector3:
	var flat := Vector3(travel_direction.x, 0.0, travel_direction.z)
	flat = flat.normalized() if flat.length_squared() > 0.0001 else _player.forward()
	return Vector3.UP.cross(flat)

## Push perpendicular al recorrido, hacia el lado en que esta el enemigo.
func _whirlwind_push(hurtbox: Hurtbox, travel_direction: Vector3) -> void:
	var enemy := hurtbox.owner_node as EnemyBase
	if enemy == null:
		return
	var side := _whirlwind_side(travel_direction)
	var to_enemy := enemy.global_position - _player.global_position
	if side.dot(to_enemy) < 0.0:
		side = -side
	enemy.push(side, _t().whirl_push)

## La carta del paso, colgada del Player, con el look de la Y.
func _spawn_whirlwind_card(step: AttackStep) -> void:
	var placement := step.resolved_slash()
	if placement == null:
		return
	var arc := _spawn_slash(placement, _t().whirl_card_interval * 2.0)
	if arc != null:
		_style_slash(arc)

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

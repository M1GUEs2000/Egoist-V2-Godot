class_name PlayerCombat extends Node
## Enruta el input de ataque al arma del slot (ex PlayerCombat.cs). El daño lo aplica
## el arma (las personalidades viven ahí); acá viven el InputBuffer, el estado "armas
## afuera" (gatillará el lock-on, batch 6) y la pose de descanso de las armas.
## En v1 slot X y slot Y podían ser armas distintas; hoy ambos apuntan a la Espada.

## Tipo del ataque en curso: lo lee el parry para saber cuanto poise inflige (WeaponTuning tiene un
## valor por cada uno). NORMAL = tap; CHARGED_X/CHARGED_Y = hold del slot. Aereo y suelo comparten.
enum AttackKind { NORMAL, CHARGED_X, CHARGED_Y }

@export var slot_x: WeaponBase
@export var slot_y: WeaponBase

signal slots_changed(slot_x_weapon: WeaponBase, slot_y_weapon: WeaponBase)

## Telegraph: se emite al ARRANCAR un ataque (en el press), antes de que la hoja barra.
## Es el estimulo que un enemigo percibe para DEFEND/EVADE (ver enemies/ai_spec: la
## condicion IncomingAttack lee combat.incoming_attack_until, que un receptor escribe con
## esto). NO agrega delay al ataque: los swings son procedurales y la hoja tarda en llegar,
## asi que emitir en el press ya da ventana de reaccion sin tocar el feel del player.
## Lo consume EVADE (GroundedEnemy._on_player_attack_telegraphed); DEFEND lo reusara.
signal attack_telegraphed(origin: Vector3, direction: Vector3)

## Barras que consumiría el cargado en curso si se soltara AHORA, y el color con el que brilla la
## hoja mientras carga. Lo pinta el HUD sobre el meter: las barras condenadas laten. Sale en 0 (con
## el color que traía) cuando el press deja de estar cargado.
signal charge_meter_preview_changed(bars: float, glow: Color)

var _body: Player
var _last_attack_time := -999.0
var _charging_weapon: WeaponBase  # arma del último press: recibe el glow de carga
## Boton del ultimo ataque: decide cuanta armadura le quita a un enemigo (Player.armor_hit_points).
var last_attack_slot := World.Slot.X
var _charging_slot := World.Slot.X  # slot de ese press: decide cuánto meter costaría el cargado
var _charge_preview := 0.0  # último valor emitido en charge_meter_preview_changed
var _active_weapon: WeaponBase  # arma visible actualmente
var _attack_kind := AttackKind.NORMAL  # tipo del ultimo ataque iniciado (lo lee el parry)
var _press_id := 0
var _rest_rotations := {}  # WeaponBase → Quaternion
var _air_charge_fall_applied := false
## Fin de la ventana que deja un tap hacia atras relativo al lock-on antes de pulsar Y.
var _lock_back_tap_until := -999.0
## Fin de la ventana que deja un tap hacia adelante relativo al lock-on antes de pulsar Y.
var _lock_forward_tap_until := -999.0
## Ventanas equivalentes para los especiales del slot X.
var _lock_back_x_tap_until := -999.0
var _lock_forward_x_tap_until := -999.0
## El gesto direccional debe salir de neutral para que girar el stick no lo active.
var _lock_direction_tap_armed := false
## Presses descartados por el candado: su release no puede soltar el InputBuffer de un
## press anterior (por ejemplo, X direccional que sigue reteniendo su posible cargado).
var _ignored_attack_x_press := false
var _ignored_attack_y_press := false
## Ultimo press de X: abre la ventana del gesto X + Salto (el salto lo consulta en `try_x_jump`).
var _last_x_press_at := -999.0
## Fin de la ventana de parry defensivo abierta con RT (`meter_button`).
var _defensive_parry_until := -999.0
## Si la ventana de parry defensivo actual todavia no devolvio su costo (evita reembolsar dos veces
## si dos ataques enemigos entran en los mismos 0.2 s).
var _defensive_parry_refund_pending := false
## Mientras se resuelve un parry defensivo, `current_parry_poise()` usa siempre el poise normal del
## arma activa, igual que un parry ofensivo de ataque normal.
var _resolving_defensive_parry := false

@onready var buffer: InputBuffer = $InputBuffer

func setup(body: Player) -> void:
	_body = body
	buffer.buffer_time = body.tuning.input_buffer_time
	buffer.hold_threshold = body.tuning.input_hold_threshold
	for weapon in _weapons():
		weapon.setup(body)
		_rest_rotations[weapon] = weapon.quaternion
	_refresh_weapon_visibility()
	slots_changed.emit(slot_x, slot_y)

func available_weapons() -> Array[WeaponBase]:
	var out: Array[WeaponBase] = []
	if _body != null:
		for child in _body.get_children():
			var weapon := child as WeaponBase
			if weapon != null and weapon not in out:
				out.append(weapon)
	for weapon in _weapons():
		if weapon != null and weapon not in out:
			out.append(weapon)
	return out

func set_slot_weapon(slot: World.Slot, weapon: WeaponBase) -> void:
	if weapon == null:
		return
	if _body != null and weapon not in _rest_rotations:
		weapon.setup(_body)
		_rest_rotations[weapon] = weapon.quaternion
	match slot:
		World.Slot.X:
			slot_x = weapon
		World.Slot.Y:
			slot_y = weapon
	_refresh_weapon_visibility()
	slots_changed.emit(slot_x, slot_y)

func weapon_label(weapon: WeaponBase) -> String:
	if weapon == null:
		return "Vacio"
	return weapon.name.capitalize()

func cancel_input() -> void:
	_press_id += 1
	_ignored_attack_x_press = false
	_ignored_attack_y_press = false
	buffer.release()

## Dodge, rebote y salto cortan las rutinas de ataque vivas y limpian el recovery post-cadena para
## poder volver a pegar de inmediato (jump-cancel de recovery).
func cancel_attack_routines() -> void:
	for weapon in _weapons():
		weapon.cancel_routines()
		weapon.clear_combo_recovery()

## Sosteniendo X o Y desde el press hasta que se suelta o dispara el golpe cargado. Mismo
## progreso que ya alimenta el glow (vuelve a 0 al soltar); lo usan la locomoción (clamp de
## velocidad) y el animation controller (blend de pose al caminar cargando).
func is_charging() -> bool:
	return buffer.charge_progress() > 0.0

## Barras que consumiría el cargado en curso si se soltara AHORA. Cero mientras el press todavía no
## escaló a carga: por debajo del umbral soltar da un tap, y un tap es gratis. El monto lo decide el
## arma (charged_meter_cost), que es la única que sabe si su cargado escala por nivel o sale gratis.
func charge_meter_preview() -> float:
	if _charging_weapon == null or buffer.charge_progress() < 1.0:
		return 0.0
	return _charging_weapon.charged_meter_cost(_charging_slot, buffer.held_duration())

## El jugador tiene las armas afuera si atacó hace poco.
## El arma visible: la que dio el ultimo golpe (atacar la activa). La lee PlayerFinisher.
## Un golpe propio parrea a `attacker` ya mismo: una hoja que admite parry esta prendida, toca su
## Hurtbox o su hoja sin haberle pegado todavia en este swing, y el atacante esta en su ventana. Ver
## Hitbox._on_area_entered (el golpe del atacante no cuenta) y Player.wins_parry_clash.
func wins_parry_clash(attacker: Node) -> bool:
	var enemy := attacker as EnemyBase
	if enemy == null or enemy.hurtbox == null or not enemy.has_method("has_open_parry_window") 			or not enemy.call("has_open_parry_window"):
		return false
	for weapon in available_weapons():
		for hitbox: Hitbox in weapon.call("_active_hitboxes"):
			if hitbox == null or not hitbox.monitoring or not hitbox.can_be_parried 					or hitbox.has_hit(enemy.hurtbox):
				continue
			for area in hitbox.get_overlapping_areas():
				if area == enemy.hurtbox or (area is Hitbox and (area as Hitbox).source == enemy):
					return true
	return false

func active_weapon() -> WeaponBase:
	return _active_weapon

func weapons_out() -> bool:
	return World.real_now() - _last_attack_time < _body.tuning.weapons_out_duration

func _input(event: InputEvent) -> void:
	if _body != null and _body.is_stunned():
		return
	if event.is_action_pressed("attack_x"):
		_last_x_press_at = World.real_now()
		if _locked_attack_weapon() != null:
			_ignored_attack_x_press = true
			_on_press(slot_x, World.Slot.X)
			return
		_track_lock_direction_tap()
		if _is_grabbing() or (not _try_lock_forward_x_static_spin()
				and not _try_lock_back_x_retreat()):
			_on_press(slot_x, World.Slot.X)
	elif event.is_action_released("attack_x"):
		if _ignored_attack_x_press:
			_ignored_attack_x_press = false
			return
		buffer.release()
	elif event.is_action_pressed("attack_y"):
		if _locked_attack_weapon() != null:
			_ignored_attack_y_press = true
			_on_press(slot_y, World.Slot.Y)
			return
		_track_lock_direction_tap()
		if _is_grabbing() or (not _try_lock_forward_y_push()
				and not _try_lock_back_y_launcher()):
			_on_press(slot_y, World.Slot.Y)
	elif event.is_action_released("attack_y"):
		if _ignored_attack_y_press:
			_ignored_attack_y_press = false
			return
		buffer.release()

## X + Salto: lo llama el Player al presionar salto. Si X llego hace menos de `x_jump_window`, el
## salto se consume y el arma reemplaza al tap X que ya salio. Solo X primero: salto primero ya
## despego y es un salto normal.
func try_x_jump() -> bool:
	if _body == null or _body.is_stunned() or slot_x == null:
		return false
	var window := slot_x.x_jump_window()
	if window <= 0.0 or World.real_now() - _last_x_press_at > window:
		return false
	if not slot_x.try_x_jump():
		return false
	_last_x_press_at = -999.0
	# El press de X queda descartado: soltarlo no puede disparar el cargado sobre el launcher.
	buffer.cancel()
	_press_id += 1
	if _charging_weapon != null:
		_charging_weapon.set_sweet_spot_charge(0.0, false)
	_charging_weapon = null
	_attack_kind = AttackKind.CHARGED_Y
	_set_active_weapon(slot_x)
	attack_telegraphed.emit(_body.global_position, _body.forward())
	_last_attack_time = World.real_now()
	return true

## Solo registra la primera direccion despues de neutral. Asi girar el stick de forma continua
## no abre un especial adelante/atras y el gesto sigue siendo relativo al target lockeado.
func _track_lock_direction_tap() -> void:
	if _body == null or _body.is_stunned() or not _body.lock_on.is_locked \
			or (slot_x == null and slot_y == null):
		_lock_direction_tap_armed = false
		_lock_back_tap_until = -999.0
		_lock_forward_tap_until = -999.0
		_lock_back_x_tap_until = -999.0
		_lock_forward_x_tap_until = -999.0
		return
	var input := _body.locomotion.read_move_input()
	if not _body.locomotion.has_move_input(input):
		_lock_direction_tap_armed = true
		return
	if not _lock_direction_tap_armed:
		return
	_lock_direction_tap_armed = false
	if _body.locomotion.input_is_away_from_locked_target(input):
		if slot_y != null and slot_y.lock_back_y_launcher_window() > 0.0:
			_lock_back_tap_until = World.real_now() + slot_y.lock_back_y_launcher_window()
		if slot_x != null and slot_x.lock_back_x_retreat_window() > 0.0:
			_lock_back_x_tap_until = World.real_now() + slot_x.lock_back_x_retreat_window()
	if _body.locomotion.input_is_toward_locked_target(input):
		if slot_y != null and slot_y.lock_forward_y_push_window() > 0.0:
			_lock_forward_tap_until = World.real_now() + slot_y.lock_forward_y_push_window()
		if slot_x != null and slot_x.lock_forward_x_static_spin_window() > 0.0:
			_lock_forward_x_tap_until = World.real_now() + slot_x.lock_forward_x_static_spin_window()

## Y consume el tap adelante una vez para el push propio del arma equipada.
func _try_lock_forward_y_push() -> bool:
	if _body == null or World.real_now() > _lock_forward_tap_until or slot_y == null:
		return false
	if slot_y.lock_forward_y_push_window() <= 0.0:
		return false
	_lock_forward_tap_until = -999.0
	return _start_lock_special(slot_y, World.Slot.Y,
			Callable(slot_y, &"try_lock_forward_y_push"))

## Y consume el gesto una vez y lo convierte en el launcher propio del arma equipada. Entra como
## ataque normal y no espera a que se suelte Y; mantenerlo alimenta la carga (ver _start_lock_special).
func _try_lock_back_y_launcher() -> bool:
	if _body == null or World.real_now() > _lock_back_tap_until or slot_y == null:
		return false
	if slot_y.lock_back_y_launcher_window() <= 0.0:
		return false
	_lock_back_tap_until = -999.0
	return _start_lock_special(slot_y, World.Slot.Y,
			Callable(slot_y, &"try_lock_back_y_launcher"))

## X consume el tap adelante una vez para la vuelta estatica propia del arma equipada.
func _try_lock_forward_x_static_spin() -> bool:
	if _body == null or World.real_now() > _lock_forward_x_tap_until or slot_x == null:
		return false
	if slot_x.lock_forward_x_static_spin_window() <= 0.0:
		return false
	_lock_forward_x_tap_until = -999.0
	return _start_lock_special(slot_x, World.Slot.X,
			Callable(slot_x, &"try_lock_forward_x_static_spin"))

## X consume el tap atras una vez para el retroceso propio del arma equipada.
func _try_lock_back_x_retreat() -> bool:
	if _body == null or World.real_now() > _lock_back_x_tap_until or slot_x == null:
		return false
	if slot_x.lock_back_x_retreat_window() <= 0.0:
		return false
	_lock_back_x_tap_until = -999.0
	return _start_lock_special(slot_x, World.Slot.X,
			Callable(slot_x, &"try_lock_back_x_retreat"))

## El tap direccional sale al press, pero ese mismo press tambien alimenta la carga. Si se suelta
## cargado durante la rutina, el callback espera a que terminen sus vueltas/Mover antes de ejecutarse.
func _start_lock_special(weapon: WeaponBase, slot: World.Slot, start_special: Callable) -> bool:
	last_attack_slot = slot
	buffer.release()
	if _charging_weapon != null:
		_charging_weapon.set_sweet_spot_charge(0.0, false)
	_press_id += 1
	var press_id := _press_id
	_charging_weapon = weapon
	_charging_slot = slot
	# Misma baseline que en `_on_press`: un tap direccional tampoco hereda el sweet spot del gesto
	# anterior.
	_attack_kind = AttackKind.NORMAL
	weapon.clear_sweet_spot()
	_air_charge_fall_applied = false
	if weapon.should_reset_pose_on_press():
		weapon.quaternion = _rest_rotations[weapon]
	_set_active_weapon(weapon)
	attack_telegraphed.emit(_body.global_position, _body.forward())
	_body.fire_action_world_switch()
	_last_attack_time = World.real_now()
	var started: bool = start_special.call()
	if not started:
		_charging_weapon = null
		return false
	# X e Y: mantener el boton despues del tap alimenta la carga normal.
	var special_routine := weapon.current_routine_id()
	buffer.press_then_charge(Callable(),
			_fire_hold_after_directional_special.bind(weapon, slot, press_id, special_routine))
	return true

## El cargado espera a que termine el especial: los X lo avisan con directional_special_is_active
## (cubre sus efectos diferidos); los Y, con su cadena viva en la misma rutina que arrancaron.
func _fire_hold_after_directional_special(weapon: WeaponBase, slot: World.Slot,
		press_id: int, special_routine: int) -> void:
	while press_id == _press_id and is_instance_valid(weapon) \
			and (weapon.directional_special_is_active()
				or (weapon.is_routine_current(special_routine) and weapon.is_chain_playing())):
		await get_tree().process_frame
	if press_id != _press_id or weapon == null:
		return
	_fire_hold(weapon, slot)

## Golpea en el press (tap) y carga mientras se mantiene; al soltar sale el cargado.
func _on_press(weapon: WeaponBase, slot: World.Slot) -> void:
	if weapon == null:
		return
	last_attack_slot = slot
	var locked_weapon := _locked_attack_weapon()
	if locked_weapon != null:
		# El mismo arma puede recibir un tap para encolar su combo. Cualquier otro
		# ataque se descarta y, crucialmente, no arma un hold que luego cancelaría
		# el especial activo al soltar.
		if locked_weapon == weapon:
			weapon.tap(slot)
		return
	_press_id += 1
	attack_telegraphed.emit(_body.global_position, _body.forward())
	_body.fire_action_world_switch()
	_last_attack_time = World.real_now()
	_charging_weapon = weapon
	_charging_slot = slot
	# Baseline: el press arranca como tap (NORMAL). Si escala a hold, _fire_hold lo pasa a cargado
	# antes de que salga el swing cargado — asi el parry lee el tipo correcto. El sweet spot es la
	# otra mitad de esa misma baseline: sin apagarlo aca se queda pegado del gesto anterior y todo
	# lo que venga despues sale potenciado (ver WeaponBase.clear_sweet_spot).
	_attack_kind = AttackKind.NORMAL
	weapon.clear_sweet_spot()
	_air_charge_fall_applied = false
	if weapon.should_reset_pose_on_press():
		weapon.quaternion = _rest_rotations[weapon]
	_set_active_weapon(weapon)
	# Agarrado (colgado, shimmy, cuerda, tubo) solo sale el tap: pegarle al bloque del que colgas.
	# Sin hold no hay carga ni preview de meter.
	var hold_action := Callable() if _is_grabbing() else _fire_hold.bind(weapon, slot)
	buffer.press_then_charge(weapon.tap.bind(slot), hold_action)

## Agarrado del Brazo (filo, cuerda, punto, tubo): ni cargados ni taps direccionales.
func _is_grabbing() -> bool:
	return _body != null and _body.arm_grab != null and _body.arm_grab.is_grabbing()

func _locked_attack_weapon() -> WeaponBase:
	for weapon in _weapons():
		if weapon.is_attack_input_locked():
			return weapon
	return null

## El nivel de carga se resuelve recién al disparar el hold (no al bindear en el
## press), así el arma puede leer cuánto se sostuvo de verdad (ver Mazo.charge_level).
func _fire_hold(weapon: WeaponBase, slot: World.Slot) -> void:
	# Cargando en el suelo y agarrandote antes de soltar: el cargado se pierde.
	if _is_grabbing():
		return
	if not _air_charge_fall_applied:
		_air_charge_fall_applied = true
		_body.apply_air_charge_float()
	_attack_kind = AttackKind.CHARGED_X if slot == World.Slot.X else AttackKind.CHARGED_Y
	# El sweet spot se resuelve con la MISMA lectura que el nivel: held_duration ya dejo de
	# contar al disparar el hold, asi que un cargado bufferizado no se gana la ventana por
	# los milisegundos que tardo en ejecutarse.
	var held := buffer.held_duration()
	var level := weapon.charge_level(held)
	# Sweet spot acertado: el mundo entero (Player incluido) queda congelado mientras revienta el
	# reloj. Al `sweet_spot_release_at` de la pausa el Player se suelta y sale el cargado, con el
	# resto del mundo todavia quieto. Fallado no pausa nada y sale ya.
	var pause := weapon.arm_sweet_spot(held, slot)
	if pause > 0.0:
		var press_id := _press_id
		var wait := pause * weapon.tuning.sweet_spot_release_at
		await get_tree().create_timer(wait, true, false, true).timeout
		if press_id != _press_id or not is_instance_valid(weapon):
			return
		GameManager.exempt_from_world_freeze(_body)
	weapon.hold(slot, level)

## Poise que inflige un parry hecho AHORA: sale del arma activa (su .tres) segun el tipo del
## ultimo ataque iniciado. Lo consulta EnemyBase.resolve_parry via Player.current_parry_poise().
func current_parry_poise() -> float:
	var weapon := _active_weapon
	if weapon == null or weapon.tuning == null:
		return 0.0
	if _resolving_defensive_parry:
		return weapon.tuning.parry_poise_normal
	match _attack_kind:
		AttackKind.CHARGED_X:
			return weapon.tuning.parry_poise_charged_x
		AttackKind.CHARGED_Y:
			return weapon.tuning.parry_poise_charged_y
		_:
			return weapon.tuning.parry_poise_normal

## La ventana de parry defensivo (RT) esta abierta.
func is_defensive_parry_open() -> bool:
	return World.real_now() < _defensive_parry_until

## Abre la ventana de parry defensivo de `parry_window_duration` (0.2 s): gasta `meter_parry_cost`
## (0.3) y prende los afterimages con offset lateral y colores de cargado.
func try_start_defensive_parry() -> bool:
	if _body == null or _body.is_stunned() or is_defensive_parry_open():
		return false
	if _body.meter == null or not _body.meter.spend_bars(_body.tuning.meter_parry_cost):
		return false
	_defensive_parry_until = World.real_now() + _body.tuning.parry_window_duration
	_defensive_parry_refund_pending = true
	if _body.afterimages != null:
		_body.afterimages.activate(MeshAfterimages.Source.PARRY)
	return true

## Resuelve un golpe enemigo recibido durante la ventana de parry defensivo: el jugador no recibe
## daño ni stun, el enemigo pierde el mismo poise que con un parry de ataque normal, y si la ventana
## aun no habia devuelto su costo se reembolsa el 0.3 gastado y se suma 0.1 de meter.
func try_defensive_parry(attacker: Node, hit_direction := Vector3.ZERO) -> bool:
	if not is_defensive_parry_open():
		return false
	if _defensive_parry_refund_pending:
		_defensive_parry_refund_pending = false
		if _body != null and _body.meter != null:
			_body.meter.refund_bars(_body.tuning.meter_parry_cost)
			_body.meter.gain_bars(_body.tuning.meter_parry_gain)
	var enemy := attacker as EnemyBase
	_resolving_defensive_parry = true
	if enemy != null:
		enemy.on_defensive_parried(_body, -hit_direction)
	elif attacker != null and attacker.has_method("resolve_parry"):
		attacker.call("resolve_parry", _body, -hit_direction)
	_resolving_defensive_parry = false
	var weapon := _active_weapon if _active_weapon != null else slot_x
	if weapon != null:
		var target_hurtbox: Hurtbox = enemy.hurtbox if enemy != null else null
		weapon.on_defensive_parry(target_hurtbox)
	return true

## Armas guardadas: rotan a la pose inactiva (hoja hacia abajo) al pasar el rato.
func _process(delta: float) -> void:
	delta = World.unscaled_delta(delta)  # corre al ritmo del Player: la camara lenta no lo frena
	if _body == null:
		return
	if not _body.is_stunned() and Input.is_action_just_pressed("meter_button"):
		try_start_defensive_parry()
	_track_lock_direction_tap()
	# Te agarraste con una carga en curso: se descarta (sin reloj, sin flotar, sin cargado al soltar).
	if _charging_weapon != null and _is_grabbing() and buffer.charge_progress() > 0.0:
		buffer.cancel()
		_charging_weapon.set_sweet_spot_charge(0.0, false)
		_charging_weapon = null
	# Reloj del sweet spot: usa el tiempo crudo del press, igual que la regla de gameplay.
	if _charging_weapon != null:
		var charge_progress := buffer.charge_progress()
		_charging_weapon.set_sweet_spot_charge(buffer.held_duration(), charge_progress > 0.0)
		if not _air_charge_fall_applied and charge_progress >= 1.0 \
				and not _charging_weapon.directional_special_is_active():
			_air_charge_fall_applied = true
			_body.apply_air_charge_float()
	_update_charge_preview()
	if weapons_out():
		return
	for weapon in _weapons():
		var rest: Quaternion = _rest_rotations[weapon]
		var target := rest * Quaternion(Vector3.RIGHT, deg_to_rad(_body.tuning.inactive_weapon_angle))
		var angle := weapon.quaternion.angle_to(target)
		if angle < 0.001:
			continue
		var max_step := deg_to_rad(_body.tuning.weapon_pose_rotate_speed) * delta
		weapon.quaternion = weapon.quaternion.slerp(target, minf(1.0, max_step / angle))

## Avisa al HUD solo cuando el monto cambia. El Mazo lo mueve a saltos mientras cargás (una barra
## por vuelta) y el sweet spot de la Espada lo abarata a mitad de carga, así que esto no es constante
## durante un mismo press.
func _update_charge_preview() -> void:
	var preview := charge_meter_preview()
	if is_equal_approx(preview, _charge_preview):
		return
	_charge_preview = preview
	var glow: Color = _charging_weapon.tuning.sweet_spot_indicator_color \
			if _charging_weapon != null else Color.WHITE
	charge_meter_preview_changed.emit(preview, glow)

## Slots únicos (X e Y pueden apuntar a la misma arma: setup y pose una sola vez).
func _weapons() -> Array[WeaponBase]:
	var out: Array[WeaponBase] = []
	for weapon in [slot_x, slot_y]:
		if weapon != null and weapon not in out:
			out.append(weapon)
	return out

func _set_active_weapon(weapon: WeaponBase) -> void:
	if _active_weapon == weapon:
		return
	if _active_weapon != null:
		_active_weapon.visible = false
	_active_weapon = weapon
	if weapon != null:
		weapon.visible = true

## Solo se ve el arma activa (la del último ataque). Al arrancar —o si la activa dejó
## de estar equipada por un cambio de slot— cae a la del slot X: si no, el jugador
## quedaría con las manos vacías hasta el primer ataque.
func _refresh_weapon_visibility() -> void:
	if _active_weapon not in _weapons():
		_active_weapon = slot_x
	for weapon in available_weapons():
		weapon.visible = weapon == _active_weapon

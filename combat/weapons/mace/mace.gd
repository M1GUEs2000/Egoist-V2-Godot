class_name Mace extends WeaponBase
## Mazo (boveda: Armas/Mazo): tap = combo de 3 + rama espera (2 smashes extra);
## X cargado = 3 niveles con sweet spot congelante; Y cargado terrestre = paso corto +
## launcher que eleva al enemigo golpeado (Mover UP + Floater), sin mover al jugador.
##
## TODOS sus golpes son AttackSequence (2026-08-06): los pasos, sus clips, su dano, su stun y lo que
## le hacen a la posicion de los cuerpos viven en data/weapons/mace/attacks/. Aca queda solo lo que
## NO es dato — si el gesto cuesta barra, si exige estar en el aire, que nivel de carga salio, y las
## dos primitivas que no son un Mover: el `force_dash` del paso corto y la caida recta del ground
## pound. Ver boveda Armas > Los combos tambien son datos.
##
## El Y cargado aereo (caida diagonal + AOE + rebote de los dos cuerpos) VOLVIO como datos: su arco
## balistico sale del `pusher` del Mover del Player, que es la primitiva que faltaba cuando el move
## se borro en 2026-07-21. Sigue sin aprobarse jugando; `air_y_sequence` en null lo apaga y
## sostener Y en el aire vuelve a caer al combo aereo. El ground pound del X cargado aereo SI
## escribe vertical_velocity directo: es una caida recta (no un arco) y el plan de autoridad
## vertical lo deja como excepcion viva.

# Cargado en curso sobre el hitbox de la hoja (vueltas X terrestres / X aereo). Solo exime del corte
# de momentum del air-hit-stall; NO bloquea input — eso lo da el `auto_chain` de la propia secuencia
# via is_attack_input_locked(), que es lo que reemplazo al viejo candado `_uninterruptible`.
var _charged_move_active := false

@onready var _launcher_hitbox: Hitbox = $LauncherHitbox
@onready var _launcher_shape: CollisionShape3D = $LauncherHitbox/CollisionShape3D

func setup(player: Player) -> void:
	super.setup(player)
	var t := _t()
	(_launcher_shape.shape as BoxShape3D).size = t.ground_y_launcher_size
	setup_vertical_hitbox(_launcher_hitbox, t.ground_y_launcher_deals_damage, tuning.stun, true)
	# El launcher Y terrestre (cargado Y) SI se parria: usa parry_poise_charged_y.
	_launcher_hitbox.can_be_parried = true

func tap(_slot: World.Slot) -> void:
	_tap_combo()

func hold(slot: World.Slot, requested_level: int) -> void:
	if slot == World.Slot.X:
		_hold_x(requested_level)
	else:
		_hold_y()

## Los cargados que comparten el hitbox de la hoja con los taps: el corte de momentum aereo los
## saltea (dueñan su propio desplazamiento).
func is_charged_move_active() -> bool:
	return _charged_move_active

func cancel_routines() -> void:
	super.cancel_routines()
	_charged_move_active = false

## Preview del HUD. En el aire el X cargado cuesta 1 barra fija; en suelo cobra una barra por vuelta
## y se recorta a lo que alcanza, igual que _hold_x. El Y cargado cuesta 1 barra en los dos tramos,
## salvo que el aereo no tenga secuencia declarada: ahi el gesto no existe, cae al combo aereo y no
## cobra nada. Si esto miente, el HUD marca barras que no se van a gastar.
func charged_meter_cost(slot: World.Slot, held_time: float) -> float:
	if _player == null:
		return 0.0
	var full := _player.tuning.meter_charged_cost
	if slot != World.Slot.X:
		if _player.is_airborne() and _t().air_y_sequence == null:
			return 0.0
		return full
	if _player.is_airborne():
		return full
	return full * float(mini(charge_level(held_time), _player.meter.affordable_bars()))

func charge_level(held_time: float) -> int:
	var t := _t()
	var hold_threshold := _player.tuning.input_hold_threshold if _player != null else 0.0
	var extra := held_time - hold_threshold
	var computed_level := 1 + int(floor(maxf(0.0, extra) / t.charge_level_step))
	return clampi(computed_level, 1, t.max_charge_level)

## Lo unico que un paso NO puede declarar como dato: mecanicas propias del Mazo. El dibujo del golpe
## no pasa por aca — lo pone el AttackClip del paso.
func on_sequence_step(step: AttackStep, _chain_step: int, _finisher: bool,
		_duration: float) -> void:
	match step.choreography:
		&"mace_ground":
			# Un combo empezado en el borde no te tira: el Mazo es lento y sus tres golpes duran.
			_player.hold_airborne_for_attack()
		&"mace_air":
			pass  # El hang de conectar en el aire ya lo da WeaponBase._register_air_hit_float.
		&"mace_air_freeze":
			# Extra sobre el hang generico del hit: la vuelta congelante pide airborne de mas para
			# no caerse a mitad. request_float renueva el vencimiento (max con el actual).
			_player.request_float(_t().air_freeze_extra_hang_time, 0.0)

## El launcher del Y terrestre corre por el mismo runner que el resto: su paso declara
## `uses_vertical_hitbox` y el runner pide aca cual es.
func sequence_step_vertical_hitbox(step: AttackStep) -> Hitbox:
	return _launcher_hitbox if step.uses_vertical_hitbox else null

# ---- Tap: combo terrestre / aereo, compartido por X/Y ----

func _tap_combo() -> void:
	var airborne := _player.is_airborne()
	var kind: StringName = &"air" if airborne else &"ground"
	if try_queue_combo(kind):
		return
	if is_attack_input_locked():
		return
	reset_hit_profile()
	# El tope solo existe pegado a la pared (0 en todo lo demás): ver wall_slide_chain_cap.
	run_attack_sequence(kind, _t().air_combo if airborne else _t().ground_combo, false, false,
			wall_slide_chain_cap())

# ---- Personalidad X: cargado (vueltas, 3 niveles) ----

func _hold_x(requested_level: int) -> void:
	cancel_routines()
	reset_hit_profile()
	if _player.is_airborne():
		# El aereo no tiene niveles: cuesta 1 barra fija y su premio es el sweet spot, igual que el
		# terrestre. Por eso ignora `requested_level`.
		if _player.meter.spend_charged(1, false):
			_run_air_charged_x()
		else:
			# ponytail: sin barra no hay cargado — cae al combo aereo normal.
			_tap_combo()
		return
	# Una barra por vuelta: cargar a nivel 3 con 2 barras corre el nivel 2, y sin barra cae al tap.
	var actual_level := mini(requested_level, _player.meter.affordable_bars())
	if actual_level <= 0 or not _player.meter.spend_charged(actual_level, false):
		_tap_combo()
		return
	_run_charged_spins(actual_level)

## Cada nivel de carga es su propia AttackSequence (indice = nivel - 1): ahi vive cuantas vueltas
## salen, cuales congelan y cual remata con el push.
##
## El sweet spot viaja como `with_meter`, y es el TIMING de la ventana (`WeaponBase.sweet_spot`), no
## "haber llegado al nivel maximo" como era antes. Ese cambio es lo que hace posible el "2 / 4 / 6"
## de la boveda: acertar la ventana duplica las vueltas del nivel que hayas cargado, y cada
## secuencia lo declara con `repeat_with_meter` sin una linea de codigo por nivel.
func _run_charged_spins(spin_count: int) -> void:
	var t := _t()
	if t.charged_x_level_sequences.is_empty():
		return
	var index := clampi(spin_count - 1, 0, t.charged_x_level_sequences.size() - 1)
	_player.hold_airborne_for_attack()
	_charged_move_active = true
	# paid_meter: las barras ya se cobraron en _hold_x, que es el unico que llama aca.
	await run_attack_sequence(&"charged_x", t.charged_x_level_sequences[index], sweet_spot, true)
	_charged_move_active = false

## Ground pound: la caida recta se escribe a mano (no es un arco balistico ni un Mover, ver el
## encabezado del archivo); todo lo demas —el golpe, su AOE y la vuelta congelante del sweet spot—
## es la secuencia. Esa vuelta es un paso `repeat = 0` / `repeat_with_meter = 1`, o sea que solo
## existe acertando el sweet spot.
func _run_air_charged_x() -> void:
	_charged_move_active = true
	_player.vertical_velocity = -absf(_t().air_smash_fall_speed)
	# paid_meter: la barra ya se cobro en _hold_x.
	await run_attack_sequence(&"charged_x_air", _t().air_charged_x_sequence, sweet_spot, true)
	_charged_move_active = false

# ---- Personalidad Y: launcher terrestre ----

func _hold_y() -> void:
	cancel_routines()
	reset_hit_profile()
	if _player.is_airborne():
		_hold_air_y()
		return
	# El launcher terrestre cuesta 1 barra como cualquier cargado. Sin kill window: la barra de
	# regalo al matar dentro del cargado es la especialidad de la Espada, no del Mazo.
	if not _player.meter.spend_charged(1, false):
		_tap_combo()
		return
	var t := _t()
	# El paso corto lleva el launcher ARMADO: la ventana vertical del paso abre durante el dash (su
	# `hitbox_open` cae dentro), asi que lanza al primer enemigo que toca DURANTE el paso en vez de
	# esperar a que termine. El cuerpo atraviesa enemigos (pass_through), pero el LauncherHitbox es
	# un Area3D propio que detecta hurtboxes igual. Un paso al vacio no cambia nada: la ventana sigue
	# abierta al final y lanza lo que quede en el area.
	#
	# Va por force_dash y no por el `player_travel` del perfil porque es un desplazamiento con
	# i-frames y pass_through, no un Mover — mismo criterio que el X cargado de la Espada.
	_player.lock_on.assist_attack_facing()
	_player.force_dash(_player.forward(), t.ground_y_dash_distance, t.ground_y_dash_duration, false)
	# with_meter = sweet spot: es lo que hace salir el paso del shockwave, que la secuencia declara
	# con `repeat_with_meter`. paid_meter: la barra ya se cobro arriba.
	run_attack_sequence(&"charged_y_ground", t.ground_y_sequence, sweet_spot, true)

## Y cargado aereo: caida diagonal con AOE y rebote de los dos cuerpos. Todo el recorrido es el
## perfil de sus pasos —incluido el arco del Player, que sale del `pusher` de su Mover—, asi que aca
## solo queda cobrar la barra. Sin secuencia declarada el gesto no existe y cae al combo aereo,
## que es como estuvo desde que el move se borro en 2026-07-21 (ver MaceTuning.air_y_sequence).
func _hold_air_y() -> void:
	var sequence := _t().air_y_sequence
	if sequence == null or not _player.meter.spend_charged(1, false):
		# ponytail: sin gesto declarado o sin barra, cae al combo aereo normal.
		_tap_combo()
		return
	_run_air_charged_y()

func _run_air_charged_y() -> void:
	_charged_move_active = true
	# paid_meter: la barra ya se cobro en _hold_air_y.
	await run_attack_sequence(&"charged_y_air", _t().air_y_sequence, sweet_spot, true)
	_charged_move_active = false

func _t() -> MaceTuning:
	return tuning as MaceTuning

func _default_tuning() -> WeaponTuning:
	return MaceTuning.new()

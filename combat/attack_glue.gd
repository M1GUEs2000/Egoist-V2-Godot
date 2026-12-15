class_name AttackGlue extends Node3D
## Base compartida del "glue" de un atacante: lo que `AttackSequenceRunner`/`AttackMovement`
## necesitan de vuelta para correr un `AttackSequence`, sin nada que sea exclusivo del Player
## (meter, lock-on, RT, glow de carga, progresion por kills, VFX de impacto). `WeaponBase` extiende
## esto y le suma todo lo suyo; el glue de un enemigo (ver `enemies/attacks/melee_attack.gd`)
## extiende esto directo.
##
## Contrato de escena: quien extienda esta clase tiene que traer `Hand/Pivot/BladeHitbox` (un
## `Hitbox`) en su `.tscn` — es la ventana de dano que abre/cierra `begin_damage_window`.
##
## Puntos que cada subclase debe overridear para que el motor sepa como pegar y con que default:
## `swing_time()`, `combo_recovery()`, `default_hit_damage()`, `default_hit_stun()`,
## `registers_combo_hit()` (false para todo lo que no sea el Player, ver mas abajo), y opcionalmente
## `_active_hitboxes()`/`_on_damage_window_opened()`/`_on_damage_window_closed()`/`attacker_forward()`
## si el atacante tiene mas de un hitbox (el disco aereo del Player) o efectos propios (estela).

## Un golpe arranco y muestra este tramo de clip sobre el maniqui del atacante. Ver
## `combat/attack_clip_player.gd`.
signal visual_clip_started(clip: AttackClip)

## El golpe termino antes de lo previsto: la capa de animacion suelta el clip.
signal visual_clip_ended

## Motor de cadenas de golpes. Se instancia por codigo en `_ready`, no es nodo de escena.
var _sequence_runner: AttackSequenceRunner
## Dueno del `AttackMovementProfile` del golpe en curso.
var _movement: AttackMovement

var _routine_id := 0
var _window_id := 0
var _window_hitbox: Hitbox
## Golpeados de la ventana de dano en curso.
var _window_hits: Array[Hurtbox] = []
## PushSettings de la ventana en curso una vez cumplido su delay (null = sin armar).
var _armed_push: PushSettings
## Generacion del paso que puede armar un push. No usa `_window_id`: una hitbox vertical abre su
## propia ventana, pero el push igual debe expirar al pasar al siguiente AttackStep.
var _push_scope_id := 0
var _armed_push_scope_id := -1
## Explosion del push (`AttackMovementProfile.push_has_explosion`): de que paso es (-1 = ninguna), su
## tamano, si ya llego su momento, y los cuerpos empujados en ese paso que esperan explotar.
const PUSH_EXPLOSION_VFX := preload("res://visual/vfx_explosion_azul.tscn")
var _push_explosion_scope_id := -1
var _push_explosion_radius := 1.0
var _push_explosion_due := false
var _push_explosion_pending: Array[Hurtbox] = []
## Anticipo del hitstop del push en curso (ver `arm_push`): de que paso es (-1 = ninguno) y en que
## instante real (Time.get_ticks_usec) sale el empujon.
var _push_lead_scope_id := -1
var _push_lead_ends_usec := -1
## Ultimo frame de fisica en que se dibujo el estallido del push. El empujon se resuelve POR CUERPO,
## pero el estallido sale del arma —o sea siempre del mismo punto—, asi que un golpe que alcanza a
## tres enemigos apilaria tres copias identicas y (con blend aditivo) daria un fogonazo tres veces
## mas brillante que el mismo golpe contra uno solo. Uno por frame: dos pushes separados en el
## tiempo siguen teniendo su estallido cada uno.
var _push_vfx_frame := -1

## Racha de pushes CONECTADOS seguidos del mismo ataque (ver PushSettings.repeat_push_scale). Se
## actualiza una sola vez por rutina, no por hurtbox golpeado: un combo de varios impactos dentro
## de la MISMA pulsada no se autodecae golpe a golpe. Un whiff no la toca; solo se reinicia cuando
## el ataque que conecta cambia de `kind`.
var _push_repeat_kind: StringName = &""
var _push_repeat_with_meter := false
var _push_repeat_streak := 0
var _push_repeat_scored_routine_id := -1
## El cuerpo que ataca (Player o EnemyBase). Decide el reloj de las esperas: el Player no se frena con
## la camara lenta (ver World.is_time_exempt).
var _attacker: Node
## Segundos que dura el lunge (`AttackStep.advances`) del paso en curso; 0 = el paso no avanza. Lo
## lee `register_step_hit` para que el golpeado retroceda junto con el avance (ver `_recoil_target`).
var _step_advance_duration := 0.0
## Velocidad de bajada del slam del paso en curso (AttackStep.slam); negativo = el paso no slamea.
var _step_slam_speed := -1.0
## Segundos tirado en el piso del slam del paso en curso (AttackStep.slam_floor_time).
var _step_slam_floor_time := 0.0

@onready var _blade_hitbox: Hitbox = $Hand/Pivot/BladeHitbox

## Cuanto (s) se espero entre el fin del golpe anterior y el tap/decision que encadeno el paso
## actual. La coreografia de cada atacante puede leerlo en `on_sequence_step`.
var chain_wait_before_step: float:
	get:
		return _sequence_runner.chain_wait_before_step if _sequence_runner != null else 0.0

func _ready() -> void:
	_sequence_runner = AttackSequenceRunner.new()
	_sequence_runner.name = "SequenceRunner"
	add_child(_sequence_runner)
	_movement = AttackMovement.new()
	_movement.name = "Movement"
	add_child(_movement)

## Enchufa los dos subsistemas contra el atacante real. Lo llama el `setup()` propio de cada
## subclase (con su tipo concreto de atacante: `Player` o `EnemyBase`).
func _configure_engine(attacker: Node) -> void:
	_attacker = attacker
	_sequence_runner.setup(self, attacker)
	_movement.setup(self, attacker)

# ---- Numeros base que cada atacante tunea a su manera (Resource propio o @export de escena) ----

func swing_time() -> float:
	push_error("AttackGlue.swing_time() no fue overrideado por %s" % get_class())
	return 0.25

func combo_recovery() -> float:
	push_error("AttackGlue.combo_recovery() no fue overrideado por %s" % get_class())
	return 0.2

## Velocidad de los ataques (1 = la de los datos). El runner divide por esto la duracion de cada
## paso, la espera tras el paso, la ventana de encadene y el recovery. El Player no la usa;
## MeleeAttack la lee de su enemigo (`EnemyBase.attack_speed`).
func attack_speed() -> float:
	return 1.0

## Segundos antes del fin de un golpe en los que un tap ya encola el siguiente (regla 2 del
## InputBuffer). Cero = solo encola con la ventana de encadene abierta: un enemigo no tapea.
func combo_input_buffer() -> float:
	return 0.0

## Dano/stun de lista al que vuelve un hitbox antes de que un `AttackStep` lo module.
func default_hit_damage() -> float:
	return 1.0

func default_hit_stun() -> StunSettings:
	return null

## Los hitboxes que este atacante pega con este golpe. El Player suma el disco aereo; un
## enemigo sin disco se queda con la hoja sola.
func _active_hitboxes() -> Array[Hitbox]:
	return [_blade_hitbox]

## Hacia donde encara el atacante, para el empuje de `_push_target`. Default: el frente del propio
## nodo (valido para un enemigo, cuyo glue vive centrado en el cuerpo); el Player lo overridea con
## `Player.forward()` porque su facing puede diferir de la orientacion del arma.
func attacker_forward() -> Vector3:
	return -global_transform.basis.z

## `ComboTracker` es el contador de combo del Player (potencia de armas, HUD): un enemigo pegando
## no le pertenece a ese contador. Solo el Player lo prende.
func registers_combo_hit() -> bool:
	return false

# ---- Motor de cadenas de golpes (delega en AttackSequenceRunner) ----

func try_queue_combo(kind: StringName, slot: int = -1) -> bool:
	return _sequence_runner.try_queue_combo(kind, slot)

## Gancho cuando el runner consume un tap encolado para pasar al golpe siguiente (`slot` es
## `World.Slot` en el Player, o -1 si no aplica). La Espada lo usa para cambiar de hoja light/heavy
## recien al empezar el paso que disparo ese boton.
func on_combo_tap_consumed(_slot: int) -> void:
	pass

## Confirmacion de una rama de espera aceptada. El atacante decide su feedback.
func on_combo_wait_branch_started(_slot: int) -> void:
	pass

func is_attack_input_locked() -> bool:
	return _sequence_runner.is_gesture_locked()

## Hay una cadena viva (combo o gesto). Lo usa el atacante para saber si esta "atacando" sin
## sostener un bool propio que se pueda desincronizar del runner.
func is_chain_playing() -> bool:
	return _sequence_runner.is_chain_playing()

func should_reset_pose_on_press() -> bool:
	return not _sequence_runner.is_chain_playing()

## Identidad del gesto en curso (`charged_x`, `tap_forward_y`, `air`...). La usa el Meter Boost para
## saber si este golpe es "algo distinto" de lo anterior — el mismo criterio que `note_attack_started`.
func current_kind() -> StringName:
	return _sequence_runner.current_kind()

## Golpe de la cadena + rama "espera", para separar gestos que comparten `kind`. Ver
## `AttackSequenceRunner.current_variant`.
func current_variant() -> StringName:
	return _sequence_runner.current_variant()

## Id de la ventana de daño viva. Sube una vez por PASO del ataque, así que sirve para cobrar algo
## una vez por gesto y no una vez por impacto (un swing que toca a tres enemigos comparte id).
func current_window_id() -> int:
	return _window_id

func run_combo_chain(kind: StringName, steps: int, step_time: float, chain_window: float,
		branch_step: int, branch_threshold: float,
		begin_step: Callable, finish := Callable(), wait_branch_extra_steps := 0) -> void:
	await _sequence_runner.run_combo_chain(kind, steps, step_time, chain_window, branch_step,
			branch_threshold, begin_step, finish, wait_branch_extra_steps)

func run_attack_sequence(kind: StringName, sequence: AttackSequence,
		with_meter := false, paid_meter := false, max_chain_steps := 0,
		begin_new_routine := true, alternate_sequence: AttackSequence = null) -> void:
	await _sequence_runner.run_attack_sequence(kind, sequence, with_meter, paid_meter,
			max_chain_steps, begin_new_routine, alternate_sequence)

func automatic_sequence_duration(sequence: AttackSequence, with_meter: bool) -> float:
	return _sequence_runner.automatic_sequence_duration(sequence, with_meter)

func mark_sequence_step_hit() -> void:
	_sequence_runner.mark_step_hit()

## Reaccion COMPARTIDA a cualquier golpe conectado del hitbox activo del paso (hoja u otro):
## alimenta `advance_on_hit`/`requires_previous_hit`, acumula la ventana para que un push ya armado
## (ver `arm_push`) alcance tambien a lo que golpee DESPUES de armarse, y dispara el Mover ON_HIT del
## perfil (`AttackMovementProfile.enemy_travel`/`enemy_push`). Todo atacante que quiera que esos tres
## ejes funcionen tiene que conectar el `landed` de su hitbox a esto — WeaponBase lo hace desde su
## propio `_on_hit` (que le suma lo exclusivo del Player: meter, VFX, progresion de kills);
## MeleeAttack lo hace directo, sin nada mas encima.
func register_step_hit(hurtbox: Hurtbox) -> void:
	mark_sequence_step_hit()
	_window_hits.append(hurtbox)
	if _armed_push != null and _armed_push_scope_id == _push_scope_id:
		_push_target(hurtbox, _armed_push)
	request_profile_enemy_travel(hurtbox)
	if _step_advance_duration > 0.0:
		_recoil_target(hurtbox)
	if _step_slam_speed >= 0.0:
		_slam_target(hurtbox)

## Paso con `slam`: acuesta al golpeado (verbo `knock_down` del duenio del hurtbox). Va despues del
## Mover ON_HIT del perfil para pisarlo: el slam es lo ultimo que decide donde termina el cuerpo.
func _slam_target(hurtbox: Hurtbox) -> void:
	var target: Node = hurtbox.owner_node
	if is_instance_valid(target) and target.has_method("knock_down"):
		target.call("knock_down", _step_slam_speed, _step_slam_floor_time)

## Un paso con `advances` hace retroceder al golpeado una fraccion del avance del atacante, a la
## misma velocidad que el lunge: asi el golpe no lo deja pegado encima. `hit_recoil` es duck typing
## del duenio del hurtbox (ver Hurtbox); quien no lo tiene (paredes, objetos) no se mueve.
func _recoil_target(hurtbox: Hurtbox) -> void:
	var distance := attack_step_distance() * hit_recoil_ratio()
	if distance <= 0.0:
		return
	var target: Node = hurtbox.owner_node
	if not is_instance_valid(target) or not target.has_method("hit_recoil"):
		return
	var direction := attacker_forward()
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return
	# Misma velocidad que el lunge: la fraccion de la distancia en la misma fraccion del tiempo.
	target.call("hit_recoil", direction.normalized(), distance,
			_step_advance_duration * hit_recoil_ratio())

## Metros que avanza el lunge de este atacante en un paso con `advances`. Default 0: un enemigo no
## hace retroceder a nadie (hoy el pedido es solo del Player). Lo overridea WeaponBase.
func attack_step_distance() -> float:
	return 0.0

## Fraccion del avance que retrocede el golpeado. Default 0; lo overridea WeaponBase.
func hit_recoil_ratio() -> float:
	return 0.0

# ---- Ganchos que el runner llama sobre el atacante ----

## El paso en curso lleva lunge de `duration` segundos. Lo llama el runner justo despues de
## `apply_step_hit_profile`, que lo vuelve a 0 en cada paso.
func note_step_advance(duration: float) -> void:
	_step_advance_duration = duration

func apply_step_hit_profile(step: AttackStep) -> void:
	_step_advance_duration = 0.0
	_step_slam_speed = step.slam_down_speed if step.slam else -1.0
	_step_slam_floor_time = step.slam_floor_time
	_begin_push_scope()
	reset_hit_profile()
	_apply_step_damage(step)
	_apply_step_stun(step)

func fire_attack_projectile(enemy_mover: MoverSettings, enemy_pusher: PushSettings = null) -> void:
	_fire_attack_projectile(enemy_mover, enemy_pusher)

func _apply_step_damage(step: AttackStep) -> void:
	var base := default_hit_damage()
	if step.stun != null and step.stun.damage >= 0.0:
		base = step.stun.damage
	var factor := maxf(0.0, step.damage_scale)
	for hitbox: Hitbox in _active_hitboxes():
		if hitbox != null:
			hitbox.damage = base * factor

func _apply_step_stun(step: AttackStep) -> void:
	var stun := step.stun if step.stun != null else default_hit_stun()
	for hitbox: Hitbox in _active_hitboxes():
		if hitbox != null:
			hitbox.stun = stun
	var vertical_hitbox := sequence_step_vertical_hitbox(step)
	if vertical_hitbox != null:
		vertical_hitbox.stun = stun

## Devuelve hoja (y lo que sume la subclase) a su perfil de dano/stun base, antes de que un paso
## lo customice. Asi una rutina cancelada a mitad no contamina el golpe siguiente.
func reset_hit_profile() -> void:
	for hitbox: Hitbox in _active_hitboxes():
		if hitbox != null:
			hitbox.damage = default_hit_damage()
			hitbox.stun = default_hit_stun()

func on_sequence_step(_step: AttackStep, _chain_step: int, _finisher: bool,
		_duration: float) -> void:
	pass

func begin_sequence_step_damage_window(_step: AttackStep, duration: float,
		runs_profile_hooks: bool, clip: AttackClip) -> void:
	begin_damage_window(duration, runs_profile_hooks, clip)

func sequence_step_vertical_hitbox(_step: AttackStep) -> Hitbox:
	return null

func sequence_step_movement_profile(step: AttackStep) -> AttackMovementProfile:
	return step.movement

func _fire_attack_projectile(_enemy_mover: MoverSettings, _enemy_pusher: PushSettings = null) -> void:
	pass

## Manda un AttackClip declarado en datos a la capa de animacion. `duration` son los segundos que ya
## resolvio quien llama; -1 deja que el animador use el largo natural del tramo.
func play_attack_clip(clip: AttackClip, duration := -1.0) -> void:
	if clip == null or clip.clip == &"":
		return
	if duration > 0.0 and not is_equal_approx(duration, clip.duration):
		var stretched := clip.duplicate() as AttackClip
		stretched.duration = duration
		visual_clip_started.emit(stretched)
		return
	visual_clip_started.emit(clip)

## Atajo para gestos con el tramo hardcodeado en constantes: arma un AttackClip al vuelo con la
## ventana de dano completa (0 a 1).
func play_visual_clip(clip: StringName, start_time := 0.0, end_time := -1.0,
		duration := -1.0) -> void:
	var built := AttackClip.new()
	built.clip = clip
	built.start_time = start_time
	built.end_time = end_time
	built.duration = maxf(0.0, duration)
	visual_clip_started.emit(built)

func end_visual_clip() -> void:
	visual_clip_ended.emit()

# ---- Ventana de dano ----

## Gancho para lo que solo pasa mientras la ventana esta abierta y no es universal (estela, disco
## aereo del Player). Default no-op.
func _on_damage_window_opened() -> void:
	pass

func _on_damage_window_closed() -> void:
	pass

## Prende el Hitbox de la hoja durante el swing. `clip` recorta la ventana al tramo que el dato
## declara: abre en `hitbox_open` y cierra en `hitbox_close`, normalizados sobre `duration`. Sin
## clip la ventana dura el golpe entero.
func begin_damage_window(duration: float, runs_profile_hooks := true,
		clip: AttackClip = null, hitbox_override: Hitbox = null) -> void:
	_window_id += 1
	var id := _window_id
	# Una ventana que sigue abierta (el paso siguiente arranco antes de que cerrara) se cierra aca:
	# la corrutina vieja ve el id nuevo y se va sin cerrar, y con `open_delay` la hoja quedaba
	# prendida en el hueco pegando fuera de su golpe; y como begin_swing limpia el dedup, el mismo
	# enemigo cobraba dos veces.
	if _window_hitbox != null:
		_window_hitbox.end_swing()
		_window_hitbox = null
		_on_damage_window_closed()
	# La ventana normal empieza limpia. La generacion vive en el paso porque los launchers
	# verticales no pasan por esta ventana.
	_armed_push = null
	_armed_push_scope_id = -1
	_window_hits.clear()
	var open_delay := 0.0 if clip == null else clip.open_delay(duration)
	var open_time := duration if clip == null else clip.open_seconds(duration)
	if open_delay > 0.001:
		await wait_seconds(open_delay)
		if id != _window_id:
			return
	# El gancho va ANTES de prender la hoja: en el Player ubica la hoja en la slash card (CardBlade),
	# y `begin_swing` chequea lo que ya esta solapado — tiene que verla donde pega, no en la mano.
	var hitbox := hitbox_override if hitbox_override != null else _blade_hitbox
	_window_hitbox = hitbox
	_on_damage_window_opened()
	# El sonido del arma es del SWING, no del impacto: suena al prender la hoja, conecte o no.
	# Compartido Player/enemigo.
	Sfx.play(self, Sfx.Event.SWING)
	hitbox.begin_swing()
	await wait_seconds(open_time)
	if id != _window_id:
		return
	# El reloj del ataque puede cerrar entre ticks de física. La hoja sigue prestada a la carta
	# hasta _on_damage_window_closed, así que todavía se puede consultar su último tramo.
	hitbox.sample_sweep()
	if id != _window_id:
		return  # El contacto pudo cancelar o reemplazar la ventana.
	hitbox.end_swing()
	_window_hitbox = null
	_on_damage_window_closed()
	var tail := duration - open_delay - open_time
	if tail > 0.001:
		await wait_seconds(tail)
		if id != _window_id:
			return
	if runs_profile_hooks:
		_movement.run_window_end_travel(_window_hits)

func end_damage_window() -> void:
	_window_id += 1
	_window_hits.clear()
	if _window_hitbox != null and _window_hitbox != _blade_hitbox:
		_window_hitbox.end_swing()
	_window_hitbox = null
	if _blade_hitbox != null:
		_blade_hitbox.end_swing()
	_on_damage_window_closed()

## Arma el push de esta ventana. Tras `delay` segundos empuja a todo lo golpeado hasta ese momento
## y queda armado: lo que conecte despues se empuja en el instante del hit.
func arm_push(settings: PushSettings, delay: float) -> void:
	if settings == null:
		return
	var id := _routine_id
	# Captura el paso actual. Si ya avanzo al siguiente, este push tardio se descarta; una ventana
	# vertical sigue siendo valida porque no depende de `begin_damage_window`.
	var scope_id := _push_scope_id
	# El tramo final de la espera es el ANTICIPO del hitstop del push (solo el Player lo tiene): se
	# espera en tiempo real porque el hitstop congela el reloj del Player, y con ese reloj el push
	# saldria recien despues de soltarse el congelado en vez de adentro.
	var lead := minf(_push_hitstop_lead_seconds(), delay)
	if delay - lead > 0.0:
		await wait_seconds(delay - lead)
		if not is_routine_current(id) or _push_scope_id != scope_id:
			return
	if lead > 0.0:
		_push_lead_scope_id = scope_id
		_push_lead_ends_usec = Time.get_ticks_usec() + int(lead * 1000000.0)
		_on_push_lead_started()
		while Time.get_ticks_usec() < _push_lead_ends_usec and _push_lead_scope_id == scope_id:
			await get_tree().process_frame
		if not is_routine_current(id) or _push_scope_id != scope_id:
			_end_push_lead(scope_id)
			return
	_armed_push = settings
	_armed_push_scope_id = scope_id
	_push_window_hits(settings)
	_end_push_lead(scope_id)

## Arma la explosion del push de este paso. Tras `delay` segundos explota sobre todo lo que el paso ya
## empujo; lo que se empuje despues explota en el acto (mismo modelo que `arm_push`).
func arm_push_explosion(radius: float, delay: float) -> void:
	var id := _routine_id
	var scope_id := _push_scope_id
	_push_explosion_scope_id = scope_id
	_push_explosion_radius = radius
	_push_explosion_due = false
	_push_explosion_pending.clear()
	if delay > 0.0:
		await wait_seconds(delay)
		if not is_routine_current(id) or _push_explosion_scope_id != scope_id:
			return
	_push_explosion_due = true
	for hurtbox in _push_explosion_pending:
		_explode_pushed(hurtbox)
	_push_explosion_pending.clear()

func _explode_pushed(hurtbox: Hurtbox) -> void:
	if not is_instance_valid(hurtbox) or not is_inside_tree():
		return
	VfxInjector.spawn_impact(PUSH_EXPLOSION_VFX, get_tree().current_scene,
			hurtbox.global_position, _push_explosion_radius)

## Anticipo del hitstop del push, en segundos. Default 0: un enemigo empuja sin frenar el juego.
## Lo overridea WeaponBase con `PlayerTuning.hitstop_push_before_frames`.
func _push_hitstop_lead_seconds() -> float:
	return 0.0

## Arranco el anticipo: el push programado sale en `_push_lead_ends_usec`. Default no-op.
func _on_push_lead_started() -> void:
	pass

## Hay un push programado a punto de salir (entre `_on_push_lead_started` y el empujon).
func is_in_push_lead() -> bool:
	return _push_lead_scope_id >= 0 and _push_lead_scope_id == _push_scope_id

func _end_push_lead(scope_id: int) -> void:
	if _push_lead_scope_id == scope_id:
		_push_lead_scope_id = -1
		_push_lead_ends_usec = -1

func _push_window_hits(settings: PushSettings) -> void:
	for hurtbox in _window_hits.duplicate():
		if is_instance_valid(hurtbox):
			_push_target(hurtbox, settings)

## Este golpe sale POTENCIADO: el Player pago de mas por el (RT, cargado o sweet spot). Default
## false porque ninguno de los tres ejes existe fuera del Player — un enemigo pushea siempre igual.
## Lo overridea `WeaponBase`; hoy solo decide cuanto sacude el push (ver `_push_target`).
func is_empowered_hit() -> bool:
	return false

## Sacude la camara al empujar. Esta en el glue compartido a proposito: CUALQUIER push sacude,
## tambien el del enemigo que te manda a volar a vos. Se pide una vez por cuerpo empujado, asi que un
## golpe que alcanza a varios sacude mas — el trauma es aditivo con tope (ver CameraRig.add_trauma).
func _push_target(hurtbox: Hurtbox, settings: PushSettings) -> void:
	var target: Node = hurtbox.owner_node
	if is_instance_valid(target) and target.has_method("push"):
		var direction := attacker_forward()
		# Una sola vez: _scaled_push_settings cuenta la racha de repeticion, y el VFX tiene que
		# encarar el arco QUE SE APLICO, no uno recalculado con otra fuerza.
		var applied := _scaled_push_settings(settings)
		if applied != null:
			applied = applied.with_especial()
		if applied != null and applied.apex_vfx_scene != null:
			applied = applied.duplicate() as PushSettings
			applied.apex_vfx_source = weakref(_attacker)
		target.call("push", direction, applied)
		if _push_explosion_scope_id >= 0 and _push_explosion_scope_id == _push_scope_id:
			if _push_explosion_due:
				_explode_pushed(hurtbox)
			elif not _push_explosion_pending.has(hurtbox):
				_push_explosion_pending.append(hurtbox)
		Sfx.play(hurtbox, Sfx.Event.PUSH)
		CameraRig.request_shake(self, CameraRig.ShakeSource.PUSH_EMPOWERED \
				if is_empowered_hit() else CameraRig.ShakeSource.PUSH)
		var frame := Engine.get_physics_frames()
		if frame != _push_vfx_frame:
			_push_vfx_frame = frame
			_spawn_push_vfx(hurtbox, _push_arc_aim(direction, applied))

## Estallido del push sobre el cuerpo empujado. Vacio aca a proposito: el glue de un enemigo no
## tiene VFX propio (ver el encabezado de esta clase), asi que su push no dibuja nada. Lo llena
## WeaponBase con el `push_vfx_scene` del arma.
func _spawn_push_vfx(_hurtbox: Hurtbox, _aim: Vector3) -> void:
	pass

## Direccion REAL en la que sale el cuerpo empujado: el empujon horizontal mezclado con la vertical
## que le da `PushSettings.angle_degrees`. Es lo que orienta el estallido del push, y por eso no
## alcanza con el forward del atacante — ese siempre es horizontal, asi que el efecto salia parado
## aunque el arco se fuera derecho para arriba.
##
## El reparto no se calcula aca: sale de `initial_velocity()`, la MISMA cuenta que usa el arco. Con
## +90 el empujon es puramente vertical y el estallido queda acostado; con -90 igual pero hacia
## abajo; con 0 queda parado encarando el golpe. Los valores del medio lo van inclinando.
func _push_arc_aim(direction: Vector3, settings: PushSettings) -> Vector3:
	var speeds := settings.initial_velocity()
	var aim := direction * speeds.x + Vector3.UP * speeds.y
	# initial_speed 0 (o un settings raro) dejaria un vector nulo, que VfxInjector lee como "sin
	# orientar" y devolveria el efecto a su rotacion cruda. El empujon plano es mejor fallback.
	return aim.normalized() if aim.length_squared() > 0.000001 else direction

## CUALQUIER ataque nuevo que no sea el mismo (distinto kind O distinto RT) rompe la racha, aunque
## ese ataque no pushee — lo llama AttackSequenceRunner apenas fija el kind del gesto, no
## `_push_target`. Solo RESETEA por mismatch; nunca incrementa aca, eso lo hace un push que de
## verdad conecta (ver `_scaled_push_settings`).
func note_attack_started(kind: StringName, with_meter: bool) -> void:
	if kind != _push_repeat_kind or with_meter != _push_repeat_with_meter:
		_push_repeat_kind = kind
		_push_repeat_with_meter = with_meter
		_push_repeat_streak = 0

## Debilita el push si es el MISMO ataque conectando seguido (ver PushSettings.repeat_push_scale).
## La racha ya la decidio `note_attack_started`; aca solo se cuenta UNA vez por rutina (un combo de
## varios impactos de la MISMA pulsada no se autodecae golpe a golpe) y se duplica el recurso en
## vez de mutarlo — los .tres se comparten entre instancias, y escribir encima dejaria el
## debilitamiento pegado para siempre en el arma.
func _scaled_push_settings(settings: PushSettings) -> PushSettings:
	if settings == null:
		return settings
	if _routine_id != _push_repeat_scored_routine_id:
		_push_repeat_streak += 1
		_push_repeat_scored_routine_id = _routine_id
	if _push_repeat_streak <= 1:
		return settings
	var scaled := settings.duplicate() as PushSettings
	scaled.initial_speed *= settings.repeat_push_scale(_push_repeat_streak - 1)
	return scaled

## El Player espera en SU reloj (la camara lenta no lo frena, el hitstop si); el resto en el del mundo.
func wait_seconds(seconds: float) -> void:
	if World.is_time_exempt(_attacker):
		await World.wait_player_seconds(get_tree(), maxf(0.01, seconds))
		return
	await get_tree().create_timer(maxf(0.01, seconds), true, false, false).timeout

## Arma el arco propio del atacante (auto-empuje al conectar). Default no-op: hoy solo el Player
## lo usa (`WeaponBase.arm_player_pusher`, via `MoverSettings.pusher`); ningún atacante enemigo
## necesita auto-empujarse todavía (regla de 2).
func arm_player_pusher(_mover_settings: MoverSettings, _delay: float) -> void:
	pass

## Arma el empujoncito de impacto del atacante (`AttackMovementProfile.player_hit_travel`, ya
## resuelto contra el facing). null lo limpia. Default no-op: hoy solo lo usa el Player.
func arm_player_hit_travel(_settings: MoverSettings) -> void:
	pass

# ---- Rutina activa ----

## Arranca una rutina cancelable: invalida cualquier otra en curso y devuelve el id con el que hay
## que chequear tras cada await. TODA entrada de ataque debe pasar por aca.
func begin_routine() -> int:
	_routine_id += 1
	_step_advance_duration = 0.0
	end_damage_window()
	_on_routine_begin()
	_begin_push_scope()
	_sequence_runner.reset_for_new_routine()
	_movement.reset_for_new_routine()
	return _routine_id

## Gancho para lo que una subclase tenga que soltar al arrancar una rutina nueva (ventana vertical,
## pusher propio armado, banderas de meter). Default no-op.
func _on_routine_begin() -> void:
	pass

## Invalida el push armado por el paso anterior. Una secuencia RT puede compartir rutina, pero no
## puede compartir push entre sus pasos.
func _begin_push_scope() -> void:
	_push_scope_id += 1
	_armed_push = null
	_armed_push_scope_id = -1
	_push_explosion_scope_id = -1
	_push_explosion_pending.clear()
	# La hoja normal lo limpia al abrir su ventana; la vertical tiene una ventana propia. Hacerlo
	# tambien al cambiar de paso evita que su push tardio cobre impactos del paso anterior.
	_window_hits.clear()

func current_routine_id() -> int:
	return _routine_id

func is_routine_current(id: int) -> bool:
	return id == _routine_id

func cancel_routines() -> void:
	begin_routine()

# ---- Movimiento por ataque (delega en AttackMovement) ----

func run_attack_movement(profile: AttackMovementProfile, routine_id: int,
		with_meter := false, start_player_now := true, duration := 0.0) -> bool:
	return _movement.run(profile, routine_id, with_meter, start_player_now, duration)

func arm_deferred_attack_push() -> void:
	_movement.arm_deferred_push()

func attack_movement_is_current() -> bool:
	return _movement.is_current()

func defer_attack_movement_travel() -> void:
	_movement.defer_player_travel()

func attack_movement_overrides_air_hit() -> bool:
	return _movement.overrides_air_hit()

func profile_moves_enemy_on_hit() -> bool:
	return _movement.moves_enemy_on_hit()

func request_profile_enemy_travel(hurtbox: Hurtbox) -> bool:
	return _movement.request_enemy_travel_on_hit(hurtbox)

func on_attack_movement_started(_started_routine_id: int) -> void:
	pass

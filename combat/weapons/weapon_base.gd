class_name WeaponBase extends AttackGlue
## Arma abstracta (ex WeaponBase.cs). Es el GLUE del arma del Player, igual que Player lo es de sus
## bloques de movimiento: tiene lo que solo puede estar donde estan los hitboxes —la ventana de
## daño, el push, el parry, el VFX de impacto, la progresion por kills, el reloj de sweet spot y la
## ventana vertical. El motor genérico (AttackSequenceRunner/AttackMovement, instanciados por
## `AttackGlue._ready()`) vive en la base compartida con el glue de los enemigos (ver
## `combat/attack_glue.gd`); esta clase solo suma lo que es exclusivo del Player: meter, lock-on,
## RT, feedback de carga, progresion por kills, sweet spot y VFX de impacto.
##
## Tap/hold por slot (World.Slot); el tuning numérico vive en un Resource en data/ (WeaponTuning).
##
## La ventana de daño reemplaza los trace-hitboxes muestreados de v1: el Hitbox de la hoja es un
## Area3D que barre físicamente con el arma (Jolt lo samplea cada physics frame, mismo grano que el
## trace de v1). En el aire se suma el disco SI el arma lo tiene (hoy solo el Mazo; la Espada lo
## eliminó el 2026-08-03 — su hoja real golpea también en aire).
##
## HAY UNA SOLA ESPADA. Hasta el refactor de animación había dos: la que se veía colgaba del hueso
## de la mano y seguía el clip, y la que golpeaba era invisible, orbitaba al player y la movían
## tweens de quaternion sobre un nodo `Hand`. Nunca coincidieron. Hoy PlayerAnimationController saca
## los meshes Y el BladeHitbox de la escena del arma y los cuelga del BoneAttachment3D del hueso:
## el arma golpea donde la animación la pone.
##
## Convención de escena de un arma (ver sword.tscn). Los nodos que van a la mano se marcan con el
## grupo `hand_attachment_payload`; lo que no, se queda en el arma y sigue centrado en el player.
##   Arma (WeaponBase)
##   ├── Hand/Pivot (Node3D)           ← percha vacía tras el reparent (ver _pivot)
##   │   ├── BladeMesh                 ← grupo hand_attachment_payload → al hueso
##   │   └── BladeHitbox (Hitbox)      ← grupo hand_attachment_payload → al hueso
##   └── AirDiscHitbox (Hitbox)        ← NO va al hueso: es un disco alrededor del player
##
## Cuándo abre y cierra el hitbox lo declara el AttackClip del golpe (`hitbox_open`/`hitbox_close`),
## no el arma. Los gestos que todavía no tienen AttackClip abren la ventana el golpe entero.

## El golpe conecto: la capa de animacion frena el swing a `min_speed` durante `hold` segundos y lo
## pone al dia en `recover` (ver AttackClipPlayer.apply_hit_slow). Una vez por ventana de daño.
signal visual_hit_slow(min_speed: float, hold: float, recover: float)
## La hoja empieza a recorrer la slash card del golpe (CardBlade): quien tenga la hoja colgada en
## otro lado (el hueso de la mano) se la devuelve al `Hand/Pivot` del arma mientras dure.
signal card_swing_started
## La hoja dejo la carta: vuelve a donde estaba (mano o espalda).
signal card_swing_ended

@export var tuning: WeaponTuning

var level := 1
var kill_count := 0
## El cargado que esta saliendo se solto dentro de la ventana de sweet spot (lo arma
## PlayerCombat al disparar el hold). Cada arma decide que efecto extra le cuelga.
var sweet_spot := false

var _player: Player
## Pusher del Player pendiente: solo se cobra si esta misma ventana conecto contra un empujable.
var _armed_player_pusher: PushSettings
var _armed_player_pusher_direction := Vector3.ZERO
var _armed_player_pusher_window_id := -1
## Empujoncito de impacto del paso actual (`AttackMovementProfile.player_hit_travel`): sale con el
## primer golpe que conecta y se consume.
var _armed_player_hit_travel: MoverSettings
var _shared_dedup: Array[Hurtbox] = []
var _vertical_window_id := 0
## Ventana de daño que ya pidio su hit-slow: un swing que toca a tres enemigos frena una sola vez.
var _hit_slow_window_id := -1
var _vertical_player_mover: MoverSettings
var _vertical_enemy_mover: MoverSettings
var _vertical_starts_lying := false
# El Stun solo consulta el poise antes del dano. El perfil vertical es externo.
var _vertical_stun: StunSettings
var _active_vertical_hitbox: Hitbox

## Si el GESTO en curso costo barra. Es mas amplio que `AttackMovement.with_meter()`, que es el eje
## RT de los taps: un cargado siempre paga aunque corra con `with_meter = false` (ahi ese flag
## significa sweet spot, no si costo). Lo unico que lo consume hoy es el color de la estela.
##
## Arranca en false en cada `begin_routine()`, o sea que un gesto que NO lo declara es gratis por
## defecto. Es lo que hace que la rama sin barra de la X cargada —la que cae a un swing normal—
## salga azul sin tener que acordarse de apagarlo a mano.
var _swing_paid_meter := false

## Ventana de daño que ya le pagó al Meter Boost. Ver `_register_meter_boost`.
var _boost_scored_window_id := -1

@onready var _air_disc_hitbox: Hitbox = get_node_or_null("AirDiscHitbox")
## Instancia compartida por las armas y marcada como hand_attachment_payload: el controller la mueve
## junto al mesh visible al hueso de la mano, así el reloj envuelve al arma durante los clips.
@onready var _sweet_spot_indicator: SweetSpotRing = \
		get_node_or_null("Hand/Pivot/SweetSpotRing") as SweetSpotRing
## Estela de la hoja (ver visual/sword_trail.gd). Opcional: un arma sin nodo `Trail` en su escena
## simplemente no deja estela, que es el caso del Mazo hoy. NO lleva el grupo
## hand_attachment_payload a proposito — es top_level y genera sus vertices en mundo, asi que
## colgarlo del hueso lo haria viajar con la mano y dejaria de ser una estela.
@onready var _trail: SwordTrail = get_node_or_null("Trail") as SwordTrail

## La ventana de dano quiso apagar la estela pero un Mover con `maintain_animation` sostenia la pose
## del golpe: queda pendiente hasta que cierre el recorrido (ver stop_trail).
var _trail_waits_for_mover := false
## Slash card propia del paso cuya ventana esta por abrir (AttackStep.slash, pisa la tabla). La deja
## `begin_sequence_step_damage_window` y la consume el proximo swing (`emit_trail`).
var _pending_slash: SlashPlacement
## Ultimo clip de ataque que arranco: de su nombre sale la slash card del swing (slash_by_clip). Lo
## consume el proximo swing, asi una ventana sin clip nuevo no hereda el arco del golpe anterior.
var _last_clip: AttackClip
## Arco de slash de la ventana en curso (null si el golpe salio con la estela). El impacto se cruza
## perpendicular a su plano (ver `_hit_vfx_aim`).
var _slash_arc: Node3D
## La ventana de dano en curso conecto algo. Si cierra en false, es whiff (`_apply_air_whiff_fall`).
## Arranca en true: un cierre sin ventana abierta (paso cortado antes de abrir) no cuenta como whiff.
var _window_connected := true
## Mueve la hoja por la carta del golpe en curso (la carta ES el golpe, sin animacion de combate).
var _card_blade: CardBlade

func _ready() -> void:
	super._ready()
	if tuning == null:
		tuning = _default_tuning()
	visual_clip_started.connect(func(clip: AttackClip) -> void: _last_clip = clip)
	_card_blade = CardBlade.new()
	_card_blade.name = "CardBlade"
	add_child(_card_blade)

func setup(player: Player) -> void:
	_player = player
	_configure_engine(player)
	for hitbox: Hitbox in [_blade_hitbox, _air_disc_hitbox]:
		if hitbox == null:
			continue
		hitbox.source = player
		hitbox.damage = 1.0
		hitbox.stun = tuning.stun
		hitbox.share_already_hit(_shared_dedup)
		hitbox.landed.connect(_on_hit.bind(hitbox))
		hitbox.parried.connect(_on_parried)
	# El cierre del recorrido del Player es lo que detona los slots diferidos del perfil de
	# movimiento (hang TRAVEL_END y proyectil), asi que el enganche vive aca y no en cada arma.
	player.mover.mover_finished.connect(_on_player_mover_finished)
	player.mover.mover_cancelled.connect(_on_player_mover_cancelled)
	# Hoja y disco aéreo se parrian (decisión de diseño: v1 solo parriaba la hoja; acá
	# también el disco). El hitbox vertical no (ver Sword.setup).
	# ponytail: v1 además solo dejaba parriar en la mitad del propio swing (CanParryAt →
	# "clash" mutuo). Acá es parriable todo el swing y la ventana estrecha del enemigo ya
	# acota; afinar el clash mid-swing cuando haya Godot para tunear.

# ---- API que enruta PlayerCombat (cada arma define sus personalidades) ----

func tap(_slot: World.Slot) -> void:
	pass

func hold(_slot: World.Slot, _level: int) -> void:
	pass

## Gancho opcional para gestos direccionales que PlayerCombat haya reconocido. Devuelve true
## solo si el arma consumio el input y ya arranco su ataque especial.
func try_lock_back_y_launcher() -> bool:
	return false

## Duracion del buffer para el gesto "tap atras + Y". Cero lo desactiva para esta arma.
func lock_back_y_launcher_window() -> float:
	return 0.0

## Gancho para tap adelante + Y relativo al lock-on. Las armas que no lo usan lo dejan apagado.
func try_lock_forward_y_push() -> bool:
	return false

func lock_forward_y_push_window() -> float:
	return 0.0

## Ganchos para tap adelante/atras + X relativo al lock-on. Las armas que no los usan los dejan
## apagados y PlayerCombat cae al tap normal del slot X.
func try_lock_forward_x_static_spin() -> bool:
	return false

func lock_forward_x_static_spin_window() -> float:
	return 0.0

func try_lock_back_x_retreat() -> bool:
	return false

func lock_back_x_retreat_window() -> float:
	return 0.0

## Gancho para el gesto X + Salto: X primero y salto dentro de `x_jump_window`. Devuelve true solo si
## el arma consumio el salto y ya arranco su ataque. Las armas que no lo usan lo dejan apagado.
func try_x_jump() -> bool:
	return false

func x_jump_window() -> float:
	return 0.0

## Stab_State (hoy solo la Espada, ver SwordStab): el Player esta clavado en un enemigo. Mientras dura
## el salto, X, Y, el dodge y el Brazo cambian de significado o se bloquean.
func is_stabbing() -> bool:
	return false

## Salto dentro del Stab_State. `aim` es el stick ya relativo a camara. true = el salto se consumio.
func try_stab_jump(_aim: Vector3) -> bool:
	return false

## X dentro del Stab_State. true = el press se consumio.
func try_stab_x() -> bool:
	return false

## Nivel de carga (1-based) para una duración de hold sostenida. Default: un solo
## nivel (comportamiento actual de la Espada, que ignora _level). El Mazo lo
## sobreescribe para sus 3 niveles de vueltas cargadas.
func charge_level(_held_time: float) -> int:
	return 1

## Barras que costaría soltar AHORA el cargado de este slot. Es SOLO el preview del HUD (ver
## PlayerCombat.charge_meter_preview): el cobro real lo sigue haciendo cada rutina con
## spend_charged. Default: el precio de lista de un cargado. Cada arma cuyo cargado salga gratis,
## escale por nivel o lleve descuento lo sobreescribe — si esto miente, el HUD marca barras que
## no se van a gastar, que es peor que no mostrar nada.
func charged_meter_cost(_slot: World.Slot, _held_time: float) -> float:
	return _player.tuning.meter_charged_cost if _player != null else 0.0

# ---- Numeros/ganchos que AttackGlue pide overrideados: lo genérico vive en la base compartida ----

func swing_time() -> float:
	return tuning.swing_time

func combo_recovery() -> float:
	return tuning.combo_recovery

## El mismo buffer del InputBuffer del Player (PlayerTuning.input_buffer_time): machacar X encadena
## el combo sin esperar a que se abra la ventana.
func combo_input_buffer() -> float:
	return _player.tuning.input_buffer_time if _player != null else 0.0

func default_hit_stun() -> StunSettings:
	return tuning.stun

## El Player suma el disco aéreo (si el arma lo tiene) a la hoja.
func _active_hitboxes() -> Array[Hitbox]:
	return [_blade_hitbox, _air_disc_hitbox]

func attacker_forward() -> Vector3:
	return _player.forward()

func attack_step_distance() -> float:
	return _player.tuning.attack_step_distance if _player != null else 0.0

func hit_recoil_ratio() -> float:
	return _player.tuning.attack_step_hit_recoil_ratio if _player != null else 0.0

## El Player SÍ alimenta el contador de combo global (potencia de armas, HUD) — es la única
## excepción a `AttackGlue.registers_combo_hit()`, que por default es false para todo lo demás.
func registers_combo_hit() -> bool:
	return true

# ---- Combo aéreo (la coreografía la define cada arma) ----

## Tope de golpes de la cadena si se ataca pegado a la PARED; 0 = sin tope (todo lo demás).
##
## La regla es del wall slide y no del arma, por eso el número vive en `PlayerTuning`: cualquier
## combo aéreo lanzado desde el muro se corta ahí. La condición es la MISMA que enciende la pose
## contra la pared (`can_attach`, no `is_sliding`), así lo que el maniquí muestra y lo que el combo
## deja hacer no se contradicen — ver [[Wall Slide y Wall Jump]].
##
## Se lee al ARRANCAR la cadena: llegar a una pared a mitad de un combo aéreo no lo recorta, y
## despegarse tampoco lo alarga. En tierra siempre da 0 (`can_attach` exige estar en el aire).
func wall_slide_chain_cap() -> int:
	if _player == null or not _player.wall_slide.can_attach:
		return 0
	return _player.tuning.wall_slide_attack_max_steps

## Cuántos golpes tiene el combo aéreo de esta arma (0 = no tiene). El último es el finisher.
func air_steps() -> int:
	return 0

## Swing visual del golpe aéreo N (1-based). wait_branch = tras el golpe 1 se esperó
## (rama de vueltas + empuje en vez de diagonal + spike). Default no-op.
func play_air_step(_step: int, _finisher: bool, _wait_branch: bool) -> void:
	pass

## N golpes aéreos sobre el motor genérico. Si tapeás rápido tras el golpe 1 → rama
## base (finisher spikea al suelo). Si esperás → rama de vueltas (finisher empuja).
func play_aerial_combo() -> void:
	if air_steps() <= 0 or _player == null:
		return
	if try_queue_combo(&"air"):
		return
	run_combo_chain(&"air", air_steps(), tuning.air_step_time, tuning.air_combo_window,
			1, tuning.air_wait_branch_threshold, _begin_air_step, _finish_air_combo)

func _begin_air_step(step: int, finisher: bool, wait_branch: bool) -> void:
	play_air_step(step, finisher, wait_branch)
	if finisher and wait_branch:
		arm_push(tuning.push, tuning.air_step_time * tuning.push_at)
	_player.attack_step(tuning.air_step_time)  # avanza hacia el lockeado / al frente, igual que en tierra
	# Sin hit no se aplica control vertical: la caída conserva gravedad normal.

## Solo lo lanzable reacciona (has_method): una pared golpeada se ignora.
func _finish_air_combo(wait_branch: bool) -> void:
	if wait_branch:
		return  # el push ya lo armó _begin_air_step
	for hurtbox in _window_hits.duplicate():
		var target: Node = hurtbox.owner_node
		if target.has_method("slam"):
			target.call("slam", tuning.air_spike_down_speed)

# ---- Ventana de daño ----
## `begin_damage_window`/`end_damage_window` viven en AttackGlue (abren/cierran `_blade_hitbox`); acá
## solo se suma lo que es propio del Player: la estela y el disco aéreo (si el arma lo tiene).

## La estela vive exactamente la ventana de la hoja: mismo `hitbox_open`/`hitbox_close` del
## AttackClip, sin un segundo lugar donde tunear cuándo se dibuja el arco. El disco aéreo (si el
## arma lo tiene) solo abre con el Player en el aire, como v1.
func _on_damage_window_opened() -> void:
	_window_connected = false
	emit_trail()
	if _air_disc_hitbox != null and _player != null and _player.is_airborne():
		_air_disc_hitbox.begin_swing()

func _on_damage_window_closed() -> void:
	stop_trail()
	if _air_disc_hitbox != null:
		_air_disc_hitbox.end_swing()
	if _player != null:
		_player.mover.clear_pending_hit_floater()
	if not _window_connected:
		_apply_air_whiff_fall()
	_window_connected = true

## El golpe aereo que no conecto cae mas y flota menos: `air_whiff_fall_scale_bonus` y
## `air_whiff_float_time_scale` sobre el float en curso.
func _apply_air_whiff_fall() -> void:
	if _player == null or tuning == null:
		return
	if not _player.is_airborne() or _player.floater == null:
		return
	_player.floater.apply_whiff(tuning.air_whiff_fall_scale_bonus, tuning.air_whiff_float_time_scale)

## Un paso con carta propia (`slash` o `cut`) la deja anotada para su swing; el resto sale de la
## tabla del arma.
func begin_sequence_step_damage_window(step: AttackStep, duration: float,
		runs_profile_hooks: bool, clip: AttackClip) -> void:
	note_step_slash(step, duration, clip)
	super.begin_sequence_step_damage_window(step, duration, runs_profile_hooks, clip)

## Anota la carta del paso para el proximo swing. Publico porque las ventanas propias de un arma
## (los X cargados de la Espada) no pasan por `begin_sequence_step_damage_window` de la base.
##
## Un paso sin animacion (AttackClip de nombre vacio) nunca emite `visual_clip_started`, asi que su
## carta se perdia y barria con el tiempo por defecto de la escena: el clip del paso ya trae la
## ventana, alcanza con anotarlo con la duracion real del golpe.
func note_step_slash(step: AttackStep, duration: float, clip: AttackClip) -> void:
	_pending_slash = step.resolved_slash()
	if clip != null and clip.clip == &"":
		var timed := clip.duplicate() as AttackClip
		timed.duration = duration
		_last_clip = timed

## La slash card del swing que arranca: la del paso o la que el arma le da a su animacion. Cuelga de
## `emit_trail` porque ese es el UNICO punto por el que pasan todos los swings —la hoja, el hitbox
## vertical del launcher, el dash del X cargado, la ventana diferida—; colgada de la ventana de la
## hoja, el launcher y el dash cargado salian con la estela.
##
## Barre lo que el clip tiene abierta la hoja. Un clip al reves barre espejado.
func _begin_swing_slash() -> void:
	var clip := _last_clip
	var slash := _pending_slash
	_last_clip = null
	_pending_slash = null
	if slash == null and clip != null and tuning != null:
		slash = tuning.slash_by_clip.get(clip.clip)
	_trail.visible = slash == null
	_slash_arc = null
	if slash == null:
		return
	var window := clip.open_seconds(clip.duration) if clip != null and clip.duration > 0.0 else 0.0
	_slash_arc = _spawn_slash(slash, window, clip != null and clip.play_backwards)
	if _slash_arc != null:
		_style_slash(_slash_arc)
	_begin_card_swing()

## Look propio del arma para la card del swing, encima del de su escena. La Espada tinta la de Y.
func _style_slash(_arc: Node3D) -> void:
	pass

## La hoja se suelta de la mano y sigue la cabeza del corte. Primero el prestamo (señal): CardBlade
## mueve el Pivot, y la hoja tiene que estar adentro para moverse con el.
func _begin_card_swing() -> void:
	var arc := _slash_arc as VfxSlashArc
	var pivot := get_node_or_null("Hand/Pivot") as Node3D
	if arc == null or pivot == null:
		return
	card_swing_started.emit()
	_card_blade.begin(arc, pivot)

func _end_card_swing() -> void:
	if _card_blade == null or not _card_blade.is_active():
		return
	_card_blade.end()
	card_swing_ended.emit()

## La estela se sigue MUESTREANDO, solo que invisible: de sus muestras salen la tangente del swing y
## el punto de contacto con que se orientan los impactos (`_hit_vfx_aim`, `_vfx_point`).
func _spawn_slash(placement: SlashPlacement, window_time: float, flip := false) -> Node3D:
	if placement.scene == null or _player == null:
		return null
	var vfx := placement.scene.instantiate()
	var arc := vfx as Node3D
	if arc == null:
		vfx.queue_free()
		return null
	if "sweep_time" in vfx and window_time > 0.0:
		vfx.set("sweep_time", window_time * placement.sweep_scale)
	var local := Transform3D(Basis.from_euler(placement.rotation_degrees * (PI / 180.0)),
			placement.offset)
	local = local.scaled_local(Vector3(-1.0 if placement.mirror != flip else 1.0, 1.0, 1.0) * placement.scale)
	if placement.follow_player:
		_player.add_child(arc)
		arc.transform = local
	else:
		_player.get_parent().add_child(arc)
		arc.global_transform = _player.global_transform * local
	return arc

func end_vertical_window() -> void:
	_vertical_window_id += 1
	if _active_vertical_hitbox != null:
		_active_vertical_hitbox.end_swing()
		_active_vertical_hitbox = null
		stop_trail()

## Prende la estela de la hoja. Es público y no inline en begin_damage_window porque el arco NO le
## pertenece a una ruta: la hoja, el hitbox vertical del launcher y el hitbox propio del dash cargado
## son tres ventanas de daño distintas, y las tres dibujan el mismo swing. Cuando esto vivía dentro
## de begin_damage_window, el Y cargado terrestre y el X cargado salían SIN estela — no porque nadie
## la apagara, sino porque nunca pasan por ahí.
##
## El color se pone ANTES de emit(): emit() limpia la cinta y arranca a muestrear, así que tintar
## después dejaría la primera muestra con el color del golpe anterior.
func emit_trail() -> void:
	if _trail == null:
		return
	# Un swing nuevo se hace dueño del arco: un stop que quedó diferido por el Mover de un golpe
	# anterior ya no manda sobre esta cinta, o el cierre de aquel recorrido la apagaría antes de
	# tiempo.
	_trail_waits_for_mover = false
	_trail.set_meter(_swing_paid_meter)
	_trail.emit()
	_begin_swing_slash()

## Corta el muestreo. stop() y no un borrado: la cola que ya se dibujó se desvanece sola por su
## lifetime, así un golpe interrumpido no hace desaparecer el arco de golpe.
##
## Se DIFIERE mientras un Mover con `maintain_animation` sostenga la pose: ese golpe sigue vivo
## visualmente mucho después de que cierre su ventana de daño (el plunge son 0.3 s de tramo sobre
## ~2 s de caída), y como los markers cuelgan del hueso la hoja sigue barriendo mundo todo el viaje.
## Cortar acá dejaba la espada congelada en pleno swing y sin arco. Lo cierra el fin del recorrido.
func stop_trail() -> void:
	# La hoja deja la carta con la ventana: el recorrido de un Mover no la sostiene, eso era la pose
	# congelada del clip.
	_end_card_swing()
	if _trail == null:
		return
	if _player != null and _player.mover.maintains_animation():
		_trail_waits_for_mover = true
		return
	_trail_waits_for_mover = false
	_trail.stop()

## Apaga la estela que `stop_trail` dejó viva: el recorrido cerró, así que el AnimationController ya
## descongeló el esqueleto y el golpe dejó de estar en pantalla.
func _stop_trail_after_mover() -> void:
	if not _trail_waits_for_mover:
		return
	_trail_waits_for_mover = false
	if _trail != null:
		_trail.stop()

## Arma el arco del Player, pero solo lo cobra si esta ventana conecto contra un enemigo empujable.
## Asi un swing al aire no activa el arco, y la direccion queda congelada durante el retraso.
func arm_player_pusher(mover_settings: MoverSettings, delay: float) -> void:
	if mover_settings == null or mover_settings.pusher == null:
		return
	var direction := mover_settings.aimed_direction
	if direction.length_squared() < 0.0001:
		direction = mover_settings.direction_vector(_player.forward())
	if direction.length_squared() < 0.0001:
		return
	var id := _routine_id
	await wait_seconds(delay)
	if not is_routine_current(id):
		return
	_armed_player_pusher = mover_settings.pusher
	_armed_player_pusher_direction = direction
	_armed_player_pusher_window_id = _window_id
	_try_trigger_player_pusher()

## Cobra el Pusher una sola vez si este golpe de verdad toco un receptor que admite Push.
func _try_trigger_player_pusher() -> void:
	if _armed_player_pusher == null or _armed_player_pusher_window_id != _window_id:
		return
	for hurtbox in _window_hits:
		if not is_instance_valid(hurtbox):
			continue
		var target: Node = hurtbox.owner_node
		if not is_instance_valid(target) or not target.has_method("push"):
			continue
		var settings := _armed_player_pusher
		var direction := _armed_player_pusher_direction
		_armed_player_pusher = null
		_armed_player_pusher_direction = Vector3.ZERO
		_armed_player_pusher_window_id = -1
		_player.request_pusher(settings, direction)
		return

func arm_player_hit_travel(settings: MoverSettings) -> void:
	_armed_player_hit_travel = settings

## Cobra el empujoncito de impacto una sola vez por paso, solo en el aire: es un golpe aereo que
## sube un poco al Player, no un salto desde el piso.
func _try_trigger_player_hit_travel() -> void:
	if _armed_player_hit_travel == null or _player == null or _player.is_on_floor():
		return
	var settings := _armed_player_hit_travel
	_armed_player_hit_travel = null
	_player.request_mover(settings)

## Reacción común a cualquier golpe conectado del arma (hoja, disco, vertical, dash
## cargado): air-hit-stall + meter + progresión de kills.
func register_weapon_hit(hurtbox: Hurtbox, died: bool, cuts_air_momentum := true,
		triggers_player_float := true, hit_stun: StunSettings = null) -> void:
	_window_connected = true
	var sfx_source: Node = self
	if hurtbox != null and hurtbox.is_inside_tree():
		sfx_source = hurtbox
	Sfx.play(sfx_source, Sfx.Event.HIT)
	# Conectar en el aire contra algo que lo dispara ralentiza la caída del jugador, y (si el golpe
	# es normal) le come momentum horizontal. Los cargados pasan cuts_air_momentum = false; cada
	# ruta puede desactivar triggers_player_float si ya tiene un Mover/Floater propio.
	if triggers_player_float and hurtbox.triggers_air_hit_stall:
		_register_air_hit_float(cuts_air_momentum)
	if _player != null:
		_player.mover.mark_owner_landed_hit()
	var meter := _player.meter
	if meter != null and not _swing_paid_meter:
		var meter_gain := hit_stun.meter_gain_on_hit if hit_stun != null else 0.0
		meter.gain_on_hit(meter_gain)
	if died:
		reward_kill(_swing_paid_meter)

## Lo que paga matar con esta arma: meter por kill (solo si el gesto no costo barra), reset aereo y
## progresion. Publico porque el Finisher lo cobra AL LIBERAR la muerte, no en el golpe que dejo al
## enemigo en 0 — ahi `paid` es el del gesto que lo retuvo, no el del que este corriendo ahora.
func reward_kill(paid: bool) -> void:
	if _player.meter != null and not paid:
		_player.meter.gain_on_kill(tuning.meter_gain_on_kill)
	if _player.is_airborne():
		_player.apply_air_kill_reset()
	on_kill()

## El gesto en curso es un Finisher: cargado, sweet spot o RT (el mismo trio que
## `is_empowered_hit`) y todavia vivo. Un golpe de un Finisher no mata hasta que el gesto termine.
func is_finisher_gesture() -> bool:
	return tuning.finisher_enabled and is_empowered_hit() and is_gesture_running()

## Queda algo del gesto de la rutina actual en pantalla: la cadena, una ventana de daño (hoja o
## vertical), un recorrido del Player o un move propio del arma. Cuando todo eso cerro, el gesto
## termino. No mira el id de rutina: eso lo compara quien pregunta (PlayerFinisher).
func is_gesture_running() -> bool:
	if _player == null:
		return false
	return is_chain_playing() or (_blade_hitbox != null and _blade_hitbox.monitoring) \
			or _active_vertical_hitbox != null \
			or is_charged_move_active() or directional_special_is_active() \
			or _player.mover.is_moving() or _player.dash.is_dashing

func _register_air_hit_float(cuts_momentum: bool) -> void:
	if _player.is_on_floor():
		return
	if cuts_momentum:
		_player.bump_velocity *= clampf(tuning.air_hit_momentum_keep, 0.0, 1.0)
		_player.locomotion.scale_air_velocity(tuning.air_hit_momentum_keep)
	var f := tuning.air_hit_player_floater
	if f == null:
		return
	_player.request_float(f.duration, f.fall_scale)

## Hay un move CARGADO en curso sobre este hitbox. Lo usa el corte de momentum aéreo para dejar
## pasar los cargados (que mueven al jugador a propósito). Cada arma lo sobreescribe con su flag;
## los hitbox exclusivos de un cargado no necesitan esto: llaman register_weapon_hit con false.
func is_charged_move_active() -> bool:
	return false

## Los tres ejes por los que un golpe del Player sale potenciado, y por los que su push sacude mas
## (ver AttackGlue.is_empowered_hit):
##   `_swing_paid_meter`  el gesto costo barra (cargados).
##   `sweet_spot`         se solto dentro de la ventana perfecta.
##   `_movement.with_meter()`  el eje RT de los taps. Se lee del movimiento y no del input porque el
##                        push puede cobrarse despues de que el jugador solto el gatillo.
## Van con OR y no suman entre si: son un unico escalon "este golpe vale mas", no una escala.
##
## El RT se pregunta contra `is_current()`: el flag del movimiento sobrevive al gesto que lo armo, y
## sin atarlo a la rutina viva un tap normal disparado despues de uno con RT heredaria el potenciado.
func is_empowered_hit() -> bool:
	return _swing_paid_meter or sweet_spot \
			or (_movement != null and _movement.is_current() and _movement.with_meter())

func _on_hit(hurtbox: Hurtbox, died: bool, source_hitbox: Hitbox) -> void:
	# window_hits/armed_push/mark_step_hit/Mover ON_HIT: compartido con MeleeAttack, ver
	# AttackGlue.register_step_hit. Lo de aca abajo es exclusivo del Player.
	register_step_hit(hurtbox)
	ComboTracker.register_hit()
	_register_meter_boost(_meter_boost_action())
	_try_trigger_player_pusher()
	register_weapon_hit(hurtbox, died, not is_charged_move_active(), true, source_hitbox.stun)
	# Despues del air-hit-stall: el Mover del empujoncito cancela ese float y deja el suyo al terminar.
	_try_trigger_player_hit_travel()
	_spawn_hit_vfx(hurtbox)
	_request_hit_slow()
	_request_hitstop(hurtbox, _player.tuning.hitstop_hit_frames if _player != null else 0)
	# Conecto adentro del anticipo del push: su hitstop arranca YA, lo mas temprano posible.
	if is_in_push_lead():
		_request_push_lead_hitstop(hurtbox)
	# La sacudida es feedback del golpe, igual que el VFX de impacto: va acá y no en
	# AttackGlue.register_step_hit para que solo sacuda lo que golpea el PLAYER.
	CameraRig.request_shake(self, CameraRig.ShakeSource.ATTACK_HIT)

## Pide el frenon de la animacion del swing, una vez por ventana de daño. Es feedback puro, como el
## VFX: solo toca la capa de animacion, no el reloj del ataque.
func _request_hit_slow() -> void:
	if not tuning.hit_slow_enabled or _hit_slow_window_id == current_window_id():
		return
	_hit_slow_window_id = current_window_id()
	var min_speed := tuning.hit_slow_empowered_speed if is_empowered_hit() else tuning.hit_slow_speed
	visual_hit_slow.emit(min_speed, tuning.hit_slow_hold, tuning.hit_slow_recover)

## Congela el juego unos frames al conectar con un ENEMIGO: una pared o un objeto no frenan. Los
## frames viven en PlayerTuning y no en el arma: el hitstop es del jugador, igual para todas.
func _request_hitstop(hurtbox: Hurtbox, frames: int) -> void:
	if frames <= 0 or not (hurtbox.owner_node is EnemyBase):
		return
	GameManager.hit_stop(frames / 60.0, _player.tuning.hitstop_curve)

func _push_hitstop_lead_seconds() -> float:
	return _push_hitstop_frames(_player.tuning.hitstop_push_before_frames) / 60.0 if _player != null else 0.0

## Frames de hitstop del push (los de PlayerTuning) escalados por el boton del golpe. La Espada
## duplica los de la Y (`heavy_push_hitstop_scale`).
func _push_hitstop_frames(frames: int) -> int:
	return roundi(frames * _push_hitstop_scale())

## Multiplicador del hitstop del push del golpe en curso. 1 = el de PlayerTuning tal cual.
func _push_hitstop_scale() -> float:
	return 1.0

## El push programado sale en unos frames: congela YA por cada enemigo golpeado que va a salir
## empujado. Uno que no quebro poise no sale, y frenar por el seria un push que nunca ocurre.
func _on_push_lead_started() -> void:
	for hurtbox in _window_hits:
		if is_instance_valid(hurtbox):
			_request_push_lead_hitstop(hurtbox)

## Hitstop del push que arranca ANTES del empujon: dura lo que falta para que salga mas los frames
## de despues. GameManager descarta el pedido si ya hay uno que termina mas tarde.
func _request_push_lead_hitstop(hurtbox: Hurtbox) -> void:
	var enemy := hurtbox.owner_node as EnemyBase
	if _player == null or enemy == null or not enemy.can_be_pushed():
		return
	var until_push := maxf(0.0, (_push_lead_ends_usec - Time.get_ticks_usec()) / 1000000.0)
	GameManager.hit_stop(until_push + _push_hitstop_frames(_player.tuning.hitstop_push_after_frames) / 60.0,
			_player.tuning.hitstop_curve)

## El impacto del golpe, con el escalon visual del golpe potenciado encima.
##
## Un golpe que costo barra, que salio con RT o que acerto el sweet spot ya pega y empuja mas, pero
## se veia idéntico a un tap suelto: el unico feedback de haber gastado el recurso era el numero. El
## escalon es el MISMO trio que decide el daño (`is_empowered_hit`), asi que no agrega una regla que
## el jugador tenga que aprender aparte — es la traduccion visual de la que ya existe.
##
## Va por `apply_look` y no por escenas separadas porque es LA MISMA lectura (un corte), mas caliente
## y mas grande. Dos escenas obligarian a tunear el tajo dos veces y se desincronizarian al primer
## cambio de forma.
func _spawn_hit_vfx(hurtbox: Hurtbox) -> void:
	var empowered := tuning.hit_vfx_empowered_enabled and is_empowered_hit()
	# El escalon NO escala el efecto: `scale` es uniforme y engorda el grosor del filo junto con el
	# largo, y un tajo gordo lee como una mancha en vez de como un corte mas fuerte. Se estira solo el
	# LARGO, con el filo igual de fino que en un tap.
	VfxInjector.spawn_impact(tuning.hit_vfx_scene, _hit_vfx_host(hurtbox), _hit_vfx_point(hurtbox),
			tuning.hit_vfx_scale, empowered, tuning.hit_vfx_empowered_tint,
			tuning.hit_vfx_empowered_fringe, tuning.hit_vfx_empowered_brightness, _hit_vfx_aim(),
			1.0, tuning.hit_vfx_empowered_length if empowered else 1.0)

## Alimenta el Meter Boost con este golpe, UNA VEZ POR GESTO: la ventana de daño ya cobrada se
## recuerda, así un swing que toca a tres enemigos suma una sola vez en vez de tres.
##
## La identidad tiene cuatro partes, y cada una tapa un agujero distinto:
##
##   ARMA     el `kind` solo se repite entre armas (`charged_x` existe en Espada Y en Mazo): sin el
##            prefijo, cambiar de arma no contaría como variedad.
##   KIND     el gesto (`charged_x`, `tap_forward_y`, `air`...).
##   VARIANTE qué golpe de la cadena es y si salió por la rama "espera". Sin esto, los tres golpes
##            de un combo eran EL MISMO gesto: completar el combo se castigaba como machacar, y
##            `X espera X X` no se distinguía de `X X X`.
##   TIER     hace que el RT de un tap y el tap pelado sean gestos distintos — el mismo criterio
##            que ya usa `note_attack_started`.
func _register_meter_boost(tier: PlayerMeterBoost.Action) -> void:
	if _player == null or _player.meter_boost == null:
		return
	if current_window_id() == _boost_scored_window_id:
		return
	_boost_scored_window_id = current_window_id()
	var identity := StringName("%s:%s:%s:%d" % [name, current_kind(), current_variant(), tier])
	_player.meter_boost.register_hit(identity, tier)

## Parry y deflect también alimentan el boost, en el mismo escalón que un RT o un cargado: son
## lecturas de la pelea, no botones, y el kit premia leer igual que premia variar.
##
## Los dos llegan por la MISMA señal (`Hitbox.parried`) porque comparten el gancho `try_parry`, así
## que se separan por lo que hay del otro lado: un proyectil es un deflect, cualquier otra cosa es
## un enemigo al que se le contragolpeó en su ventana. Ver [[Stun]] > Parry en la bóveda.
func on_defensive_parry(hurtbox: Hurtbox) -> void:
	_on_parried(hurtbox)

func _on_parried(hurtbox: Hurtbox) -> void:
	var sfx_source: Node = self
	if hurtbox != null and hurtbox.is_inside_tree():
		sfx_source = hurtbox
	Sfx.play(sfx_source, Sfx.Event.PARRY)
	var is_deflect := hurtbox != null and hurtbox.owner_node is Projectile
	_register_meter_boost(PlayerMeterBoost.Action.DEFLECT if is_deflect \
			else PlayerMeterBoost.Action.PARRY)
	GameManager.slow_motion(GameManager.SlowMotionTrigger.DEFLECT if is_deflect \
			else GameManager.SlowMotionTrigger.PARRY)
	# Parry y deflect se sienten igual: VFX del choque, frenado y pulso con foco en el contacto.
	_spawn_parry_vfx(hurtbox)
	if tuning.parry_hitstop_frames > 0:
		GameManager.hit_stop(tuning.parry_hitstop_frames / 60.0, tuning.parry_hitstop_curve)
	GameManager.punch_pulse(tuning.parry_pulse_duration,
			tuning.parry_fov_rise / 100.0, tuning.parry_fov_fall / 100.0,
			tuning.parry_aberration_rise / 100.0, tuning.parry_aberration_fall / 100.0,
			tuning.parry_pulse_falloff, tuning.parry_fov_boost / 100.0,
			tuning.parry_aberration_amount, _parry_vfx_point(hurtbox))

## VFX del contacto del parry (melee y deflect).
##
## Se ancla al MUNDO, no al enemigo (a diferencia del VFX de impacto): un parry es un choque entre
## dos armas que pasa en un punto del espacio, y las dos rebotan desde ahi. Colgado del enemigo, el
## destello se iba con el mientras retrocedia por el stun del parry, o sea que el punto del choque
## —lo unico que el efecto tiene que comunicar— se movia despues de haber chocado.
func _spawn_parry_vfx(hurtbox: Hurtbox) -> void:
	var host := _player.get_parent()
	VfxInjector.spawn_impact(tuning.parry_vfx_scene, host if host != null else _player,
			_parry_vfx_point(hurtbox),
			tuning.parry_vfx_scale, false, Color.WHITE, Color.WHITE, 1.0, _hit_vfx_aim(),
			tuning.parry_vfx_duration_scale)

## Donde CHOCAN las dos armas: punto medio entre la propia hoja (su posicion AHORA, el instante del
## parry) y el arma del enemigo en ese mismo instante (EnemyBase.parry_weapon_point, capturado por
## MeleeAttack ANTES de resetear su mano). A diferencia de _hit_vfx_point -que clampea el efecto
## DENTRO del cuerpo golpeado- esto nace en el choque real, afuera del enemigo.
func _parry_vfx_point(hurtbox: Hurtbox) -> Vector3:
	if hurtbox == null:
		return _player.global_position + Vector3.UP if _player != null else global_position
	var enemy := hurtbox.owner_node
	if enemy != null and enemy.has_method("parry_weapon_point"):
		return (_blade_hitbox.global_position + (enemy.call("parry_weapon_point") as Vector3)) * 0.5
	# Sin arma del otro lado (algo parriable que no es un enemigo melee) queda el contacto de la
	# hoja, pero SIN hundir: el hundido es del VFX de impacto, y con el alto —la Espada lo tiene en
	# 1.0— este fallback mandaba el choque al centro del cuerpo, justo lo que el parry no es.
	return _vfx_point(hurtbox, 0.0)

## Qué tan "caro" fue el gesto que conectó. El orden es el que manda: el sweet spot gana sobre el
## cargado y sobre el RT porque es el de más destreza y el que más debe pagar. Es el mismo trío que
## mira `is_empowered_hit()`, pero separado en tres — ahí alcanzaba con saber si valía más.
func _meter_boost_action() -> PlayerMeterBoost.Action:
	if sweet_spot:
		return PlayerMeterBoost.Action.SWEET_SPOT
	if _swing_paid_meter:
		return PlayerMeterBoost.Action.CHARGED
	if _movement != null and _movement.is_current() and _movement.with_meter():
		return PlayerMeterBoost.Action.RT
	return PlayerMeterBoost.Action.NORMAL

## Estallido del push (AttackGlue._push_target). NACE sobre el enemigo —mismo punto que el VFX de
## impacto, ya resuelto contra su mesh— pero se QUEDA ahi: es lo unico que lo diferencia del de
## impacto, que si cuelga del cuerpo y viaja con el.
##
## Esa diferencia es el efecto entero. El cuerpo sale disparado y el estallido no lo acompaña, asi
## que lo que se ve es al enemigo separandose del punto donde lo agarro el golpe — la marca de
## DONDE arranco el empujon. Colgado del enemigo (como el impacto) el estallido se iria con el y no
## se leeria ningun desplazamiento; anclado lejos del cuerpo, apareceria despegado del golpe.
##
## Encara el ARCO del empujon (ver AttackGlue._push_arc_aim): queda como la puerta por la que el
## enemigo sale, inclinada lo que diga el angulo del push.
##
## Tambien pide el hitstop del push, una vez por frame de fisica igual que el estallido. El push
## programado ya lo pidio antes de salir (ver `_on_push_lead_started`); aca solo entra el que no se
## pudo anticipar —un golpe que conecta con el push ya armado—, con antes + despues de una.
func _spawn_push_vfx(hurtbox: Hurtbox, aim: Vector3) -> void:
	if not is_in_push_lead():
		_request_hitstop(hurtbox, _push_hitstop_frames(_player.tuning.hitstop_push_before_frames \
				+ _player.tuning.hitstop_push_after_frames))
	var host := _player.get_parent()
	VfxInjector.spawn_impact(tuning.push_vfx_scene, host if host != null else _player,
			_push_vfx_point(hurtbox), tuning.push_vfx_scale,
			false, Color.WHITE, Color.WHITE, 1.0, aim)

## Nodo donde CUELGA el impacto: el enemigo golpeado, no la escena. El golpe es algo que le pasa a
## él, asi que tiene que viajar con él — colgado del mundo en una posicion fija, un enemigo que sale
## empujado o lanzado deja el efecto flotando atras, y eso se lee como que aparecio en cualquier
## lado. Fallback al padre del Player para un hurtbox que no sea Node3D (una pared).
func _hit_vfx_host(hurtbox: Hurtbox) -> Node:
	var host := hurtbox.owner_node as Node3D
	return host if host != null else _player.get_parent()

## Nodo opcional del enemigo que fuerza el centro de sus impactos. Sin el —el caso normal— el centro
## sale de la MESH, ver _hit_vfx_bounds.
const HIT_VFX_ORIGIN := "HitVfxOrigin"

## Donde nace el VFX de impacto. Tres referencias, cada una aportando lo que sabe:
##
##   La MESH del enemigo dice donde esta el cuerpo de verdad (no la capsula de fisica, que es un
##   cilindro fijo, ni el hurtbox, que es generoso por feel).
##   La HOJA dice por donde entro el filo (via la estela, la misma fuente que dibuja el arco).
##   `hit_vfx_inset` dice cuanto se hunde el efecto: 0 lo deja donde toco la hoja, 1 lo manda al
##   centro del cuerpo.
##
## El punto de la hoja se RECORTA contra la caja de la mesh antes de nada: un golpe que conecta con
## el borde generoso del hurtbox tiene la hoja lejos del cuerpo, y sin recortar el tajo salia al lado
## del enemigo en vez de encima.
func _hit_vfx_point(hurtbox: Hurtbox) -> Vector3:
	return _vfx_point(hurtbox, tuning.hit_vfx_inset)

## Donde arranca el empujon: el MISMO contacto que el impacto, pero con su propio hundido
## (`push_vfx_inset`, 0 por defecto). El impacto quiere meterse en el cuerpo y el push quiere quedarse
## en la piel, asi que compartir un solo inset dejaba el estallido del push en el centro del enemigo
## en cuanto el arma subia el del impacto — que es justo lo contrario de marcar de donde salio.
func _push_vfx_point(hurtbox: Hurtbox) -> Vector3:
	return _vfx_point(hurtbox, tuning.push_vfx_inset)

## El calculo compartido: contacto de la hoja recortado contra la mesh, hundido `inset` hacia el
## centro. Lo usan el impacto y el push con distinto hundido.
func _vfx_point(hurtbox: Hurtbox, inset: float) -> Vector3:
	var bounds := _hit_vfx_bounds(hurtbox)
	var center := _body_center(hurtbox, bounds)
	var marker := hurtbox.owner_node.get_node_or_null(HIT_VFX_ORIGIN) as Node3D
	if marker != null:
		center = marker.global_position
	if _trail == null:
		return center
	var blade: Vector3 = _trail.closest_point_on_ribbon(center)
	var contact := VfxInjector.clamp_to_bounds(blade, bounds)
	return contact.lerp(center, clampf(inset, 0.0, 1.0))

## La mitad del cuerpo: el centro de la forma del hurtbox. La caja de la mesh no sirve de centro
## porque junta todo lo visible del enemigo —la esfera de debug del rebote, arriba de la cabeza, la
## estiraba hacia arriba—; se sigue usando solo para recortar el contacto. Sin forma, la caja.
func _body_center(hurtbox: Hurtbox, bounds: AABB) -> Vector3:
	for child in hurtbox.get_children():
		var shape := child as CollisionShape3D
		if shape != null and not shape.disabled:
			return shape.global_position
	return bounds.get_center()

## Caja de lo que se VE del enemigo. Vive en VfxInjector porque la onda de corte la necesita igual
## (ver Projectile.hit_vfx_scene): el golpe melee la mide contra la hoja y el proyectil contra su
## propia posicion, pero la referencia del cuerpo es la misma.
func _hit_vfx_bounds(hurtbox: Hurtbox) -> AABB:
	return VfxInjector.visible_bounds(hurtbox.owner_node as Node3D, hurtbox.global_position)

## Hacia donde encara el VFX de impacto (su -Z): la tangente del swing, o sea por donde iba la punta
## al conectar. Vector3.ZERO = el efecto queda sin orientar, que es lo correcto para uno radial (el
## Mazo, que no tiene estela).
##
## El fallback al frente del Player cubre el golpe que conecta en el PRIMER frame de la ventana:
## ahi todavia no hay dos muestras de la punta y no hay tangente que medir. Sin el, ese golpe salia
## con la rotacion que le tocara — es la mitad del "aparece donde quiere".
##
## Con un arco de slash vivo el impacto NO sigue la tangente: se cruza perpendicular a la carta (su
## normal, la Y local del arco), asi el corte y el impacto dibujan una cruz.
func _hit_vfx_aim() -> Vector3:
	if is_instance_valid(_slash_arc):
		return _slash_arc.global_basis.y.normalized()
	if _trail == null:
		return Vector3.ZERO
	var sweep := _trail.sweep_direction()
	if sweep.length_squared() > 0.000001:
		return sweep
	return -_player.global_transform.basis.z

# ---- Progresión ----

func on_kill() -> void:
	kill_count += 1
	if level < tuning.max_level and kill_count >= tuning.kills_to_upgrade * level:
		level += 1

# ---- Sweet spot: reloj visual de la carga ----

## Mueve el aro exterior con el mismo held_time que decide la ventana real. `charging` viene del
## InputBuffer y lo apaga al soltar o cancelar, incluso cuando held_duration conserva su ultimo valor.
func set_sweet_spot_charge(held_time: float, charging: bool) -> void:
	if _sweet_spot_indicator == null:
		return
	_sweet_spot_indicator.update_charge(held_time, tuning.sweet_spot_start,
			tuning.sweet_spot_duration, tuning.sweet_spot_indicator_color, charging)

## Apaga el sweet spot que dejo el gesto ANTERIOR. Lo llama PlayerCombat al arrancar cualquier gesto
## nuevo, en el mismo punto donde ya devuelve `_attack_kind` a NORMAL: son la misma decision —este
## gesto arranca limpio— y tenerlas separadas es lo que dejaba el flag pegado.
##
## Pegado significaba que UN sweet spot acertado convertia en potenciados a todos los taps que
## vinieran despues: mas push, VFX de golpe caro, y —lo peor— cada uno puntuando en el escalon
## SWEET_SPOT del Meter Boost, que es el mas alto que hay.
##
## No puede ir en `_on_routine_begin` junto a `_swing_paid_meter`, que es donde uno lo buscaria:
## `arm_sweet_spot` corre ANTES de la rutina del cargado —el arma necesita el flag para cobrar el
## meter con descuento— y ademas los gestos abren otra rutina en el medio con `cancel_routines()`,
## asi que el reset se comeria el flag recien armado.
func clear_sweet_spot() -> void:
	sweet_spot = false

## Marca si el cargado que sale ahora es sweet spot, segun cuanto se sostuvo el press.
## Lo llama PlayerCombat justo antes de hold(): el arma lee `sweet_spot` en su rutina.
## El reloj confirma el timing al soltar (UnidoRevienta o PulsaApaga), aunque el ataque despues
## falle.
##
## Al acertar se congela TODO —Player incluido— salvo el reloj, `sweet_spot_freeze_duration`.
## Devuelve esa pausa en segundos (0 si no hubo): PlayerCombat la espera antes de soltar el cargado.
##
## El pulso de golpe (FOV + aberracion) dura desde la pausa hasta que termina el cargado de `slot`:
## la parte de la pausa que el Player espera quieto + `charged_duration(slot)`.
func arm_sweet_spot(held_time: float, slot: World.Slot) -> float:
	sweet_spot = tuning.in_sweet_spot(held_time)
	set_sweet_spot_charge(held_time, false)
	if _sweet_spot_indicator != null:
		_sweet_spot_indicator.resolve(sweet_spot)
	if not sweet_spot:
		return 0.0
	Sfx.play(self, Sfx.Event.SWEET_SPOT)
	var pause := maxf(tuning.sweet_spot_freeze_duration, 0.0)
	GameManager.punch_pulse(pause * tuning.sweet_spot_release_at + charged_duration(slot),
			tuning.sweet_spot_fov_rise / 100.0, tuning.sweet_spot_fov_fall / 100.0,
			tuning.sweet_spot_aberration_rise / 100.0, tuning.sweet_spot_aberration_fall / 100.0,
			tuning.sweet_spot_pulse_falloff, tuning.sweet_spot_fov_boost / 100.0,
			tuning.sweet_spot_aberration_amount)
	if pause <= 0.0:
		return 0.0
	GameManager.freeze_world(pause, _sweet_spot_indicator)
	return pause

## Segundos que dura el cargado de `slot` si sale ahora, con el `sweet_spot` ya armado. Lo usa el
## pulso del sweet spot para estirarse hasta el final del golpe. 0 = el arma no lo sabe: el pulso
## dura solo la pausa.
func charged_duration(_slot: World.Slot) -> float:
	return 0.0

## El recorrido del Player cerro bien. Es el UNICO punto donde los dos subsistemas se cruzan —el
## Mover lo cierra el movimiento, pero lo que estaba diferido es un paso de la cadena— y por eso el
## cruce vive aca y no dentro de ninguno de los dos.
func _on_player_mover_finished(_reason: int) -> void:
	_stop_trail_after_mover()
	_on_attack_movement_ended()
	if not _movement.consume_travel_completion():
		return
	# AnimationTiming.AFTER_MOVER: el paso difirio su clip y su ventana de dano hasta este momento.
	# Si no difirio nada, esto no hace nada.
	_sequence_runner.run_deferred_step()
	# El hang de salida ya lo detono el propio Mover desde su `float_duration` (ver combat/mover.gd).
	# El proyectil YA NO sale de acá: era la ruta vieja (`AttackMovementProfile.rt_fires_projectile`)
	# que se migró a `AttackStep.fires_projectile`, y convivir con ella disparaba DOS veces cuando el
	# recorrido de un paso cerraba con el perfil del siguiente ya puesto. Ver AttackStep.

## Recorrido abortado (stun, muerte, Mover nuevo, regla del ataque): quema los slots diferidos sin
## cobrarlos. El hang del enemigo NO se toca: sigue vivo mientras dure la rutina del golpe.
func _on_player_mover_cancelled(_reason: int) -> void:
	_stop_trail_after_mover()
	_movement.discard_deferred_travel()
	_sequence_runner.clear_deferred_step()
	_on_attack_movement_ended()

## Hook para que el arma cierre su propio bookkeeping cuando el recorrido del Player termina, sin
## importar si fue exito o cancelacion.
func _on_attack_movement_ended() -> void:
	pass

# ---- Ventana vertical genérica (cono/área que mueve antes de golpear) ----
## Cablea un Hitbox vertical: nunca se parria, mueve al objetivo ANTES del daño
## (about_to_hit) así el golpe ya ve is_airborne = true, y alimenta meter/air-hit-stall
## al conectar (landed → _on_hit). Cada arma llama esto en su setup() para su propio
## hitbox vertical.
func setup_vertical_hitbox(hitbox: Hitbox, deals_damage: bool, stun_settings: StunSettings,
		starts_lying := false) -> void:
	hitbox.source = _player
	hitbox.damage = 1.0 if deals_damage else 0.0
	hitbox.stun = stun_settings
	hitbox.can_be_parried = false
	_vertical_stun = stun_settings
	_vertical_starts_lying = starts_lying
	hitbox.about_to_hit.connect(_on_vertical_about_to_hit)
	hitbox.landed.connect(_on_hit.bind(hitbox))
	hitbox.parried.connect(_on_parried)

## El perfil del Enemy se pide antes del dano para que el Stun vea al objetivo en el aire.
func _on_vertical_about_to_hit(hurtbox: Hurtbox) -> void:
	var target: Node = hurtbox.owner_node
	if _vertical_enemy_mover == null:
		return
	if target is EnemyBase:
		(target as EnemyBase).request_mover(_vertical_enemy_mover, _vertical_stun,
				_vertical_starts_lying, true)
	elif target.has_method("request_mover"):
		target.call("request_mover", _vertical_enemy_mover)

## Ventana vertical desde un AttackMovementProfile: es la forma que usan los ataques migrados, con
## run_vertical_window abajo como mecanismo. Arma el perfil SIN arrancar el recorrido del Player —en
## un launcher ese recorrido sale con el hitbox, tras el delay, no al empezar el golpe— y le entrega
## los dos Movers ya resueltos. El del Enemy se pasa solo si el perfil pidio BEFORE_DAMAGE: es el
## unico momento que esta ventana sabe cobrar (los otros dos los cobran _on_hit y el cierre de la
## ventana de dano). Que el Player se mueva o no sale de que su slot este puesto, no de un bool.
##
## `slash` es la card propia del paso (AttackStep.slash): esta ventana no pasa por
## begin_sequence_step_damage_window, asi que sin esto el launcher caia siempre en la de la tabla.
func run_vertical_window_from_profile(hitbox: Hitbox, profile: AttackMovementProfile,
		routine_id: int, duration: float, delay := 0.05, with_meter := false,
		slash: SlashPlacement = null) -> void:
	_pending_slash = slash
	run_attack_movement(profile, routine_id, with_meter, false)
	var player_mover: MoverSettings = null
	var enemy_mover: MoverSettings = null
	if profile != null and _movement.is_payable(profile, with_meter):
		# El Pusher ya fue armado por run_attack_movement y espera una conexion. Esta ventana
		# vertical no puede pedir ademas su Mover lineal: al abrir cerca del objetivo lo iniciaba,
		# elevaba al Player y luego pisaba/cancelaba el arco del Pusher.
		if profile.player_travel != null and profile.player_travel.pusher == null:
			player_mover = _movement.resolve_player_travel(profile, with_meter)
		enemy_mover = _movement.enemy_travel_before_damage(profile)
	run_vertical_window(hitbox, player_mover, enemy_mover, duration, delay, player_mover != null)

## Ventana de daño vertical con id-guard: espera `delay`, opcionalmente mueve al Player y
## prende el hitbox `duration` segundos. Una ventana nueva invalida la anterior.
func run_vertical_window(hitbox: Hitbox, player_mover: MoverSettings, enemy_mover: MoverSettings,
		duration: float, delay := 0.05, moves_player := true) -> void:
	_vertical_window_id += 1
	var id := _vertical_window_id
	_vertical_player_mover = player_mover
	_vertical_enemy_mover = enemy_mover
	await wait_seconds(delay)
	if id != _vertical_window_id:
		return
	if moves_player and _vertical_player_mover != null:
		_player.request_mover(_vertical_player_mover)
	_active_vertical_hitbox = hitbox
	Sfx.play(self, Sfx.Event.SWING)
	hitbox.begin_swing()
	# El launcher es un swing como cualquier otro: su hitbox es vertical, pero la hoja se mueve y
	# tiene que dejar arco. Sin esto el Y cargado terrestre salía sin estela.
	emit_trail()
	await wait_seconds(duration)
	if id != _vertical_window_id:
		return
	hitbox.end_swing()
	stop_trail()
	if _active_vertical_hitbox == hitbox:
		_active_vertical_hitbox = null

# ---- Helpers ----

## Lo que WeaponBase tiene que soltar al arrancar una rutina nueva: la ventana vertical y el pusher
## propio armado. `begin_routine()` (heredado de AttackGlue) llama este gancho.
func _on_routine_begin() -> void:
	_end_card_swing()
	end_vertical_window()
	_armed_player_pusher = null
	_armed_player_pusher_direction = Vector3.ZERO
	_armed_player_pusher_window_id = -1
	_armed_player_hit_travel = null
	_swing_paid_meter = false
	if _player != null:
		_player.mover.clear_pending_hit_floater()

## El soft orienta al iniciar el ataque, nunca al cancelar una rutina por dodge/stun.
func note_attack_started(kind: StringName, with_meter: bool) -> void:
	super.note_attack_started(kind, with_meter)
	if _player != null:
		_player.lock_on.assist_attack_facing()

## Marca que el gesto en curso ya gastó meter. Es el punto ÚNICO por donde pasa esa declaración: lo
## llama `AttackSequenceRunner.run_attack_sequence` cuando el gesto sale con RT (`with_meter`) o
## cuando pagó barra (`paid_meter`), y también los cargados del Mazo que todavía viven fuera de ese
## runner y lo llaman a mano tras cobrar.
##
## Por eso las siluetas se piden acá y no en `emit_trail()` ni en cada rutina de arma: engancharlas
## al mismo flag que ya pinta la estela de rojo es lo que hace imposible que digan cosas distintas
## sobre el mismo golpe. Cubre RT y cargados de las dos armas sin una línea por gesto — un gesto
## nuevo que cueste barra las hereda solo.
##
## `sweet_spot` ya está resuelto en este punto: `arm_sweet_spot` corre ANTES de la rutina del
## cargado (el arma necesita el flag para cobrar el meter con descuento).
func mark_current_attack_paid_meter() -> void:
	_swing_paid_meter = true
	if _player != null and _player.afterimages != null:
		_player.afterimages.activate(MeshAfterimages.Source.COMBAT, sweet_spot)

## Hay un gesto pagado (RT o cargado) todavia corriendo. `_swing_paid_meter` solo no alcanza: queda
## en true despues de que el gesto termina, hasta la proxima rutina. Lo lee el dash de los golpes
## pagados del Player (MeterDashSmoke).
func is_paid_attack_playing() -> bool:
	return _swing_paid_meter and is_chain_playing()

## Hook de los gestos direccionales que permiten cargar durante su animacion. El arma concreta
## devuelve true hasta que su movimiento actual termina; PlayerCombat retiene el hold mientras tanto.
func directional_special_is_active() -> bool:
	return false

## Limpia el recovery post-cadena del runner para que cancelar (salto, dodge, rebote) habilite
## atacar de inmediato sin esperar `combo_recovery`.
func clear_combo_recovery() -> void:
	if _sequence_runner != null:
		_sequence_runner.clear_combo_recovery()

func _default_tuning() -> WeaponTuning:
	return WeaponTuning.new()

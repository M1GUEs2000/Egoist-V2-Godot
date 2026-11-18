extends Node
## Estado global del juego (ex GameManager.cs). Autoload: GameManager.

enum State { PLAYING, PAUSED, DEAD, TRANSITIONING }
## Que pidio la camara lenta: cada disparador se prende o apaga en GameTuning.
enum SlowMotionTrigger { FINISHER_KILL, PARRY, DEFLECT }

signal state_changed(state: int)
## La camara lenta arranco (true) o termino (false). Un pedido a mitad de otro no la re-emite.
signal slow_motion_changed(active: bool)

const WORLD_FREEZE_EXEMPT_GROUPS: Array[StringName] = [
	&"camera_rig",
	&"camera_output",
]

## preload y no class_name: el analizador del editor no ve clases nuevas desde un autoload hasta
## recargar el proyecto.
const PUNCH_PULSE_FILTER := preload("res://visual/punch_pulse_filter.gd")
## F1: lista de combos de la Espada arriba a la derecha (ver ui/combo_list_overlay.gd).
const COMBO_LIST_OVERLAY := preload("res://ui/combo_list_overlay.gd")
## F2: menu de debug de hurtboxes y golpes (ver ui/hitbox_debug_menu.gd).
const HITBOX_DEBUG_MENU := preload("res://ui/hitbox_debug_menu.gd")
## F3: ajustes de debug persistentes del Player.
const PLAYER_DEBUG_MENU := preload("res://ui/player_debug_menu.gd")
## F6: camara libre para inspeccionar la escena.
const FREE_CAMERA := preload("res://visual/debug_free_camera.gd")
## F4: tipo del dummy para practicar Brazo-link.
const DUMMY_DEBUG_MENU := preload("res://ui/dummy_debug_menu.gd")
## Arena de prueba de ataques enemigos: F9 entra desde cualquier escena y vuelve a la main scene.
const COMBO_ARENA_SCENE := "res://world/levels/arena_combos/arena_combos.tscn"
## Escena de prueba de la IA de enemigos: F10, igual que F9.
const AI_ARENA_SCENE := "res://world/levels/arena_ia/arena_ia.tscn"
## Tecla de depuracion -> escena que alterna con la main scene.
const DEBUG_SCENE_KEYS := {KEY_F9: COMBO_ARENA_SCENE, KEY_F10: AI_ARENA_SCENE}

var state := State.PLAYING
var tuning: GameTuning = preload("res://data/game_tuning.tres")

## Pulso de golpe en curso (World.real_now() de inicio; < 0 = apagado) y su perfil. Ver punch_pulse.
var _pulse_started_at := -1.0
var _pulse_duration := 0.0
var _pulse_fov_rise := 0.0
var _pulse_fov_fall := 0.0
var _pulse_aberration_rise := 0.0
var _pulse_aberration_fall := 0.0
var _pulse_falloff := 1.0
var _pulse_fov_boost := 0.0
var _pulse_aberration := 0.0
## Punto del mundo que la camara centra durante el pulso (INF = ninguno). Ver punch_pulse_look.
var _pulse_focus := Vector3.INF

var _world_freeze_id := 0
var _world_freeze_exempts: Array[Node] = []
var _world_freeze_exempt_process_modes: Array[int] = []

## Camara lenta en curso (World.real_now() de inicio; < 0 = apagada) y su perfil.
var _slow_started_at := -1.0
var _slow_scale := 1.0
var _slow_duration := 0.0
var _slow_ease_out := 0.0

## Hitstop en curso (Time.get_ticks_usec() de inicio; < 0 = apagado), su duracion y su curva.
var _hitstop_started_usec := -1
var _hitstop_duration := 0.0
var _hitstop_curve: Curve

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # debe poder des-pausar el arbol
	set_process(false)
	add_child(SlowMotionFilter.new())
	add_child(PUNCH_PULSE_FILTER.new())
	add_child(COMBO_LIST_OVERLAY.new())
	add_child(HITBOX_DEBUG_MENU.new())
	var player_debug_menu := PLAYER_DEBUG_MENU.new()
	player_debug_menu.name = "PlayerDebugMenu"
	add_child(player_debug_menu)
	var free_camera := FREE_CAMERA.new()
	free_camera.name = "DebugFreeCamera"
	add_child(free_camera)
	player_debug_menu.visibility_toggled.connect(free_camera.set_menu_open)
	add_child(DUMMY_DEBUG_MENU.new())
	state_changed.emit(state)

## F9 / F10: alternan entre su escena de prueba (DEBUG_SCENE_KEYS) y la main scene.
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or not DEBUG_SCENE_KEYS.has(key.keycode):
		return
	var scene: String = DEBUG_SCENE_KEYS[key.keycode]
	var current := get_tree().current_scene
	var in_scene := current != null and current.scene_file_path == scene
	var target: String = ProjectSettings.get_setting("application/run/main_scene") if in_scene \
			else scene
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(target)

## Maneja la camara lenta y el hitstop en tiempo REAL: la escala que ellos mismos ponen no puede
## frenar su reloj.
func _process(_delta: float) -> void:
	if _is_hit_stopping():
		_tick_hit_stop()
	if is_slow_motion():
		_tick_slow_world()
	set_process(is_slow_motion() or _is_hit_stopping())

func _tick_slow_world() -> void:
	var remaining := _slow_duration - (World.real_now() - _slow_started_at)
	if remaining <= 0.0:
		_end_slow_world()
		return
	var scale := _slow_scale
	if remaining < _slow_ease_out:
		var t := 1.0 - remaining / _slow_ease_out
		scale = lerpf(_slow_scale, 1.0, smoothstep(0.0, 1.0, t))
	World.set_time_scale(scale)

## Camara lenta con el perfil de GameTuning, si ese disparador esta prendido.
func slow_motion(trigger: SlowMotionTrigger) -> void:
	var enabled := false
	match trigger:
		SlowMotionTrigger.FINISHER_KILL:
			enabled = tuning.slow_motion_on_finisher_kill
		SlowMotionTrigger.PARRY:
			enabled = tuning.slow_motion_on_parry
		SlowMotionTrigger.DEFLECT:
			enabled = tuning.slow_motion_on_deflect
	if enabled:
		slow_world(tuning.slow_motion_scale, tuning.slow_motion_duration, tuning.slow_motion_ease_out)

## Frena el mundo a `scale` durante `duration` segundos reales; el Player sigue a velocidad normal
## (ver World.now / World.real_now). Los ultimos `ease_out` segundos vuelve a 1 con una rampa suave.
## Un pedido a mitad de otro reinicia la cuenta.
func slow_world(scale: float, duration: float, ease_out := 0.0) -> void:
	if duration <= 0.0 or scale >= 1.0:
		return
	var was_active := is_slow_motion()
	_slow_started_at = World.real_now()
	_slow_scale = maxf(scale, 0.01)
	_slow_duration = duration
	_slow_ease_out = clampf(ease_out, 0.0, duration)
	World.set_time_scale(_slow_scale)
	set_process(true)
	if not was_active:
		slow_motion_changed.emit(true)

func is_slow_motion() -> bool:
	return _slow_started_at >= 0.0

## Cuanto pesa la camara lenta AHORA: 1 a fondo, 0 apagada, y baja siguiendo la rampa de salida. Lo
## leen los efectos que la acompañan (SlowMotionFilter) para irse junto con ella.
func slow_motion_weight() -> float:
	if not is_slow_motion() or _slow_scale >= 1.0:
		return 0.0
	return clampf((1.0 - World.slow_scale()) / (1.0 - _slow_scale), 0.0, 1.0)

## Pulso de golpe en tiempo real durante `duration` segundos. Tiene dos curvas con el mismo reloj,
## en fracciones (0..1) de la duracion: el FOV sube hasta su pico en `fov_rise` y vuelve a cero en
## los `fov_fall` siguientes (exponencial, `falloff`); la aberracion igual con las suyas. Lo leen la
## camara (abre el FOV `fov_boost`, 0.2 = +20%) y PunchPulseFilter (aberracion `aberration`). Con
## `focus`, la camara ademas gira a centrar ese punto con la misma curva que el FOV (en el pico queda
## en el centro exacto) y vuelve con ella. Un pedido a mitad de otro lo reinicia.
func punch_pulse(duration: float, fov_rise: float, fov_fall: float, aberration_rise: float,
		aberration_fall: float, falloff: float, fov_boost: float, aberration: float,
		focus := Vector3.INF) -> void:
	if duration <= 0.0:
		return
	_pulse_focus = focus
	_pulse_started_at = World.real_now()
	_pulse_duration = duration
	_pulse_fov_rise = clampf(fov_rise, 0.0, 1.0)
	_pulse_fov_fall = clampf(fov_fall, 0.0, 1.0 - _pulse_fov_rise)
	_pulse_aberration_rise = clampf(aberration_rise, 0.0, 1.0)
	_pulse_aberration_fall = clampf(aberration_fall, 0.0, 1.0 - _pulse_aberration_rise)
	_pulse_falloff = maxf(falloff, 0.1)
	_pulse_fov_boost = fov_boost
	_pulse_aberration = aberration

## Multiplicador del FOV que pide el pulso en este momento (1 = sin pulso).
func punch_pulse_fov_scale() -> float:
	return 1.0 + _pulse_fov_boost * _punch_pulse_weight(_pulse_fov_rise, _pulse_fov_fall)

## A donde tiene que mirar una camara que normalmente mira `look_point`: hacia el foco del pulso,
## con el peso de la curva del FOV. Sin foco o sin pulso devuelve `look_point` tal cual.
func punch_pulse_look(look_point: Vector3) -> Vector3:
	if is_inf(_pulse_focus.x):
		return look_point
	var weight := _punch_pulse_weight(_pulse_fov_rise, _pulse_fov_fall)
	if weight <= 0.0:
		return look_point
	return look_point.lerp(_pulse_focus, weight)

## Aberracion cromatica que pide el pulso en este momento (0 = sin pulso).
func punch_pulse_aberration() -> float:
	return _pulse_aberration * _punch_pulse_weight(_pulse_aberration_rise, _pulse_aberration_fall)

## Cuanto pesa AHORA una curva del pulso que sube en la fraccion `rise` y baja en los `fall`
## siguientes: 0 apagado, 1 en el pico.
func _punch_pulse_weight(rise: float, fall: float) -> float:
	if _pulse_started_at < 0.0:
		return 0.0
	var x := (World.real_now() - _pulse_started_at) / _pulse_duration
	if x >= 1.0:
		_pulse_started_at = -1.0
		return 0.0
	if x < rise:
		var r := x / rise
		return 1.0 - (1.0 - r) * (1.0 - r)
	if x >= rise + fall:
		return 0.0
	# Caida exponencial normalizada: 1 en el pico, 0 justo al terminar la vuelta.
	var u := (x - rise) / fall
	var floor_value := exp(-_pulse_falloff)
	return (exp(-_pulse_falloff * u) - floor_value) / (1.0 - floor_value)

func _end_slow_world() -> void:
	_slow_started_at = -1.0
	World.set_time_scale(1.0)
	set_process(_is_hit_stopping())
	slow_motion_changed.emit(false)

## Hitstop: frena el juego ENTERO, Player incluido, durante `duration` segundos reales. La velocidad
## sigue `curve` (x = 0..1 del hitstop, y = escala de tiempo: 0 quieto, 1 normal), asi que arranca
## frenado y vuelve a velocidad normal con la forma que diga la curva. Sin curva, quieto todo el rato.
##
## No pausa el arbol: los `_input` siguen llegando y el InputBuffer los guarda con el reloj del
## Player frenado, asi que lo que se aprieta durante el hitstop sale apenas termina.
## Un pedido que terminaria ANTES que el hitstop en curso se descarta (push sobre golpe).
func hit_stop(duration: float, curve: Curve) -> void:
	if duration <= 0.0 or state != State.PLAYING:
		return
	var now_usec := Time.get_ticks_usec()
	if _is_hit_stopping() and duration <= _hitstop_duration - (now_usec - _hitstop_started_usec) / 1000000.0:
		return
	_hitstop_started_usec = now_usec
	_hitstop_duration = duration
	_hitstop_curve = curve
	World.set_hitstop_scale(_hitstop_scale_at(0.0))
	set_process(true)

func _is_hit_stopping() -> bool:
	return _hitstop_started_usec >= 0

func _tick_hit_stop() -> void:
	var t := (Time.get_ticks_usec() - _hitstop_started_usec) / 1000000.0 / _hitstop_duration
	if t >= 1.0:
		_hitstop_started_usec = -1
		World.set_hitstop_scale(1.0)
		return
	World.set_hitstop_scale(_hitstop_scale_at(t))

func _hitstop_scale_at(t: float) -> float:
	if _hitstop_curve == null:
		return 0.0
	return clampf(_hitstop_curve.sample_baked(t), 0.0, 1.0)

func set_state(new_state: State) -> void:
	if state == new_state:
		return
	_world_freeze_id += 1
	_restore_world_freeze_exempts()
	state = new_state
	get_tree().paused = new_state == State.PAUSED
	# Al salir de la pausa la fisica se prende de nuevo: sin esto el mundo quedaba quieto al reanudar.
	PhysicsServer3D.set_active(new_state != State.PAUSED)
	state_changed.emit(state)

## Congela el mundo durante tiempo real salvo `exempt` y la salida completa de camara. La fisica 3D
## sigue activa para que el Player pueda moverse y chocar contra el mundo congelado. El timer ignora
## la pausa y Engine.time_scale.
func freeze_world(duration: float, exempt: Node = null) -> void:
	if duration <= 0.0 or state != State.PLAYING:
		return
	_world_freeze_id += 1
	_restore_world_freeze_exempts()
	_add_world_freeze_exempt(exempt)
	for group: StringName in WORLD_FREEZE_EXEMPT_GROUPS:
		for node: Node in get_tree().get_nodes_in_group(group):
			_add_world_freeze_exempt(node)
	var freeze_id := _world_freeze_id
	var tree := get_tree()
	tree.paused = true
	PhysicsServer3D.set_active(true)
	tree.create_timer(duration, true, false, true).timeout.connect(
			_finish_world_freeze.bind(freeze_id))

## Suelta `node` de un freeze_world en curso (vuelve a procesar mientras el resto sigue quieto). Sin
## freeze activo no hace nada: el process_mode se restaura solo al terminar el freeze.
func exempt_from_world_freeze(node: Node) -> void:
	if _world_freeze_exempts.is_empty() or state != State.PLAYING:
		return
	_add_world_freeze_exempt(node)

func _finish_world_freeze(freeze_id: int) -> void:
	if freeze_id != _world_freeze_id:
		return
	_restore_world_freeze_exempts()
	if state == State.PLAYING:
		get_tree().paused = false

func _add_world_freeze_exempt(node: Node) -> void:
	if not is_instance_valid(node) or _world_freeze_exempts.has(node):
		return
	_world_freeze_exempts.append(node)
	_world_freeze_exempt_process_modes.append(node.process_mode)
	node.process_mode = Node.PROCESS_MODE_ALWAYS

func _restore_world_freeze_exempts() -> void:
	for index: int in _world_freeze_exempts.size():
		var node := _world_freeze_exempts[index]
		if is_instance_valid(node):
			node.process_mode = _world_freeze_exempt_process_modes[index] as Node.ProcessMode
	_world_freeze_exempts.clear()
	_world_freeze_exempt_process_modes.clear()

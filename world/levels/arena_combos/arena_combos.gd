extends Node3D
## Arena de prueba de ataques enemigos (ver boveda: Arena de Combos). El Player es el dummy: queda
## sin control y con vida infinita, asi recibe los golpes con sus reacciones reales (stun, juggle,
## push, jalon del agarre). El enemigo elegido aparece a la distancia del HUD mirandolo y ejecuta el
## ataque elegido; al terminar, los dos vuelven a su punto (el enemigo se reinstancia, asi no arrastra
## poise, stun ni cooldowns).
##
## Forzar un ataque no toca el codigo del enemigo: la arena reconfigura SU instancia (opciones del
## MeleeAttack copiadas y sin banda de distancia, rango del RangedAttack/SlamAttack abierto) y le apaga el arbol
## de LimboAI. Se corre sola (F6) o con F9 desde el juego (GameManager).

enum Mode { ONCE, REPEAT, FREE }
enum AttackKind { COMBO, OPTION, RANGED, SLAM }

## Escenas de enemigo elegibles en el HUD.
@export var enemy_scenes: Array[PackedScene] = []
## Distancia inicial del enemigo al Player, en metros (centro a centro, en el plano).
@export var default_distance := 4.0
## Tope del slider de distancia, en metros.
@export var max_distance := 16.0
## Radio de la zona del Player: si sale de ella sin un ataque en curso, vuelve a su punto.
@export var zone_radius := 3.0
## Pausa tras cada ataque antes de resetear, para ver como quedo todo (segundos reales).
@export var settle_time := 0.8
## Espera tras aparecer el enemigo antes de atacar: deja que toque el piso (segundos).
@export var spawn_settle_time := 0.3
## Tope de espera de un ataque que no termina (segundos).
@export var attack_timeout := 8.0
## Con el dummy en movimiento: cuanto se aleja de su punto (de costado) antes de dar la vuelta.
@export var walk_extent := 2.0
## A/D desplazan la camara de costado a esta velocidad (m/s, tiempo real: la camara lenta no la frena).
@export var camera_pan_speed := 10.0

const NO_LIMIT := 9999.0
## Id del item "Todos en orden" del selector de ataque (OptionButton toma -1 como "autoasignar").
const ALL_ATTACKS_ID := 1000
## Cada cuanto (s) se repasa la escena buscando hitboxes nuevas con "Ver hitboxes" prendido.
const HITBOX_RESCAN := 0.2
const PLAYER_HEALTH := 100000.0
const TIME_SCALES: Array[float] = [1.0, 0.5, 0.25]
## Ids del selector Dummy (0 = Quieto).
const DUMMY_WALK := 1
const DUMMY_JUMP := 2
## Metros a su punto a los que el enemigo que vuelve de un esquive se da por llegado.
const ENEMY_HOME_TOLERANCE := 0.3
## Items del selector "Esquive" (el id es el indice). Cada uno pisa knobs `evade_leap_*` de la
## instancia; -1 o [] = el valor de su escena. `leap`: evade_leap_chance. `routes`: los pesos
## [ataca, empujon y ataca, empujon y cae]. `projectile`: evade_leap_projectile_chance (1 proyectil,
## 0 dash). `needs`: el item se apaga si el enemigo no tiene ese ataque.
const EVADE_KINDS := [
	{label = "Su escena", leap = -1.0, routes = [], projectile = -1.0, needs = ""},
	{label = "Normal: salto corto atras", leap = 0.0, routes = [], projectile = -1.0, needs = ""},
	{label = "Salta: ruta y ataque al azar", leap = 1.0, routes = [], projectile = -1.0, needs = ""},
	{label = "Salta y ataca: proyectil", leap = 1.0, routes = [1.0, 0.0, 0.0], projectile = 1.0,
			needs = "ranged"},
	{label = "Salta y ataca: dash", leap = 1.0, routes = [1.0, 0.0, 0.0], projectile = 0.0,
			needs = "dash"},
	{label = "Salta, empujon y ataca: proyectil", leap = 1.0, routes = [0.0, 1.0, 0.0],
			projectile = 1.0, needs = "ranged"},
	{label = "Salta, empujon y ataca: dash", leap = 1.0, routes = [0.0, 1.0, 0.0], projectile = 0.0,
			needs = "dash"},
	{label = "Salta, empujon y cae (no ataca)", leap = 1.0, routes = [0.0, 0.0, 1.0],
			projectile = -1.0, needs = ""},
]
## Knobs de GroundedEnemy que pisa el selector "Esquive" (se guardan los de su escena al nacer).
const EVADE_KNOBS: Array[StringName] = [&"evade_leap_chance", &"evade_leap_attack_weight",
		&"evade_leap_airdash_attack_weight", &"evade_leap_airdash_fall_weight",
		&"evade_leap_projectile_chance"]

var _enemy: GroundedEnemy
var _entries: Array[Dictionary] = []
var _run_id := 0
var _attack_running := false
var _walk_sign := 1.0
## Instante real en que el modo Saltando suelta el boton de salto (-1 = no lo tiene apretado).
var _dummy_jump_release_at := -1.0
var _show_hitboxes := false
var _hitbox_rescan_left := 0.0
## Eventos de A/D sacados de move_left/move_right mientras la arena vive (se devuelven al salir).
var _freed_key_events: Dictionary = {}
## FOV de la camara fija de la escena; el pulso de golpe (GameManager.punch_pulse) lo abre.
var _base_fov := 75.0
## Orientacion fija de la camara; el pulso con foco la gira un rato y vuelve a esta.
var _base_basis := Basis.IDENTITY
var _hits := 0
var _damage := 0.0

var _enemy_select: OptionButton
var _attack_select: OptionButton
var _mode_select: OptionButton
var _dummy_select: OptionButton
var _time_select: OptionButton
var _distance_slider: HSlider
var _distance_label: Label
var _log: Label
## CheckBox "Esquive": el enemigo esquiva cada ataque del Player (`GroundedEnemy.evade_reactive`).
var _evade_on := false
## El enemigo actual tiene su arbol de LimboAI corriendo (modo Libre).
var _enemy_ai_on := false
## Esquivo y todavia no volvio a su punto (ver `_tick_enemy_return`).
var _enemy_returning := false
var _evade_kind_select: OptionButton
## Tipo de esquive elegido por enemigo del selector (indice -> id de EVADE_KINDS); sin entrada, el
## de su escena.
var _evade_kind_by_enemy: Dictionary = {}
## Valores de EVADE_KNOBS con que vino de su escena el enemigo actual.
var _scene_evade_knobs: Dictionary = {}

@onready var _player: Player = $Player
@onready var _enemies: Node3D = $Enemies

func _ready() -> void:
	_disable_player_input(_player)
	_free_camera_keys()
	_base_fov = $Camera3D.fov
	_base_basis = $Camera3D.global_basis
	_player.health.set_max(PLAYER_HEALTH)
	_player.health.damaged.connect(_on_player_damaged)
	_apply_hitbox_debug(_player)
	_connect_parry_log()
	# El disco de la escena mide 3 m de radio: escalarlo al knob para que dibuje la zona real.
	var zone_scale := zone_radius / 3.0
	$PlayerSpawn/Zone.scale = Vector3(zone_scale, 1.0, zone_scale)
	_build_hud()

func _exit_tree() -> void:
	Engine.time_scale = 1.0
	_release_walk()
	_restore_camera_keys()

func _process(delta: float) -> void:
	_tick_camera_pan(delta)
	# Sin CameraRig nadie le aplica el pulso de golpe (parry, sweet spot): se aplica aca igual, el FOV
	# y el giro hacia su foco. El punto de mira base esta sobre el eje de la camara, a 10 m.
	var camera := $Camera3D as Camera3D
	camera.fov = _base_fov * GameManager.punch_pulse_fov_scale()
	var base_look := camera.global_position - _base_basis.z * 10.0
	var look := GameManager.punch_pulse_look(base_look)
	if look.is_equal_approx(base_look):
		camera.global_basis = _base_basis
	else:
		camera.look_at(look, Vector3.UP)

func _physics_process(delta: float) -> void:
	# Con el arbol apagado nadie avanza el lunge ni encara entre golpes: lo hace el arbol en
	# ATTACK_MELEE (`limbo_keep_attack_state`), asi que la arena lo llama igual que el.
	if _attack_running and is_instance_valid(_enemy):
		_enemy.limbo_keep_attack_state(delta)
	# Lo mismo con el esquive: la ventana agendada por el telegraph la ejecuta la hoja
	# `limbo_evade_window` del arbol; con el arbol apagado la corre la arena.
	if _evade_on and not _enemy_ai_on and is_instance_valid(_enemy):
		if not _enemy.limbo_evade_window(delta):
			_tick_enemy_return(delta)
	_tick_hitbox_rescan(delta)
	_tick_dummy_walk()
	# En modo libre no hay `_attack_running`: no resetear a mitad de un juggle o de un push.
	var mid_combo := _attack_running or _player.is_stunned() or _player.is_airborne()
	if _player_fell() or (not mid_combo and _player_left_zone()):
		_player.return_to_spawn()

# ---- Ejecucion ----

func _start() -> void:
	_run_id += 1
	var run_id := _run_id
	var mode: int = _mode_select.get_selected_id()
	if mode == Mode.FREE:
		_log_line("Libre: el enemigo usa su IA.")
		_respawn_enemy(true)
		return
	var picked := _picked_entries()
	if picked.is_empty():
		_log_line("Este enemigo no tiene ataques.")
		return
	while run_id == _run_id:
		for entry in picked:
			if run_id != _run_id:
				return
			await _run_entry(entry, run_id)
		if mode != Mode.REPEAT:
			break
	if run_id == _run_id:
		_log_line("Listo.")

func _stop() -> void:
	_run_id += 1
	_attack_running = false
	_player.return_to_spawn()
	_respawn_enemy(false)
	_log_line("Detenido.")

func _run_entry(entry: Dictionary, run_id: int) -> void:
	_respawn_enemy(false)
	_player.return_to_spawn()
	await get_tree().create_timer(spawn_settle_time).timeout
	if run_id != _run_id or not is_instance_valid(_enemy):
		return
	var attack: Node = _force_entry(entry)
	_hits = 0
	_damage = 0.0
	if attack == null or not attack.call("try_attack", _player):
		_log_line("%s: no pudo arrancar (¿enemigo en el aire o inactivo?)" % entry.label)
		return
	_attack_running = true
	var started_at := World.real_now()
	await get_tree().physics_frame
	while run_id == _run_id and World.real_now() - started_at < attack_timeout:
		if not _is_busy(attack):
			break
		await get_tree().physics_frame
	_attack_running = false
	if run_id != _run_id:
		return
	_log_line("%s: %d golpes, %.0f de dano" % [entry.label, _hits, _damage])
	await get_tree().create_timer(settle_time, true, false, true).timeout

## El ataque sigue mientras el arma ataca o mientras alguno de los dos sigue en el aire o stuneado:
## el reset espera a que el combo (y su caida) termine.
func _is_busy(attack: Node) -> bool:
	if not is_instance_valid(_enemy) or not is_instance_valid(attack):
		return false
	if attack.get("is_attacking") == true:
		return true
	# Un RangedAttack deja de atacar al disparar: el tiro (y su hold del agarre) sigue en vuelo.
	for area in find_children("*", "Area3D", true, false):
		if area is Projectile:
			return true
	# Con el dummy saltando, su aire es del modo y no del ataque: si no, el reset no llega nunca.
	var player_airborne := _player.is_airborne() and not _dummy_jumps()
	return _enemy.is_airborne() or player_airborne or _player.is_stunned()

## Deja a la instancia viva con UN solo ataque posible y sin banda de distancia. Devuelve el nodo
## de ataque al que hay que pedirle `try_attack`.
func _force_entry(entry: Dictionary) -> Node:
	var attack := _enemy.get_node_or_null(entry.path)
	if attack == null:
		return null
	match entry.kind:
		AttackKind.COMBO:
			var melee := attack as MeleeAttack
			var none: Array[EnemyMeleeAttackOption] = []
			melee.attack_options = none
			melee.selection_weight = 1.0
			melee.min_attack_range = 0.0
			melee.attack_range = NO_LIMIT
		AttackKind.OPTION:
			var melee := attack as MeleeAttack
			var option := (melee.attack_options[entry.option_index] as EnemyMeleeAttackOption) \
					.duplicate() as EnemyMeleeAttackOption
			option.min_distance = 0.0
			option.max_distance = NO_LIMIT
			option.selection_weight = 1.0
			var only: Array[EnemyMeleeAttackOption] = [option]
			melee.attack_options = only
			melee.selection_weight = 0.0
		AttackKind.RANGED, AttackKind.SLAM:
			attack.set("min_attack_range", 0.0)
			attack.set("attack_range", NO_LIMIT)
	return attack

# ---- Enemigo ----

## Reinstancia el enemigo elegido a la distancia del slider, mirando al Player. Sin IA salvo en modo
## libre: el arbol de LimboAI se arma en su _ready y aca se le baja la bandera para que no corra.
func _respawn_enemy(with_ai: bool) -> void:
	if is_instance_valid(_enemy):
		# Renombrado y liberado sin sacarlo del arbol: un ataque en curso espera physics_frame y
		# con get_tree() en null revienta (mismo motivo que EnemyRespawn).
		_enemy.name = String(_enemy.name) + "_old"
		_enemy.queue_free()
	_enemy = null
	var index := _enemy_select.get_selected_id() if _enemy_select != null else 0
	if index < 0 or index >= enemy_scenes.size() or enemy_scenes[index] == null:
		return
	_enemy = enemy_scenes[index].instantiate() as GroundedEnemy
	if _enemy == null:
		_log_line("La escena elegida no es un GroundedEnemy.")
		return
	_enemies.add_child(_enemy)
	var origin := _player_spawn()
	_enemy.global_position = origin + Vector3.RIGHT * _distance_slider.value
	_enemy.look_at(Vector3(origin.x, _enemy.global_position.y, origin.z), Vector3.UP)
	if not with_ai:
		_enemy.set("_limbo_ready", false)
	_enemy_ai_on = with_ai
	_enemy_returning = false
	_enemy.evade_reactive = _evade_on
	_apply_evade_kind(index)
	_apply_hitbox_debug(_enemy)

func _list_attacks() -> void:
	_entries.clear()
	if _enemy == null:
		return
	for child in _enemy.get_children():
		var melee := child as MeleeAttack
		if melee != null:
			if melee.combo_sequence != null:
				_entries.append({label = "Combo (%s)" % melee.name, kind = AttackKind.COMBO,
						path = _enemy.get_path_to(melee)})
			for i in melee.attack_options.size():
				var option := melee.attack_options[i]
				if option == null or option.sequence == null:
					continue
				_entries.append({label = _option_label(option, i), kind = AttackKind.OPTION,
						path = _enemy.get_path_to(melee), option_index = i})
		var ranged := child as RangedAttack
		if ranged != null:
			_entries.append({label = "%s (proyectil)" % ranged.name, kind = AttackKind.RANGED,
					path = _enemy.get_path_to(ranged)})
		var slam := child as SlamAttack
		if slam != null:
			_entries.append({label = "%s (slam)" % slam.name, kind = AttackKind.SLAM,
					path = _enemy.get_path_to(slam)})

func _option_label(option: EnemyMeleeAttackOption, index: int) -> String:
	if option.resource_path.is_empty():
		return "Opcion %d" % (index + 1)
	return option.resource_path.get_file().get_basename().trim_suffix("_option")

func _picked_entries() -> Array[Dictionary]:
	var id := _attack_select.get_selected_id()
	if id == ALL_ATTACKS_ID:
		return _entries.duplicate()
	var out: Array[Dictionary] = []
	if id >= 0 and id < _entries.size():
		out.append(_entries[id])
	return out

# ---- Player (dummy) ----

## Sin control: ni ataques, ni salto, ni dodge, ni los botones de debug. La locomocion lee el stick
## por polling, asi que el modo "moviendose" la maneja con Input.action_press.
func _disable_player_input(node: Node) -> void:
	node.set_process_input(false)
	node.set_process_unhandled_input(false)
	node.set_process_unhandled_key_input(false)
	for child in node.get_children():
		_disable_player_input(child)

func _player_spawn() -> Vector3:
	return $PlayerSpawn.global_position

func _player_left_zone() -> bool:
	var offset := _player.global_position - _player_spawn()
	offset.y = 0.0
	return offset.length() > zone_radius

func _player_fell() -> bool:
	return _player.global_position.y < _player_spawn().y - 5.0

func _tick_dummy_walk() -> void:
	_tick_dummy_jump()
	if _dummy_select == null or _dummy_select.get_selected_id() != DUMMY_WALK:
		_release_walk()
		return
	var side := (_player.global_position - _player_spawn()).z
	if side > walk_extent:
		_walk_sign = -1.0
	elif side < -walk_extent:
		_walk_sign = 1.0
	# La camara mira hacia -Z: "abajo" en pantalla es +Z.
	if _walk_sign > 0.0:
		Input.action_release("move_up")
		Input.action_press("move_down")
	else:
		Input.action_release("move_down")
		Input.action_press("move_up")

func _release_walk() -> void:
	Input.action_release("move_up")
	Input.action_release("move_down")

func _dummy_jumps() -> bool:
	return _dummy_select != null and _dummy_select.get_selected_id() == DUMMY_JUMP

## Modo "Saltando": salta apenas toca el piso, con el boton sostenido `jump_hold_time` (el salto
## alto), cae y vuelve a saltar. Stuneado no salta: un juggle o un empujon siguen su curso.
func _tick_dummy_jump() -> void:
	if _dummy_jump_release_at >= 0.0:
		if World.real_now() >= _dummy_jump_release_at or not _dummy_jumps():
			_send_jump(false)
			_dummy_jump_release_at = -1.0
		return
	if _dummy_jumps() and _player.is_on_floor() and not _player.is_stunned():
		_send_jump(true)
		_dummy_jump_release_at = World.real_now() + _player.tuning.jump_hold_time

func _send_jump(pressed: bool) -> void:
	var jump := InputEventAction.new()
	jump.action = &"jump"
	jump.pressed = pressed
	_player._unhandled_input(jump)

# ---- Camara ----

## La locomocion del Player lee move_left/move_right por polling: con A/D en esas acciones, mover la
## camara movia tambien al dummy. Se sacan solo las teclas A/D (el stick sigue) y solo en runtime: el
## InputMap no se guarda, y `_restore_camera_keys` las devuelve al salir de la arena.
func _free_camera_keys() -> void:
	for action: StringName in [&"move_left", &"move_right"]:
		var freed: Array[InputEvent] = []
		for event in InputMap.action_get_events(action):
			var key := event as InputEventKey
			if key != null and key.physical_keycode in [KEY_A, KEY_D]:
				freed.append(key)
				InputMap.action_erase_event(action, key)
		_freed_key_events[action] = freed

func _restore_camera_keys() -> void:
	for action: StringName in _freed_key_events:
		for event: InputEvent in _freed_key_events[action]:
			InputMap.action_add_event(action, event)
	_freed_key_events.clear()

func _tick_camera_pan(delta: float) -> void:
	var direction := 0.0
	if Input.is_physical_key_pressed(KEY_A):
		direction -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		direction += 1.0
	if direction == 0.0:
		return
	var real_delta := delta / maxf(0.01, Engine.time_scale)
	$Camera3D.position.x += direction * camera_pan_speed * real_delta

# ---- Ver hitboxes ----

## Toda Hitbox (golpes del enemigo, armas del Player) se ve siempre en naranja tenue; encima, su
## gizmo propio pinta rojo mientras el golpe esta activo (`set_debug_enabled`). Los proyectiles
## (Projectile, no son Hitbox) en rojo y toda Hurtbox en verde. Los gizmos de la arena son un mesh translucido del mismo shape.
func _apply_hitbox_debug(root: Node) -> void:
	for area in root.find_children("*", "Area3D", true, false):
		var hitbox := area as Hitbox
		if hitbox != null:
			hitbox.set_debug_enabled(_show_hitboxes)
			_set_area_gizmo(hitbox, _show_hitboxes, Color(1.0, 0.55, 0.1, 0.18))
		elif area is Projectile:
			_set_area_gizmo(area as Area3D, _show_hitboxes, Color(1.0, 0.2, 0.1, 0.35))
		elif area is Hurtbox:
			_set_area_gizmo(area as Area3D, _show_hitboxes, Color(0.3, 1.0, 0.4, 0.25))

func _set_area_gizmo(area: Area3D, on: bool, color: Color) -> void:
	for col in area.find_children("*", "CollisionShape3D", false, false):
		var shape := (col as CollisionShape3D).shape
		var gizmo := col.get_node_or_null("ArenaGizmo") as MeshInstance3D
		if gizmo == null:
			if not on:
				continue
			gizmo = MeshInstance3D.new()
			gizmo.name = "ArenaGizmo"
			gizmo.mesh = _mesh_for_shape(shape)
			gizmo.material_override = _gizmo_material(color)
			col.add_child(gizmo)
		gizmo.visible = on

func _mesh_for_shape(shape: Shape3D) -> Mesh:
	if shape is SphereShape3D:
		var sphere := SphereMesh.new()
		sphere.radius = (shape as SphereShape3D).radius
		sphere.height = sphere.radius * 2.0
		return sphere
	if shape is CapsuleShape3D:
		var capsule := CapsuleMesh.new()
		capsule.radius = (shape as CapsuleShape3D).radius
		capsule.height = (shape as CapsuleShape3D).height
		return capsule
	if shape is BoxShape3D:
		var box := BoxMesh.new()
		box.size = (shape as BoxShape3D).size
		return box
	if shape is CylinderShape3D:
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = (shape as CylinderShape3D).radius
		cylinder.bottom_radius = cylinder.top_radius
		cylinder.height = (shape as CylinderShape3D).height
		return cylinder
	return null

func _gizmo_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.no_depth_test = true
	return material

## Con la IA apagada nadie lo devuelve: despues de esquivar camina de vuelta a su punto (el que
## fija Distancia, frente al Player) y queda encarandolo. Nunca durante un ataque forzado ni stuneado.
func _tick_enemy_return(delta: float) -> void:
	if _enemy.is_evading():
		_enemy_returning = true
		return
	if not _enemy_returning or _attack_running or _enemy.is_stunned():
		return
	var home := _player_spawn() + Vector3.RIGHT * _distance_slider.value
	var to_home := home - _enemy.global_position
	to_home.y = 0.0
	if to_home.length() > ENEMY_HOME_TOLERANCE:
		_enemy.blackboard.move_to(home)
		_enemy.execute_ai_intent(delta)
		return
	# Llego: se planta en seco. La frenada de la locomocion (`stop`) desacelera a chase_speed m/s²,
	# o sea ~1 s y varios metros desde la carrera: se pasaba del punto y volvia, de un lado al otro.
	_enemy.velocity.x = 0.0
	_enemy.velocity.z = 0.0
	_enemy.locomotion.face_target(_player.global_position)
	_enemy_returning = false

## Guarda los knobs del salto con que vino la instancia nueva, apaga los items cuyo ataque no tiene,
## y le aplica lo elegido para este enemigo dejando el selector mostrandolo. El primer item dice
## cuanto salta el de su escena.
func _apply_evade_kind(index: int) -> void:
	_scene_evade_knobs.clear()
	for knob in EVADE_KNOBS:
		_scene_evade_knobs[knob] = _enemy.get(knob)
	_evade_kind_select.set_item_text(0, "Su escena (salta %d %%)"
			% roundi(_enemy.evade_leap_chance * 100.0))
	var has := {"": true, "ranged": _enemy_has_attack(RangedAttack),
			"dash": _enemy.evade_leap_dash_option != null and _enemy_has_attack(MeleeAttack)}
	for i in EVADE_KINDS.size():
		_evade_kind_select.set_item_disabled(i, not has[EVADE_KINDS[i].needs])
	var kind: int = _evade_kind_by_enemy.get(index, 0)
	if _evade_kind_select.is_item_disabled(kind):
		kind = 0
	_evade_kind_select.select(kind)
	_set_evade_kind(kind)

func _enemy_has_attack(type: Variant) -> bool:
	for child in _enemy.get_children():
		if is_instance_of(child, type):
			return true
	return false

func _set_evade_kind(kind: int) -> void:
	for knob in EVADE_KNOBS:
		_enemy.set(knob, _scene_evade_knobs[knob])
	var entry: Dictionary = EVADE_KINDS[kind]
	if entry.leap >= 0.0:
		_enemy.evade_leap_chance = entry.leap
	if not entry.routes.is_empty():
		_enemy.evade_leap_attack_weight = entry.routes[0]
		_enemy.evade_leap_airdash_attack_weight = entry.routes[1]
		_enemy.evade_leap_airdash_fall_weight = entry.routes[2]
	if entry.projectile >= 0.0:
		_enemy.evade_leap_projectile_chance = entry.projectile

func _on_evade_kind_selected(kind: int) -> void:
	_evade_kind_by_enemy[_enemy_select.get_selected_id()] = kind
	if is_instance_valid(_enemy):
		_set_evade_kind(kind)

func _on_evade_toggled(on: bool) -> void:
	_evade_on = on
	if is_instance_valid(_enemy):
		_enemy.evade_reactive = on

func _on_hitboxes_toggled(on: bool) -> void:
	_show_hitboxes = on
	_apply_hitbox_debug(self)

## Lo que nace en runtime (proyectiles, hitboxes que crea un arma) no existia al prender el
## checkbox: se repasa la escena cada `HITBOX_RESCAN` segundos mientras esta prendido.
func _tick_hitbox_rescan(delta: float) -> void:
	if not _show_hitboxes:
		return
	_hitbox_rescan_left -= delta
	if _hitbox_rescan_left > 0.0:
		return
	_hitbox_rescan_left = HITBOX_RESCAN
	_apply_hitbox_debug(get_tree().current_scene if get_tree().current_scene != null else self)

# ---- Boton parry ----

## El Player no tiene input en la arena, salvo el ataque X: el boton del HUD y el propio `attack_x`
## (clic izquierdo fuera del HUD, X del joypad) le pasan a `PlayerCombat` el tap de siempre, con el
## Player encarado al enemigo. Es un golpe de verdad: parrea solo si conecta dentro de la ventana
## del golpe enemigo, y entonces sale todo lo del parry (hitstop, camara lenta, VFX, meter).
## El salto tambien pasa (Espacio, A del joypad): sin el no hay forma de ver un ataque que alcanza
## al Player en el aire, como el dash aereo de la capsula veloz.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("attack_x") or event.is_action_released("attack_x"):
		_send_attack_x(event.is_pressed())
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("jump") or event.is_action_released("jump"):
		_send_jump(event.is_pressed())
		get_viewport().set_input_as_handled()

func _send_attack_x(pressed: bool) -> void:
	if pressed and is_instance_valid(_enemy):
		_player.locomotion.set_facing(_enemy.global_position - _player.global_position)
	var event := InputEventAction.new()
	event.action = &"attack_x"
	event.pressed = pressed
	_player.combat._input(event)

func _press_parry_button() -> void:
	_send_attack_x(true)
	_send_attack_x(false)

func _connect_parry_log() -> void:
	for weapon in _player.combat.available_weapons():
		for hitbox: Hitbox in weapon.call("_active_hitboxes"):
			if hitbox != null:
				hitbox.parried.connect(func(_hurtbox: Hurtbox) -> void: _log_line("Parry"))

func _on_player_damaged(amount: float) -> void:
	_hits += 1
	_damage += amount

# ---- HUD ----

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 16)
	panel.custom_minimum_size = Vector2(320, 0)
	layer.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	panel.add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	margin.add_child(outer)

	# Titulo plegable: cerrado deja solo esta linea, para que el panel no tape la pelea.
	var title := Button.new()
	title.flat = true
	title.alignment = HORIZONTAL_ALIGNMENT_LEFT
	outer.add_child(title)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	outer.add_child(box)
	var set_open := func(open: bool) -> void:
		box.visible = open
		title.text = ("▼ " if open else "▶ ") + "Arena de combos (F9 vuelve al juego)"
		panel.reset_size()
	set_open.call(true)
	title.pressed.connect(func() -> void: set_open.call(not box.visible))

	_enemy_select = _add_select(box, "Enemigo")
	for i in enemy_scenes.size():
		var scene := enemy_scenes[i]
		var label := scene.resource_path.get_file().get_basename() if scene != null else "-"
		_enemy_select.add_item(label, i)
	_enemy_select.item_selected.connect(_on_enemy_changed.unbind(1))

	_attack_select = _add_select(box, "Ataque")

	_distance_label = Label.new()
	box.add_child(_distance_label)
	_distance_slider = HSlider.new()
	_distance_slider.min_value = 1.0
	_distance_slider.max_value = max_distance
	_distance_slider.step = 0.5
	_distance_slider.value = default_distance
	_distance_slider.value_changed.connect(_on_distance_changed)
	box.add_child(_distance_slider)
	_update_distance_label()

	_mode_select = _add_select(box, "Modo")
	_mode_select.add_item("Una vez", Mode.ONCE)
	_mode_select.add_item("Repetir", Mode.REPEAT)
	_mode_select.add_item("Libre (IA)", Mode.FREE)

	_dummy_select = _add_select(box, "Dummy")
	_dummy_select.add_item("Quieto", 0)
	_dummy_select.add_item("Moviendose", DUMMY_WALK)
	_dummy_select.add_item("Saltando", DUMMY_JUMP)

	_time_select = _add_select(box, "Tiempo")
	for i in TIME_SCALES.size():
		_time_select.add_item("x%s" % TIME_SCALES[i], i)
	_time_select.item_selected.connect(_on_time_changed)

	var hitboxes := CheckBox.new()
	hitboxes.text = "Ver hitboxes (naranja: golpe, rojo: activo/proyectil, verde: hurtbox)"
	hitboxes.toggled.connect(_on_hitboxes_toggled)
	box.add_child(hitboxes)

	var evade := CheckBox.new()
	evade.text = "Esquive: el enemigo esquiva cada ataque tuyo"
	evade.toggled.connect(_on_evade_toggled)
	box.add_child(evade)

	_evade_kind_select = _add_select(box, "Esquive")
	for i in EVADE_KINDS.size():
		_evade_kind_select.add_item(EVADE_KINDS[i].label, i)
	_evade_kind_select.item_selected.connect(_on_evade_kind_selected)

	var parry := Button.new()
	parry.text = "Parry: atacar ya (o clic izquierdo fuera del HUD / X del joypad)"
	parry.pressed.connect(_press_parry_button)
	box.add_child(parry)

	# Edita el WeaponTuning cargado del arma activa (la que usa el boton Parry), solo en esta
	# corrida: para que quede, se copia a su .tres.
	var weapon := _player.combat.active_weapon()
	if weapon != null and weapon.tuning != null:
		var hitstop_row := HBoxContainer.new()
		box.add_child(hitstop_row)
		var hitstop_label := Label.new()
		hitstop_label.text = "Hitstop del parry de %s (frames, solo esta corrida)" % weapon.name
		hitstop_row.add_child(hitstop_label)
		var hitstop_frames := SpinBox.new()
		hitstop_frames.min_value = 0
		hitstop_frames.max_value = 60
		hitstop_frames.step = 1
		hitstop_frames.value = weapon.tuning.parry_hitstop_frames
		hitstop_frames.value_changed.connect(
				func(value: float) -> void: weapon.tuning.parry_hitstop_frames = int(value))
		hitstop_row.add_child(hitstop_frames)

	var buttons := HBoxContainer.new()
	box.add_child(buttons)
	var run := Button.new()
	run.text = "Ejecutar"
	run.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	run.pressed.connect(_start)
	buttons.add_child(run)
	var stop := Button.new()
	stop.text = "Detener"
	stop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stop.pressed.connect(_stop)
	buttons.add_child(stop)

	_log = Label.new()
	_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log.custom_minimum_size = Vector2(300, 120)
	box.add_child(_log)

	# El enemigo se lista recien instanciado: sus ataques salen de la instancia, no de la escena.
	_respawn_enemy(false)
	_refresh_attack_list()

func _add_select(box: VBoxContainer, label_text: String) -> OptionButton:
	var row := HBoxContainer.new()
	box.add_child(row)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(80, 0)
	row.add_child(label)
	var select := OptionButton.new()
	select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(select)
	return select

func _refresh_attack_list() -> void:
	_list_attacks()
	_attack_select.clear()
	_attack_select.add_item("Todos en orden", ALL_ATTACKS_ID)
	for i in _entries.size():
		_attack_select.add_item(_entries[i].label, i)

func _on_enemy_changed() -> void:
	_run_id += 1
	_attack_running = false
	_respawn_enemy(false)
	_refresh_attack_list()

func _on_distance_changed(_value: float) -> void:
	_update_distance_label()
	if not _attack_running and is_instance_valid(_enemy):
		var origin := _player_spawn()
		_enemy.global_position = origin + Vector3.RIGHT * _distance_slider.value
		_enemy.look_at(Vector3(origin.x, _enemy.global_position.y, origin.z), Vector3.UP)

func _update_distance_label() -> void:
	_distance_label.text = "Distancia al dummy: %.1f m" % _distance_slider.value

func _on_time_changed(index: int) -> void:
	Engine.time_scale = TIME_SCALES[index]

func _log_line(text: String) -> void:
	var lines := _log.text.split("\n", false)
	lines.append(text)
	while lines.size() > 8:
		lines.remove_at(0)
	_log.text = "\n".join(lines)

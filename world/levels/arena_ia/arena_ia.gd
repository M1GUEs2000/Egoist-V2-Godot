extends Node3D
## Escena de prueba de la IA de enemigos (ver boveda: Escena Prueba IA). A diferencia de la arena de
## combos (F9), aca nada se fuerza: el Player se juega con control y camara reales, y los enemigos
## corren su arbol de LimboAI tal cual. La escena solo los pone en un escenario, muestra sobre cada
## uno que decidio y por que (AIDebugLabel) y lleva un log de sus cambios de estado.
##
## Los escenarios Eco* prueban el ecosistema (fusion por niveles, cordura, jerarquia, zonas): las
## reglas son de EcosystemPopulation y la ficha Creature; la escena solo siembra, mata, avanza el
## ciclo y muestra el nivel como un numero grande (LevelNumberLabel). Sin un nodo
## EcosystemPopulation siembra enemigos comunes con el nivel anotado, solo para ver el armado.
##
## Se corre con F10 desde el juego (GameManager); F10 adentro vuelve a la main scene.

enum Scenario { DUEL, GROUP, MIXED, HIDDEN, FLEE, PATROL, DEFEND,
		ECO_SAME_LEVEL, ECO_HIGHER_LEVEL, ECO_BORDER, ECO_FREE }

## Escenas de enemigo elegibles en el HUD.
@export var enemy_scenes: Array[PackedScene] = []
## Distancia del enemigo al Player en el duelo y en la huida, en metros.
@export var duel_distance := 8.0
## Radio del arco en que aparece el grupo (y el mixto), en metros.
@export var group_radius := 9.0
## Cuantos enemigos trae el escenario Grupo.
@export var group_size := 4
## Radio al que aparecen los de Patrulla, lejos y fuera de vista, en metros.
@export var patrol_radius := 22.0
## Lineas que guarda el log de decisiones.
@export var log_lines := 14
## Ecosistema: distancia entre los dos de los escenarios de hostilidad, en metros.
@export var eco_pair_distance := 6.0
## Ecosistema: cordura de un "cuerdo" sembrado a mano (los locos nacen en 0).
@export_range(0.0, 1.0, 0.05) var eco_sane_sanity := 1.0
## Camara dron (Player apagado): velocidad de vuelo, en m/s (tiempo real).
@export var drone_speed := 12.0
## Camara dron: multiplicador de velocidad con Shift.
@export var drone_fast_multiplier := 3.0
## Camara dron: radianes por pixel de mouse al mirar con el boton derecho apretado.
@export var drone_mouse_sensitivity := 0.004
## Camara dron: velocidad de giro con el stick derecho, en rad/s.
@export var drone_stick_look_speed := 2.2
## Ecosistema: metros afuera del borde de la zona en que arranca el Player en los escenarios de
## hostilidad (lejos de la vision del loco, que tambien lo caza a el).
@export var eco_player_offset := 12.0
## Ecosistema: metros adentro del borde en que siembra la simulacion libre.
@export var eco_seed_margin := 1.5
## Ecosistema: metros adentro del borde verdadero en que se dibuja el borde de aviso ("cerca del
## limite, volver"). Solo si `EcologyTuning` no trae `zone_return_margin`: ese manda.
@export var eco_warning_margin := 4.0

const SCENARIO_LABELS := {
	Scenario.DUEL: "Duelo: 1 enemigo de frente",
	Scenario.GROUP: "Grupo: varios del mismo tipo (turnos)",
	Scenario.MIXED: "Mixto: uno de cada tipo",
	Scenario.HIDDEN: "Escondido: de espaldas (vision y memoria)",
	Scenario.FLEE: "Huida: con poca vida (el proximo golpe tira la huida)",
	Scenario.PATROL: "Patrulla: lejos, sin verte",
	Scenario.DEFEND: "Defensa: sin esquive, bloquea de frente",
	Scenario.ECO_SAME_LEVEL: "Eco: N1 loco vs N1 cuerdo (lo caza)",
	Scenario.ECO_HIGHER_LEVEL: "Eco: N1 loco vs N2 cuerdo (no lo ataca)",
	Scenario.ECO_BORDER: "Eco: pegados al borde (no salen de la zona)",
	Scenario.ECO_FREE: "Eco: simulacion libre (sembrar por zona)",
}
const ECO_SCENARIOS: Array[Scenario] = [Scenario.ECO_SAME_LEVEL, Scenario.ECO_HIGHER_LEVEL,
		Scenario.ECO_BORDER, Scenario.ECO_FREE]
## Id del item "Su escena" del selector de hostilidad (los demas son EnemyBase.Hostility).
const HOSTILITY_SCENE := -1
const TIME_SCALES: Array[float] = [1.0, 0.5, 0.25]
const PLAYER_HEALTH := 100000.0
## Fraccion de vida a la que IA cruza la huida (GroundedEnemy.low_health_threshold por default).
const FLEE_HEALTH_FRACTION := 0.30
## La ficha del ecosistema. Se carga en runtime: la escena no depende de su parseo.
const CREATURE_PATH := "res://enemies/ecology/creature.gd"
const MAX_LEVEL := 5
## Color del borde de cada zona, en orden de $Zones.
const ZONE_COLORS: Array[Color] = [Color(0.3, 0.8, 1.0), Color(1.0, 0.75, 0.25), Color(0.6, 1.0, 0.4)]
const ZONE_BORDER_HEIGHT := 0.4
const ZONE_BORDER_THICKNESS := 0.15
## Cada cuanto (s) se recalcula el resumen de zonas del HUD.
const ZONE_STATS_REFRESH := 0.5
## Donde se estaciona el Player apagado: lejos y bajo el piso, fuera de la vista de todos.
const PLAYER_PARKED_AT := Vector3(0, -200, 0)
const DRONE_STICK_DEADZONE := 0.2
## Tope de cabeceo del dron (85 grados), en radianes.
const DRONE_PITCH_LIMIT := 1.4835

var _scenario := Scenario.DUEL
var _labels_on := true
## Enemigo -> ultimo AIState visto, para los que no emiten `ai_decision_changed`.
var _last_states: Dictionary = {}
## Enemigo -> nombre corto (el de la etiqueta y el log).
var _names: Dictionary = {}
var _spawned := 0
var _log_entries: PackedStringArray = []
var _player_max_health := 0.0
var _cycle := 0
var _zone_stats_left := 0.0
var _player_active := true
var _paused := false
var _pause_toggle: CheckBox
var _drone_yaw := 0.0
var _drone_pitch := 0.0

var _scenario_select: OptionButton
var _enemy_select: OptionButton
var _hostility_select: OptionButton
var _log: Label
var _eco_box: VBoxContainer
var _cycle_label: Label
var _zone_select: OptionButton
var _zone_stats: Label
var _seed_counts: Array[SpinBox] = []
var _seed_insane: SpinBox
var _seed_type_select: OptionButton
## Opciones del selector "Tipo" de la siembra: {bodies, synergy}. bodies = cuerpos posibles (moneda
## si son dos); synergy = la fila de FusionSynergy de esa pareja (null si no tiene).
var _seed_types: Array[Dictionary] = []

@onready var _player: Player = $Player
@onready var _enemies: Node3D = $Enemies
@onready var _player_spawn: Marker3D = $PlayerSpawn
@onready var _zones: Node3D = $Zones
@onready var _camera_rig: Node3D = $CameraRig
@onready var _rig_camera: Camera3D = $CameraRig/Camera3D
@onready var _drone: Camera3D = $DroneCamera
## EcosystemPopulation de la escena (o null: siembra sin reglas). Sin tipar para no depender de ella.
@onready var _population: Node = get_node_or_null("EcosystemPopulation")

func _ready() -> void:
	for body: Node in $Geometry.get_children():
		if body is StaticBody3D:
			(body as StaticBody3D).collision_layer = World.LAYER_WORLD
	for i in _zones.get_child_count():
		var zone := _zones.get_child(i) as Area3D
		zone.collision_layer = 0
		zone.collision_mask = 0
		_build_zone_border(zone, ZONE_COLORS[i % ZONE_COLORS.size()])
	_enemies.child_entered_tree.connect(_on_enemy_entered)
	_connect_population()
	_player_max_health = _player.health.max_health
	_build_hud()
	_set_player_immortal(true)
	_respawn()

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func _process(delta: float) -> void:
	if not _player_active:
		_tick_drone(delta)
	_zone_stats_left -= delta
	if _zone_stats_left <= 0.0 and _eco_box.visible:
		_zone_stats_left = ZONE_STATS_REFRESH
		_refresh_zone_stats()

func _physics_process(_delta: float) -> void:
	# Fallback hasta que la IA emita `ai_decision_changed`: comparar el estado de cada frame.
	for key: Variant in _last_states.keys():
		if not is_instance_valid(key):
			_last_states.erase(key)
			continue
		var enemy := key as GroundedEnemy
		var state := enemy.ai_state
		if state != _last_states[enemy]:
			_log_transition(enemy, _last_states[enemy], state, "")
			_last_states[enemy] = state

func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_BACKSPACE:
		_respawn()
	elif key.keycode == KEY_P:
		_pause_toggle.button_pressed = not _paused

## Pausa: congela a los enemigos (cuerpo, IA, ataques) y a la poblacion (fusiones en vivo, lideres).
## El dron, el Player y el HUD siguen, para recorrerlos quietos.
func _set_paused(on: bool) -> void:
	_paused = on
	var mode := Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	_enemies.process_mode = mode
	if _population != null:
		_population.process_mode = mode
	_log_line("PAUSA" if on else "sigue")

func _unhandled_input(event: InputEvent) -> void:
	if _player_active:
		return
	# Dron: mirar arrastrando con el boton derecho; la rueda cambia la velocidad.
	var motion := event as InputEventMouseMotion
	if motion != null and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_drone_yaw -= motion.relative.x * drone_mouse_sensitivity
		_drone_pitch = clampf(_drone_pitch - motion.relative.y * drone_mouse_sensitivity,
				-DRONE_PITCH_LIMIT, DRONE_PITCH_LIMIT)
		return
	var button := event as InputEventMouseButton
	if button != null and button.pressed:
		if button.button_index == MOUSE_BUTTON_WHEEL_UP:
			drone_speed *= 1.2
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			drone_speed /= 1.2

## Player apagado: congelado, invisible y estacionado bajo el piso (los enemigos guardan su
## referencia; asi no lo ven ni lo alcanzan). La camara pasa al dron, que arranca donde estaba la
## del Player. Prendido: vuelve a su punto y a su CameraRig.
func _set_player_active(on: bool) -> void:
	_player_active = on
	_player.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	_player.visible = on
	_player.velocity = Vector3.ZERO
	_player.global_position = _player_spawn.global_position if on else PLAYER_PARKED_AT
	_camera_rig.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	if on:
		_rig_camera.make_current()
		return
	_drone.global_transform = _rig_camera.global_transform
	var euler := _drone.global_basis.get_euler()
	_drone_pitch = euler.x
	_drone_yaw = euler.y
	_drone.make_current()

## Vuelo del dron en tiempo real (la camara lenta no lo frena). WASD / stick izquierdo de costado y
## adelante; E / Espacio sube, Q / Ctrl baja; Shift rapido. Stick derecho mira.
func _tick_drone(delta: float) -> void:
	var real_delta := delta / Engine.time_scale if Engine.time_scale > 0.0 else delta
	var look := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if look.length() > DRONE_STICK_DEADZONE:
		_drone_yaw -= look.x * drone_stick_look_speed * real_delta
		_drone_pitch = clampf(_drone_pitch - look.y * drone_stick_look_speed * real_delta,
				-DRONE_PITCH_LIMIT, DRONE_PITCH_LIMIT)
	_drone.global_basis = Basis.from_euler(Vector3(_drone_pitch, _drone_yaw, 0.0))

	var move := Vector3.ZERO
	move.x = _axis(KEY_D, KEY_A) + Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	move.z = _axis(KEY_S, KEY_W) + Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)
	move.y = _axis(KEY_E, KEY_Q) + _axis(KEY_SPACE, KEY_CTRL) \
			+ Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
	if Vector2(move.x, move.z).length() < DRONE_STICK_DEADZONE and absf(move.y) < DRONE_STICK_DEADZONE:
		return
	var speed := drone_speed * (drone_fast_multiplier if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
	# Adelante sigue a donde mira (vuela como un dron), arriba/abajo siempre vertical.
	var flat_move := _drone.global_basis * Vector3(move.x, 0.0, move.z)
	_drone.global_position += (flat_move.limit_length(1.0) + Vector3.UP * clampf(move.y, -1.0, 1.0)) \
			* speed * real_delta

func _axis(positive: Key, negative: Key) -> float:
	return float(Input.is_physical_key_pressed(positive)) - float(Input.is_physical_key_pressed(negative))

func _respawn() -> void:
	_clear_enemies()
	if _population != null and _population.has_method(&"reset"):
		_population.call(&"reset")
	_cycle = 0
	_eco_box.visible = _scenario in ECO_SCENARIOS
	_player.velocity = Vector3.ZERO
	_player.health.refill()
	var origin := _player_spawn.global_position
	_player.global_position = origin
	var picked := _enemy_select.get_selected_id()
	match _scenario:
		Scenario.DUEL, Scenario.FLEE, Scenario.DEFEND:
			var enemy := _spawn(picked, origin + Vector3.FORWARD * duel_distance, origin)
			if _scenario == Scenario.DEFEND and enemy != null:
				# Sin esquive, el golpe de frente que ve venir lo bloquea (DEFEND).
				enemy.evade_reactive = false
			if _scenario == Scenario.FLEE and enemy != null and enemy.health != null:
				# Justo arriba del umbral: el proximo golpe lo cruza y tira el dado de FLEE.
				var max_hits := enemy.health.max_health
				enemy.health.current = minf(max_hits, floorf(max_hits * FLEE_HEALTH_FRACTION) + 1.0)
		Scenario.GROUP:
			for i in group_size:
				_spawn(picked, origin + _arc(i, group_size, group_radius), origin)
		Scenario.MIXED:
			for i in enemy_scenes.size():
				_spawn(i, origin + _arc(i, enemy_scenes.size(), group_radius), origin)
		Scenario.HIDDEN:
			# De espaldas a 18 m, donde estaba la pared del fondo (la arena hoy es solo piso): no te
			# ve hasta que entras en su cono. Despues, alejarse para ver memoria y SEARCH.
			var hidden_at := Vector3(0.0, 0.0, -18.0)
			_spawn(picked, Vector3(hidden_at.x, origin.y, hidden_at.z), hidden_at + Vector3.FORWARD)
		Scenario.PATROL:
			for i in group_size:
				var angle := TAU * float(i) / float(group_size)
				var at := origin + Vector3(cos(angle), 0.0, sin(angle)) * patrol_radius
				_spawn(picked, at, at + Vector3(sin(angle), 0.0, -cos(angle)))
		Scenario.ECO_SAME_LEVEL, Scenario.ECO_HIGHER_LEVEL:
			# El par en el medio de la primera zona y el Player afuera, fuera de su vista (con cordura 0
			# el loco tambien va por el Player): la pelea, o la falta de pelea, es entre ellos.
			var zone := _zones.get_child(0) as Area3D
			var center := _zone_center(zone)
			var half := Vector3.RIGHT * eco_pair_distance * 0.5
			var target_level := 1 if _scenario == Scenario.ECO_SAME_LEVEL else 2
			_spawn_creature(zone, 1, 0.0, center - half, center + half)
			_spawn_creature(zone, target_level, eco_sane_sanity, center + half, center - half)
			_player.global_position = Vector3(center.x, origin.y, center.z + _zone_size(zone).z * 0.5 + eco_player_offset)
		Scenario.ECO_BORDER:
			# Locos de nivel 1, 2 y 3 en el borde de la zona que da al Player: lo ven y quieren
			# perseguirlo, pero no pueden cruzar.
			var zone := _zones.get_child(_zones.get_child_count() - 1) as Area3D
			var center := _zone_center(zone)
			var size := _zone_size(zone)
			var edge_z := center.z - size.z * 0.5 + 1.0
			for level in 3:
				var at := Vector3(center.x + (level - 1) * 4.0, center.y, edge_z)
				_spawn_creature(zone, level + 1, 0.0, at, origin)
			_player.global_position = Vector3(center.x, origin.y, edge_z - 7.0)
		Scenario.ECO_FREE:
			_log_line("Elegi zona, cantidades por nivel y % de locos, y Sembrar.")
	if not _player_active:
		_player.global_position = PLAYER_PARKED_AT
	_log_line("— %s —" % SCENARIO_LABELS[_scenario])
	_refresh_zone_stats()

func _clear_enemies() -> void:
	for child in _enemies.get_children():
		# Renombrado y liberado sin sacarlo del arbol, como en la arena de combos: un ataque en curso
		# espera physics_frame y con get_tree() en null revienta.
		child.name = String(child.name) + "_old"
		child.queue_free()
	_last_states.clear()
	_names.clear()

## Arco de frente al Player (hacia -Z), repartido en 120 grados.
func _arc(index: int, count: int, radius: float) -> Vector3:
	var t := 0.5 if count <= 1 else float(index) / float(count - 1)
	var angle := deg_to_rad(lerpf(-60.0, 60.0, t))
	return Vector3(sin(angle), 0.0, -cos(angle)) * radius

func _spawn(scene_index: int, at: Vector3, look_at_point: Vector3) -> GroundedEnemy:
	if scene_index < 0 or scene_index >= enemy_scenes.size() or enemy_scenes[scene_index] == null:
		return null
	var enemy := enemy_scenes[scene_index].instantiate() as GroundedEnemy
	if enemy == null:
		_log_line("La escena elegida no es un GroundedEnemy.")
		return null
	# La hostilidad se pisa ANTES de entrar al arbol: GroundedEnemy._ready la copia a su base.
	var hostility := _hostility_select.get_selected_id()
	if hostility != HOSTILITY_SCENE:
		enemy.hostility = hostility as EnemyBase.Hostility
	_enemies.add_child(enemy)
	enemy.global_position = at
	_face(enemy, look_at_point)
	return enemy

func _face(enemy: Node3D, point: Vector3) -> void:
	var flat_target := Vector3(point.x, enemy.global_position.y, point.z)
	if not flat_target.is_equal_approx(enemy.global_position):
		enemy.look_at(flat_target, Vector3.UP)

## Todo enemigo que entra a $Enemies (lo siembre la escena o lo reviva la poblacion al empezar un
## ciclo) recibe su etiqueta, su numero de nivel y su log. Diferido: la poblacion le asigna la ficha
## despues de agregarlo.
func _on_enemy_entered(node: Node) -> void:
	if node is GroundedEnemy:
		_decorate.call_deferred(node)

func _decorate(enemy: GroundedEnemy) -> void:
	if not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
		return
	_spawned += 1
	var title := "%s#%d" % [_short_name_of(enemy.scene_file_path), _spawned]
	_names[enemy] = title
	var label := AIDebugLabel.new()
	label.setup(enemy, title)
	label.visible = _labels_on
	enemy.add_child(label)
	var number := LevelNumberLabel.new()
	number.setup(enemy)
	enemy.add_child(number)
	if enemy.has_signal(&"ai_decision_changed"):
		enemy.connect(&"ai_decision_changed",
				func(old_state: int, new_state: int, reason: String) -> void:
					_log_transition(enemy, old_state, new_state, reason))
	else:
		_last_states[enemy] = enemy.ai_state

func _short_name(scene_index: int) -> String:
	return _short_name_of(enemy_scenes[scene_index].resource_path)

func _short_name_of(path: String) -> String:
	return path.get_file().get_basename().trim_prefix("capsula_").trim_suffix("_enemy")

func _log_transition(enemy: GroundedEnemy, old_state: int, new_state: int, reason: String) -> void:
	if not is_instance_valid(enemy):
		return
	var line := "%s: %s → %s" % [_names.get(enemy, enemy.name),
			GroundedEnemy.AIState.keys()[old_state], GroundedEnemy.AIState.keys()[new_state]]
	if not reason.is_empty():
		line += "  (%s)" % reason
	_log_line(line)

func _log_line(line: String) -> void:
	_log_entries.append("%6.1f  %s" % [World.now(), line])
	while _log_entries.size() > log_lines:
		_log_entries.remove_at(0)
	if _log != null:
		_log.text = "\n".join(_log_entries)

func _set_player_immortal(on: bool) -> void:
	_player.health.set_max(PLAYER_HEALTH if on else _player_max_health)

func _set_labels(on: bool) -> void:
	_labels_on = on
	for enemy in _enemies.get_children():
		for child in enemy.get_children():
			if child is AIDebugLabel:
				(child as AIDebugLabel).visible = on

# --- Ecosistema ---

## Siembra un individuo con el cuerpo del selector "Enemigo" (la ficha lo recuerda: revive y se
## fusiona con ese cuerpo). Con EcosystemPopulation arma su ficha y lo hace nacer ella; sin
## poblacion, el enemigo con el nivel y la cordura en metas (solo para ver el armado, sin reglas).
## `seed_type` (opcional, del selector "Tipo") pisa el cuerpo y le da la sinergia de esa pareja una
## vez por nivel arriba del 1, como si hubiera nacido de esas fusiones (N2 = 1 fusion, N3 = 2...).
func _spawn_creature(zone: Area3D, level: int, sanity: float, at: Vector3, look_at_point: Vector3,
		row: EcosystemSeed = null, seed_type: Dictionary = {}) -> void:
	var zone_id := _zone_id(zone)
	var body_index := _enemy_select.get_selected_id()
	if not seed_type.is_empty():
		body_index = enemy_scenes.find((seed_type.bodies as Array).pick_random())
	if _population != null and ResourceLoader.exists(CREATURE_PATH):
		var creature: Resource = (load(CREATURE_PATH) as Script).new()
		creature.set(&"level", level)
		creature.set(&"sanity", sanity)
		creature.set(&"zone_id", zone_id)
		if body_index >= 0 and body_index < enemy_scenes.size():
			creature.set(&"scene", enemy_scenes[body_index])
		var synergy := seed_type.get("synergy") as FusionSynergy
		if synergy != null:
			if synergy.result != null:
				creature.set(&"synergy_lineage", synergy)
				creature.set(&"level_stats", synergy.stats)
			for i in level - 1:
				creature.call(&"add_synergy", synergy)
		for trait_name: StringName in [&"sympathy", &"energy", &"courage"]:
			creature.set(trait_name, EcosystemSeed.pick(float(row.get(trait_name)) if row != null else -1.0))
		var xform := Transform3D(Basis.IDENTITY, at)
		var flat_target := Vector3(look_at_point.x, at.y, look_at_point.z)
		if not flat_target.is_equal_approx(at):
			xform = xform.looking_at(flat_target, Vector3.UP)
		_population.call(&"spawn", creature, xform, _enemies)
		return
	var enemy := _spawn(body_index, at, look_at_point)
	if enemy != null:
		enemy.set_meta(&"eco_level", level)
		enemy.set_meta(&"eco_sanity", sanity)
		enemy.set_meta(&"eco_zone", zone_id)

## Siembra en la zona elegida del HUD las cantidades por nivel, con el % de locos.
func _seed_zone() -> void:
	var zone := _zones.get_child(_zone_select.get_selected_id()) as Area3D
	var row := EcosystemSeed.new()
	row.zone_id = _zone_id(zone)
	var insane_ratio := _seed_insane.value / 100.0
	var type_index := _seed_type_select.selected
	var seed_type: Dictionary = _seed_types[type_index] if type_index >= 0 and type_index < _seed_types.size() else {}
	var total := 0
	for level_index in MAX_LEVEL:
		for i in int(_seed_counts[level_index].value):
			var insane := randf() < insane_ratio
			var at := _random_point_in(zone)
			_spawn_creature(zone, level_index + 1, 0.0 if insane else randf_range(0.5, 1.0), at,
					at + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)), row, seed_type)
			total += 1
	var type_name := _seed_type_select.get_item_text(type_index) if not seed_type.is_empty() else ""
	_log_line("Sembrados %d %s en la zona %s" % [total, type_name, _zone_id(zone)])

## Mata a uno al azar (o a todos) de la zona elegida, como si los matara alguien.
func _kill_in_zone(all: bool) -> void:
	var zone := _zones.get_child(_zone_select.get_selected_id()) as Area3D
	var victims: Array[GroundedEnemy] = []
	for child in _enemies.get_children():
		var enemy := child as GroundedEnemy
		if enemy != null and not enemy.is_queued_for_deletion() and enemy.health != null \
				and not enemy.health.is_dead() and _zone_contains(zone, enemy.global_position):
			victims.append(enemy)
	if victims.is_empty():
		_log_line("No hay nadie vivo en la zona %s" % _zone_id(zone))
		return
	if not all:
		var chosen: GroundedEnemy = victims.pick_random()
		victims.clear()
		victims.append(chosen)
	for enemy in victims:
		enemy.health.kill()

func _next_cycle() -> void:
	if _population == null or not _population.has_method(&"start_cycle"):
		_log_line("Sin EcosystemPopulation en la escena: no hay ciclos.")
		return
	_population.call(&"start_cycle")

func _connect_population() -> void:
	if _population == null:
		return
	if _population.has_signal(&"cycle_started"):
		_population.connect(&"cycle_started", func(cycle: int) -> void:
			_cycle = cycle
			_log_line("— ciclo %d —" % cycle))
	if _population.has_signal(&"creature_died"):
		_population.connect(&"creature_died", func(c: Resource) -> void:
			_log_line("muere %s (muertes: %d)" % [_creature_tag(c), int(c.get(&"deaths"))]))
	if _population.has_signal(&"creatures_fused"):
		_population.connect(&"creatures_fused", func(a: Resource, b: Resource, result: Resource) -> void:
			_log_line("FUSION %s + %s → %s" % [_creature_tag(a), _creature_tag(b), _creature_tag(result)]))
	if _population.has_signal(&"sanity_changed"):
		_population.connect(&"sanity_changed", func(c: Resource, old: float) -> void:
			_log_line("cordura %s: %d%% → %d%%" % [_creature_tag(c), roundi(old * 100.0),
					roundi(float(c.get(&"sanity")) * 100.0)]))

func _creature_tag(c: Resource) -> String:
	return "N%d#%d (zona %s)" % [int(c.get(&"level")), int(c.get(&"id")), c.get(&"zone_id")]

func _refresh_zone_stats() -> void:
	if _zone_stats == null:
		return
	var lines := PackedStringArray()
	for zone_node in _zones.get_children():
		var zone := zone_node as Area3D
		var counts: Array[int] = [0, 0, 0, 0, 0]
		var insane := 0
		var dead := 0
		var value := 0
		var ceiling := 0
		var zone_id := _zone_id(zone)
		if _population != null and _population.has_method(&"creatures_in"):
			# Las fichas, vivas y muertas: los muertos vuelven en el proximo ciclo.
			for creature: Resource in _population.call(&"creatures_in", zone_id):
				counts[clampi(int(creature.get(&"level")), 1, MAX_LEVEL) - 1] += 1
				if bool(creature.call(&"is_insane")):
					insane += 1
				if bool(creature.get(&"dead")):
					dead += 1
			value = int(_population.call(&"zone_value", zone_id))
			ceiling = int(_population.call(&"zone_ceiling", zone_id))
		else:
			for enemy in _living_in(zone):
				var level := clampi(_enemy_level(enemy), 1, MAX_LEVEL)
				counts[level - 1] += 1
				if _enemy_insane(enemy):
					insane += 1
			for i in MAX_LEVEL:
				value += counts[i] << i
			ceiling = _ceiling_for(value)
		var parts := PackedStringArray()
		for i in MAX_LEVEL:
			if counts[i] > 0:
				parts.append("N%d×%d" % [i + 1, counts[i]])
		lines.append("Zona %s: %s · locos %d · muertos %d · valor %d · techo N%d" % [zone_id,
				" ".join(parts) if not parts.is_empty() else "vacia", insane, dead, value, ceiling])
	_zone_stats.text = "\n".join(lines)
	_cycle_label.text = "Ciclo %d" % _cycle

## Techo de una zona: el nivel mas alto que se puede formar con su valor (N vale 2^(N-1)).
func _ceiling_for(value: int) -> int:
	var ceiling := 0
	for level in range(1, MAX_LEVEL + 1):
		if value >= 1 << (level - 1):
			ceiling = level
	return ceiling

func _living_in(zone: Area3D) -> Array[GroundedEnemy]:
	var result: Array[GroundedEnemy] = []
	for child in _enemies.get_children():
		var enemy := child as GroundedEnemy
		if enemy == null or enemy.is_queued_for_deletion() or _enemy_level(enemy) <= 0:
			continue
		if enemy.health != null and enemy.health.is_dead():
			continue
		if _enemy_zone(enemy) == _zone_id(zone):
			result.append(enemy)
	return result

func _enemy_level(enemy: GroundedEnemy) -> int:
	var creature: Object = enemy.get("creature") as Object if "creature" in enemy else null
	return int(creature.get(&"level")) if creature != null else int(enemy.get_meta(&"eco_level", 0))

func _enemy_insane(enemy: GroundedEnemy) -> bool:
	var creature: Object = enemy.get("creature") as Object if "creature" in enemy else null
	if creature != null:
		return bool(creature.call(&"is_insane"))
	return float(enemy.get_meta(&"eco_sanity", 1.0)) <= 0.0

func _enemy_zone(enemy: GroundedEnemy) -> StringName:
	var creature: Object = enemy.get("creature") as Object if "creature" in enemy else null
	return StringName(creature.get(&"zone_id")) if creature != null \
			else StringName(enemy.get_meta(&"eco_zone", &""))

func _zone_id(zone: Area3D) -> StringName:
	var declared: Variant = zone.get(&"zone_id")
	if declared != null and not StringName(declared).is_empty():
		return StringName(declared)
	return StringName(String(zone.name).trim_prefix("Zone"))

func _zone_box(zone: Area3D) -> CollisionShape3D:
	for child in zone.get_children():
		if child is CollisionShape3D and (child as CollisionShape3D).shape is BoxShape3D:
			return child
	return null

func _zone_center(zone: Area3D) -> Vector3:
	var box := _zone_box(zone)
	var center := box.global_position if box != null else zone.global_position
	return Vector3(center.x, _player_spawn.global_position.y, center.z)

func _zone_size(zone: Area3D) -> Vector3:
	var box := _zone_box(zone)
	return (box.shape as BoxShape3D).size if box != null else Vector3.ZERO

func _zone_contains(zone: Area3D, point: Vector3) -> bool:
	if zone.has_method(&"contains"):
		return bool(zone.call(&"contains", point))
	var local := point - _zone_center(zone)
	var half := _zone_size(zone) * 0.5
	return absf(local.x) <= half.x and absf(local.z) <= half.z

func _random_point_in(zone: Area3D) -> Vector3:
	# Adentro del borde de aviso: sembrado en la franja, arrancaria dandose vuelta.
	var half := _zone_size(zone) * 0.5 - Vector3.ONE * (_warning_margin() + eco_seed_margin)
	return _zone_center(zone) + Vector3(randf_range(-half.x, half.x), 0.0, randf_range(-half.z, half.z))

## Bordes visibles de la zona: el verdadero (contorno de su caja, opaco) y, adentro, el de aviso
## (traslucido, a `_warning_margin()` del verdadero: cerca del limite, volver). Y la letra de la zona
## flotando en el medio.
func _build_zone_border(zone: Area3D, color: Color) -> void:
	var box := _zone_box(zone)
	if box == null:
		return
	var size := (box.shape as BoxShape3D).size
	var y := _player_spawn.global_position.y + ZONE_BORDER_HEIGHT * 0.5
	var center := Vector3(box.global_position.x, y, box.global_position.z)
	_add_border_strips(zone, center, size, Color(color, 0.85), ZONE_BORDER_HEIGHT)
	var margin := _warning_margin()
	var inner := Vector3(size.x - margin * 2.0, size.y, size.z - margin * 2.0)
	if margin > 0.0 and inner.x > 0.0 and inner.z > 0.0:
		_add_border_strips(zone, center, inner, Color(color, 0.3), ZONE_BORDER_HEIGHT * 0.5)
	var letter := Label3D.new()
	letter.text = "Zona %s" % _zone_id(zone)
	letter.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	letter.font_size = 96
	letter.pixel_size = 0.01
	letter.modulate = color
	letter.outline_size = 16
	zone.add_child(letter)
	letter.global_position = Vector3(center.x, y + 5.0, center.z)

## Cuatro tiras sobre el piso en el contorno de un rectangulo de `size` (x, z) centrado en `center`.
func _add_border_strips(zone: Area3D, center: Vector3, size: Vector3, color: Color, height: float) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	var sides := [
		[Vector3(0, 0, -size.z * 0.5), Vector3(size.x, height, ZONE_BORDER_THICKNESS)],
		[Vector3(0, 0, size.z * 0.5), Vector3(size.x, height, ZONE_BORDER_THICKNESS)],
		[Vector3(-size.x * 0.5, 0, 0), Vector3(ZONE_BORDER_THICKNESS, height, size.z)],
		[Vector3(size.x * 0.5, 0, 0), Vector3(ZONE_BORDER_THICKNESS, height, size.z)],
	]
	for side: Array in sides:
		var mesh := BoxMesh.new()
		mesh.size = side[1]
		mesh.material = material
		var strip := MeshInstance3D.new()
		strip.mesh = mesh
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		zone.add_child(strip)
		strip.global_position = center + (side[0] as Vector3)

## Metros del borde de aviso: `zone_return_margin` del tuning de la poblacion si existe (lo usa la
## IA para volver), si no `eco_warning_margin`.
func _warning_margin() -> float:
	var tuning: Variant = _population.get(&"tuning") if _population != null else null
	if tuning is Object and "zone_return_margin" in tuning:
		return float((tuning as Object).get(&"zone_return_margin"))
	return eco_warning_margin

# --- HUD ---

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 16)
	panel.custom_minimum_size = Vector2(340, 0)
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
		title.text = ("▼ " if open else "▶ ") + "Prueba de IA (F10 vuelve al juego)"
		panel.reset_size()
	set_open.call(true)
	title.pressed.connect(func() -> void: set_open.call(not box.visible))

	_scenario_select = _add_select(box, "Escenario")
	for scenario: int in SCENARIO_LABELS:
		_scenario_select.add_item(SCENARIO_LABELS[scenario], scenario)
	_scenario_select.item_selected.connect(func(index: int) -> void:
		_scenario = _scenario_select.get_item_id(index) as Scenario
		_respawn()
		panel.reset_size())

	_enemy_select = _add_select(box, "Enemigo")
	for i in enemy_scenes.size():
		_enemy_select.add_item(_short_name(i) if enemy_scenes[i] != null else "-", i)
	# En la simulacion libre el selector solo elige el cuerpo de la proxima siembra: reiniciar
	# borraria lo sembrado.
	_enemy_select.item_selected.connect(func(_index: int) -> void:
		if _scenario != Scenario.ECO_FREE:
			_respawn())

	_hostility_select = _add_select(box, "Hostilidad")
	_hostility_select.add_item("Su escena", HOSTILITY_SCENE)
	for value: int in EnemyBase.Hostility.values():
		_hostility_select.add_item(String(EnemyBase.Hostility.keys()[value]).to_lower(), value)
	_hostility_select.item_selected.connect(_respawn.unbind(1))

	var time_select := _add_select(box, "Tiempo")
	for i in TIME_SCALES.size():
		time_select.add_item("x%s" % TIME_SCALES[i], i)
	time_select.item_selected.connect(func(index: int) -> void:
		Engine.time_scale = TIME_SCALES[index])

	var labels := CheckBox.new()
	labels.text = "Etiquetas de IA"
	labels.button_pressed = _labels_on
	labels.toggled.connect(_set_labels)
	box.add_child(labels)

	_pause_toggle = CheckBox.new()
	_pause_toggle.text = "Pausa: enemigos quietos (P)"
	_pause_toggle.toggled.connect(_set_paused)
	box.add_child(_pause_toggle)

	var player_on := CheckBox.new()
	player_on.text = "Player activo"
	player_on.button_pressed = _player_active
	box.add_child(player_on)
	var drone_hint := Label.new()
	drone_hint.text = "Dron: WASD vuela · E/Q sube/baja · Shift rapido · clic der. mira · rueda velocidad"
	drone_hint.add_theme_font_size_override("font_size", 11)
	drone_hint.visible = not _player_active
	box.add_child(drone_hint)
	player_on.toggled.connect(func(on: bool) -> void:
		_set_player_active(on)
		drone_hint.visible = not on
		panel.reset_size())

	var immortal := CheckBox.new()
	immortal.text = "Player inmortal"
	immortal.button_pressed = true
	immortal.toggled.connect(_set_player_immortal)
	box.add_child(immortal)

	var reset := Button.new()
	reset.text = "Reiniciar escenario (Retroceso)"
	reset.pressed.connect(_respawn)
	box.add_child(reset)

	_build_eco_hud(box)

	_log = Label.new()
	_log.add_theme_font_size_override("font_size", 12)
	_log.custom_minimum_size = Vector2(320, 0)
	box.add_child(_log)

	# Los controles no se quedan con el foco: el joypad y el teclado siguen siendo del Player.
	for control in box.find_children("*", "BaseButton", true, false):
		(control as BaseButton).focus_mode = Control.FOCUS_NONE

## Seccion del ecosistema: solo visible en los escenarios Eco*.
func _build_eco_hud(parent: Control) -> void:
	_eco_box = VBoxContainer.new()
	_eco_box.add_theme_constant_override("separation", 6)
	parent.add_child(_eco_box)
	_eco_box.add_child(HSeparator.new())

	_cycle_label = Label.new()
	_eco_box.add_child(_cycle_label)
	var cycle := Button.new()
	cycle.text = "Nuevo ciclo (muere el Player)"
	cycle.pressed.connect(_next_cycle)
	_eco_box.add_child(cycle)

	_zone_select = _add_select(_eco_box, "Zona")
	for i in _zones.get_child_count():
		_zone_select.add_item(String(_zone_id(_zones.get_child(i) as Area3D)), i)

	var kill_row := HBoxContainer.new()
	_eco_box.add_child(kill_row)
	var kill_one := Button.new()
	kill_one.text = "Matar uno al azar"
	kill_one.pressed.connect(_kill_in_zone.bind(false))
	kill_row.add_child(kill_one)
	var kill_all := Button.new()
	kill_all.text = "Matar todos"
	kill_all.pressed.connect(_kill_in_zone.bind(true))
	kill_row.add_child(kill_all)

	var seed_row := HBoxContainer.new()
	_eco_box.add_child(seed_row)
	for level in range(1, MAX_LEVEL + 1):
		var caption := Label.new()
		caption.text = "N%d" % level
		seed_row.add_child(caption)
		var count := _add_spin(seed_row, 0, 16, 1)
		count.value = 4 if level == 1 else 0
		_seed_counts.append(count)
	_seed_type_select = _add_select(_eco_box, "Tipo")
	_build_seed_types()
	var insane_row := HBoxContainer.new()
	_eco_box.add_child(insane_row)
	var insane_caption := Label.new()
	insane_caption.text = "% locos"
	insane_row.add_child(insane_caption)
	_seed_insane = _add_spin(insane_row, 0, 100, 10)
	_seed_insane.value = 50
	var seed_button := Button.new()
	seed_button.text = "Sembrar en la zona"
	seed_button.pressed.connect(_seed_zone)
	insane_row.add_child(seed_button)

	_zone_stats = Label.new()
	_zone_stats.add_theme_font_size_override("font_size", 12)
	_eco_box.add_child(_zone_stats)

## Tipos para sembrar: cada capsula pura (con la fila de su pareja consigo misma: veloz = veloz+veloz)
## y cada fila de dos capsulas distintas de `fusion_synergies`. Con cuerpo fijo se nombra cuerpo
## primero ("fuerte+veloz" = cuerpo fuerte con lo de la veloz) y nace con ese linaje; sin cuerpo fijo
## (veloz+intermedia) el cuerpo sale por moneda.
func _build_seed_types() -> void:
	var tuning: EcologyTuning = _population.get(&"tuning") if _population != null else null
	var rows: Array[FusionSynergy] = []
	if tuning != null:
		rows = tuning.fusion_synergies
	var names: Array[String] = []
	for scene in enemy_scenes:
		if scene == null or not scene.resource_path.contains("capsula_"):
			continue
		var own: FusionSynergy = null
		for row in rows:
			if row != null and row.matches(scene, scene):
				own = row
		_seed_types.append({bodies = [scene], synergy = own})
		names.append(_short_name_of(scene.resource_path))
	for row in rows:
		if row == null or row.parent_a == row.parent_b or not row.hybrid or not enemy_scenes.has(row.parent_a) \
				or not enemy_scenes.has(row.parent_b):
			continue
		var first := row.result if row.result != null else row.parent_a
		var second := row.parent_b if first == row.parent_a else row.parent_a
		var bodies: Array[PackedScene] = [first]
		if row.result == null:
			bodies.append(second)
		_seed_types.append({bodies = bodies, synergy = row})
		names.append(_short_name_of(first.resource_path) + "+" + _short_name_of(second.resource_path))
	for i in names.size():
		_seed_type_select.add_item(names[i], i)

func _add_spin(parent: Control, min_value: float, max_value: float, step: float) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = min_value
	spin.max_value = max_value
	spin.step = step
	# Solo flechas y rueda: si el campo de texto toma el foco, WASD dejaria de mover al Player. Sin
	# `editable = false`: el SpinBox lo lee de su LineEdit y con false ignora tambien las flechas.
	spin.focus_mode = Control.FOCUS_NONE
	spin.get_line_edit().focus_mode = Control.FOCUS_NONE
	parent.add_child(spin)
	return spin

func _add_select(parent: Control, caption: String) -> OptionButton:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = caption
	label.custom_minimum_size = Vector2(90, 0)
	row.add_child(label)
	var select := OptionButton.new()
	select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(select)
	return select

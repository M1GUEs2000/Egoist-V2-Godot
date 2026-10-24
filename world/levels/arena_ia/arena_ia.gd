extends Node3D
## Escena de prueba de la IA de enemigos (ver boveda: Escena Prueba IA). A diferencia de la arena de
## combos (F9), aca nada se fuerza: el Player se juega con control y camara reales, y los enemigos
## corren su arbol de LimboAI tal cual. La escena solo los pone en un escenario, muestra sobre cada
## uno que decidio y por que (AIDebugLabel) y lleva un log de sus cambios de estado.
##
## Se corre con F10 desde el juego (GameManager); F10 adentro vuelve a la main scene.

enum Scenario { DUEL, GROUP, MIXED, HIDDEN, FLEE, PATROL, DEFEND }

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

const SCENARIO_LABELS := {
	Scenario.DUEL: "Duelo: 1 enemigo de frente",
	Scenario.GROUP: "Grupo: varios del mismo tipo (turnos)",
	Scenario.MIXED: "Mixto: uno de cada tipo",
	Scenario.HIDDEN: "Escondido: tras la pared (vision y memoria)",
	Scenario.FLEE: "Huida: con poca vida (el proximo golpe tira la huida)",
	Scenario.PATROL: "Patrulla: lejos, sin verte",
	Scenario.DEFEND: "Defensa: sin esquive, bloquea de frente",
}
## Id del item "Su escena" del selector de hostilidad (los demas son EnemyBase.Hostility).
const HOSTILITY_SCENE := -1
const TIME_SCALES: Array[float] = [1.0, 0.5, 0.25]
const PLAYER_HEALTH := 100000.0
## Fraccion de vida a la que IA cruza la huida (GroundedEnemy.low_health_threshold por default).
const FLEE_HEALTH_FRACTION := 0.30

var _scenario := Scenario.DUEL
var _labels_on := true
## Enemigo -> ultimo AIState visto, para los que no emiten `ai_decision_changed`.
var _last_states: Dictionary = {}
## Enemigo -> nombre corto (el de la etiqueta y el log).
var _names: Dictionary = {}
var _log_entries: PackedStringArray = []
var _player_max_health := 0.0

var _scenario_select: OptionButton
var _enemy_select: OptionButton
var _hostility_select: OptionButton
var _log: Label

@onready var _player: Player = $Player
@onready var _enemies: Node3D = $Enemies
@onready var _player_spawn: Marker3D = $PlayerSpawn

func _ready() -> void:
	for body: Node in $Geometry.get_children():
		if body is StaticBody3D:
			(body as StaticBody3D).collision_layer = World.LAYER_WORLD
	_player_max_health = _player.health.max_health
	_build_hud()
	_set_player_immortal(true)
	_respawn()

func _exit_tree() -> void:
	Engine.time_scale = 1.0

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
	if key != null and key.pressed and not key.echo and key.keycode == KEY_BACKSPACE:
		_respawn()

func _respawn() -> void:
	for child in _enemies.get_children():
		# Renombrado y liberado sin sacarlo del arbol, como en la arena de combos: un ataque en curso
		# espera physics_frame y con get_tree() en null revienta.
		child.name = String(child.name) + "_old"
		child.queue_free()
	_last_states.clear()
	_names.clear()
	_player.global_position = _player_spawn.global_position
	_player.velocity = Vector3.ZERO
	_player.health.refill()
	var origin := _player_spawn.global_position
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
			# Detras de la pared del fondo, de espaldas: hay que rodearla para que te vea.
			var hidden_at := ($Geometry/BackWall as Node3D).global_position + Vector3.FORWARD * 4.0
			_spawn(picked, Vector3(hidden_at.x, origin.y, hidden_at.z), hidden_at + Vector3.FORWARD)
		Scenario.PATROL:
			for i in group_size:
				var angle := TAU * float(i) / float(group_size)
				var at := origin + Vector3(cos(angle), 0.0, sin(angle)) * patrol_radius
				_spawn(picked, at, at + Vector3(sin(angle), 0.0, -cos(angle)))
	_log_line("— %s —" % SCENARIO_LABELS[_scenario])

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
	var flat_target := Vector3(look_at_point.x, at.y, look_at_point.z)
	if not flat_target.is_equal_approx(at):
		enemy.look_at(flat_target, Vector3.UP)
	var title := "%s#%d" % [_short_name(scene_index), _enemies.get_child_count()]
	_names[enemy] = title
	var label := AIDebugLabel.new()
	label.setup(enemy, title)
	label.visible = _labels_on
	enemy.add_child(label)
	if enemy.has_signal(&"ai_decision_changed"):
		enemy.connect(&"ai_decision_changed",
				func(old_state: int, new_state: int, reason: String) -> void:
					_log_transition(enemy, old_state, new_state, reason))
	else:
		_last_states[enemy] = enemy.ai_state
	return enemy

func _short_name(scene_index: int) -> String:
	return enemy_scenes[scene_index].resource_path.get_file().get_basename() \
			.trim_prefix("capsula_").trim_suffix("_enemy")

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
		_respawn())

	_enemy_select = _add_select(box, "Enemigo")
	for i in enemy_scenes.size():
		_enemy_select.add_item(_short_name(i) if enemy_scenes[i] != null else "-", i)
	_enemy_select.item_selected.connect(_respawn.unbind(1))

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

	var immortal := CheckBox.new()
	immortal.text = "Player inmortal"
	immortal.button_pressed = true
	immortal.toggled.connect(_set_player_immortal)
	box.add_child(immortal)

	var reset := Button.new()
	reset.text = "Reiniciar escenario (Retroceso)"
	reset.pressed.connect(_respawn)
	box.add_child(reset)

	_log = Label.new()
	_log.add_theme_font_size_override("font_size", 12)
	_log.custom_minimum_size = Vector2(320, 0)
	box.add_child(_log)

	# Los controles no se quedan con el foco: el joypad y el teclado siguen siendo del Player.
	for control in box.find_children("*", "BaseButton", true, false):
		(control as BaseButton).focus_mode = Control.FOCUS_NONE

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

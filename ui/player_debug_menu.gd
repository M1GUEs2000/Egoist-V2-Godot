class_name PlayerDebugMenu extends CanvasLayer
## F3: abre o cierra un menu de debug arriba a la izquierda para probar habilidades del Player:
##   - Dashes en tierra (PlayerTuning.dash_max_charges) y en el aire (air_dash_max_charges): − / +.
##   - Doble salto (Player.double_jump_enabled) y Brazo (PlayerArm.enabled): casillas.
## Los numeros se escriben en el PlayerTuning cargado en memoria: duran hasta cerrar el juego y no
## se guardan en el .tres. Las casillas viven en el Player, asi que vuelven a prenderse si la escena
## se recarga. El Player se busca por el grupo "player" cada vez, porque F9/F10 cambian de escena.
## Lo agrega GameManager.

const TOGGLE_KEY := KEY_F3
const MAX_COUNT := 10

var _panel: PanelContainer
var _ground_label: Label
var _air_label: Label
var _double_jump_check: CheckBox
var _arm_check: CheckBox

func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_panel()
	_panel.visible = false

func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != TOGGLE_KEY:
		return
	_panel.visible = not _panel.visible
	if _panel.visible:
		_refresh()
	get_viewport().set_input_as_handled()

func _player() -> Player:
	return get_tree().get_first_node_in_group("player") as Player

func _build_panel() -> void:
	var anchor := MarginContainer.new()
	anchor.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	anchor.add_theme_constant_override("margin_top", 16)
	anchor.add_theme_constant_override("margin_left", 16)
	add_child(anchor)

	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.7)
	style.set_content_margin_all(12.0)
	style.set_corner_radius_all(6)
	_panel.add_theme_stylebox_override("panel", style)
	anchor.add_child(_panel)

	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	_panel.add_child(list)
	var title := Label.new()
	title.text = "Player  (F3 cierra)"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	list.add_child(title)
	_ground_label = Label.new()
	list.add_child(_make_counter("Dashes en tierra", _ground_label, _on_ground_step))
	_air_label = Label.new()
	list.add_child(_make_counter("Dashes en el aire", _air_label, _on_air_step))
	_double_jump_check = _make_check("Doble salto", _on_double_jump_toggled)
	list.add_child(_double_jump_check)
	_arm_check = _make_check("Brazo", _on_arm_toggled)
	list.add_child(_arm_check)

func _make_counter(text: String, value_label: Label, on_step: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var name_label := Label.new()
	name_label.text = text
	name_label.custom_minimum_size.x = 150.0
	row.add_child(name_label)
	row.add_child(_make_button("−", on_step.bind(-1)))
	value_label.custom_minimum_size.x = 28.0
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(value_label)
	row.add_child(_make_button("+", on_step.bind(1)))
	return row

func _make_button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(28.0, 0.0)
	button.focus_mode = Control.FOCUS_NONE  # el gamepad sigue moviendo al Player, no el menu
	button.pressed.connect(on_pressed)
	return button

func _make_check(text: String, on_toggled: Callable) -> CheckBox:
	var check := CheckBox.new()
	check.text = text
	check.focus_mode = Control.FOCUS_NONE
	check.toggled.connect(on_toggled)
	return check

## Pone los controles con los valores del Player actual sin disparar sus señales.
func _refresh() -> void:
	var player := _player()
	_panel.modulate.a = 1.0 if player != null else 0.5
	if player == null:
		_ground_label.text = "-"
		_air_label.text = "-"
		return
	_ground_label.text = str(player.tuning.dash_max_charges)
	_air_label.text = str(player.tuning.air_dash_max_charges)
	_double_jump_check.set_pressed_no_signal(player.double_jump_enabled)
	_arm_check.set_pressed_no_signal(player.arm.enabled)

func _on_ground_step(delta: int) -> void:
	var player := _player()
	if player == null:
		return
	player.tuning.dash_max_charges = clampi(player.tuning.dash_max_charges + delta, 0, MAX_COUNT)
	player.dash.refresh_charges()
	_refresh()

func _on_air_step(delta: int) -> void:
	var player := _player()
	if player == null:
		return
	player.tuning.air_dash_max_charges = clampi(player.tuning.air_dash_max_charges + delta, 0,
			MAX_COUNT)
	player.dash.refresh_charges()
	_refresh()

func _on_double_jump_toggled(on: bool) -> void:
	var player := _player()
	if player == null:
		return
	player.double_jump_enabled = on
	player.double_jump_changed.emit(player.has_double_jump())

func _on_arm_toggled(on: bool) -> void:
	var player := _player()
	if player == null:
		return
	player.arm.enabled = on

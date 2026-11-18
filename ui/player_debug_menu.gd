class_name PlayerDebugMenu extends CanvasLayer
## F3: ajusta las habilidades del Player y guarda los cambios por usuario.

signal visibility_toggled(open: bool)

const TOGGLE_KEY := KEY_F3
const MAX_COUNT := 10
const RUN_ANIMATION_MAX_PERCENT := 200.0
const RUN_ANIMATION_SETTING := "run_animation_speed_percent"
const SETTINGS_PATH := "user://player_debug.cfg"
const SETTINGS_SECTION := "player"

var _settings := ConfigFile.new()
var _panel: PanelContainer
var _ground_label: Label
var _air_label: Label
var _double_jump_check: CheckBox
var _arm_check: CheckBox
var _wall_bounce_check: CheckBox
var _landing_roll_check: CheckBox
var _run_animation_slider: HSlider
var _run_animation_value: Label

func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_panel()
	_panel.visible = false
	var error := _settings.load(SETTINGS_PATH)
	if error != OK and error != ERR_FILE_NOT_FOUND:
		push_warning("F3: no se pudieron leer los ajustes (%s)." % error_string(error))
	get_tree().scene_changed.connect(_apply_settings)
	_apply_settings.call_deferred()

func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != TOGGLE_KEY:
		return
	_panel.visible = not _panel.visible
	if _panel.visible:
		_refresh()
	visibility_toggled.emit(_panel.visible)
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
	_wall_bounce_check = _make_check("Wall Bounce", _on_wall_bounce_toggled)
	list.add_child(_wall_bounce_check)
	_landing_roll_check = _make_check("Landing Roll", _on_landing_roll_toggled)
	list.add_child(_landing_roll_check)

	var run_title := Label.new()
	run_title.text = "Velocidad animación de correr"
	list.add_child(run_title)
	var run_row := HBoxContainer.new()
	list.add_child(run_row)
	_run_animation_slider = HSlider.new()
	_run_animation_slider.max_value = RUN_ANIMATION_MAX_PERCENT
	_run_animation_slider.step = 1.0
	_run_animation_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_run_animation_slider.focus_mode = Control.FOCUS_NONE
	_run_animation_slider.scrollable = false
	_run_animation_slider.value_changed.connect(_on_run_animation_changed)
	_run_animation_slider.drag_ended.connect(_on_run_animation_drag_ended)
	run_row.add_child(_run_animation_slider)
	_run_animation_value = Label.new()
	_run_animation_value.custom_minimum_size.x = 50.0
	_run_animation_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	run_row.add_child(_run_animation_value)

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
	_run_animation_slider.editable = player != null
	if player == null:
		_ground_label.text = "-"
		_air_label.text = "-"
		_run_animation_value.text = "-"
		return
	_ground_label.text = str(player.tuning.dash_max_charges)
	_air_label.text = str(player.tuning.air_dash_max_charges)
	_double_jump_check.set_pressed_no_signal(player.double_jump_enabled)
	_arm_check.set_pressed_no_signal(player.arm.enabled)
	_wall_bounce_check.set_pressed_no_signal(player.wall_bounce_enabled)
	_landing_roll_check.set_pressed_no_signal(player.tuning.landing_roll_enabled)
	_run_animation_slider.set_value_no_signal(player.tuning.run_animation_speed_percent)
	_run_animation_value.text = "%d%%" % roundi(_run_animation_slider.value)

func _apply_settings() -> void:
	var player := _player()
	if player == null:
		_refresh()
		return
	player.tuning.dash_max_charges = clampi(int(_settings.get_value(SETTINGS_SECTION,
			"dash_max_charges", player.tuning.dash_max_charges)), 0, MAX_COUNT)
	player.tuning.air_dash_max_charges = clampi(int(_settings.get_value(SETTINGS_SECTION,
			"air_dash_max_charges", player.tuning.air_dash_max_charges)), 0, MAX_COUNT)
	player.dash.refresh_charges()
	player.double_jump_enabled = bool(_settings.get_value(SETTINGS_SECTION, "double_jump",
			player.double_jump_enabled))
	player.double_jump_changed.emit(player.has_double_jump())
	player.arm.enabled = bool(_settings.get_value(SETTINGS_SECTION, "arm", player.arm.enabled))
	player.wall_bounce_enabled = bool(_settings.get_value(SETTINGS_SECTION, "wall_bounce",
			player.wall_bounce_enabled))
	player.tuning.landing_roll_enabled = bool(_settings.get_value(SETTINGS_SECTION, "landing_roll",
			player.tuning.landing_roll_enabled))
	player.tuning.run_animation_speed_percent = clampf(float(_settings.get_value(SETTINGS_SECTION,
			RUN_ANIMATION_SETTING, player.tuning.run_animation_speed_percent)),
			0.0, RUN_ANIMATION_MAX_PERCENT)
	_refresh()

func _save_setting(key: String, value: Variant) -> void:
	_settings.set_value(SETTINGS_SECTION, key, value)
	var error := _settings.save(SETTINGS_PATH)
	if error != OK:
		push_warning("F3: no se pudo guardar el ajuste (%s)." % error_string(error))

func _on_ground_step(delta: int) -> void:
	var player := _player()
	if player == null:
		return
	player.tuning.dash_max_charges = clampi(player.tuning.dash_max_charges + delta, 0, MAX_COUNT)
	player.dash.refresh_charges()
	_save_setting("dash_max_charges", player.tuning.dash_max_charges)
	_refresh()

func _on_air_step(delta: int) -> void:
	var player := _player()
	if player == null:
		return
	player.tuning.air_dash_max_charges = clampi(player.tuning.air_dash_max_charges + delta, 0,
			MAX_COUNT)
	player.dash.refresh_charges()
	_save_setting("air_dash_max_charges", player.tuning.air_dash_max_charges)
	_refresh()

func _on_double_jump_toggled(on: bool) -> void:
	var player := _player()
	if player == null:
		return
	player.double_jump_enabled = on
	player.double_jump_changed.emit(player.has_double_jump())
	_save_setting("double_jump", on)

func _on_arm_toggled(on: bool) -> void:
	var player := _player()
	if player == null:
		return
	player.arm.enabled = on
	_save_setting("arm", on)

func _on_wall_bounce_toggled(on: bool) -> void:
	var player := _player()
	if player == null:
		return
	player.wall_bounce_enabled = on
	_save_setting("wall_bounce", on)

func _on_landing_roll_toggled(on: bool) -> void:
	var player := _player()
	if player == null:
		return
	player.tuning.landing_roll_enabled = on
	if not on:
		player.landing_roll.cancel()
	_save_setting("landing_roll", on)
	_refresh()

func _on_run_animation_changed(percent: float) -> void:
	var player := _player()
	if player == null:
		return
	player.tuning.run_animation_speed_percent = percent
	_run_animation_value.text = "%d%%" % roundi(percent)

func _on_run_animation_drag_ended(value_changed: bool) -> void:
	if value_changed:
		_save_setting(RUN_ANIMATION_SETTING, _run_animation_slider.value)

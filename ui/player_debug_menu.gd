class_name PlayerDebugMenu extends CanvasLayer
## F3: ajusta las habilidades del Player y guarda los cambios por usuario.

signal visibility_toggled(open: bool)

const TOGGLE_KEY := KEY_F3
const MAX_COUNT := 10
const RUN_ANIMATION_MAX_PERCENT := 200.0
const RUN_ANIMATION_SETTING := "run_animation_speed_percent"
const SETTINGS_PATH := "user://player_debug.cfg"
const SETTINGS_SECTION := "player"
const SPIN_FOUR_EXITS_SETTING := "spin_bar_four_exits"
const SPIN_EXIT_MAX_DEGREES := 180.0
## Anchos de las 4 salidas del tubo negro (ArmTuning) -> nombre en el menu. Se guardan con el mismo
## nombre de la propiedad.
const SPIN_EXIT_LABELS := {
	"spin_bar_exit_forward_degrees": "Adelante",
	"spin_bar_exit_up_degrees": "Arriba",
	"spin_bar_exit_back_degrees": "Atrás",
	"spin_bar_exit_down_degrees": "Abajo",
}
const WALL_SLIDE_ANIMATION_MAX_PERCENT := 300.0
## Cadencia del clip del wall slide (PlayerTuning) a la rapidez minima y maxima del slide -> nombre
## en el menu. Se guardan con el mismo nombre de la propiedad.
const WALL_SLIDE_ANIMATION_LABELS := {
	"wall_slide_animation_speed_min_percent": "Vel. mínima",
	"wall_slide_animation_speed_max_percent": "Vel. máxima",
}
const SHIMMY_ANIMATION_MAX_PERCENT := 300.0
## Cadencia del clip de shimmy (ArmTuning) con el stick apenas inclinado y a fondo -> nombre en el
## menu. Se guardan con el mismo nombre de la propiedad.
const SHIMMY_ANIMATION_LABELS := {
	"ledge_shimmy_animation_speed_min_percent": "Vel. mínima",
	"ledge_shimmy_animation_speed_max_percent": "Vel. máxima",
}
## Cuanto se acerca el maniqui a la pared haciendo shimmy (ArmTuning, metros).
const SHIMMY_WALL_OFFSET_PROPERTY := "ledge_shimmy_visual_wall_offset"
const SHIMMY_WALL_OFFSET_MAX := 1.0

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
var _spin_four_exits_check: CheckBox
## Sliders que escriben directo un knob de tuning (salidas del tubo, animacion del wall slide):
## nombre de la propiedad -> su slider / su etiqueta con el valor.
var _tuning_sliders := {}
var _tuning_values := {}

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

	var spin_title := Label.new()
	spin_title.text = "Tubo negro"
	list.add_child(spin_title)
	_spin_four_exits_check = _make_check("4 salidas + flecha", _on_spin_four_exits_toggled)
	list.add_child(_spin_four_exits_check)
	for property: String in SPIN_EXIT_LABELS:
		list.add_child(_make_tuning_row(property, SPIN_EXIT_LABELS[property], SPIN_EXIT_MAX_DEGREES,
				5.0))

	var wall_slide_title := Label.new()
	wall_slide_title.text = "Velocidad animación de wall slide"
	list.add_child(wall_slide_title)
	for property: String in WALL_SLIDE_ANIMATION_LABELS:
		list.add_child(_make_tuning_row(property, WALL_SLIDE_ANIMATION_LABELS[property],
				WALL_SLIDE_ANIMATION_MAX_PERCENT, 1.0))

	var shimmy_title := Label.new()
	shimmy_title.text = "Velocidad animación de shimmy"
	list.add_child(shimmy_title)
	for property: String in SHIMMY_ANIMATION_LABELS:
		list.add_child(_make_tuning_row(property, SHIMMY_ANIMATION_LABELS[property],
				SHIMMY_ANIMATION_MAX_PERCENT, 1.0))
	list.add_child(_make_tuning_row(SHIMMY_WALL_OFFSET_PROPERTY, "Pegado pared",
			SHIMMY_WALL_OFFSET_MAX, 0.01))

## Fila de un knob de tuning: nombre, slider y el valor.
func _make_tuning_row(property: String, text: String, max_value: float, step: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	var name_label := Label.new()
	name_label.text = text
	name_label.custom_minimum_size.x = 90.0
	row.add_child(name_label)
	var slider := HSlider.new()
	slider.max_value = max_value
	slider.step = step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.focus_mode = Control.FOCUS_NONE
	slider.scrollable = false
	slider.value_changed.connect(_on_tuning_slider_changed.bind(property))
	slider.drag_ended.connect(_on_tuning_slider_drag_ended.bind(property))
	row.add_child(slider)
	var value_label := Label.new()
	value_label.custom_minimum_size.x = 50.0
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	_tuning_sliders[property] = slider
	_tuning_values[property] = value_label
	return row

## De que recurso es el knob: los del wall slide son del Player; las salidas del tubo y el shimmy,
## del Brazo.
func _tuning_owner(player: Player, property: String) -> Resource:
	return player.tuning if WALL_SLIDE_ANIMATION_LABELS.has(property) else player.arm.tuning

func _format_tuning_value(property: String, value: float) -> String:
	if property == SHIMMY_WALL_OFFSET_PROPERTY:
		return "%.2f m" % value
	var is_percent := WALL_SLIDE_ANIMATION_LABELS.has(property) \
			or SHIMMY_ANIMATION_LABELS.has(property)
	return ("%d%%" if is_percent else "%d°") % roundi(value)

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
	for property: String in _tuning_sliders:
		(_tuning_sliders[property] as HSlider).editable = player != null
	if player == null:
		_ground_label.text = "-"
		_air_label.text = "-"
		_run_animation_value.text = "-"
		for property: String in _tuning_values:
			(_tuning_values[property] as Label).text = "-"
		return
	_ground_label.text = str(player.tuning.dash_max_charges)
	_air_label.text = str(player.tuning.air_dash_max_charges)
	_double_jump_check.set_pressed_no_signal(player.double_jump_enabled)
	_arm_check.set_pressed_no_signal(player.arm.enabled)
	_wall_bounce_check.set_pressed_no_signal(player.wall_bounce_enabled)
	_landing_roll_check.set_pressed_no_signal(player.tuning.landing_roll_enabled)
	_run_animation_slider.set_value_no_signal(player.tuning.run_animation_speed_percent)
	_run_animation_value.text = "%d%%" % roundi(_run_animation_slider.value)
	_spin_four_exits_check.set_pressed_no_signal(player.arm.tuning.spin_bar_four_exits)
	for property: String in _tuning_sliders:
		var value: float = _tuning_owner(player, property).get(property)
		(_tuning_sliders[property] as HSlider).set_value_no_signal(value)
		(_tuning_values[property] as Label).text = _format_tuning_value(property, value)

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
	player.arm.tuning.spin_bar_four_exits = bool(_settings.get_value(SETTINGS_SECTION,
			SPIN_FOUR_EXITS_SETTING, player.arm.tuning.spin_bar_four_exits))
	for property: String in _tuning_sliders:
		var tuning := _tuning_owner(player, property)
		tuning.set(property, clampf(float(_settings.get_value(SETTINGS_SECTION, property,
				tuning.get(property))), 0.0, (_tuning_sliders[property] as HSlider).max_value))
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

func _on_spin_four_exits_toggled(on: bool) -> void:
	var player := _player()
	if player == null:
		return
	player.arm.tuning.spin_bar_four_exits = on
	_save_setting(SPIN_FOUR_EXITS_SETTING, on)

func _on_tuning_slider_changed(value: float, property: String) -> void:
	var player := _player()
	if player == null:
		return
	_tuning_owner(player, property).set(property, value)
	(_tuning_values[property] as Label).text = _format_tuning_value(property, value)

func _on_tuning_slider_drag_ended(value_changed: bool, property: String) -> void:
	if value_changed:
		_save_setting(property, (_tuning_sliders[property] as HSlider).value)

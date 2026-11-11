class_name DummyDebugMenu extends CanvasLayer
## F4: configura el tipo del dummy de entrenamiento para practicar Brazo-link.

const TOGGLE_KEY := KEY_F4

var _panel: PanelContainer
var _types: OptionButton
var _status: Label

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
	list.add_theme_constant_override("separation", 8)
	_panel.add_child(list)
	var title := Label.new()
	title.text = "Dummy  (F4 cierra)"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	list.add_child(title)
	_types = OptionButton.new()
	_types.add_item("Veloz", 0)
	_types.add_item("Intermedio", 1)
	_types.add_item("Pesado", 2)
	_types.focus_mode = Control.FOCUS_NONE
	_types.item_selected.connect(_on_type_selected)
	list.add_child(_types)
	_status = Label.new()
	list.add_child(_status)

func _dummies() -> Array[Node]:
	return get_tree().get_nodes_in_group("training_dummy")

func _refresh() -> void:
	var dummies := _dummies()
	_types.disabled = dummies.is_empty()
	if dummies.is_empty():
		_status.text = "No hay dummy en esta escena."
		return
	_types.select(int(dummies[0].get("dummy_type")))
	_update_hint()

func _on_type_selected(index: int) -> void:
	for dummy: Node in _dummies():
		dummy.set("dummy_type", index)
	_update_hint()

func _update_hint() -> void:
	_status.text = "Brazo-link: vas hacia el dummy." if _types.get_selected_id() == 2 \
			else "Brazo-link: el dummy viene hacia ti."

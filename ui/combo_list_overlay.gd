class_name ComboListOverlay extends CanvasLayer
## F1: muestra u oculta, arriba a la derecha, la lista de combos de la Espada en dos columnas
## (Terrestres / Aereos). La lista NO esta escrita a mano: se arma recorriendo los AttackSequence de
## SwordTuning (pasos, ramas por espera y por boton Y), asi que cambiar un combo en el inspector
## cambia lo que se ve aca. La agrega GameManager; vive en todas las escenas y tambien en pausa.

const SWORD_TUNING_PATH := "res://data/weapons/sword/sword_tuning.tres"
const TOGGLE_KEY := KEY_F1
const WAIT_TOKEN := "espera"
## Combos tocados en la tanda de cambios en curso: salen con "* " adelante para que Tutupa sepa cuales
## probar. Se vacia cuando los aprueba jugando. Clave = "tierra"/"aire" + el texto del combo.
const CHANGED := {
	"aire": ["X X X", "X X espera X X", "X X espera X espera X",
		"Y Y Y", "Y Y espera Y Y", "Y Y espera Y espera Y"],
	"tierra": ["X X X X", "X X espera X X", "X X X espera X",
		"Y Y Y Y", "Y Y espera Y Y", "Y Y Y espera Y"],
}

var _panel: PanelContainer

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
		_fill_lists()
	get_viewport().set_input_as_handled()

func _build_panel() -> void:
	var anchor := MarginContainer.new()
	anchor.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	anchor.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	anchor.add_theme_constant_override("margin_top", 16)
	anchor.add_theme_constant_override("margin_right", 16)
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(anchor)

	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.7)
	style.set_content_margin_all(12.0)
	style.set_corner_radius_all(6)
	_panel.add_theme_stylebox_override("panel", style)
	anchor.add_child(_panel)

func _fill_lists() -> void:
	for child in _panel.get_children():
		child.queue_free()
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	_panel.add_child(root)
	root.add_child(_make_label("Combos de la Espada  (F1 cierra)", 18, Color(1.0, 0.85, 0.4)))
	root.add_child(_make_label("* = cambiado, falta probarlo", 13, Color(1.0, 0.6, 0.3)))
	root.add_child(_make_label("X/Y se pueden alternar: conservan el golpe y la rama.", 13, Color.WHITE))

	var tuning := load(SWORD_TUNING_PATH) as SwordTuning
	if tuning == null:
		root.add_child(_make_label("No se pudo cargar " + SWORD_TUNING_PATH, 14, Color.RED))
		return
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	root.add_child(columns)
	var ground := _combos_of(tuning.ground_combo, "X")
	ground.append_array(_combos_of(tuning.heavy_ground_combo, "Y"))
	var air := _combos_of(tuning.air_combo, "X")
	air.append_array(_combos_of(tuning.heavy_air_combo, "Y"))
	columns.add_child(_make_column("Terrestres", ground, CHANGED["tierra"]))
	columns.add_child(_make_column("Aereos", air, CHANGED["aire"]))

func _make_column(title: String, combos: Array[String], changed: Array) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	column.add_child(_make_label(title, 16, Color(0.6, 0.85, 1.0)))
	if combos.is_empty():
		column.add_child(_make_label("(ninguno)", 14, Color(0.7, 0.7, 0.7)))
	for combo in combos:
		if changed.has(combo):
			column.add_child(_make_label("* " + combo, 14, Color(1.0, 0.6, 0.3)))
		else:
			column.add_child(_make_label(combo, 14, Color.WHITE))
	return column

func _make_label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

## Todas las cadenas completas de `sequence` como texto ("X X espera Y X Y"). Una cadena que es el
## comienzo de otra no se lista aparte: "Y Y espera X" queda dentro de "Y Y espera X Y X X".
func _combos_of(sequence: AttackSequence, starter: String) -> Array[String]:
	var found: Array[String] = []
	if sequence == null or sequence.steps.is_empty():
		return found
	var paths: Array[PackedStringArray] = []
	_walk(sequence.steps, 0, PackedStringArray(), starter, false, paths)
	for path in paths:
		var text := " ".join(path)
		if not found.has(text):
			found.append(text)
	var complete: Array[String] = []
	for text in found:
		var is_prefix := false
		for other in found:
			if other != text and other.begins_with(text + " "):
				is_prefix = true
				break
		if not is_prefix:
			complete.append(text)
	return complete

## Recorre `steps` desde `index` acumulando los botones en `path`. Cada rama del paso (espera +
## Y, espera, Y) reemplaza lo que seguia, igual que AttackSequenceRunner; `no_press` = el paso
## anterior era `auto_advance` y este sale sin tap.
func _walk(steps: Array[AttackStep], index: int, path: PackedStringArray, last_button: String,
		no_press: bool, out: Array[PackedStringArray]) -> void:
	if index >= steps.size():
		out.append(path)
		return
	var step := steps[index]
	if step == null or step.repeat == 0:
		_walk(steps, index + 1, path, last_button, no_press, out)
		return
	var here := path.duplicate()
	var button := step.button if step.button == "X" or step.button == "Y" else last_button
	if not no_press:
		here.append(button)
	var skip_press := step.auto_advance
	if not step.wait_y_steps.is_empty():
		_walk(step.wait_y_steps, 0, _with(here, WAIT_TOKEN), "Y", false, out)
	if not step.wait_steps.is_empty():
		_walk(step.wait_steps, 0, _with(here, WAIT_TOKEN), button, false, out)
	if not step.y_steps.is_empty():
		_walk(step.y_steps, 0, here, "Y", false, out)
	_walk(steps, index + 1, here, button, skip_press, out)

func _with(path: PackedStringArray, token: String) -> PackedStringArray:
	var copy := path.duplicate()
	copy.append(token)
	return copy

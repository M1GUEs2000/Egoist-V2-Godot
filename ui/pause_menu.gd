class_name PauseMenu extends CanvasLayer
## Menu de pausa (accion `pause`: Escape / Start). Pausa el juego por GameManager y deja elegir, por
## gesto, que variante usa la Espada (ver Sword.LOADOUT_SLOTS y SwordMove). Solo escucha y le pide
## cambios al arma: no decide gameplay.
##
## Vive en player.tscn y no en el HUD: el HUD no esta en todos los niveles (la main scene no lo
## tiene), el Player si. process_mode ALWAYS (en el .tscn): es lo unico que procesa con el arbol
## pausado.

const SECTION_TAPS := "Taps direccionales"
const SECTION_CHARGED := "Cargados"
const CHARGED_PREFIX := "charged_"
const SECTION_COLOR := Color(0.75, 0.8, 0.9)
const OPTION_MIN_WIDTH := 240.0

var _player: Player
var _sword: Sword

@onready var _title_label: Label = %TitleLabel
@onready var _main_page: VBoxContainer = %MainPage
@onready var _sword_page: VBoxContainer = %SwordPage
@onready var _sword_button: Button = %SwordButton
@onready var _resume_button: Button = %ResumeButton
@onready var _back_button: Button = %BackButton
@onready var _rows: GridContainer = %Rows

func _ready() -> void:
	visible = false
	_sword_button.pressed.connect(_show_sword_page)
	_resume_button.pressed.connect(close)
	_back_button.pressed.connect(_show_main_page)
	call_deferred("_bind_player")

## El Player es el dueño de la escena (player.tscn). Diferido: sus armas se enganchan en su _ready.
func _bind_player() -> void:
	setup(owner as Player)

func setup(player: Player) -> void:
	_player = player
	_sword = null
	if _player == null or _player.combat == null:
		return
	for weapon in _player.combat.available_weapons():
		if weapon is Sword:
			_sword = weapon as Sword
			break

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if visible:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()
	elif visible and event.is_action_pressed("ui_cancel"):
		if _sword_page.visible:
			_show_main_page()
		else:
			close()
		get_viewport().set_input_as_handled()

func open() -> void:
	# Muerto o en transicion no hay pausa: no se pisa ese estado.
	if GameManager.state != GameManager.State.PLAYING:
		return
	GameManager.set_state(GameManager.State.PAUSED)
	visible = true
	_show_main_page()

func close() -> void:
	visible = false
	if GameManager.state == GameManager.State.PAUSED:
		GameManager.set_state(GameManager.State.PLAYING)

func _show_main_page() -> void:
	_title_label.text = "PAUSA"
	_sword_page.visible = false
	_main_page.visible = true
	_sword_button.disabled = _sword == null
	if _sword_button.disabled:
		_resume_button.grab_focus()
	else:
		_sword_button.grab_focus()

func _show_sword_page() -> void:
	if _sword == null:
		return
	_title_label.text = "ESPADA"
	_main_page.visible = false
	_sword_page.visible = true
	_rebuild_rows()

## Una fila por gesto: etiqueta + OptionButton con "Actual" y sus variantes. Un gesto sin variantes
## queda deshabilitado, pero se ve para saber que existe el slot.
func _rebuild_rows() -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var first_option: OptionButton = null
	var section := ""
	for slot in _sword.loadout_slots():
		var slot_section := SECTION_CHARGED if String(slot).begins_with(CHARGED_PREFIX) \
				else SECTION_TAPS
		if slot_section != section:
			section = slot_section
			_add_section_header(section)
		var label := Label.new()
		label.text = _sword.loadout_label(slot)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_rows.add_child(label)
		var option := OptionButton.new()
		option.custom_minimum_size = Vector2(OPTION_MIN_WIDTH, 0.0)
		for option_name in _sword.loadout_option_names(slot):
			option.add_item(option_name)
		option.select(_sword.loadout_choice(slot))
		option.disabled = option.item_count <= 1
		option.item_selected.connect(_on_option_selected.bind(slot))
		_rows.add_child(option)
		if first_option == null and not option.disabled:
			first_option = option
	if first_option != null:
		first_option.grab_focus()
	else:
		_back_button.grab_focus()

func _add_section_header(text: String) -> void:
	var header := Label.new()
	header.text = text
	header.add_theme_color_override("font_color", SECTION_COLOR)
	_rows.add_child(header)
	_rows.add_child(Control.new())

func _on_option_selected(index: int, slot: StringName) -> void:
	if _sword != null:
		_sword.set_loadout_choice(slot, index)

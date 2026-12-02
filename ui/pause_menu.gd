class_name PauseMenu extends CanvasLayer
## Menu de pausa (accion `pause`: Escape / Start). Pausa el juego por GameManager. Solo escucha: no
## decide gameplay.
##
## Vive en player.tscn y no en el HUD: el HUD no esta en todos los niveles (la main scene no lo
## tiene), el Player si. process_mode ALWAYS (en el .tscn): es lo unico que procesa con el arbol
## pausado.

## Acciones que, sin nada enfocado, devuelven el foco al boton de reanudar. Con joystick no hay otra
## forma de recuperarlo si un clic del mouse lo solto.
const FOCUS_RECOVER_ACTIONS: Array[StringName] = [
	&"ui_accept", &"ui_up", &"ui_down", &"ui_left", &"ui_right",
]

@onready var _resume_button: Button = %ResumeButton

func _ready() -> void:
	visible = false
	_resume_button.pressed.connect(close)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if visible:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()
	elif not visible:
		return
	elif event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
	elif get_viewport().gui_get_focus_owner() == null and _is_focus_recover(event):
		_focus_default()
		get_viewport().set_input_as_handled()

func open() -> void:
	# Muerto o en transicion no hay pausa: no se pisa ese estado.
	if GameManager.state != GameManager.State.PLAYING:
		return
	GameManager.set_state(GameManager.State.PAUSED)
	visible = true
	# Diferido: el menu recien se hizo visible este frame y el motor no deja enfocar un control que
	# todavia no esta visible en el arbol.
	_focus_default.call_deferred()

func close() -> void:
	visible = false
	if GameManager.state == GameManager.State.PAUSED:
		GameManager.set_state(GameManager.State.PLAYING)

func _focus_default() -> void:
	if visible and _resume_button.is_visible_in_tree():
		_resume_button.grab_focus()

func _is_focus_recover(event: InputEvent) -> bool:
	for action in FOCUS_RECOVER_ACTIONS:
		if event.is_action_pressed(action):
			return true
	return false

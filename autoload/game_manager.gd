extends Node
## Estado global del juego (ex GameManager.cs). Autoload: GameManager.

enum State { PLAYING, PAUSED, DEAD, TRANSITIONING }

signal state_changed(state: int)

var state := State.PLAYING

var _world_freeze_id := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # debe poder des-pausar el arbol
	state_changed.emit(state)

func set_state(new_state: State) -> void:
	if state == new_state:
		return
	_world_freeze_id += 1
	state = new_state
	get_tree().paused = new_state == State.PAUSED
	state_changed.emit(state)

## Congela el arbol completo durante tiempo real. El timer ignora la pausa y Engine.time_scale,
## y el id evita que una congelacion anterior reanude el juego por debajo de una mas reciente.
func freeze_world(duration: float) -> void:
	if duration <= 0.0 or state != State.PLAYING:
		return
	_world_freeze_id += 1
	var freeze_id := _world_freeze_id
	var tree := get_tree()
	tree.paused = true
	tree.create_timer(duration, true, false, true).timeout.connect(
			_finish_world_freeze.bind(freeze_id))

func _finish_world_freeze(freeze_id: int) -> void:
	if freeze_id == _world_freeze_id and state == State.PLAYING:
		get_tree().paused = false

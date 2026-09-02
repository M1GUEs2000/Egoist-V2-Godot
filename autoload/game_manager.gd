extends Node
## Estado global del juego (ex GameManager.cs). Autoload: GameManager.

enum State { PLAYING, PAUSED, DEAD, TRANSITIONING }

signal state_changed(state: int)

var state := State.PLAYING

var _world_freeze_id := 0
var _world_freeze_exempt: Node
var _world_freeze_exempt_process_mode: int = Node.PROCESS_MODE_INHERIT

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # debe poder des-pausar el arbol
	state_changed.emit(state)

func set_state(new_state: State) -> void:
	if state == new_state:
		return
	_world_freeze_id += 1
	_restore_world_freeze_exempt()
	state = new_state
	get_tree().paused = new_state == State.PAUSED
	state_changed.emit(state)

## Congela el arbol durante tiempo real salvo `exempt`, cuyo subarbol sigue procesando. El timer
## ignora la pausa y Engine.time_scale; el id evita que un freeze viejo reanude uno mas reciente.
func freeze_world(duration: float, exempt: Node = null) -> void:
	if duration <= 0.0 or state != State.PLAYING:
		return
	_world_freeze_id += 1
	_restore_world_freeze_exempt()
	if is_instance_valid(exempt):
		_world_freeze_exempt = exempt
		_world_freeze_exempt_process_mode = exempt.process_mode
		exempt.process_mode = Node.PROCESS_MODE_ALWAYS
	var freeze_id := _world_freeze_id
	var tree := get_tree()
	tree.paused = true
	tree.create_timer(duration, true, false, true).timeout.connect(
			_finish_world_freeze.bind(freeze_id))

func _finish_world_freeze(freeze_id: int) -> void:
	if freeze_id != _world_freeze_id:
		return
	_restore_world_freeze_exempt()
	if state == State.PLAYING:
		get_tree().paused = false

func _restore_world_freeze_exempt() -> void:
	if is_instance_valid(_world_freeze_exempt):
		_world_freeze_exempt.process_mode = _world_freeze_exempt_process_mode
	_world_freeze_exempt = null
	_world_freeze_exempt_process_mode = Node.PROCESS_MODE_INHERIT

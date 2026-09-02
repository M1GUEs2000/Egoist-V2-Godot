extends Node
## Estado global del juego (ex GameManager.cs). Autoload: GameManager.

enum State { PLAYING, PAUSED, DEAD, TRANSITIONING }

signal state_changed(state: int)

const WORLD_FREEZE_EXEMPT_GROUPS: Array[StringName] = [
	&"camera_rig",
	&"camera_output",
	&"enemy",
	&"platform",
	&"arm_interactable",
	&"arm_dash_target",
	&"movement_surfaces",
	&"projectile",
]

var state := State.PLAYING

var _world_freeze_id := 0
var _world_freeze_exempts: Array[Node] = []
var _world_freeze_exempt_process_modes: Array[int] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # debe poder des-pausar el arbol
	state_changed.emit(state)

func set_state(new_state: State) -> void:
	if state == new_state:
		return
	_world_freeze_id += 1
	_restore_world_freeze_exempts()
	state = new_state
	get_tree().paused = new_state == State.PAUSED
	if new_state == State.PAUSED:
		PhysicsServer3D.set_active(false)
	state_changed.emit(state)

## Congela el ambiente durante tiempo real, pero mantiene activa la burbuja de gameplay: `exempt`,
## camara, enemigos, plataformas, interactuables y proyectiles. La fisica 3D sigue viva para que
## esas piezas puedan chocar entre si. El timer ignora la pausa y Engine.time_scale.
func freeze_world(duration: float, exempt: Node = null) -> void:
	if duration <= 0.0 or state != State.PLAYING:
		return
	_world_freeze_id += 1
	_restore_world_freeze_exempts()
	_add_world_freeze_exempt(exempt)
	for group: StringName in WORLD_FREEZE_EXEMPT_GROUPS:
		for node: Node in get_tree().get_nodes_in_group(group):
			_add_world_freeze_exempt(node)
	var freeze_id := _world_freeze_id
	var tree := get_tree()
	tree.paused = true
	PhysicsServer3D.set_active(true)
	tree.create_timer(duration, true, false, true).timeout.connect(
			_finish_world_freeze.bind(freeze_id))

func _finish_world_freeze(freeze_id: int) -> void:
	if freeze_id != _world_freeze_id:
		return
	_restore_world_freeze_exempts()
	if state == State.PLAYING:
		get_tree().paused = false

func _add_world_freeze_exempt(node: Node) -> void:
	if not is_instance_valid(node) or _world_freeze_exempts.has(node):
		return
	_world_freeze_exempts.append(node)
	_world_freeze_exempt_process_modes.append(node.process_mode)
	node.process_mode = Node.PROCESS_MODE_ALWAYS

func _restore_world_freeze_exempts() -> void:
	for index: int in _world_freeze_exempts.size():
		var node := _world_freeze_exempts[index]
		if is_instance_valid(node):
			node.process_mode = _world_freeze_exempt_process_modes[index]
	_world_freeze_exempts.clear()
	_world_freeze_exempt_process_modes.clear()

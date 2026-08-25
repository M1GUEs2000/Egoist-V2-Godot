class_name GridMapSprintBoost extends Node

const PREFIX := "sprint_boost_"

var _grid: GridMap
var _areas: Array[Dictionary] = []

func _ready() -> void:
	_grid = get_parent() as GridMap
	if _grid == null or _grid.mesh_library == null:
		return
	for cell in _grid.get_used_cells():
		var item := _grid.get_cell_item(cell)
		var item_name := _grid.mesh_library.get_item_name(item).to_lower()
		if not item_name.begins_with(PREFIX):
			continue
		var mesh := _grid.mesh_library.get_item_mesh(item)
		var area := Area3D.new()
		area.name = "SprintBoostTrigger"
		area.position = _grid.map_to_local(cell)
		area.collision_layer = 0
		area.collision_mask = World.LAYER_PLAYER
		var collision := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = mesh.get_aabb().size
		collision.shape = box
		collision.transform = _grid.mesh_library.get_item_mesh_transform(item)
		area.add_child(collision)
		area.body_entered.connect(_on_body_entered.bind(area))
		# El GridMap sigue armando sus octantes durante _ready; agregar un hijo ahora se bloquea.
		_grid.add_child.call_deferred(area)
		_areas.append({"area": area, "name": item_name})
	WorldManager.world_changed.connect(_refresh_world)
	_refresh_world(WorldManager.current)

func _physics_process(_delta: float) -> void:
	for entry in _areas:
		var area := entry.area as Area3D
		if area.monitoring:
			for body in area.get_overlapping_bodies():
				_activate(body as Player, area, false)

func _refresh_world(world: World.Kind) -> void:
	for entry in _areas:
		var area := entry.area as Area3D
		var name := String(entry.name)
		var enabled := (name.ends_with("_living") and world == World.Kind.LIVING) or (name.ends_with("_dead") and world == World.Kind.DEAD)
		area.set_deferred(&"monitoring", enabled)
		area.set_deferred(&"monitorable", enabled)

func _on_body_entered(body: Node3D, area: Area3D) -> void:
	_activate(body as Player, area, true)

func _activate(player: Player, area: Area3D, feedback: bool) -> void:
	if player == null or not (player.is_grounded() or player.wall_slide.is_sliding):
		return
	player.sprint.activate_boost(player.tuning.sprint_block_boost_duration)
	if not feedback:
		return
	player.spawn_sprint_block_vfx(area.global_position, -area.global_transform.basis.x)
	player.sprint.block_boost_activated.emit()
	if player.wall_slide.is_sliding:
		player.wall_slide.apply_sprint_boost_entry(Vector3(player.velocity.x, 0.0, player.velocity.z))
		player.restore_double_jump()
		player.restore_airdash()

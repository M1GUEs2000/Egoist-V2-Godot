class_name StylizedGrass extends MultiMeshInstance3D
## Mechones en sectores. Sin @tool: los buffers solo existen al jugar.

@export var blade_material: ShaderMaterial:
	set(value):
		blade_material = value
		_queue_rebuild()
## Numero total de mechones (tres variantes).
@export_range(0, 120000, 500) var count: int = 48000:
	set(value):
		count = value
		_queue_rebuild()
@export_range(1.0, 120.0, 1.0) var area: float = 57.0:
	set(value):
		area = value
		_queue_rebuild()
## Ancho y altura del mechon medio, en metros.
@export var blade_size: Vector2 = Vector2(0.65, 0.55):
	set(value):
		blade_size = value
		_queue_rebuild()
@export_range(0.0, 1.0, 0.05) var size_variation: float = 0.35:
	set(value):
		size_variation = value
		_queue_rebuild()
@export var random_seed: int = 1:
	set(value):
		random_seed = value
		_queue_rebuild()
@export var blades_cast_shadows: bool = false:
	set(value):
		blades_cast_shadows = value
		_queue_rebuild()

const MESHES: Array[Mesh] = [
	preload("res://assets/models/cesped_referencia/grass_short_mesh.tres"),
	preload("res://assets/models/cesped_referencia/grass_medium_mesh.tres"),
	preload("res://assets/models/cesped_referencia/grass_tall_mesh.tres"),
]
const SECTOR_SIZE: float = 8.0
## Tope del desplazamiento combinado en el shader.
const MAX_DISPLACEMENT: float = 2.5

var _player: Node3D
var _rebuild_pending: bool = false

func _ready() -> void:
	_queue_rebuild()

func _process(_delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if blade_material != null:
		var player_position: Vector3 = _player.global_position if is_instance_valid(_player) else Vector3.ONE * 100000.0
		blade_material.set_shader_parameter(&"player_position", player_position)

func _queue_rebuild() -> void:
	if not is_node_ready() or _rebuild_pending:
		return
	_rebuild_pending = true
	_rebuild.call_deferred()

func _rebuild() -> void:
	_rebuild_pending = false
	for child: Node in get_children():
		if child is MultiMeshInstance3D:
			remove_child(child)
			child.queue_free()
	multimesh = null
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = random_seed
	var half_area: float = area * 0.5
	var sectors: int = ceili(area / SECTOR_SIZE)
	var buckets: Dictionary[Vector3i, Array] = {}
	var medium_bounds: Vector3 = MESHES[1].get_aabb().size
	var width_scale: float = maxf(blade_size.x, 0.01) / maxf(medium_bounds.x, medium_bounds.z)
	var mesh_scale: Vector3 = Vector3(width_scale, maxf(blade_size.y, 0.01) / medium_bounds.y, width_scale)
	for index: int in range(count):
		var position: Vector3 = Vector3(rng.randf_range(-half_area, half_area), 0, rng.randf_range(-half_area, half_area))
		var cell_x: int = mini(int((position.x + half_area) / SECTOR_SIZE), sectors - 1)
		var cell_z: int = mini(int((position.z + half_area) / SECTOR_SIZE), sectors - 1)
		var choice: float = rng.randf()
		var variant: int = 0 if choice < 0.40 else (1 if choice < 0.90 else 2)
		var key: Vector3i = Vector3i(cell_x, cell_z, variant)
		var center: Vector3 = Vector3(-half_area + (cell_x + 0.5) * SECTOR_SIZE, 0, -half_area + (cell_z + 0.5) * SECTOR_SIZE)
		var factor: float = maxf(0.1, 1.0 + rng.randf_range(-size_variation, size_variation))
		var orientation: Basis = Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(mesh_scale * factor)
		if not buckets.has(key):
			buckets[key] = []
		buckets[key].append(Transform3D(orientation, position - center))
	for key: Vector3i in buckets:
		var transforms: Array = buckets[key]
		var instances: MultiMesh = MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = MESHES[key.z]
		instances.instance_count = transforms.size()
		for index: int in range(transforms.size()):
			instances.set_instance_transform(index, transforms[index])
		var reach: float = blade_size.length() * (1.0 + size_variation) * 1.5 + MAX_DISPLACEMENT
		instances.custom_aabb = AABB(Vector3(-SECTOR_SIZE * 0.5 - reach, -reach, -SECTOR_SIZE * 0.5 - reach), Vector3(SECTOR_SIZE + reach * 2.0, reach * 2.0, SECTOR_SIZE + reach * 2.0))
		var sector: MultiMeshInstance3D = MultiMeshInstance3D.new()
		sector.name = "Sector_%d_%d_%d" % [key.x, key.y, key.z]
		sector.position = Vector3(-half_area + (key.x + 0.5) * SECTOR_SIZE, 0, -half_area + (key.y + 0.5) * SECTOR_SIZE)
		sector.multimesh = instances
		sector.material_override = blade_material
		sector.cast_shadow = SHADOW_CASTING_SETTING_ON if blades_cast_shadows else SHADOW_CASTING_SETTING_OFF
		add_child(sector)

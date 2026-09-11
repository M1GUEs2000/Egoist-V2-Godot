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
## Cartas billboard en vez de los mechones 3D. Las briznas finas median menos de un pixel a
## distancia y titilaban: la geometria no se puede filtrar, la textura del atlas si (mipmaps).
## Cuesta 2 triangulos por mechon en vez de ~84. Empuja sus dos uniforms al material para que el
## toggle sea uno solo y el shader no quede a mitad de camino.
## Cuantas matas se reemplazan por una flor. Es un piso sobre el ruido: MAS BAJO = mas flores.
## En 1.0 no sale ninguna.
@export_range(0.0, 1.0, 0.01) var flower_threshold: float = 0.72:
	set(value):
		flower_threshold = value
		_queue_rebuild()
## Ancho del manchon de flores, en metros. Chico = flores sueltas repartidas; grande = ramos.
@export_range(0.5, 60.0, 0.5) var flower_patch_size: float = 6.0:
	set(value):
		flower_patch_size = value
		_queue_rebuild()
@export var billboard_cards: bool = true:
	set(value):
		billboard_cards = value
		_queue_rebuild()

const MESHES: Array[Mesh] = [
	preload("res://assets/models/cesped_referencia/grass_short_mesh.tres"),
	preload("res://assets/models/cesped_referencia/grass_medium_mesh.tres"),
	preload("res://assets/models/cesped_referencia/grass_tall_mesh.tres"),
]
## Atlas horneado desde los tres mechones de MESHES, una celda por variante.
const BLADE_ATLAS: Texture2D = preload("res://assets/models/cesped_referencia/billboard/cesped_atlas.png")
## Celda del atlas, en metros. Es el tamano real con el que se horneo: 160 px/m.
const CARD_SIZE: Vector2 = Vector2(0.40, 0.60)
## Filas del atlas, de arriba hacia abajo: 0=tall, 1=medium, 2=short, 3=flor. La variante que maneja
## el resto del script va 0=short, 1=medium, 2=tall, 3=flor, asi que hace falta la tabla: no es una
## simple inversion desde que la flor se sumo como cuarta fila.
const ATLAS_ROWS: int = 4
const VARIANT_ROW: Array[int] = [2, 1, 0, 3]
## Indice de variante de la flor. Solo existe con cartas billboard: no hay malla 3D de flor.
const FLOWER_VARIANT: int = 3
const SECTOR_SIZE: float = 8.0
## Tope del desplazamiento combinado en el shader.
const MAX_DISPLACEMENT: float = 2.5

var _player: Node3D
var _rebuild_pending: bool = false
var _card_meshes: Array[Mesh] = []
var _flower_noise: FastNoiseLite = FastNoiseLite.new()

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
	if blade_material != null:
		blade_material.set_shader_parameter(&"use_blade_mask", billboard_cards)
		blade_material.set_shader_parameter(&"billboard", billboard_cards)
		if billboard_cards:
			blade_material.set_shader_parameter(&"blade_mask", BLADE_ATLAS)
	if billboard_cards and _card_meshes.is_empty():
		for variant: int in range(VARIANT_ROW.size()):
			_card_meshes.append(_build_card(variant))
	_flower_noise.seed = random_seed + 977
	_flower_noise.frequency = 1.0 / maxf(flower_patch_size, 0.01)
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
	var medium_bounds: Vector3 = Vector3(CARD_SIZE.x, CARD_SIZE.y, CARD_SIZE.x) if billboard_cards else MESHES[1].get_aabb().size
	var width_scale: float = maxf(blade_size.x, 0.01) / maxf(medium_bounds.x, medium_bounds.z)
	var mesh_scale: Vector3 = Vector3(width_scale, maxf(blade_size.y, 0.01) / medium_bounds.y, width_scale)
	for index: int in range(count):
		var position: Vector3 = Vector3(rng.randf_range(-half_area, half_area), 0, rng.randf_range(-half_area, half_area))
		var cell_x: int = mini(int((position.x + half_area) / SECTOR_SIZE), sectors - 1)
		var cell_z: int = mini(int((position.z + half_area) / SECTOR_SIZE), sectors - 1)
		var choice: float = rng.randf()
		var variant: int = 0 if choice < 0.40 else (1 if choice < 0.90 else 2)
		# La flor se decide por RUIDO y no por dado suelto: asi flower_patch_size controla si salen
		# desperdigadas o en manchones, y flower_threshold cuantas. Con un dado por mata solo se
		# podria elegir la cantidad, nunca la agrupacion. Sin cartas no hay flor: no existe malla 3D.
		if billboard_cards:
			var flower_n: float = _flower_noise.get_noise_2d(position.x, position.z) * 0.5 + 0.5
			if flower_n > flower_threshold:
				variant = FLOWER_VARIANT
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
		instances.mesh = _card_meshes[key.z] if billboard_cards else MESHES[key.z]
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

## Carta de una variante: un quad con la base en y=0 y las UV apuntando a su celda del atlas.
## UV recorre la celda, asi que la altura local del mechon (que el shader usa para el degrade de
## raiz a punta) viaja aparte en UV2, con v=1 en la raiz igual que la geometria importada.
func _build_card(variant: int) -> ArrayMesh:
	var row: int = VARIANT_ROW[variant]
	var v0: float = float(row) / float(ATLAS_ROWS)
	var v1: float = float(row + 1) / float(ATLAS_ROWS)
	var half_width: float = CARD_SIZE.x * 0.5
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-half_width, 0.0, 0.0), Vector3(half_width, 0.0, 0.0),
		Vector3(half_width, CARD_SIZE.y, 0.0), Vector3(-half_width, CARD_SIZE.y, 0.0),
	])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([
		Vector2(0.0, v1), Vector2(1.0, v1), Vector2(1.0, v0), Vector2(0.0, v0),
	])
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([
		Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0),
	])
	# El shader pisa NORMAL con (0,1,0), pero Godot exige el array para armar la superficie.
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var card: ArrayMesh = ArrayMesh.new()
	card.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return card

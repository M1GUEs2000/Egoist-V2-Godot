@tool
class_name GrassPatch extends MultiMeshInstance3D
## Parche de cesped de ejemplo (H1, greybox): arma un MultiMesh de quads billboard sobre un
## rectangulo centrado en este nodo y les da vida con visual/grass.gdshader.
##
## La escala por brizna viaja en el transform de cada instancia. El shader la lee antes de
## reemplazar la orientacion por su billboard, el mismo contrato que usa Terrain3D.
##
## Empuja la posicion del jugador al material cada frame para el desplazamiento por cercania
## (grupo PlayerDisplacement en grass.gdshader). Busca al jugador por el grupo "player", igual
## que WorldManager._resolve_origin -- sin un manager de personajes dedicado hasta que un
## segundo consumidor lo necesite (regla de 2, ver METODOLOGIA.md).

@export_group("Area")
## Ancho (X) y profundidad (Z) del rectangulo de cesped, en metros, centrado en este nodo.
@export var area_size := Vector2(6.0, 6.0):
	set(value):
		area_size = value
		_rebuild()
## Briznas por metro cuadrado.
@export_range(0.5, 40.0, 0.5) var density := 6.0:
	set(value):
		density = value
		_rebuild()
## Semilla de la distribucion: misma semilla, mismo parche (reproducible entre reimports).
@export var patch_seed := 1:
	set(value):
		patch_seed = value
		_rebuild()

@export_group("Brizna")
## Tamano base del quad (ancho, alto) en metros, antes de la escala aleatoria por instancia.
@export var blade_size := Vector2(0.5, 0.6):
	set(value):
		blade_size = value
		_rebuild()
@export var height_scale_range := Vector2(0.7, 1.15):
	set(value):
		height_scale_range = value
		_rebuild()
@export var width_scale_range := Vector2(0.85, 1.2):
	set(value):
		width_scale_range = value
		_rebuild()

@export_group("Material")
## Forma/viento/paleta base del cesped. La paleta la pisa visual/world_visual.gd si hay un
## WorldVisual en la escena (ver data/world_visual_tuning.tres).
@export var grass_material: ShaderMaterial = preload("res://visual/grass_material.tres"):
	set(value):
		grass_material = value
		material_override = grass_material

var _player: Node3D

func _ready() -> void:
	material_override = grass_material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rebuild()
	set_process(not Engine.is_editor_hint())

func _process(_delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	if grass_material != null:
		grass_material.set_shader_parameter(&"player_position", _player.global_position)

## Reconstruye el MultiMesh entero. Se llama al tocar cualquier export (preview en editor
## incluido) y una vez en _ready. No hay costo de mantener instancias viejas: es mas simple tirar
## y rearmar que llevar un diff del parche.
func _rebuild() -> void:
	if not is_inside_tree():
		return
	var mesh := QuadMesh.new()
	mesh.size = blade_size

	var new_multimesh := MultiMesh.new()
	new_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	new_multimesh.mesh = mesh
	var count := maxi(1, int(area_size.x * area_size.y * density))
	new_multimesh.instance_count = count

	var rng := RandomNumberGenerator.new()
	rng.seed = patch_seed
	for i in count:
		var x := rng.randf_range(-area_size.x * 0.5, area_size.x * 0.5)
		var z := rng.randf_range(-area_size.y * 0.5, area_size.y * 0.5)
		var height := rng.randf_range(height_scale_range.x, height_scale_range.y)
		var width := rng.randf_range(width_scale_range.x, width_scale_range.y)
		# La brizna se levanta la mitad de su alto ya escalado, asi su base queda clavada en y=0.
		var origin := Vector3(x, blade_size.y * 0.5 * height, z)
		var scale_basis := Basis.from_scale(Vector3(width, height, 1.0))
		new_multimesh.set_instance_transform(i, Transform3D(scale_basis, origin))

	multimesh = new_multimesh

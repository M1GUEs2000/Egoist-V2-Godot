@tool
class_name GrassNewPatch extends MultiMeshInstance3D
## Parche del cesped NUEVO: port del demo 3D Pixel Art Grass de Dylearn (MIT).
##
## Arma un MultiMesh de quads sobre un rectangulo centrado en este nodo, apoyando cada brizna en
## la superficie de Terrain3D. Convive con el cesped viejo (visual/grass_patch.gd) sin
## reemplazarlo: son dos sistemas distintos, con shaders y modelos de luz distintos.
##
## Contrato de visual/grass_new/grass_new.gdshader, no romperlo:
##  - El billboard del shader pisa MODELVIEW_MATRIX y conserva SOLO la traslacion, asi que la
##    rotacion y la escala por instancia NO llegan a la geometria visible. La variacion de tamano
##    vive en los uniforms accent_* del material, no en el transform (a diferencia del cesped
##    viejo, que la manda por INSTANCE_CUSTOM).
##  - La rotacion de la instancia SI sobrevive en la normal: Godot transforma NORMAL con
##    MODELVIEW_NORMAL_MATRIX, que el shader no pisa. Por eso cada brizna se planta con su +Z
##    local alineado a la normal del terreno -- es lo unico que hace variar la iluminacion entre
##    briznas, y la unica funcion de esa rotacion.

@export_group("Area")
## Ancho (X) y profundidad (Z) del rectangulo de cesped, en metros, centrado en este nodo.
@export var area_size := Vector2(20.0, 20.0):
	set(value):
		area_size = value
		_rebuild()
## Cuantas briznas se intentan plantar. Las que caen en un agujero del terreno se descartan.
@export_range(1, 200000, 1) var instance_count := 20000:
	set(value):
		instance_count = value
		_rebuild()
## Cuantas de las plantadas se dibujan. Bajarlo es el knob barato de performance: no rearma nada.
@export_range(0, 200000, 1) var visible_instances := 20000:
	set(value):
		visible_instances = value
		if multimesh != null:
			multimesh.visible_instance_count = mini(visible_instances, multimesh.instance_count)
## Semilla de la distribucion: misma semilla, mismo parche entre reimports.
@export var patch_seed := 1:
	set(value):
		patch_seed = value
		_rebuild()

@export_group("Brizna")
## Tamano del quad (ancho, alto) en metros. En el demo original es (0.2, 0.3).
@export var blade_size := Vector2(0.2, 0.3):
	set(value):
		blade_size = value
		_rebuild()
## Sube el quad medio alto para que su base quede apoyada en el suelo. El demo lo dejaba centrado
## en el suelo (media brizna enterrada) porque su piso era un plano en y=0 que la tapaba; sobre
## Terrain3D eso se lee como cesped hundido.
@export var plant_base_at_ground := true:
	set(value):
		plant_base_at_ground = value
		_rebuild()

@export_group("Terreno")
## Terrain3D del que se muestrea la altura. Vacio = plantar todo en el plano local y=0.
@export var terrain_path: NodePath:
	set(value):
		terrain_path = value
		_rebuild()
## Corrimiento vertical extra, en metros, sobre la altura del terreno.
@export var height_offset := 0.0:
	set(value):
		height_offset = value
		_rebuild()
## Alinear el +Z local de cada brizna con la normal del terreno. Apagarlo deja todas las normales
## apuntando arriba: iluminacion plana en todo el parche, sin importar la pendiente.
@export var align_to_terrain_normal := true:
	set(value):
		align_to_terrain_normal = value
		_rebuild()

@export_group("Material")
## Shader + tuning del cesped nuevo.
@export var grass_material: ShaderMaterial:
	set(value):
		grass_material = value
		material_override = grass_material

## Separacion, en metros, entre las muestras de altura que estiman la normal del terreno.
const _NORMAL_SAMPLE_STEP := 0.5

func _ready() -> void:
	if grass_material == null:
		grass_material = load("res://visual/grass_new/grass_new_material.tres") as ShaderMaterial
	material_override = grass_material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# El billboard mueve la geometria fuera del AABB que Godot calcula de los transforms: sin
	# margen extra, las briznas del borde parpadean al entrar y salir del culling.
	extra_cull_margin = maxf(blade_size.x, blade_size.y) * 2.0
	_rebuild()

## El MultiMesh NO se guarda en la escena. Es 100% reproducible desde patch_seed + area +
## instance_count + el terreno, y _ready() lo rearma igual al cargar, asi que serializarlo es
## duplicar datos: con 20.000 briznas el buffer horneado pesaba 13,9 MB de texto dentro del .tscn
## (cada instancia lleva rotacion real alineada a la normal, o sea 12 floats largos sin ceros
## exactos que compriman). Sacarle STORAGE lo deja fuera del archivo sin perder el preview en
## editor: la propiedad sigue viva en memoria y en el inspector.
func _validate_property(property: Dictionary) -> void:
	if property.name == &"multimesh":
		property.usage &= ~PROPERTY_USAGE_STORAGE

## Reconstruye el MultiMesh entero. Se llama al tocar cualquier export (preview en editor incluido)
## y una vez en _ready. Es mas simple tirar y rearmar que llevar un diff del parche.
func _rebuild() -> void:
	if not is_inside_tree():
		return

	var mesh := QuadMesh.new()
	mesh.size = blade_size
	if plant_base_at_ground:
		# center_offset corre los vertices en espacio de modelo, que despues del billboard del
		# shader es espacio de camara: +Y local = arriba en pantalla. Por eso planta la base.
		mesh.center_offset = Vector3(0.0, blade_size.y * 0.5, 0.0)

	var terrain_data: Object = _resolve_terrain_data()
	var rng := RandomNumberGenerator.new()
	rng.seed = patch_seed
	var origin: Vector3 = global_position

	var transforms: Array[Transform3D] = []
	for i in instance_count:
		var local_x := rng.randf_range(-area_size.x * 0.5, area_size.x * 0.5)
		var local_z := rng.randf_range(-area_size.y * 0.5, area_size.y * 0.5)
		var local_y := height_offset
		var normal := Vector3.UP

		if terrain_data != null:
			var world_pos := origin + Vector3(local_x, 0.0, local_z)
			var height: float = terrain_data.get_height(world_pos)
			if is_nan(height):
				continue  # agujero del terreno: no se planta nada
			local_y = height - origin.y + height_offset
			if align_to_terrain_normal:
				normal = _sample_terrain_normal(terrain_data, world_pos)

		transforms.append(Transform3D(_basis_facing(normal), Vector3(local_x, local_y, local_z)))

	var new_multimesh := MultiMesh.new()
	new_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	new_multimesh.mesh = mesh
	new_multimesh.instance_count = transforms.size()
	for i in transforms.size():
		new_multimesh.set_instance_transform(i, transforms[i])
	new_multimesh.visible_instance_count = mini(visible_instances, transforms.size())
	multimesh = new_multimesh

## El Terrain3DData del que se muestrea la altura, o null si no hay terreno configurado. Se accede
## por `get()` y no por tipo para no atar este script a que el addon este compilado.
func _resolve_terrain_data() -> Object:
	var terrain := get_node_or_null(terrain_path) as Node3D
	if terrain == null:
		return null
	return terrain.get(&"data") as Object

## Normal aproximada del terreno por diferencias finitas de altura. Se calcula asi y no con una
## API del addon para no depender de que Terrain3DData exponga get_normal en esta version.
func _sample_terrain_normal(terrain_data: Object, world_pos: Vector3) -> Vector3:
	var step := _NORMAL_SAMPLE_STEP
	var hx1: float = terrain_data.get_height(world_pos + Vector3(step, 0.0, 0.0))
	var hx0: float = terrain_data.get_height(world_pos - Vector3(step, 0.0, 0.0))
	var hz1: float = terrain_data.get_height(world_pos + Vector3(0.0, 0.0, step))
	var hz0: float = terrain_data.get_height(world_pos - Vector3(0.0, 0.0, step))
	if is_nan(hx1) or is_nan(hx0) or is_nan(hz1) or is_nan(hz0):
		return Vector3.UP
	return Vector3(hx0 - hx1, 2.0 * step, hz0 - hz1).normalized()

## Base ortonormal cuyo eje +Z apunta a `forward`. El QuadMesh de Godot nace en el plano XY
## mirando a +Z, asi que esto le alinea la normal con la superficie donde se planta.
func _basis_facing(forward: Vector3) -> Basis:
	var z := forward.normalized()
	var helper := Vector3.UP if absf(z.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var x := helper.cross(z).normalized()
	var y := z.cross(x).normalized()
	return Basis(x, y, z)

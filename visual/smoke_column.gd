@tool
class_name SmokeColumn
extends MultiMeshInstance3D
## Columna de humo tramado SIN particulas: una MultiMesh de quads fijos que anima
## smoke_column.gdshader con TIME. No simula nada; este nodo solo arma la MultiMesh, empuja los
## knobs de la columna como instance uniforms y recorta cuantos puffs se dibujan segun la distancia
## a la camara (LOD).
##
## El material (forma y trama) es compartido entre columnas: lo propio de cada una (largo, colores,
## tamaños, viento) viaja por set_instance_shader_parameter y no duplica el material.

## Reparto aureo del desfase de vida: cualquier prefijo de instancias queda parejo en el tiempo, asi
## que el LOD puede bajar visible_instance_count sin abrir huecos en la columna.
const GOLDEN := 0.618034

@export_group("Columna")
## Puffs de la columna a distancia cercana. El LOD dibuja una fraccion de estos al alejarse.
@export_range(1, 128, 1) var puff_count: int = 40:
	set(value):
		puff_count = value
		_rebuild()
## Largo de la columna: metros que sube un puff durante su vida.
@export_range(0.5, 60.0, 0.1, "suffix:m") var column_height: float = 9.0:
	set(value):
		column_height = value
		_push_params()
## Segundos que vive un puff. Con el largo fijo, mas vida = humo mas lento.
@export_range(0.5, 30.0, 0.1, "suffix:s") var lifetime: float = 5.0:
	set(value):
		lifetime = value
		_push_params()
## Lado del puff al nacer (metros).
@export_range(0.1, 10.0, 0.05, "suffix:m") var size_start: float = 1.0:
	set(value):
		size_start = value
		_push_params()
## Lado del puff desde la mitad de su vida en adelante (metros).
@export_range(0.1, 20.0, 0.05, "suffix:m") var size_end: float = 3.0:
	set(value):
		size_end = value
		_push_params()
## Cuanto se abre la columna hacia los costados a lo largo de la vida (metros).
@export_range(0.0, 10.0, 0.05, "suffix:m") var spread: float = 0.9:
	set(value):
		spread = value
		_push_params()
## Viento: desplazamiento total que acumula un puff al final de su vida (metros, espacio del nodo).
@export var drift: Vector3 = Vector3(1.1, 0.0, 0.0):
	set(value):
		drift = value
		_push_params()
## Semilla: dos columnas con la misma semilla laten sincronizadas. Cambiarla las desfasa.
@export var puff_seed: int = 1:
	set(value):
		puff_seed = value
		_rebuild()

@export_group("Color")
## Color del puff al nacer (la base de la columna).
@export var color_start: Color = Color(1.0, 0.62, 0.5):
	set(value):
		color_start = value
		_push_params()
## Color en la parada del medio.
@export var color_mid: Color = Color(0.82, 0.6, 0.58):
	set(value):
		color_mid = value
		_push_params()
## Color al final de la vida (la punta de la columna).
@export var color_end: Color = Color(0.52, 0.5, 0.53):
	set(value):
		color_end = value
		_push_params()
## Donde cae el color del medio dentro de la vida (0 = en la base, 1 = en la punta).
@export_range(0.01, 0.99, 0.01) var color_mid_point: float = 0.35:
	set(value):
		color_mid_point = value
		_push_params()

@export_group("LOD")
## Hasta esta distancia a la camara se dibujan todos los puffs.
@export_range(0.0, 500.0, 1.0, "suffix:m") var lod_mid_distance: float = 40.0
## Desde esta distancia se dibuja la fraccion lejana. Mas alla de visibility_range_end
## (GeometryInstance3D) la columna entera deja de dibujarse.
@export_range(0.0, 500.0, 1.0, "suffix:m") var lod_far_distance: float = 80.0
## Fraccion de puffs entre lod_mid_distance y lod_far_distance.
@export_range(0.05, 1.0, 0.05) var lod_mid_ratio: float = 0.5
## Fraccion de puffs mas alla de lod_far_distance.
@export_range(0.05, 1.0, 0.05) var lod_far_ratio: float = 0.25


func _ready() -> void:
	_rebuild()


func _process(_delta: float) -> void:
	# En el editor se ve siempre la columna entera: el LOD es del juego.
	if Engine.is_editor_hint() or multimesh == null:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var distance := global_position.distance_to(camera.global_position)
	var ratio := 1.0
	if distance > lod_far_distance:
		ratio = lod_far_ratio
	elif distance > lod_mid_distance:
		ratio = lod_mid_ratio
	var count := maxi(1, ceili(puff_count * ratio))
	if multimesh.visible_instance_count != count:
		multimesh.visible_instance_count = count


func _rebuild() -> void:
	if not is_node_ready():
		return
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = puff_count
	var rng := RandomNumberGenerator.new()
	rng.seed = puff_seed
	var phase_offset := rng.randf()
	for i in puff_count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		var phase := fposmod(i * GOLDEN + phase_offset, 1.0)
		mm.set_instance_custom_data(i, Color(phase, rng.randf(), rng.randf(), 0.0))
	mm.visible_instance_count = -1
	multimesh = mm
	_push_params()


func _push_params() -> void:
	if not is_node_ready():
		return
	set_instance_shader_parameter(&"column_height", column_height)
	set_instance_shader_parameter(&"lifetime", lifetime)
	set_instance_shader_parameter(&"size_start", size_start)
	set_instance_shader_parameter(&"size_end", size_end)
	set_instance_shader_parameter(&"spread", spread)
	set_instance_shader_parameter(&"drift", drift)
	set_instance_shader_parameter(&"color_start", color_start)
	set_instance_shader_parameter(&"color_mid", color_mid)
	set_instance_shader_parameter(&"color_end", color_end)
	set_instance_shader_parameter(&"color_mid_point", color_mid_point)
	# Los puffs se mueven en el shader, asi que el AABB de la malla (un quad en el origen) no sirve
	# para el culling: se declara la caja que barre la columna entera.
	var reach := spread + size_end * 1.25 + 1.0
	var low := Vector3(-reach + minf(drift.x, 0.0), -size_start + minf(drift.y, 0.0), -reach + minf(drift.z, 0.0))
	var high := Vector3(reach + maxf(drift.x, 0.0), column_height + size_end + maxf(drift.y, 0.0), reach + maxf(drift.z, 0.0))
	custom_aabb = AABB(low, high - low)

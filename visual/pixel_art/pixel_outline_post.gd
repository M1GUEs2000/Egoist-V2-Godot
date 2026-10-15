@tool
extends MeshInstance3D
## Ata el desvanecido del contorno a la niebla de profundidad del Environment que ve esta camara.
## Se copia cada frame en vez de configurarse a mano: el panel Controls mueve la niebla en vivo y el
## contorno tiene que seguirla sin que nadie se acuerde de tocar dos lugares.

## Metros que el contorno sobrevive MAS ALLA de donde la niebla llega a su maximo.
@export_range(0.0, 100.0, 1.0) var fog_margin: float = 10.0


func _process(_delta: float) -> void:
	var material := mesh.surface_get_material(0) as ShaderMaterial if mesh != null else null
	if material == null:
		return
	var environment := _environment()
	if environment == null or not environment.fog_enabled \
			or environment.fog_mode != Environment.FOG_MODE_DEPTH:
		# Sin niebla de profundidad no hay contra que coordinar: contorno a toda distancia.
		material.set_shader_parameter(&"fade_end", 0.0)
		return
	material.set_shader_parameter(&"fade_begin", environment.fog_depth_begin)
	material.set_shader_parameter(&"fade_end", environment.fog_depth_end + fog_margin)
	material.set_shader_parameter(&"fade_curve", environment.fog_depth_curve)


func _environment() -> Environment:
	var camera := get_parent() as Camera3D
	if camera != null and camera.environment != null:
		return camera.environment
	var world := get_world_3d()
	if world == null:
		return null
	return world.environment if world.environment != null else world.fallback_environment

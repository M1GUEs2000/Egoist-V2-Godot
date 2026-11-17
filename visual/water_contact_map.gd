class_name WaterContactMap extends Node
## Le dice al agua a que distancia HORIZONTAL esta cada cosa que corta su superficie, para que
## dibuje anillos alrededor (ver visual/water_harbor.gdshader, grupo Anillos).
##
## Por que no alcanza la profundidad de pantalla (lo que hacen water_toon y casi todos los
## tutoriales): esa mide lo que hay DETRAS de cada pixel de agua, asi que la "orilla" de un objeto
## metido en el agua se pinta sobre su parte sumergida, del lado de la camara, siguiendo su
## silueta. Nunca forma un anillo en el agua.
##
## Como lo resuelve, en dos pasadas en GPU y solo cuando hace falta:
##   1. Captura: una Camera3D ortogonal mira hacia abajo una REBANADA fina alrededor de la
##      superficie (slice_above / slice_below). Lo que aparece ahi corta el agua. Va al alpha de un
##      SubViewport transparente.
##   2. Distancia: un ColorRect con water_contact_distance.gdshader convierte esa mascara en
##      distancia horizontal. El agua la lee por posicion de mundo.
## El agua mide kilometros, asi que la captura cubre solo un cuadrado alrededor del Player y se
## rehace cuando el Player se aleja `recenter_distance`.
##
## Del Player no se ocupa la captura: el agua recibe su posicion cada frame y le dibuja anillos
## propios. Player, enemigos y el agua misma se sacan de la captura pasandolos un frame a
## EXCLUDE_LAYER, que la camara principal sigue viendo (no parpadean).
##
## Va como hijo del MeshInstance3D del agua (water_harbor.tscn ya lo trae).

## Capa visual 20: la camara principal la ve (cull_mask por defecto = todas), la captura no.
const EXCLUDE_LAYER := 1 << 19
const EXCLUDE_GROUPS: Array[StringName] = [&"player", &"enemy"]

@export var tuning: WaterContactTuning = preload("res://data/water_contact_tuning.tres")

var _water: GeometryInstance3D
var _material: ShaderMaterial
var _player: Node3D
var _coverage_viewport: SubViewport
var _coverage_camera: Camera3D
var _distance_viewport: SubViewport
var _distance_rect: ColorRect
var _center := Vector2(INF, INF)
var _capturing := false

func _ready() -> void:
	_water = get_parent() as GeometryInstance3D
	if _water == null:
		push_warning("WaterContactMap: el padre no es el MeshInstance3D del agua.")
		return
	_material = _water.get_active_material(0) as ShaderMaterial
	if _material == null:
		push_warning("WaterContactMap: el agua no tiene ShaderMaterial.")
		return
	_build_viewports()

func _process(_delta: float) -> void:
	if _material == null:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
		if _player == null:
			return
	var pos := _player.global_position
	_update_player_uniforms(pos)
	var flat := Vector2(pos.x, pos.z)
	if not _capturing and flat.distance_to(_center) > tuning.recenter_distance:
		_capture(_snap(flat))

func _build_viewports() -> void:
	var res := tuning.resolution
	_coverage_viewport = SubViewport.new()
	_coverage_viewport.size = Vector2i(res, res)
	_coverage_viewport.transparent_bg = true
	_coverage_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_coverage_viewport.positional_shadow_atlas_size = 0
	_coverage_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_coverage_viewport)

	_coverage_camera = Camera3D.new()
	_coverage_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_coverage_camera.size = tuning.area_size
	_coverage_camera.near = 0.01
	_coverage_camera.far = tuning.slice_above + tuning.slice_below
	_coverage_camera.cull_mask = 0xFFFFF & ~EXCLUDE_LAYER
	# Environment propio y vacio: sin niebla, glow ni SSAO de la escena; solo importa el alpha.
	_coverage_camera.environment = Environment.new()
	# Mirando hacia abajo: arriba de la imagen = -Z de mundo, derecha = +X. La fila 0 es el
	# borde de Z minima, asi el agua lee uv = (xz - origen) / area sin dar vuelta nada.
	_coverage_camera.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	_coverage_camera.current = true
	_coverage_viewport.add_child(_coverage_camera)

	_distance_viewport = SubViewport.new()
	_distance_viewport.size = Vector2i(res, res)
	_distance_viewport.disable_3d = true
	_distance_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_distance_viewport)

	var texel_m := tuning.area_size / float(res)
	var shader_mat := ShaderMaterial.new()
	shader_mat.shader = preload("res://visual/water_contact_distance.gdshader")
	shader_mat.set_shader_parameter(&"coverage", _coverage_viewport.get_texture())
	shader_mat.set_shader_parameter(&"search_texels", ceili(tuning.max_distance / texel_m))
	_distance_rect = ColorRect.new()
	_distance_rect.material = shader_mat
	_distance_rect.size = Vector2(res, res)
	_distance_viewport.add_child(_distance_rect)

	_material.set_shader_parameter(&"contact_map", _distance_viewport.get_texture())
	# Hasta la primera captura el area queda fuera de cualquier posicion: sin anillos.
	_material.set_shader_parameter(&"contact_size", 0.0)
	# search_texels se redondea para arriba: la distancia normalizada mide eso, no max_distance.
	_material.set_shader_parameter(&"contact_max_dist", ceili(tuning.max_distance / texel_m) * texel_m)

## Centro alineado a la grilla de texels: si no, cada recaptura corre la mascara medio texel y
## los anillos de lo quieto "tiemblan".
func _snap(flat: Vector2) -> Vector2:
	var texel_m := tuning.area_size / float(tuning.resolution)
	return (flat / texel_m).round() * texel_m

func _capture(center: Vector2) -> void:
	_capturing = true
	var surface_y := _water.global_position.y
	_coverage_camera.global_position = Vector3(center.x, surface_y + tuning.slice_above, center.y)
	var excluded := _exclude_from_capture()
	_coverage_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	_restore_layers(excluded)
	if not is_inside_tree():
		return
	_distance_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	# Recien ahora el mapa nuevo esta listo: mover el origen antes haria que el agua leyera el
	# mapa viejo corrido de lugar durante un frame.
	_center = center
	var half := tuning.area_size * 0.5
	_material.set_shader_parameter(&"contact_origin", center - Vector2(half, half))
	_material.set_shader_parameter(&"contact_size", tuning.area_size)
	_capturing = false

## Pasa a EXCLUDE_LAYER todo lo que no tiene que entrar a la captura y devuelve sus capas
## originales para restaurarlas.
func _exclude_from_capture() -> Dictionary[VisualInstance3D, int]:
	var saved: Dictionary[VisualInstance3D, int] = {}
	_push_layer(_water, saved)
	for group: StringName in EXCLUDE_GROUPS:
		for node: Node in get_tree().get_nodes_in_group(group):
			for child: Node in node.find_children("*", "VisualInstance3D", true, false):
				_push_layer(child as VisualInstance3D, saved)
	return saved

func _push_layer(instance: VisualInstance3D, saved: Dictionary[VisualInstance3D, int]) -> void:
	if instance == null or saved.has(instance):
		return
	saved[instance] = instance.layers
	instance.layers = EXCLUDE_LAYER

func _restore_layers(saved: Dictionary[VisualInstance3D, int]) -> void:
	for instance: VisualInstance3D in saved:
		if is_instance_valid(instance):
			instance.layers = saved[instance]

func _update_player_uniforms(pos: Vector3) -> void:
	var surface_y := _water.global_position.y
	var in_water := pos.y > surface_y - tuning.player_wade_depth and pos.y < surface_y + tuning.player_hover
	_material.set_shader_parameter(&"player_pos", Vector2(pos.x, pos.z))
	_material.set_shader_parameter(&"player_radius", tuning.player_radius if in_water else -1.0)

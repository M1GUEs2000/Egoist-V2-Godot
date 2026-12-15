@tool
class_name SplatSurface
extends Node3D
## Declara que significa cada color del splatmap de una malla y lo aplica.
##
## El splatmap se pinta en Blender sobre la UV del modelo:
##   negro -> vacio      azul -> piedra      verde -> cesped      rojo -> por definir
##
## Este nodo es la UNICA autoridad sobre esa tabla: el shader (puente_splat.gdshader) solo mezcla
## lo que este nodo le empuja. Cambiar que es el azul es cambiar un export aca, no tocar el shader.
##
## La ORIENTACION de cada cara elige la version de la capa: una capa puede tener variante de pared
## (hoy la piedra: baldosas en el piso, ladrillo en la pared). El techo cae del lado de pared.
##
## El verde hace dos cosas:
##   1. El piso toma el color del piso del campo: copia cada frame los uniforms de zonas de
##      `grass_floor_material` (campo_ground.tres), asi sigue al panel aunque lo tuneen en vivo.
##   2. Siembra matas del mismo material que el campo (`blade_material`) sobre las caras verdes que
##      miran hacia arriba. Las paredes pintadas de verde toman el color pero no llevan matas.
##
## Va como hijo del MeshInstance3D (`target`, por defecto el padre). Las matas se generan en runtime
## y en el editor, se cuelgan sin owner (no entran al .tscn) y se barren por la meta GENERATED, con
## el mismo criterio que AreaShape3D.

@export_node_path("MeshInstance3D") var target: NodePath = ^"..":
	set(value):
		target = value
		_queue_refresh()
## El splatmap pintado en Blender. Se importa SIN compresion VRAM: la siembra lo lee pixel a pixel.
@export var splat_map: Texture2D:
	set(value):
		splat_map = value
		_queue_refresh()
## Material con puente_splat.gdshader. Se pone como material_override del target.
@export var surface_material: ShaderMaterial:
	set(value):
		surface_material = value
		_shared_params.clear()
		_leaf_params.clear()
		_surface_materials.clear()
		_queue_refresh()
## Una malla unida en Blender trae una superficie por material, y cada una puede venir pintada en
## su propio splatmap. Indice = numero de superficie; vacio = `splat_map` para toda la malla. Con
## esto lleno, cada superficie recibe una copia de `surface_material` en vez del material_override.
@export var surface_splat_maps: Array[Texture2D] = []:
	set(value):
		surface_splat_maps = value
		_queue_refresh()
## Metros por unidad de UV de cada superficie (mismo indice que `surface_splat_maps`): cada pieza
## unida conserva la densidad de UV que tenia. 0 o faltante = el `uv_meters` del material.
@export var surface_uv_meters: PackedFloat32Array = []:
	set(value):
		surface_uv_meters = value
		_queue_refresh()
## Dureza del borde entre capas del splatmap.
## 1.0 = degrade suave tal como se pinto en Blender. Valores mas altos = corte seco/marcado;
## valores menores a 1.0 = transicion aun mas suave y difusa.
@export_range(0.1, 16.0, 0.05) var blend_sharpness: float = 1.0:
	set(value):
		blend_sharpness = value
		_queue_refresh()
## Relieve del normal map de todas las capas. Solo se lee donde pega el sol: el ambiente de la
## escena es un color plano que ignora la normal.
@export_range(0.0, 6.0, 0.05) var normal_strength: float = 1.0:
	set(value):
		normal_strength = value
		_queue_refresh()
## Cuanto oscurece el AO de las capas. Es lo que da volumen con cualquier luz. Mas de 1 exagera.
@export_range(0.0, 2.0, 0.05) var ao_strength: float = 1.0:
	set(value):
		ao_strength = value
		_queue_refresh()

## Donde termina el piso y empieza la pared, medido en la Y de la normal (1 = mira arriba,
## 0 = vertical, -1 = techo). Por debajo de wall_start es pared pura; por encima de wall_end, piso
## puro; entre medio se mezclan. Solo importa para las capas que tienen variante de pared.
@export_range(-1.0, 1.0, 0.01) var wall_start: float = 0.55:
	set(value):
		wall_start = value
		_queue_refresh()
@export_range(-1.0, 1.0, 0.01) var wall_end: float = 0.75:
	set(value):
		wall_end = value
		_queue_refresh()

@export_group("Negro: vacio")
@export var void_albedo: Texture2D:
	set(value):
		void_albedo = value
		_queue_refresh()
@export var void_normal: Texture2D:
	set(value):
		void_normal = value
		_queue_refresh()
## Oclusion ambiental: oscurece juntas y grietas. Vacio = sin AO.
@export var void_ao: Texture2D:
	set(value):
		void_ao = value
		_queue_refresh()
@export var void_tint: Color = Color.WHITE:
	set(value):
		void_tint = value
		_queue_refresh()
## Cuantos metros ocupa una repeticion de la textura.
@export_range(0.1, 50.0, 0.1) var void_tile_meters: float = 4.0:
	set(value):
		void_tile_meters = value
		_queue_refresh()

@export_group("Azul: piedra")
@export var blue_albedo: Texture2D:
	set(value):
		blue_albedo = value
		_queue_refresh()
@export var blue_normal: Texture2D:
	set(value):
		blue_normal = value
		_queue_refresh()
## Oclusion ambiental: oscurece juntas y grietas. Vacio = sin AO.
@export var blue_ao: Texture2D:
	set(value):
		blue_ao = value
		_queue_refresh()
@export var blue_tint: Color = Color.WHITE:
	set(value):
		blue_tint = value
		_queue_refresh()
@export_range(0.1, 50.0, 0.1) var blue_tile_meters: float = 3.0:
	set(value):
		blue_tile_meters = value
		_queue_refresh()

@export_group("Azul: pared")
## Variante de la piedra para las caras verticales (y el techo). Vacio = la pared usa la misma
## piedra que el piso. Se proyecta desde el mundo, no por UV, para que el ladrillo quede derecho.
@export var blue_wall_albedo: Texture2D:
	set(value):
		blue_wall_albedo = value
		_queue_refresh()
@export var blue_wall_normal: Texture2D:
	set(value):
		blue_wall_normal = value
		_queue_refresh()
@export var blue_wall_ao: Texture2D:
	set(value):
		blue_wall_ao = value
		_queue_refresh()
@export var blue_wall_tint: Color = Color.WHITE:
	set(value):
		blue_wall_tint = value
		_queue_refresh()
@export_range(0.1, 50.0, 0.1) var blue_wall_tile_meters: float = 2.0:
	set(value):
		blue_wall_tile_meters = value
		_queue_refresh()

@export_group("Rojo: por definir")
## Vacio = el rojo se pinta igual que el negro hasta que se le asigne algo.
@export var red_albedo: Texture2D:
	set(value):
		red_albedo = value
		_queue_refresh()
@export var red_normal: Texture2D:
	set(value):
		red_normal = value
		_queue_refresh()
## Oclusion ambiental: oscurece juntas y grietas. Vacio = sin AO.
@export var red_ao: Texture2D:
	set(value):
		red_ao = value
		_queue_refresh()
@export var red_tint: Color = Color.WHITE:
	set(value):
		red_tint = value
		_queue_refresh()
@export_range(0.1, 50.0, 0.1) var red_tile_meters: float = 4.0:
	set(value):
		red_tile_meters = value
		_queue_refresh()

@export_group("Verde: cesped")
## De donde sale el color del piso verde: el material del piso del campo (campo_ground.tres).
@export var grass_floor_material: ShaderMaterial:
	set(value):
		grass_floor_material = value
		_shared_params.clear()
		_leaf_params.clear()
## El material de las matas: el mismo del campo (cesped_campo.tres). Es un recurso compartido, asi
## que el sembrador del campo es quien le empuja el billboard, el atlas y la posicion del jugador.
@export var blade_material: ShaderMaterial:
	set(value):
		blade_material = value
		_shared_params.clear()
		_leaf_params.clear()
		_queue_refresh()
## Solo con un `blade_material` del cesped procedural (el de nivel_6, `terrain_grass_material.tres`):
## de aca sale cuanto queda de cada sector en cada LOD (`lod_density`). Usar el mismo tuning que el
## terreno, asi el splat ralea igual que el resto del campo.
@export var grass_tuning: ProceduralGrassTuning:
	set(value):
		grass_tuning = value
		_queue_refresh()
## Matas por metro cuadrado donde el verde es pleno. El campo sortea ~8.
@export_range(0.0, 30.0, 0.5) var grass_density: float = 8.0:
	set(value):
		grass_density = value
		_queue_refresh()
## Cuanto verde hace falta para que nazca una mata. Justo en el umbral nace una de cada dos.
@export_range(0.0, 1.0, 0.01) var grass_threshold: float = 0.5:
	set(value):
		grass_threshold = value
		_queue_refresh()
## Ancho del degrade del borde: el cesped se ralea en vez de cortarse en seco contra la piedra.
@export_range(0.0, 0.5, 0.01) var grass_softness: float = 0.15:
	set(value):
		grass_softness = value
		_queue_refresh()
## Que tan horizontal tiene que ser una cara para llevar matas (dot de su normal contra arriba).
@export_range(0.0, 1.0, 0.01) var grass_min_up: float = 0.7:
	set(value):
		grass_min_up = value
		_queue_refresh()
## Ancho y altura de la mata media, en metros. Mismo sentido que en StylizedGrass.
@export var blade_size: Vector2 = Vector2(0.9, 0.9):
	set(value):
		blade_size = value
		_queue_refresh()
@export_range(0.0, 1.0, 0.05) var size_variation: float = 0.25:
	set(value):
		size_variation = value
		_queue_refresh()
@export var random_seed: int = 1:
	set(value):
		random_seed = value
		_queue_refresh()
## Tope de matas, para que un splatmap pintado entero de verde no cuelgue el editor.
@export_range(0, 200000, 1000) var max_blades: int = 60000:
	set(value):
		max_blades = value
		_queue_refresh()
## Corte por distancia de cada sector, igual que el campo. 0 = sin limite.
@export_range(0.0, 400.0, 5.0) var view_distance: float = 70.0:
	set(value):
		view_distance = value
		_queue_refresh()
@export_range(0.0, 80.0, 1.0) var view_fade: float = 30.0:
	set(value):
		view_fade = value
		_queue_refresh()
enum WallLeavesDirection {
	COLGANDO_ABAJO = 0,
	TREPANDO_ARRIBA = 1,
	ALEATORIO = 2,
}

@export_group("Verde: hojas de pared")
## Material de las hojas pegadas a la pared (usa puente_hojas_pared.gdshader).
@export var wall_leaves_material: ShaderMaterial:
	set(value):
		wall_leaves_material = value
		_shared_params.clear()
		_leaf_params.clear()
		_update_wall_leaves_material()
		_queue_refresh()
## Textura 1 de la silueta / mascara alfa de las hojas (por defecto leaf_alpha.png de los arboles).
## Arrastra aqui cualquier textura PNG para cambiar la silueta/hoja.
@export var wall_leaves_texture: Texture2D:
	set(value):
		wall_leaves_texture = value
		_update_wall_leaves_material()
		_queue_refresh()
## Umbral de recorte alfa para la Textura 1 (mas alto = hojas mas finas; mas bajo = hojas mas pobladas/gruesas).
@export_range(0.05, 0.95, 0.01) var wall_leaves_alpha_scissor: float = 0.45:
	set(value):
		wall_leaves_alpha_scissor = value
		_update_wall_leaves_material()
		_queue_refresh()
## Escala o tamano de las hojas de la Textura 1 en la pared.
@export var wall_leaves_scale: float = 1.0:
	set(value):
		wall_leaves_scale = value
		_queue_refresh()
## Textura 2 opcional de hojas para mezclar con la Textura 1.
@export var wall_leaves_texture_2: Texture2D:
	set(value):
		wall_leaves_texture_2 = value
		_update_wall_leaves_material()
		_queue_refresh()
## Umbral de recorte alfa para la Textura 2.
@export_range(0.05, 0.95, 0.01) var wall_leaves_alpha_scissor_2: float = 0.45:
	set(value):
		wall_leaves_alpha_scissor_2 = value
		_update_wall_leaves_material()
		_queue_refresh()
## Escala o tamano de las hojas de la Textura 2 en la pared.
@export var wall_leaves_scale_2: float = 1.0:
	set(value):
		wall_leaves_scale_2 = value
		_queue_refresh()
## Proporcion o balance entre Textura 1 y Textura 2 (de 0 a 100):
## 100 = 100% Textura 1.
## 0 = 100% Textura 2.
## 50 = Mitad y mitad (50% Textura 1, 50% Textura 2).
@export_range(0.0, 100.0, 1.0) var wall_leaves_texture_tuning: float = 100.0:
	set(value):
		wall_leaves_texture_tuning = value
		_queue_refresh()
## Fuerza con la que el sol ilumina las hojas en la pared (mas alto = hojas mas brillantes bajo el sol).
@export_range(0.0, 3.0, 0.05) var wall_leaves_sun_strength: float = 1.0:
	set(value):
		wall_leaves_sun_strength = value
		_update_wall_leaves_material()
## Inclinacion de las hojas hacia el cielo para capturar la luz del sol (0 = normal plana de pared; 1 = encarada al cielo como el pasto).
@export_range(0.0, 1.0, 0.05) var wall_leaves_up_bias: float = 0.85:
	set(value):
		wall_leaves_up_bias = value
		_update_wall_leaves_material()
## Multiplicador de brillo del albedo del follaje.
@export_range(0.5, 3.0, 0.05) var wall_leaves_brightness: float = 1.0:
	set(value):
		wall_leaves_brightness = value
		_update_wall_leaves_material()
## Si es true, multiplica el color del cesped por el color propio del PNG. Si es false, usa el color puro del cesped.
@export var wall_leaves_use_texture_color: bool = false:
	set(value):
		wall_leaves_use_texture_color = value
		_update_wall_leaves_material()
## Ramilletes de hojas por metro cuadrado sobre caras de pared donde el splatmap esta pintado de verde.
@export_range(0.0, 30.0, 0.5) var wall_leaves_density: float = 8.0:
	set(value):
		wall_leaves_density = value
		_queue_refresh()
## Cuanto verde hace falta en la pared para que nazca un ramillete de hojas.
@export_range(0.0, 1.0, 0.01) var wall_leaves_threshold: float = 0.4:
	set(value):
		wall_leaves_threshold = value
		_queue_refresh()
## Direccion general en la que crecen o caen las hojas en el muro.
@export var wall_leaves_direction: WallLeavesDirection = WallLeavesDirection.COLGANDO_ABAJO:
	set(value):
		wall_leaves_direction = value
		_queue_refresh()
## Giro o angulo adicional en grados (-180 a 180) para orientar las hojas en la pared.
@export_range(-180.0, 180.0, 1.0) var wall_leaves_angle: float = 0.0:
	set(value):
		wall_leaves_angle = value
		_queue_refresh()
## Variacion aleatoria de tamano entre ramilletes de hojas.
@export_range(0.0, 1.0, 0.05) var wall_leaves_variation: float = 0.3:
	set(value):
		wall_leaves_variation = value
		_queue_refresh()
## Despegue respecto al muro en metros (evita que las hojas queden enterradas en piedras o ladrillos).
@export_range(0.01, 0.30, 0.005) var wall_leaves_wall_offset: float = 0.06:
	set(value):
		wall_leaves_wall_offset = value
		_queue_refresh()
## Tope maximo de ramilletes de hojas en la pared.
@export_range(0, 100000, 1000) var max_wall_leaves: int = 30000:
	set(value):
		max_wall_leaves = value
		_queue_refresh()
## Alcance propio de las hojas (no el del cesped: son muchas menos y se ven desde lejos).
## Hasta aca van completas; el LOD recien ralea despues.
@export_range(0.0, 500.0, 5.0) var wall_leaves_full_distance: float = 100.0:
	set(value):
		wall_leaves_full_distance = value
		_queue_refresh()
## Desde la distancia completa hasta aca quedan a la mitad; mas alla, a un cuarto.
@export_range(0.0, 500.0, 5.0) var wall_leaves_half_distance: float = 150.0:
	set(value):
		wall_leaves_half_distance = value
		_queue_refresh()
## Cada ramillete se achica hasta desaparecer en esta distancia (sin pop). 0 = sin limite.
@export_range(0.0, 800.0, 5.0) var wall_leaves_view_distance: float = 220.0:
	set(value):
		wall_leaves_view_distance = value
		_queue_refresh()
## Metros antes de `wall_leaves_view_distance` en los que se van achicando.
@export_range(0.0, 100.0, 1.0) var wall_leaves_view_fade: float = 30.0:
	set(value):
		wall_leaves_view_fade = value
		_queue_refresh()
@export_group("")

## Copiados de StylizedGrass, igual que hace AreaShape3D y por el mismo motivo: nombrar esa clase
## arrastra sus preloads. Si cambian alla, hay que cambiarlos aca.
const CARD_SIZE: Vector2 = Vector2(0.40, 0.60)
const VARIANT_ROW: Array[int] = [2, 1, 0, 3]
## Tope del desplazamiento del shader del cesped, para el AABB de cada sector.
const MAX_DISPLACEMENT: float = 2.5
## Lado de cada sector de matas, en metros: lo que el corte por distancia saca de a uno.
const SECTOR_SIZE: float = 16.0
const GENERATED: StringName = &"splat_surface_generated"
## Con este shader las matas son mechones del campo GPU de nivel_6: la CPU solo pone la raiz de cada
## uno y el shader hace tamaño, giro, viento, paleta, empuje del jugador y LOD.
const PROCEDURAL_SHADER: Shader = preload("res://world/stylized_3/procedural_grass.gdshader")
## La misma malla de tres tarjetas que usa TerrainGrass cuando el material va en modo terreno.
const TUFT_MESH: ArrayMesh = preload("res://visual/terrain_grass/grass_tuft.obj")
## Igual que TerrainGrass: los uniforms no avisan cuando cambian, se revisan a 10 Hz.
const SYNC_INTERVAL: float = 0.1

var _refresh_pending: bool = false
## Uniforms que el material del puente comparte con el del piso del campo (zonas, manchon, sombra
## de hojas). Se calcula una vez; se vacia cuando cambia alguno de los dos materiales.
var _shared_params: Array[StringName] = []
## Lo mismo para las hojas de pared: su shader tiene uniforms (viento) que el del piso no.
var _leaf_params: Array[StringName] = []
var _sync_left: float = 0.0
## Sectores de mechones procedurales y de hojas de pared, para bajarles el LOD segun la camara.
var _tuft_sectors: Array[MultiMeshInstance3D] = []
var _leaf_sectors: Array[MultiMeshInstance3D] = []
## Las distancias de las hojas son suyas: el sync del cesped no las pisa.
const LEAF_OWN_PARAMS: Array[StringName] = [&"lod_distances", &"fade_end", &"sector_fade"]
## Copias de `surface_material`, una por superficie, cuando hay `surface_splat_maps`.
var _surface_materials: Array[ShaderMaterial] = []
## Splatmaps cuyo `changed` se escucha. Al pintar en Blender y guardar la imagen, Godot reimporta el
## PNG y la textura avisa: sin esto el material mostraria el splat nuevo con las matas del viejo.
var _watched_maps: Array[Texture2D] = []

func _ready() -> void:
	set_notify_transform(true)
	_refresh()

func _process(delta: float) -> void:
	_sync_left -= delta
	if _sync_left <= 0.0:
		_sync_left = SYNC_INTERVAL
		_sync_grass_floor()
	_update_tuft_lods()

func _notification(what: int) -> void:
	# Las matas viven en coordenadas de mundo: si el puente se mueve en el editor, se resiembran.
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		_queue_refresh()

func _queue_refresh() -> void:
	if not is_node_ready() or _refresh_pending:
		return
	_refresh_pending = true
	_refresh.call_deferred()

func _refresh() -> void:
	_refresh_pending = false
	_watch_maps()
	_apply_material()
	_sow_grass()

func _watch_maps() -> void:
	for map: Texture2D in _watched_maps:
		if is_instance_valid(map) and map.changed.is_connected(_queue_refresh):
			map.changed.disconnect(_queue_refresh)
	_watched_maps.clear()
	var maps: Array[Texture2D] = surface_splat_maps.duplicate()
	maps.append(splat_map)
	for map: Texture2D in maps:
		if map != null and not _watched_maps.has(map):
			map.changed.connect(_queue_refresh)
			_watched_maps.append(map)

func _target_mesh() -> MeshInstance3D:
	return get_node_or_null(target) as MeshInstance3D

func _apply_material() -> void:
	var mesh_instance: MeshInstance3D = _target_mesh()
	if mesh_instance == null or surface_material == null:
		return
	if surface_splat_maps.is_empty() or mesh_instance.mesh == null:
		_surface_materials.clear()
		mesh_instance.material_override = surface_material
		_push_params(surface_material, splat_map)
	else:
		mesh_instance.material_override = null
		var surface_count: int = mesh_instance.mesh.get_surface_count()
		while _surface_materials.size() < surface_count:
			_surface_materials.append(surface_material.duplicate() as ShaderMaterial)
		_surface_materials.resize(surface_count)
		for surface: int in range(surface_count):
			var m: ShaderMaterial = _surface_materials[surface]
			_push_params(m, _splat_for(surface))
			var uv_meters: float = surface_uv_meters[surface] if surface < surface_uv_meters.size() else 0.0
			m.set_shader_parameter(&"uv_meters", uv_meters if uv_meters > 0.0 else surface_material.get_shader_parameter(&"uv_meters"))
			mesh_instance.set_surface_override_material(surface, m)
	_update_wall_leaves_material()

## El splatmap de una superficie: el suyo si lo tiene, si no el general.
func _splat_for(surface: int) -> Texture2D:
	if surface < surface_splat_maps.size() and surface_splat_maps[surface] != null:
		return surface_splat_maps[surface]
	return splat_map

func _push_params(m: ShaderMaterial, map: Texture2D) -> void:
	m.set_shader_parameter(&"splat_map", map)
	m.set_shader_parameter(&"blend_sharpness", blend_sharpness)
	m.set_shader_parameter(&"normal_strength", normal_strength)
	m.set_shader_parameter(&"ao_strength", ao_strength)
	m.set_shader_parameter(&"wall_start", wall_start)
	m.set_shader_parameter(&"wall_end", wall_end)
	m.set_shader_parameter(&"blue_has_wall", blue_wall_albedo != null)
	m.set_shader_parameter(&"blue_wall_albedo", blue_wall_albedo)
	m.set_shader_parameter(&"blue_wall_normal", blue_wall_normal)
	m.set_shader_parameter(&"blue_wall_ao", blue_wall_ao)
	m.set_shader_parameter(&"blue_wall_tint", blue_wall_tint)
	m.set_shader_parameter(&"blue_wall_tile_meters", blue_wall_tile_meters)
	m.set_shader_parameter(&"void_ao", void_ao)
	m.set_shader_parameter(&"blue_ao", blue_ao)
	m.set_shader_parameter(&"void_albedo", void_albedo)
	m.set_shader_parameter(&"void_normal", void_normal)
	m.set_shader_parameter(&"void_tint", void_tint)
	m.set_shader_parameter(&"void_tile_meters", void_tile_meters)
	m.set_shader_parameter(&"blue_albedo", blue_albedo)
	m.set_shader_parameter(&"blue_normal", blue_normal)
	m.set_shader_parameter(&"blue_tint", blue_tint)
	m.set_shader_parameter(&"blue_tile_meters", blue_tile_meters)
	# Rojo sin definir = se ve como el vacio, no como un blanco que delate que falta.
	var red_defined: bool = red_albedo != null
	m.set_shader_parameter(&"red_albedo", red_albedo if red_defined else void_albedo)
	m.set_shader_parameter(&"red_normal", red_normal if red_defined else void_normal)
	m.set_shader_parameter(&"red_ao", red_ao if red_defined else void_ao)
	m.set_shader_parameter(&"red_tint", red_tint if red_defined else void_tint)
	m.set_shader_parameter(&"red_tile_meters", red_tile_meters if red_defined else void_tile_meters)

func _update_wall_leaves_material() -> void:
	var mat: ShaderMaterial = wall_leaves_material
	if mat == null:
		return
	if wall_leaves_texture != null:
		mat.set_shader_parameter(&"leaf_texture", wall_leaves_texture)
	mat.set_shader_parameter(&"alpha_scissor", wall_leaves_alpha_scissor)
	mat.set_shader_parameter(&"has_texture_2", wall_leaves_texture_2 != null)
	if wall_leaves_texture_2 != null:
		mat.set_shader_parameter(&"leaf_texture_2", wall_leaves_texture_2)
		mat.set_shader_parameter(&"alpha_scissor_2", wall_leaves_alpha_scissor_2)
	mat.set_shader_parameter(&"sun_strength", wall_leaves_sun_strength)
	mat.set_shader_parameter(&"normal_up_bias", wall_leaves_up_bias)
	mat.set_shader_parameter(&"leaf_brightness", wall_leaves_brightness)
	mat.set_shader_parameter(&"use_texture_color", wall_leaves_use_texture_color)

## Copia al material del puente los uniforms que comparte con el piso del campo, y a las hojas de
## pared los que comparten con el cesped (paleta y viento). A 10 Hz y no una vez: ControlsV2 y
## WorldVisual los reescriben en vivo, y el verde del puente tiene que ser el mismo color que el
## piso que tiene al lado. Solo escribe lo que cambio.
func _sync_grass_floor() -> void:
	if surface_material == null and wall_leaves_material == null:
		return
	var src_mat: ShaderMaterial = blade_material if blade_material != null else grass_floor_material
	if src_mat == null:
		return
	if _shared_params.is_empty() and surface_material != null:
		_shared_params = _collect_shared_params(surface_material.shader)
	if _leaf_params.is_empty() and wall_leaves_material != null:
		_leaf_params = _collect_shared_params(wall_leaves_material.shader)
		for own: StringName in LEAF_OWN_PARAMS:
			_leaf_params.erase(own)
	for param: StringName in _shared_params:
		var value: Variant = _source_param(src_mat, param)
		if value == null:
			continue
		if surface_material.get_shader_parameter(param) != value:
			surface_material.set_shader_parameter(param, value)
		for m: ShaderMaterial in _surface_materials:
			if m.get_shader_parameter(param) != value:
				m.set_shader_parameter(param, value)
	for param: StringName in _leaf_params:
		var value: Variant = _source_param(src_mat, param)
		if value != null and wall_leaves_material.get_shader_parameter(param) != value:
			wall_leaves_material.set_shader_parameter(param, value)

func _source_param(src_mat: ShaderMaterial, param: StringName) -> Variant:
	var value: Variant = src_mat.get_shader_parameter(param)
	if value == null and grass_floor_material != null:
		value = grass_floor_material.get_shader_parameter(param)
	return value

## Uniforms de `target_shader` que existen en el cesped o en el piso del campo.
func _collect_shared_params(target_shader: Shader) -> Array[StringName]:
	var shared: Array[StringName] = []
	var src_mat: ShaderMaterial = blade_material if blade_material != null else grass_floor_material
	if src_mat == null or src_mat.shader == null or target_shader == null:
		return shared
	var src_names: Dictionary[StringName, bool] = {}
	for uniform: Dictionary in src_mat.shader.get_shader_uniform_list():
		src_names[StringName(uniform.name)] = true
	if grass_floor_material != null and grass_floor_material.shader != null:
		for uniform: Dictionary in grass_floor_material.shader.get_shader_uniform_list():
			src_names[StringName(uniform.name)] = true
	for uniform: Dictionary in target_shader.get_shader_uniform_list():
		var param: StringName = StringName(uniform.name)
		if src_names.has(param):
			shared.append(param)
	return shared

func _sow_grass() -> void:
	_clear()
	var mesh_instance: MeshInstance3D = _target_mesh()
	if mesh_instance == null or mesh_instance.mesh == null:
		return
	var sow_floor: bool = blade_material != null and grass_density > 0.0 and max_blades > 0
	var procedural: bool = _procedural_blades()
	var sow_walls: bool = wall_leaves_density > 0.0 and max_wall_leaves > 0
	if not sow_floor and not sow_walls:
		return
	var images: Dictionary[Texture2D, Image] = {}

	var mesh: Mesh = mesh_instance.mesh
	var xform: Transform3D = mesh_instance.global_transform
	var normal_basis: Basis = xform.basis.inverse().transposed()
	var width_scale: float = maxf(blade_size.x, 0.01) / CARD_SIZE.x
	var mesh_scale: Vector3 = Vector3(width_scale, maxf(blade_size.y, 0.01) / CARD_SIZE.y, width_scale)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = random_seed
	var floor_cards: Dictionary[Vector2i, Array] = {}
	var floor_rows: Dictionary[Vector2i, PackedFloat32Array] = {}
	var wall_cards: Dictionary[Vector2i, Array] = {}
	var wall_tex_choice: Dictionary[Vector2i, PackedFloat32Array] = {}
	var floor_total: int = 0
	var wall_total: int = 0

	for surface: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if uvs.is_empty() or normals.is_empty():
			continue
		var map: Texture2D = _splat_for(surface)
		if map == null:
			continue
		if not images.has(map):
			images[map] = _readable_image(map)
		var image: Image = images[map]
		if image == null:
			continue
		var index_count: int = indices.size() if not indices.is_empty() else vertices.size()
		for corner: int in range(0, index_count - 2, 3):
			var i0: int = indices[corner] if not indices.is_empty() else corner
			var i1: int = indices[corner + 1] if not indices.is_empty() else corner + 1
			var i2: int = indices[corner + 2] if not indices.is_empty() else corner + 2
			# La normal sale de los vertices y no del producto cruz: el winding de Godot y el de
			# Blender no coinciden, y el cruz daria el piso mirando para abajo.
			var up: Vector3 = (normal_basis * (normals[i0] + normals[i1] + normals[i2])).normalized()
			var up_dot: float = up.dot(Vector3.UP)
			var is_floor: bool = up_dot >= grass_min_up
			var is_wall: bool = not is_floor and up_dot > -0.7

			var a: Vector3 = xform * vertices[i0]
			var edge_b: Vector3 = xform * vertices[i1] - a
			var edge_c: Vector3 = xform * vertices[i2] - a
			var tri_area: float = edge_b.cross(edge_c).length() * 0.5

			# --- CESPED EN PISO ---
			if is_floor and sow_floor and floor_total < max_blades:
				var expected: float = tri_area * grass_density
				var tries: int = int(expected)
				if rng.randf() < expected - float(tries):
					tries += 1
				for _try: int in range(tries):
					var r1: float = rng.randf()
					var r2: float = rng.randf()
					if r1 + r2 > 1.0:
						r1 = 1.0 - r1
						r2 = 1.0 - r2
					var uv: Vector2 = uvs[i0] + (uvs[i1] - uvs[i0]) * r1 + (uvs[i2] - uvs[i0]) * r2
					var green: float = _green_at(image, uv)
					var density: float = smoothstep(grass_threshold - grass_softness, grass_threshold + grass_softness, green)
					var dice: float = rng.randf()
					var choice: float = rng.randf()
					var spin: float = rng.randf_range(0.0, TAU)
					var factor: float = maxf(0.1, 1.0 + rng.randf_range(-size_variation, size_variation))
					if dice > density:
						continue
					var spot: Vector3 = a + edge_b * r1 + edge_c * r2
					var variant: int = 0 if choice < 0.40 else (1 if choice < 0.90 else 2)
					var cell: Vector2i = Vector2i(floori(spot.x / SECTOR_SIZE), floori(spot.z / SECTOR_SIZE))
					if not floor_cards.has(cell):
						floor_cards[cell] = []
						floor_rows[cell] = PackedFloat32Array()
					if procedural:
						# El shader pone tamaño y giro: aca solo la raiz.
						floor_cards[cell].append(spot)
					else:
						floor_cards[cell].append(Transform3D(Basis(Vector3.UP, spin).scaled(mesh_scale * factor), spot))
						floor_rows[cell].append(float(VARIANT_ROW[variant]))
					floor_total += 1
					if floor_total >= max_blades:
						break

			# --- HOJAS EN PARED ---
			elif is_wall and sow_walls and wall_total < max_wall_leaves:
				var wall_expected: float = tri_area * wall_leaves_density
				var wall_tries: int = int(wall_expected)
				if rng.randf() < wall_expected - float(wall_tries):
					wall_tries += 1
				for _wtry: int in range(wall_tries):
					var r1: float = rng.randf()
					var r2: float = rng.randf()
					if r1 + r2 > 1.0:
						r1 = 1.0 - r1
						r2 = 1.0 - r2
					var uv: Vector2 = uvs[i0] + (uvs[i1] - uvs[i0]) * r1 + (uvs[i2] - uvs[i0]) * r2
					var green: float = _green_at(image, uv)
					var density: float = smoothstep(wall_leaves_threshold - grass_softness, wall_leaves_threshold + grass_softness, green)
					var dice: float = rng.randf()
					if dice > density:
						continue
					# Despegue configurable de la pared para evitar z-fighting e interseccion
					var spot: Vector3 = a + edge_b * r1 + edge_c * r2 + up * wall_leaves_wall_offset
					var z_axis: Vector3 = up
					var proj_up: Vector3 = Vector3.UP - z_axis * z_axis.dot(Vector3.UP)
					if proj_up.length_squared() < 0.01:
						proj_up = Vector3.FORWARD - z_axis * z_axis.dot(Vector3.FORWARD)
					var y_axis: Vector3 = proj_up.normalized()
					var x_axis: Vector3 = y_axis.cross(z_axis).normalized()

					# Direccion base elegida por el usuario:
					var base_angle: float = 0.0
					if wall_leaves_direction == WallLeavesDirection.COLGANDO_ABAJO:
						base_angle = PI # Cuelgan hacia abajo (-Y del mundo)
					elif wall_leaves_direction == WallLeavesDirection.TREPANDO_ARRIBA:
						base_angle = 0.0 # Crecen hacia arriba (+Y del mundo)
					else:
						base_angle = rng.randf_range(-PI, PI)

					var random_spin: float = rng.randf_range(-PI * 0.15, PI * 0.15) if wall_leaves_direction != WallLeavesDirection.ALEATORIO else 0.0
					var total_spin: float = base_angle + deg_to_rad(wall_leaves_angle) + random_spin
					var spin_basis: Basis = Basis(z_axis, total_spin)
					# Decidir textura (0.0 = Textura 1, 1.0 = Textura 2) segun wall_leaves_texture_tuning (0 a 100)
					var use_second_tex: bool = false
					if wall_leaves_texture_2 != null:
						if wall_leaves_texture_tuning <= 0.0:
							use_second_tex = true
						elif wall_leaves_texture_tuning >= 100.0:
							use_second_tex = false
						else:
							use_second_tex = (rng.randf() * 100.0) >= wall_leaves_texture_tuning

					var current_scale: float = wall_leaves_scale_2 if use_second_tex else wall_leaves_scale
					var factor: float = current_scale * maxf(0.1, 1.0 + rng.randf_range(-wall_leaves_variation, wall_leaves_variation))
					var leaf_basis: Basis = (spin_basis * Basis(x_axis, y_axis, z_axis)).scaled(Vector3.ONE * factor)
					var cell: Vector2i = Vector2i(floori(spot.x / SECTOR_SIZE), floori(spot.z / SECTOR_SIZE))
					if not wall_cards.has(cell):
						wall_cards[cell] = []
						wall_tex_choice[cell] = PackedFloat32Array()
					wall_cards[cell].append(Transform3D(leaf_basis, spot))
					wall_tex_choice[cell].append(1.0 if use_second_tex else 0.0)
					wall_total += 1
					if wall_total >= max_wall_leaves:
						break

	if procedural:
		_build_tuft_sectors(floor_cards)
	else:
		_build_sectors(floor_cards, floor_rows)
	_build_wall_sectors(wall_cards, wall_tex_choice)

func _procedural_blades() -> bool:
	return blade_material != null and blade_material.shader == PROCEDURAL_SHADER

## Sectores del cesped de nivel_6 sobre la malla: un MultiMesh por sector con las raices y el mismo
## material que TerrainGrass, asi ControlsV2 (viento, paleta, luz, empuje) los mueve a la vez. Los
## mechones van barajados para que el LOD por INSTANCE_ID ralee parejo y no por triangulos.
func _build_tuft_sectors(cards: Dictionary[Vector2i, Array]) -> void:
	if cards.is_empty():
		return
	var mesh: Mesh = TUFT_MESH if blade_material.get_shader_parameter(&"terrain_enabled") == true else _build_card()
	var lod_density: Vector3 = grass_tuning.lod_density if grass_tuning != null else Vector3(1.0, 0.5, 0.25)
	var dims: Vector2 = _blade_param(&"blade_dimensions", Vector2(0.9, 0.9))
	var variation: float = _blade_param(&"blade_variation", 0.25)
	var widest: float = float(_blade_param(&"max_width", 2.5)) * float(_blade_param(&"distant_width", 1.3))
	var reach: float = dims.y * (1.0 + variation) * 2.0 + absf(float(_blade_param(&"wind_strength", 0.4))) \
		+ absf(float(_blade_param(&"player_strength", 0.65))) + 0.3 + dims.x * widest * (1.0 + variation)
	var fade_end: float = _blade_param(&"fade_end", view_distance)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	for cell: Vector2i in cards:
		var roots: Array = cards[cell]
		rng.seed = hash(Vector3i(cell.x, cell.y, random_seed))
		for index: int in range(roots.size() - 1, 0, -1):
			var other: int = rng.randi_range(0, index)
			var held: Vector3 = roots[index]
			roots[index] = roots[other]
			roots[other] = held
		var origin: Vector3 = Vector3(cell.x * SECTOR_SIZE, 0.0, cell.y * SECTOR_SIZE)
		var count: int = roots.size()
		# Buffer armado de una: identidad + origen relativo al sector, 12 floats por mechon.
		var buffer: PackedFloat32Array = PackedFloat32Array()
		buffer.resize(count * 12)
		var bounds: AABB = AABB()
		for index: int in range(count):
			var local: Vector3 = roots[index] - origin
			var at: int = index * 12
			buffer[at] = 1.0
			buffer[at + 3] = local.x
			buffer[at + 5] = 1.0
			buffer[at + 7] = local.y
			buffer[at + 10] = 1.0
			buffer[at + 11] = local.z
			bounds = AABB(local, Vector3.ZERO) if index == 0 else bounds.expand(local)
		var instances: MultiMesh = MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = mesh
		instances.instance_count = count
		instances.buffer = buffer
		instances.custom_aabb = bounds.grow(reach)
		var sector: MultiMeshInstance3D = MultiMeshInstance3D.new()
		sector.name = "Cesped_%d_%d" % [cell.x, cell.y]
		sector.top_level = true
		sector.multimesh = instances
		sector.material_override = blade_material
		sector.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sector.set_instance_shader_parameter(&"placed_tufts", 1.0)
		sector.set_instance_shader_parameter(&"sector_origin", origin)
		sector.set_instance_shader_parameter(&"placed_lod_counts", Vector2(roundf(count * lod_density.y), roundf(count * lod_density.z)))
		# El shader achica cada mechon hasta fade_end; el corte del motor queda justo detras, sin FADE_SELF.
		if fade_end > 0.0:
			sector.visibility_range_end = fade_end + instances.custom_aabb.size.length() * 0.5
			sector.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		sector.set_meta(GENERATED, true)
		add_child(sector)
		sector.global_transform = Transform3D(Basis.IDENTITY, origin)
		_tuft_sectors.append(sector)

func _blade_param(param: StringName, fallback: Variant) -> Variant:
	var value: Variant = blade_material.get_shader_parameter(param)
	return fallback if value == null else value

## Como ProceduralGrass._update_lods: el sector entero cambia de cantidad solo cuando todo su AABB
## cruzo el umbral; el shader ya desvanecio uno por uno los mechones que sobran.
func _update_tuft_lods() -> void:
	if _tuft_sectors.is_empty() and _leaf_sectors.is_empty():
		return
	var camera: Camera3D = _lod_camera()
	if camera == null:
		return
	var lod_density: Vector3 = grass_tuning.lod_density if grass_tuning != null else Vector3(1.0, 0.5, 0.25)
	if not _tuft_sectors.is_empty() and blade_material != null:
		_apply_lods(_tuft_sectors, _blade_param(&"lod_distances", Vector2(28.0, 48.0)), lod_density, camera)
	_apply_lods(_leaf_sectors, Vector2(wall_leaves_full_distance, wall_leaves_half_distance), lod_density, camera)

func _apply_lods(sectors: Array[MultiMeshInstance3D], distances: Vector2, lod_density: Vector3, camera: Camera3D) -> void:
	for sector: MultiMeshInstance3D in sectors:
		if not is_instance_valid(sector):
			continue
		var instances: MultiMesh = sector.multimesh
		var bounds: AABB = instances.custom_aabb
		var local: Vector3 = camera.global_position - sector.global_position
		var distance: float = local.distance_to(local.clamp(bounds.position, bounds.end))
		var share: float = lod_density.x if distance < distances.x else (lod_density.y if distance < distances.y else lod_density.z)
		var shown: int = mini(instances.instance_count, roundi(instances.instance_count * share))
		if instances.visible_instance_count != shown:
			instances.visible_instance_count = shown

func _lod_camera() -> Camera3D:
	# Con PixelArtViewport la camara que manda esta en el SubViewport del grupo camera_output.
	for output: Node in get_tree().get_nodes_in_group("camera_output"):
		if output is SubViewport:
			var camera: Camera3D = (output as SubViewport).get_camera_3d()
			if camera != null:
				return camera
	return get_viewport().get_camera_3d()

func _readable_image(map: Texture2D) -> Image:
	var image: Image = map.get_image()
	if image != null and image.is_compressed():
		image = image.duplicate()
		image.decompress()
	return image

## Lee el verde del splatmap con la misma normalizacion que el shader: un pixel mitad verde mitad
## azul cuenta como medio verde, igual que en el color del piso.
func _green_at(image: Image, uv: Vector2) -> float:
	var x: int = clampi(int(uv.x * image.get_width()), 0, image.get_width() - 1)
	var y: int = clampi(int(uv.y * image.get_height()), 0, image.get_height() - 1)
	var pixel: Color = image.get_pixel(x, y)
	var painted: float = pixel.r + pixel.g + pixel.b
	var empty: float = clampf(1.0 - painted, 0.0, 1.0)
	return pixel.g / maxf(painted + empty, 0.0001)

func _build_sectors(cards: Dictionary[Vector2i, Array], rows: Dictionary[Vector2i, PackedFloat32Array]) -> void:
	if cards.is_empty():
		return
	var card: ArrayMesh = _build_card()
	var reach: float = blade_size.length() * (1.0 + size_variation) * 1.5 + MAX_DISPLACEMENT
	for cell: Vector2i in cards:
		var transforms: Array = cards[cell]
		var sector_rows: PackedFloat32Array = rows[cell]
		var origin: Vector3 = Vector3(cell.x * SECTOR_SIZE, 0.0, cell.y * SECTOR_SIZE)
		var instances: MultiMesh = MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		# use_custom_data ANTES de instance_count: tocar el formato despues resetea el buffer.
		instances.use_custom_data = true
		instances.mesh = card
		instances.instance_count = transforms.size()
		var bounds: AABB = AABB()
		for index: int in range(transforms.size()):
			var blade: Transform3D = transforms[index]
			blade.origin -= origin
			instances.set_instance_transform(index, blade)
			# Fila del atlas / 255, igual que StylizedGrass: sobrevive a un buffer de 8 bits.
			instances.set_instance_custom_data(index, Color(sector_rows[index] / 255.0, 0.0, 0.0, 0.0))
			bounds = AABB(blade.origin, Vector3.ZERO) if index == 0 else bounds.expand(blade.origin)
		instances.custom_aabb = bounds.grow(reach)
		var sector: MultiMeshInstance3D = MultiMeshInstance3D.new()
		sector.name = "Cesped_%d_%d" % [cell.x, cell.y]
		# top_level: las matas se calcularon en mundo. Asi no heredan la rotacion del puente.
		sector.top_level = true
		sector.multimesh = instances
		sector.material_override = blade_material
		sector.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if view_distance > 0.0:
			sector.visibility_range_end = view_distance
			# Sin FADE_SELF, igual que nivel_6: el fundido del motor pasa el sector a transparente.
			sector.visibility_range_end_margin = view_fade
			sector.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		sector.set_meta(GENERATED, true)
		add_child(sector)
		sector.global_transform = Transform3D(Basis.IDENTITY, origin)

## La carta del atlas, identica a StylizedGrass._build_card(). El winding invertido es a proposito:
## el material del campo cuenta con eso (ver AreaShape3D._build_grass_card).
func _build_card() -> ArrayMesh:
	var half_width: float = CARD_SIZE.x * 0.5
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-half_width, 0.0, 0.0), Vector3(half_width, 0.0, 0.0),
		Vector3(half_width, CARD_SIZE.y, 0.0), Vector3(-half_width, CARD_SIZE.y, 0.0),
	])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([
		Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0),
	])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var card: ArrayMesh = ArrayMesh.new()
	card.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return card

## Cluster de cartas con textura y silueta alfa para fijar sobre las paredes.
## Usa puente_hojas_pared.gdshader y leaf_alpha.png (o la textura configurada en el inspector).
func _build_wall_leaf_mesh() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	var vertices: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()

	# Cluster de 3 cartas en abanico con leve inclinacion y despegue Z
	var card_defs: Array[Dictionary] = [
		{"offset": Vector3(0.0, 0.0, 0.015), "size": Vector2(0.55, 0.60), "rot": 0.0, "var_g": 0.50},
		{"offset": Vector3(-0.06, 0.04, 0.024), "size": Vector2(0.46, 0.50), "rot": -0.45, "var_g": 0.44},
		{"offset": Vector3(0.07, 0.03, 0.028), "size": Vector2(0.44, 0.48), "rot": 0.48, "var_g": 0.56},
	]

	for card: Dictionary in card_defs:
		var start_idx: int = vertices.size()
		var pos_base: Vector3 = card.offset
		var sz: Vector2 = card.size
		var rot: float = card.rot
		var vg: float = card.var_g

		var cos_r: float = cos(rot)
		var sin_r: float = sin(rot)
		var rx: float = cos_r
		var ry: float = sin_r
		var ux: float = -sin_r
		var uy: float = cos_r

		var half_w: float = sz.x * 0.5
		var h: float = sz.y

		# 4 esquinas del quad con despegue Z hacia afuera (+0.025 en puntas)
		var p_bl: Vector3 = pos_base + Vector3(-rx * half_w, -ry * half_w, 0.0)
		var p_br: Vector3 = pos_base + Vector3(rx * half_w, ry * half_w, 0.0)
		var p_tr: Vector3 = pos_base + Vector3(rx * half_w + ux * h, ry * half_w + uy * h, 0.025)
		var p_tl: Vector3 = pos_base + Vector3(-rx * half_w + ux * h, -ry * half_w + uy * h, 0.025)

		var norm: Vector3 = Vector3(0.0, 0.0, 1.0)

		vertices.append(p_bl)
		uvs.append(Vector2(0.0, 1.0))
		normals.append(norm)
		colors.append(Color(0.0, vg, 0.0, 1.0))

		vertices.append(p_br)
		uvs.append(Vector2(1.0, 1.0))
		normals.append(norm)
		colors.append(Color(0.0, vg, 0.0, 1.0))

		vertices.append(p_tr)
		uvs.append(Vector2(1.0, 0.0))
		normals.append(norm)
		colors.append(Color(1.0, vg, 0.0, 1.0))

		vertices.append(p_tl)
		uvs.append(Vector2(0.0, 0.0))
		normals.append(norm)
		colors.append(Color(1.0, vg, 0.0, 1.0))

		indices.append_array(PackedInt32Array([
			start_idx, start_idx + 1, start_idx + 2,
			start_idx, start_idx + 2, start_idx + 3
		]))

	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _build_wall_sectors(cards: Dictionary[Vector2i, Array], tex_choices: Dictionary[Vector2i, PackedFloat32Array]) -> void:
	if cards.is_empty():
		return
	var cluster_mesh: ArrayMesh = _build_wall_leaf_mesh()
	var mat: ShaderMaterial = wall_leaves_material
	if mat == null:
		mat = load("res://world/stylized_3/puente/puente_hojas_pared.tres") as ShaderMaterial
	if mat != null:
		if wall_leaves_texture != null:
			mat.set_shader_parameter(&"leaf_texture", wall_leaves_texture)
		mat.set_shader_parameter(&"alpha_scissor", wall_leaves_alpha_scissor)
		mat.set_shader_parameter(&"has_texture_2", wall_leaves_texture_2 != null)
		if wall_leaves_texture_2 != null:
			mat.set_shader_parameter(&"leaf_texture_2", wall_leaves_texture_2)
			mat.set_shader_parameter(&"alpha_scissor_2", wall_leaves_alpha_scissor_2)
		mat.set_shader_parameter(&"sun_strength", wall_leaves_sun_strength)
		mat.set_shader_parameter(&"normal_up_bias", wall_leaves_up_bias)
		mat.set_shader_parameter(&"leaf_brightness", wall_leaves_brightness)
		mat.set_shader_parameter(&"use_texture_color", wall_leaves_use_texture_color)
	if mat == null:
		return
	var reach: float = 1.0 + MAX_DISPLACEMENT
	# Las hojas se achican solas hasta su distancia (como el cesped) y el sector se corta detras: sin
	# esto el corte del motor las hacia aparecer y desaparecer de golpe. Distancias propias, no las
	# del cesped: el sync no las pisa (LEAF_OWN_PARAMS).
	var leaf_fade_end: float = wall_leaves_view_distance
	mat.set_shader_parameter(&"fade_end", leaf_fade_end if leaf_fade_end > 0.0 else 100000.0)
	mat.set_shader_parameter(&"sector_fade", wall_leaves_view_fade)
	mat.set_shader_parameter(&"lod_distances", Vector2(wall_leaves_full_distance, wall_leaves_half_distance))
	var lod_density: Vector3 = grass_tuning.lod_density if grass_tuning != null else Vector3(1.0, 0.5, 0.25)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	for cell: Vector2i in cards:
		var transforms: Array = cards[cell]
		var choices: PackedFloat32Array = tex_choices.get(cell, PackedFloat32Array())
		var count: int = transforms.size()
		choices.resize(count)
		# Barajados como los mechones: el LOD por INSTANCE_ID ralea parejo y no por triangulos.
		rng.seed = hash(Vector3i(cell.x, cell.y, random_seed + 7))
		for index: int in range(count - 1, 0, -1):
			var other: int = rng.randi_range(0, index)
			var held: Transform3D = transforms[index]
			transforms[index] = transforms[other]
			transforms[other] = held
			var held_choice: float = choices[index]
			choices[index] = choices[other]
			choices[other] = held_choice
		var origin: Vector3 = Vector3(cell.x * SECTOR_SIZE, 0.0, cell.y * SECTOR_SIZE)
		# Buffer armado de una: 12 floats de transform + 4 de custom data por ramillete.
		var buffer: PackedFloat32Array = PackedFloat32Array()
		buffer.resize(count * 16)
		var bounds: AABB = AABB()
		for index: int in range(count):
			var leaf_xf: Transform3D = transforms[index]
			leaf_xf.origin -= origin
			var basis: Basis = leaf_xf.basis
			var at: int = index * 16
			buffer[at] = basis.x.x
			buffer[at + 1] = basis.y.x
			buffer[at + 2] = basis.z.x
			buffer[at + 3] = leaf_xf.origin.x
			buffer[at + 4] = basis.x.y
			buffer[at + 5] = basis.y.y
			buffer[at + 6] = basis.z.y
			buffer[at + 7] = leaf_xf.origin.y
			buffer[at + 8] = basis.x.z
			buffer[at + 9] = basis.y.z
			buffer[at + 10] = basis.z.z
			buffer[at + 11] = leaf_xf.origin.z
			buffer[at + 12] = choices[index]
			bounds = AABB(leaf_xf.origin, Vector3.ZERO) if index == 0 else bounds.expand(leaf_xf.origin)
		var instances: MultiMesh = MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		# use_custom_data ANTES de instance_count: tocar el formato despues resetea el buffer.
		instances.use_custom_data = true
		instances.mesh = cluster_mesh
		instances.instance_count = count
		instances.buffer = buffer
		instances.custom_aabb = bounds.grow(reach)
		var sector: MultiMeshInstance3D = MultiMeshInstance3D.new()
		sector.name = "HojasPared_%d_%d" % [cell.x, cell.y]
		sector.top_level = true
		sector.multimesh = instances
		sector.material_override = mat
		sector.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sector.set_instance_shader_parameter(&"placed_lod_counts", Vector2(roundf(count * lod_density.y), roundf(count * lod_density.z)))
		if leaf_fade_end > 0.0:
			# Sin FADE_SELF (pasaria el sector a transparente): el shader ya las desvanecio.
			sector.visibility_range_end = leaf_fade_end + instances.custom_aabb.size.length() * 0.5
			sector.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		sector.set_meta(GENERATED, true)
		add_child(sector)
		sector.global_transform = Transform3D(Basis.IDENTITY, origin)
		# Mismo LOD por sector que los mechones (visible_instance_count segun la camara).
		_leaf_sectors.append(sector)

## Se barre por el arbol y la meta, no por referencias: al recargar el script @tool el estado se
## reinicia pero los sectores viejos siguen colgados (ver AreaShape3D._clear).
func _clear() -> void:
	_tuft_sectors.clear()
	_leaf_sectors.clear()
	for kid: Node in get_children():
		if kid.has_meta(GENERATED) and is_instance_valid(kid):
			kid.free()

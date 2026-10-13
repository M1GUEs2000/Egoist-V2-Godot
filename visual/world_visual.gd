@tool
class_name WorldVisual extends Node
## Look de fondo de cada mundo (ex WorldVisualController.cs): cielo, mar, luz ambiente, niebla y
## luz direccional viran de un mundo al otro al ritmo de la onda del world switch, en vez de
## cambiar de golpe. Toda la paleta sale de un unico Resource: data/world_visual_tuning.tres.
##
## Es la contraparte de fondo de [WorldScan]: aquel dibuja el frente y hace que la GEOMETRIA se
## barra por posicion (cada pixel compara su distancia al origen contra `burn_radius`); esto
## mueve lo que NO tiene posicion en el mundo — el cielo, que se dibuja al infinito; el mar, que
## es un plano unico y enorme; y la luz, que es global. A eso no se le puede pasar un frente por
## encima, asi que va por TIEMPO: la transicion dura exactamente lo que la onda tarda en llegar a
## su alcance maximo, y asi fondo y geometria terminan de darse vuelta juntos.
##
## Hace DOS cosas distintas, y la diferencia es la razon de que este todo centralizado aca:
##
##   1. EMPUJA LAS PALETAS ENTERAS a los uniforms de los shaders, una sola vez al abrir la escena
##      (`_push_palettes`). Cada shader recibe sus dos paletas (living_* y dead_*) y las mezcla
##      solo, en GPU, leyendo el global `world_blend` que publica este nodo. Ni el cielo, ni el
##      mar pasan por GDScript por frame. El cesped solo recibe por frame la posicion del jugador
##      para doblarse cerca de el. Ver visual/sky/world_sky.gdshader,
##      visual/water_toon.gdshader y visual/grass.gdshader: los tres declaran
##      `global uniform float world_blend`.
##   2. INTERPOLA POR FRAME lo que no es shader y no tiene como leer ese global: ambiente y niebla
##      (propiedades del Environment) y color/energia de la DirectionalLight3D (propiedades del
##      nodo). Eso vive en `_apply`.
##
## Son dos mecanismos a proposito distintos y no se pisan. Los que se barren por frente siguen
## usando `burn_radius` y compañia (ver visual/world_burn.gdshader), que es un tercero.
##
## A proposito NO toca el disco del sol de visual/sky/world_sky.gdshader (ese usa LIGHT0_DIRECTION,
## no world_blend): el pedido fue que la iluminacion se sienta nocturna, no que el sol del cielo
## cambie de color.
##
## Se pone una sola vez por escena, como WorldScan. Sin este nodo el global queda en su default y
## cielo y mar se dibujan siempre con los colores declarados dentro de su propio .gdshader.
##
## Corre tambien en el editor (@tool) para poder tunear la paleta viendo el resultado en el
## viewport: `editor_preview_blend` fuerza el punto del viraje sin correr el juego.

## 0 = mundo vivo, 1 = mundo muerto. Declarado en project.godot > shader_globals.
const BLEND_GLOBAL := &"world_blend"

## True si la escena de `node` tiene un WorldVisual, o sea si la paleta ya tiene dueño.
##
## La usan los paneles de tuning (StylizedControls, ControlsCombinadoV2) para CEDER los knobs que
## este nodo tambien escribe. No es un empate: un panel escribe cuando se mueve un slider, y este
## nodo reescribe desde su tuning en cada viraje. Sin el gate el panel parece andar en el editor y
## despues pierde contra el primer cambio de mundo — la peor forma de fallar, porque el knob se
## mueve y el color vuelve solo sin que nada lo explique.
##
## Se busca entre los hijos DIRECTOS de la raiz de la escena, que es donde WorldVisual espera vivir
## (al lado del WorldEnvironment y del Sol, los dos nodos que el resuelve como hermanos).
static func exists_in(node: Node) -> bool:
	return find_in(node) != null

## True si el WorldVisual de la escena ademas se hizo cargo del PANORAMA del cielo, o sea si su
## tuning declara un `living_sky_panorama`.
##
## Es una pregunta aparte de [method exists_in] porque el cielo se cede a medias a proposito: el
## nodo puede estar pintando luz, niebla y cesped y aun asi dejarle el cielo al panel. Si el gate
## fuera el nodo entero, una escena con WorldVisual y el panorama vacio se quedaria sin cielo
## (negro) en vez de caer al preset del panel, que es el comportamiento que ya tenia.
static func owns_sky_in(node: Node) -> bool:
	var world_visual: WorldVisual = find_in(node)
	return (world_visual != null
			and world_visual.tuning != null
			and world_visual.tuning.living_sky_panorama != null)

## El WorldVisual de la escena de `node`, o null. Se busca entre los hijos DIRECTOS de la raiz,
## que es donde espera vivir (al lado del WorldEnvironment y del Sol, los dos nodos que el
## resuelve como hermanos).
static func find_in(node: Node) -> WorldVisual:
	if node == null or not node.is_inside_tree():
		return null
	var root: Node = node.owner if node.owner != null else node.get_tree().edited_scene_root
	if root == null:
		root = node.get_tree().current_scene
	if root == null:
		return null
	for child: Node in root.get_children():
		if child is WorldVisual:
			return child as WorldVisual
	return null

## Paleta completa de los dos mundos. Fuente unica: si un color se ve mal, se cambia aca, no en
## los materiales.
@export var tuning: WorldVisualTuning = preload("res://data/world_visual_tuning.tres"):
	set(value):
		if tuning == value:
			return
		_disconnect_tuning()
		tuning = value
		_connect_tuning()
		_refresh()
## El WorldEnvironment de la escena. Si queda vacio se busca entre los hermanos de este nodo.
@export var world_environment: WorldEnvironment
## La luz direccional ("Sol") de la escena. Si queda vacio se busca entre los hermanos de este
## nodo. Opcional: sin ninguna DirectionalLight3D hermana, este viraje simplemente no hace nada.
@export var directional_light: DirectionalLight3D
## Material del mar. Compartido por todos los planos de agua, por eso alcanza con uno. Si la
## escena no tiene agua igual se le escribe la paleta y no pasa nada.
@export var water_material: ShaderMaterial = preload("res://visual/water_toon_material.tres"):
	set(value):
		water_material = value
		_refresh()
## Material del cielo. Si queda vacio se saca del Sky del WorldEnvironment, que es el caso normal.
## Solo hace falta llenarlo si una escena usa un cielo distinto del que tiene su Environment.
@export var sky_material: ShaderMaterial:
	set(value):
		sky_material = value
		_refresh()
## Material(es) del cesped que hay que pintar con la paleta de este WorldVisual. Puede haber mas
## de un GrassPatch en la escena compartiendo o no material; se listan todos aca porque a
## diferencia de cielo/mar (uno por escena) el cesped no tiene un unico dueño obvio del que
## "sacarlo" si queda vacio.
@export var grass_materials: Array[ShaderMaterial] = []:
	set(value):
		grass_materials = value
		_refresh()
## Material(es) del cesped NUEVO (visual/grass_new/). Van en una lista aparte de `grass_materials`
## porque son otro shader con otros uniforms: el viejo pinta con dos colores (primary/secondary) y
## el nuevo con cinco (albedo1/2/3 + dos de acento). Mismo contrato igual: la paleta se tunea aca
## via el tuning, NUNCA a mano en grass_new_material.tres — lo que se ponga a mano ahi lo pisa
## _push_palettes al abrir la escena.
@export var grass_new_materials: Array[ShaderMaterial] = []:
	set(value):
		grass_new_materials = value
		_refresh()

@export_group("Editor")
## Solo en el editor: fuerza el punto del viraje para ver la paleta muerta sin correr el juego.
## 0 = vivo, 1 = muerto. En juego este valor se ignora, manda WorldManager.
@export_range(0.0, 1.0, 0.01) var editor_preview_blend := 0.0:
	set(value):
		editor_preview_blend = value
		if Engine.is_editor_hint() and is_node_ready():
			_blend = value
			_apply(_blend)

## Las tres referencias que se usan de verdad: el export si esta lleno, si no lo que se encontro
## solo. Se guardan aparte para NO escribir sobre los exports: hacerlo marcaria la escena como
## modificada cada vez que se abre en el editor, y ensuciaria el .tscn con NodePaths que el nodo
## ya sabe deducir.
var _world_environment: WorldEnvironment
var _environment: Environment
var _directional_light: DirectionalLight3D
var _sky_material: ShaderMaterial
## Valor que se esta publicando ahora mismo (0 vivo, 1 muerto). Entre switches queda clavado en
## una punta; durante el viraje viaja de _blend_from a _blend_to.
var _blend := 0.0
var _blend_from := 0.0
var _blend_to := 0.0
var _elapsed := 0.0
var _duration := 0.0
var _player: Node3D

func _ready() -> void:
	if tuning == null:
		tuning = WorldVisualTuning.new()
	_resolve_refs()
	_connect_tuning()
	_push_palettes()
	set_process(not Engine.is_editor_hint())

	if Engine.is_editor_hint():
		# En el editor no hay autoloads de gameplay: WorldManager no existe. El blend lo elige la
		# mano, con editor_preview_blend.
		_blend = editor_preview_blend
		_apply(_blend)
		return

	# El estado inicial cae de una: al abrir la escena el mundo ya es uno de los dos, no hay
	# transicion que animar.
	_blend = _blend_for(WorldManager.current)
	_blend_from = _blend
	_blend_to = _blend
	_apply(_blend)
	WorldManager.world_changed.connect(_on_world_changed)
	WorldManager.scan_started.connect(_on_scan_started)

func _process(delta: float) -> void:
	_push_player_position()
	if _duration <= 0.0:
		return
	_elapsed += delta
	if _elapsed >= _duration:
		_blend = _blend_to
		_apply(_blend)
		_duration = 0.0
		return
	# La curva solo redistribuye el tiempo dentro del viraje; los extremos siguen siendo 0 y 1 a
	# los mismos segundos, asi que no puede desincronizar el fondo de la onda.
	var t := pow(_elapsed / _duration, tuning.blend_curve)
	_blend = lerpf(_blend_from, _blend_to, t)
	_apply(_blend)

## Arranca el viraje con la duracion del switch INSTANTANEO. Si este switch trae onda,
## _on_scan_started llega inmediatamente despues (WorldManager.switch_world emite world_changed y
## recien ahi scan_started) y pisa la duracion por la del frente. El orden importa: por eso el
## fallback se setea aca y el caso con onda lo corrige, y no al reves.
func _on_world_changed(world: World.Kind) -> void:
	_start_blend(_blend_for(world), tuning.instant_switch_duration)

## La onda manda: el fondo tarda lo mismo que el frente en llegar a su alcance maximo, que es el
## mismo numero con el que WorldScan deja de barrer y con el que WorldManager.scan_delay_for
## escalona la aparicion de las cosas. Los tres salen de max_radius / speed.
func _on_scan_started(world: World.Kind, _origin: Vector3, speed: float, max_radius: float) -> void:
	if speed <= 0.0:
		return
	_start_blend(_blend_for(world), max_radius / speed)

func _start_blend(target: float, duration: float) -> void:
	_blend_from = _blend
	_blend_to = target
	_elapsed = 0.0
	_duration = maxf(duration, 0.0)
	if _duration <= 0.0:
		_blend = target
		_apply(_blend)
		return

## Actualiza el unico uniform de cesped que depende de gameplay. WorldVisual ya es el duenio de
## los materiales de cesped de la escena, asi que evita dejar un GrassPatch invisible solo para
## alimentar esta posicion cuando Terrain3D pasa a ser quien instancia las briznas.
func _push_player_position() -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	for grass_material in grass_materials:
		if grass_material != null:
			grass_material.set_shader_parameter(&"player_position", _player.global_position)

func _blend_for(world: World.Kind) -> float:
	return 1.0 if world == World.Kind.DEAD else 0.0

## Carga las DOS paletas en los shaders. Se llama una sola vez (y de nuevo si se toca el tuning en
## el editor), nunca por frame: a partir de aca el mix lo hace la GPU sola contra `world_blend`.
func _push_palettes() -> void:
	if tuning == null:
		return
	if _sky_material != null:
		# Los panoramas del cielo de dos texturas (world/stylized_3/campo_sky.gdshader). Se empujan
		# SOLO si el tuning los declara: escribir null aca no es inocuo, deja el cielo en negro y le
		# pisa al panel `Controls` el preset que habia elegido. Vacio = el cielo sigue siendo suyo.
		if tuning.living_sky_panorama != null:
			_sky_material.set_shader_parameter(&"panorama_living", tuning.living_sky_panorama)
			# El muerto cae al vivo si esta vacio, por el mismo motivo: un cielo negro de golpe al
			# virar se lee como un bug, no como un mundo.
			var dead_panorama: Texture2D = tuning.dead_sky_panorama
			if dead_panorama == null:
				dead_panorama = tuning.living_sky_panorama
			_sky_material.set_shader_parameter(&"panorama_dead", dead_panorama)
		_sky_material.set_shader_parameter(&"living_sky_top", tuning.living_sky_top)
		_sky_material.set_shader_parameter(&"living_sky_horizon", tuning.living_sky_horizon)
		_sky_material.set_shader_parameter(&"living_ground_horizon", tuning.living_ground_horizon)
		_sky_material.set_shader_parameter(&"living_ground_bottom", tuning.living_ground_bottom)
		_sky_material.set_shader_parameter(&"cloud_color_living", tuning.living_cloud)
		_sky_material.set_shader_parameter(&"dead_sky_top", tuning.dead_sky_top)
		_sky_material.set_shader_parameter(&"dead_sky_horizon", tuning.dead_sky_horizon)
		_sky_material.set_shader_parameter(&"dead_ground_horizon", tuning.dead_ground_horizon)
		_sky_material.set_shader_parameter(&"dead_ground_bottom", tuning.dead_ground_bottom)
		_sky_material.set_shader_parameter(&"cloud_color_dead", tuning.dead_cloud)
		_sky_material.set_shader_parameter(&"star_color", tuning.star_color)
	if water_material != null:
		water_material.set_shader_parameter(&"deep_color", tuning.living_water_deep)
		water_material.set_shader_parameter(&"shallow_color", tuning.living_water_shallow)
		water_material.set_shader_parameter(&"crest_color", tuning.living_water_crest)
		water_material.set_shader_parameter(&"foam_color", tuning.living_water_foam)
		water_material.set_shader_parameter(&"deep_color_dead", tuning.dead_water_deep)
		water_material.set_shader_parameter(&"shallow_color_dead", tuning.dead_water_shallow)
		water_material.set_shader_parameter(&"crest_color_dead", tuning.dead_water_crest)
		water_material.set_shader_parameter(&"foam_color_dead", tuning.dead_water_foam)
	for grass_material in grass_materials:
		if grass_material == null:
			continue
		grass_material.set_shader_parameter(&"living_grass_primary", tuning.living_grass_primary)
		grass_material.set_shader_parameter(&"living_grass_secondary", tuning.living_grass_secondary)
		grass_material.set_shader_parameter(&"dead_grass_primary", tuning.dead_grass_primary)
		grass_material.set_shader_parameter(&"dead_grass_secondary", tuning.dead_grass_secondary)
	# El cesped nuevo: los nombres vivos son los del demo (albedo1/2/3, accent_albedo1/2) y los
	# muertos son los que le agrego Egoist. Igual que el resto, se empujan una sola vez y despues
	# la GPU mezcla sola -- pero contra el frente del world burn por posicion, no contra world_blend.
	for grass_new_material in grass_new_materials:
		if grass_new_material == null:
			continue
		_push_color(grass_new_material, &"albedo1", tuning.get(&"living_grass_new_albedo1"))
		_push_color(grass_new_material, &"albedo2", tuning.get(&"living_grass_new_albedo2"))
		_push_color(grass_new_material, &"albedo3", tuning.get(&"living_grass_new_albedo3"))
		_push_color(grass_new_material, &"accent_albedo1", tuning.get(&"living_grass_new_accent1"))
		_push_color(grass_new_material, &"accent_albedo2", tuning.get(&"living_grass_new_accent2"))
		_push_color(grass_new_material, &"dead_albedo1", tuning.get(&"dead_grass_new_albedo1"))
		_push_color(grass_new_material, &"dead_albedo2", tuning.get(&"dead_grass_new_albedo2"))
		_push_color(grass_new_material, &"dead_albedo3", tuning.get(&"dead_grass_new_albedo3"))
		_push_color(grass_new_material, &"dead_accent_albedo1", tuning.get(&"dead_grass_new_accent1"))
		_push_color(grass_new_material, &"dead_accent_albedo2", tuning.get(&"dead_grass_new_accent2"))
		# El oscuro y la punta PROPIOS de cada zona. Solo los declara `zonas.gdshaderinc` (el cesped
		# y el piso del campo); en los materiales de grass_new estos uniforms no existen y
		# `set_shader_parameter` sobre un uniform inexistente no hace nada, asi que la misma pasada
		# sirve para los dos shaders sin ramificar.
		_push_color(grass_new_material, &"albedo1_dark", tuning.get(&"living_grass_new_dark1"))
		_push_color(grass_new_material, &"albedo2_dark", tuning.get(&"living_grass_new_dark2"))
		_push_color(grass_new_material, &"albedo3_dark", tuning.get(&"living_grass_new_dark3"))
		_push_color(grass_new_material, &"albedo1_tip", tuning.get(&"living_grass_new_tip1"))
		_push_color(grass_new_material, &"albedo2_tip", tuning.get(&"living_grass_new_tip2"))
		_push_color(grass_new_material, &"albedo3_tip", tuning.get(&"living_grass_new_tip3"))
		_push_color(grass_new_material, &"dead_albedo1_dark", tuning.get(&"dead_grass_new_dark1"))
		_push_color(grass_new_material, &"dead_albedo2_dark", tuning.get(&"dead_grass_new_dark2"))
		_push_color(grass_new_material, &"dead_albedo3_dark", tuning.get(&"dead_grass_new_dark3"))
		_push_color(grass_new_material, &"dead_albedo1_tip", tuning.get(&"dead_grass_new_tip1"))
		_push_color(grass_new_material, &"dead_albedo2_tip", tuning.get(&"dead_grass_new_tip2"))
		_push_color(grass_new_material, &"dead_albedo3_tip", tuning.get(&"dead_grass_new_tip3"))

## Empuja un color a un uniform SOLO si existe de verdad. Un null aca no es inocuo:
## set_shader_parameter(uniform, null) resetea el uniform al default declarado en el .gdshader, sin
## error ni warning. Un world_visual_tuning.tres guardado ANTES de que el Resource ganara estas
## propiedades las devuelve como null, y el cesped entero se pinta con los defaults del demo
## (blanco puro) de un frame al otro. Preferimos dejar el material como estaba antes que borrarlo.
func _push_color(material: ShaderMaterial, uniform: StringName, value: Variant) -> void:
	if value is Color:
		material.set_shader_parameter(uniform, value)

## Escribe el global (lo leen cielo y mar) y pinta lo que no es shader. Es el unico lugar que toca
## el Environment y la luz: todo lo demas de este script solo mueve el numero.
func _apply(blend: float) -> void:
	RenderingServer.global_shader_parameter_set(BLEND_GLOBAL, blend)
	# Al cielo tambien por su MATERIAL: es lo que le avisa a Godot que recalcule el reflejo del cielo,
	# de donde la niebla saca su color (ver campo_sky.gdshader). En un cielo sin este uniform no hace
	# nada.
	if _sky_material != null:
		_sky_material.set_shader_parameter(&"sky_world_blend", blend)
	if tuning == null:
		return
	if _environment != null:
		_environment.ambient_light_color = tuning.living_ambient.lerp(tuning.dead_ambient, blend)
		# La niebla va SIEMPRE, este prendida o no: si esta apagada escribirle el color no cambia
		# nada, y si esta prendida es lo que mas se ve. Con la camara isometrica el fondo de
		# pantalla es niebla, no cielo — `fog_sky_affect` la mete tambien por encima del domo del
		# cielo, asi que sin esta linea el viraje se lee apenas.
		_environment.fog_light_color = tuning.living_fog.lerp(tuning.dead_fog, blend)
	if _directional_light != null:
		_directional_light.light_color = tuning.living_sun_color.lerp(tuning.dead_sun_color, blend)
		_directional_light.light_energy = lerpf(
				tuning.living_sun_energy, tuning.dead_sun_energy, blend)

## Resuelve Environment, luz y material de cielo. Los tres son opcionales: una escena puede no
## tener alguno y el resto sigue funcionando.
func _resolve_refs() -> void:
	_world_environment = world_environment
	if _world_environment == null:
		_world_environment = _find_sibling(WorldEnvironment) as WorldEnvironment
	_directional_light = directional_light
	if _directional_light == null:
		_directional_light = _find_sibling(DirectionalLight3D) as DirectionalLight3D
	_environment = _world_environment.environment if _world_environment != null else null
	_sky_material = sky_material
	if _sky_material == null and _environment != null and _environment.sky != null:
		_sky_material = _environment.sky.sky_material as ShaderMaterial

## Re-empuja todo cuando se toca la paleta desde el inspector. Fuera del editor no se usa: en
## juego las paletas se cargan una sola vez en _ready.
func _refresh() -> void:
	if not is_node_ready():
		return
	_resolve_refs()
	_push_palettes()
	_apply(_blend)

## El Resource emite `changed` al editar cualquiera de sus exports, asi que tocar un color en el
## inspector repinta el viewport sin recargar la escena.
func _connect_tuning() -> void:
	if tuning != null and not tuning.changed.is_connected(_refresh):
		tuning.changed.connect(_refresh)

func _disconnect_tuning() -> void:
	if tuning != null and tuning.changed.is_connected(_refresh):
		tuning.changed.disconnect(_refresh)

func _find_sibling(type: Variant) -> Node:
	var parent := get_parent()
	if parent == null:
		return null
	for sibling in parent.get_children():
		if is_instance_of(sibling, type):
			return sibling
	return null

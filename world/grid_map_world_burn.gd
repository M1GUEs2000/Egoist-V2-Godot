class_name GridMapWorldBurn extends Node
## Hace que un GridMap se revele (o se consuma) POR PIXEL al paso del frente del world switch.
## Nodo hijo del GridMap.
##
## Por qué existe en vez de usar WorldMembership: ese módulo trabaja sobre los hijos del dueño
## (busca MeshInstance3D para la cáscara y CollisionShape3D para apagar la colisión), y un GridMap
## no tiene ninguno de los dos — su malla y su colisión son internas. Encima voltea el objeto
## ENTERO de una, así que un piso de 120 m aparecería de golpe en vez de barrerse.
##
## La afiliación NO es del GridMap: es de cada TILE. El item id que guarda cada celda ya es, de
## hecho, metadata por celda — así que un mismo GridMap puede tener zonas vivas, muertas y neutras
## según con qué tile las pintaste. Se declara con un sufijo en el nombre del item del MeshLibrary:
##
##   piso_living  -> solo sólido/visible en el mundo vivo
##   piso_dead    -> solo en el mundo muerto
##   piso         -> sin sufijo: existe en ambos, nunca se quema
##
## El sufijo manda; el color plano prototipo (naranja / morado / gris) es para que se
## distingan de un vistazo en la paleta del editor, y lo pone este script solo.
##
## La COLISIÓN acompaña al mismo frente, celda por celda. Un GridMap no puede apagar colisión por
## zona (collision_layer es todo-o-nada), así que la única vía es sacar y reponer las celdas con
## set_cell_item() a medida que el fuego las cruza. El mapa original se guarda al arrancar y hace
## de fuente de verdad, porque borrar una celda pierde qué tile era.
##
## Los tiempos salen de WorldManager.scan_delay_for(), el mismo que usa el shader, así que la
## colisión y el fuego van juntos. Con dos matices que se notan si los buscás: la celda mide 2 m,
## así que la frontera de colisión es escalonada mientras la visual es por pixel; y el ruido de
## erosión mueve el filo del fuego unos metros, pero la colisión sigue la esfera perfecta.
##
## Cuándo exactamente cae una celda dentro del cruce del fuego lo elige `collision_timing`; lo que
## no se negocia es el otro lado, que siempre espera a que el fuego la cubra para que nunca haya
## piso sólido invisible.

const BURN_SHADER: Shader = preload("res://visual/world_burn.gdshader")
const GHOST_SHADER: Shader = preload("res://visual/other_world_grid_ghost.gdshader")
const SMOKE_TUNING: Resource = preload("res://data/other_world_smoke_tuning.tres")
## El GridMap emite EL MISMO humo que los cuerpos fuera de mundo, no uno propio: un piso del otro
## mundo y un enemigo del otro mundo tienen que leerse igual, y así se tunean juntos desde el .tres.
const SMOKE_SHADER: Shader = preload("res://visual/other_world_smoke.gdshader")
const SMOKE_FLIPBOOK: Texture2D = preload("res://assets/assets_por_aprobar/VFX/brackeys_vfx_bundle/brackeys_vfx_bundle/flipbooks/wispy_smoke_01_8x8.tga")

## Valor de `affiliation` del shader que significa "existe en los dos mundos".
const BOTH := 2
## Resolución del agendado, en slots por segundo. 60 = un slot por frame a 60 fps, que es la
## granularidad más fina que el barrido puede llegar a mostrar.
const SLOTS_PER_SECOND := 60.0

# El material se arma en runtime, así que sus uniforms no se ven en el inspector. Se re-exponen
# acá para que el feel del quemado se pueda tunear jugando.
@export_group("Quemado")
## Ancho del filo encendido, en metros. Es lo que lee como "el fuego está pasando por acá ahora":
## subir lo hace más lento y difuso, bajar lo vuelve un corte filoso.
@export_range(0.05, 6.0, 0.05) var burn_edge := 1.4
## Cuánto muerde el ruido al frente, en metros. En 0 el borde es un círculo perfecto y se lee
## artificial; subir lo rompe en lengüetas de fuego.
@export_range(0.0, 8.0, 0.1) var burn_erosion := 2.6
## Tamaño de esas lengüetas: más bajo = manchas grandes, más alto = borde picado y nervioso.
@export_range(0.01, 1.0, 0.01) var burn_erosion_scale := 0.14
## Brillo del filo. Alto a propósito: el WorldEnvironment tiene glow y esto tiene que florecer.
@export_range(0.0, 12.0, 0.1) var burn_heat := 5.0

@export_group("Luz pixel art")
## Tonos de la luz direccional. Los tiles comparten el modelo de luz de las piezas de Structures
## (pixel_toon_light.gdshaderinc), así que estos valores arrancan iguales a los que pone
## World.prototype_material_v3(): si se tunean acá, hay que tunearlos allá para que matcheen.
@export_range(2, 8, 1) var toon_steps := 4
## Escalones que el dithering Bayer entrelaza en las luces PUNTUALES (los OmniLight/SpotLight de
## los bloques traversal). La direccional no ditherea: se queda en bandas limpias.
@export_range(2, 16, 1) var light_dither_steps := 8
## Tamaño de la celda de dither en píxeles del SubViewport de pixel art. Subirlo engorda la trama.
@export_range(1.0, 4.0, 1.0) var light_dither_pixel_size := 1.0
## ESTILO de la trama, compartido por la direccional y las puntuales. Bayer 4x4 es la trama
## ordenada fina del pixel art clásico; Bayer 2x2 es la misma idea con el cuádruple de grano y se
## lee como damero; Ruido rompe la regularidad y da grano sucio, sin patrón reconocible.
@export_enum("Bayer 4x4", "Bayer 2x2", "Ruido") var light_dither_pattern := 0
## POTENCIA del dither en la luz del SOL, medida en anchos de banda toon. 0 = frontera limpia entre
## bandas (cómo se veía antes de que existiera este knob); 1 = la trama ocupa la banda entera y el
## degradado se disuelve del todo en píxeles. La franja tramada crece centrada en el umbral, así
## que subirlo no mueve dónde cae el escalón, solo cuánto lo desdibuja.
##
## OJO con las sombras PROYECTADAS: el dither rompe un degradado, no lo inventa. Si el borde de la
## sombra del sol llega duro no hay nada que tramar — para que agarre trama hay que darle blur al
## DirectionalLight3D de la escena (shadow_blur / light_angular_distance), que es tuning de escena
## y no vive acá.
@export_range(0.0, 1.0, 0.05) var toon_dither_width := 0.5

@export_group("Halftone")
## POTENCIA del halftone (port del bloque Pattern del Ultimate Toon). 0 = apagado, y así arranca.
## Es una filosofía distinta del dither de arriba y conviven: `toon_dither_width` rompe SOLO la
## frontera entre bandas, mientras que esto trama la superficie entera según cuánta luz recibe,
## haya o no gradiente. Subirlo lleva el look hacia cómic/grabado.
@export_range(0.0, 1.0, 0.05) var pattern_blend := 0.0
## Repeticiones de la trama a lo ancho. Corregido por aspect ratio para que el punto salga cuadrado.
@export_range(1.0, 256.0, 1.0) var pattern_tiling := 32.0
## Corre el punto medio de la trama: subirlo aclara y deja menos superficie tramada.
@export_range(0.0, 1.0, 0.05) var pattern_amount := 0.5
## Dureza del punto. Bajo = punto duro de 1 bit (más pixel art); alto = punto con degradado.
@export_range(0.0, 1.0, 0.05) var pattern_smoothness := 0.5
## Espacio donde vive la trama. En un GridMap usar **Screen**: sus tiles se combinan por octante,
## así que "Local Screen" ancla al centro del octante y la trama salta de a bloques.
@export_enum("UV", "Screen", "Local Screen") var pattern_uv_mode := 1
## Rim interno por luz puntual, relativo a la luz que ya recibe el fragmento. MUY por debajo del
## default del shader (5.0 = 600%, ilegible): con el piso entero encendido eso se quema solo.
@export_range(0.0, 6.0, 0.1) var rim_light_boost := 0.3
## Finura de ese rim. Más alto = filo más delgado sobre la silueta.
@export_range(1.0, 8.0, 0.1) var rim_light_power := 2.0
## Cuanto oscurece la direccional donde pasa una nube (ver visual/sky/world_sky.gdshader). 0 =
## apagado (default del shader). Sincronizado a ojo con las nubes del cielo, no literalmente: son
## dos proyecciones distintas (domo vs. plano XZ) que comparten viento y escala de mancha.
@export_range(0.0, 1.0, 0.05) var cloud_shadow_strength := 0.3

@export_group("Color prototipo (V3)")
## Pinta cada tile de color plano segun su afiliación (naranja vivo / morado muerto / gris
## ambos), la misma convención que usan las piezas sueltas. Apagalo si los tiles ya traen su arte.
@export var paint_prototype_texture := true

@export_group("Presencia del otro mundo")
## Conserva una copia puramente visual de las celdas inactivas como constructo fantasmal.
@export var ghost_enabled := true
## Opacidad del volumen interior: suficiente para reconocer la forma sin leerla como sólida.
@export_range(0.0, 1.0, 0.01) var ghost_fill_alpha := 0.0
## Brillo HDR del volumen interior.
@export_range(0.0, 8.0, 0.05) var ghost_fill_energy := 0.0
## Opacidad del contorno fresnel.
@export_range(0.0, 1.0, 0.01) var ghost_rim_alpha := 0.9
## Brillo HDR del contorno; es el highlight principal del constructo.
@export_range(0.0, 12.0, 0.1) var ghost_rim_energy := 3.2
## Finura del contorno. Alto = borde más delgado.
@export_range(0.5, 8.0, 0.1) var ghost_rim_power := 2.6
## Cuánto rompe el humo procedural el relleno transparente.
@export_range(0.0, 1.0, 0.01) var ghost_smoke_amount := 0.6
## Tamaño de las manchas de humo en espacio de mundo.
@export_range(0.02, 2.0, 0.01) var ghost_smoke_scale := 0.24
## Velocidad ascendente del humo sobre la figura.
@export_range(0.0, 2.0, 0.01) var ghost_smoke_speed := 0.22
## Emite el MISMO humo que los cuerpos fuera de mundo (other_world_smoke.gdshader) desde la
## superficie de las celdas inactivas. Sin esto el GridMap del otro mundo queda solo con el
## contorno fantasma, y en un nivel hecho de GridMaps no se ve humo en ninguna parte.
@export var ghost_smoke_enabled := true
## Particulas simultaneas por afiliacion y GridMap. Es el knob de densidad de la columna.
@export_range(8, 400, 1) var ghost_smoke_particle_amount := 90
## Una emision cada N celdas. Subirlo ralea el humo en pisos grandes sin tocar el resto del tuning.
@export_range(1, 8, 1) var ghost_smoke_cell_step := 2
## Tamano del puff EN CELDAS: 1.0 = una bocanada del ancho del tile. Es relativo a `cell_size`, no
## un valor en metros, asi que un GridMap de celda grande echa humo grande sin retocar nada.
@export_range(0.2, 6.0, 0.1) var ghost_smoke_puff_scale := 1.0

@export_group("Colisión")
## Saca y repone las celdas al paso del frente para que la colisión siga al fuego. Apagalo si
## preferís que el GridMap sea sólido siempre (queda solo el efecto visual).
@export var sweep_collision := true
## EN QUÉ MOMENTO del cruce del fuego la celda deja de ser sólida. La ventana va desde que el filo
## toca la celda hasta que terminó de pasarla:
##
##   -1  apenas la toca      — el piso se va antes de verse quemado; perdona poco.
##    0  en la mitad         — la celda cae cuando el fuego está encima. Default.
##   +1  cuando ya pasó      — te deja un instante de piso sobre algo ya quemado; perdona más.
##
## Solo afecta a las celdas que SE VAN. Las que llegan se reponen siempre al cruzar el centro del
## filo, o habría piso sólido invisible.
@export_range(-1.0, 1.0, 0.05) var collision_timing := 0.0
## Tope de celdas que se sacan o reponen por frame. Existe por el clamp de `max_radius`: todo lo
## que queda fuera del radio de la onda recibe el MISMO eta (ver WorldManager.scan_delay_for), así
## que cae junto en un solo frame — en lvl1-003 son 7865 de 13325 celdas. Y cada set_cell_item no
## borra una celda: ensucia el octante, y Godot lo reconstruye ENTERO al final del frame, shapes de
## física incluidos. Repartirlo no se ve: esas celdas están fuera del frente y el shader ya las dio
## por quemadas. El barrido visible no pasa de ~122 celdas/frame, así que un tope por encima de eso
## no lo toca nunca. 0 = sin tope (el comportamiento viejo).
@export_range(0, 2000, 10) var max_cells_per_frame := 200

var _grid: GridMap
## Los dos emisores de humo, indexados por la afiliación de las celdas de las que nacen. Cada uno
## se enciende sólo cuando ESAS celdas quedaron en el mundo opuesto.
var _smoke_emitters: Dictionary = {}
## Mapa original de las celdas que cambian de mundo. Es la fuente de verdad: al borrar una celda
## se pierde qué tile tenía, así que sin esto no se podría reponer.
var _switchable: Array[Dictionary] = []
## Celdas del switch en curso, agrupadas por SLOT: el slot N se aplica N/SLOTS_PER_SECOND segundos
## después del golpe. Agrupar es O(n); ordenar una cola de 13k celdas con un comparador GDScript no,
## y era lo que congelaba el frame del golpe (medido: 60 ms de 99 en lvl1-003).
var _buckets: Dictionary = {}
var _slot := 0
var _slot_index := 0
var _last_slot := 0
var _switch_at := 0.0
var _sweep_world := World.Kind.LIVING

func _ready() -> void:
	var grid := get_parent() as GridMap
	if grid == null:
		push_error("GridMapWorldBurn tiene que ser hijo de un GridMap.")
		return
	var library := grid.mesh_library
	if library == null:
		return
	_grid = grid
	_snapshot_switchable_cells()
	if ghost_enabled:
		_build_ghost_grid(library)
	# La MeshLibrary se comparte entre GridMaps, y eso ahora es correcto: las reglas salen del
	# nombre de cada item, así que dos GridMaps que usen el mismo catálogo quieren exactamente el
	# mismo resultado. Por eso se convierte en el lugar, sin copiarla — y el guard de abajo hace
	# que el segundo GridMap no vuelva a hacer el trabajo.
	for id in library.get_item_list():
		var mesh := library.get_item_mesh(id) as ArrayMesh
		if mesh == null:
			continue
		var item_name := library.get_item_name(id)
		var affiliation := _affiliation_for(item_name)
		for surface in mesh.get_surface_count():
			var current := mesh.surface_get_material(surface)
			if current is ShaderMaterial and (current as ShaderMaterial).shader == BURN_SHADER:
				continue  # ya lo convirtió otro GridMap que comparte esta MeshLibrary
			mesh.surface_set_material(surface, _burn_material(current, affiliation, _keeps_own_color(item_name)))
	set_process(false)
	# Se conecta SIEMPRE: el humo del otro mundo tiene que seguir al switch aunque la colisión no
	# se barra (sweep_collision apagado deja el GridMap sólido, pero el eco visual sigue vivo).
	WorldManager.world_changed.connect(_on_world_changed)
	_update_smoke(WorldManager.current)
	if not sweep_collision:
		return
	_settle(WorldManager.current)  # estado inicial: sin onda, cada celda ya en su lugar

## Construye una segunda GridMap sin shapes ni navegación. La GridMap principal sigue siendo la
## autoridad de colisión; esta conserva todas las celdas cambiables para que el shader pueda
## mostrar las del mundo opuesto incluso cuando gameplay ya las retiró de la principal.
func _build_ghost_grid(source_library: MeshLibrary) -> void:
	var ghost_library := MeshLibrary.new()
	for id in source_library.get_item_list():
		var affiliation := _affiliation_for(source_library.get_item_name(id))
		if affiliation == BOTH:
			continue
		var source_mesh := source_library.get_item_mesh(id) as ArrayMesh
		if source_mesh == null:
			continue
		var ghost_mesh := source_mesh.duplicate(true) as ArrayMesh
		var material := _ghost_material(affiliation)
		for surface in ghost_mesh.get_surface_count():
			ghost_mesh.surface_set_material(surface, material)
		ghost_library.create_item(id)
		ghost_library.set_item_name(id, source_library.get_item_name(id))
		ghost_library.set_item_mesh(id, ghost_mesh)
		ghost_library.set_item_mesh_transform(id, source_library.get_item_mesh_transform(id))

	var ghost := GridMap.new()
	ghost.name = "OtherWorldGhost"
	ghost.cell_size = _grid.cell_size
	ghost.cell_octant_size = _grid.cell_octant_size
	ghost.cell_center_x = _grid.cell_center_x
	ghost.cell_center_y = _grid.cell_center_y
	ghost.cell_center_z = _grid.cell_center_z
	ghost.cell_scale = _grid.cell_scale
	ghost.collision_layer = 0
	ghost.collision_mask = 0
	ghost.mesh_library = ghost_library
	for entry in _switchable:
		ghost.set_cell_item(entry.cell, entry.item, entry.orientation)
	if ghost_smoke_enabled:
		_add_grid_smoke(ghost, int(World.Kind.LIVING))
		_add_grid_smoke(ghost, int(World.Kind.DEAD))
	# Este nodo corre mientras GridMap todavía arma sus hijos; insertar otro hijo en ese momento
	# está bloqueado por SceneTree. El contenido se puede preparar fuera del árbol y adjuntar al
	# terminar el frame sin cambiar su transform ni el estado inicial del shader.
	_grid.add_child.call_deferred(ghost)

## Guarda las celdas que cambian de mundo. Las de afiliación "ambos" no entran: nunca se tocan, y
## dejarlas afuera del barrido ahorra recorrerlas en cada switch.
func _snapshot_switchable_cells() -> void:
	var library := _grid.mesh_library
	for cell in _grid.get_used_cells():
		var item := _grid.get_cell_item(cell)
		var affiliation := _affiliation_for(library.get_item_name(item))
		if affiliation == BOTH:
			continue
		_switchable.append({
			"cell": cell,
			"item": item,
			"orientation": _grid.get_cell_item_orientation(cell),
			"affiliation": affiliation,
			# La posición global de una celda no cambia nunca (un GridMap de nivel no se mueve), y
			# recalcularla costaba un to_global(map_to_local()) por celda EN CADA SWITCH: 13325 en
			# lvl1-003. Se paga una sola vez, acá.
			"pos": _grid.to_global(_grid.map_to_local(cell)),
		})

## Agenda cada celda para el instante en que el frente la cruza. Los dos lados NO son simétricos,
## a propósito:
##
##  - Las que SALEN caen en el momento que elija `collision_timing` dentro de la ventana del cruce.
##  - Las que ENTRAN se reponen siempre al cruzar el centro del filo, que es cuando el shader las
##    empieza a mostrar. Adelantarlas daría piso sólido invisible, que se siente peor que cualquier
##    ajuste del otro lado.
func _on_world_changed(world: World.Kind) -> void:
	_update_smoke(world)
	if not sweep_collision:
		return
	var speed := WorldManager.tuning.speed
	# Media ventana del cruce: lo que tarda el fuego en pasar de tocar la celda a haberla dejado
	# atrás. Es medio filo (el fuego toca con su borde de ataque) más media diagonal de celda
	# (el frente llega primero a una esquina, y scan_delay_for responde por el centro).
	var half_window := 0.0
	if speed > 0.0:
		half_window = (burn_edge * 0.5 + _grid.cell_size.length() * 0.5) / speed
	_buckets.clear()
	_slot = 0
	_slot_index = 0
	_last_slot = 0
	_switch_at = World.now()
	_sweep_world = world
	for entry in _switchable:
		var eta := WorldManager.scan_delay_for(entry.pos)
		if entry.affiliation != int(world):
			eta = maxf(eta + collision_timing * half_window, 0.0)
		var slot := int(eta * SLOTS_PER_SECOND)
		_last_slot = maxi(_last_slot, slot)
		if _buckets.has(slot):
			_buckets[slot].append(entry)
		else:
			_buckets[slot] = [entry]
	set_process(true)

func _process(_delta: float) -> void:
	var now := World.now()
	var budget := max_cells_per_frame if max_cells_per_frame > 0 else 0x7FFFFFFF
	while _slot <= _last_slot:
		if now < _switch_at + float(_slot) / SLOTS_PER_SECOND:
			return  # al slot todavía no le toca; los que siguen tampoco
		var bucket: Array = _buckets.get(_slot, [])
		while _slot_index < bucket.size():
			var entry: Dictionary = bucket[_slot_index]
			_apply(entry, entry.affiliation == int(_sweep_world))
			_slot_index += 1
			budget -= 1
			if budget <= 0:
				return  # el resto sigue el frame que viene, desde este mismo slot
		_slot += 1
		_slot_index = 0
	set_process(false)

## Aplica todo de una, sin onda. Es lo que hace falta al cargar la escena.
func _settle(world: World.Kind) -> void:
	for entry in _switchable:
		_apply(entry, entry.affiliation == int(world))

func _apply(entry: Dictionary, present: bool) -> void:
	var item: int = entry.item if present else GridMap.INVALID_CELL_ITEM
	_grid.set_cell_item(entry.cell, item, entry.orientation)

## El sufijo del nombre del item decide el mundo. Sin sufijo reconocido queda en "ambos", que es
## el default seguro: un tile mal nombrado se ve siempre en vez de desaparecer sin explicación.
func _affiliation_for(item_name: String) -> int:
	var lowered := item_name.to_lower()
	if lowered.ends_with("_living"):
		return int(World.Kind.LIVING)
	if lowered.ends_with("_dead"):
		return int(World.Kind.DEAD)
	return BOTH

## Los SprintBoost se afilian al mundo con el sufijo, pero su verde es una señal de gameplay:
## no debe reemplazarse por el naranja/morado de la paleta prototipo. to_snake_case() normaliza
## "SprintBoost_living" y "sprint_boost_4_living" por igual.
func _keeps_own_color(item_name: String) -> bool:
	return item_name.to_snake_case().begins_with("sprint_boost")

func _prototype_color_v3(affiliation: int) -> Color:
	if affiliation == int(World.Kind.LIVING):
		return World.world_color(World.Kind.LIVING)
	if affiliation == int(World.Kind.DEAD):
		return World.world_color(World.Kind.DEAD)
	return World.colors_tuning.prototype_both

## Conserva el albedo que ya tenía el tile copiando los uniforms por nombre; la ILUMINACIÓN, en
## cambio, ya no se hereda: world_burn.gdshader usa el mismo modelo de luz que las piezas de
## Structures (pixel_toon_light.gdshaderinc), así que los knobs de luz se escriben siempre desde
## acá. Si se dejaran sin setear tomarían los defaults del shader, y rim_light_boost vale 5.0 ahí.
func _burn_material(source: Material, affiliation: int, keeps_own_color: bool = false) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = BURN_SHADER
	if source is ShaderMaterial:
		var previous := source as ShaderMaterial
		if previous.shader != null:
			for parameter in previous.shader.get_shader_uniform_list():
				var value: Variant = previous.get_shader_parameter(parameter.name)
				if value != null:
					material.set_shader_parameter(parameter.name, value)
	elif source is StandardMaterial3D:
		var standard := source as StandardMaterial3D
		material.set_shader_parameter(&"albedo_color", standard.albedo_color)
		material.set_shader_parameter(&"albedo_texture", standard.albedo_texture)
		if standard.emission_enabled:
			material.set_shader_parameter(&"extra_emission", standard.emission)
			material.set_shader_parameter(&"extra_emission_energy", standard.emission_energy_multiplier)
	material.set_shader_parameter(&"affiliation", affiliation)
	material.set_shader_parameter(&"burn_edge", burn_edge)
	material.set_shader_parameter(&"burn_erosion", burn_erosion)
	material.set_shader_parameter(&"burn_erosion_scale", burn_erosion_scale)
	material.set_shader_parameter(&"burn_heat", burn_heat)
	material.set_shader_parameter(&"toon_steps", toon_steps)
	material.set_shader_parameter(&"light_dither_steps", light_dither_steps)
	material.set_shader_parameter(&"light_dither_pixel_size", light_dither_pixel_size)
	material.set_shader_parameter(&"light_dither_pattern", light_dither_pattern)
	material.set_shader_parameter(&"toon_dither_width", toon_dither_width)
	material.set_shader_parameter(&"pattern_blend", pattern_blend)
	material.set_shader_parameter(&"pattern_tiling", pattern_tiling)
	material.set_shader_parameter(&"pattern_amount", pattern_amount)
	material.set_shader_parameter(&"pattern_smoothness", pattern_smoothness)
	material.set_shader_parameter(&"pattern_uv_mode", pattern_uv_mode)
	material.set_shader_parameter(&"rim_light_boost", rim_light_boost)
	material.set_shader_parameter(&"rim_light_power", rim_light_power)
	material.set_shader_parameter(&"cloud_shadow_strength", cloud_shadow_strength)
	if paint_prototype_texture and not keeps_own_color:
		material.set_shader_parameter(&"use_flat_color", true)
		material.set_shader_parameter(&"albedo_color", _prototype_color_v3(affiliation))
	return material

func _ghost_material(affiliation: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GHOST_SHADER
	var world := World.Kind.LIVING if affiliation == int(World.Kind.LIVING) else World.Kind.DEAD
	material.set_shader_parameter(&"affiliation", affiliation)
	material.set_shader_parameter(&"ghost_color", World.world_emission(world))
	material.set_shader_parameter(&"fill_alpha", ghost_fill_alpha)
	material.set_shader_parameter(&"fill_energy", ghost_fill_energy)
	material.set_shader_parameter(&"rim_alpha", ghost_rim_alpha)
	material.set_shader_parameter(&"rim_energy", ghost_rim_energy)
	material.set_shader_parameter(&"rim_power", ghost_rim_power)
	material.set_shader_parameter(&"smoke_amount", ghost_smoke_amount)
	material.set_shader_parameter(&"smoke_scale", ghost_smoke_scale)
	material.set_shader_parameter(&"smoke_speed", ghost_smoke_speed)
	material.set_shader_parameter(&"pulse_curve_width", float(SMOKE_TUNING.get(&"pulse_curve_width")))
	material.set_shader_parameter(&"pulse_curve_height", float(SMOKE_TUNING.get(&"pulse_curve_height")))
	material.set_shader_parameter(&"pulse_curve_midpoint", float(SMOKE_TUNING.get(&"pulse_curve_midpoint")))
	material.set_shader_parameter(&"burn_erosion", burn_erosion)
	material.set_shader_parameter(&"burn_erosion_scale", burn_erosion_scale)
	return material

## Enciende el humo de cada afiliación según el mundo al que se acaba de entrar: sólo humean las
## celdas que quedaron del OTRO lado. Es la misma regla que WorldMembership aplica a un cuerpo.
func _update_smoke(world: World.Kind) -> void:
	for affiliation in _smoke_emitters:
		var particles := _smoke_emitters[affiliation] as GPUParticles3D
		if not is_instance_valid(particles):
			continue
		var other_world: bool = int(affiliation) != int(world)
		particles.visible = other_world
		particles.emitting = other_world

## Emite el humo desde la superficie de las celdas de una afiliación. En el GridMap vertical conserva
## sólo la celda más baja de cada columna: si no, la pared entera echa humo por cada bloque y en vez
## de leerse como presencia se lee como una cortina.
func _add_grid_smoke(ghost: GridMap, affiliation: int) -> void:
	var entries: Array[Dictionary] = []
	if _grid.name.to_lower().ends_with(" v"):
		var lowest_by_column: Dictionary = {}
		for entry in _switchable:
			if int(entry.affiliation) != affiliation:
				continue
			var cell: Vector3i = entry.cell
			var key := Vector2i(cell.x, cell.z)
			if not lowest_by_column.has(key) or cell.y < int(lowest_by_column[key].cell.y):
				lowest_by_column[key] = entry
		entries.assign(lowest_by_column.values())
	else:
		for entry in _switchable:
			if int(entry.affiliation) == affiliation:
				entries.append(entry)

	var points: Array[Vector3] = []
	for index in entries.size():
		if index % ghost_smoke_cell_step != 0:
			continue
		# map_to_local respeta los flags cell_center_* del GridMap: con el centrado APAGADO devuelve
		# la esquina de la celda, y el humo nace corrido a un vértice en vez de sobre el bloque.
		var center := _grid.map_to_local(entries[index].cell)
		if not _grid.cell_center_x:
			center.x += _grid.cell_size.x * 0.5
		if not _grid.cell_center_y:
			center.y += _grid.cell_size.y * 0.5
		if not _grid.cell_center_z:
			center.z += _grid.cell_size.z * 0.5
		center.y += _grid.cell_size.y * 0.48  # la cara de arriba de la celda, no su centro
		points.append(center)
	if points.is_empty():
		return

	var point_image := Image.create(points.size(), 1, false, Image.FORMAT_RGBF)
	var bounds := AABB(points[0], Vector3.ZERO)
	for index in points.size():
		point_image.set_pixel(index, 0, Color(points[index].x, points[index].y, points[index].z, 1.0))
		bounds = bounds.expand(points[index])

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	process.emission_point_texture = ImageTexture.create_from_image(point_image)
	process.emission_point_count = points.size()
	process.direction = Vector3.UP
	# Todo el movimiento sale del MISMO .tres que el humo de los cuerpos: si se tunea la estela, se
	# tunea en los dos lados a la vez. Lo único propio del GridMap es la escala y la densidad.
	process.spread = _smoke_float(&"spread", 18.0)
	process.initial_velocity_min = _smoke_float(&"velocity_min", 0.45)
	process.initial_velocity_max = _smoke_float(&"velocity_max", 0.95)
	process.gravity = Vector3(0.0, _smoke_float(&"gravity", 0.22), 0.0)
	process.damping_min = _smoke_float(&"damping_min", 0.08)
	process.damping_max = _smoke_float(&"damping_max", 0.25)
	process.scale_min = _smoke_float(&"scale_min", 0.45)
	process.scale_max = _smoke_float(&"scale_max", 1.0)
	var growth := clampf(_smoke_float(&"growth", 0.6), 0.0, 0.95)
	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0.0, 1.0 - growth))
	scale_curve.add_point(Vector2(1.0, 1.0))
	var scale_texture := CurveTexture.new()
	scale_texture.curve = scale_curve
	process.scale_curve = scale_texture
	# El RGB es el progreso de vida (elige el cuadro del flipbook) y el alpha la curva de opacidad.
	# Mismo contrato que WorldMembership; el shader es el mismo.
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	gradient.colors = PackedColorArray([
		Color(0.0, 0.0, 0.0, _smoke_float(&"alpha_start", 0.0)),
		Color(0.3, 0.3, 0.3, _smoke_float(&"alpha_mid", 0.5)),
		Color(1.0, 1.0, 1.0, _smoke_float(&"alpha_end", 0.0)),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = gradient
	process.color_ramp = ramp

	var world := World.Kind.LIVING if affiliation == int(World.Kind.LIVING) else World.Kind.DEAD
	var material := ShaderMaterial.new()
	material.shader = SMOKE_SHADER
	material.set_shader_parameter(&"flipbook", SMOKE_FLIPBOOK)
	material.set_shader_parameter(&"smoke_color", World.world_emission(world))
	material.set_shader_parameter(&"energy", _smoke_float(&"max_energy", 1.35))
	material.set_shader_parameter(&"opacity", _smoke_float(&"smoke_opacity", 0.55))
	material.set_shader_parameter(&"loops", _smoke_float(&"smoke_loops", 1.0))
	material.set_shader_parameter(&"soft_fade", _smoke_float(&"smoke_soft_fade", 0.35))
	# El GridMap no late: el pulso es del cuerpo que tiene cáscara, y un piso no la tiene.
	material.set_shader_parameter(&"pulse_alpha", 1.0)
	# El puff se dimensiona con la CELDA, no con el `quad_size` del humo de los cuerpos: ese está
	# pensado para rodear a un enemigo, y sobre un tile de 2 m sale como un puntito en una esquina.
	# El humo de un bloque tiene que ser del porte del bloque.
	var cell_span := maxf(_grid.cell_size.x, _grid.cell_size.z)
	var quad := QuadMesh.new()
	quad.size = Vector2(cell_span, cell_span * 1.35) * ghost_smoke_puff_scale
	quad.material = material

	var particles := GPUParticles3D.new()
	particles.name = "SmokeLiving" if affiliation == int(World.Kind.LIVING) else "SmokeDead"
	particles.amount = ghost_smoke_particle_amount
	particles.lifetime = _smoke_float(&"lifetime", 2.2)
	particles.randomness = _smoke_float(&"randomness", 0.55)
	particles.preprocess = particles.lifetime  # arranca con la columna ya formada, sin "llenarse"
	particles.local_coords = true
	particles.visibility_aabb = bounds.grow(6.0)
	particles.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	particles.process_material = process
	particles.draw_pass_1 = quad
	particles.emitting = false  # lo decide _update_smoke según el mundo actual
	particles.visible = false
	ghost.add_child(particles)
	_smoke_emitters[affiliation] = particles

func _smoke_float(property_name: StringName, fallback: float) -> float:
	var value: Variant = SMOKE_TUNING.get(property_name)
	return fallback if value == null else float(value)

func _smoke_vector2(property_name: StringName, fallback: Vector2) -> Vector2:
	var value: Variant = SMOKE_TUNING.get(property_name)
	return fallback if value == null else value as Vector2

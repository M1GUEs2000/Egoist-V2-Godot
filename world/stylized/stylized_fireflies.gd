@tool
class_name StylizedFireflies extends Node3D
## Luciernagas: puntos de luz diminutos que vagan sobre el cesped.
##
## Es @tool por el mismo motivo que los sembradores de cesped y de plantas: sin eso el enjambre no
## existe en el editor y no hay forma de juzgar densidad, altura ni alcance sin entrar al juego —- y
## un error de posicion (por ejemplo dejarlas bajo el piso) no se ve por ningun lado.
##
## Son luces REALES (OmniLight3D), no particulas, porque tienen que iluminar el cesped que tienen
## debajo. Pero un OmniLight3D por bicho cuesta de verdad, asi que la luz NO va una por luciernaga:
## hay un POZO de `lit_count` luces que se reasigna a las `lit_count` luciernagas mas cercanas a la
## camara. Las de lejos siguen existiendo y se ven —- son su punto emisivo—- pero no iluminan, que
## a esa distancia no se notaria igual. Asi `count` puede medirse en cientos sin fundir la GPU.
##
## Cada luciernaga lleva ademas un quad emisivo minusculo, todos en un solo MultiMesh: sin el, de
## lejos solo se veria el halo sobre el pasto y no el bicho. Es un draw call para todas.
##
## El color lo manda el mundo: verde en el vivo, fucsia en el muerto. Se lee del global
## `burn_world` que setea WorldScan, el mismo contrato que usa el cesped, asi que el viraje ya
## viene gratis sin cablear nada. En el sandbox, donde no hay WorldScan, manda `dead_blend`.

## Cuantas luciernagas hay, ya descontados los descartes. Antes era cuantas se INTENTABAN plantar, y
## como el ruido de manchones tiraba a la mitad, pedir 750 daba ~400: ahora se sigue sorteando hasta
## juntarlas de verdad (con un tope de intentos, porque con `threshold` en 1.0 no sobrevive ninguna).
@export_range(0, 2000, 1) var count: int = 28:
	set(value):
		count = value
		_queue_rebuild()
## Cuantas luciernagas llevan una luz de verdad a la vez. El pozo se reasigna a las mas cercanas a la
## camara, asi que siempre iluminan las que estan al lado del jugador y las de lejos son solo punto.
## ESTE es el numero que cuesta GPU, no `count`.
@export_range(0, 96, 1) var lit_count: int = 40:
	set(value):
		lit_count = value
		_queue_rebuild()
## Piso sobre el ruido de posicion. MAS BAJO = mas luciernagas sobreviven. En 1.0 no queda ninguna.
## Mismo criterio que flower_threshold en StylizedGrass.
@export_range(0.0, 1.0, 0.01) var threshold: float = 0.45:
	set(value):
		threshold = value
		_queue_rebuild()
## Ancho del enjambre, en metros. Chico = se juntan en grupitos; grande = repartidas parejo.
@export_range(0.5, 60.0, 0.5) var patch_size: float = 9.0:
	set(value):
		patch_size = value
		_queue_rebuild()
## Lado del cuadrado donde se siembran, centrado en este nodo.
@export_range(1.0, 800.0, 1.0) var area: float = 90.0:
	set(value):
		area = value
		_queue_rebuild()
@export var random_seed: int = 3:
	set(value):
		random_seed = value
		_queue_rebuild()

@export_group("Vuelo")
## Altura media sobre el suelo, en metros.
@export_range(0.0, 6.0, 0.05) var height: float = 0.55
## Cuanto se alejan de su punto base. Es un vagabundeo, no un recorrido: cada una orbita lo suyo.
@export_range(0.0, 8.0, 0.1) var wander_radius: float = 1.6
## Que tan rapido vagan. Bajo = flotan; alto = nerviosas.
@export_range(0.0, 2.0, 0.01) var speed: float = 0.22
## Amplitud del sube-y-baja vertical.
@export_range(0.0, 2.0, 0.01) var bob: float = 0.35

@export_group("Luz")
## Energia de cada OmniLight3D. Es lo que hace que ILUMINEN el cesped, no solo que brillen.
@export_range(0.0, 16.0, 0.1) var light_energy: float = 3.2:
	set(value):
		light_energy = value
		_apply_light_settings()
## Radio de alcance en metros. Chico a proposito: son bichos, no faroles, y el costo de una luz
## escala con lo que toca en pantalla.
@export_range(0.2, 12.0, 0.1) var light_range: float = 2.6:
	set(value):
		light_range = value
		_apply_light_settings()
## Lado del punto emisivo, en metros. Diminuto: es el bicho, no el halo.
@export_range(0.005, 0.3, 0.005) var dot_size: float = 0.045:
	set(value):
		dot_size = value
		_queue_rebuild()
## Cada cuanto parpadea, en pulsos por segundo. 0 las deja fijas.
@export_range(0.0, 4.0, 0.05) var blink_speed: float = 0.7
## Cuanto baja la luz en el valle del parpadeo. 0 = no parpadea; 1 = se apaga del todo.
@export_range(0.0, 1.0, 0.05) var blink_depth: float = 0.55

@export_group("Mundo")
@export var color_living: Color = Color(0.45, 1.0, 0.35):
	set(value):
		color_living = value
		_apply_light_settings()
@export var color_dead: Color = Color(1.0, 0.15, 0.75):
	set(value):
		color_dead = value
		_apply_light_settings()
## Viraje manual, para el sandbox donde no corre WorldScan. Con `follow_world_burn` prendido este
## valor se pisa solo con el global `burn_world`.
@export_range(0.0, 1.0, 0.01) var dead_blend: float = 0.0:
	set(value):
		dead_blend = value
		_apply_light_settings()
## Leer el mundo del global `burn_world` en vez de `dead_blend`.
@export var follow_world_burn: bool = true

@export_group("Colisiones")
## Las luciernagas dejan de atravesar paredes: cuando el vagabundeo las lleva contra algo solido, el
## centro de su orbita se corre hacia el lado libre y el radio se les achica a lo que quedo de aire.
## No es una simulacion fisica -- no hay un cuerpo por bicho, serian 750 -- sino un rayo por
## luciernaga cada tantos frames, que a esta escala se lee igual.
@export var avoid_collisions: bool = false:
	set(value):
		avoid_collisions = value
		_queue_rebuild()
## Contra que capas chocan. Por defecto solo "world": no tienen que esquivar al jugador.
@export_flags_3d_physics var collision_mask: int = 1:
	set(value):
		collision_mask = value
		_queue_rebuild()
## Cuanto se despegan de la pared que encontraron, en metros. Tambien es el radio con el que se
## comprueba, al sembrar, que no nazcan dentro de algo.
@export_range(0.05, 3.0, 0.05) var bounce_margin: float = 0.4:
	set(value):
		bounce_margin = value
		_queue_rebuild()
## Cuantas se revisan por frame, en ronda. El enjambre entero por frame no lo paga nadie, y que una
## luciernaga tarde un cuarto de segundo en enterarse de que hay una pared se lee como un bicho que
## duda, no como un error: el radio ya achicado de la vuelta anterior es el que evita que la cruce.
@export_range(1, 128, 1) var checks_per_frame: int = 24
## A que velocidad vuelven a abrir la orbita y a volver a su sitio cuando ya no hay nada, en metros
## por segundo. Es lo que hace que no se queden pegadas al muro para siempre: se van, vuelven, y
## vuelven a rebotar.
@export_range(0.0, 4.0, 0.05) var recover_speed: float = 0.6
@export_group("")

## Cada cuanto se recalcula que luciernagas se llevan las luces, en segundos. No hace falta por frame:
## el pozo solo tiene que seguirle el paso al jugador, y ordenar cientos de distancias cuesta.
const REPICK_INTERVAL: float = 0.3

var _lights: Array[OmniLight3D] = []
var _bases: PackedVector3Array = PackedVector3Array()
## Donde nacio cada una. `_bases` es el centro de la orbita AHORA y se mueve al chocar; esto es el
## sitio al que vuelve cuando se despeja. Sin el, un enjambre que rebota contra un muro migra lejos
## y no vuelve nunca: cada rebote la empuja y nada la trae de vuelta.
var _homes: PackedVector3Array = PackedVector3Array()
## Radio de vagabundeo VIVO de cada una, achicado a lo que hay de aire libre. Arranca en
## `wander_radius` y se recupera hacia el.
var _radii: PackedFloat32Array = PackedFloat32Array()
## Por donde va la ronda de comprobaciones.
var _check_cursor: int = 0
## Posiciones de las que toca revisar este frame. Es miembro y no local para no pedir memoria cada
## frame; se llena en el mismo recorrido que mueve el enjambre.
var _check_positions: PackedVector3Array = PackedVector3Array()
var _bounce_query: PhysicsRayQueryParameters3D = null
var _phases: PackedFloat32Array = PackedFloat32Array()
## Que luciernaga tiene cada luz del pozo. El indice es la ranura del pozo, el valor la luciernaga.
var _lit: PackedInt32Array = PackedInt32Array()
## El inverso: -1 si esa luciernaga no tiene luz, si no la ranura del pozo que le toco.
var _slot_of: PackedInt32Array = PackedInt32Array()
var _repick_left: float = 0.0
var _dots: MultiMeshInstance3D
var _rebuild_pending: bool = false
var _noise: FastNoiseLite = FastNoiseLite.new()
## Cacheado: buscarlo por ruta una vez por luciernaga y por frame era el costo real del viraje.
var _world_manager: Node = null

func _ready() -> void:
	_queue_rebuild()

func _queue_rebuild() -> void:
	if not is_node_ready() or _rebuild_pending:
		return
	_rebuild_pending = true
	_rebuild.call_deferred()

func _rebuild() -> void:
	_rebuild_pending = false
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_lights.clear()
	_bases = PackedVector3Array()
	_homes = PackedVector3Array()
	_radii = PackedFloat32Array()
	_check_cursor = 0
	_phases = PackedFloat32Array()
	_lit = PackedInt32Array()
	_slot_of = PackedInt32Array()
	_repick_left = 0.0

	_noise.seed = random_seed
	_noise.frequency = 1.0 / maxf(patch_size, 0.01)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = random_seed
	var half: float = area * 0.5

	# Se sortea hasta juntar `count` de verdad. El tope de intentos existe porque con `threshold` alto
	# puede no sobrevivir NINGUNA, y sin el esto seria un cuelgue en vez de un enjambre vacio.
	# El sembrado tambien esquiva: una luciernaga que NACE dentro de un muro no tiene a donde
	# rebotar, porque el rebote la corre hacia el lado libre de una cara que no esta tocando. Como el
	# bucle sigue sorteando hasta juntar `count`, rechazarlas aca no deja el enjambre corto.
	var spawn_space: PhysicsDirectSpaceState3D = _collision_space()
	var spawn_query: PhysicsShapeQueryParameters3D = null
	if spawn_space != null:
		var sphere: SphereShape3D = SphereShape3D.new()
		sphere.radius = bounce_margin
		spawn_query = PhysicsShapeQueryParameters3D.new()
		spawn_query.shape = sphere
		spawn_query.collision_mask = collision_mask
		spawn_query.collide_with_areas = false

	var attempts: int = 0
	var max_attempts: int = count * 12
	while _bases.size() < count and attempts < max_attempts:
		attempts += 1
		var x: float = rng.randf_range(-half, half)
		var z: float = rng.randf_range(-half, half)
		# Mismo truco que las flores: el ruido decide, no un dado suelto. Asi `patch_size` controla
		# si se juntan en enjambres y `threshold` cuantas sobreviven, que son dos cosas distintas.
		if _noise.get_noise_2d(x, z) * 0.5 + 0.5 < threshold:
			continue
		var base: Vector3 = Vector3(x, height, z)
		if spawn_query != null:
			spawn_query.transform = Transform3D(Basis.IDENTITY, global_transform * base)
			if not spawn_space.intersect_shape(spawn_query, 1).is_empty():
				continue
		_bases.append(base)
		_phases.append(rng.randf() * TAU)

	_homes = _bases.duplicate()
	_radii.resize(_bases.size())
	_radii.fill(wander_radius)

	_slot_of.resize(_bases.size())
	_slot_of.fill(-1)
	for slot: int in mini(lit_count, _bases.size()):
		var light: OmniLight3D = OmniLight3D.new()
		light.shadow_enabled = false  # un pozo de luces con sombra funde cualquier GPU
		_lights.append(light)
		add_child(light)
		# Arranca con las primeras; el primer _process las reasigna por cercania.
		_lit.append(slot)
		_slot_of[slot] = slot

	# Los puntos van en UN MultiMesh: un draw call para todos, por chicos que sean.
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(dot_size, dot_size)
	var dot_material: StandardMaterial3D = StandardMaterial3D.new()
	dot_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dot_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	dot_material.vertex_color_use_as_albedo = true
	quad.material = dot_material

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = _bases.size()
	_dots = MultiMeshInstance3D.new()
	_dots.name = "Dots"
	_dots.multimesh = mm
	# El billboard del material saca los quads del AABB que Godot calcula: sin margen parpadean.
	_dots.extra_cull_margin = wander_radius + light_range
	add_child(_dots)

	_apply_light_settings()

func _apply_light_settings() -> void:
	# Los setters de los exports llaman aca durante la carga de la escena, cuando el nodo todavia no
	# esta en el arbol: sin esto, leer global_position o el autoload tira error por cada set.
	if not is_inside_tree():
		return
	for light: OmniLight3D in _lights:
		if is_instance_valid(light):
			light.light_color = color_living.lerp(color_dead, _world_blend(light.global_position))
			light.light_energy = light_energy
			light.omni_range = light_range

## 0 = mundo vivo, 1 = muerto.
##
## NO se lee del global `burn_world` aunque sea lo que usa el shader del cesped:
## `RenderingServer.global_shader_parameter_get()` es SOLO de editor y en runtime Godot lo rechaza
## con un error por llamada -- llamandolo desde `_process` escupia cientos de errores por segundo.
## La fuente correcta en runtime es el autoload WorldManager, que es quien decide el mundo; el
## global es su consecuencia, no su origen.
## Toma una posicion global porque el cambio de mundo NO cae de golpe: la onda del WorldScan lo va
## barriendo por posicion, igual que el cesped. WorldManager.scan_delay_for() dice cuantos segundos
## le faltan al frente para llegar a ese punto; 0 = ya paso por ahi. Asi cada luciernaga vira
## cuando la onda la alcanza y no antes, en vez de darse vuelta el enjambre entero de golpe.
func _world_blend(at: Vector3) -> float:
	if follow_world_burn and is_inside_tree():
		if not is_instance_valid(_world_manager):
			_world_manager = get_node_or_null(^"/root/WorldManager")
		if _world_manager != null:
			var target: int = int(_world_manager.current)
			var shown: int = target if float(_world_manager.scan_delay_for(at)) <= 0.0 else 1 - target
			return 1.0 if shown == 1 else 0.0
	return dead_blend

func _process(delta: float) -> void:
	if _bases.is_empty() or _dots == null:
		return
	var time: float = Time.get_ticks_msec() / 1000.0
	var mm: MultiMesh = _dots.multimesh
	var origin: Vector3 = global_position

	_repick_left -= delta
	var repick: bool = _repick_left <= 0.0 and not _lights.is_empty()

	# La tanda de este frame. El tramo es CONTIGUO y se recorta contra el final del enjambre en vez
	# de dar la vuelta: asi adentro del bucle alcanza con dos comparaciones de entero y no hay que
	# calcular un modulo por luciernaga para saber si a esta le toca.
	var check_start: int = 0
	var check_end: int = 0
	if avoid_collisions and not Engine.is_editor_hint():
		check_start = _check_cursor
		check_end = mini(_bases.size(), check_start + checks_per_frame)
		_check_cursor = 0 if check_end >= _bases.size() else check_end
		if _check_positions.size() < checks_per_frame:
			_check_positions.resize(checks_per_frame)
	# Las distancias se juntan en la misma pasada que las posiciones, para no recorrer dos veces.
	var distances: PackedFloat32Array = PackedFloat32Array()
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if repick:
		if camera == null:
			repick = false
		else:
			distances.resize(_bases.size())

	for index: int in range(_bases.size()):
		var base: Vector3 = _bases[index]
		var phase: float = _phases[index]
		# Vagabundeo: dos senos de periodo distinto por eje, para que no dibuje un circulo limpio.
		var t: float = time * speed + phase
		# El radio es POR luciernaga y no el export pelado: el rebote se lo achica a lo que tiene de
		# aire libre, y ahi esta todo el efecto de no atravesar la pared.
		var radius: float = _radii[index]
		var offset: Vector3 = Vector3(
			(sin(t * 1.0) + sin(t * 2.3) * 0.5) * radius * 0.5,
			sin(t * 1.7 + phase) * bob,
			(cos(t * 1.3) + cos(t * 1.9) * 0.5) * radius * 0.5
		)
		var pos: Vector3 = base + offset
		var world_pos: Vector3 = origin + pos
		if repick:
			distances[index] = camera.global_position.distance_squared_to(world_pos)
		if index >= check_start and index < check_end:
			_check_positions[index - check_start] = world_pos

		var tint: Color = color_living.lerp(color_dead, _world_blend(world_pos))
		var pulse: float = 1.0
		if blink_speed > 0.0:
			# Cada una con su fase: un enjambre que parpadea al unisono se lee como un error.
			pulse = 1.0 - blink_depth * (0.5 - 0.5 * cos(time * blink_speed * TAU + phase))
		mm.set_instance_transform(index, Transform3D(Basis.IDENTITY, pos))
		mm.set_instance_color(index, tint * pulse)

		# Solo las que tienen luz del pozo mueven un OmniLight3D.
		var slot: int = _slot_of[index]
		if slot < 0:
			continue
		var light: OmniLight3D = _lights[slot]
		if not is_instance_valid(light):
			continue
		light.position = pos
		light.light_energy = light_energy * pulse
		# El color TAMBIEN va aca y no solo en _apply_light_settings(): esa corre una vez por rebuild,
		# asi que al pasar el barrido del mundo el puntito viraba de color pero la LUZ que tira seguia
		# con el color del mundo viejo. La posicion de la luciernaga cambia cada frame, y el blend se
		# calcula sobre esa posicion, asi que el color tiene que refrescarse con la misma frecuencia.
		light.light_color = tint

	if check_end > check_start:
		_bounce_checks(check_start, check_end, origin, delta)

	if repick:
		_repick_left = REPICK_INTERVAL
		_reassign_lights(distances)

## El espacio fisico contra el que se pregunta, o null si el carve esta apagado.
##
## Se puede consultar desde fuera de `_physics_process` porque el proyecto corre la fisica en el hilo
## principal (`physics/3d/run_on_separate_thread` sin tocar, o sea false). Si eso se prende algun dia,
## estas consultas tienen que mudarse a un frame de fisica o Godot las rechaza.
func _collision_space() -> PhysicsDirectSpaceState3D:
	if not avoid_collisions or not is_inside_tree():
		return null
	var world: World3D = get_world_3d()
	return world.direct_space_state if world != null else null

## Revisa la tanda de este frame: tira un rayo desde el CENTRO de la orbita hasta donde esta la
## luciernaga ahora. Ese segmento es exactamente el camino que el vagabundeo le hace recorrer, asi
## que si algo lo corta es que la orbita atraviesa una pared.
func _bounce_checks(check_start: int, check_end: int, origin: Vector3, delta: float) -> void:
	var space: PhysicsDirectSpaceState3D = _collision_space()
	if space == null:
		return
	if _bounce_query == null:
		_bounce_query = PhysicsRayQueryParameters3D.new()
	_bounce_query.collision_mask = collision_mask
	# Las Area3D no son paredes: un trigger de guion no tiene por que espantar bichos.
	_bounce_query.collide_with_areas = false
	# Si el centro de la orbita quedo DENTRO de algo -- una pared que se movio, o un muro que no
	# existia al sembrar -- el rayo nace adentro, y sin esto no devolveria nada: la luciernaga se
	# quedaria a vivir en el muro convencida de que tiene todo el aire del mundo.
	_bounce_query.hit_from_inside = true
	# Segundos desde que a ESTA le tocaba. La ronda visita a cada una cada
	# `tamano / checks_per_frame` frames, asi que usar `delta` pelado haria la recuperacion decenas
	# de veces mas lenta de lo que dice el knob.
	var recover: float = recover_speed * delta * float(_bases.size()) / float(maxi(checks_per_frame, 1))
	for index: int in range(check_start, check_end):
		var from: Vector3 = origin + _bases[index]
		_bounce_query.from = from
		_bounce_query.to = _check_positions[index - check_start]
		var hit: Dictionary = space.intersect_ray(_bounce_query)
		if hit.is_empty():
			# Camino libre: vuelve a abrir la orbita y a acercarse a donde nacio. Esto es lo que hace
			# que el enjambre no se quede pegado al muro ni migre lejos, sino que vaya y vuelva.
			_radii[index] = minf(_radii[index] + recover, wander_radius)
			_bases[index] = _bases[index].move_toward(_homes[index], recover)
			continue
		var normal: Vector3 = hit.get("normal", Vector3.ZERO)
		if normal.length_squared() < 0.001:
			# Nacio adentro: no hay cara contra la que rebotar, asi que se la manda de vuelta a su
			# sitio de siempre, que al sembrar se comprobo que estaba libre.
			_bases[index] = _homes[index]
			_radii[index] = 0.0
			continue
		# Choco. Las DOS cosas hacen falta: solo apartar el centro la deja rozando la pared en la
		# vuelta siguiente, y solo achicar el radio la deja pegada a la cara para siempre.
		_radii[index] = minf(_radii[index], maxf(from.distance_to(hit["position"]) - bounce_margin, 0.0))
		var pushed: Vector3 = _bases[index] + normal * bounce_margin
		# El empuje puede venir de un techo y mandarla contra el piso: no baja de donde se siembran.
		pushed.y = maxf(pushed.y, 0.1)
		_bases[index] = pushed

## Le da las luces del pozo a las `lit_count` luciernagas mas cercanas a la camara. Corre cada
## REPICK_INTERVAL y no por frame: el orden solo cambia cuando el jugador se mueve, y ordenar cientos
## de indices en GDScript no es gratis.
func _reassign_lights(distances: PackedFloat32Array) -> void:
	var order: Array[int] = []
	order.resize(distances.size())
	for index: int in distances.size():
		order[index] = index
	order.sort_custom(func(a: int, b: int) -> bool: return distances[a] < distances[b])

	_slot_of.fill(-1)
	for slot: int in _lights.size():
		var index: int = order[slot]
		_lit[slot] = index
		_slot_of[index] = slot

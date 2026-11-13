class_name MeshAfterimages extends Node3D
## Siluetas congeladas que el Player deja atras. Es feedback puro — no abre hitboxes, no mueve nada,
## no decide nada; traduce a imagen un estado que otro sistema ya resolvio.
##
## Cada silueta es una POSE REAL congelada, no una copia que sigue animandose:
## `bake_mesh_from_current_skeleton_pose()` hornea la deformacion del esqueleto de ESE frame en un
## `ArrayMesh` suelto. El ghost resultante ya no depende del Skeleton3D, asi que se queda quieto
## mientras el maniqui sigue su movimiento.
##
## No sale por `VfxInjector` a proposito, por la misma razon que `RunSmoke` y la estela de la hoja:
## el injector es para one-shots que se instancian EN UN PUNTO y se auto-liberan. Esto es un emisor
## del Player que produce N nodos en N momentos distintos y cada uno se muere solo.
##
##   Player
##   ├── Visual/…/Skeleton3D/Mannequin   ← la fuente: mesh skineado que se hornea
##   └── Afterimages (este nodo)         ← decide CUANDO se hornea y con que perfil
##         (los ghosts NO cuelgan de aca: van al padre del Player, ver _ghost_host)
##
## UN PERFIL POR FUENTE, no uno solo con overrides. Es la misma regla que los AttackMovementProfile
## de las armas: dos fuentes que hoy se sienten igual llevan perfiles separados igual, para poder
## tunearlas aparte sin que una arrastre a la otra. El llamador dice QUE es (`Source`), nunca como
## se ve — eso vive entero en el `.tres`.

const GHOST_SHADER := preload("res://visual/mesh_afterimages.gdshader")

## Quien pide las siluetas. El unico dato que el llamador aporta: el look sale del perfil de esta
## fuente, no de quien llama.
enum Source {
	COMBAT,      ## Gesto de arma que gasto barra: RT o cargado (WeaponBase). Magenta del meter.
	DASH,        ## Dodge y force_dash (PlayerDash.tick).
	DOUBLE_JUMP, ## El impulso del doble salto (Player._burst_double_jump).
	SPRINT,      ## Mientras la carrera pasa el umbral de la cinta.
	WALL_SLIDE,  ## Mientras se desliza por una pared.
	PARRY,       ## Ventana de parry defensivo (RT): rojo y celeste con offset lateral a los lados.
}

@export_group("Perfiles por fuente")
## Combate: gesto de arma que costo barra. Es el unico que usa el escalon de sweet spot.
@export var combat_tuning: MeshAfterimagesTuning
## Dash y dodge. Pulso corto e intenso: el dash dura poco y hay que llenarlo.
@export var dash_tuning: MeshAfterimagesTuning
## Doble salto. Pulso corto, marca el instante del impulso.
@export var double_jump_tuning: MeshAfterimagesTuning
## Sprint. CONTINUO: se re-pide cada frame, asi que su `active_time` es solo cuanto sigue la cola
## despues de soltar. Su `snapshot_interval` va alto — es el que mas rato esta encendido.
@export var sprint_tuning: MeshAfterimagesTuning
## Wall slide. Continuo igual que el sprint, y todavia mas espaciado: el cuerpo casi no cambia de
## pose contra la pared, asi que siluetas muy juntas se apilan encima de si mismas.
@export var wall_slide_tuning: MeshAfterimagesTuning
## Parry defensivo (RT): siluetas corridas a los costados con el gradiente rojo y celeste de los cargados.
@export var parry_tuning: MeshAfterimagesTuning

var _player: Node3D
## Meshes que se pueden hornear: los que tienen skin Y esqueleto. Se resuelven una vez en setup().
var _skinned: Array[MeshInstance3D] = []
## Ghosts vivos, del mas viejo al mas nuevo. Solo para respetar `max_ghosts`.
var _ghosts: Array[MeshInstance3D] = []

## Perfil de la ventana abierta, y su fuente. Null = no hay ventana.
var _profile: MeshAfterimagesTuning
var _source := Source.COMBAT
## Hasta cuando se siguen sacando poses. Una fuente que ya esta activa lo EXTIENDE en vez de
## reiniciar: el sprint lo re-pide cada frame, y un cargado de tres pasos declara que pago una vez
## por paso — reiniciar dejaria un hueco entre paso y paso.
var _active_until := -INF
var _next_snapshot_at := -INF
## El gesto que abrio la ventana acerto el sweet spot. Solo lo usa COMBAT.
var _sweet_spot := false
## Intensidad de la fuente en el instante actual. El bloque de sprint la alimenta con su tiempo
## restante para que la cola completa pierda energia, no cada ghost segun su edad independiente.
var _source_brightness_scale := 1.0
## Cuantas poses van horneadas en esta ventana. Es lo que corre el gradiente: el color de una
## silueta sale de su INDICE y no de su edad, asi que la cola queda en bandas parejas y cada silueta
## conserva su color hasta apagarse.
var _snapshot_index := 0

func _ready() -> void:
	set_process(false)

func setup(player: Node3D) -> void:
	_player = player
	_skinned.clear()
	_collect_skinned(player.get_node_or_null("Visual"))
	if _skinned.is_empty():
		push_warning("MeshAfterimages: no hay meshes skineados bajo Visual; el Player no deja siluetas.")

## Arranca (o extiende) la ventana de siluetas para una fuente. Idempotente: llamarlo cada frame es
## la forma correcta de pedir siluetas mientras dure un estado (sprint, wall slide, dash).
##
## `sweet_spot` solo lo lee COMBAT, y dentro de una ventana abierta solo puede SUBIR: si el cargado
## que la abrio acerto la ventana perfecta, un paso posterior que no la acerto no puede apagarle el
## escalon a la cola que ya salio.
##
## CUAL GANA cuando dos fuentes se pisan: la de mas prioridad, y el combate le gana a todo. Dashear
## a mitad de un cargado no puede cambiarle el color al gesto que costo barra — eso convertiria el
## magenta en una señal poco confiable. Entre fuentes de traversal gana la ultima que pide.
func activate(source: Source, sweet_spot := false, source_brightness_scale := 1.0) -> void:
	if _skinned.is_empty():
		return
	var profile := _tuning_for(source)
	if profile == null:
		return
	var now := World.real_now()
	var was_active := now < _active_until
	if was_active and _priority(source) < _priority(_source):
		return
	var same_window := was_active and source == _source
	_sweet_spot = (sweet_spot and profile.sweet_spot_enabled) or (same_window and _sweet_spot)
	_source = source
	_profile = profile
	_source_brightness_scale = clampf(source_brightness_scale, 0.0, 1.0)
	_active_until = now + profile.active_time * _time_scale()
	# Una fuente nueva arranca el gradiente desde `tint`; una que se extiende (el sprint pidiendo cada
	# frame) sigue la banda donde iba, que es lo que la mantiene continua mientras corras.
	if not same_window:
		_snapshot_index = 0
	if was_active:
		return
	# Primera pose en el acto: esperar el intervalo dejaba el arranque sin silueta, que es justo el
	# frame en el que el jugador aprieta y quiere ver que su accion hizo algo.
	_next_snapshot_at = now
	set_process(true)

## Corta la cola en seco. No borra las siluetas ya emitidas: cada una se apaga por su propio fade,
## igual que la estela de la hoja al interrumpirse un golpe.
func stop() -> void:
	_active_until = -INF
	_profile = null
	set_process(false)

func _process(_delta: float) -> void:
	var now := World.real_now()
	if now >= _active_until or _profile == null:
		set_process(false)
		return
	if now < _next_snapshot_at:
		return
	_next_snapshot_at = now + maxf(0.01, _profile.snapshot_interval * _interval_scale())
	_snapshot()

# ---- Snapshot ----

func _snapshot() -> void:
	var lateral := _lateral_axis() if _profile.lateral_offset > 0.0 else Vector3.ZERO
	var both_sides := _profile.lateral_offset > 0.0 and _profile.lateral_both_sides
	var tint_primary := _ghost_tint_at(_snapshot_index)
	var tint_secondary := _ghost_tint_at(_snapshot_index + maxi(1, _profile.gradient_span))
	var side_sign := -1.0 if (_snapshot_index % 2 == 0) else 1.0
	for source in _skinned:
		if not is_instance_valid(source) or not source.is_visible_in_tree():
			continue
		var baked := source.bake_mesh_from_current_skeleton_pose()
		if baked == null:
			continue
		if both_sides:
			var left_xform := source.global_transform
			left_xform.origin -= lateral * _profile.lateral_offset
			_spawn_ghost(baked, left_xform, tint_primary, -lateral)
			var right_xform := source.global_transform
			right_xform.origin += lateral * _profile.lateral_offset
			_spawn_ghost(baked, right_xform, tint_secondary, lateral)
		elif _profile.lateral_offset > 0.0:
			var shifted_xform := source.global_transform
			shifted_xform.origin += lateral * (_profile.lateral_offset * side_sign)
			_spawn_ghost(baked, shifted_xform, tint_primary, lateral * side_sign)
		else:
			_spawn_ghost(baked, source.global_transform, tint_primary)
	# Una pose = un paso del gradiente, aunque el personaje llegue partido en varios meshes: los
	# pedazos de la misma silueta tienen que salir del mismo color.
	_snapshot_index += 1

func _lateral_axis() -> Vector3:
	var basis_x := _player.global_transform.basis.x if _player != null else global_transform.basis.x
	basis_x.y = 0.0
	return basis_x.normalized() if basis_x.length_squared() > 0.0001 else Vector3.RIGHT

## El color de esta silueta segun su lugar en la tanda. `pingpong` da la ida Y la vuelta: con
## `gradient_span` 3 son tres siluetas hasta `gradient_tint` y otras tres de regreso a `tint`.
func _ghost_tint() -> Color:
	return _ghost_tint_at(_snapshot_index)

func _ghost_tint_at(index: int) -> Color:
	if not _profile.gradient_enabled:
		return _profile.tint
	var span := float(maxi(1, _profile.gradient_span))
	return _profile.tint.lerp(_profile.gradient_tint, pingpong(float(index) / span, 1.0))

func _spawn_ghost(baked: ArrayMesh, source_transform: Transform3D, tint: Color,
		lateral_dir := Vector3.ZERO) -> void:
	var ghost := MeshInstance3D.new()
	ghost.name = "Afterimage"
	ghost.mesh = baked
	# Sin sombras: son luz, no cuerpos. Una silueta que proyecta sombra delata que es geometria.
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.material_override = _make_material(tint)
	# Al MUNDO, no al Player, y ese es el efecto entero: el jugador se va y la silueta se queda. Es
	# el mismo criterio del estallido del parry y del sweet spot. Colgada del Player viajaria con el
	# cuerpo y no se leeria ningun desplazamiento — o sea, no habria afterimage.
	_ghost_host().add_child(ghost)
	# El transform del MESH y no el del Player: el maniqui cuelga de un Visual con su propia rotacion
	# y escala (el UAL mira +Z y va con 180 en Y), y copiar solo la posicion perderia todo eso.
	ghost.global_transform = source_transform
	_register_ghost(ghost)
	_fade_out(ghost, lateral_dir)

func _make_material(tint: Color) -> ShaderMaterial:
	# Uno por ghost: comparten shader pero no `alpha` ni `tint`, porque cada silueta arranca su fade
	# en un momento distinto y lleva su propio paso del gradiente. Un material compartido las apagaria
	# a todas juntas y las pintaria a todas igual.
	var material := ShaderMaterial.new()
	material.shader = GHOST_SHADER
	material.set_shader_parameter(&"tint", tint)
	material.set_shader_parameter(&"alpha", 1.0)
	material.set_shader_parameter(&"fresnel_power", _profile.fresnel_power)
	material.set_shader_parameter(&"body_fill", _profile.body_fill)
	var source_scale := lerpf(_profile.brightness_end_scale, 1.0,
			_source_brightness_scale) if _profile.brightness_follows_source else 1.0
	material.set_shader_parameter(&"brightness",
			_profile.brightness * _brightness_scale() * source_scale)
	material.set_shader_parameter(&"rim_boost", _profile.rim_boost * _rim_scale())
	return material

## El color queda fijado al nacer para conservar las bandas del recorrido. El alpha siempre cae;
## los perfiles de traversal además pueden drenar brightness para nacer con bloom y perder energía
## sin cambiar de tono.
func _fade_out(ghost: MeshInstance3D, lateral_dir := Vector3.ZERO) -> void:
	var material := ghost.material_override as ShaderMaterial
	var start_brightness := float(material.get_shader_parameter(&"brightness"))
	var fade_brightness := _profile.brightness_fade_enabled
	var end_brightness := start_brightness * _profile.brightness_end_scale
	var fade_time := maxf(0.01, _profile.fade_time)
	var drift_speed := _profile.lateral_drift_speed
	var tween := ghost.create_tween()
	if drift_speed > 0.0 and lateral_dir != Vector3.ZERO:
		tween.set_parallel(true)
		tween.tween_property(ghost, "global_position",
				ghost.global_position + lateral_dir * (drift_speed * fade_time), fade_time)
	tween.tween_method(func(value: float) -> void:
		material.set_shader_parameter(&"alpha", value)
		if fade_brightness:
			material.set_shader_parameter(&"brightness",
					lerpf(end_brightness, start_brightness, value)), 1.0, 0.0, fade_time)
	tween.finished.connect(_release_ghost.bind(ghost))

## Techo de siluetas vivas. Es presupuesto, no look: con el ritmo del tuning nunca se toca, y existe
## para que un encadenado raro no deje cien mallas en pantalla.
##
## ponytail: sin pooling. Son pocas siluetas sobre UN solo mesh skineado (el maniqui), asi que el
## churn de ArrayMesh todavia no se paga. Si el personaje final de H3 llega partido en varios
## meshes, aca es donde entra reusar `bake_mesh_from_current_skeleton_pose(existing)`.
func _register_ghost(ghost: MeshInstance3D) -> void:
	_ghosts.append(ghost)
	while _ghosts.size() > _profile.max_ghosts:
		var oldest: MeshInstance3D = _ghosts.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()

func _release_ghost(ghost: MeshInstance3D) -> void:
	_ghosts.erase(ghost)
	if is_instance_valid(ghost):
		ghost.queue_free()

# ---- Helpers ----

func _tuning_for(source: Source) -> MeshAfterimagesTuning:
	match source:
		Source.DASH:
			return dash_tuning
		Source.DOUBLE_JUMP:
			return double_jump_tuning
		Source.SPRINT:
			return sprint_tuning
		Source.WALL_SLIDE:
			return wall_slide_tuning
		Source.PARRY:
			return parry_tuning if parry_tuning != null else combat_tuning
	return combat_tuning

## El combate y el parry defensivo le ganan a cualquier traversal. Todo lo demas empata, asi que
## entre fuentes de traversal manda la ultima que pide — que es lo correcto: dashear a mitad de un
## sprint es un evento nuevo.
func _priority(source: Source) -> int:
	return 1 if (source == Source.COMBAT or source == Source.PARRY) else 0

## Escalas del sweet spot. Son multiplicadores y no un segundo juego de valores, asi que un retuneo
## del look base se arrastra solo al escalon en vez de desincronizarse.
func _brightness_scale() -> float:
	return _profile.sweet_spot_brightness_scale if _sweet_spot else 1.0

func _rim_scale() -> float:
	return _profile.sweet_spot_rim_scale if _sweet_spot else 1.0

func _time_scale() -> float:
	return _profile.sweet_spot_active_time_scale if _sweet_spot else 1.0

func _interval_scale() -> float:
	return _profile.sweet_spot_interval_scale if _sweet_spot else 1.0

## Donde cuelgan los ghosts: el padre del Player (o sea la escena), con fallback al Player si por
## alguna razon no tiene padre — ahi las siluetas viajarian con el, pero es mejor que no verlas.
func _ghost_host() -> Node:
	var host := _player.get_parent()
	return host if host != null else _player

## Solo sirve lo que tiene skin Y esqueleto: `bake_mesh_from_current_skeleton_pose()` devuelve null
## sin eso. Recorre el arbol entero porque el maniqui llega dentro de un .glb importado y su
## jerarquia la decide el import, no nosotros (Visual/UAL2_Standard/Armature/Skeleton3D/Mannequin).
func _collect_skinned(root: Node) -> void:
	if root == null:
		return
	var mesh := root as MeshInstance3D
	if mesh != null and mesh.skin != null and mesh.get_skeleton_path() != NodePath():
		_skinned.append(mesh)
	for child in root.get_children():
		_collect_skinned(child)

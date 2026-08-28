@tool
class_name ArmInteractable extends Node3D
## Objeto que se usa con el Brazo (ver obsidian/Gameplay/Brazo). No es un bloque de traversal: no
## teletransporta al jugador ni lo empuja — el brazo llega SOLO, desde donde estes parado, mientras
## estes dentro del AREA del objeto.
##
## El area es la regla del objeto, no del brazo: cada instancia declara su propio
## `interaction_radius` (1 a 20 m). Adentro, el brazo lo marca con el punto morado y el tap lo usa;
## afuera no existe para el brazo. Por eso el area no filtra por cono de mira: si el objeto pide 20
## metros a la redonda, es alcanzable desde cualquier lado.
##
## Que HACE la interaccion no lo decide este nodo: emite `interacted(by)` y quien escuche (puerta,
## palanca, plataforma, ascensor...) hace lo suyo. Esta primera pasada es el objeto de prueba: el
## bloque fucsia que solo hace el fogonazo de su propia activacion.
##
## @tool solo para previsualizar el anillo del area en el viewport del editor (asi el radio se tunea
## viendolo, sin entrar a jugar); el gameplay corre normal (ver la guarda `Engine.is_editor_hint()`).

## Alguien uso el brazo sobre este objeto. `by` es el Player que lo activo.
signal interacted(by: Node)

## Radio del area de interaccion, en metros. Es la distancia horizontal+vertical (esfera) desde el
## origen del objeto hasta el jugador. Al tocarlo en el editor, el anillo de preview lo sigue.
@export_range(1.0, 20.0, 0.5, "or_greater") var interaction_radius := 6.0:
	set(value):
		interaction_radius = value
		if is_node_ready():
			_rebuild_area_ring()
## Segundos entre dos usos de ESTE objeto. Un tap durante el cooldown no hace nada (y el objeto se
## apaga mientras dura, igual que el bloque de traversal en `hit_cooldown`).
@export var interaction_cooldown := 0.6
## Metros sobre el origen donde flota el punto morado del brazo (ver PlayerArm._process).
@export var marker_height := 1.6

@export_group("Presentacion")
## Energia de emision del cuerpo con el jugador FUERA del area.
@export var glow_min_energy := 0.6
## Energia de emision del cuerpo con el jugador encima. Entre los dos extremos interpola por
## distancia dentro del area: acercarse enciende el objeto, que es como se lee "esto se puede usar".
@export var glow_max_energy := 3.5
## Pico de emision del fogonazo al usarse, y cuanto tarda en volver al brillo normal.
@export var flash_energy := 9.0
@export var flash_duration := 0.25
## Alto del anillo que dibuja el area sobre el piso, en metros sobre el origen del objeto.
@export var ring_height := 0.05
## Grosor del anillo, en metros.
@export var ring_thickness := 0.12
## Opacidad del anillo con el jugador afuera / adentro del area.
@export var ring_min_alpha := 0.15
@export var ring_max_alpha := 0.75

const RING_SEGMENTS := 64

var _cooldown_until := -999.0
var _flash_until := -999.0
var _body_material: StandardMaterial3D
var _ring_material: StandardMaterial3D
## Dos anillos del MISMO radio: uno acostado sobre el piso y otro parado. El area es una esfera, y
## con el anillo horizontal solo no habia forma de leer cuanto sube ni cuanto baja.
var _rings: Array[MeshInstance3D] = []
var _light: OmniLight3D
var _player_capsule_node: CollisionShape3D

@onready var _body: MeshInstance3D = $Body

func _ready() -> void:
	_paint_body()
	_rebuild_area_ring()
	if Engine.is_editor_hint():
		return
	_setup_light()
	add_to_group("arm_interactable")  # PlayerArm me encuentra por aca

## Punto morado del brazo sobre este objeto.
func marker_position() -> Vector3:
	return global_position + Vector3.UP * marker_height

## Donde nace el VFX del brazo al usarlo: el centro visible del cuerpo, no el pie del objeto.
func activation_point() -> Vector3:
	if _body == null:
		return global_position
	var aabb := _body.global_transform * _body.get_aabb()
	return aabb.get_center()

## True si el brazo puede usar este objeto AHORA desde `from` (visible, dentro del area y sin
## cooldown). Lo invisible no existe para el brazo: si no se ve, no se marca ni se puede usar. Es lo
## que le permite a un dueño (la MovingPlatform con su interruptor pegado) apagar un interactuable
## entero con solo esconderlo.
func can_interact(from: Vector3) -> bool:
	if not is_visible_in_tree() or World.now() < _cooldown_until:
		return false
	return body_distance(from) <= interaction_radius

## Distancia del objeto al CUERPO del jugador (su capsula), no al punto de sus pies: alcanza con que
## la capsula TOQUE el area. Con el punto pelado, un objeto colgado a la altura del pecho pedia meter
## al jugador entero adentro de la esfera antes de responder.
## ponytail: la capsula sale del CollisionShape3D del player; si no es una capsula, cae al punto de
## siempre y el area vuelve a comportarse como antes.
func body_distance(from: Vector3) -> float:
	var shape := _player_capsule()
	if shape == null:
		return global_position.distance_to(from)
	var capsule := shape.shape as CapsuleShape3D
	var half := maxf(0.0, capsule.height * 0.5 - capsule.radius)
	var center := shape.global_position
	var closest := Geometry3D.get_closest_point_to_segment(global_position,
			center - Vector3.UP * half, center + Vector3.UP * half)
	return maxf(0.0, global_position.distance_to(closest) - capsule.radius)

func _player_capsule() -> CollisionShape3D:
	if is_instance_valid(_player_capsule_node):
		return _player_capsule_node
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return null
	var shape := player.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape == null or not shape.shape is CapsuleShape3D:
		return null
	_player_capsule_node = shape
	return shape

## Usa el objeto. Devuelve false si estaba en cooldown (el apreton se pierde, como en TraversalBlock).
## El efecto real lo decide quien escuche `interacted`; aca solo vive el feedback propio del objeto.
func interact(by: Node) -> bool:
	if World.now() < _cooldown_until:
		return false
	_cooldown_until = World.now() + interaction_cooldown
	_flash_until = World.now() + flash_duration
	interacted.emit(by)
	return true

func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_update_glow()

## Fucsia del proyecto (World.COLOR_ARM_INTERACT). El albedo va oscurecido y el encendido lo lleva
## la emision, igual que los gajos del bloque de traversal: de lejos el objeto se lee apagado.
func _paint_body() -> void:
	if _body == null:
		return
	_body_material = StandardMaterial3D.new()
	_body_material.albedo_color = World.COLOR_ARM_INTERACT.darkened(0.6)
	_body_material.emission_enabled = true
	_body_material.emission = World.COLOR_ARM_INTERACT_EMISSION
	_body_material.emission_energy_multiplier = glow_min_energy
	_body.set_surface_override_material(0, _body_material)

func _setup_light() -> void:
	_light = OmniLight3D.new()
	_light.position = Vector3.UP * marker_height * 0.5
	_light.light_color = World.COLOR_ARM_INTERACT_EMISSION
	_light.shadow_enabled = false
	_light.omni_range = 6.0
	add_child(_light)

## Los dos anillos del area, del mismo radio: uno ACOSTADO sobre el piso (cuanto alcanza a lo ancho)
## y otro PARADO (cuanto sube y cuanto baja). El area es una esfera; con el horizontal solo no habia
## forma de leer el alcance vertical. Se reconstruyen al cambiar el radio, tambien en el editor.
func _rebuild_area_ring() -> void:
	for ring in _rings:
		ring.queue_free()
	_rings.clear()
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(0.01, interaction_radius - ring_thickness)
	mesh.outer_radius = maxf(0.02, interaction_radius)
	mesh.rings = RING_SEGMENTS
	mesh.ring_segments = 6
	_ring_material = StandardMaterial3D.new()
	_ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_material.albedo_color = Color(World.COLOR_ARM_INTERACT, ring_min_alpha)
	_ring_material.emission_enabled = true
	_ring_material.emission = World.COLOR_ARM_INTERACT_EMISSION
	_ring_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	# El horizontal se apoya en el piso (ring_height sobre el origen); el vertical va centrado en el
	# objeto, que es el centro real de la esfera de alcance.
	_rings.append(_make_ring(mesh, Vector3(0.0, ring_height, 0.0), Vector3.ZERO))
	_rings.append(_make_ring(mesh, Vector3.ZERO, Vector3(90.0, 0.0, 0.0)))

func _make_ring(mesh: Mesh, offset: Vector3, rotation_deg: Vector3) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.mesh = mesh
	ring.position = offset
	ring.rotation_degrees = rotation_deg
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.set_surface_override_material(0, _ring_material)
	add_child(ring)
	return ring

## El objeto se enciende con la cercania del jugador DENTRO de su area (0 justo en el borde, 1
## encima) y se apaga del todo mientras esta en cooldown, igual que el bloque de traversal.
func _update_glow() -> void:
	var in_cooldown := World.now() < _cooldown_until
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var proximity := 0.0
	if player != null and interaction_radius > 0.0:
		# La misma distancia que decide el alcance, para que el brillo no prometa antes ni despues.
		proximity = clampf(1.0 - body_distance(player.global_position) / interaction_radius, 0.0, 1.0)
	var energy := lerpf(glow_min_energy, glow_max_energy, proximity)
	if World.now() < _flash_until:
		energy = flash_energy
	elif in_cooldown:
		energy = 0.0
	if _body_material != null:
		_body_material.emission_energy_multiplier = energy
	if _light != null:
		_light.light_energy = 0.0 if in_cooldown else lerpf(0.0, 2.0, proximity)
	if _ring_material != null:
		var alpha := 0.0 if in_cooldown else lerpf(ring_min_alpha, ring_max_alpha, proximity)
		_ring_material.albedo_color = Color(World.COLOR_ARM_INTERACT, alpha)

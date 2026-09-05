@tool
class_name ArmInteractable extends Node3D
## Objeto que se usa con el Brazo (ver obsidian/Gameplay/Brazo). No es un bloque de traversal: no
## teletransporta al jugador ni lo empuja — el brazo tira la cuerda y el objeto se activa cuando la
## punta llega.
##
## EL ALCANCE NO ES SUYO: lo pone el lock-on del Brazo, el mismo cono y rango que los filos
## (`ledge_lock_*`), y lo resuelve `PlayerArm._nearest_interactable`. El objeto solo dice si esta
## disponible —visible y sin cooldown—; donde y hacia donde hay que estar para usarlo es del brazo.
## Antes cada instancia declaraba su propia esfera de 1 a 20 m y por eso se usaba mires donde mires;
## ahora hay que apuntarle, y un interactuable siempre le gana al filo que tenga detras.
##
## Que HACE la interaccion no lo decide este nodo: emite `interacted(by)` y quien escuche (puerta,
## palanca, plataforma, ascensor...) hace lo suyo. Esta primera pasada es el objeto de prueba: el
## bloque fucsia que solo hace el fogonazo de su propia activacion.
##
## @tool para que el cuerpo se vea pintado en el viewport del editor; el gameplay corre normal (ver
## la guarda `Engine.is_editor_hint()`).

## Alguien uso el brazo sobre este objeto. `by` es el Player que lo activo.
signal interacted(by: Node)

## Segundos entre dos usos de ESTE objeto. Un tap durante el cooldown no hace nada (y el objeto se
## apaga mientras dura, igual que el bloque de traversal en `hit_cooldown`).
@export var interaction_cooldown := 0.6
@export_group("Marcador")
## DONDE sale el circulo del brazo, en metros desde el origen del objeto. Se pone por instancia, en
## la escena de cada uno: el circulo tiene que caer donde el jugador lee que se engancha, y eso no
## es lo mismo en un interruptor de pared que en uno tirado en el piso.
##
## Es tambien el punto contra el que el lock-on mide el cono y el rango (ver
## PlayerArm._nearest_interactable): donde sale el circulo es a lo que le apuntas, no dos cosas
## distintas.
##
## El offset es de MUNDO y no local a proposito: media docena de estos nodos estan rotados 90 grados
## en la escena (el grab point mira hacia afuera de su pared), asi que un offset local mandaria el
## circulo de costado en vez de arriba. Y es la altura sobre el objeto, que es lo que se quiere
## ajustar, lo unico que sale mal si el nodo esta girado.
@export var marker_offset := Vector3(0.0, 1.6, 0.0)
## Cuanto se agranda o achica el circulo en ESTE objeto. Multiplica al tamaño que ya trae el brazo
## para los interactuables (`ledge_marker_interactable_scale`), asi que 1 deja el de siempre.
@export_range(0.1, 6.0, 0.1) var marker_scale := 1.0

@export_group("Presentacion")
## Energia de emision del cuerpo SIN estar marcado por el brazo.
@export var glow_min_energy := 0.6
## Energia de emision del cuerpo MARCADO. Ya no interpola por distancia: con el alcance puesto en un
## cono, estar cerca no quiere decir nada — lo que hay que leer es "el brazo esta apuntando a esto".
@export var glow_max_energy := 3.5
## Pico de emision del fogonazo al usarse, y cuanto tarda en volver al brillo normal.
@export var flash_energy := 9.0
@export var flash_duration := 0.25

var _cooldown_until := -999.0
var _flash_until := -999.0
## Lo pone PlayerArm cada frame: este es el objeto que el lock-on tiene marcado.
var _marked := false
var _body_material: StandardMaterial3D
var _light: OmniLight3D
var _player_capsule_node: CollisionShape3D

@onready var _body: MeshInstance3D = $Body

func _ready() -> void:
	_paint_body()
	if Engine.is_editor_hint():
		return
	_setup_light()
	add_to_group("arm_interactable")  # PlayerArm me encuentra por aca

## Donde sale el circulo del brazo sobre este objeto. El objeto se lleva su marcador a donde vaya
## (una plataforma movil incluida) porque parte de `global_position`, pero sin heredarle la rotacion.
func marker_position() -> Vector3:
	return global_position + marker_offset

## Donde nace el VFX del brazo al usarlo: el centro visible del cuerpo, no el pie del objeto.
func activation_point() -> Vector3:
	if _body == null:
		return global_position
	var aabb := _body.global_transform * _body.get_aabb()
	return aabb.get_center()

## True si el brazo puede usar este objeto AHORA: visible y sin cooldown. El alcance NO se pregunta
## aca — es del lock-on del brazo (ver PlayerArm._nearest_interactable). Lo invisible no existe para
## el brazo: es lo que le permite a un dueño (la MovingPlatform con su interruptor pegado) apagar un
## interactuable entero con solo esconderlo.
func can_interact() -> bool:
	return is_visible_in_tree() and World.now() >= _cooldown_until

## El alcance de este objeto lo pone el LOCK-ON del brazo: cono de mira y rango, los mismos que los
## filos. Un objeto con alcance PROPIO —la esquina, cuyo alcance son sus cajas de entrada— devuelve
## false y se ofrece con solo decir que si en `can_interact`, sin pedir que le apuntes.
func uses_arm_lock_on() -> bool:
	return true

## Lo llama PlayerArm con el objeto que el lock-on tiene marcado este frame.
func set_marked(marked: bool) -> void:
	_marked = marked

## La capsula del jugador. La usa la esquina para medir sus cajas de entrada contra el cuerpo y no
## contra el punto de los pies.
## ponytail: si no es una capsula devuelve null y quien la pida cae a su propio fallback.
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
	_light.position = Vector3.UP * marker_offset.y * 0.5
	_light.light_color = World.COLOR_ARM_INTERACT_EMISSION
	_light.shadow_enabled = false
	_light.omni_range = 6.0
	add_child(_light)

## El objeto se enciende cuando el brazo lo tiene MARCADO y se apaga del todo en cooldown, igual que
## el bloque de traversal. Antes era un gradiente por cercania; con el alcance en un cono la
## distancia dejo de significar nada, y lo unico que vale la pena leer es si te responde o no.
func _update_glow() -> void:
	var in_cooldown := World.now() < _cooldown_until
	var energy := glow_max_energy if _marked else glow_min_energy
	if World.now() < _flash_until:
		energy = flash_energy
	elif in_cooldown:
		energy = 0.0
	if _body_material != null:
		_body_material.emission_energy_multiplier = energy
	if _light != null:
		_light.light_energy = 0.0 if in_cooldown or not _marked else 2.0

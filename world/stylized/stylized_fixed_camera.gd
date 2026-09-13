class_name StylizedFixedCamera extends Camera3D
## Camara fija de esquina, el reverso del CameraRig: aca el jugador NO controla la camara.
##
## Va PLANTADA ADENTRO del cuarto, en una esquina alta contra el muro, mirando al centro. No mira
## desde afuera por encima de los muros: eso obligaba a esconder medio edificio para ver algo, y con
## una nave alta el encuadre quedaba a kilometros. Desde adentro no hay nada que esconder — todo lo
## que tapa queda a la espalda de la camara — y la altura del cuarto se lee, que es lo que la hace
## sentir una nave y no una caja.
##
## El angulo se calcula UNA vez en _ready a partir de `view_offset` y no se vuelve a tocar nunca: la
## camara solo se traslada. Es a proposito y no una simplificacion — si la base rotara, la direccion
## de las teclas (que sale de la camara, ver PlayerLocomotion.camera_relative) cambiaria sola, y
## adentro de un cuarto cerrado eso se siente como un resbalon.
##
## No se prende ni se apaga sola: quien decide cuando manda esta camara y cuando el rig de afuera es
## StylizedCameraSwitch.

## A quien encuadrar cuando esta afuera. Vacio = el primero del grupo "player".
@export_node_path("Node3D") var target_path: NodePath
## El cuarto. Su origen es el punto que mira la camara mientras el jugador esta adentro.
@export_node_path("Node3D") var anchor_path: NodePath
## Corrimiento del ancla respecto del origen del cuarto. Subirlo en Y levanta el encuadre.
@export var anchor_offset: Vector3 = Vector3(0.0, 1.0, 0.0)
## Posicion de la camara RESPECTO del ancla. Define el angulo fijo de toda la escena. El default es
## la esquina +X/+Z pegada al muro y cerca del techo: adentro, no afuera.
@export var view_offset: Vector3 = Vector3(7.0, 8.0, 7.0):
	set(value):
		view_offset = value
		if is_node_ready():
			_aim()
## Medias medidas de la zona "adentro", en metros, medidas desde el ancla. Adentro de esta caja la
## camara no se mueve. Conviene un poco mas grande que el cuarto para que no salte en la puerta.
@export var inside_extent: Vector2 = Vector2(9.0, 9.0)
## Que la camara siga al jugador cuando se aleja mas de `inside_extent`. Apagado por default: con
## StylizedCameraSwitch, afuera del cuarto esta camara ya no manda, asi que no tiene a quien seguir.
## Sirve para cuartos mas grandes que lo que entra en un encuadre.
@export var follow_outside: bool = false
## Con cuanta pereza persigue el punto mirado (1/s). Bajo = arrastre largo y visible.
@export_range(0.5, 20.0, 0.1) var follow_speed: float = 3.5

var _target: Node3D = null
var _anchor: Node3D = null
## La base se calcula una vez y se reusa: la camara se traslada, nunca rota.
var _fixed_basis: Basis = Basis.IDENTITY
var _focus: Vector3 = Vector3.ZERO

func _ready() -> void:
	_anchor = get_node_or_null(anchor_path) as Node3D
	_focus = _anchor_point()
	_aim()
	global_position = _focus + view_offset

## Fija el angulo de una vez por todas mirando al ancla desde el offset.
func _aim() -> void:
	var from: Vector3 = _focus + view_offset
	_fixed_basis = Transform3D.IDENTITY.looking_at(_focus - from, Vector3.UP).basis
	global_basis = _fixed_basis

func _anchor_point() -> Vector3:
	if is_instance_valid(_anchor):
		return _anchor.global_position + anchor_offset
	return anchor_offset

func _resolve_target() -> void:
	if is_instance_valid(_target):
		return
	if not target_path.is_empty():
		_target = get_node_or_null(target_path) as Node3D
	if _target == null:
		_target = get_tree().get_first_node_in_group("player") as Node3D

func _process(delta: float) -> void:
	_resolve_target()
	var anchor: Vector3 = _anchor_point()
	var wanted: Vector3 = anchor
	if follow_outside and is_instance_valid(_target):
		var offset: Vector3 = _target.global_position - anchor
		# "Adentro" se mide en XZ nada mas: saltar dentro del cuarto no tiene por que mover la camara.
		if absf(offset.x) > inside_extent.x or absf(offset.z) > inside_extent.y:
			wanted = _target.global_position + Vector3.UP * anchor_offset.y
	_focus = _focus.lerp(wanted, clampf(follow_speed * delta, 0.0, 1.0))
	global_position = _focus + view_offset
	global_basis = _fixed_basis

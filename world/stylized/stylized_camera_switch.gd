class_name StylizedCameraSwitch extends Node
## Cambia de camara al entrar y salir del cuarto: afuera manda el CameraRig de siempre (el que el
## jugador rota con el stick), adentro manda la camara fija de esquina.
##
## Quien decide es el CUARTO (`StylizedRoom.is_inside`), no una caja propia: si cada uno midiera lo
## suyo, en el vano de la puerta uno cambiaria un frame antes que el otro.
##
## Cambiar de camara son TRES cosas, no una, y por eso esto es un nodo y no una linea:
##
## 1. Quien dibuja. Con el pixelado prendido la camara de gameplay no es la `current` — la que
##    dibuja es la del SubViewport, que copia a la fuente. Asi que cambiar de camara es cambiarle
##    la FUENTE al viewport (`PixelArtViewport.set_source_camera`), no tocar `current`.
## 2. Hacia donde caminan las teclas. El Player lee su camara UNA vez en su _ready
##    (`locomotion.setup`), asi que hay que volver a pasarsela: si no, adentro seguirias caminando
##    respecto de la camara de afuera, que es exactamente la sensacion de resbalon que se quiere
##    evitar.
## 3. El agujero de oclusion. CameraOcclusionFade recorta un tubo entre el rig y el jugador; con la
##    camara fija adentro ese tubo atravesaria los muros del fondo y les abriria un boquete. Se
##    apaga soltandole el `target` al rig, que es lo que el propio nodo mira para desactivarse.

## El cuarto que manda. Sin el, esto no hace nada.
@export_node_path("Node3D") var room_path: NodePath = ^"../House"
## La camara normal, la del rig. Es la que vale mientras el jugador esta afuera.
@export_node_path("Camera3D") var outside_camera_path: NodePath = ^"../CameraRig/Camera3D"
## La camara fija de adentro.
@export_node_path("Camera3D") var inside_camera_path: NodePath = ^"../FixedCamera"
@export_node_path("SubViewport") var pixel_art_path: NodePath = ^"../PixelArtViewport"
## Apagado, la camara no cambia nunca y siempre manda la de afuera. Para comparar.
@export var enabled: bool = true

var _room: Node3D = null
var _outside: Camera3D = null
var _inside: Camera3D = null
var _pixel_art: PixelArtViewport = null
var _rig: CameraRig = null
var _rig_target: Node3D = null
var _player: Node3D = null
## null = todavia no se aplico ninguna; asi el primer frame siempre empuja, aunque arranque afuera.
var _is_inside: Variant = null

func _ready() -> void:
	_room = get_node_or_null(room_path) as Node3D
	_outside = get_node_or_null(outside_camera_path) as Camera3D
	_inside = get_node_or_null(inside_camera_path) as Camera3D
	_pixel_art = get_node_or_null(pixel_art_path) as PixelArtViewport
	if _outside != null:
		_rig = _outside.get_parent() as CameraRig
		if _rig != null:
			_rig_target = _rig.target
	# Diferido: el Player resuelve su camara en SU _ready y no hay orden garantizado entre nodos
	# hermanos. Pisarlo antes de que la lea no serviria de nada.
	_apply.call_deferred(false)

func _process(_delta: float) -> void:
	if not enabled or _room == null:
		return
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	var inside: bool = bool(_room.call(&"is_inside", _player.global_position))
	if _is_inside == null or bool(_is_inside) != inside:
		_apply(inside)

func _apply(inside: bool) -> void:
	_is_inside = inside
	var camera: Camera3D = _inside if inside else _outside
	if camera == null:
		return
	if _pixel_art != null:
		_pixel_art.set_source_camera(camera)
	else:
		camera.current = true
	# El rig se queda sin objetivo mientras no se usa: eso apaga solo al CameraOcclusionFade, que es
	# quien mira ese campo. Al volver afuera se lo devolvemos ya plantado sobre el jugador, asi la
	# camara no tiene que venir corriendo desde donde la dejamos.
	if _rig != null:
		if inside:
			_rig.target = null
		else:
			if _rig_target != null and is_instance_valid(_player):
				_rig.global_position = _player.global_position
			_rig.target = _rig_target
	_retarget_player(camera)

## El Player guarda su camara en el setup y no vuelve a preguntar. Sin esto, el marco de control
## sigue siendo el de la camara vieja despues del cambio.
func _retarget_player(camera: Camera3D) -> void:
	if not is_instance_valid(_player):
		return
	var locomotion: Node = _player.get(&"locomotion") as Node
	if locomotion != null:
		locomotion.call(&"setup", _player, camera)
	var lock_on: Node = _player.get(&"lock_on") as Node
	if lock_on != null:
		lock_on.call(&"setup", _player, camera)

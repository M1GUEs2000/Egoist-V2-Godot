class_name PixelArtViewport extends SubViewport
## Renderiza el mismo World3D de la escena a baja resolución sin tomar control de la Camera3D
## original. El Player, LockOn y OcclusionFade conservan esa cámara como referencia; esta copia
## solo la sigue para producir la textura que se presenta en pantalla.

## Cámara real del CameraRig que sigue usando el gameplay.
@export_node_path("Camera3D") var source_camera_path: NodePath
## Cada píxel del render interno ocupa esta cantidad de píxeles de pantalla en la resolución base.
## El setter re-dimensiona el render target en el acto: sin él el valor solo se leía en `_ready` y
## al cambiar el tamaño de la ventana, así que moverlo con el juego corriendo no hacía nada.
@export_range(1.0, 4.0, 0.5) var pixel_scale: float = 2.0:
	set(value):
		pixel_scale = value
		if is_node_ready():
			_resize_render_target()
## Apagado, el mundo vuelve a dibujarlo la cámara de gameplay a resolución completa y este viewport
## deja de renderizar. OJO: el toon está tuneado CONTRA esta resolución baja — `light_dither_pixel_size`
## y el halftone razonan en píxeles reales del render target, así que sin el pixelado el grano se
## calcula sobre cuatro veces más píxeles y casi desaparece. Sirve para mirar geometría y luces, no
## para juzgar el look.
@export var enabled: bool = true:
	set(value):
		enabled = value
		if is_node_ready():
			_apply_enabled()
## CanvasLayer que presenta este viewport en pantalla; se esconde junto con el pixelado. El default
## cubre las siete escenas que ya usan el componente, donde el canvas es hermano y se llama así.
@export_node_path("CanvasLayer") var output_path: NodePath = ^"../PixelArtCanvas"

var _source_camera: Camera3D
var _output: CanvasLayer
@onready var _render_camera: Camera3D = $Camera3D

func _ready() -> void:
	add_to_group("camera_output")  # debe copiar el CameraRig incluso durante freezes de gameplay
	_source_camera = get_node_or_null(source_camera_path) as Camera3D
	if _source_camera == null:
		push_error("PixelArtViewport: source_camera_path no resuelve una Camera3D")
		return
	# El viewport raiz puede quedar sin camara activa cuando dibuja el SubViewport.
	# Terrain3D sigue la camara fuente para mantener actualizada su colision alrededor del jugador.
	if owner != null:
		for node: Node in owner.find_children("*", "Terrain3D", true, false):
			var terrain := node as Terrain3D
			terrain.set_camera(_source_camera)
	_output = get_node_or_null(output_path) as CanvasLayer
	get_tree().root.size_changed.connect(_resize_render_target)
	_resize_render_target()
	_apply_enabled()

func _process(_delta: float) -> void:
	if enabled:
		_sync_camera()

## Prende o apaga el camino del pixelado completo: quién se queda con la cámara, si el viewport
## dibuja y si su salida se ve. Vive aparte de `_ready` para que el setter de `enabled` pueda
## llamarlo y el toggle funcione también con el juego corriendo, desde el inspector remoto.
func _apply_enabled() -> void:
	if _source_camera == null:
		return
	# La camara fuente SIEMPRE queda `current` en su viewport: rain, wind lines, dash smoke y casi
	# todos los VFX la buscan con `get_viewport().get_camera_3d()` y con null no se dibujan. Lo que se
	# apaga con el pixelado es el 3D de ESE viewport (`disable_3d`): sin eso dibujaba el mundo entero
	# a resolucion completa debajo del pixelado — doble render, ~5 ms de GPU por frame. El HUD (2D)
	# sigue por encima del TextureRect.
	_source_camera.current = true
	_source_camera.get_viewport().disable_3d = enabled
	_render_camera.current = enabled
	render_target_update_mode = UPDATE_ALWAYS if enabled else UPDATE_DISABLED
	if _output != null:
		_output.visible = enabled
	if enabled:
		_sync_camera()

## Cambia la camara fuente con el juego corriendo. Existe para las escenas que tienen mas de una
## camara de gameplay y alternan entre ellas (ver StylizedCameraSwitch): `source_camera_path` sola
## no alcanza porque se resuelve una vez en _ready.
##
## La que sale pierde el `current` y la que entra queda como fuente; quien dibuja de verdad sigue
## siendo la camara interna del viewport, que ahora copia a la nueva.
func set_source_camera(camera: Camera3D) -> void:
	if camera == null or camera == _source_camera:
		return
	if _source_camera != null:
		_source_camera.current = false
	_source_camera = camera
	source_camera_path = get_path_to(camera)
	_apply_enabled()

func _resize_render_target() -> void:
	var window_size := get_tree().root.get_visible_rect().size
	var scale := maxf(pixel_scale, 1.0)
	size = Vector2i(
		maxi(1, floori(window_size.x / scale)),
		maxi(1, floori(window_size.y / scale))
	)

func _sync_camera() -> void:
	if _source_camera == null or _render_camera == null:
		return
	_render_camera.global_transform = _source_camera.global_transform
	_render_camera.projection = _source_camera.projection
	_render_camera.fov = _source_camera.fov
	_render_camera.size = _source_camera.size
	_render_camera.near = _source_camera.near
	_render_camera.far = _source_camera.far
	_render_camera.keep_aspect = _source_camera.keep_aspect
	_render_camera.frustum_offset = _source_camera.frustum_offset
	_render_camera.h_offset = _source_camera.h_offset
	_render_camera.v_offset = _source_camera.v_offset
	_render_camera.cull_mask = _source_camera.cull_mask
	_render_camera.environment = _source_camera.environment
	_render_camera.attributes = _source_camera.attributes

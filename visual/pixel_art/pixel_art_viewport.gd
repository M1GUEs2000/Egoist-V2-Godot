class_name PixelArtViewport extends SubViewport
## Renderiza el mismo World3D de la escena a baja resolución sin tomar control de la Camera3D
## original. El Player, LockOn y OcclusionFade conservan esa cámara como referencia; esta copia
## solo la sigue para producir la textura que se presenta en pantalla.

## Cámara real del CameraRig que sigue usando el gameplay.
@export_node_path("Camera3D") var source_camera_path: NodePath
## Cada píxel del render interno ocupa esta cantidad de píxeles de pantalla en la resolución base.
@export_range(1, 4, 1) var pixel_scale := 2

var _source_camera: Camera3D
@onready var _render_camera: Camera3D = $Camera3D

func _ready() -> void:
	add_to_group("camera_output")  # debe copiar el CameraRig incluso durante freezes de gameplay
	_source_camera = get_node_or_null(source_camera_path) as Camera3D
	if _source_camera == null:
		push_error("PixelArtViewport: source_camera_path no resuelve una Camera3D")
		return
	# El viewport raíz deja de dibujar el mundo; su HUD se mantiene por encima del TextureRect.
	_source_camera.current = false
	_render_camera.current = true
	get_tree().root.size_changed.connect(_resize_render_target)
	_resize_render_target()
	_sync_camera()

func _process(_delta: float) -> void:
	_sync_camera()

func _resize_render_target() -> void:
	var window_size := get_tree().root.get_visible_rect().size
	var scale := maxi(pixel_scale, 1)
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

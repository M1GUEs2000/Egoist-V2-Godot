class_name CameraOcclusionFade extends Node
## Abre un agujero en la geometria que se mete entre la camara y el jugador: raycast camara ->
## jugador cada frame de fisica y, si algo estorba, se recorta el TUBO que los une (ver
## `visual/camera_occlusion.gdshaderinc`) en vez de desvanecer el objeto completo.
##
## El recorte lo hace el shader por pixel; este nodo solo decide cuando encenderlo y le pasa la
## geometria del tubo por globals. Por eso funciona igual en un GridMap que en una pared suelta:
## no necesita encontrar el MeshInstance3D ocluyente. La version anterior si lo necesitaba —
## duplicaba su material en transparente — y en un GridMap no habia ninguno que encontrar, asi que
## un nivel armado con tiles nunca se desvanecia.
##
## Solo recorta la geometria que usa `pixel_toon.gdshader` o `world_burn.gdshader` (todo el greybox
## V3 y los GridMap). Lo que quede con StandardMaterial3D no se agujerea: hay que pasarlo a
## pixel_toon, que es la direccion del proyecto igual.

## Opacidad que le queda al centro del agujero (0 = se recorta entero, 1 = no se recorta nada).
## El borde no es un corte limpio: se deshilacha con el mismo dither Bayer que la luz pixel art.
@export_range(0.0, 1.0, 0.01) var fade_alpha := 0.0
## El tubo apunta a esta altura sobre el pivote del jugador (centro de masa).
@export var target_height_offset := 1.0
## Radio del agujero en metros, medido a la altura del jugador.
@export_range(0.2, 8.0, 0.1) var hole_radius := 2.0
## Cuanto del radio se va en el borde tramado. 0 = corte duro; 1 = degrade desde el centro.
@export_range(0.0, 1.0, 0.05) var hole_softness := 0.45
## Metros antes del jugador en los que el tubo se cierra en punta, para no comerse el piso donde
## esta parado (el eje del tubo le pasa a la altura del pecho, muy cerca del suelo a sus pies).
@export_range(0.0, 6.0, 0.1) var hole_taper := 2.0
## Velocidad con que el agujero abre y cierra (1/s). Bajo = transicion lenta y visible.
@export_range(1.0, 30.0, 0.5) var fade_speed := 12.0
## Tras dejar de tapar, espera esto (s) antes de empezar a cerrar: evita titileo cuando la camara
## queda justo en el borde de una pared.
@export var restore_delay := 0.2

var _rig: CameraRig
var _cam: Camera3D
var _strength := 0.0
var _last_occluding := -1000.0

func _ready() -> void:
	_rig = get_parent() as CameraRig
	if _rig != null:
		for child in _rig.get_children():
			if child is Camera3D:
				_cam = child
				break
	_push_globals(Vector3.ZERO, Vector3.ZERO)

func _physics_process(delta: float) -> void:
	if _rig == null or _cam == null or _rig.target == null:
		_strength = 0.0
		_push_globals(Vector3.ZERO, Vector3.ZERO)
		return
	var from := _cam.global_position
	var to: Vector3 = _rig.target.global_position + Vector3.UP * target_height_offset
	if _is_occluded(from, to):
		_last_occluding = World.real_now()
	# Gracia antes de cerrar: en el borde de la pared el rayo entra y sale frame a frame, y sin esta
	# espera el agujero parpadea.
	var wants_hole := World.real_now() - _last_occluding < restore_delay
	_strength = move_toward(_strength, 1.0 if wants_hole else 0.0,
			fade_speed * World.unscaled_delta(delta))
	_push_globals(from, to)

func _is_occluded(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, World.LAYER_WORLD | World.LAYER_OCCLUDER)
	# Si la camara queda DENTRO del muro, el rayo nace adentro del colisionador: sin esto no lo
	# reporta y el agujero titila segun el vaiven del follow.
	query.hit_from_inside = true
	return not _cam.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _push_globals(from: Vector3, to: Vector3) -> void:
	RenderingServer.global_shader_parameter_set(&"occlusion_camera", from)
	RenderingServer.global_shader_parameter_set(&"occlusion_target", to)
	RenderingServer.global_shader_parameter_set(&"occlusion_radius", hole_radius)
	RenderingServer.global_shader_parameter_set(&"occlusion_softness", hole_softness)
	RenderingServer.global_shader_parameter_set(&"occlusion_taper", hole_taper)
	RenderingServer.global_shader_parameter_set(&"occlusion_strength", _strength * (1.0 - fade_alpha))

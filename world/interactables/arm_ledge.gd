@tool
class_name ArmLedge extends Node3D
## Tramo de borde agarrable por el Brazo. El eje X local define el recorrido y -Z local apunta
## hacia afuera de la pared. El nodo solo describe geometria semantica: PlayerArm decide si esta
## dentro del cono/rango y PlayerArmGrab gobierna el movimiento.

## Largo util del recorrido, en metros del mundo.
@export_range(0.5, 30.0, 0.1) var ledge_length := 4.0:
	set(value):
		ledge_length = maxf(0.5, value)
		_update_preview()
## Metros por debajo del borde donde quedan los pies al colgarse.
@export_range(0.1, 3.0, 0.05) var hang_drop := 1.1
## Separacion hacia afuera de la pared para que la capsula no quede metida en la geometria.
@export_range(0.0, 2.0, 0.05) var hang_wall_clearance := 0.45
## Separacion del circulo respecto de la pared para evitar z-fighting sin verlo a traves del mundo.
@export_range(0.01, 0.5, 0.01) var marker_outward_offset := 0.12
## Velocidad lateral sobre el borde, en metros por segundo.
@export_range(0.1, 20.0, 0.1) var traverse_speed := 4.0
## Duracion del viaje inicial hasta el punto de agarre.
@export_range(0.01, 1.0, 0.01) var snap_duration := 0.12
## Distancia a cualquiera de los extremos que cuenta como final del recorrido.
@export_range(0.05, 2.0, 0.05) var end_margin := 0.25
## Cuanto debe apuntar el stick hacia la pared para que salto trepe en un extremo.
@export_range(0.0, 1.0, 0.05) var climb_input_threshold := 0.35
## Destino local de la trepada desde el borde: X recorre, Y sube y Z entra a la plataforma.
@export var climb_offset := Vector3(0.0, 0.15, 0.85)
## Duracion de la trepada corta desde el cuelgue hasta arriba.
@export_range(0.05, 1.0, 0.01) var climb_duration := 0.22

@onready var _preview: MeshInstance3D = get_node_or_null("Preview") as MeshInstance3D

func _ready() -> void:
	add_to_group("arm_ledge")
	_update_preview()
	if _preview != null:
		_preview.visible = Engine.is_editor_hint()

func tangent() -> Vector3:
	return global_basis.x.normalized()

func outward() -> Vector3:
	return -global_basis.z.normalized()

func inward() -> Vector3:
	return -outward()

func closest_progress(from: Vector3) -> float:
	return clampf((from - global_position).dot(tangent()), -_half_length(), _half_length())

func anchor_at(progress: float) -> Vector3:
	return global_position + tangent() * clampf(progress, -_half_length(), _half_length())

func closest_anchor(from: Vector3) -> Vector3:
	return anchor_at(closest_progress(from))

func hang_position(progress: float) -> Vector3:
	return anchor_at(progress) + outward() * hang_wall_clearance + Vector3.DOWN * hang_drop

func marker_position(from: Vector3) -> Vector3:
	return closest_anchor(from) + outward() * marker_outward_offset + Vector3.UP * 0.08

func climb_position(progress: float) -> Vector3:
	var offset := tangent() * climb_offset.x + global_basis.y.normalized() * climb_offset.y
	offset += inward() * climb_offset.z
	return anchor_at(progress) + offset

func is_at_end(progress: float) -> bool:
	return _half_length() - absf(progress) <= end_margin

func wants_climb(progress: float, aim: Vector3) -> bool:
	if not is_at_end(progress) or aim.length_squared() < 0.0001:
		return false
	var planar := Vector3(aim.x, 0.0, aim.z).normalized()
	return planar.dot(inward()) >= climb_input_threshold

func _half_length() -> float:
	return ledge_length * 0.5

func _update_preview() -> void:
	if not is_node_ready():
		return
	if _preview != null:
		_preview.scale = Vector3(ledge_length, 1.0, 1.0)

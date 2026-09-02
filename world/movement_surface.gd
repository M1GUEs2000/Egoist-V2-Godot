class_name MovementSurface
extends Node3D
## Marca una superficie de gameplay concreta. Va como hijo del collider y su posición es el centro
## de la cara superior: solo estas superficies ralentizan al jugador y ofrecen landing help.

@export_group("Movement")
## 0.5 equivale al 50% de la velocidad normal al estar apoyado en esta superficie.
@export_range(0.0, 1.0, 0.05) var move_speed_multiplier := 0.5

@export_group("Landing Help")
@export var landing_help_enabled := true
## Distancia horizontal desde la que puede atraer al jugador que está cayendo.
@export_range(0.0, 3.0, 0.05, "suffix:m") var landing_help_radius := 1.25
## Altura máxima por encima de la superficie donde se ofrece la ayuda.
@export_range(0.0, 8.0, 0.1, "suffix:m") var landing_help_height := 3.0
## Velocidad horizontal máxima que añade la asistencia hacia el centro.
@export_range(0.0, 10.0, 0.1, "suffix:m/s") var landing_help_max_speed := 3.0

func _ready() -> void:
	add_to_group("movement_surfaces")

func landing_help_velocity(player_position: Vector3, player_vertical_velocity: float) -> Vector3:
	if not landing_help_enabled or player_vertical_velocity >= 0.0:
		return Vector3.ZERO
	var height_above := player_position.y - global_position.y
	if height_above < 0.0 or height_above > landing_help_height:
		return Vector3.ZERO
	var toward_center := global_position - player_position
	toward_center.y = 0.0
	var distance := toward_center.length()
	if distance <= 0.001 or distance > landing_help_radius:
		return Vector3.ZERO
	return toward_center / distance * minf(landing_help_max_speed, distance * landing_help_max_speed)

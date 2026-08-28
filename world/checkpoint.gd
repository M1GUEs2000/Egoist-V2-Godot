@tool
class_name Checkpoint extends Area3D
## Area invisible que actualiza el punto de respawn del Player al atravesarla.

signal activated(player: Player)

@export_group("Area")
## Ancho del checkpoint sobre el eje X, en metros.
@export_range(0.5, 50.0, 0.25) var width := 4.0:
	set(value):
		width = maxf(0.5, value)
		_refresh_area()
## Largo del checkpoint sobre el eje Z, en metros.
@export_range(0.5, 50.0, 0.25) var length := 4.0:
	set(value):
		length = maxf(0.5, value)
		_refresh_area()
## Altura del checkpoint sobre el eje Y, en metros.
@export_range(0.5, 50.0, 0.25) var height := 10.0:
	set(value):
		height = maxf(0.5, value)
		_refresh_area()

@export_group("VFX")
@export var tuning: CheckpointTuning = preload("res://data/checkpoint_tuning.tres")

var _is_activated := false

@onready var _collision_shape: CollisionShape3D = $CollisionShape3D
@onready var _spawn_point: Marker3D = $SpawnPoint
@onready var _vfx_origin: Marker3D = $VfxOrigin
@onready var _editor_volume: MeshInstance3D = $EditorVolume

func _ready() -> void:
	_refresh_area()
	_editor_volume.visible = Engine.is_editor_hint()
	if Engine.is_editor_hint():
		return
	collision_layer = 0
	collision_mask = World.LAYER_PLAYER
	body_entered.connect(_on_body_entered)

func _refresh_area() -> void:
	var collision := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collision != null:
		var shape := collision.shape as BoxShape3D
		if shape != null:
			shape.size = Vector3(width, height, length)
		collision.position.y = height * 0.5
	var volume := get_node_or_null("EditorVolume") as MeshInstance3D
	if volume != null:
		var mesh := volume.mesh as BoxMesh
		if mesh != null:
			mesh.size = Vector3(width, height, length)
		volume.position.y = height * 0.5

func _on_body_entered(body: Node3D) -> void:
	if _is_activated:
		return
	var player := body as Player
	if player == null:
		return
	_is_activated = true
	player.set_respawn_transform(_spawn_point.global_transform)
	_spawn_activation_vfx()
	activated.emit(player)
	set_deferred(&"monitoring", false)

func _spawn_activation_vfx() -> void:
	if tuning == null or tuning.activate_vfx_scene == null:
		return
	var host := get_tree().current_scene
	if host == null:
		return
	VfxInjector.spawn_impact_recolored(tuning.activate_vfx_scene, host, _vfx_origin.global_position,
			tuning.activate_vfx_scale, tuning.activate_vfx_primary, tuning.activate_vfx_secondary,
			tuning.activate_vfx_emission)

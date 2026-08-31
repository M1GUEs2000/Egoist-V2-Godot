@tool
class_name RespawnZone extends Area3D
## Volumen de seguridad que devuelve al Player al ultimo checkpoint al tocarlo.

@export_group("Area")
## Ancho de la zona sobre el eje X, en metros.
@export_range(0.5, 500.0, 0.25) var width := 10.0:
	set(value):
		width = maxf(0.5, value)
		_refresh_area()
## Largo de la zona sobre el eje Z, en metros.
@export_range(0.5, 500.0, 0.25) var length := 10.0:
	set(value):
		length = maxf(0.5, value)
		_refresh_area()
## Altura de la zona sobre el eje Y, en metros.
@export_range(0.5, 500.0, 0.25) var height := 5.0:
	set(value):
		height = maxf(0.5, value)
		_refresh_area()

@onready var _collision_shape: CollisionShape3D = $CollisionShape3D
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
	var player := body as Player
	if player != null:
		player.return_to_spawn()

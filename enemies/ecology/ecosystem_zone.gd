class_name EcosystemZone
extends Area3D
## Zona aislada del ecosistema: los niveles 1-3 que nacen aca no salen nunca (lo hace cumplir
## GroundedEnemy, ver `clamp_inside`). Sus limites son el BoxShape3D del CollisionShape3D hijo; el
## borde visible lo arma la escena.

@export var zone_id: StringName

var _box: BoxShape3D
var _box_xform := Transform3D.IDENTITY

func _ready() -> void:
	add_to_group("ecosystem_zone")
	monitoring = false
	monitorable = false
	for child in get_children():
		var shape := child as CollisionShape3D
		if shape != null and shape.shape is BoxShape3D:
			_box = shape.shape
			_box_xform = shape.transform
			return

func contains(point: Vector3) -> bool:
	if _box == null:
		return true
	var local := _to_box(point)
	var half := _box.size * 0.5
	return absf(local.x) <= half.x and absf(local.z) <= half.z

## El punto mas cercano dentro de la zona, `margin` metros adentro del borde. Solo en el plano: la
## altura no se toca.
func clamp_inside(point: Vector3, margin := 0.0) -> Vector3:
	if _box == null:
		return point
	var local := _to_box(point)
	var half := _box.size * 0.5
	local.x = clampf(local.x, -half.x + margin, half.x - margin)
	local.z = clampf(local.z, -half.z + margin, half.z - margin)
	var clamped := global_transform * _box_xform * local
	clamped.y = point.y
	return clamped

func _to_box(point: Vector3) -> Vector3:
	return (global_transform * _box_xform).affine_inverse() * point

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

## `margin` > 0 achica la zona hacia adentro: el limite de aviso (ver GroundedEnemy
## `zone_return_margin`). Nunca la achica a menos que su centro.
func contains(point: Vector3, margin := 0.0) -> bool:
	if _box == null:
		return true
	var local := _to_box(point)
	var half := _box.size * 0.5
	return absf(local.x) <= maxf(0.0, half.x - margin) and absf(local.z) <= maxf(0.0, half.z - margin)

## El punto mas cercano dentro de la zona, `margin` metros adentro del borde. Solo en el plano: la
## altura no se toca.
func clamp_inside(point: Vector3, margin := 0.0) -> Vector3:
	if _box == null:
		return point
	var local := _to_box(point)
	var half := _box.size * 0.5
	var inset_x := maxf(0.0, half.x - margin)
	var inset_z := maxf(0.0, half.z - margin)
	local.x = clampf(local.x, -inset_x, inset_x)
	local.z = clampf(local.z, -inset_z, inset_z)
	var clamped := global_transform * _box_xform * local
	clamped.y = point.y
	return clamped

func _to_box(point: Vector3) -> Vector3:
	return (global_transform * _box_xform).affine_inverse() * point

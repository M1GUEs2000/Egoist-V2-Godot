class_name RopeGripHandIK extends SkeletonModifier3D
## Columpio al filo desde el wall slide (PlayerWallSlide.is_ledge_swinging): la mano IZQUIERDA agarra
## la cuerda del Brazo encima de lo que diga el clip del wall slide. En los demas cuelgues de la
## cuerda el clip (Hanging / Start_Swinging) ya tiene las manos arriba; este no, porque el columpio
## al filo se sigue viendo como wall slide.
##
## Mismo IK analitico de dos huesos que LedgeHangLimbIK (`solve_two_bone`): corre despues de la
## animacion, en el mismo esqueleto, y el codo dobla en el plano del clip. Entra y sale con fundido.
##
## Lo crea y lo alimenta PlayerAnimationController con el punto de la cuerda de este frame.

const LEFT_ARM := [&"upperarm_l", &"lowerarm_l", &"hand_l"]

## Tiempo (s) del fundido al agarrar y al soltar.
var blend_time := 0.12

var _has_target := false
var _target := Vector3.ZERO
var _weight := 0.0

## El punto de la cuerda donde cierra la mano, en mundo.
func set_target(world_point: Vector3) -> void:
	_has_target = true
	_target = world_point

func clear_target() -> void:
	_has_target = false

func _process_modification_with_delta(delta: float) -> void:
	var target_weight := 1.0 if _has_target else 0.0
	_weight = target_weight if blend_time <= 0.0 \
			else move_toward(_weight, target_weight, delta / blend_time)
	var skeleton := get_skeleton()
	if _weight <= 0.0 or skeleton == null:
		return
	var bone := skeleton.find_bone(LEFT_ARM[2])
	if bone < 0:
		return
	var hand := skeleton.get_bone_global_pose(bone).origin
	var target := skeleton.global_transform.affine_inverse() * _target
	LedgeHangLimbIK.solve_two_bone(skeleton, LEFT_ARM, hand.lerp(target, _weight))

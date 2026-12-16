class_name WeaponGripHandIK extends SkeletonModifier3D
## Mientras suena un clip de combate que anima el hueso del arma (`weapon_r`), la espada cuelga de ese
## hueso y la mano DERECHA la sigue a ella, como en el rig de Blender (`animaciones combos.blend`: la
## mano va por IK + Copy Rotation detras de `weapon_r_ik`). En los keys del clip mano y hueso ya
## coinciden; esto los mantiene juntos ENTRE keys, donde Godot interpola el brazo y el hueso suelto
## por separado y en los giros rapidos (130° en un frame) la mano se despegaba hasta 110° de la hoja.
##
## Mismo IK analitico de dos huesos que LedgeHangLimbIK (`solve_two_bone`), y despues la mano toma
## la rotacion del agarre. Entra y sale con fundido.
##
## Lo crea y lo prende PlayerAnimationController (`weapon_grip_hand_ik`).

const RIGHT_ARM := [&"upperarm_r", &"lowerarm_r", &"hand_r"]

## Hueso del que cuelga el arma durante el clip.
var weapon_bone: StringName = &"weapon_r"
## Pose de la mano en el espacio del hueso del arma: la que deja la hoja en la mano exactamente como
## el agarre de `hand_r` (la arma PlayerAnimationController con los dos agarres).
var hand_in_weapon := Transform3D.IDENTITY
## Tiempo (s) del fundido al entrar y salir.
var blend_time := 0.06

var _gripping := false
var _weight := 0.0

func set_gripping(gripping: bool) -> void:
	_gripping = gripping

func _process_modification_with_delta(delta: float) -> void:
	var target_weight := 1.0 if _gripping else 0.0
	_weight = target_weight if blend_time <= 0.0 \
			else move_toward(_weight, target_weight, delta / blend_time)
	var skeleton := get_skeleton()
	if _weight <= 0.0 or skeleton == null:
		return
	var weapon := skeleton.find_bone(weapon_bone)
	var hand := skeleton.find_bone(RIGHT_ARM[2])
	if weapon < 0 or hand < 0:
		return
	var target := skeleton.get_bone_global_pose(weapon) * hand_in_weapon
	var current := skeleton.get_bone_global_pose(hand)
	LedgeHangLimbIK.solve_two_bone(skeleton, RIGHT_ARM, current.origin.lerp(target.origin, _weight))
	var solved := skeleton.get_bone_global_pose(hand)
	solved.basis = Basis(current.basis.get_rotation_quaternion().slerp(
			target.basis.get_rotation_quaternion(), _weight)).scaled(current.basis.get_scale())
	skeleton.set_bone_global_pose(hand, solved)

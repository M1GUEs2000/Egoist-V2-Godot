class_name LedgeHangLimbIK extends SkeletonModifier3D
## Agarrado al filo (PlayerArmGrab, LEDGE_HOLD), pega las MANOS al filo y los PIES a la pared encima de
## lo que diga el clip (Hanging_Idle / Braced_Hang_Shimmy_*). Es un IK analitico de dos huesos por
## extremidad que corre despues de la animacion, en el mismo esqueleto.
##
## Los objetivos salen de la pose animada: cada mano va al punto del filo mas cercano a donde la puso el
## clip, y cada pie al punto de la pared que tiene enfrente. Asi el shimmy conserva su ritmo (la mano
## que se estira sigue estirandose a lo largo del filo) y solo se corrige el contacto. El codo y la
## rodilla doblan en el mismo plano que en el clip.
##
## Lo crea y lo alimenta PlayerAnimationController; sin filo se apaga solo con un fundido.

const ARMS := [[&"upperarm_l", &"lowerarm_l", &"hand_l"], [&"upperarm_r", &"lowerarm_r", &"hand_r"]]
const LEGS := [[&"thigh_l", &"calf_l", &"foot_l"], [&"thigh_r", &"calf_r", &"foot_r"]]

## Donde queda la muñeca respecto del filo, en metros: x = hacia afuera de la pared, y = hacia arriba.
var hand_offset := Vector2(0.05, 0.03)
## Distancia del tobillo a la pared, en metros (el hueso del pie es el tobillo; la suela queda mas cerca).
var foot_wall_gap := 0.12
## Tiempo (s) del fundido al agarrarse y al soltarse.
var blend_time := 0.12

var _has_ledge := false
var _anchor := Vector3.ZERO
var _tangent := Vector3.ZERO
var _outward := Vector3.ZERO
var _weight := 0.0

## El filo de este frame, en mundo: `anchor` es el punto del filo sobre la cara de la pared (LedgeProbe).
func set_ledge(anchor: Vector3, tangent: Vector3, outward: Vector3) -> void:
	_has_ledge = true
	_anchor = anchor
	_tangent = tangent
	_outward = outward

func clear_ledge() -> void:
	_has_ledge = false

func _process_modification_with_delta(delta: float) -> void:
	var target_weight := 1.0 if _has_ledge else 0.0
	_weight = target_weight if blend_time <= 0.0 \
			else move_toward(_weight, target_weight, delta / blend_time)
	var skeleton := get_skeleton()
	if _weight <= 0.0 or skeleton == null:
		return
	# Todo se resuelve en espacio del esqueleto; los metros del mundo pasan por su escala.
	var to_skeleton := skeleton.global_transform.affine_inverse()
	var anchor := to_skeleton * _anchor
	var tangent := (to_skeleton.basis * _tangent).normalized()
	var outward := (to_skeleton.basis * _outward).normalized()
	var hand_shift := to_skeleton.basis * (_outward * hand_offset.x + Vector3.UP * hand_offset.y)
	var foot_shift := to_skeleton.basis * (_outward * foot_wall_gap)
	for chain: Array in ARMS:
		var hand := _bone_origin(skeleton, chain[2])
		var on_edge := anchor + tangent * tangent.dot(hand - anchor) + hand_shift
		solve_two_bone(skeleton, chain, hand.lerp(on_edge, _weight))
	for chain: Array in LEGS:
		var foot := _bone_origin(skeleton, chain[2])
		var on_wall := foot - outward * outward.dot(foot - anchor) + foot_shift
		solve_two_bone(skeleton, chain, foot.lerp(on_wall, _weight))

static func _bone_origin(skeleton: Skeleton3D, bone_name: StringName) -> Vector3:
	var bone := skeleton.find_bone(bone_name)
	return Vector3.ZERO if bone < 0 else skeleton.get_bone_global_pose(bone).origin

## Dos huesos (`chain` = raiz, medio, punta) hasta que la punta toque `target`. La punta conserva la
## orientacion del clip: la mano agarra y el pie apoya como los animaste. Estatico: lo reusa
## RopeGripHandIK (la mano en la cuerda del columpio).
static func solve_two_bone(skeleton: Skeleton3D, chain: Array, target: Vector3) -> void:
	var i_a := skeleton.find_bone(chain[0])
	var i_b := skeleton.find_bone(chain[1])
	var i_c := skeleton.find_bone(chain[2])
	if i_a < 0 or i_b < 0 or i_c < 0:
		return
	var pose_a := skeleton.get_bone_global_pose(i_a)
	var pose_b := skeleton.get_bone_global_pose(i_b)
	var pose_c := skeleton.get_bone_global_pose(i_c)
	var a := pose_a.origin
	var b := pose_b.origin
	var c := pose_c.origin
	var upper := a.distance_to(b)
	var lower := b.distance_to(c)
	var to_target := target - a
	if upper < 0.0001 or lower < 0.0001 or to_target.length_squared() < 0.00000001:
		return
	# Fuera de alcance el brazo queda estirado apuntando al objetivo, sin estirar huesos.
	var reach := clampf(to_target.length(), absf(upper - lower) + 0.001, upper + lower - 0.001)
	var direction := to_target.normalized()
	# El plano de doblez es el del clip: el codo/rodilla sale para el mismo lado que en la animacion.
	var bend := (b - a) - direction * direction.dot(b - a)
	if bend.length_squared() < 0.00000001:
		bend = direction.cross(Vector3.RIGHT)
	bend = bend.normalized()
	var along := (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
	var height := sqrt(maxf(upper * upper - along * along, 0.0))
	var new_b := a + direction * along + bend * height
	var new_c := a + direction * reach
	var turn_a := Basis(Quaternion((b - a).normalized(), (new_b - a).normalized()))
	pose_a.basis = turn_a * pose_a.basis
	skeleton.set_bone_global_pose(i_a, pose_a)
	var lower_now := (turn_a * (c - b)).normalized()
	var turn_b := Basis(Quaternion(lower_now, (new_c - new_b).normalized()))
	pose_b.basis = turn_b * turn_a * pose_b.basis
	pose_b.origin = new_b
	skeleton.set_bone_global_pose(i_b, pose_b)
	pose_c.origin = new_c
	skeleton.set_bone_global_pose(i_c, pose_c)

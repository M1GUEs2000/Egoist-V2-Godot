class_name PlayerArmBoneDriver extends SkeletonModifier3D
## Lleva el agarre del Brazo a los huesos del brazo rojo (`brazo_rojo_hombro` / `brazo_rojo_codo`).
##
## `PlayerArmForearm` sigue moviendo nodos (`ArmShoulder` gira hacia la cuerda, `%ArmForearm` vuela en
## la punta), y este modifier copia esos nodos a los huesos para que la malla skineada los siga.
## Mientras el brazo esta pegado y en reposo no toca nada: manda el idle del brazo.
##
## `ArmShoulder` cuelga de un BoneAttachment3D sobre el padre de `brazo_rojo_hombro` y su transform
## local en la escena ES el rest de ese hueso; `%ArmForearm` guarda el rest de `brazo_rojo_codo`.

@export var shoulder_bone: StringName = &"brazo_rojo_hombro"
@export var elbow_bone: StringName = &"brazo_rojo_codo"

var _forearm: PlayerArmForearm
var _shoulder: Node3D
var _shoulder_idx := -1
var _elbow_idx := -1

func _ready() -> void:
	_forearm = get_node_or_null(^"%ArmForearm") as PlayerArmForearm
	if _forearm != null:
		_shoulder = _forearm.get_parent() as Node3D
	var skeleton := get_skeleton()
	if skeleton != null:
		_shoulder_idx = skeleton.find_bone(shoulder_bone)
		_elbow_idx = skeleton.find_bone(elbow_bone)
	if _forearm == null or _shoulder_idx < 0 or _elbow_idx < 0:
		push_warning("PlayerArmBoneDriver: falta %ArmForearm o los huesos del brazo rojo; el brazo no sigue al agarre.")

func _process_modification_with_delta(_delta: float) -> void:
	if _forearm == null or _shoulder_idx < 0 or _elbow_idx < 0 or not _forearm.is_driving():
		return
	var skeleton := get_skeleton()
	var parent_idx := skeleton.get_bone_parent(_shoulder_idx)
	var parent_pose := skeleton.get_bone_global_pose(parent_idx) if parent_idx >= 0 else Transform3D()
	skeleton.set_bone_global_pose(_shoulder_idx, parent_pose * _shoulder.transform)
	if _forearm.top_level:
		skeleton.set_bone_global_pose(_elbow_idx,
				skeleton.global_transform.affine_inverse() * _forearm.global_transform)

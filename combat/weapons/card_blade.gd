class_name CardBlade extends Node
## La hoja del Player recorre la slash card de su golpe: la carta ES el golpe. Mientras la ventana
## esta abierta, el `Hand/Pivot` del arma (con la hoja visible y el BladeHitbox prestados por el
## AnimationController, ver WeaponBase.card_swing_started) se para cada tick de fisica en la cabeza
## del corte: arranca en el borde interno de la carta y apunta hacia el externo, acostada en su
## plano. Lo que se ve barrer es lo que pega, para cualquier forma de carta.
##
## Reemplaza al hueso de la mano como motor del swing: las animaciones de combate eran placeholder
## (2026-10-28, ver [[Slash Card]] en la boveda).

var _arc: VfxSlashArc
var _pivot: Node3D
var _pivot_rest := Transform3D.IDENTITY
var _hitbox: Hitbox
var _swept_progress := 0.0
var _swept_arc_pose := Transform3D.IDENTITY

func _ready() -> void:
	set_physics_process(false)

## Empieza a seguir `arc`. Se ubica ya, en el mismo frame: el hitbox abre justo despues y su chequeo
## de solapamiento inicial tiene que ver la hoja en la carta, no en la mano.
func begin(arc: VfxSlashArc, pivot: Node3D) -> void:
	end()
	_arc = arc
	_pivot = pivot
	_pivot_rest = pivot.transform
	_place()
	set_physics_process(true)

## Devuelve el Pivot a su pose de escena. La hoja vuelve a la mano por el AnimationController.
func end() -> void:
	if is_instance_valid(_hitbox):
		_hitbox.sweep_path = Callable()
	_hitbox = null
	if _pivot != null and is_instance_valid(_pivot):
		_pivot.transform = _pivot_rest
	_arc = null
	_pivot = null
	set_physics_process(false)

func is_active() -> bool:
	return _pivot != null

## La hoja de la espada conoce el camino real entre poses, incluso si cruza una curva en un tick.
func track_hitbox(hitbox: Hitbox) -> void:
	if not is_active() or not _pivot.is_ancestor_of(hitbox):
		return
	_hitbox = hitbox
	_swept_progress = clampf(_arc.head_progress(), 0.0, 1.0)
	_swept_arc_pose = _arc.global_transform
	_hitbox.sweep_path = _sweep_poses

func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_arc) or not is_instance_valid(_pivot):
		end()
		return
	_place()

func _place() -> void:
	_pivot.global_transform = _blade_pose(_arc.head_progress(), _arc.global_transform)

func _sweep_poses(col: CollisionShape3D, max_substeps: int) -> Array[Transform3D]:
	var poses: Array[Transform3D] = []
	if not is_instance_valid(_arc) or not is_instance_valid(_pivot):
		return poses
	var progress := clampf(_arc.head_progress(), 0.0, 1.0)
	var arc_pose := _arc.global_transform
	var from_progress := _swept_progress
	var from_pose := _swept_arc_pose
	_swept_progress = progress
	_swept_arc_pose = arc_pose
	if is_equal_approx(from_progress, progress):
		return poses  # Si solo se trasladó la carta, Hitbox cubre ese tramo.
	var local_shape := _pivot.global_transform.affine_inverse() * col.global_transform
	var substeps := mini(ceili(absf(progress - from_progress) * VfxSlashArc.SPINE_BINS),
			max_substeps)
	for i in range(1, substeps + 1):
		var weight := float(i) / substeps
		var pose := _blade_pose(lerpf(from_progress, progress, weight),
				from_pose.interpolate_with(arc_pose, weight))
		poses.append(pose * local_shape)
	return poses

func _blade_pose(progress: float, to_world: Transform3D) -> Transform3D:
	var edges := _arc.head_edges(progress)
	if edges.size() < 2:
		return _pivot.global_transform
	var inner := to_world * edges[0]
	var outward := to_world * edges[1] - inner
	if outward.length_squared() < 0.000001:
		return _pivot.global_transform
	# La hoja mira a -Z desde el Pivot (ver sword.tscn): -Z hacia afuera de la carta, Y su normal.
	var back := -outward.normalized()
	var right := to_world.basis.y.normalized().cross(back)
	if right.length_squared() < 0.000001:
		return _pivot.global_transform
	right = right.normalized()
	return Transform3D(Basis(right, back.cross(right), back), inner)

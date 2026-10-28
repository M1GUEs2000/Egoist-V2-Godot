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
	if _pivot != null and is_instance_valid(_pivot):
		_pivot.transform = _pivot_rest
	_arc = null
	_pivot = null
	set_physics_process(false)

func is_active() -> bool:
	return _pivot != null

func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_arc) or not is_instance_valid(_pivot):
		end()
		return
	_place()

func _place() -> void:
	var edges := _arc.head_edges(_arc.head_progress())
	if edges.size() < 2:
		return
	var to_world := _arc.global_transform
	var inner := to_world * edges[0]
	var outward := to_world * edges[1] - inner
	if outward.length_squared() < 0.000001:
		return
	# La hoja mira a -Z desde el Pivot (ver sword.tscn): -Z hacia afuera de la carta, Y su normal.
	var back := -outward.normalized()
	var right := to_world.basis.y.normalized().cross(back)
	if right.length_squared() < 0.000001:
		return
	right = right.normalized()
	_pivot.global_transform = Transform3D(Basis(right, back.cross(right), back), inner)

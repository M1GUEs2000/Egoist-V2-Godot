@tool
class_name GreenJumpZoneTetherTip extends ArmInteractable
## Punta interactuable de la Helping Hand (zarcillo/mano amiga reactiva) proyectada por GreenJumpZone.
## Responde al lock-on del Brazo (L1). Al activarse avisa a su `zone`: la GreenJumpZone arrastra al
## jugador hacia su centro, y la HelpingHandHold lo sostiene y viaja con el. Las dos responden al mismo
## par de metodos (`is_pulling_player`, `on_tether_tip_interacted`).

var zone: Node3D

@onready var _tip_mesh: MeshInstance3D = get_node_or_null(^"TipMesh")

func _ready() -> void:
	if _body == null:
		_ensure_tip_mesh()
		_body = _tip_mesh
	super._ready()

func _ensure_tip_mesh() -> void:
	_tip_mesh = get_node_or_null(^"TipMesh") as MeshInstance3D
	if _tip_mesh != null:
		return
	_tip_mesh = MeshInstance3D.new()
	_tip_mesh.name = "TipMesh"
	_tip_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sphere := SphereMesh.new()
	sphere.radius = 0.25
	sphere.height = 0.5
	sphere.radial_segments = 12
	sphere.rings = 6
	_tip_mesh.mesh = sphere
	add_child(_tip_mesh)

func _paint_body() -> void:
	if _body == null:
		return
	_body_material = StandardMaterial3D.new()
	_body_material.albedo_color = World.COLOR_TRAVERSAL_DASH.darkened(0.3)
	_body_material.emission_enabled = true
	_body_material.emission = World.COLOR_TRAVERSAL_DASH_EMISSION
	_body_material.emission_energy_multiplier = glow_min_energy
	_body.set_surface_override_material(0, _body_material)

func can_interact() -> bool:
	if not super.can_interact():
		return false
	if zone != null and zone.has_method("is_pulling_player"):
		if zone.call("is_pulling_player"):
			return false
	return true

func interact(by: Node) -> bool:
	if not super.interact(by):
		return false
	var player := by as Player
	if player != null and zone != null and zone.has_method("on_tether_tip_interacted"):
		zone.call("on_tether_tip_interacted", player, self)
	return true

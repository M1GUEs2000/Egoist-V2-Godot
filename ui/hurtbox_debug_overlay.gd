class_name HurtboxDebugOverlay extends Node
## F2: prende o apaga un wireframe verde sobre la Hurtbox de cada enemigo (la zona donde le entran
## los golpes). Dibuja el shape de cada CollisionShape3D de la hurtbox con `Shape3D.get_debug_mesh`,
## sin profundidad (se ve a traves de todo). Los enemigos que aparecen con F2 prendido tambien lo
## reciben. No toca Hurtbox ni los enemigos: los gizmos son hijos que se agregan y se borran aca.
## La agrega GameManager; vive en todas las escenas y tambien en pausa.

const TOGGLE_KEY := KEY_F2
const GIZMO_NAME := &"HurtboxDebugGizmo"
const COLOR := Color(0.2, 1.0, 0.3)

var _enabled := false
var _material: StandardMaterial3D

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.albedo_color = COLOR
	_material.no_depth_test = true
	get_tree().node_added.connect(_on_node_added)

func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != TOGGLE_KEY:
		return
	_enabled = not _enabled
	for node in get_tree().get_nodes_in_group(&"hurtbox"):
		var hurtbox := node as Hurtbox
		if hurtbox == null:
			continue
		if _enabled:
			_add_gizmos(hurtbox)
		else:
			_remove_gizmos(hurtbox)
	get_viewport().set_input_as_handled()

## Un enemigo nuevo entra al arbol antes de su `_ready` (que es donde la hurtbox entra al grupo):
## se espera un frame y se le dibuja si sigue prendido.
func _on_node_added(node: Node) -> void:
	if not _enabled or not node is Hurtbox:
		return
	await get_tree().process_frame
	if _enabled and is_instance_valid(node):
		_add_gizmos(node as Hurtbox)

func _add_gizmos(hurtbox: Hurtbox) -> void:
	if not hurtbox.owner_node is EnemyBase:
		return
	for child in hurtbox.get_children():
		var col := child as CollisionShape3D
		if col == null or col.shape == null or col.has_node(NodePath(GIZMO_NAME)):
			continue
		var gizmo := MeshInstance3D.new()
		gizmo.name = GIZMO_NAME
		gizmo.mesh = col.shape.get_debug_mesh()
		gizmo.material_override = _material
		gizmo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		col.add_child(gizmo)

func _remove_gizmos(hurtbox: Hurtbox) -> void:
	for child in hurtbox.get_children():
		var gizmo := child.get_node_or_null(NodePath(GIZMO_NAME))
		if gizmo != null:
			gizmo.queue_free()

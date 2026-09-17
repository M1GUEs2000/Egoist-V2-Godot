@tool
## Gizmo del AreaShape3D: dibuja la curva y deja arrastrar los puntos de control
## en el viewport.
##
## Es la mitad cara de la herramienta, y la que la vuelve usable de verdad. Lo
## que la hace o la rompe es el undo: sin _commit_handle registrando en el
## UndoRedo del editor, arrastrar un punto no se puede deshacer, y una
## herramienta de nivel sin Ctrl+Z no la usa nadie, incluido su autor.
extends EditorNode3DGizmoPlugin

const HANDLE_ID_BASE := 0

## El UndoRedo TIENE que ser el del editor (get_undo_redo() del EditorPlugin),
## no uno propio, o el Ctrl+Z global no ve estos cambios.
var undo_redo: EditorUndoRedoManager


func _init() -> void:
	create_material("curve", Color(0.35, 0.85, 1.0))
	create_material("control", Color(1.0, 0.6, 0.2))
	create_handle_material("handles")


func _get_gizmo_name() -> String:
	return "AreaShape3D"


func _has_gizmo(node: Node3D) -> bool:
	return node is AreaShape3D


func _redraw(gizmo: EditorNode3DGizmo) -> void:
	gizmo.clear()
	var node := gizmo.get_node_3d() as AreaShape3D
	if node == null or node.data == null or node.data.points.size() < node.data.min_points():
		return
	var data: AreaData = node.data

	# La curva teselada: muestra la forma REAL, no el polígono de control. Ver
	# el polígono en vez de la curva es engañoso justo cuando más importa, que
	# es cuando estás ajustando smoothness.
	# Abierta se dibuja un segmento menos: el que faltaría es justamente el que
	# cerraría la pared contra sí misma, y verlo dibujado mientras el muro no
	# lo tiene sería mentirle al ojo en el único punto que importa.
	var tess := data.tessellate()
	var lines := PackedVector3Array()
	var n := tess.poly.size()
	var segs: int = n if data.closed else n - 1
	for k in segs:
		lines.append(Vector3(tess.poly[k].x, 0.0, tess.poly[k].y))
		var nx := tess.poly[(k + 1) % n]
		lines.append(Vector3(nx.x, 0.0, nx.y))
	gizmo.add_lines(lines, get_material("curve", gizmo), false)

	# El polígono de control, tenue, para entender de dónde sale la curva.
	var ctrl := PackedVector3Array()
	var m := data.points.size()
	var ctrl_segs: int = m if data.closed else m - 1
	for i in ctrl_segs:
		ctrl.append(Vector3(data.points[i].x, 0.0, data.points[i].y))
		var nx := data.points[(i + 1) % m]
		ctrl.append(Vector3(nx.x, 0.0, nx.y))
	gizmo.add_lines(ctrl, get_material("control", gizmo), false)

	var handles := PackedVector3Array()
	var ids := PackedInt32Array()
	for i in m:
		handles.append(Vector3(data.points[i].x, 0.0, data.points[i].y))
		ids.append(HANDLE_ID_BASE + i)
	gizmo.add_handles(handles, get_material("handles", gizmo), ids)


func _get_handle_name(gizmo: EditorNode3DGizmo, id: int, secondary: bool) -> String:
	return "Punto %d" % id


func _get_handle_value(gizmo: EditorNode3DGizmo, id: int, secondary: bool) -> Variant:
	var node := gizmo.get_node_3d() as AreaShape3D
	if node == null or node.data == null or id >= node.data.points.size():
		return Vector2.ZERO
	return node.data.points[id]


func _set_handle(gizmo: EditorNode3DGizmo, id: int, secondary: bool, camera: Camera3D, screen_pos: Vector2) -> void:
	var node := gizmo.get_node_3d() as AreaShape3D
	if node == null or node.data == null or id >= node.data.points.size():
		return

	var hit: Variant = _project_to_plane(node, camera, screen_pos)
	if hit == null:
		return

	var pts := node.data.points
	pts[id] = hit
	node.data.points = pts  # pasa por el setter: sincroniza walls y regenera


## Proyecta el cursor sobre el plano Y=0 del área, en espacio local del nodo.
## Sin esto el arrastre no tiene a qué profundidad ir: la pantalla es 2D y el
## punto vive en 3D.
func _project_to_plane(node: Node3D, camera: Camera3D, screen_pos: Vector2):
	var xform := node.global_transform
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var plane := Plane(xform.basis.y.normalized(), xform.origin)
	var hit: Variant = plane.intersects_ray(origin, dir)
	if hit == null:
		return null
	var local: Vector3 = xform.affine_inverse() * (hit as Vector3)
	return Vector2(local.x, local.z)


func _commit_handle(gizmo: EditorNode3DGizmo, id: int, secondary: bool, restore: Variant, cancel: bool) -> void:
	var node := gizmo.get_node_3d() as AreaShape3D
	if node == null or node.data == null:
		return

	if cancel:
		var pts := node.data.points
		pts[id] = restore as Vector2
		node.data.points = pts
		return

	var current: Vector2 = node.data.points[id]
	undo_redo.create_action("Mover punto del área")
	undo_redo.add_do_method(self, "_apply_point", node.data, id, current)
	undo_redo.add_undo_method(self, "_apply_point", node.data, id, restore as Vector2)
	undo_redo.commit_action()


func _apply_point(data: AreaData, id: int, value: Vector2) -> void:
	if data == null or id >= data.points.size():
		return
	var pts := data.points
	pts[id] = value
	data.points = pts

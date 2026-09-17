@tool
## Plugin del AreaShape3D: gizmo de puntos arrastrables, más agregar y quitar
## puntos con el mouse en el viewport.
##
## Arrastrar ya lo resuelve el gizmo. Lo que no puede resolver un gizmo es
## CREAR un punto, porque un manejador solo existe donde ya hay un punto. Para
## eso hace falta interceptar el input del viewport, y eso solo lo puede hacer
## el EditorPlugin.
extends EditorPlugin

const AreaGizmo := preload("res://addons/area_shape/area_gizmo.gd")

var _gizmo: EditorNode3DGizmoPlugin
var _target: AreaShape3D


func _enter_tree() -> void:
	_gizmo = AreaGizmo.new()
	_gizmo.undo_redo = get_undo_redo()
	add_node_3d_gizmo_plugin(_gizmo)


func _exit_tree() -> void:
	remove_node_3d_gizmo_plugin(_gizmo)
	_gizmo = null


func _handles(object: Object) -> bool:
	return object is AreaShape3D


func _edit(object: Object) -> void:
	_target = object as AreaShape3D


func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	if _target == null or _target.data == null:
		return EditorPlugin.AFTER_GUI_INPUT_PASS

	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if not mb.ctrl_pressed:
		return EditorPlugin.AFTER_GUI_INPUT_PASS

	var hit: Variant = _project_to_plane(_target, camera, mb.position)
	if hit == null:
		return EditorPlugin.AFTER_GUI_INPUT_PASS

	if mb.shift_pressed:
		_remove_nearest(hit as Vector2)
	else:
		_insert_at(hit as Vector2)

	# STOP y no PASS: si dejáramos pasar el clic, el editor además cambiaría la
	# selección y perderíamos el área que estamos editando en el mismo gesto.
	return EditorPlugin.AFTER_GUI_INPUT_STOP


## Inserta un punto en el tramo cuyo trazado teselado pasa más cerca del clic.
## Se busca contra la CURVA, no contra el polígono de control: es lo que el
## usuario ve, y con smoothness alto los dos pueden estar bien lejos.
func _insert_at(local: Vector2) -> void:
	var data: AreaData = _target.data
	var tess := data.tessellate()
	var n := tess.poly.size()
	if n < 2:
		return

	var best_span := 0
	var best_d := INF
	for k in (n if data.closed else n - 1):
		var a := tess.poly[k]
		var b := tess.poly[(k + 1) % n]
		var d := local.distance_squared_to(Geometry2D.get_closest_point_to_segment(local, a, b))
		if d < best_d:
			best_d = d
			best_span = tess.span_of_segment[k]

	var undo := get_undo_redo()
	undo.create_action("Agregar punto al área")
	undo.add_do_method(data, "insert_point", best_span, local)
	undo.add_undo_method(data, "remove_point", best_span + 1)
	undo.commit_action()


func _remove_nearest(local: Vector2) -> void:
	var data: AreaData = _target.data
	if data.points.size() <= data.min_points():
		return

	var best := -1
	var best_d := INF
	for i in data.points.size():
		var d := data.points[i].distance_squared_to(local)
		if d < best_d:
			best_d = d
			best = i
	# Un umbral generoso pero finito: borrar el punto más cercano sin importar
	# cuán lejos esté convierte un Ctrl+Shift+clic perdido en una deformación
	# silenciosa del área.
	if best < 0 or best_d > 4.0:
		return

	var pos := data.points[best]
	var undo := get_undo_redo()
	undo.create_action("Quitar punto del área")
	undo.add_do_method(data, "remove_point", best)
	undo.add_undo_method(data, "insert_point", maxi(best - 1, 0) if not data.closed else (best - 1 + data.points.size()) % data.points.size(), pos)
	undo.commit_action()


## Mismo cálculo que el del gizmo: el cursor es 2D y el punto vive en el plano
## Y=0 local del área.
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

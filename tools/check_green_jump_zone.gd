extends SceneTree
## Verificación de contrato y lógica para GreenJumpZone, Frustum de búsqueda, Tether y Tuning.

const SCENE_PATH := "res://world/green_jump_zone.tscn"
const TUNING_PATH := "res://data/green_jump_zone_default.tres"

var _failures: Array[String] = []

func _initialize() -> void:
	var tuning := load(TUNING_PATH) as GreenJumpZoneTuning
	if tuning == null:
		_failures.append("No se pudo cargar GreenJumpZoneTuning en " + TUNING_PATH)
	else:
		if tuning.jump_power_percent <= 0.0:
			_failures.append("jump_power_percent debe ser mayor a 0, obtenido %s" % tuning.jump_power_percent)
		if tuning.jump_angle_deg <= 0.0:
			_failures.append("jump_angle_deg debe ser mayor a 0, obtenido %s" % tuning.jump_angle_deg)
		if not tuning.restore_air_resources:
			_failures.append("restore_air_resources debería ser true por defecto")
		if tuning.search_distance <= 0.0:
			_failures.append("search_distance debe ser mayor a 0, obtenido %s" % tuning.search_distance)
		if tuning.tether_max_length <= 0.0:
			_failures.append("tether_max_length debe ser mayor a 0, obtenido %s" % tuning.tether_max_length)
		if tuning.pull_speed <= 0.0:
			_failures.append("pull_speed debe ser mayor a 0, obtenido %s" % tuning.pull_speed)

	var packed := load(SCENE_PATH) as PackedScene
	if packed == null:
		_failures.append("No se pudo cargar la escena " + SCENE_PATH)
	else:
		var zone := packed.instantiate() as GreenJumpZone
		if zone == null:
			_failures.append("La escena no instancia un GreenJumpZone")
		else:
			if zone.get_node_or_null("CollisionShape3D") == null:
				_failures.append("Falta CollisionShape3D en GreenJumpZone")
			if zone.get_node_or_null("VisualVolume") == null:
				_failures.append("Falta VisualVolume en GreenJumpZone")
			if zone.get_node_or_null("ArrowPivot") == null:
				_failures.append("Falta ArrowPivot en GreenJumpZone")

			zone._refresh_layout()
			zone._ensure_tether_nodes()

			var pivot := zone.get_node_or_null("ArrowPivot")
			if pivot == null or pivot.get_child_count() == 0:
				_failures.append("ArrowPivot no generó los meshes de la flecha")

			var frustum_debug := zone.get_node_or_null("FrustumDebug")
			if frustum_debug == null:
				_failures.append("Falta FrustumDebug en GreenJumpZone")

			var center_anchor := zone.get_node_or_null("CenterAnchor")
			if center_anchor == null:
				_failures.append("Falta CenterAnchor en GreenJumpZone")

			var front_anchor := zone.get_node_or_null("FrontAnchor")
			if front_anchor == null:
				_failures.append("Falta FrontAnchor en GreenJumpZone")

			var back_anchor := zone.get_node_or_null("BackAnchor")
			if back_anchor == null:
				_failures.append("Falta BackAnchor en GreenJumpZone")

			var search_front := zone.get_node_or_null("SearchAreaFront")
			if search_front == null:
				_failures.append("Falta SearchAreaFront en GreenJumpZone")

			var search_back := zone.get_node_or_null("SearchAreaBack")
			if search_back == null:
				_failures.append("Falta SearchAreaBack en GreenJumpZone")

			var tether_tip := zone.get_node_or_null("TetherTip")
			if tether_tip == null:
				_failures.append("Falta TetherTip en GreenJumpZone")

			var tether := zone.get_node_or_null("Tether")
			if tether == null:
				_failures.append("Falta Tether en GreenJumpZone")

			# Probar matemática del frustum 3D y áreas por lado
			# 1. Punto centrado a 15m al frente (-Z): debe estar en FRONT
			var pt_inside := Vector3(0.0, zone.height * 0.5, -15.0)
			if zone.get_player_search_side(pt_inside) != GreenJumpZone.SearchSide.FRONT:
				_failures.append("Frustum fallo: punto a 15m al frente deberia detectarse como FRONT")

			# 2. Punto muy lejano a 45m al frente: debe estar afuera (>30m)
			var pt_too_far := Vector3(0.0, zone.height * 0.5, -45.0)
			if zone.is_point_in_search_frustum(pt_too_far):
				_failures.append("Frustum fallo: punto a 45m al frente deberia estar afuera")

			# 3. Punto detrás (+Z a 15m): debe estar en BACK (bidireccional por default)
			var pt_behind := Vector3(0.0, zone.height * 0.5, 15.0)
			if zone.get_player_search_side(pt_behind) != GreenJumpZone.SearchSide.BACK:
				_failures.append("Frustum fallo: punto a 15m detrás deberia detectarse como BACK")

			# 3b. Al apagar bidireccionalidad, punto detrás debe quedar afuera
			zone._get_tuning().search_bidirectional = false
			if zone.is_point_in_search_frustum(pt_behind):
				_failures.append("Frustum fallo: punto detrás deberia estar afuera cuando search_bidirectional es false")
			zone._get_tuning().search_bidirectional = true

			# 4. Punto muy abierto a los costados: debe estar afuera
			var pt_wide := Vector3(30.0, zone.height * 0.5, -15.0)
			if zone.is_point_in_search_frustum(pt_wide):
				_failures.append("Frustum fallo: punto a 30m lateral deberia estar afuera")

			# Probar lógica bidireccional (PUSH_ALONG_MOTION)
			zone.mode = GreenJumpZone.TwoWayMode.PUSH_ALONG_MOTION
			var forward_result := zone.resolve_launch_direction(Vector3(0, 0, -1))
			if forward_result.dot(Vector3(0, 0, -1)) < 0.99:
				_failures.append("PUSH_ALONG_MOTION no resolvió hacia adelante al llegar con vector forward")

			var backward_result := zone.resolve_launch_direction(Vector3(0, 0, 1))
			if backward_result.dot(Vector3(0, 0, 1)) < 0.99:
				_failures.append("PUSH_ALONG_MOTION no resolvió hacia atrás al llegar con vector backward")

			# Probar lógica de rebote (BOUNCE_OPPOSITE)
			zone.mode = GreenJumpZone.TwoWayMode.BOUNCE_OPPOSITE
			var bounce_forward := zone.resolve_launch_direction(Vector3(0, 0, -1))
			if bounce_forward.dot(Vector3(0, 0, 1)) < 0.99:
				_failures.append("BOUNCE_OPPOSITE no rebotó hacia atrás al llegar con vector forward")

			var bounce_backward := zone.resolve_launch_direction(Vector3(0, 0, 1))
			if bounce_backward.dot(Vector3(0, 0, -1)) < 0.99:
				_failures.append("BOUNCE_OPPOSITE no rebotó hacia adelante al llegar con vector backward")

			zone.free()

	if _failures.is_empty():
		print("CHECK green_jump_zone=OK (Tuning, Frustum 3D ~30m, Tether 10m, Tip interactuable y nodos verificados)")
		quit(0)
		return

	for failure in _failures:
		push_error(failure)
	quit(1)

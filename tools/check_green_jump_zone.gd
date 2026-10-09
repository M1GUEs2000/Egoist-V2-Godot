extends SceneTree
## Verificación de contrato y lógica para GreenJumpZone y GreenJumpZoneTuning.

const SCENE_PATH := "res://world/green_jump_zone.tscn"
const TUNING_PATH := "res://data/green_jump_zone_default.tres"

var _failures: Array[String] = []

func _initialize() -> void:
	var tuning := load(TUNING_PATH) as GreenJumpZoneTuning
	if tuning == null:
		_failures.append("No se pudo cargar GreenJumpZoneTuning en " + TUNING_PATH)
	else:
		if not is_equal_approx(tuning.jump_power_percent, 120.0):
			_failures.append("jump_power_percent esperado 120.0, obtenido %s" % tuning.jump_power_percent)
		if not is_equal_approx(tuning.jump_angle_deg, 45.0):
			_failures.append("jump_angle_deg esperado 45.0, obtenido %s" % tuning.jump_angle_deg)
		if not tuning.restore_air_resources:
			_failures.append("restore_air_resources debería ser true por defecto")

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

			# Probar que la flecha se construye en ArrowPivot
			zone._refresh_layout()
			var pivot := zone.get_node_or_null("ArrowPivot")
			if pivot == null or pivot.get_child_count() == 0:
				_failures.append("ArrowPivot no generó los meshes de la flecha")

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
		print("CHECK green_jump_zone=OK (Tuning 120%, angulo 45°, escena, flecha y nodos verificados)")
		quit(0)
		return

	for failure in _failures:
		push_error(failure)
	quit(1)

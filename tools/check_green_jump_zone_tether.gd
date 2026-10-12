extends SceneTree
## Verificación de integración del tether y arrastre al centro para GreenJumpZone.

const SCENE_PATH := "res://world/green_jump_zone.tscn"

var _failures: Array[String] = []
var _signal_emitted := false

func _initialize() -> void:
	var packed := load(SCENE_PATH) as PackedScene
	if packed == null:
		_failures.append("No se pudo cargar la escena " + SCENE_PATH)
		_finish()
		return

	var zone := packed.instantiate() as GreenJumpZone
	if zone == null:
		_failures.append("La escena no instancia un GreenJumpZone")
		_finish()
		return

	root.add_child(zone)
	zone._refresh_layout()
	zone._ensure_tether_nodes()

	# 1. Verificar frustum y límites de detección
	var t := zone._get_tuning()
	t.search_distance = 30.0
	t.search_start_width = 4.0
	t.search_end_width = 16.0
	t.search_start_height = 4.0
	t.search_end_height = 12.0
	t.search_bidirectional = true

	var inside_mid_front := Vector3(0.0, 1.0, -15.0)
	if zone.get_player_search_side(inside_mid_front) != GreenJumpZone.SearchSide.FRONT:
		_failures.append("Frustum: punto medio a -15m debería detectarse como FRONT")

	var inside_mid_back := Vector3(0.0, 1.0, 15.0)
	if zone.get_player_search_side(inside_mid_back) != GreenJumpZone.SearchSide.BACK:
		_failures.append("Frustum: punto medio a +15m debería detectarse como BACK")

	var inside_corner := Vector3(4.5, 3.5, -20.0) # a 20m max_half_w es 6.0, max_half_h es 4.6
	if not zone.is_point_in_search_frustum(inside_corner):
		_failures.append("Frustum: punto dentro de la apertura a 20m debería estar adentro")

	var outside_corner := Vector3(10.0, 3.5, -20.0)
	if zone.is_point_in_search_frustum(outside_corner):
		_failures.append("Frustum: punto fuera de la apertura a 20m debería estar afuera")

	# 2. Conectar señal triggered
	zone.triggered.connect(func(_p, dir, pwr, ang):
		_signal_emitted = true
	)

	# 3. Simular arrastre desde el lado trasero y llegada al centro
	var fake_player := CharacterBody3D.new()
	root.add_child(fake_player)
	fake_player.global_position = Vector3(0.0, 1.0, 10.0)

	# Iniciar pull desde atrás
	zone.on_tether_tip_interacted(fake_player)
	if not zone.is_pulling_player():
		_failures.append("on_tether_tip_interacted no activó is_pulling_player")

	# Simular avance del pull hasta completarse
	var delta := 0.1
	for step in 10:
		if not zone.is_pulling_player():
			break
		zone._process_player_pull(delta)

	if zone.is_pulling_player():
		_failures.append("El pull no terminó después de agotar su duración")

	zone.free()
	fake_player.free()
	_finish()

func _finish() -> void:
	if _failures.is_empty():
		print("CHECK green_jump_zone_tether=OK (Frustum 3D, detección de apertura, ciclo de pull y finalización verificados)")
		quit(0)
		return

	for failure in _failures:
		push_error(failure)
	quit(1)

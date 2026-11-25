extends RefCounted
## Ejecutar por MCP game_eval con el juego completo abierto:
## return await ResourceLoader.load("res://tools/check_ledge_headroom.gd", "", ResourceLoader.CACHE_MODE_REPLACE).new().run(get_tree().get_first_node_in_group("player"))
## Lo que cuenta como filo ENCIMA del tope (`LedgeProbe._resolve_lip` y `_has_headroom`), medido
## dos veces por caso: llamando directo a `_resolve_lip` y con el BARRIDO REAL de la caja del lock-on
## (`LedgeProbe.scan_volume`) con el jugador parado frente al muro. Cada caso corre con colision
## convexa (BoxShape3D) y con TRIMESH (ConcavePolygonShape3D), que es lo que usan los niveles de
## Blender y no tiene "adentro".
## Fixture temporal lejos del nivel; restaura al jugador y borra todo al terminar.

const ORIGIN := Vector3(3000.0, 1000.0, 3000.0)
const WALL_TOP := 2.0
const WALL_WIDTH := 4.0

var _tree: SceneTree
var _player: Player
var _tuning: ArmTuning

func run(player: Player) -> Dictionary:
	_player = player
	_tree = player.get_tree()
	_tuning = player.arm.tuning
	var original_transform := player.global_transform
	var original_mode := player.process_mode
	player.process_mode = Node.PROCESS_MODE_DISABLED
	# Parado 3 m frente a la cara del muro (que mira a +Z), mirando hacia el.
	player.global_transform = Transform3D(Basis.IDENTITY, ORIGIN + Vector3(0.0, 0.0, 3.0))

	var failures: Array[String] = []
	var report := {}
	for trimesh: bool in [false, true]:
		var kind := "trimesh" if trimesh else "convexo"
		# [nombre, piezas extra sobre el muro, espera filo en WALL_TOP, pendiente del tope]
		var cases := [
			["muro liso", [], true, 0.0],
			# Roca alta apoyada sobre todo el filo, 0,1 m atras del borde.
			["roca alta encima", [[Vector3(WALL_WIDTH, 2.5, 0.6), Vector3(0.0, WALL_TOP + 1.25, -0.4), 0.0]], false, 0.0],
			# Losa flotando 0,3 m sobre el filo: no entran las manos.
			["losa baja encima", [[Vector3(WALL_WIDTH, 0.3, 1.0), Vector3(0.0, WALL_TOP + 0.45, -0.4), 0.0]], false, 0.0],
			# Losa a 2 m: lugar de sobra.
			["losa alta encima", [[Vector3(WALL_WIDTH, 0.3, 1.0), Vector3(0.0, WALL_TOP + 2.15, -0.4), 0.0]], true, 0.0],
			# Rampa flotando sobre el filo: el rayo del filo la toca primero y tiene que seguir bajando.
			["rampa arriba", [[Vector3(WALL_WIDTH, 0.2, 1.0), Vector3(0.0, WALL_TOP + 2.0, -0.2), 60.0]], true, 0.0],
			["filo en subida", [], true, 35.0],
			["filo en bajada", [], true, -35.0],
			["subida demasiado empinada", [], false, 60.0],
			["filo en subida con techo bajo",
				[[Vector3(WALL_WIDTH, 0.2, 0.4), Vector3(0.0, WALL_TOP + 0.6, -0.2), 0.0]], false, 35.0],
		]
		for case: Array in cases:
			var slope: float = case[3]
			var bodies: Array[Node3D] = [_box(Vector3(WALL_WIDTH, WALL_TOP, 2.0),
					Vector3(0.0, WALL_TOP * 0.5, -1.0), 0.0, trimesh, slope)]
			for piece: Array in case[1]:
				bodies.append(_box(piece[0], piece[1], piece[2], trimesh))
			await _tree.physics_frame
			await _tree.physics_frame
			var direct := _resolve()
			var sweep := LedgeProbe.scan_volume(_player, _tuning, false)
			var label := "%s / %s" % [kind, case[0]]
			report[label] = "directo: %s | barrido: %s" % [_describe(direct), _describe(sweep)]
			var expected: bool = case[2]
			if _at_lip(direct) != expected:
				failures.append("%s (directo): %s" % [label, _describe(direct)])
			if _at_lip(sweep) != expected:
				failures.append("%s (barrido): %s" % [label, _describe(sweep)])
			if expected and not is_zero_approx(slope):
				if not _at_lip(_resolve(WALL_TOP - 0.02, WALL_TOP + 0.02)):
					failures.append("%s: la banda debe medirse en el canto del muro." % label)
				if direct != null and slope > 0.0:
					var expected_y: float = ORIGIN.y + WALL_TOP + _tuning.ledge_climb_up \
							+ _tuning.ledge_climb_forward * tan(deg_to_rad(slope))
					if absf(direct.climb_position(_tuning).y - expected_y) > 0.02:
						failures.append("%s: el destino de la trepada debe subir con la pendiente." % label)
			if case[0] == "roca alta encima":
				var saved: float = _tuning.ledge_headroom_height
				_tuning.ledge_headroom_height = 0.0
				if not _at_lip(_resolve()):
					failures.append("%s: con ledge_headroom_height en 0 deberia volver a contar." % label)
				_tuning.ledge_headroom_height = saved
			for body in bodies:
				body.queue_free()
			await _tree.physics_frame

	player.global_transform = original_transform
	player.process_mode = original_mode
	return {"ok": failures.is_empty(), "failures": failures, "casos": report}

## El rayo de pared a 1 m de altura contra la cara, y de ahi `_resolve_lip` con una banda amplia.
func _resolve(min_height: float = -1.0, max_height: float = 6.0) -> LedgeProbe:
	var space := _player.get_world_3d().direct_space_state
	var exclude: Array[RID] = [_player.get_rid()]
	var from := ORIGIN + Vector3(0.0, 1.0, 1.5)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from,
			from + Vector3(0.0, 0.0, -3.0), World.LAYER_WORLD, exclude))
	if hit.is_empty():
		return null
	return LedgeProbe._resolve_lip(space, hit, ORIGIN.y + min_height, ORIGIN.y + max_height, _tuning, exclude)

## El filo encontrado es el del muro (y no el tope de lo que se le puso encima).
func _at_lip(probe: LedgeProbe) -> bool:
	return probe != null and absf(probe.anchor.y - (ORIGIN.y + WALL_TOP)) < 0.02 \
			and absf(probe.anchor.z - ORIGIN.z) < 0.02

func _box(size: Vector3, center: Vector3, tilt_degrees: float, trimesh: bool,
		slope_degrees: float = 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = World.LAYER_WORLD
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	if trimesh or not is_zero_approx(slope_degrees):
		var mesh := BoxMesh.new()
		mesh.size = size
		var faces: PackedVector3Array = mesh.get_faces()
		# Conserva la cara frontal en +Z y eleva o baja solo el tope hacia el fondo.
		var slope: float = tan(deg_to_rad(slope_degrees))
		for index in faces.size():
			var point: Vector3 = faces[index]
			if point.y > 0.0:
				point.y += slope * (size.z * 0.5 - point.z)
				faces[index] = point
		if trimesh:
			var concave := ConcavePolygonShape3D.new()
			concave.set_faces(faces)
			shape.shape = concave
		else:
			var convex := ConvexPolygonShape3D.new()
			convex.points = faces
			shape.shape = convex
	else:
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
	body.add_child(shape)
	_tree.root.add_child(body)
	body.global_position = ORIGIN + center
	body.rotation_degrees.x = tilt_degrees
	return body

func _describe(probe: LedgeProbe) -> String:
	if probe == null:
		return "ninguno"
	return "filo a %.2f m" % (probe.anchor.y - ORIGIN.y)

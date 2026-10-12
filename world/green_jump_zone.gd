@tool
class_name GreenJumpZone extends Area3D
## Zona verde interactiva de traversal que empuja al jugador con un salto wall jump al 120%
## (o el valor del tuning) hacia una dirección específica según por dónde entra el jugador
## (bidireccional sobre su eje principal).
##
## Incluye Helping Hand (Mano Amiga): sistema de búsqueda con volumen frustum 3D (~30m) y tether extensible (~10m)
## con punta interactuable para el Brazo (L1) que arrastra al jugador directamente al centro y ajusta la cámara.

signal triggered(player: Player, direction: Vector3, power_percent: float, angle_deg: float)

enum TwoWayMode {
	PUSH_ALONG_MOTION, ## Continúa el sentido del movimiento: si venís hacia adelante empuja adelante, si venís hacia atrás empuja atrás.
	BOUNCE_OPPOSITE,   ## Rebota contra la dirección de llegada (reflejo hacia atrás).
	ALWAYS_FORWARD,    ## Siempre empuja hacia la dirección principal de la flecha.
}

@export var tuning: GreenJumpZoneTuning = preload("res://data/green_jump_zone_default.tres"):
	set(value):
		tuning = value
		_refresh_layout()

## Comportamiento direccional al entrar a la zona.
@export var mode := TwoWayMode.PUSH_ALONG_MOTION

@export_group("Dimensiones")
## Ancho de la zona sobre el eje X local, en metros.
@export_range(0.5, 50.0, 0.25, "suffix:m") var width := 3.0:
	set(value):
		width = maxf(0.5, value)
		_refresh_layout()

## Largo de la zona sobre el eje Z local, en metros.
@export_range(0.5, 50.0, 0.25, "suffix:m") var length := 3.0:
	set(value):
		length = maxf(0.5, value)
		_refresh_layout()

## Altura de la zona sobre el eje Y local, en metros.
@export_range(0.2, 20.0, 0.1, "suffix:m") var height := 2.0:
	set(value):
		height = maxf(0.2, value)
		_refresh_layout()

@export_group("Flecha")
## Si la flecha muestra doble punta (adelante y atrás) para enfatizar la bidireccionalidad.
@export var double_headed_arrow := true:
	set(value):
		double_headed_arrow = value
		_refresh_layout()

## Altura relativa dentro de la zona donde se ubica la flecha (0.0 = piso, 0.5 = centro vertical, 1.0 = techo).
@export_range(0.0, 1.0, 0.05) var arrow_height_ratio := 0.5:
	set(value):
		arrow_height_ratio = clampf(value, 0.0, 1.0)
		_refresh_layout()

const TetherTipScript := preload("res://world/green_jump_zone_tether_tip.gd")

enum SearchSide { NONE, FRONT, BACK }

var _last_trigger_time := -999.0
var _pulling_player: CharacterBody3D = null
var _pull_start_pos := Vector3.ZERO
var _pull_duration := 0.0
var _pull_elapsed := 0.0
var _active_search_side := SearchSide.NONE
var _pull_side := SearchSide.FRONT

@onready var _collision_shape: CollisionShape3D = get_node_or_null("CollisionShape3D")
@onready var _visual_volume: MeshInstance3D = get_node_or_null("VisualVolume")
@onready var _arrow_pivot: Node3D = get_node_or_null("ArrowPivot")

var _center_anchor: Marker3D
var _front_anchor: Marker3D
var _back_anchor: Marker3D
var _search_area_front: Area3D
var _search_col_front: CollisionShape3D
var _search_area_back: Area3D
var _search_col_back: CollisionShape3D
var _tip: ArmInteractable
var _tether: VfxTether
var _tip_front: ArmInteractable
var _tether_front: VfxTether
var _tip_back: ArmInteractable
var _tether_back: VfxTether
var _frustum_debug: MeshInstance3D

var _seek_weight_front := 0.0
var _seek_weight_back := 0.0

func _ready() -> void:
	_refresh_layout()
	if Engine.is_editor_hint():
		return
	collision_layer = 0
	collision_mask = World.LAYER_PLAYER
	body_entered.connect(_on_body_entered)
	_ensure_tether_nodes()

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return

	if _pulling_player != null:
		_process_player_pull(delta)
		return

	var current_tuning := _get_tuning()
	if not current_tuning.search_enabled:
		_active_search_side = SearchSide.NONE
		_hide_tether()
		return

	if World.real_now() < _last_trigger_time + current_tuning.trigger_cooldown:
		_update_side_tether(SearchSide.FRONT, false, null, current_tuning, delta)
		_update_side_tether(SearchSide.BACK, false, null, current_tuning, delta)
		return

	var player := get_tree().get_first_node_in_group("player") as Player
	var detected_side := SearchSide.NONE
	if player != null and is_instance_valid(player):
		var player_test_pos := player.global_position + Vector3(0.0, 1.0, 0.0)
		detected_side = get_player_search_side(player_test_pos)

	_active_search_side = detected_side

	var front_seeking := (detected_side == SearchSide.FRONT)
	var back_seeking := (detected_side == SearchSide.BACK)

	_update_side_tether(SearchSide.FRONT, front_seeking, player, current_tuning, delta)
	_update_side_tether(SearchSide.BACK, back_seeking, player, current_tuning, delta)

func _get_tuning() -> GreenJumpZoneTuning:
	if tuning != null:
		return tuning
	return preload("res://data/green_jump_zone_default.tres")

func _get_zone_center_global() -> Vector3:
	var xform := global_transform if is_inside_tree() else transform
	return xform.origin + xform.basis * Vector3(0.0, height * 0.5, 0.0)

## Origen global desde el cual brota el tether según el lado activo (cara frontal o cara trasera).
func _get_side_origin_global(side: SearchSide) -> Vector3:
	var xform := global_transform if is_inside_tree() else transform
	var half_len := length * 0.5
	var local_z := 0.0
	match side:
		SearchSide.FRONT:
			local_z = -half_len
		SearchSide.BACK:
			local_z = half_len
		_:
			local_z = 0.0
	return xform.origin + xform.basis * Vector3(0.0, height * 0.5, local_z)

## Determina en cuál lado de búsqueda (frente o atrás) se encuentra el punto global, o NONE.
func get_player_search_side(world_point: Vector3) -> SearchSide:
	var t := _get_tuning()
	if not t.search_enabled:
		return SearchSide.NONE

	var xform := global_transform if is_inside_tree() else transform
	var local_pt := xform.affine_inverse() * world_point
	var cy := height * 0.5
	var dy := local_pt.y - cy
	var dx := local_pt.x
	var half_len := length * 0.5
	var start_w := t.search_start_width if t.search_start_width > 0.0 else width
	var start_h := t.search_start_height if t.search_start_height > 0.0 else height

	# 1. Lado Frontal (-Z en local space)
	if local_pt.z <= -half_len:
		var z_dist := -local_pt.z - half_len
		if z_dist <= t.search_distance:
			var ratio := clampf(z_dist / maxf(0.01, t.search_distance), 0.0, 1.0)
			var max_half_w := lerpf(start_w * 0.5, t.search_end_width * 0.5, ratio)
			var max_half_h := lerpf(start_h * 0.5, t.search_end_height * 0.5, ratio)
			if absf(dx) <= max_half_w and absf(dy) <= max_half_h:
				return SearchSide.FRONT

	# 2. Lado Trasero (+Z en local space, si es bidireccional)
	if t.search_bidirectional and local_pt.z >= half_len:
		var z_dist := local_pt.z - half_len
		if z_dist <= t.search_distance:
			var ratio := clampf(z_dist / maxf(0.01, t.search_distance), 0.0, 1.0)
			var max_half_w := lerpf(start_w * 0.5, t.search_end_width * 0.5, ratio)
			var max_half_h := lerpf(start_h * 0.5, t.search_end_height * 0.5, ratio)
			if absf(dx) <= max_half_w and absf(dy) <= max_half_h:
				return SearchSide.BACK

	return SearchSide.NONE

## Determina si un punto global está dentro de alguna de las áreas de búsqueda (frustum 3D).
func is_point_in_search_frustum(world_point: Vector3) -> bool:
	return get_player_search_side(world_point) != SearchSide.NONE

func _ensure_tether_nodes() -> void:
	var half_len := length * 0.5
	var cy := height * 0.5

	if _center_anchor == null:
		_center_anchor = get_node_or_null("CenterAnchor") as Marker3D
		if _center_anchor == null:
			_center_anchor = Marker3D.new()
			_center_anchor.name = "CenterAnchor"
			add_child(_center_anchor)
	_center_anchor.position = Vector3(0.0, cy, 0.0)

	if _front_anchor == null:
		_front_anchor = get_node_or_null("FrontAnchor") as Marker3D
		if _front_anchor == null:
			_front_anchor = Marker3D.new()
			_front_anchor.name = "FrontAnchor"
			add_child(_front_anchor)
	_front_anchor.position = Vector3(0.0, cy, -half_len)

	if _back_anchor == null:
		_back_anchor = get_node_or_null("BackAnchor") as Marker3D
		if _back_anchor == null:
			_back_anchor = Marker3D.new()
			_back_anchor.name = "BackAnchor"
			add_child(_back_anchor)
	_back_anchor.position = Vector3(0.0, cy, half_len)

	# Dos áreas / hitboxes de detección en cada extremo
	if _search_area_front == null:
		_search_area_front = get_node_or_null("SearchAreaFront") as Area3D
		if _search_area_front == null:
			_search_area_front = Area3D.new()
			_search_area_front.name = "SearchAreaFront"
			add_child(_search_area_front)
		_search_area_front.collision_layer = 0
		_search_area_front.collision_mask = World.LAYER_PLAYER
		_search_area_front.monitorable = false

	if _search_col_front == null:
		_search_col_front = _search_area_front.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if _search_col_front == null:
			_search_col_front = CollisionShape3D.new()
			_search_col_front.name = "CollisionShape3D"
			_search_area_front.add_child(_search_col_front)

	if _search_area_back == null:
		_search_area_back = get_node_or_null("SearchAreaBack") as Area3D
		if _search_area_back == null:
			_search_area_back = Area3D.new()
			_search_area_back.name = "SearchAreaBack"
			add_child(_search_area_back)
		_search_area_back.collision_layer = 0
		_search_area_back.collision_mask = World.LAYER_PLAYER
		_search_area_back.monitorable = false

	if _search_col_back == null:
		_search_col_back = _search_area_back.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if _search_col_back == null:
			_search_col_back = CollisionShape3D.new()
			_search_col_back.name = "CollisionShape3D"
			_search_area_back.add_child(_search_col_back)

	# Tether y punta frontales
	if _tip == null:
		_tip = get_node_or_null("TetherTip") as ArmInteractable
		if _tip == null:
			_tip = TetherTipScript.new() as ArmInteractable
			_tip.name = "TetherTip"
			add_child(_tip)
		_tip.set("zone", self)
		_tip.set("side", SearchSide.FRONT)
		_tip.visible = false
	_tip_front = _tip

	if _tether == null:
		_tether = get_node_or_null("Tether") as VfxTether
		if _tether == null:
			_tether = VfxTether.new()
			_tether.name = "Tether"
			add_child(_tether)
		_setup_tether_node(_tether)
		_tether.visible = false
	_tether_front = _tether

	# Tether y punta traseros (bidireccional)
	if _tip_back == null:
		_tip_back = get_node_or_null("TetherTipBack") as ArmInteractable
		if _tip_back == null:
			_tip_back = TetherTipScript.new() as ArmInteractable
			_tip_back.name = "TetherTipBack"
			add_child(_tip_back)
		_tip_back.set("zone", self)
		_tip_back.set("side", SearchSide.BACK)
		_tip_back.visible = false

	if _tether_back == null:
		_tether_back = get_node_or_null("TetherBack") as VfxTether
		if _tether_back == null:
			_tether_back = VfxTether.new()
			_tether_back.name = "TetherBack"
			add_child(_tether_back)
		_setup_tether_node(_tether_back)
		_tether_back.visible = false

	if _frustum_debug == null:
		_frustum_debug = get_node_or_null("FrustumDebug") as MeshInstance3D
		if _frustum_debug == null:
			_frustum_debug = MeshInstance3D.new()
			_frustum_debug.name = "FrustumDebug"
			_frustum_debug.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(_frustum_debug)

func _setup_tether() -> void:
	if _tether != null:
		_setup_tether_node(_tether)
	if _tether_back != null:
		_setup_tether_node(_tether_back)

func _setup_tether_node(tether_node: VfxTether) -> void:
	if tether_node == null:
		return
	if tether_node.mesh == null:
		tether_node._ready()
	var t := _get_tuning()
	var block_t := TraversalBlockTuning.new()
	block_t.tether_width = t.tether_width
	block_t.tether_segments = t.tether_segments
	block_t.tether_brightness = t.tether_brightness
	block_t.tether_wave_amplitude = t.tether_wave_amplitude
	block_t.tether_fade_at_block = 0.05
	block_t.tether_fade_at_player = 0.05
	tether_node.configure(block_t)
	tether_node.set_colors(t.zone_color, t.zone_emission)

## Calcula la posición de la punta en movimiento orgánico aleatorio en reposo (idle).
func _calculate_idle_tip_pos(side: SearchSide, t: GreenJumpZoneTuning) -> Vector3:
	var origin := _get_side_origin_global(side)
	var xform := global_transform if is_inside_tree() else transform
	var sign_z := -1.0 if side == SearchSide.FRONT else 1.0
	var seed_offset := 0.0 if side == SearchSide.FRONT else 3.71
	var now := World.real_now() * t.idle_wander_speed

	var sway_x := sin(now * 1.0 + seed_offset) * 0.7 + sin(now * 2.3 + seed_offset * 1.5) * 0.3
	var sway_y := cos(now * 1.2 + seed_offset * 1.3) * 0.7 + sin(now * 2.9 + seed_offset * 0.7) * 0.3
	sway_x *= t.idle_wander_amplitude
	sway_y *= t.idle_wander_amplitude

	var local_wander_dir := Vector3(sway_x, sway_y, sign_z * t.idle_tether_length).normalized()
	var world_wander_dir := (xform.basis * local_wander_dir).normalized()
	var raw_tip := origin + world_wander_dir * t.idle_tether_length

	if t.tether_blocked_by_walls:
		raw_tip = _clip_to_walls(origin, raw_tip, t.tether_wall_margin)
	return raw_tip

## Calcula la posición de la punta apuntando directamente al jugador.
func _calculate_seek_tip_pos(side: SearchSide, player: Player, t: GreenJumpZoneTuning) -> Vector3:
	var origin := _get_side_origin_global(side)
	var xform := global_transform if is_inside_tree() else transform
	var player_target := player.global_position + Vector3(0.0, 1.0, 0.0)
	var to_player := player_target - origin
	var dist := to_player.length()

	var default_dir := -(xform.basis.z) if side == SearchSide.FRONT else xform.basis.z
	var dir := to_player.normalized() if dist > 0.001 else default_dir
	var tether_len := minf(dist, t.tether_max_length)
	var raw_tip := origin + dir * tether_len

	if t.tether_blocked_by_walls:
		raw_tip = _clip_to_walls(origin, raw_tip, t.tether_wall_margin)
	return raw_tip

## Actualiza el estado y visual del tether de un lado específico (idle orgánico <-> seek en 0.2s).
func _update_side_tether(side: SearchSide, is_seeking: bool, player: Player, t: GreenJumpZoneTuning, delta: float) -> void:
	_ensure_tether_nodes()
	var tip_node := _tip_front if side == SearchSide.FRONT else _tip_back
	var tether_node := _tether_front if side == SearchSide.FRONT else _tether_back

	if tip_node == null or tether_node == null:
		return

	if side == SearchSide.BACK and not t.search_bidirectional:
		tip_node.visible = false
		tether_node.visible = false
		return

	if _pulling_player != null and _pull_side == side:
		return

	var seek_weight: float
	if side == SearchSide.FRONT:
		var target_w := 1.0 if is_seeking else 0.0
		var rate := delta / maxf(0.01, t.seek_transition_time if is_seeking else t.return_transition_time)
		_seek_weight_front = move_toward(_seek_weight_front, target_w, rate)
		seek_weight = _seek_weight_front
	else:
		var target_w := 1.0 if is_seeking else 0.0
		var rate := delta / maxf(0.01, t.seek_transition_time if is_seeking else t.return_transition_time)
		_seek_weight_back = move_toward(_seek_weight_back, target_w, rate)
		seek_weight = _seek_weight_back

	if not t.idle_tether_always_active and seek_weight <= 0.001:
		tip_node.visible = false
		tether_node.visible = false
		tether_node.clear_tether()
		return

	var origin := _get_side_origin_global(side)
	var idle_pos := _calculate_idle_tip_pos(side, t)

	var final_tip_pos := idle_pos
	if seek_weight > 0.001 and is_instance_valid(player):
		var seek_pos := _calculate_seek_tip_pos(side, player, t)
		var blend := smoothstep(0.0, 1.0, seek_weight)
		final_tip_pos = idle_pos.lerp(seek_pos, blend)

	tip_node.visible = true
	tip_node.global_position = final_tip_pos

	tether_node.visible = true
	tether_node.update_tether(origin, final_tip_pos, 1.0)

func _clip_to_walls(from: Vector3, target: Vector3, margin: float) -> Vector3:
	if not is_inside_tree():
		return target
	var w3d := get_world_3d()
	if w3d == null:
		return target
	var space := w3d.direct_space_state
	if space == null:
		return target
	var query := PhysicsRayQueryParameters3D.create(from, target, World.LAYER_WORLD)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return target
	var contact: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	return contact + normal * margin

func _hide_tether() -> void:
	if _tip_front != null:
		_tip_front.visible = false
	if _tether_front != null:
		_tether_front.clear_tether()
		_tether_front.visible = false
	if _tip_back != null:
		_tip_back.visible = false
	if _tether_back != null:
		_tether_back.clear_tether()
		_tether_back.visible = false

## Devuelve true si la zona está actualmente arrastrando al jugador hacia su centro.
func is_pulling_player() -> bool:
	return _pulling_player != null

## Callback activado cuando el Brazo del jugador engancha la punta del tether (L1).
func on_tether_tip_interacted(player: Node3D, tip_source: Node3D = null) -> void:
	if player == null or _pulling_player != null:
		return
	var current_tuning := _get_tuning()
	_pulling_player = player as CharacterBody3D
	_pull_start_pos = player.global_position

	_ensure_tether_nodes()

	if tip_source == _tip_back:
		_pull_side = SearchSide.BACK
	elif tip_source == _tip or tip_source == _tip_front:
		_pull_side = SearchSide.FRONT
	elif _active_search_side != SearchSide.NONE:
		_pull_side = _active_search_side
	else:
		var xform := global_transform if is_inside_tree() else transform
		var local_pt := xform.affine_inverse() * _pull_start_pos
		_pull_side = SearchSide.BACK if local_pt.z > 0.0 else SearchSide.FRONT

	var zone_center := _get_zone_center_global()
	var dist := _pull_start_pos.distance_to(zone_center)

	_pull_duration = clampf(dist / maxf(1.0, current_tuning.pull_speed),
			current_tuning.pull_min_duration, current_tuning.pull_max_duration)
	_pull_elapsed = 0.0

	var active_tip := _tip_front if _pull_side == SearchSide.FRONT else _tip_back
	if active_tip == null:
		active_tip = _tip

	# Suspender locomoción y gravedad pasando autoridad limpia al arm_grab
	if player.get("arm_grab") != null:
		var arm_grab = player.get("arm_grab")
		if arm_grab != null:
			arm_grab.hang(
				active_tip,
				_center_anchor,
				Vector3.ZERO,
				-(global_transform.basis.z if is_inside_tree() else transform.basis.z),
				_pull_duration,
				0.0,
				0.0,
				0.0,
				0.0
			)

func _process_player_pull(delta: float) -> void:
	if not is_instance_valid(_pulling_player):
		_cancel_pull()
		return

	if _pulling_player.get("arm_grab") != null:
		var arm_grab = _pulling_player.get("arm_grab")
		if arm_grab != null and not arm_grab.is_grabbing():
			_cancel_pull()
			return

	_pull_elapsed += delta
	var origin := _get_side_origin_global(_pull_side)
	var player_pos := _pulling_player.global_position + Vector3(0.0, 1.0, 0.0)

	var active_tip := _tip_front if _pull_side == SearchSide.FRONT else _tip_back
	if active_tip == null:
		active_tip = _tip
	var active_tether := _tether_front if _pull_side == SearchSide.FRONT else _tether_back
	if active_tether == null:
		active_tether = _tether

	# El tether que arrastra acompaña al jugador hacia la cara correspondiente
	if active_tip != null:
		active_tip.global_position = player_pos
	if active_tether != null:
		active_tether.update_tether(origin, player_pos, 1.0)

	# El lado opuesto continúa su movimiento idle
	var other_side := SearchSide.BACK if _pull_side == SearchSide.FRONT else SearchSide.FRONT
	_update_side_tether(other_side, false, null, _get_tuning(), delta)

	var zone_center := _get_zone_center_global()
	var reached := _pull_elapsed >= _pull_duration or _pulling_player.global_position.distance_to(zone_center) < 0.8
	if reached:
		_finish_player_pull()

func _finish_player_pull() -> void:
	if not is_instance_valid(_pulling_player):
		_cancel_pull()
		return

	var player := _pulling_player
	_pulling_player = null

	# Restablecer el peso de búsqueda del lado que jaló para retomar idle
	if _pull_side == SearchSide.FRONT:
		_seek_weight_front = 0.0
	else:
		_seek_weight_back = 0.0

	if player.get("arm_grab") != null:
		var arm_grab = player.get("arm_grab")
		if arm_grab != null and arm_grab.is_grabbing():
			arm_grab.release()

	var incoming := (_get_zone_center_global() - _pull_start_pos).normalized()
	incoming.y = 0.0
	if incoming.length_squared() < 0.001:
		incoming = -(global_transform.basis.z if is_inside_tree() else transform.basis.z)

	var launch_dir := resolve_launch_direction(incoming)
	_last_trigger_time = World.real_now()
	if player is Player:
		_apply_launch(player as Player, launch_dir, _get_tuning())

func _cancel_pull() -> void:
	_pulling_player = null
	if _pull_side == SearchSide.FRONT:
		_seek_weight_front = 0.0
	else:
		_seek_weight_back = 0.0
	_hide_tether()

func _refresh_layout() -> void:
	var current_tuning := _get_tuning()
	_update_collision()
	_update_visual_volume(current_tuning)
	_update_arrow(current_tuning)
	_ensure_tether_nodes()
	_update_search_hitboxes(current_tuning)
	_update_frustum_debug(current_tuning)
	_setup_tether()

func _update_search_hitboxes(t: GreenJumpZoneTuning) -> void:
	if _search_col_front == null or _search_col_back == null:
		return
	var half_len := length * 0.5
	var start_w := t.search_start_width if t.search_start_width > 0.0 else width
	var start_h := t.search_start_height if t.search_start_height > 0.0 else height
	var end_w := t.search_end_width
	var end_h := t.search_end_height
	var dist := t.search_distance
	var cy := height * 0.5

	# Forma convexa frontal (tronco piramidal hacia -Z)
	var front_pts := PackedVector3Array([
		Vector3(-start_w * 0.5, cy - start_h * 0.5, -half_len),
		Vector3( start_w * 0.5, cy - start_h * 0.5, -half_len),
		Vector3( start_w * 0.5, cy + start_h * 0.5, -half_len),
		Vector3(-start_w * 0.5, cy + start_h * 0.5, -half_len),
		Vector3(-end_w * 0.5,   cy - end_h * 0.5,   -half_len - dist),
		Vector3( end_w * 0.5,   cy - end_h * 0.5,   -half_len - dist),
		Vector3( end_w * 0.5,   cy + end_h * 0.5,   -half_len - dist),
		Vector3(-end_w * 0.5,   cy + end_h * 0.5,   -half_len - dist),
	])
	var front_shape := ConvexPolygonShape3D.new()
	front_shape.points = front_pts
	_search_col_front.shape = front_shape
	_search_col_front.disabled = not t.search_enabled

	# Forma convexa trasera (tronco piramidal hacia +Z)
	if t.search_bidirectional and t.search_enabled:
		var back_pts := PackedVector3Array([
			Vector3(-start_w * 0.5, cy - start_h * 0.5,  half_len),
			Vector3( start_w * 0.5, cy - start_h * 0.5,  half_len),
			Vector3( start_w * 0.5, cy + start_h * 0.5,  half_len),
			Vector3(-start_w * 0.5, cy + start_h * 0.5,  half_len),
			Vector3(-end_w * 0.5,   cy - end_h * 0.5,    half_len + dist),
			Vector3( end_w * 0.5,   cy - end_h * 0.5,    half_len + dist),
			Vector3( end_w * 0.5,   cy + end_h * 0.5,    half_len + dist),
			Vector3(-end_w * 0.5,   cy + end_h * 0.5,    half_len + dist),
		])
		var back_shape := ConvexPolygonShape3D.new()
		back_shape.points = back_pts
		_search_col_back.shape = back_shape
		_search_col_back.disabled = false
	else:
		_search_col_back.disabled = true

func _update_collision() -> void:
	var col := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col == null:
		return
	var box := col.shape as BoxShape3D
	if box == null:
		box = BoxShape3D.new()
		col.shape = box
	box.size = Vector3(width, height, length)
	col.position = Vector3(0.0, height * 0.5, 0.0)

func _update_visual_volume(t: GreenJumpZoneTuning) -> void:
	var vol := get_node_or_null("VisualVolume") as MeshInstance3D
	if vol == null:
		return
	var is_editor := Engine.is_editor_hint()
	vol.visible = is_editor or t.show_zone_in_game
	var box := vol.mesh as BoxMesh
	if box == null:
		box = BoxMesh.new()
		vol.mesh = box
	box.size = Vector3(width, height, length)
	vol.position = Vector3(0.0, height * 0.5, 0.0)

	var mat := vol.get_surface_override_material(0) as StandardMaterial3D
	if mat == null:
		mat = StandardMaterial3D.new()
		vol.set_surface_override_material(0, mat)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(t.zone_color.r, t.zone_color.g, t.zone_color.b, t.zone_alpha)
	mat.emission_enabled = true
	mat.emission = t.zone_emission

func _update_arrow(t: GreenJumpZoneTuning) -> void:
	var pivot := get_node_or_null("ArrowPivot") as Node3D
	if pivot == null:
		return
	var is_editor := Engine.is_editor_hint()
	var should_show := (is_editor and t.show_arrow_in_editor) or (not is_editor and t.show_arrow_in_game)
	pivot.visible = should_show
	if not should_show:
		return

	# Limpiar hijos previos del pivot
	for child in pivot.get_children():
		child.queue_free()

	pivot.position = Vector3(0.0, height * arrow_height_ratio, 0.0)

	var arrow_mat := StandardMaterial3D.new()
	arrow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	arrow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	arrow_mat.albedo_color = Color(t.zone_color.r, t.zone_color.g, t.zone_color.b, t.arrow_alpha)
	arrow_mat.emission_enabled = true
	arrow_mat.emission = t.zone_emission

	var shaft_len := t.arrow_shaft_length
	var head_len := t.arrow_head_length
	var head_rad := t.arrow_head_radius

	# Vara central (acostada hacia -Z)
	var shaft := MeshInstance3D.new()
	var shaft_mesh := CylinderMesh.new()
	shaft_mesh.top_radius = t.arrow_shaft_radius
	shaft_mesh.bottom_radius = t.arrow_shaft_radius
	shaft_mesh.height = shaft_len
	shaft.mesh = shaft_mesh
	shaft.set_surface_override_material(0, arrow_mat)
	shaft.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	shaft.position = Vector3.ZERO
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(shaft)

	# Punta frontal (apuntando hacia -Z = forward)
	var head_front := MeshInstance3D.new()
	var head_mesh_front := CylinderMesh.new()
	head_mesh_front.top_radius = 0.0
	head_mesh_front.bottom_radius = head_rad
	head_mesh_front.height = head_len
	head_front.mesh = head_mesh_front
	head_front.set_surface_override_material(0, arrow_mat)
	head_front.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	head_front.position = Vector3(0.0, 0.0, -shaft_len * 0.5 - head_len * 0.5)
	head_front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(head_front)

	# Si es doble punta, agregar punta trasera (apuntando hacia +Z)
	if double_headed_arrow:
		var head_back := MeshInstance3D.new()
		var head_mesh_back := CylinderMesh.new()
		head_mesh_back.top_radius = 0.0
		head_mesh_back.bottom_radius = head_rad
		head_mesh_back.height = head_len
		head_back.mesh = head_mesh_back
		head_back.set_surface_override_material(0, arrow_mat)
		head_back.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		head_back.position = Vector3(0.0, 0.0, shaft_len * 0.5 + head_len * 0.5)
		head_back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(head_back)

func _update_frustum_debug(t: GreenJumpZoneTuning) -> void:
	var debug_mesh := get_node_or_null("FrustumDebug") as MeshInstance3D
	var is_editor := Engine.is_editor_hint()
	var should_show := (is_editor and t.show_frustum_in_editor) or (not is_editor and t.show_frustum_in_game)
	if not should_show or not t.search_enabled:
		if debug_mesh != null:
			debug_mesh.visible = false
		return

	if debug_mesh == null:
		debug_mesh = MeshInstance3D.new()
		debug_mesh.name = "FrustumDebug"
		debug_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(debug_mesh)

	debug_mesh.visible = true
	var imm := debug_mesh.mesh as ImmediateMesh
	if imm == null:
		imm = ImmediateMesh.new()
		debug_mesh.mesh = imm

	imm.clear_surfaces()
	imm.surface_begin(Mesh.PRIMITIVE_LINES)

	var mat := debug_mesh.material_override as StandardMaterial3D
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(t.zone_color.r, t.zone_color.g, t.zone_color.b, 0.35)
		debug_mesh.material_override = mat

	var start_w := t.search_start_width if t.search_start_width > 0.0 else width
	var start_h := t.search_start_height if t.search_start_height > 0.0 else height
	var end_w := t.search_end_width
	var end_h := t.search_end_height
	var dist := t.search_distance
	var cy := height * 0.5

	var half_len := length * 0.5

	# --- 1. Frustum Frontal (apunta a -Z) ---
	var f_b_tl := Vector3(-start_w * 0.5, cy + start_h * 0.5, -half_len)
	var f_b_tr := Vector3( start_w * 0.5, cy + start_h * 0.5, -half_len)
	var f_b_br := Vector3( start_w * 0.5, cy - start_h * 0.5, -half_len)
	var f_b_bl := Vector3(-start_w * 0.5, cy - start_h * 0.5, -half_len)

	var f_f_tl := Vector3(-end_w * 0.5, cy + end_h * 0.5, -half_len - dist)
	var f_f_tr := Vector3( end_w * 0.5, cy + end_h * 0.5, -half_len - dist)
	var f_f_br := Vector3( end_w * 0.5, cy - end_h * 0.5, -half_len - dist)
	var f_f_bl := Vector3(-end_w * 0.5, cy - end_h * 0.5, -half_len - dist)

	# Base frontal
	_add_debug_line(imm, f_b_tl, f_b_tr)
	_add_debug_line(imm, f_b_tr, f_b_br)
	_add_debug_line(imm, f_b_br, f_b_bl)
	_add_debug_line(imm, f_b_bl, f_b_tl)

	# Tapa lejana frontal
	_add_debug_line(imm, f_f_tl, f_f_tr)
	_add_debug_line(imm, f_f_tr, f_f_br)
	_add_debug_line(imm, f_f_br, f_f_bl)
	_add_debug_line(imm, f_f_bl, f_f_tl)

	# Aristas conectoras frontales
	_add_debug_line(imm, f_b_tl, f_f_tl)
	_add_debug_line(imm, f_b_tr, f_f_tr)
	_add_debug_line(imm, f_b_br, f_f_br)
	_add_debug_line(imm, f_b_bl, f_f_bl)

	# --- 2. Frustum Trasero (apunta a +Z, si es bidireccional) ---
	if t.search_bidirectional:
		var b_b_tl := Vector3(-start_w * 0.5, cy + start_h * 0.5, half_len)
		var b_b_tr := Vector3( start_w * 0.5, cy + start_h * 0.5, half_len)
		var b_b_br := Vector3( start_w * 0.5, cy - start_h * 0.5, half_len)
		var b_b_bl := Vector3(-start_w * 0.5, cy - start_h * 0.5, half_len)

		var b_f_tl := Vector3(-end_w * 0.5, cy + end_h * 0.5, half_len + dist)
		var b_f_tr := Vector3( end_w * 0.5, cy + end_h * 0.5, half_len + dist)
		var b_f_br := Vector3( end_w * 0.5, cy - end_h * 0.5, half_len + dist)
		var b_f_bl := Vector3(-end_w * 0.5, cy - end_h * 0.5, half_len + dist)

		# Base trasera
		_add_debug_line(imm, b_b_tl, b_b_tr)
		_add_debug_line(imm, b_b_tr, b_b_br)
		_add_debug_line(imm, b_b_br, b_b_bl)
		_add_debug_line(imm, b_b_bl, b_b_tl)

		# Tapa lejana trasera
		_add_debug_line(imm, b_f_tl, b_f_tr)
		_add_debug_line(imm, b_f_tr, b_f_br)
		_add_debug_line(imm, b_f_br, b_f_bl)
		_add_debug_line(imm, b_f_bl, b_f_tl)

		# Aristas conectoras traseras
		_add_debug_line(imm, b_b_tl, b_f_tl)
		_add_debug_line(imm, b_b_tr, b_f_tr)
		_add_debug_line(imm, b_b_br, b_f_br)
		_add_debug_line(imm, b_b_bl, b_f_bl)

	imm.surface_end()

func _add_debug_line(imm: ImmediateMesh, a: Vector3, b: Vector3) -> void:
	imm.surface_add_vertex(a)
	imm.surface_add_vertex(b)

func _on_body_entered(body: Node3D) -> void:
	var player := body as Player
	if player == null:
		return

	# Si el jugador estaba siendo arrastrado por el tether y entra físicamente, finalizar el pull
	if _pulling_player != null and _pulling_player == player:
		_finish_player_pull()
		return

	var current_tuning := _get_tuning()
	if World.real_now() < _last_trigger_time + current_tuning.trigger_cooldown:
		return
	_last_trigger_time = World.real_now()

	# Eje frontal principal en el plano horizontal (en Godot -global_basis.z es forward)
	var forward_axis := -global_transform.basis.z
	forward_axis.y = 0.0
	if forward_axis.length_squared() < 0.0001:
		forward_axis = Vector3.FORWARD
	forward_axis = forward_axis.normalized()

	# Determinar dirección de llegada del jugador
	var move_dir := player.velocity
	move_dir.y = 0.0
	if move_dir.length_squared() < 0.05:
		move_dir = player.approach_velocity
		move_dir.y = 0.0
	if move_dir.length_squared() < 0.05 and player.locomotion != null:
		move_dir = player.locomotion.last_move_dir
		move_dir.y = 0.0
	if move_dir.length_squared() < 0.05:
		# Si llega quieto o cayendo verticalmente, inferir de qué lado del centro entró
		var rel := player.global_position - global_position
		rel.y = 0.0
		move_dir = forward_axis if rel.dot(forward_axis) <= 0.0 else -forward_axis

	var launch_dir := resolve_launch_direction(move_dir)
	_apply_launch(player, launch_dir, current_tuning)

## Resuelve la dirección horizontal (normalizada) hacia la cual la zona debe lanzar al jugador,
## según el eje forward local de la zona y la dirección de aproximación recibida.
func resolve_launch_direction(incoming_move_dir: Vector3) -> Vector3:
	var basis_to_use := global_transform.basis if is_inside_tree() else transform.basis
	var forward_axis := -basis_to_use.z
	forward_axis.y = 0.0
	if forward_axis.length_squared() < 0.0001:
		forward_axis = Vector3.FORWARD
	forward_axis = forward_axis.normalized()

	var dot := incoming_move_dir.dot(forward_axis)
	match mode:
		TwoWayMode.PUSH_ALONG_MOTION:
			return forward_axis if dot >= 0.0 else -forward_axis
		TwoWayMode.BOUNCE_OPPOSITE:
			return -forward_axis if dot >= 0.0 else forward_axis
		TwoWayMode.ALWAYS_FORWARD:
			return forward_axis
	return forward_axis

func _apply_launch(player: Player, launch_dir: Vector3, t: GreenJumpZoneTuning) -> void:
	# Cancelar estados de piso/dash para entregar autoridad limpia al wall jump
	if player.dash != null:
		player.dash.cancel()
	if player.floor_slide != null:
		player.floor_slide.cancel()
	if player.landing_roll != null:
		player.landing_roll.cancel()

	# Ejecutar el impulso de wall jump pleno escalado por jump_power_percent y jump_angle_deg
	if player.wall_slide != null:
		player.wall_slide.launch_from_support(
			launch_dir,
			launch_dir,
			t.jump_power_percent,
			t.jump_angle_deg
		)

	if t.restore_air_resources:
		player.restore_double_jump()
		player.restore_airdash()

	if player.hand_heat_trail != null:
		player.hand_heat_trail.burst()

	_snap_camera_behind(launch_dir, t)

	triggered.emit(player, launch_dir, t.jump_power_percent, t.jump_angle_deg)

func _snap_camera_behind(direction: Vector3, t: GreenJumpZoneTuning) -> void:
	if not t.snap_camera_on_launch or not is_inside_tree():
		return
	var camera_rig := get_tree().get_first_node_in_group("camera_rig") as CameraRig
	if camera_rig != null and direction.length_squared() > 0.0001:
		camera_rig.snap_behind(direction, 0.0, t.camera_snap_seconds)

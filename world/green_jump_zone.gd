@tool
class_name GreenJumpZone extends Area3D
## Zona verde interactiva de traversal que empuja al jugador con un salto wall jump al 120%
## (o el valor del tuning) hacia una dirección específica según por dónde entra el jugador
## (bidireccional sobre su eje principal).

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
@export var double_headed_arrow := false:
	set(value):
		double_headed_arrow = value
		_refresh_layout()

## Altura relativa dentro de la zona donde se ubica la flecha (0.0 = piso, 0.5 = centro vertical, 1.0 = techo).
@export_range(0.0, 1.0, 0.05) var arrow_height_ratio := 0.5:
	set(value):
		arrow_height_ratio = clampf(value, 0.0, 1.0)
		_refresh_layout()

var _last_trigger_time := -999.0

@onready var _collision_shape: CollisionShape3D = get_node_or_null("CollisionShape3D")
@onready var _visual_volume: MeshInstance3D = get_node_or_null("VisualVolume")
@onready var _arrow_pivot: Node3D = get_node_or_null("ArrowPivot")

func _ready() -> void:
	_refresh_layout()
	if Engine.is_editor_hint():
		return
	collision_layer = 0
	collision_mask = World.LAYER_PLAYER
	body_entered.connect(_on_body_entered)

func _get_tuning() -> GreenJumpZoneTuning:
	if tuning != null:
		return tuning
	return preload("res://data/green_jump_zone_default.tres")

func _refresh_layout() -> void:
	var current_tuning := _get_tuning()
	_update_collision()
	_update_visual_volume(current_tuning)
	_update_arrow(current_tuning)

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

func _on_body_entered(body: Node3D) -> void:
	var player := body as Player
	if player == null:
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
	var forward_axis := -global_transform.basis.z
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

	triggered.emit(player, launch_dir, t.jump_power_percent, t.jump_angle_deg)

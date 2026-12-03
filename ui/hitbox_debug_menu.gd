class_name HitboxDebugMenu extends CanvasLayer
## F2: abre o cierra un menu de debug arriba a la izquierda con estas casillas:
##   - Hurtbox Player / Hurtbox enemigos: wireframe verde de la zona donde entran los golpes.
##   - Ataques Player / Ataques enemigos: el gizmo rojo de cada Hitbox mientras pega
##     (Hitbox.debug_show_player_attacks / debug_show_enemy_attacks).
##   - Esfera de rebote: el wireframe de la EnemyBounceHitbox de cada enemigo (EnemyBounceHitbox.debug_show).
##   - Sondas de ataque: línea y volúmenes de las consultas de la espada.
## Los wireframes son los livianos de Hitbox.wireframe_mesh (aristas / tres circulos), no el debug
## mesh denso del motor. No toca Hurtbox ni las escenas: los gizmos son hijos que se agregan y se
## borran aca. Las casillas siguen valiendo con el menu cerrado. Lo agrega GameManager.
## Cada casilla se guarda en `user://hitbox_debug.cfg` al cambiarla y vuelve al reiniciar el juego.

const AttackProbeDebug := preload("res://combat/attack_probe_debug.gd")
const TOGGLE_KEY := KEY_F2
const GIZMO_NAME := &"HurtboxDebugGizmo"
const HURTBOX_COLOR := Color(0.2, 1.0, 0.3, 0.45)
const SETTINGS_PATH := "user://hitbox_debug.cfg"
const SETTINGS_SECTION := "f2"

var _settings := ConfigFile.new()
var _show_player_hurtbox := false
var _show_enemy_hurtbox := false
var _material: StandardMaterial3D
var _panel: PanelContainer
var _all_indicators: CheckBox
var _indicator_checks: Array[CheckBox] = []

func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.albedo_color = HURTBOX_COLOR
	_material.no_depth_test = true
	var error := _settings.load(SETTINGS_PATH)
	if error != OK and error != ERR_FILE_NOT_FOUND:
		push_warning("F2: no se pudieron leer las casillas (%s)." % error_string(error))
	get_tree().node_added.connect(_on_node_added)
	_build_panel()
	_panel.visible = false

func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != TOGGLE_KEY:
		return
	_panel.visible = not _panel.visible
	get_viewport().set_input_as_handled()

func _build_panel() -> void:
	var anchor := MarginContainer.new()
	anchor.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	anchor.add_theme_constant_override("margin_top", 16)
	anchor.add_theme_constant_override("margin_left", 16)
	add_child(anchor)

	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.7)
	style.set_content_margin_all(12.0)
	style.set_corner_radius_all(6)
	_panel.add_theme_stylebox_override("panel", style)
	anchor.add_child(_panel)

	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	_panel.add_child(list)
	var title := Label.new()
	title.text = "Hitboxes  (F2 cierra)"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	list.add_child(title)
	_all_indicators = _make_check("Todos los indicadores", false, _on_all_indicators_toggled)
	list.add_child(_all_indicators)
	_add_indicator(list, "player_hurtbox", "Hurtbox Player", _show_player_hurtbox,
			_on_player_hurtbox_toggled)
	_add_indicator(list, "enemy_hurtbox", "Hurtbox enemigos", _show_enemy_hurtbox,
			_on_enemy_hurtbox_toggled)
	_add_indicator(list, "player_attacks", "Ataques Player", Hitbox.debug_show_player_attacks,
			_on_player_attacks_toggled)
	_add_indicator(list, "enemy_attacks", "Ataques enemigos", Hitbox.debug_show_enemy_attacks,
			_on_enemy_attacks_toggled)
	_add_indicator(list, "bounce_sphere", "Esfera de rebote", EnemyBounceHitbox.debug_show,
			_on_bounce_sphere_toggled)
	_add_indicator(list, "attack_probes", "Sondas de ataque", AttackProbeDebug.enabled,
			func(on: bool) -> void: AttackProbeDebug.enabled = on)
	_sync_all_indicators()

func _add_indicator(list: VBoxContainer, key: String, label: String, on: bool,
		callback: Callable) -> void:
	var check := _make_check(label, on, callback)
	_indicator_checks.append(check)
	check.toggled.connect(func(pressed: bool) -> void:
		_sync_all_indicators()
		_save_setting(key, pressed))
	list.add_child(check)
	# Lo guardado entra por la señal: asi aplica el estado igual que un clic.
	check.button_pressed = bool(_settings.get_value(SETTINGS_SECTION, key, on))

func _save_setting(key: String, value: bool) -> void:
	_settings.set_value(SETTINGS_SECTION, key, value)
	var error := _settings.save(SETTINGS_PATH)
	if error != OK:
		push_warning("F2: no se pudo guardar la casilla (%s)." % error_string(error))

func _on_all_indicators_toggled(on: bool) -> void:
	for check in _indicator_checks:
		check.button_pressed = on

func _sync_all_indicators() -> void:
	_all_indicators.set_pressed_no_signal(_indicator_checks.all(
			func(check: CheckBox) -> bool: return check.button_pressed))

func _on_player_attacks_toggled(on: bool) -> void:
	Hitbox.debug_show_player_attacks = on
	_refresh_attack_gizmos()

func _on_enemy_attacks_toggled(on: bool) -> void:
	Hitbox.debug_show_enemy_attacks = on
	_refresh_attack_gizmos()

func _refresh_attack_gizmos() -> void:
	for node in get_tree().get_nodes_in_group(Hitbox.DEBUG_GROUP):
		(node as Hitbox).refresh_debug_view()

func _make_check(text: String, on: bool, on_toggled: Callable) -> CheckBox:
	var check := CheckBox.new()
	check.text = text
	check.button_pressed = on
	check.focus_mode = Control.FOCUS_NONE  # el gamepad sigue moviendo al Player, no el menu
	check.toggled.connect(on_toggled)
	return check

func _on_player_hurtbox_toggled(on: bool) -> void:
	_show_player_hurtbox = on
	_refresh_hurtboxes()

func _on_enemy_hurtbox_toggled(on: bool) -> void:
	_show_enemy_hurtbox = on
	_refresh_hurtboxes()

func _on_bounce_sphere_toggled(on: bool) -> void:
	EnemyBounceHitbox.debug_show = on
	for node in get_tree().get_nodes_in_group(EnemyBounceHitbox.GROUP):
		(node as EnemyBounceHitbox).refresh_debug_view()

func _refresh_hurtboxes() -> void:
	for node in get_tree().get_nodes_in_group(&"hurtbox"):
		var hurtbox := node as Hurtbox
		if hurtbox == null:
			continue
		if _wants_gizmo(hurtbox):
			_add_gizmos(hurtbox)
		else:
			_remove_gizmos(hurtbox)

func _wants_gizmo(hurtbox: Hurtbox) -> bool:
	if hurtbox.owner_node is EnemyBase:
		return _show_enemy_hurtbox
	if hurtbox.owner_node is Player:
		return _show_player_hurtbox
	return false

## Un cuerpo nuevo entra al arbol antes de su `_ready` (donde la hurtbox entra al grupo y resuelve
## su dueno): se espera un frame y se le dibuja si corresponde.
func _on_node_added(node: Node) -> void:
	if not node is Hurtbox or not (_show_player_hurtbox or _show_enemy_hurtbox):
		return
	await get_tree().process_frame
	if is_instance_valid(node) and _wants_gizmo(node as Hurtbox):
		_add_gizmos(node as Hurtbox)

func _add_gizmos(hurtbox: Hurtbox) -> void:
	for child in hurtbox.get_children():
		var col := child as CollisionShape3D
		if col == null or col.shape == null or col.has_node(NodePath(GIZMO_NAME)):
			continue
		var mesh := Hitbox.wireframe_mesh(col.shape)
		if mesh == null:
			continue
		var gizmo := MeshInstance3D.new()
		gizmo.name = GIZMO_NAME
		gizmo.mesh = mesh
		gizmo.material_override = _material
		gizmo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		col.add_child(gizmo)

func _remove_gizmos(hurtbox: Hurtbox) -> void:
	for child in hurtbox.get_children():
		var gizmo := child.get_node_or_null(NodePath(GIZMO_NAME))
		if gizmo != null:
			child.remove_child(gizmo)
			gizmo.queue_free()

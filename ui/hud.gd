class_name HUD extends CanvasLayer
## HUD nuevo desde cero: mundo actual, vida, meter en barras y estado global.
## Solo escucha senales: no decide gameplay.

@onready var _world_label: Label = $Root/VBox/WorldLabel
@onready var _health_label: Label = $Root/VBox/HealthRow/HealthLabel
@onready var _health_bar: ProgressBar = $Root/VBox/HealthRow/HealthBar
@onready var _meter_bars: HBoxContainer = $Root/VBox/MeterBars
@onready var _double_jump_icon: Label = $Root/VBox/AirResourceRow/DoubleJumpIcon
@onready var _airdash_icon: Label = $Root/VBox/AirResourceRow/AirDashIcon
@onready var _dash_charge_row: HBoxContainer = $Root/VBox/DashChargeRow
@onready var _arm_tap_row: HBoxContainer = $Root/VBox/ArmTapRow
@onready var _state_label: Label = $Root/VBox/StateLabel
@onready var _boost_label: Label = $MeterBoostLabel
@onready var _loadout_menu: ActionLoadoutMenu = $ActionLoadoutMenu
@onready var _pause_menu: PauseMenu = $PauseMenu

const AIR_RESOURCE_ACTIVE_ALPHA := 1.0
const AIR_RESOURCE_INACTIVE_ALPHA := 0.35

## Un icono por golpe de brazo disponible (ver PlayerArm.taps_changed). Morado: el mismo del
## marcador de lock-on pasivo del Brazo (Mat_arm_marker en player.tscn).
const ARM_TAP_COLOR := Color(0.62, 0.25, 0.95)
const ARM_TAP_SPENT_COLOR := Color(0.32, 0.34, 0.36, 0.35)
const ARM_TAP_ICON_SIZE := Vector2(16.0, 16.0)

## Un icono por dodge de suelo disponible (ver PlayerDash.charges_changed). Mismo patrón que los
## iconos del brazo, pero pintados desde World: el color del dash tiene una sola fuente de verdad.
const DASH_CHARGE_SPENT_COLOR := Color(0.32, 0.34, 0.36, 0.35)
const DASH_CHARGE_ICON_SIZE := Vector2(16.0, 16.0)

## Preview del cargado: las barras que el ataque en curso va a consumir laten sobre el meter. El
## color lo trae el arma (WeaponTuning.sweet_spot_indicator_color), así el meter late del mismo tono
## que los aros; acá solo viven el ritmo y el rango de alpha del latido.
const METER_SPEND_PULSE_HZ := 2.4
const METER_SPEND_ALPHA_MIN := 0.3
const METER_SPEND_ALPHA_MAX := 0.85

## Barra de escape (ver PlayerEscape): aparece al recibir golpes y se llena hasta liberarte.
const ESCAPE_BAR_COLOR := Color(1.0, 0.85, 0.3)
const ESCAPE_BAR_ACTIVE_COLOR := Color(0.6, 0.95, 1.0)
const ESCAPE_BAR_SIZE := Vector2(220.0, 12.0)

var _player: Player
var _health: Health
var _meter: PlayerMeter
var _meter_segments: Array[ProgressBar] = []
var _meter_spend_overlays: Array[ColorRect] = []
var _arm_tap_icons: Array[ColorRect] = []
var _dash_charge_icons: Array[ColorRect] = []
## Barras que consumirá el cargado en curso (0 = nadie está cargando) y color de su glow.
var _spend_preview := 0.0
var _spend_color := Color.WHITE
var _escape_bar: ProgressBar

func _ready() -> void:
	layer = 10
	set_process(false)  # solo late mientras hay un cargado que previsualizar
	WorldManager.world_changed.connect(_on_world_changed)
	GameManager.state_changed.connect(_on_state_changed)
	_on_world_changed(WorldManager.current)
	_on_state_changed(GameManager.state)
	_build_escape_bar()
	call_deferred("_bind_player")

func _bind_player() -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		return

	_player = player
	_health = player.health
	_meter = player.meter
	if not _health.damaged.is_connected(_on_health_damaged):
		_health.damaged.connect(_on_health_damaged)
	if not _health.died.is_connected(_on_health_died):
		_health.died.connect(_on_health_died)
	if not _meter.bars_changed.is_connected(_on_meter_changed):
		_meter.bars_changed.connect(_on_meter_changed)
	if not player.double_jump_changed.is_connected(_on_double_jump_changed):
		player.double_jump_changed.connect(_on_double_jump_changed)
	if player.dash != null and not player.dash.airdash_changed.is_connected(_on_airdash_changed):
		player.dash.airdash_changed.connect(_on_airdash_changed)
	if player.dash != null and not player.dash.charges_changed.is_connected(_on_dash_charges_changed):
		player.dash.charges_changed.connect(_on_dash_charges_changed)
	if player.arm != null and not player.arm.taps_changed.is_connected(_on_arm_taps_changed):
		player.arm.taps_changed.connect(_on_arm_taps_changed)
	if player.combat != null and not player.combat.charge_meter_preview_changed.is_connected(
			_on_charge_meter_preview_changed):
		player.combat.charge_meter_preview_changed.connect(_on_charge_meter_preview_changed)
	if player.meter_boost != null and not player.meter_boost.boost_changed.is_connected(
			_on_boost_changed):
		player.meter_boost.boost_changed.connect(_on_boost_changed)

	if player.escape != null:
		if not player.escape.fill_changed.is_connected(_on_escape_fill_changed):
			player.escape.fill_changed.connect(_on_escape_fill_changed)
		if not player.escape.escaped.is_connected(_on_escaped):
			player.escape.escaped.connect(_on_escaped)
		if not player.escape.escape_ended.is_connected(_on_escape_ended):
			player.escape.escape_ended.connect(_on_escape_ended)

	_update_health()
	if player.meter_boost != null:
		_on_boost_changed(player.meter_boost.value(), player.meter_boost.max_value())
	_on_meter_changed(_meter.meter(), _meter.bars())
	_update_air_resource_icons()
	if player.dash != null:
		_on_dash_charges_changed(player.dash.charges_available(), player.dash.max_charges())
	if player.arm != null:
		_on_arm_taps_changed(player.arm.taps_available(), player.arm.max_taps())
	if _loadout_menu != null:
		_loadout_menu.setup(player)
	if _pause_menu != null:
		_pause_menu.setup(player)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("open_loadout_menu"):
		_loadout_menu.toggle()
		get_viewport().set_input_as_handled()

func _on_world_changed(world: World.Kind) -> void:
	_world_label.text = "Mundo: %s" % World.Kind.keys()[world]

func _on_state_changed(state: int) -> void:
	_state_label.text = "Estado: %s" % GameManager.State.keys()[state]

func _on_health_damaged(_amount: float) -> void:
	_update_health()

func _on_health_died() -> void:
	_update_health()

## El numero de arriba a la derecha es el Meter Boost (0-100), no el contador de combo: el
## ComboTracker sigue vivo porque las armas leen su `hit_count`, pero ya no se dibuja.
func _on_boost_changed(current: float, _max_value: float) -> void:
	_boost_label.text = str(int(floor(current)))

func _on_double_jump_changed(_available: bool) -> void:
	_update_air_resource_icons()

func _on_airdash_changed(_available: bool) -> void:
	_update_air_resource_icons()

## Barra fina bajo la vida, creada por codigo: solo se ve mientras te estan pegando.
func _build_escape_bar() -> void:
	var row := get_node_or_null("Root/VBox/HealthRow")
	if row == null:
		return
	_escape_bar = ProgressBar.new()
	_escape_bar.name = "EscapeBar"
	_escape_bar.custom_minimum_size = ESCAPE_BAR_SIZE
	_escape_bar.show_percentage = false
	_escape_bar.min_value = 0.0
	_escape_bar.max_value = 1.0
	_escape_bar.visible = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = ESCAPE_BAR_COLOR
	_escape_bar.add_theme_stylebox_override("fill", fill)
	var parent := row.get_parent()
	parent.add_child(_escape_bar)
	parent.move_child(_escape_bar, row.get_index() + 1)

func _on_escape_fill_changed(current: float, maximum: float) -> void:
	if _escape_bar == null:
		return
	_escape_bar.max_value = maximum
	_escape_bar.value = current
	_escape_bar.visible = current > 0.0

## Llena: la barra se pinta de celeste y se ve llena mientras duran los i-frames.
func _on_escaped(_duration: float) -> void:
	if _escape_bar == null:
		return
	(_escape_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = ESCAPE_BAR_ACTIVE_COLOR
	_escape_bar.value = _escape_bar.max_value
	_escape_bar.visible = true

func _on_escape_ended() -> void:
	if _escape_bar == null:
		return
	(_escape_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = ESCAPE_BAR_COLOR
	_escape_bar.visible = false

func _update_health() -> void:
	if _health == null:
		return
	_health_bar.max_value = _health.max_health
	_health_bar.value = _health.current
	_health_label.text = "Vida: %d / %d" % [int(ceil(_health.current)), int(ceil(_health.max_health))]

func _on_meter_changed(current: float, max_bars: int) -> void:
	var safe_max := maxi(1, max_bars)
	if _meter_segments.size() != safe_max:
		_rebuild_meter(safe_max)
	for index in range(_meter_segments.size()):
		_meter_segments[index].value = clampf(current - float(index), 0.0, 1.0)
	# El meter puede bajar durante la carga (el sprint drena mientras cargás), así que el tramo
	# marcado se recalcula acá también: siempre cuelga del tope actual, no del que había al empezar.
	_update_meter_spend_overlays()

func _rebuild_meter(max_bars: int) -> void:
	for child in _meter_bars.get_children():
		child.queue_free()
	_meter_segments.clear()
	_meter_spend_overlays.clear()

	# Un solo StyleBox compartido por todos los segmentos: nadie lo muta, el latido del gasto vive
	# en los ColorRect de arriba. El color sale del tuning, igual que los del dash (World).
	var fill := StyleBoxFlat.new()
	fill.bg_color = World.visual_tuning.meter

	for index in range(max_bars):
		var segment := ProgressBar.new()
		segment.name = "MeterSegment%d" % (index + 1)
		segment.add_theme_stylebox_override("fill", fill)
		segment.min_value = 0.0
		segment.max_value = 1.0
		segment.value = 0.0
		segment.show_percentage = false
		segment.custom_minimum_size = Vector2(58.0, 14.0)
		segment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		segment.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_meter_bars.add_child(segment)
		_meter_segments.append(segment)

		# El marcador de gasto va POR ENCIMA del relleno del segmento y se posiciona por anchors,
		# no por píxeles: así el tramo marcado sigue siendo exacto sin importar cuánto mida la barra.
		var overlay := ColorRect.new()
		overlay.name = "MeterSpend%d" % (index + 1)
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.visible = false
		segment.add_child(overlay)
		_meter_spend_overlays.append(overlay)

## Cuánto va a costar el cargado en curso. Llega en 0 al soltar (o al bajar del umbral de carga):
## ahí se apaga el latido y el HUD deja de procesar.
func _on_charge_meter_preview_changed(bars: float, glow: Color) -> void:
	_spend_preview = bars
	if bars > 0.0:
		_spend_color = glow
	set_process(bars > 0.0)
	_update_meter_spend_overlays()

## Late el tramo marcado. El alpha es lo único animado: la posición ya la fijó el overlay.
func _process(_delta: float) -> void:
	var wave := 0.5 + 0.5 * sin(World.real_now() * TAU * METER_SPEND_PULSE_HZ)
	var alpha := lerpf(METER_SPEND_ALPHA_MIN, METER_SPEND_ALPHA_MAX, wave)
	for overlay in _meter_spend_overlays:
		if overlay.visible:
			overlay.color.a = alpha

## Marca el tramo del meter que el cargado se va a comer: se descuenta desde el TOPE hacia abajo,
## así que con 1.5 barras y un cargado de 1 el tramo arranca en 0.5 y tapa la mitad alta de la
## primera barra más la segunda entera — se ve exactamente lo que queda después de soltar.
func _update_meter_spend_overlays() -> void:
	if _meter == null:
		return
	var top := _meter.meter()
	var bottom := maxf(0.0, top - _spend_preview)
	for index in range(_meter_spend_overlays.size()):
		var overlay := _meter_spend_overlays[index]
		# Cada segmento cubre el rango [index, index + 1] del meter: recortamos el tramo contra él.
		var low := clampf(bottom - float(index), 0.0, 1.0)
		var high := clampf(top - float(index), 0.0, 1.0)
		overlay.visible = _spend_preview > 0.0 and high > low
		if not overlay.visible:
			continue
		overlay.anchor_left = low
		overlay.anchor_right = high
		overlay.anchor_top = 0.0
		overlay.anchor_bottom = 1.0
		overlay.offset_left = 0.0
		overlay.offset_right = 0.0
		overlay.offset_top = 0.0
		overlay.offset_bottom = 0.0
		overlay.color = Color(_spend_color.r, _spend_color.g, _spend_color.b, overlay.color.a)

## Un icono verde por dodge de suelo: encendidos los que quedan, apagados los gastados. Como el pool
## se recarga entero, los apagados se encienden todos juntos al cumplirse la ventana sin dashear.
func _on_dash_charges_changed(available: int, max_charges: int) -> void:
	if _dash_charge_icons.size() != max_charges:
		_rebuild_dash_charges(max_charges)
	for index in range(_dash_charge_icons.size()):
		_dash_charge_icons[index].color = World.COLOR_TRAVERSAL_DASH if index < available \
				else DASH_CHARGE_SPENT_COLOR

func _rebuild_dash_charges(max_charges: int) -> void:
	for icon in _dash_charge_icons:
		icon.queue_free()
	_dash_charge_icons.clear()

	for index in range(max_charges):
		var icon := ColorRect.new()
		icon.name = "DashChargeIcon%d" % (index + 1)
		icon.color = World.COLOR_TRAVERSAL_DASH
		icon.custom_minimum_size = DASH_CHARGE_ICON_SIZE
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dash_charge_row.add_child(icon)
		_dash_charge_icons.append(icon)

## Un icono morado por golpe de brazo: encendidos los que quedan, apagados los gastados. Mientras
## corre el cooldown quedan todos apagados y se encienden de golpe al recuperarse.
func _on_arm_taps_changed(available: int, max_taps: int) -> void:
	if _arm_tap_icons.size() != max_taps:
		_rebuild_arm_taps(max_taps)
	for index in range(_arm_tap_icons.size()):
		_arm_tap_icons[index].color = ARM_TAP_COLOR if index < available else ARM_TAP_SPENT_COLOR

func _rebuild_arm_taps(max_taps: int) -> void:
	for icon in _arm_tap_icons:
		icon.queue_free()
	_arm_tap_icons.clear()

	for index in range(max_taps):
		var icon := ColorRect.new()
		icon.name = "ArmTapIcon%d" % (index + 1)
		icon.color = ARM_TAP_COLOR
		icon.custom_minimum_size = ARM_TAP_ICON_SIZE
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_arm_tap_row.add_child(icon)
		_arm_tap_icons.append(icon)

func _update_air_resource_icons() -> void:
	if _player == null:
		_set_air_resource_icon(_double_jump_icon, false, Color(0.45, 0.95, 1.0))
		_set_air_resource_icon(_airdash_icon, false, World.COLOR_TRAVERSAL_DASH)
		return
	_set_air_resource_icon(_double_jump_icon, _player.has_double_jump(), Color(0.45, 0.95, 1.0))
	_set_air_resource_icon(_airdash_icon, _player.dash != null and _player.dash.can_airdash(),
			World.COLOR_TRAVERSAL_DASH)

func _set_air_resource_icon(icon: Label, available: bool, active_color: Color) -> void:
	if icon == null:
		return
	var target := active_color
	target.a = AIR_RESOURCE_ACTIVE_ALPHA if available else AIR_RESOURCE_INACTIVE_ALPHA
	icon.modulate = target if available else Color(0.32, 0.34, 0.36, target.a)

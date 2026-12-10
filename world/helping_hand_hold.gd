@tool
class_name HelpingHandHold extends Node3D
## Helping Hand HOLD (ver obsidian/Gameplay/Traversal/Helping Hand.md): la mano que te LLEVA.
##
## Se parece a la del pull (GreenJumpZone) —te busca con un zarcillo y te enganchas de la punta con
## L1— pero no comparte nada con ella: su busqueda, su zarcillo y su tuning son suyos.
##
## LAS DOS AREAS cuelgan debajo de la mano, partidas por su plano YZ local: el **inicio** hacia -X y
## el **final** hacia +X. Cada una es su propio tronco de piramide (largo hacia abajo, ancho desde el
## corte del medio hacia su lado, grosor sobre Z) y se edita por separado.
##
## EL RECORRIDO empieza donde te agarraste y termina donde termina la hitbox del final: la mano te
## gira alrededor de su eje Z local, a la distancia a la que te agarraste, por debajo de ella, hasta
## que el arco sale del area final. Agarrarte cerca del medio es un recorrido largo y desde el borde
## del inicio uno mas largo todavia; la mano es un organismo y SIEMPRE te lleva hasta el final, lo
## unico que cambia es la RAPIDEZ, que sale de la tuya al engancharte (`entry_speed_*` ->
## `swing_speed_*`, como el riel). Al llegar te suelta por la tangente. Con `bidirectional`, el final
## tambien te busca y te lleva al borde del inicio.
##
## Te quedas a la distancia a la que te agarraste: la mano sostiene la BOLA (la punta del zarcillo) y
## de la bola al jugador va la cuerda del Brazo (ver PlayerArmGrab._update_tether), asi se lee que el
## que esta agarrado es tu brazo. Mano, bola y jugador van siempre en linea.
##
## Ademas, con `travel_enabled`, la mano viaja hasta `destination` mientras te lleva.
##
## NO toma el cuerpo. El agarre del Brazo (PlayerArmGrab) es autoridad total y corta el wall slide;
## esta mano no: el jugador sigue siendo dueño de su ciclo fisico y la mano solo lo pone sobre el
## arco despues del move (ver `constrain`, que llama Player). Un wall slide sigue siendo wall slide.
##
## Se suelta sola al llegar al final, y antes si el jugador suelta L1 o salta (llevandose la salida),
## hace dash, se agarra de otra cosa, lo stunean, respawnea o la geometria lo frena lejos del arco.

const TetherTipScript := preload("res://world/green_jump_zone_tether_tip.gd")

enum HoldArea { NONE, START, END }

@export_group("Area inicio")
## Cuanto baja el area desde la mano, en metros.
@export_range(0.5, 60.0, 0.5, "suffix:m") var start_length := 15.0:
	set(value):
		start_length = value
		_refresh_debug()
## Cuanto se abre hacia su lado (-X) desde el corte del medio: junto a la mano y abajo del todo.
@export_range(0.0, 60.0, 0.25, "suffix:m") var start_near_width := 1.5:
	set(value):
		start_near_width = value
		_refresh_debug()
@export_range(0.0, 60.0, 0.25, "suffix:m") var start_far_width := 10.0:
	set(value):
		start_far_width = value
		_refresh_debug()
## Grosor total sobre Z: junto a la mano y abajo del todo.
@export_range(0.1, 60.0, 0.25, "suffix:m") var start_near_depth := 3.0:
	set(value):
		start_near_depth = value
		_refresh_debug()
@export_range(0.1, 60.0, 0.25, "suffix:m") var start_far_depth := 10.0:
	set(value):
		start_far_depth = value
		_refresh_debug()

@export_group("Area final")
## Cuanto baja el area desde la mano, en metros. El recorrido termina donde el arco sale de aca.
@export_range(0.5, 60.0, 0.5, "suffix:m") var end_length := 15.0:
	set(value):
		end_length = value
		_refresh_debug()
## Cuanto se abre hacia su lado (+X) desde el corte del medio: junto a la mano y abajo del todo.
@export_range(0.0, 60.0, 0.25, "suffix:m") var end_near_width := 1.5:
	set(value):
		end_near_width = value
		_refresh_debug()
@export_range(0.0, 60.0, 0.25, "suffix:m") var end_far_width := 10.0:
	set(value):
		end_far_width = value
		_refresh_debug()
## Grosor total sobre Z: junto a la mano y abajo del todo.
@export_range(0.1, 60.0, 0.25, "suffix:m") var end_near_depth := 3.0:
	set(value):
		end_near_depth = value
		_refresh_debug()
@export_range(0.1, 60.0, 0.25, "suffix:m") var end_far_depth := 10.0:
	set(value):
		end_far_depth = value
		_refresh_debug()
## Si el final tambien te busca, y desde ahi te lleva hasta el borde del inicio.
@export var bidirectional := true

@export_group("Columpio")
## Rapidez del jugador al engancharse que cuenta como minima y como maxima, en m/s.
@export_range(0.0, 60.0, 0.5, "suffix:m/s") var entry_speed_min := 3.0
@export_range(0.0, 60.0, 0.5, "suffix:m/s") var entry_speed_max := 25.0
## Rapidez del recorrido a lo largo del arco: la minima con la rapidez de entrada minima (o menos) y
## la maxima con la maxima (o mas).
@export_range(0.5, 60.0, 0.5, "suffix:m/s") var swing_speed_min := 10.0
@export_range(0.5, 60.0, 0.5, "suffix:m/s") var swing_speed_max := 22.0
## Aceleracion del recorrido, siempre: arranca a la rapidez de arriba y gana esto por segundo.
@export_range(0.0, 200.0, 1.0, "suffix:m/s²") var swing_acceleration := 60.0
## Rapidez con que sales por la tangente al llegar al final (o al saltar en pleno arco): la minima
## con la rapidez de entrada minima (o menos) y la maxima con la maxima (o mas).
@export_range(0.0, 60.0, 0.5, "suffix:m/s") var exit_speed_min := 10.0
@export_range(0.0, 60.0, 0.5, "suffix:m/s") var exit_speed_max := 20.0
## Largo minimo de la cuerda del Brazo, de la bola a ti. La punta que te busca se frena a esta
## distancia, asi siempre se ve el brazo agarrado de la bola y no la mano pegada al cuerpo.
@export_range(0.0, 10.0, 0.1, "suffix:m") var arm_min_length := 2.0
## Si la geometria frena al jugador y queda esta distancia mas lejos del arco, se suelta: arrastrarlo
## contra una pared no lleva a ningun lado.
@export_range(0.5, 10.0, 0.5, "suffix:m") var break_distance := 3.0
## Tras soltarte, cuanto tarda en volver a buscar.
@export_range(0.0, 3.0, 0.05, "suffix:s") var cooldown := 0.3

@export_group("Zarcillo")
## Hasta donde llega la punta que te busca.
@export_range(1.0, 60.0, 0.5, "suffix:m") var tether_max_length := 15.0
## Largo del zarcillo en reposo, y cuanto y que tan rapido se mece.
@export_range(0.5, 15.0, 0.5, "suffix:m") var idle_length := 2.5
@export_range(0.0, 3.0, 0.1, "suffix:m") var idle_wander_amplitude := 1.0
@export_range(0.1, 5.0, 0.1) var idle_wander_speed := 1.6
## Lo que tarda en ir del reposo a buscarte, y en volver.
@export_range(0.05, 1.0, 0.05, "suffix:s") var seek_time := 0.2
@export_range(0.05, 1.0, 0.05, "suffix:s") var return_time := 0.35
## Si el zarcillo se corta contra la geometria, y a cuanto de ella queda la punta.
@export var blocked_by_walls := true
@export_range(0.01, 0.5, 0.01, "suffix:m") var wall_margin := 0.1
@export var color := Color(0.75686276, 0.99607843, 0.101960786)
@export var emission := Color(0.5764706, 0.75686276, 0.078431375)
@export_range(0.02, 0.5, 0.01, "suffix:m") var tether_width := 0.15
@export_range(4, 32, 2) var tether_segments := 14
@export_range(0.5, 5.0, 0.1) var tether_brightness := 2.0
@export_range(0.0, 1.0, 0.05) var tether_wave_amplitude := 0.15

@export_group("Viaje")
## Si la mano ademas viaja hasta `destination` mientras te lleva. El import lo prende solo si el
## marcador de Blender tiene un hijo `destino`.
@export var travel_enabled := false
## Hacia donde viaja la mano, en coordenadas LOCALES (lo pone el import desde el Empty `destino`).
@export var destination := Vector3(0.0, 0.0, -8.0)
## Rapidez del viaje de la mano, en m/s (Custom Property `velocidad` en Blender).
@export_range(0.5, 60.0, 0.5, "suffix:m/s") var speed := 8.0
## Tramo de arranque y de frenada del viaje, en segundos: sin esto la mano pega el tiron de golpe.
@export_range(0.0, 2.0, 0.05, "suffix:s") var ease_seconds := 0.3

@export_group("Debug")
## Dibuja las dos areas: el inicio en verde y el final en amarillo.
@export var show_areas_in_editor := true:
	set(value):
		show_areas_in_editor = value
		_refresh_debug()
@export var show_areas_in_game := true

const START_DEBUG_COLOR := Color(0.45, 1.0, 0.2, 0.6)
const END_DEBUG_COLOR := Color(1.0, 0.8, 0.15, 0.6)

## Donde nacio la mano (global) y hacia donde viaja. Se fijan al arrancar: la mano se mueve, sus dos
## extremos no.
var _home := Vector3.ZERO
var _away := Vector3.ZERO
var _at_away := false
var _travelling := false
var _travel_from := Vector3.ZERO
var _travel_to := Vector3.ZERO
var _travel_length := 0.0
var _travelled := 0.0

var _tip: ArmInteractable
var _tether: VfxTether
var _debug_mesh: MeshInstance3D
var _seek_weight := 0.0
var _last_release_time := -999.0
## El area por la que entro el jugador: decide el sentido del recorrido aunque al engancharse ya este
## pisando la otra. Se olvida al salir de las dos y al soltarte.
var _entered_area := HoldArea.NONE

var _held: Player
## El arco, en el marco local de la mano: gira alrededor de Z, de `_angle_start` a `_angle_end`
## (0 = justo debajo, positivo hacia el final), a `_radius` del eje y con el Z fijo en `_offset_z`.
## `_swung` son los metros ya recorridos de `_arc_length`.
var _radius := 1.0
var _offset_z := 0.0
var _angle_start := 0.0
var _angle_end := 0.0
var _angle := 0.0
var _arc_length := 0.0
var _swung := 0.0
var _swing_speed := 0.0
var _exit_speed := 0.0
var _ball_distance := 0.0
var _swing_dir := Vector3.DOWN
## Velocidad real del cuerpo colgado: es la que se lleva al soltarse si no hay tangente.
var _body_velocity := Vector3.ZERO


func _ready() -> void:
	_refresh_debug()
	if Engine.is_editor_hint():
		return
	_home = global_position
	_away = global_transform * destination
	_ensure_tether_nodes()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if _travelling:
		_advance_travel(delta)
	if _held != null:
		# Con dash, agarre o Mover el Player corta su frame antes del move y no llama a `constrain`: se
		# mira aca tambien, o al terminar el dash lo volveria a poner en el arco.
		if _wants_release(_held):
			release(_carries_out(_held))
		return
	_update_search(delta)


## True mientras lleva a alguien. Lo lee la punta para no ofrecerse dos veces.
func is_pulling_player() -> bool:
	return _held != null


## De donde brota el zarcillo y alrededor de que gira el recorrido.
func pivot_position() -> Vector3:
	return global_position


## Donde la mano sostiene la bola. De ahi al jugador va la cuerda del Brazo.
func ball_position() -> Vector3:
	return pivot_position() + _swing_dir * _ball_distance


## En que area esta un punto global: el inicio, el final (solo si es `bidirectional`) o ninguna.
func area_at(world_point: Vector3) -> HoldArea:
	var local := global_transform.affine_inverse() * world_point
	if _inside(HoldArea.START, local, true):
		return HoldArea.START
	if bidirectional and _inside(HoldArea.END, local, true):
		return HoldArea.END
	return HoldArea.NONE


# --- Busqueda -------------------------------------------------------------------------------------

func _update_search(delta: float) -> void:
	_ensure_tether_nodes()
	var player := get_tree().get_first_node_in_group("player") as Player
	var area := HoldArea.NONE
	if player != null:
		area = area_at(player.global_position + Vector3.UP)
	if area == HoldArea.NONE:
		_entered_area = HoldArea.NONE
	elif _entered_area == HoldArea.NONE:
		_entered_area = area
	var seeking := area != HoldArea.NONE and World.real_now() >= _last_release_time + cooldown
	var rate := delta / maxf(0.01, seek_time if seeking else return_time)
	_seek_weight = move_toward(_seek_weight, 1.0 if seeking else 0.0, rate)
	var pivot := pivot_position()
	var tip := _idle_tip_position(pivot)
	if _seek_weight > 0.001 and player != null:
		tip = tip.lerp(_seek_tip_position(pivot, player), smoothstep(0.0, 1.0, _seek_weight))
	_tip.visible = true
	_tip.global_position = tip
	_tether.visible = true
	_tether.wave_up = global_transform.basis.z.normalized()
	_tether.update_tether(pivot, tip, 1.0)


## En reposo el zarcillo cuelga y se mece.
func _idle_tip_position(pivot: Vector3) -> Vector3:
	var now := World.real_now() * idle_wander_speed
	var sway_x := (sin(now) * 0.7 + sin(now * 2.3) * 0.3) * idle_wander_amplitude
	var sway_z := (cos(now * 1.2) * 0.7 + sin(now * 2.9) * 0.3) * idle_wander_amplitude
	var dir := (global_transform.basis * Vector3(sway_x, -idle_length, sway_z)).normalized()
	return _clip(pivot, pivot + dir * idle_length)


## La punta que te busca se frena `arm_min_length` antes de llegarte: el que la agarra es el Brazo.
func _seek_tip_position(pivot: Vector3, player: Player) -> Vector3:
	var to_player := player.global_position + Vector3.UP - pivot
	var reach := minf(to_player.length() - arm_min_length, tether_max_length)
	if reach <= 0.0 or to_player.length_squared() < 0.0001:
		return pivot
	return _clip(pivot, pivot + to_player.normalized() * reach)


func _clip(from: Vector3, to: Vector3) -> Vector3:
	if not blocked_by_walls or not is_inside_tree():
		return to
	var query := PhysicsRayQueryParameters3D.create(from, to, World.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return to
	return (hit.position as Vector3) + (hit.normal as Vector3) * wall_margin


func _ensure_tether_nodes() -> void:
	if _tip == null:
		_tip = TetherTipScript.new() as ArmInteractable
		_tip.name = "TetherTip"
		_tip.set("zone", self)
		_tip.visible = false
		add_child(_tip)
	if _tether == null:
		_tether = VfxTether.new()
		_tether.name = "Tether"
		_tether.visible = false
		add_child(_tether)
		var look := TraversalBlockTuning.new()
		look.tether_width = tether_width
		look.tether_segments = tether_segments
		look.tether_brightness = tether_brightness
		look.tether_wave_amplitude = tether_wave_amplitude
		look.tether_fade_at_block = 0.05
		look.tether_fade_at_player = 0.05
		_tether.configure(look)
		_tether.set_colors(color, emission)


# --- Areas ----------------------------------------------------------------------------------------

## [largo, ancho cerca, ancho lejos, grosor cerca, grosor lejos] de un area.
func _area(side: HoldArea) -> PackedFloat32Array:
	if side == HoldArea.START:
		return PackedFloat32Array([start_length, start_near_width, start_far_width,
				start_near_depth, start_far_depth])
	return PackedFloat32Array([end_length, end_near_width, end_far_width, end_near_depth, end_far_depth])


## El inicio esta hacia -X y el final hacia +X; las dos bajan por -Y.
func _side_sign(side: HoldArea) -> float:
	return -1.0 if side == HoldArea.START else 1.0


## Si un punto LOCAL esta dentro de un area. Sin `check_depth` solo mira el perfil XY: el recorrido
## gira sobre Z y su final se mide en ese perfil.
func _inside(side: HoldArea, local: Vector3, check_depth: bool) -> bool:
	var a := _area(side)
	var down := -local.y
	if down < 0.0 or down > a[0]:
		return false
	var ratio := down / maxf(0.01, a[0])
	var out := local.x * _side_sign(side)
	if out < 0.0 or out > lerpf(a[1], a[2], ratio):
		return false
	return not check_depth or absf(local.z) <= lerpf(a[3], a[4], ratio) * 0.5


# --- El recorrido ---------------------------------------------------------------------------------

## La punta fue enganchada con L1 (ver GreenJumpZoneTetherTip.interact). Arma el recorrido: desde donde
## estas hasta donde el arco sale del area del otro lado, y la rapidez sale de la tuya.
func on_tether_tip_interacted(player: Node3D, tip_source: Node3D = null) -> void:
	var target := player as Player
	if target == null or _held != null:
		return
	var pivot := pivot_position()
	var offset := target.global_position - pivot
	if offset.length_squared() < 0.0001:
		return
	var local := global_transform.affine_inverse() * target.global_position
	_held = target
	# Te quedas a la distancia a la que te agarraste: el arco mide exacto eso, sin topes.
	_radius = Vector2(local.x, local.y).length()
	_offset_z = local.z
	_angle_start = atan2(local.x, -local.y)
	# El sentido lo decide el area por la que entraste, no donde estas: entrar por el inicio y
	# engancharte ya pisando el final igual te lleva al final. Sin memoria (te enganchaste sin pasar
	# por un area), decide el lado en que estas.
	var entered := _entered_area
	if entered == HoldArea.NONE:
		entered = HoldArea.END if local.x > 0.0 else HoldArea.START
	var toward := HoldArea.START if bidirectional and entered == HoldArea.END else HoldArea.END
	_angle_end = _end_angle(toward)
	# Si ya estabas mas alla del borde no hay recorrido: te suelta en el acto.
	if (_angle_end - _angle_start) * _side_sign(toward) < 0.0:
		_angle_end = _angle_start
	_angle = _angle_start
	_arc_length = absf(_angle_end - _angle_start) * _radius
	_swung = 0.0
	var tip_point := tip_source.global_position if tip_source != null else pivot
	_ball_distance = clampf(pivot.distance_to(tip_point), 0.0, maxf(0.0, offset.length() - arm_min_length))
	_swing_dir = offset.normalized()
	var entry := inverse_lerp(entry_speed_min, maxf(entry_speed_min + 0.01, entry_speed_max),
			target.velocity.length())
	entry = clampf(entry, 0.0, 1.0)
	_swing_speed = lerpf(swing_speed_min, swing_speed_max, entry)
	_exit_speed = lerpf(exit_speed_min, exit_speed_max, entry)
	_body_velocity = target.velocity
	target.holder = self
	if not target.respawned.is_connected(_on_held_respawned):
		target.respawned.connect(_on_held_respawned)
	if travel_enabled and not _travelling:
		_travelling = true
		_travel_from = global_position
		_travel_to = _home if _at_away else _away
		_travel_length = _travel_from.distance_to(_travel_to)
		_travelled = 0.0


## El angulo donde el arco (a `_radius`) sale del area `toward`: el ultimo punto del arco que todavia
## esta adentro, barriendo desde abajo hacia su lado. Si el arco no la toca nunca (el area es mas
## corta que tu distancia), el final es tu espejo.
func _end_angle(toward: HoldArea) -> float:
	var toward_sign := _side_sign(toward)
	var step := deg_to_rad(0.5)
	var last_inside := -1.0
	var angle := 0.0
	while angle <= PI * 0.5 + 0.0001:
		var point := Vector3(toward_sign * _radius * sin(angle), -_radius * cos(angle), 0.0)
		if _inside(toward, point, false):
			last_inside = angle
		elif last_inside >= 0.0:
			break
		angle += step
	if last_inside < 0.0:
		return -_angle_start
	return toward_sign * last_inside


func _arc_point(angle: float) -> Vector3:
	return global_transform * Vector3(_radius * sin(angle), -_radius * cos(angle), _offset_z)


## Lo llama Player despues de su move: te pone sobre el arco. El jugador ya corrio TODO su ciclo
## (wall slide incluido) y aca solo se corrige donde quedo, asi que ningun estado suyo se corta.
func constrain(player: Player) -> void:
	if player != _held:
		return
	if _wants_release(player):
		release(_carries_out(player))
		return
	var delta := get_physics_process_delta_time()
	if delta <= 0.0:
		return
	_swing_speed += swing_acceleration * delta
	_swung = minf(_arc_length, _swung + _swing_speed * delta)
	var progress := _swung / _arc_length if _arc_length > 0.001 else 1.0
	_angle = lerpf(_angle_start, _angle_end, progress)
	var target := _arc_point(_angle)
	var before := player.global_position
	# Deslizando contra lo que toque: un solo move_and_collide se frena entero apenas roza el piso o
	# la pared del wall slide, y la mano se iria sin el.
	var motion := target - player.global_position
	for i in 4:
		var collision := player.move_and_collide(motion)
		if collision == null:
			break
		motion = collision.get_remainder().slide(collision.get_normal())
		if motion.length_squared() < 0.000001:
			break
	if player.global_position.distance_to(target) > break_distance:
		release(false)
		return
	_body_velocity = (player.global_position - before) / delta
	# En un wall slide el slide sigue vivo, pero el rumbo es el de la mano: si no, el encare se iria a
	# plomo con la caida propia del slide, que nadie esta corriendo.
	if player.wall_slide.is_sliding:
		player.wall_slide.carry(_body_velocity)
	# La mano sostiene: la gravedad del jugador no se acumula mientras lo lleva.
	player.vertical_velocity = 0.0
	player.bump_velocity = Vector3.ZERO
	var pivot := pivot_position()
	var to_player := player.global_position - pivot
	if to_player.length_squared() > 0.0001:
		_swing_dir = to_player.normalized()
	_draw_held_tether(pivot)
	if progress >= 1.0:
		release(true)


## Suelta al jugador donde este y la mano vuelve a buscar tras `cooldown`. `carry` le deja la salida
## por la tangente: al llegar al final, al soltar L1 y al saltar en pleno arco. Por dash, otro agarre
## o stun no: eso ya decidio su velocidad.
func release(carry := false) -> void:
	if _held == null:
		return
	var player := _held
	_held = null
	_last_release_time = World.real_now()
	_seek_weight = 0.0
	_entered_area = HoldArea.NONE
	if not is_instance_valid(player):
		return
	if player.holder == self:
		player.holder = null
	if player.respawned.is_connected(_on_held_respawned):
		player.respawned.disconnect(_on_held_respawned)
	if carry:
		var exit := _exit_velocity()
		if player.wall_slide.is_sliding:
			# En la pared el slide es el que manda la velocidad: se le entrega la salida a el, si no
			# su propia rampa la pisaria y saldrias lento.
			player.wall_slide.launch_along(exit)
			return
		player.set_momentum(Vector3(exit.x, 0.0, exit.z))
		# Saltando, la vertical es del salto; al llegar al final, la del arco.
		player.vertical_velocity = maxf(player.vertical_velocity, exit.y)


## Por la tangente del arco, hacia el final, a la rapidez de salida. Sin recorrido (ya estabas en
## el borde) no hay tangente: queda lo que el cuerpo traia.
func _exit_velocity() -> Vector3:
	if _arc_length <= 0.001:
		return _body_velocity
	var direction := signf(_angle_end - _angle_start)
	var tangent := global_transform.basis * (Vector3(cos(_angle), sin(_angle), 0.0) * direction)
	return tangent.normalized() * _exit_speed


## Si soltarte te deja la salida por la tangente. Soltar L1 si: te sueltas donde estes, con la salida
## puesta. El salto en pleno arco tambien, salvo en un wall slide: ahi el salto es el rebote de la
## pared y la mano no le pisa la direccion.
func _carries_out(player: Player) -> bool:
	if _let_go():
		return true
	return Input.is_action_just_pressed(&"jump") and not player.wall_slide.is_sliding


## Soltaste L1: el Brazo ya no esta agarrado de la bola.
func _let_go() -> bool:
	return not Input.is_action_pressed(&"arm_attack")


## Lo que el jugador hace por su cuenta y lo saca de la mano. No se corta nada de lo suyo: el salto,
## el dash o el otro agarre ya salieron por su lado, la mano solo deja de sostenerlo.
func _wants_release(player: Player) -> bool:
	if not is_instance_valid(player) or player.is_stunned():
		return true
	if Input.is_action_just_pressed(&"jump") or _let_go():
		return true
	return player.dash.is_dashing or player.arm_grab.is_grabbing() or player.pusher.is_pushing() \
			or (player.mover.is_moving() and player.mover.is_total())


func _on_held_respawned(_offset: Vector3) -> void:
	release(false)


## Viaje de la mano: arranca y frena en `ease_seconds`, crucero a `speed`. Sigue aunque ya te haya
## soltado: el organismo termina su recorrido. El siguiente enganche la lleva de vuelta.
func _advance_travel(delta: float) -> void:
	var current_speed := speed
	if ease_seconds > 0.0:
		var ramp := speed * ease_seconds * 0.5  # metros que se van en arrancar (y en frenar)
		var left := _travel_length - _travelled
		var start := sqrt(clampf(_travelled / maxf(0.001, ramp), 0.0, 1.0))
		var stop := sqrt(clampf(left / maxf(0.001, ramp), 0.0, 1.0))
		current_speed = speed * maxf(0.15, minf(start, stop))
	_travelled = minf(_travel_length, _travelled + current_speed * delta)
	global_position = _travel_from.move_toward(_travel_to, _travelled)
	if _travelled >= _travel_length - 0.001:
		_travelling = false
		_at_away = _travel_to.is_equal_approx(_away)


## El zarcillo de la mano a la bola. De la bola al jugador lo dibuja el Brazo.
func _draw_held_tether(pivot: Vector3) -> void:
	var ball := ball_position()
	_tip.visible = true
	_tip.global_position = ball
	_tether.visible = true
	_tether.wave_up = global_transform.basis.z.normalized()
	_tether.update_tether(pivot, ball, 1.0)


# --- Debug ----------------------------------------------------------------------------------------

## Las dos areas en lineas: el inicio en verde, el final en amarillo.
func _refresh_debug() -> void:
	if not is_node_ready():
		return
	var should_show := show_areas_in_editor if Engine.is_editor_hint() else show_areas_in_game
	if _debug_mesh == null:
		_debug_mesh = MeshInstance3D.new()
		_debug_mesh.name = "AreasDebug"
		_debug_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		_debug_mesh.material_override = mat
		add_child(_debug_mesh)
	_debug_mesh.visible = should_show
	if not should_show:
		return
	# Se arma entero de una vez: es una malla de lineas con color por vertice, sin estado a medias.
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	_add_area_lines(points, colors, HoldArea.START, START_DEBUG_COLOR)
	_add_area_lines(points, colors, HoldArea.END, END_DEBUG_COLOR)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	_debug_mesh.mesh = mesh


func _add_area_lines(points: PackedVector3Array, colors: PackedColorArray, side: HoldArea,
		line_color: Color) -> void:
	var a := _area(side)
	var side_sign := _side_sign(side)
	var corners: Array[Vector3] = []
	for level: int in 2:
		var down := a[0] * level
		var w := a[1 + level] * side_sign
		var d := a[3 + level] * 0.5
		corners.append_array([Vector3(0.0, -down, -d), Vector3(w, -down, -d),
				Vector3(w, -down, d), Vector3(0.0, -down, d)])
	for i in 4:
		for edge: Array in [[i, (i + 1) % 4], [4 + i, 4 + (i + 1) % 4], [i, 4 + i]]:
			points.append(corners[edge[0]])
			points.append(corners[edge[1]])
			colors.append(line_color)
			colors.append(line_color)

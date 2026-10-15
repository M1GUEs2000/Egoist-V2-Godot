@tool
class_name HelpingHandHold extends Node3D
## Helping Hand HOLD (ver obsidian/Gameplay/Traversal/Helping Hand.md): la mano que te SOSTIENE.
##
## Busca al jugador igual que la del pull (zarcillo en reposo que se estira hacia el cuando entra en
## alcance), pero al engancharla con L1 no te jala: quedas COLGADO del zarcillo, como un pendulo, y
## la que viaja es la MANO, desde su eje hasta `destination` a `speed`. El largo de la cuerda es la
## distancia a la que la enganchaste; la gravedad te mece y el viaje te deja rezagado, inclinado en
## contra del movimiento. Al llegar te suelta con el impulso que traias y se queda ahi meciendose; el
## siguiente enganche la lleva de vuelta a donde nacio.
##
## NO toma el cuerpo. El agarre del Brazo (PlayerArmGrab) es autoridad total y corta el wall slide;
## esta mano no: el jugador sigue siendo dueño de su ciclo fisico —wall slide, animacion, estados— y
## la mano solo lo devuelve a la punta de su cuerda despues del move (ver `constrain`, que llama
## Player). Por eso un wall slide no se corta: sigue deslizando, pero colgado y llevado por la mano.
##
## Se suelta sola al llegar, y antes si el jugador salta, hace dash, se agarra de otra cosa, lo
## stunean, respawnea o la geometria lo deja demasiado lejos de la mano.

const TetherTipScript := preload("res://world/green_jump_zone_tether_tip.gd")
## Techo de la velocidad del vaiven (unidades de direccion por segundo): red de seguridad, no feel.
const MAX_SWING_SPEED := 12.0

## Hacia donde viaja la mano al sostenerte, en coordenadas LOCALES (lo pone el import desde el Empty
## `destino`).
@export var destination := Vector3(0.0, 0.0, -8.0)
## Rapidez del viaje de la mano, en m/s (Custom Property `velocidad` en Blender).
@export_range(0.5, 60.0, 0.5, "suffix:m/s") var speed := 8.0
## Tramo de arranque y de frenada del viaje, en segundos: sin esto la mano pega el tiron de golpe.
@export_range(0.0, 2.0, 0.05, "suffix:s") var ease_seconds := 0.3

@export_group("Busqueda")
## Distancia desde la mano a la que detecta al jugador y empieza a estirarse hacia el.
@export_range(1.0, 60.0, 0.5, "suffix:m") var search_radius := 15.0
## Largo maximo del zarcillo hacia el jugador.
@export_range(1.0, 30.0, 0.5, "suffix:m") var tether_max_length := 10.0
## Cuanto tarda en pasar del reposo a apuntarle al jugador, y en volver.
@export_range(0.05, 2.0, 0.05, "suffix:s") var seek_transition_time := 0.2
@export_range(0.05, 2.0, 0.05, "suffix:s") var return_transition_time := 0.35
## Margen que deja el zarcillo contra una pared que lo corta.
@export_range(0.0, 1.0, 0.05, "suffix:m") var tether_wall_margin := 0.2

@export_group("Reposo")
## Largo del zarcillo en reposo, y como se mece (velocidad angular y amplitud).
@export_range(0.5, 10.0, 0.1, "suffix:m") var idle_tether_length := 3.0
@export_range(0.1, 6.0, 0.1) var idle_wander_speed := 1.6
@export_range(0.0, 4.0, 0.1, "suffix:m") var idle_wander_amplitude := 1.2

@export_group("Pendulo")
## Cuanto de la gravedad del jugador mece el pendulo. 1 = la de siempre; mas, se mece mas rapido.
@export_range(0.0, 3.0, 0.05) var swing_gravity_scale := 1.0
## Cuanto se rezaga el cuerpo mientras la mano viaja: inclina la cuerda en contra del viaje. 0 = cuelga
## a plomo aunque la mano corra. Es feel, no fisica (igual que el cuelgue de PlayerArmGrab).
@export_range(0.0, 3.0, 0.05) var swing_inertia := 1.0
## Cuanto se apaga el vaiven. 0 = se mece para siempre.
@export_range(0.0, 6.0, 0.05) var swing_damping := 0.6
## Topes del largo de la cuerda: se toma la distancia al engancharla, recortada a esto.
@export_range(0.5, 10.0, 0.1, "suffix:m") var rope_min_length := 2.0
@export_range(0.5, 30.0, 0.5, "suffix:m") var rope_max_length := 10.0

@export_group("Sostener")
## Si la geometria frena al jugador y queda esta distancia mas lejos de lo que lo sostiene la mano,
## se suelta: arrastrarlo contra una pared no lleva a ningun lado.
@export_range(0.5, 10.0, 0.5, "suffix:m") var break_distance := 3.0
## Segundos sin poder volver a engancharla despues de que suelta.
@export_range(0.0, 3.0, 0.05, "suffix:s") var regrab_cooldown := 0.5

@export_group("Presentacion")
@export var color := Color(0.35, 1.0, 0.45)
@export var emission := Color(0.2, 0.85, 0.3)
@export_range(0.02, 0.5, 0.01, "suffix:m") var tether_width := 0.12

## Donde nacio la mano (global) y hacia donde viaja ahora. Los dos extremos del recorrido se fijan al
## arrancar el juego: la mano se mueve, su punto de partida no.
var _home := Vector3.ZERO
var _away := Vector3.ZERO
var _at_away := false
var _travel_from := Vector3.ZERO
var _travel_to := Vector3.ZERO
var _travel_length := 0.0
var _travelled := 0.0

var _held: Player
## El pendulo: largo de la cuerda, su direccion actual (de la mano al cuerpo) y la velocidad de esa
## direccion. Se integra la DIRECCION, asi la cuerda nunca se estira (igual que PlayerArmGrab).
var _rope_length := 1.0
var _swing_dir := Vector3.DOWN
var _swing_velocity := Vector3.ZERO
var _pivot_previous := Vector3.ZERO
## Velocidad real del cuerpo colgado: es la que se lleva al soltarse en el destino.
var _body_velocity := Vector3.ZERO
var _seek_weight := 0.0
var _cooldown_until := -999.0

var _tip: ArmInteractable
var _tether: VfxTether
@onready var _body: MeshInstance3D = get_node_or_null(^"Body")


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_home = global_position
	_away = global_transform * destination
	_tip = TetherTipScript.new() as ArmInteractable
	_tip.name = "TetherTip"
	_tip.set("zone", self)
	add_child(_tip)
	_tip.top_level = true
	_tether = VfxTether.new()
	_tether.name = "Tether"
	add_child(_tether)
	var look := TraversalBlockTuning.new()
	look.tether_width = tether_width
	look.tether_fade_at_block = 0.05
	look.tether_fade_at_player = 0.05
	_tether.configure(look)
	_tether.set_colors(color, emission)
	_paint_body()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if _held != null:
		_advance_travel(delta)
		return
	_update_idle_tether(delta)


## True mientras sostiene a alguien. Lo lee la punta para no ofrecerse dos veces.
func is_pulling_player() -> bool:
	return _held != null


## La punta del zarcillo fue enganchada con L1 (ver GreenJumpZoneTetherTip.interact).
func on_tether_tip_interacted(player: Node3D, _tip_source: Node3D = null) -> void:
	var target := player as Player
	if target == null or _held != null or World.real_now() < _cooldown_until:
		return
	_held = target
	var offset := target.global_position - global_position
	_rope_length = clampf(offset.length(), rope_min_length, maxf(rope_min_length, rope_max_length))
	_swing_dir = offset.normalized() if offset.length_squared() > 0.0001 else Vector3.DOWN
	# Lo que traias se vuelve vaiven: llegar lanzado te columpia.
	var incoming := target.velocity
	_swing_velocity = (incoming - _swing_dir * incoming.dot(_swing_dir)) / _rope_length
	_pivot_previous = global_position
	_body_velocity = incoming
	_travel_from = global_position
	_travel_to = _home if _at_away else _away
	_travel_length = _travel_from.distance_to(_travel_to)
	_travelled = 0.0
	target.holder = self
	if not target.respawned.is_connected(_on_held_respawned):
		target.respawned.connect(_on_held_respawned)
	target.arm_grab.spawn_grab_star(_tip.global_position)


## Lo llama Player despues de su move: el pendulo. El jugador ya corrio TODO su ciclo (wall slide
## incluido) y aca solo se lo devuelve a la punta de la cuerda, asi que ningun estado suyo se corta.
func constrain(player: Player) -> void:
	if player != _held:
		return
	if _wants_release(player):
		release()
		return
	var delta := get_physics_process_delta_time()
	if delta <= 0.0:
		return
	var before := player.global_position
	_advance_swing(player, delta)
	var target := global_position + _swing_dir * _rope_length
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
		release()
		return
	# Lo que la geometria freno no sigue empujando: la direccion y su velocidad salen de donde el
	# cuerpo QUEDO, no de donde queria ir.
	var actual := player.global_position - global_position
	if actual.length_squared() > 0.0001:
		var actual_dir := actual.normalized()
		var swung := (actual_dir - _swing_dir) / delta
		if swung.length_squared() > 0.000001:
			_swing_velocity = swung - actual_dir * swung.dot(actual_dir)
		_swing_dir = actual_dir
	_body_velocity = (player.global_position - before) / delta
	# La cuerda sostiene: la gravedad del jugador no se acumula mientras cuelga, el pendulo ya la usa.
	player.vertical_velocity = 0.0
	player.bump_velocity = Vector3.ZERO
	_draw_held_tether()


## Gravedad real del pendulo (la del jugador, tangencial a la cuerda), el rezago contra el viaje de la
## mano y el rozamiento. Medido contra la VELOCIDAD de la mano y no su aceleracion, la inclinacion se
## sostiene todo el viaje en vez de volver a plomo apenas agarra ritmo.
func _advance_swing(player: Player, delta: float) -> void:
	var pivot_velocity := (global_position - _pivot_previous) / delta
	_pivot_previous = global_position
	var gravity := Vector3.UP * player.tuning.gravity * swing_gravity_scale
	var accel := (gravity - _swing_dir * gravity.dot(_swing_dir)) / _rope_length
	accel -= pivot_velocity * (swing_inertia / _rope_length)
	accel -= _swing_velocity * swing_damping
	_swing_velocity += accel * delta
	_swing_velocity -= _swing_dir * _swing_velocity.dot(_swing_dir)
	_swing_velocity = _swing_velocity.limit_length(MAX_SWING_SPEED)
	var swung := _swing_dir + _swing_velocity * delta
	_swing_dir = swung.normalized() if swung.length_squared() > 0.0001 else Vector3.DOWN


## Suelta al jugador donde este. La mano se queda donde llego (o a mitad de camino) meciendose.
## `carry` le deja el impulso del pendulo: solo al llegar al destino. Si se solto por algo suyo
## (salto, dash, otro agarre) eso ya decidio su velocidad y no se pisa.
func release(carry := false) -> void:
	if _held == null:
		return
	var player := _held
	_held = null
	_cooldown_until = World.real_now() + regrab_cooldown
	_seek_weight = 0.0
	if is_instance_valid(player):
		if player.holder == self:
			player.holder = null
		if player.respawned.is_connected(_on_held_respawned):
			player.respawned.disconnect(_on_held_respawned)
		if carry:
			player.set_momentum(Vector3(_body_velocity.x, 0.0, _body_velocity.z))
			player.vertical_velocity = _body_velocity.y


## Lo que el jugador hace por su cuenta y lo saca de la mano. No se corta nada de lo suyo: el salto,
## el dash o el otro agarre ya salieron por su lado, la mano solo deja de clavarlo.
func _wants_release(player: Player) -> bool:
	if not is_instance_valid(player) or player.is_stunned():
		return true
	if Input.is_action_just_pressed(&"jump"):
		return true
	return player.dash.is_dashing or player.arm_grab.is_grabbing() or player.pusher.is_pushing() \
			or (player.mover.is_moving() and player.mover.is_total())


func _on_held_respawned(_offset: Vector3) -> void:
	release()


## Viaje de la mano: arranca y frena en `ease_seconds`, crucero a `speed`. Al llegar suelta.
func _advance_travel(delta: float) -> void:
	# Se mira tambien aca y no solo en `constrain`: con dash, agarre o Mover el Player corta su frame
	# antes del move y no llama a la mano. Sin esto, al terminar el dash lo volveria a clavar.
	if _held != null and _wants_release(_held):
		release()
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
		_at_away = _travel_to.is_equal_approx(_away)
		release(true)
	if _held == null:
		_update_idle_tether(delta)


func _draw_held_tether() -> void:
	var grip := _held.global_position + Vector3.UP
	_tip.global_position = grip
	_tip.visible = true
	_tether.visible = true
	_tether.update_tether(global_position, grip, 1.0)


## Reposo meciendose, o estirado hacia el jugador si entro en alcance (mismo ciclo que el pull).
func _update_idle_tether(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	var seeking := false
	if player != null and World.real_now() >= _cooldown_until:
		seeking = global_position.distance_to(player.global_position + Vector3.UP) <= search_radius
	var rate := delta / maxf(0.01, seek_transition_time if seeking else return_transition_time)
	_seek_weight = move_toward(_seek_weight, 1.0 if seeking else 0.0, rate)
	var tip := _idle_tip()
	if _seek_weight > 0.001 and player != null:
		tip = tip.lerp(_seek_tip(player), smoothstep(0.0, 1.0, _seek_weight))
	_tip.global_position = tip
	_tip.visible = true
	_tether.visible = true
	_tether.update_tether(global_position, tip, 1.0)


## La punta colgando y meciendose: ondas armonicas alrededor de la vertical de la mano.
func _idle_tip() -> Vector3:
	var now := World.real_now() * idle_wander_speed
	var sway := Vector3(sin(now) * 0.7 + sin(now * 2.3) * 0.3, 0.0,
			cos(now * 1.2) * 0.7 + sin(now * 2.9) * 0.3) * idle_wander_amplitude
	var direction := (Vector3.DOWN * idle_tether_length + sway).normalized()
	return _clip_to_walls(global_position, global_position + direction * idle_tether_length)


func _seek_tip(player: Player) -> Vector3:
	var to_player := player.global_position + Vector3.UP - global_position
	var reach := minf(to_player.length(), tether_max_length)
	if to_player.length_squared() < 0.0001:
		return global_position
	return _clip_to_walls(global_position, global_position + to_player.normalized() * reach)


func _clip_to_walls(from: Vector3, to: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(from, to, World.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return to
	return (hit.position as Vector3) + (hit.normal as Vector3) * tether_wall_margin


func _paint_body() -> void:
	if _body == null:
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = color.darkened(0.4)
	material.emission_enabled = true
	material.emission = emission
	material.emission_energy_multiplier = 1.2
	_body.set_surface_override_material(0, material)

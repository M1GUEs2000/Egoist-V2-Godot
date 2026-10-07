class_name LiftOrbEnemy extends EnemyBase
## Orbe flotante de traversal. Viaja como una plataforma movil (mismos knobs que el viaje de
## `Platform`) y, al morir, eleva RECTO hacia arriba todo lo que este dentro de un cilindro alrededor
## suyo: al jugador con el arco propio de los bloques de launch (`Player.launch_arc`) y a los
## enemigos con el verbo `launch` + stun.
##
## Siempre flota: no cae nunca. Los verbos que lo sacarian de su vuelo (launch, push, spike, piques)
## no le hacen nada, y el stun lo deja suspendido en su lugar, igual que al `FlyingEnemy`.

@export_category("Orbe de impulso")

@export_group("Viaje")
## Segundos que tarda en cruzar el tramo entero, sea cual sea `distance`: la velocidad sale sola de
## dividir el recorrido por esta duracion (mismo criterio que `Platform.trip_duration`).
@export_range(0.05, 120.0, 0.05, "suffix:s") var trip_duration := 3.0
## Segundos de espera al llegar a cada extremo.
@export_range(0.0, 30.0, 0.05, "suffix:s") var pause_between_trips := 0.5
## Tramos que recorre antes de quedarse quieto. Cada tramo cuenta uno: 1 = solo ida, 2 = ida y
## vuelta, 3 = ida, vuelta e ida. Se ignora si `moves_forever` esta activo.
@export_range(1, 100, 1, "or_greater") var trip_count := 2
## Repite ida y vuelta para siempre.
@export var moves_forever := true
## Eje LOCAL del viaje: (1,0,0) a los lados, (0,1,0) arriba/abajo. Su longitud no cambia la
## distancia. En cero el orbe se queda quieto en su lugar.
@export var direction := Vector3.RIGHT
## Metros desde el punto de aparicion hasta el extremo del viaje. En 0 no viaja.
@export_range(0.0, 500.0, 0.1, "suffix:m") var distance := 4.0

@export_group("Flote")
## Oscilacion vertical del cuerpo visible, en metros. Solo decora: no mueve la colision.
@export var hover_height := 0.12
## Ciclos por segundo de esa oscilacion.
@export var hover_frequency := 0.8

@export_group("Impulso al morir", "lift_")
## Radio horizontal del cilindro que eleva, en metros, medido desde el centro del orbe.
@export_range(0.0, 50.0, 0.1, "suffix:m") var lift_radius := 4.0
## Alto TOTAL del cilindro, centrado en el orbe: con 12 alcanza a 6 m por encima y por debajo.
@export_range(0.0, 100.0, 0.1, "suffix:m") var lift_height := 12.0
## Metros que sube el jugador por encima de donde estaba al morir el orbe.
@export_range(0.0, 50.0, 0.1, "suffix:m") var lift_player_height := 5.5
## Segundos del arco completo del jugador: la cima llega en la mitad. Mas corto = mas explosivo.
@export_range(0.1, 5.0, 0.05, "suffix:s") var lift_player_duration := 1.1
## Segundos con el stick apagado al salir, para que la subida sea recta. Saltar y dashear siguen
## disponibles y cortan el arco (mismo lock que los bloques).
@export_range(0.0, 3.0, 0.05, "suffix:s") var lift_player_lock_time := 0.35
## Devuelve doble salto y airdash al elevar al jugador, lo haya matado en el aire o en el suelo.
@export var lift_restores_air_resources := true
## Metros que sube cada enemigo alcanzado.
@export_range(0.0, 50.0, 0.1, "suffix:m") var lift_enemy_height := 5.5
## Segundos que el enemigo queda suspendido en la cima antes de caer.
@export_range(0.0, 5.0, 0.05, "suffix:s") var lift_enemy_hang_time := 0.3
## Segundos de stun del enemigo elevado. Quiebra cualquier poise, armadura incluida.
@export_range(0.0, 10.0, 0.05, "suffix:s") var lift_enemy_stun_time := 1.2
## Color del cilindro que se ve un instante al morir: muestra exactamente el area que elevo.
@export var lift_flash_color := Color(0.35, 1.0, 0.75, 0.35)
## Segundos que tarda en desvanecerse ese cilindro. En 0 no se muestra.
@export_range(0.0, 3.0, 0.05, "suffix:s") var lift_flash_time := 0.4

const _POISE_BREAK := 999.0

var _origin := Vector3.ZERO
var _end := Vector3.ZERO
var _carrier_position := Vector3.ZERO
var _heading_to_end := true
var _completed_trips := 0
var _pause_remaining := 0.0
var _elapsed := 0.0

func _ready() -> void:
	super._ready()
	_origin = global_position
	_carrier_position = _origin
	_end = _origin
	if not direction.is_zero_approx():
		_end = _origin + global_basis * (direction.normalized() * distance)

func _physics_process(delta: float) -> void:
	var can_move := tick_base(delta)
	if _dead:
		return
	_elapsed += delta
	_update_hover()
	if can_move:
		_tick_travel(delta)
	global_position = _carrier_position

## Suspendido y quieto durante el stun: sin retroceso ni inclinacion, como el FlyingEnemy.
func apply_stun(duration: float, feedback_color := Color.TRANSPARENT) -> void:
	super.apply_stun(duration, feedback_color)
	if not is_stunned():
		return
	velocity = Vector3.ZERO
	if _stun_tween != null:
		_stun_tween.kill()
	if visual != null:
		visual.quaternion = Quaternion.IDENTITY

## Nada lo saca de su vuelo: sin Mover, Floater, push ni piques.
func can_accept_vertical_control(_stun: StunSettings = null) -> bool:
	return false

func push(_direction: Vector3, _settings: PushSettings, _aim_at := Vector3.INF) -> void:
	pass

func slam(_down_speed: float) -> void:
	pass

func slam_bounce(_down_speed: float, _target_world_y: Callable, _hang_time: float) -> void:
	pass

func slam_arc(_down_speed: float, _bounce_dir: Vector3, _bounce_up_speed: float,
		_bounce_forward_speed: float, _bounce_gravity: float) -> void:
	pass

## El impulso se difiere al final del frame: la muerte llega en medio del golpe que la causo, y las
## reacciones de ese golpe sobre el jugador (hang del Floater, Mover del ataque) corren despues.
## Si el impulso saliera antes, esas reacciones lo pisarian.
func _die() -> void:
	_lift_area.call_deferred(global_position)
	super._die()

func _tick_travel(delta: float) -> void:
	if _has_finished() or _origin.is_equal_approx(_end):
		return
	if _pause_remaining > 0.0:
		_pause_remaining = maxf(0.0, _pause_remaining - delta)
		return
	var target := _end if _heading_to_end else _origin
	var speed := _origin.distance_to(_end) / maxf(0.05, trip_duration)
	_carrier_position = _carrier_position.move_toward(target, speed * delta)
	if _carrier_position.is_equal_approx(target):
		_heading_to_end = not _heading_to_end
		_completed_trips += 1
		_pause_remaining = pause_between_trips

func _has_finished() -> bool:
	return not moves_forever and _completed_trips >= trip_count

func _update_hover() -> void:
	if visual != null:
		visual.position.y = sin(_elapsed * TAU * hover_frequency) * hover_height

func _lift_area(center: Vector3) -> void:
	_play_lift_flash(center)
	for node in get_tree().get_nodes_in_group("player"):
		var player := node as Player
		if player != null and _is_inside_lift(player.global_position, center):
			_lift_player(player)
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as EnemyBase
		if enemy != null and enemy != self and _is_inside_lift(enemy.global_position, center):
			_lift_enemy(enemy)

func _is_inside_lift(point: Vector3, center: Vector3) -> bool:
	if absf(point.y - center.y) > lift_height * 0.5:
		return false
	return Vector2(point.x - center.x, point.z - center.z).length() <= lift_radius

## Mismo arco que el launch de un bloque (ver TraversalBlock._launch_vertical_speed): impulso y
## gravedad propios que sale de altura + duracion, sin componente horizontal.
func _lift_player(player: Player) -> void:
	if lift_player_height <= 0.0:
		return
	var t := maxf(0.1, lift_player_duration)
	player.launch_arc(Vector3.ZERO, 0.0, 4.0 * lift_player_height / t,
			-8.0 * lift_player_height / (t * t), lift_player_lock_time)
	if lift_restores_air_resources:
		player.restore_double_jump()
		player.restore_airdash()

## Launch primero (consulta la reserva, no la cobra) y stun despues, el mismo orden que el launcher.
func _lift_enemy(enemy: EnemyBase) -> void:
	if not enemy.can_receive_hit() or lift_enemy_height <= 0.0:
		return
	var stun := StunSettings.new()
	stun.poise_damage = _POISE_BREAK
	stun.grounded = lift_enemy_stun_time
	stun.airborne = lift_enemy_stun_time
	enemy.launch(lift_enemy_height, lift_enemy_hang_time, stun, true)
	enemy.receive_stun(stun)

## El cilindro exacto que elevo, desvaneciendose: se lee de un vistazo que alcanzo y que no.
func _play_lift_flash(center: Vector3) -> void:
	if lift_flash_time <= 0.0 or lift_radius <= 0.0 or lift_height <= 0.0:
		return
	var mesh := CylinderMesh.new()
	mesh.top_radius = lift_radius
	mesh.bottom_radius = lift_radius
	mesh.height = lift_height
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = lift_flash_color
	mesh.material = material
	var flash := MeshInstance3D.new()
	flash.mesh = mesh
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_tree().current_scene.add_child(flash)
	flash.global_position = center
	var tween := flash.create_tween()
	tween.tween_property(material, "albedo_color:a", 0.0, lift_flash_time)
	tween.tween_callback(flash.queue_free)

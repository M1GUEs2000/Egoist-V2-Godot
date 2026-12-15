class_name Player extends CharacterBody3D
## GLUE (ex PlayerController.cs) + motor físico (ex PlayerMotor.cs): CharacterBody3D ES el
## motor, así que el estado compartido que todos los bloques tocan (velocidad vertical,
## bump/momentum, aire/suelo) vive aquí. No implementa comportamiento de bloques: los
## orquesta en el orden correcto cada physics frame y coordina las cancelaciones cruzadas.
## El salto, por ser trivial, vive aquí. (Swing de cadenas llega en batch 6.)

enum AirState { GROUNDED, AIRBORNE }
enum JumpControl { NONE, LOCKED, RELEASED }

const DEBUG_FLOOR_SIZE := Vector3(8.0, 0.8, 8.0)
const DEBUG_BLOCK_SCENE := preload("res://world/blocks/traversal_block.tscn")
const MOVEMENT_SURFACE_SCRIPT := preload("res://world/movement_surface.gd")

signal double_jump_changed(available: bool)
## Salio el salto tras dash: tiene clip propio (el del dash aereo), no el despegue del salto.
signal dash_jumped
signal respawned(offset: Vector3)

@export var tuning: PlayerTuning

var air_state := AirState.GROUNDED
var vertical_velocity := 0.0
var bump_velocity := Vector3.ZERO
## Velocidad con la que LLEGÁS a este frame: la que se le entrega a `move_and_slide`, antes de que
## el motor le descuente lo que choca. `velocity` a secas no sirve para esto — después del move es
## la velocidad YA DESLIZADA, así que contra una pared su componente hacia el muro vale cero y todo
## lo que quiera leer el ángulo con el que chocaste ve siempre un rumbo paralelo (ver
## `PlayerWallSlide._wall_bounce_launch`, que refleja este vector).
var approach_velocity := Vector3.ZERO
var poise := Poise.new()

## Pila de lo spawneado por el cheat de debug (piso/bloque), en orden, para poder deshacer
## con DPad arriba (ver _debug_undo_spawn). No sobrevive a cerrar el juego, igual que lo spawneado.
var _debug_spawned: Array[Node3D] = []

## Interruptor de debug (menu F3, PlayerDebugMenu): apagado, el salto en el aire no sale. Se mira en
## el salto y no en los restauradores (aterrizaje, pickups, bloques), que siguen funcionando igual.
var double_jump_enabled := true
var wall_bounce_enabled := true
var _can_double_jump := true
var _dodge_queued := false  # dodge pedido tarde en un golpe: sale al terminarlo
var _jump_control := JumpControl.NONE
var _jump_direction := Vector3.ZERO
var _jump_charge_active := false
var _jump_charge_started_at := -999.0
## Coyote: hasta cuándo un salto pedido en el aire sigue contando como salto de PISO. Solo se abre
## al caerse de un borde y se cierra al gastarla (ver _arm_coyote_window / _can_ground_jump).
var _coyote_until := -INF
var _jump_elapsed := 0.0
var _jump_gravity := 0.0
var _jump_apex_height := 0.0
var _jump_horizontal_velocity := Vector3.ZERO
var _jump_platform_velocity := Vector3.ZERO
var _grounded_platform_velocity := Vector3.ZERO
var _jump_forward_scale := 1.0
var _spawn_transform := Transform3D.IDENTITY
## Humo de correr SIN sprint: hasta cuándo dura la ráfaga de arranque, y si el frame anterior ya
## estaba corriendo (es lo que detecta el arranque). Ver _update_run_smoke.
var _run_dust_burst_until := -INF
var _was_running := false
## Metros corridos desde la última pisada. Las pisadas se miden en distancia, no en tiempo: así la
## cadencia acelera sola con la velocidad en vez de desincronizarse del cuerpo. Ver _update_step_smoke.
var _step_smoke_distance := 0.0

@onready var locomotion: PlayerLocomotion = $Locomotion
@onready var sprint: PlayerSprint = $Sprint
@onready var dash: PlayerDash = $Dash
@onready var wall_slide: PlayerWallSlide = $WallSlide
@onready var floor_slide: PlayerFloorSlide = $FloorSlide
@onready var landing_roll: PlayerLandingRoll = $LandingRoll
@onready var enemy_bounce: PlayerEnemyBounce = $EnemyBounce
@onready var air_kill_reset: PlayerAirKillReset = $AirKillReset
@onready var stun: PlayerStun = $Stun
@onready var meter: PlayerMeter = $Meter
@onready var meter_boost: PlayerMeterBoost = $MeterBoost
@onready var health: Health = $Health
@onready var player_health: PlayerHealth = $PlayerHealth
@onready var combat: PlayerCombat = $Combat
@onready var action_world_switch: ActionWorldSwitchModifier = $ActionWorldSwitchModifier
@onready var lock_on: LockOn = $LockOn
@onready var arm: PlayerArm = $Arm
## Siluetas congeladas al gastar meter (ver visual/mesh_afterimages.gd). Opcional: sin el nodo en la
## escena el juego corre igual, simplemente no deja estelas de pose.
@onready var afterimages: MeshAfterimages = get_node_or_null("Afterimages") as MeshAfterimages
## Dash de humo (ver visual/dash_smoke.gd): media figura se deshace en humo verde y negro durante el
## dodge de suelo y el empujon aereo. Opcional: sin el nodo esos dos vuelven a las siluetas.
@onready var dash_smoke: DashSmoke = get_node_or_null("DashSmoke") as DashSmoke
## El mismo dash de humo con los colores de las siluetas de combate: sale mientras un golpe pagado
## (RT o cargado) desplaza al jugador. Opcional.
@onready var meter_dash_smoke: DashSmoke = get_node_or_null("MeterDashSmoke") as DashSmoke
## Trails de viento transparente luminoso en el cuerpo (ver visual/body_wind_trail.gd): salen al
## alcanzar las velocidades de landing roll y en los saltos de impulso/rebote (wall jump, Wall
## Bounce, salto del rol, dash jump, zona verde) con gradiente de brillo. Opcional.
@onready var body_wind_trail: BodyWindTrail = get_node_or_null("BodyWindTrail") as BodyWindTrail
## Trail evaporativo verde del dash terrestre y aereo (ver visual/body_evap_trail.gd): 6 cintas + 6
## hebras en los huesos del cuerpo que se separan hacia arriba y se evaporan en dither Bayer 4x4.
## Opcional y reusable para sweetspot/cargados.
@onready var dash_trail: BodyEvapTrail = get_node_or_null("DashTrail") as BodyEvapTrail
## Floater (primitiva vertical): politica de caida temporal. Se instancia por codigo en _ready, no
## es nodo de escena. Ver combat/floater.gd y obsidian/Plan Autoridad Vertical.
var floater: Floater
## Mover (primitiva vertical): recorrido por trayectoria. Se instancia por codigo en _ready.
## Ver combat/mover.gd.
var mover: Mover
## Pusher balistico de ataques: reemplaza temporalmente al Mover lineal cuando el perfil lo pide.
var pusher: PlayerPusher
## True mientras un enemigo te jala (pull_toward): la animacion se queda en el stun aunque no haya stun.
var _enemy_pull := false
## Juggle aereo: un atacante enemigo te subio/colgo con un Mover o Floater MIENTRAS estas stuneado. Mientras
## dura, el stun no cancela mover ni floater y _tick_stunned los tickea en vez de la gravedad del stun.
var _juggle := false
## Agarre del Brazo a un punto del mundo (ver ArmGrabPoint). Se instancia por codigo en _ready,
## igual que Floater/Mover/Pusher.
var arm_grab: PlayerArmGrab
## Barra de escape: se llena con los golpes recibidos y, llena, te libera del combo con i-frames.
## Se instancia por codigo en _ready.
var escape: PlayerEscape
## Sangre del golpe recibido. Se instancia por codigo en _ready.
var _blood: PlayerBlood
## Finisher: retiene la muerte de lo que un gesto cargado/RT deja en 0 hasta que el gesto termina.
## Se instancia por codigo en _ready, igual que Floater/Mover/Pusher.
var finisher: PlayerFinisher
## La Helping Hand que te esta sosteniendo (HelpingHandHold), o null. No es un agarre: no toma el
## cuerpo, solo te clava a su punta despues del move (ver `_physics_process`). La pone y la saca ella.
var holder: HelpingHandHold
@onready var _run_smoke: SmokeStylizedVFX = get_node_or_null("RunSmoke") as SmokeStylizedVFX
@onready var _push_smoke: SmokeStylizedVFX = get_node_or_null("PushSmoke") as SmokeStylizedVFX
## Puffs one-shot de traversal: la pisada al correr y el polvo del aterrizaje. Opcionales igual que
## el resto de los emisores: sin el nodo en la escena el juego corre sin ellos.
@onready var _step_smoke: SmokeStylizedVFX = get_node_or_null("StepSmoke") as SmokeStylizedVFX
@onready var _land_smoke: SmokeStylizedVFX = get_node_or_null("LandSmoke") as SmokeStylizedVFX
@onready var _mesh: MeshInstance3D = get_node_or_null("Mesh") as MeshInstance3D
@onready var _player_glow_light: OmniLight3D = get_node_or_null("PlayerGlowLight") as OmniLight3D

# Launch de bloque: mientras dura, el bloque es DUEÑO del arco. Impone su propia gravedad (igual
# que el salto impone la suya) para que distancia, altura y duración del inspector se cumplan
# exactas, y bloquea el stick por `_launch_lock_until` para que el input no estire el tramo.
var _launch_gravity := 0.0
var _launch_until := -999.0
var _launch_lock_until := -999.0

# Momentum con rumbo ya decidido por otro sistema. Mientras dura, el stick no redirige:
# la direccion la puso el
# recorrido que el jugador acaba de cortar, no el input de este frame.
var _momentum_lock_until := -999.0

var _stun_material: StandardMaterial3D
var _stun_feedback_color := Color.WHITE
var _chip_material: StandardMaterial3D
var _chip_tween: Tween
## Objetivo que persigue el Mover en curso (MoverSettings.tracking) y a que distancia termina.
var _mover_track_target: Node3D
var _mover_track_stop := 1.5
var _mover_track_vertical := true
var _combat_flash_meshes: Array[MeshInstance3D] = []
var _combat_flash_material: StandardMaterial3D
var _combat_flash_tween: Tween
var _player_emission_materials: Array[ShaderMaterial] = []

func _ready() -> void:
	add_to_group("player")  # la cámara y los enemigos me encuentran por grupo
	# Cada escena define el spawn con el transform inicial de esta instancia.
	_spawn_transform = global_transform
	if tuning == null:
		tuning = PlayerTuning.new()
	collision_layer = World.LAYER_PLAYER
	collision_mask = World.LAYER_WORLD | World.LAYER_ENEMY
	# MovingPlatform entrega su velocidad explícitamente al iniciar el salto (ver
	# _moving_platform_velocity). Así no se duplica con la herencia automática de CharacterBody3D.
	platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING
	setup_poise()
	player_health.setup(self)
	meter_boost.setup(self)  # antes que meter: el meter le pregunta su multiplicador al ganar
	meter.setup(self)
	lock_on.setup(self, get_viewport().get_camera_3d())
	locomotion.setup(self, get_viewport().get_camera_3d())
	sprint.setup(self)
	_collect_combat_flash_meshes(get_node_or_null("Visual"))
	if _combat_flash_meshes.is_empty() and _mesh != null:
		_combat_flash_meshes.append(_mesh)
	_setup_player_emission()
	wall_slide.setup(self)
	floor_slide.setup(self)
	landing_roll.setup(self)
	enemy_bounce.setup(self)
	air_kill_reset.setup(self)
	floater = Floater.new()
	floater.name = "Floater"
	add_child(floater)
	floater.setup(self)
	mover = Mover.new()
	mover.name = "Mover"
	add_child(mover)
	mover.setup(self, floater)
	pusher = PlayerPusher.new()
	pusher.name = "Pusher"
	add_child(pusher)
	pusher.setup(self)
	pusher.pusher_started.connect(_start_push_smoke)
	pusher.pusher_ended.connect(_stop_push_smoke)
	pusher.pusher_ended.connect(func() -> void: _enemy_pull = false)
	escape = PlayerEscape.new()
	escape.name = "Escape"
	add_child(escape)
	escape.setup(self)
	escape.escaped.connect(_on_escaped)
	_blood = PlayerBlood.new()
	_blood.name = "Blood"
	add_child(_blood)
	_blood.setup(tuning)
	arm_grab = PlayerArmGrab.new()
	arm_grab.name = "ArmGrab"
	add_child(arm_grab)
	arm_grab.setup(self)
	finisher = PlayerFinisher.new()
	finisher.name = "Finisher"
	add_child(finisher)
	finisher.setup(self)
	var footsteps := PlayerFootsteps.new()
	footsteps.name = "Footsteps"
	add_child(footsteps)
	footsteps.setup(self)
	dash.setup(self, locomotion, _cancel_controlled_movement)
	combat.setup(self)
	arm.setup(self)
	if afterimages != null:
		afterimages.setup(self)
	if dash_smoke != null:
		dash_smoke.setup(self, get_node_or_null("Visual"))
	if meter_dash_smoke != null:
		meter_dash_smoke.setup(self, get_node_or_null("Visual"))
	if body_wind_trail != null:
		body_wind_trail.setup(self, get_node_or_null("Visual"))
	if dash_trail != null:
		dash_trail.setup(self, get_node_or_null("Visual"))
	stun.stunned_started.connect(_on_stunned_started)
	stun.stunned_ended.connect(_on_stunned_ended)

func is_grounded() -> bool:
	return air_state == AirState.GROUNDED

func is_airborne() -> bool:
	return air_state == AirState.AIRBORNE

## Juggle aereo en curso: stuneado con el Mover o el Floater de un atacante enemigo vivos.
func is_juggling() -> bool:
	return _juggle and is_stunned() and (mover.is_moving() or floater.is_floating())

func _end_juggle() -> void:
	if not _juggle:
		return
	_juggle = false
	mover.cancel_mover(Mover.CancelReason.SUPERSEDED)
	floater.cancel_float()

## Mantiene el stun vivo lo que dura la subida (distancia/velocidad) mas el hang del Floater.
func _extend_juggle_stun(settings: MoverSettings) -> void:
	var travel := settings.distance / maxf(settings.speed, 0.1) if not settings.only_floater else 0.0
	stun.extend(travel + settings.float_duration + 0.1)

func is_stunned() -> bool:
	return stun != null and stun.is_stunned()

## Stun o tiron de un enemigo (agarre desde lejos): ambos muestran la pose de stun.
func is_stun_pose() -> bool:
	return is_stunned() or (_enemy_pull and pusher.is_grab_pull())

func is_armored() -> bool:
	return false

## Puntos que le saca a la armadura de un enemigo (ver `EnemyBase.armor_hit_points`).
func armor_hit_points() -> float:
	return tuning.armor_hit_points_y if combat.last_attack_slot == World.Slot.Y \
			else tuning.armor_hit_points_x

## Duck typing que consulta Hurtbox.can_receive_hit(): i-frames del dodge de esquiva y del escape.
func can_receive_hit() -> bool:
	return not dash.is_invulnerable() and not escape.is_invulnerable()

## Contrato duck-typed que Hurtbox.receive_hit pide por owner_node (mismo que EnemyBase.
## on_hurtbox_hit): sin esto NINGUN ataque que pegue via Hurtbox (todo el melee enemigo) te
## staggerea, porque Hurtbox.receive_hit nunca aplica stun por su cuenta — se lo delega entero al
## dueño. Un golpe que ya venia con su propio empujon (PushSettings.enemy_push, ver
## AttackGlue.register_step_hit) necesita is_stunned()==true para poder empujarte (ver Player.push):
## este metodo es lo que lo deja en true.
func on_hurtbox_hit(_from: Node, _damage: float, hit_direction: Vector3, stun_settings: StunSettings) -> void:
	if stun_settings == null:
		# Golpe sin stun: igual duele (sangre, fogonazo) y suma a la barra de escape como uno ligero.
		_register_hit(hit_direction, 1.0)
		return
	receive_stun(stun_settings, PlayerStun.Mode.STILL, hit_direction)

## Duck typing que consulta Hitbox: el golpe de `attacker` no cuenta porque el mio lo parrea.
func wins_parry_clash(attacker: Node) -> bool:
	return combat != null and combat.wins_parry_clash(attacker)

## Duck typing que consultan Hitbox, Hurtbox y Projectile: si la ventana de parry defensivo (RT)
## esta abierta, anula el golpe enemigo, le aplica el poise de parry al atacante y reembolsa/gana meter.
func try_defensive_parry(attacker: Node, hit_direction := Vector3.ZERO) -> bool:
	return combat != null and combat.try_defensive_parry(attacker, hit_direction)

func forward() -> Vector3:
	return -global_basis.z

## Hacia dónde APUNTA la mira del Brazo, con su inclinación puesta. Es `forward()` salvo deslizando
## una pared: ahí es el rumbo real del slide, que se va yendo hacia abajo a medida que la caída se
## come la trepada.
##
## Existe separada de `forward()` porque esa es la orientación del CUERPO y tiene que seguir siendo
## horizontal — la cápsula de colisión y el Hurtbox cuelgan de él, así que inclinarlo los acuesta.
## La mira es solo una dirección: no rota nada, y por eso sí puede apuntar abajo.
func aim_forward() -> Vector3:
	if not wall_slide.is_sliding:
		return forward()
	var aim := wall_slide.facing_direction()
	return aim if aim.length_squared() > 0.0001 else forward()

## Hay un estado a cargo del encare y el stick no debe girarte. Lo consulta PlayerLocomotion para no
## pisar lo que el estado dicta; quien lo aplica es `_apply_state_facing`.
func facing_is_locked() -> bool:
	return wall_slide.controls_facing() or landing_roll.is_rolling or floor_slide.controls_facing() \
			or (lock_on != null and lock_on.is_targetless_locked)

## Encara hacia donde el estado activo dice que te dirigís. Hoy lo dictan el wall slide (el rumbo
## real sobre la pared), el lock del rebote (hacia dónde saltaste), el rol al aterrizar (su rumbo) y
## el `locked-on-targetless` (la dirección en la que iniciaste el lock-on manteniendo R1).
##
## El encare sale HORIZONTAL aunque el rumbo venga inclinado: la cápsula de colisión y el Hurtbox
## cuelgan del cuerpo, así que un pitch acá los acostaría. Cuando el rumbo se va a plomo contra el
## muro no queda componente horizontal y `set_facing` no toca nada — el jugador conserva el lado que
## venía llevando en vez de quedar apuntando a ninguna parte.
##
## Va en el glue y no adentro de `locomotion.tick` porque el tick no corre en todos los frames (un
## impulso de salto en curso lo saltea) y el encare del estado no puede depender de eso.
func _apply_state_facing() -> void:
	if not facing_is_locked():
		return
	var aim := Vector3.ZERO
	if landing_roll.is_rolling:
		aim = landing_roll.direction()
	elif wall_slide.controls_facing():
		aim = wall_slide.facing_direction()
	elif floor_slide.controls_facing():
		aim = floor_slide.slope_direction()  # mirando hacia donde te lleva la ladera
	elif lock_on != null and lock_on.is_targetless_locked:
		aim = lock_on.locked_direction
	if aim == Vector3.ZERO:
		return  # el estado manda pero no tiene rumbo nuevo: se conserva el que ya tenías
	locomotion.set_facing(aim)

## Multiplicador del sprint para un canal (ver PlayerSprint). Único punto de acceso: los módulos
## de movimiento lo llaman sobre su propio valor de tuning en vez de leer el nivel a mano, y la
## guarda de null deja que un Player armado por código corra sin el nodo Sprint.
func sprint_scale(channel: StringName) -> float:
	return sprint.scale(channel) if sprint != null else 1.0

## Nivel crudo del sprint (0-1). Para escalar valores usar sprint_scale(); esto es para el feedback
## visual, que interpola contra el nivel y no contra el multiplicador de ningún canal.
func sprint_level() -> float:
	return sprint.level if sprint != null else 0.0

## Poise que inflige un parry del jugador ahora mismo (por arma y tipo de ataque). Lo consulta el
## enemigo parriado (EnemyBase.resolve_parry) por duck typing.
func current_parry_poise() -> float:
	return combat.current_parry_poise() if combat != null else 0.0

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("return_to_spawn"):
		return_to_spawn()
		# Sin lock-on antes de liberar a los enemigos: apuntarle a uno liberado crashea.
		lock_on.release_all()
		# Solo el botón: caer en una RespawnZone no le devuelve la pelea a nadie.
		EnemyRespawn.respawn_all()
		return
	if is_stunned():
		return
	if event.is_action_pressed("jump"):
		# X + Salto: si X llego recien, el salto es parte del ataque y no despega.
		if combat.try_x_jump():
			return
		# El agarre decide el salto: trepando contra muro conserva la cuerda.
		# Los otros apoyos mantienen sus salidas sin gastar el doble salto.
		if arm_grab.try_jump_from_grab():
			return
		_begin_jump_charge()
	elif event.is_action_released("jump"):
		_release_jump_charge()
	elif event.is_action_pressed("dodge"):
		_on_dodge()
	elif event.is_action_pressed("wall_slide"):
		# Colgado de la cuerda L2 TREPA (ver PlayerArmGrab._rope_climb_input): no es un pedido de slide.
		# Si lo fuera, el pedido quedaria vivo y te pegaria a un muro apenas te soltaras.
		if not arm_grab.is_hanging_from_arm():
			wall_slide.request_slide()
	elif event.is_action_pressed("lock_on"):
		lock_on.toggle_lock()
	elif event.is_action_released("lock_on"):
		lock_on.on_lock_released()
	elif event.is_action_pressed("debug_spawn_floor"):
		_debug_spawn_floor()
	elif event.is_action_pressed("debug_spawn_block"):
		_debug_spawn_block()
	elif event.is_action_pressed("debug_save_scene"):
		_debug_save_scene()
	elif event.is_action_pressed("debug_undo_spawn"):
		_debug_undo_spawn()

## Regreso de depuración al punto donde esta instancia apareció en la escena actual.
func return_to_spawn() -> void:
	var previous_position := global_position
	_dodge_queued = false
	_cancel_jump_charge()
	stun.cancel()
	escape.reset()
	dash.cancel()
	wall_slide.cancel()
	floor_slide.cancel()
	landing_roll.cancel()
	enemy_bounce.cancel()
	mover.cancel_mover(Mover.CancelReason.SUPERSEDED)
	pusher.release()
	floater.cancel_float()
	arm_grab.release()
	_cancel_jump_impulse()
	_cancel_launch_arc()
	locomotion.cancel_lunge()
	combat.cancel_input()
	bump_velocity = Vector3.ZERO
	vertical_velocity = 0.0
	velocity = Vector3.ZERO
	global_transform = _spawn_transform
	respawned.emit(global_position - previous_position)

## Cambia el respawn de esta instancia. Lo llama Checkpoint al activarse; el teletransporte real
## sigue viviendo en return_to_spawn() para que el checkpoint no conozca los modulos del Player.
##
## Del punto solo se toman la posicion y el giro, nunca la escala: un checkpoint colgado de algo
## escalado (una RespawnZone estirada en el editor, por ejemplo) estiraba al Player al respawnear —
## se veia todo mas ancho y Jolt rechazaba la escala no uniforme de todos sus cuerpos.
func set_respawn_transform(next_spawn: Transform3D) -> void:
	_spawn_transform = Transform3D(next_spawn.basis.orthonormalized(), next_spawn.origin)

## Piso de depuracion para greybox: una caja simple, sin escena propia, con la cara de arriba
## a la altura de los pies. ponytail: cheat de sesion de prueba, no un sistema de gameplay.
func _debug_spawn_floor() -> void:
	var body := _make_debug_floor()
	get_tree().current_scene.add_child(body)
	body.global_position = global_position - Vector3(0.0, DEBUG_FLOOR_SIZE.y * 0.5, 0.0)
	_debug_spawned.append(body)

## Caja de piso lista para usar, sin posicionar. La usan tanto el spawn en vivo como el guardado
## (que arma copias frescas en vez de duplicar el nodo en vivo, ver _add_saved_copy).
func _make_debug_floor() -> StaticBody3D:
	var box := BoxShape3D.new()
	box.size = DEBUG_FLOOR_SIZE
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	shape.shape = box
	var box_mesh := BoxMesh.new()
	box_mesh.size = DEBUG_FLOOR_SIZE
	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	mesh.mesh = box_mesh
	var body := StaticBody3D.new()
	body.name = "DebugFloor"
	body.collision_layer = World.LAYER_WORLD
	# Agrupado en el editor: clickear el piso en el viewport selecciona el StaticBody, no su
	# CollisionShape ni su Mesh. Se serializa al .tscn como metadata/_edit_group_.
	body.set_meta("_edit_group_", true)
	body.add_child(shape)
	body.add_child(mesh)
	return body

## Bloque de depuracion para greybox: instancia la escena real de TraversalBlock (ya sabe
## defenderse sola) en la posicion del jugador. ponytail: cheat de sesion de prueba.
func _debug_spawn_block() -> void:
	var block := DEBUG_BLOCK_SCENE.instantiate()
	get_tree().current_scene.add_child(block)
	block.global_position = global_position
	_debug_spawned.append(block)

## DPad arriba: deshace el ultimo piso/bloque spawneado por el cheat (pila LIFO). No toca nada
## que ya se haya guardado con _debug_save_scene: eso ya quedo escrito en el .tscn.
func _debug_undo_spawn() -> void:
	if _debug_spawned.is_empty():
		return
	_debug_spawned.pop_back().queue_free()

## DPad abajo: escribe los pisos/bloques spawneados DENTRO del .tscn del nivel que estas jugando,
## para poder armar el nivel jugando y que queden donde los pusiste.
##
## Carga el nivel LIMPIO de disco y le agrega las copias ahi. Nunca empaqueta el arbol en vivo:
## eso horneaba la posicion del momento del jugador, los enemigos y la camara como si fuera su
## posicion de diseno (fue lo que rompio el nivel). Instanciar sin agregar al SceneTree no dispara
## _ready de nadie, asi que el nivel cargado queda exactamente como esta en disco.
func _debug_save_scene() -> void:
	if _debug_spawned.is_empty():
		print("Debug save: nada spawneado para guardar.")
		return
	var path := get_tree().current_scene.scene_file_path
	if path.is_empty():
		push_warning("Debug save: la escena actual no tiene scene_file_path, no hay donde guardar.")
		return
	var disk_scene := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if disk_scene == null:
		push_warning("Debug save: no se pudo leer '%s' de disco." % path)
		return
	var root := disk_scene.instantiate()
	for node in _debug_spawned:
		_add_saved_copy(root, node)
	var packed := PackedScene.new()
	var pack_error := packed.pack(root)
	root.free()
	if pack_error != OK:
		push_warning("Debug save: fallo al empaquetar el nivel (error %d)." % pack_error)
		return
	var error := ResourceSaver.save(packed, path)
	if error != OK:
		push_warning("Debug save: fallo al guardar '%s' (error %d)." % [path, error])
		return
	print("Debug save: %d objeto(s) escritos en '%s'." % [_debug_spawned.size(), path])
	# Ya viven en el .tscn: sacarlos de la pila evita duplicarlos en el proximo guardado.
	# ponytail: despues de guardar, deshacer es Ctrl+Z en el editor, no DPad arriba.
	_debug_spawned.clear()

## Copia FRESCA (no el nodo en vivo) de un spawn dentro de `root`, en la misma posicion. Fresca
## porque el TraversalBlock se arma luces, particulas, gajos de glow y cintas como hijos en runtime:
## duplicar el nodo vivo hornearia toda esa basura dentro del .tscn del nivel.
func _add_saved_copy(root: Node, source: Node3D) -> void:
	var is_block := source.scene_file_path == DEBUG_BLOCK_SCENE.resource_path
	var copy: Node3D
	if is_block:
		copy = DEBUG_BLOCK_SCENE.instantiate() as Node3D
	else:
		copy = _make_debug_floor()
	root.add_child(copy)
	copy.global_transform = source.global_transform
	copy.owner = root
	# El piso se construye por codigo, asi que sus hijos necesitan owner propio para entrar al
	# .tscn. El bloque NO: es una instancia de escena, y darle owner a sus hijos la expandiria.
	if not is_block:
		for child in copy.get_children():
			child.owner = root

func _physics_process(delta: float) -> void:
	delta = World.unscaled_delta(delta)  # la camara lenta frena al mundo, no al Player
	# Cada frame: el Inspector remoto cambia el tuning sin emitir `changed`, y el glow debe
	# seguir los knobs en vivo (son 2 shader params por material y 4 props de la luz).
	_refresh_player_emission()
	stun.tick()
	# Antes de cualquier return: el golpe pagado mueve al cuerpo por dash, Mover o Pusher, y esas
	# ramas cortan el frame mas abajo.
	_update_meter_dash_smoke()
	if is_stunned():
		_stop_movement_fx()
		_tick_stunned(delta)
		return
	# La cuerda al filo VIAJA antes de agarrar nada (ver PlayerArmGrab.start_ledge_reach). Se avanza
	# ANTES del gate del agarre: si conecta en este frame, el frame ya corre con el agarre puesto.
	arm_grab.tick_reach(delta)
	# Colgado de un punto del Brazo: autoridad total sobre el cuerpo, igual que el Pusher. Se corta
	# antes de locomocion, gravedad y momentum — el agarre los suspende en vez de pelearlos.
	if arm_grab.is_grabbing():
		_stop_movement_fx()
		wall_slide.cancel()
		floor_slide.cancel()
		landing_roll.cancel()
		enemy_bounce.cancel()
		arm_grab.tick(delta)
		air_state = AirState.AIRBORNE
		return
	if pusher.is_pushing():
		_stop_movement_fx()
		wall_slide.cancel()
		floor_slide.cancel()
		landing_roll.cancel()
		enemy_bounce.cancel()
		_start_push_smoke()  # respaldo por frame: no depende de que la señal coincida con el primer tick
		pusher.tick(delta)
		vertical_velocity = velocity.y
		air_state = AirState.GROUNDED if is_on_floor() else AirState.AIRBORNE
		return

	# El nivel de sprint se actualiza antes que cualquier consumidor, y sigue corriendo durante
	# dash/mover: cortarlo ahí haría que un dodge a mitad de carrera reiniciara la carga.
	sprint.tick(delta)

	if mover.is_moving() and mover.is_total():
		_stop_movement_fx()
		wall_slide.cancel()
		floor_slide.cancel()
		landing_roll.cancel()
		enemy_bounce.cancel()
		_steer_mover_tracking()
		mover.tick(delta)
		return

	# Dodge bufferizado (pedido pasado el umbral del golpe): sale apenas el golpe termina.
	if _dodge_queued and not dash.is_dashing and not locomotion.is_attacking():
		_dodge_queued = false
		dash.dodge()

	if dash.is_dashing:
		_stop_movement_fx()
		wall_slide.cancel()
		floor_slide.cancel()
		landing_roll.cancel()
		enemy_bounce.cancel()
		dash.tick(delta)
		# Salirse del borde dasheando no es caerse: el dodge ya fue un impulso propio. Marcar el aire
		# aca evita que el primer frame tras el dash abra el coyote y regale un salto de piso.
		if not World.on_solid_floor(self):
			air_state = AirState.AIRBORNE
		_bleed_momentum(delta)
		return

	_fire_roll_released_jump()
	var input_dir := locomotion.camera_relative(locomotion.read_move_input())
	var jump_locked := _tick_jump_impulse(delta)
	var horizontal := Vector3.ZERO
	if jump_locked:
		horizontal = _jump_horizontal_velocity
	else:
		var air_control_scale := tuning.jump_post_release_air_control_scale \
				if _jump_control == JumpControl.RELEASED else 1.0
		var air_idle_velocity := _jump_horizontal_velocity \
				if _jump_control == JumpControl.RELEASED else Vector3.ZERO
		horizontal = locomotion.tick(delta, air_control_scale, air_idle_velocity) \
				+ locomotion.lunge_velocity()
	if air_state == AirState.AIRBORNE and not jump_locked and not arm_grab.is_grabbing():
		horizontal += _landing_help_velocity()
	if wall_slide.blocks_move_input() or enemy_bounce.blocks_move_input() \
			or launch_blocks_move_input() or momentum_blocks_move_input():
		horizontal = Vector3.ZERO
		# El impulso del wall jump/rebote vive en bump_velocity: la inercia aérea del input
		# se borra para que al soltarse el lock no reaparezca el rumbo previo al salto.
		locomotion.set_air_velocity(Vector3.ZERO)

	# Politica vertical de los ataques: UNA sola, el Floater. Sostiene el hang del sweet spot, el
	# air-hit-stall del combo aereo y el freeze del Brazo — los tres son lo mismo (una ventana con
	# su escala de caida), asi que ninguno tiene sistema propio.
	if floater.is_floating():
		vertical_velocity = floater.apply_fall(vertical_velocity, _active_gravity(), delta)
	else:
		vertical_velocity += _active_gravity() * delta
	if mover.is_partial():
		vertical_velocity = mover.apply_partial_vertical(delta, vertical_velocity)
	# La pausa del rebote en enemigo tiene el cuerpo quieto; al vencer escribe bump_velocity y la
	# vertical justo a tiempo para este move.
	horizontal = enemy_bounce.apply_hold(horizontal)

	var horizontal_with_momentum := wall_slide.apply_slide_velocity(horizontal + bump_velocity, input_dir, delta)
	# El arco puede entregar el cuerpo al agarre durante este mismo tick.
	if arm_grab.is_grabbing():
		_stop_movement_fx()
		floor_slide.cancel()
		landing_roll.cancel()
		enemy_bounce.cancel()
		arm_grab.tick(delta)
		air_state = AirState.AIRBORNE
		return
	horizontal_with_momentum = floor_slide.apply_slide_velocity(horizontal_with_momentum, input_dir, delta)
	horizontal_with_momentum = landing_roll.apply_roll_velocity(horizontal_with_momentum)
	# Wall Impulse tiene su propio techo por superficie y puede superar `max_speed`; limitarlo acá
	# le recortaba la velocidad justo al recorrer curvas, donde necesita conservar su magnitud.
	if not wall_slide.is_impulsing:
		horizontal_with_momentum = clamp_max_speed(horizontal_with_momentum)
	# La inercia que prestó una plataforma no pasa por el techo del movimiento propio: una
	# plataforma muy rápida debe conservar exactamente su velocidad al saltar desde ella.
	# Un hop/plunge PARTIAL maneja la vertical; de la horizontal propia queda solo lo que pida su
	# perfil (`partial_keep_movement_percent`). La inercia de la plataforma no es movimiento propio.
	horizontal_with_momentum *= mover.partial_movement_keep()
	horizontal_with_momentum += _jump_platform_velocity
	var unstack := World.character_unstack_velocity(self, World.CHARACTER_UNSTACK_SPEED)
	velocity = horizontal_with_momentum + unstack + Vector3(0.0, vertical_velocity, 0.0)
	var base_snap_length := floor_snap_length
	if _try_step_up(horizontal_with_momentum + unstack, delta):
		# El step-up eleva la cápsula por su altura máxima; este frame necesita un snap que
		# cubra ese margen para apoyar sobre el bordillo real en vez de quedar AIRBORNE.
		floor_snap_length = maxf(base_snap_length, tuning.ground_step_height + 0.05)
	var before_move := global_position
	# Se guarda ANTES del move: `move_and_slide` reescribe `velocity` con lo que realmente se pudo
	# mover, y contra una pared eso borra la componente hacia el muro. Quien necesite el ángulo con
	# el que chocaste tiene que leer esto, no `velocity`.
	approach_velocity = velocity
	World.move_and_slide(self)
	floor_snap_length = base_snap_length
	# El hop/plunge PARTIAL termino: su vertical no pasa al Floater (ver Mover._finish).
	if mover.finish_partial_vertical(before_move):
		vertical_velocity = 0.0
	wall_slide.update_after_move(horizontal + bump_velocity)
	floor_slide.update_after_move(horizontal + bump_velocity, input_dir)
	landing_roll.update_after_move()
	# La correa del Brazo frena en el piso o, tensa en el aire, te cuelga (toma el cuerpo el frame
	# siguiente, ver PlayerArmGrab.constrain_leash).
	arm_grab.constrain_leash()
	# La mano que sostiene corrige DONDE quedaste, sin tocar en que estado estas: un wall slide sigue
	# siendo wall slide, solo que llevado por ella.
	if holder != null:
		holder.constrain(self)
	# Después del move: acá el estado del slide ya está resuelto para el frame, así que el encare
	# sale del rumbo definitivo y no de uno a medio calcular.
	_apply_state_facing()
	# El bloque se conoce por la colisión de este move. En pared es el único apoyo que recarga los
	# recursos aéreos; un wall slide común conserva lo que le quedaba al jugador.
	if sprint.update_after_move() and wall_slide.is_sliding:
		wall_slide.apply_sprint_boost_entry(horizontal + bump_velocity)
		restore_double_jump()
		restore_airdash()

	if World.on_solid_floor(self):
		_grounded_platform_velocity = _moving_platform_velocity()
		# El polvo se pide ANTES de pisar vertical_velocity: es lo único que todavía sabe con cuánta
		# fuerza venía cayendo, y esa fuerza es la que decide si el aterrizaje se anuncia o no.
		if air_state == AirState.AIRBORNE:
			_burst_land_smoke(-vertical_velocity)
			# Aterrizar rapido (mas que correr, menos que el slide, o cayendo de altura) rueda. Va
			# despues del update del floor slide: si el slide engancho este frame, el rol no entra.
			landing_roll.try_start(horizontal + bump_velocity, -vertical_velocity, input_dir)
		vertical_velocity = -1.0
		air_state = AirState.GROUNDED
		dash.restore_airdash()
		_set_double_jump_available(true)
		floater.cancel_float()  # aterrizar corta el hang del Floater igual que el air stall viejo
		if not wall_slide.is_ledge_swinging:
			wall_slide.cancel()  # el columpio es la excepción: la cuerda te sostiene, el piso no manda
		_cancel_jump_impulse()  # corta también el arco del bloque: aterrizar lo termina
	else:
		_arm_coyote_window()  # antes de pisar air_state: necesita saber si venía del suelo
		air_state = AirState.AIRBORNE

	_update_run_smoke(delta)
	_set_traversal_afterimages()

	_bleed_momentum(delta)

## Sube bordillos bajos sin convertir paredes altas ni personajes en escalones. Solo se intenta
## desde suelo real y mientras cae/avanza: el salto y cualquier impulso aereo conservan su colision
## normal. Las tres pruebas son: hay pared delante, cabe la capsula elevada y el choque es mundo.
func _try_step_up(planar_velocity: Vector3, delta: float) -> bool:
	if tuning.ground_step_height <= 0.0 or not World.on_solid_floor(self) or vertical_velocity > 0.0:
		return false
	var planar_motion := Vector3(planar_velocity.x, 0.0, planar_velocity.z) * delta
	if planar_motion.length_squared() < 0.000001:
		return false
	var front_collision := KinematicCollision3D.new()
	if not test_move(global_transform, planar_motion, front_collision):
		return false
	# ponytail: sin tipar, ver World.on_solid_floor — castear a CollisionObject3D descarta al GridMap.
	var collider = front_collision.get_collider()
	if collider == null or (collider.collision_layer & World.LAYER_WORLD) == 0:
		return false
	# Una superficie que mira hacia arriba es una pendiente, no un bordillo. Elevar la cápsula
	# contra ella la separa del suelo un frame y hace titilar el estado AIRBORNE.
	if front_collision.get_normal().dot(up_direction) > 0.01:
		return false
	var raised_transform := global_transform.translated(Vector3.UP * tuning.ground_step_height)
	if test_move(global_transform, Vector3.UP * tuning.ground_step_height):
		return false
	if test_move(raised_transform, planar_motion):
		return false
	global_transform = raised_transform
	return true

## Salto pedido durante el rol: el rol termino el frame anterior y el salto sale ahora, al principio
## del frame y no al final del anterior — ahi el chequeo de aterrizaje lo cortaria en el acto. No es
## un salto de piso: es el rebote del wall jump hacia el stick (sin stick, por el rumbo del rol), con
## la potencia del rol a `landing_roll_jump_angle`. Como todo wall jump, no gasta el doble salto.
func _fire_roll_released_jump() -> void:
	if not landing_roll.take_released_jump():
		return
	_dodge_queued = false
	pusher.release()
	_cancel_jump_charge()
	wall_slide.launch_from_support(landing_roll.released_jump_direction(),
			locomotion.camera_relative(locomotion.read_move_input()),
			landing_roll.released_jump_power_percent(), tuning.landing_roll_jump_angle)
	air_state = AirState.AIRBORNE
	if body_wind_trail != null:
		body_wind_trail.burst()

## Salto tras dash: el mismo rebote de wall jump que el del rol, pero a `dash_jump_power_percent`
## y `dash_jump_angle`, hacia el stick (sin stick, por el rumbo del dash). Sale en el press, sin
## carga, y corta el dodge si seguia. Como todo wall jump, no gasta el doble salto.
func _fire_dash_jump() -> void:
	var dash_dir := dash.consume_dash_jump()
	_dodge_queued = false
	pusher.release()
	_cancel_jump_charge()
	_cancel_jump_impulse()
	landing_roll.cancel()
	floor_slide.cancel()
	wall_slide.launch_from_support(dash_dir,
			locomotion.camera_relative(locomotion.read_move_input()),
			tuning.dash_jump_power_percent, tuning.dash_jump_angle)
	air_state = AirState.AIRBORNE
	if body_wind_trail != null:
		body_wind_trail.burst()
	dash_jumped.emit()

## Abre la ventana de coyote, y SOLO si el suelo se perdió cayéndose. Irse del piso saltando,
## rebotando o lanzado por un bloque ya gastó un impulso propio: dar gracia ahí regalaría un salto
## de piso extra en pleno aire. Se llama en la transición GROUNDED -> AIRBORNE.
func _arm_coyote_window() -> void:
	if air_state != AirState.GROUNDED:
		return  # ya venía en el aire: la ventana se abre una sola vez, al despegarse
	if _jump_control != JumpControl.NONE or vertical_velocity > 0.0:
		return  # subiendo por un impulso propio, no cayéndose de un borde
	if World.real_now() < _launch_until:
		return  # el arco del bloque es dueño de la vertical
	_coyote_until = World.real_now() + tuning.jump_coyote_time

## Un salto pedido AHORA cuenta como salto de piso: hay suelo real o la ventana de coyote sigue
## abierta. Es el único criterio de "estoy en el piso" del salto; no consultar on_solid_floor suelto.
func _can_ground_jump() -> bool:
	return World.on_solid_floor(self) or World.real_now() < _coyote_until

## El salto se carga al presionar y se ejecuta al soltar. Asi el hold elige la altura ANTES
## del despegue: cada salto completo usa una sola velocidad inicial y una sola gravedad.
func _begin_jump_charge() -> void:
	# Rodando no hay carga: el salto queda en cola hasta que el rol termine (ver
	# _fire_roll_released_jump) y sale como rebote de wall jump.
	if landing_roll.is_rolling:
		_cancel_jump_charge()
		landing_roll.queue_jump()
		return
	if dash.can_dash_jump():
		_fire_dash_jump()
		return
	# El salto aéreo es un tap inmediato y siempre usa el arco máximo. Solo el suelo (o el coyote)
	# deja cargar, porque ahí el jugador puede elegir la altura sin retrasar una corrección aérea.
	if not _can_ground_jump():
		_on_jump(1.0, false)
		return
	if _jump_charge_active:
		return
	_jump_charge_active = true
	_jump_charge_started_at = World.real_now()

func _release_jump_charge() -> void:
	if not _jump_charge_active:
		return
	var held_seconds := maxf(0.0, World.real_now() - _jump_charge_started_at)
	_cancel_jump_charge()
	# El press ya decidió que este salto es de piso (la carga solo se activa con suelo o coyote): si
	# el borde se perdió mientras cargaba, despega igual con la altura acumulada en vez de gastar el
	# doble salto. Pero esa decisión CADUCA — sostener el botón toda una caída no puede rendir un
	# salto de piso gratis. Vale mientras la carga siga fresca: lo que tarda el hold en madurar, más
	# la gracia del coyote. Pasado eso, el release entra por la cadena normal como cualquier salto aéreo.
	var charge_grace := tuning.jump_hold_time + tuning.jump_coyote_time
	var hold_ratio := 1.0 if tuning.jump_hold_time <= 0.0 else clampf(
			held_seconds / tuning.jump_hold_time, 0.0, 1.0)
	_on_jump(hold_ratio, held_seconds <= charge_grace)

func _cancel_jump_charge() -> void:
	_jump_charge_active = false
	_jump_charge_started_at = -999.0

## `from_ground` lo trae el release de una carga que arrancó en piso: ese salto ya se decidió en el
## press y no vuelve a preguntar por el suelo. El coyote entra recién antes del doble salto, para no
## robarle el turno al wall jump ni al rebote, que hoy ganan cuando no hay piso.
func _on_jump(hold_ratio: float, from_ground: bool) -> void:
	_dodge_queued = false  # saltar descarta un dodge bufferizado pendiente
	pusher.release()
	# (swing release / begin — batch 6)
	# Deslizando una pendiente el salto es el Wall Bounce contra la ladera. Va primero: con
	# `min_slope_angle` bajo 45 la ladera tambien cuenta como piso y saldria el salto comun.
	# El slide sigue pegado a la ladera durante la pausa del rebote y despega solo al vencerla.
	if floor_slide.request_slope_bounce():
		landing_roll.cancel()
		_cancel_jump_impulse()
		_cancel_attack_for_bounce()
		enemy_bounce.cancel()
		floater.cancel_float()  # el rebote impone su propia vertical: el hang la re-pisaria a 0
		air_state = AirState.AIRBORNE
		return
	if from_ground or World.on_solid_floor(self):
		# Saltar desde un floor slide conserva jump_momentum_keep del slide como momentum aereo.
		if floor_slide.is_sliding:
			floor_slide.launch_into_jump()
		# El salto pedido rodando no pasa por aca (queda en cola, ver _begin_jump_charge): esto solo
		# asegura que un salto de piso nunca conviva con un rol.
		landing_roll.cancel()
		_start_jump_impulse(_jump_direction_from_input(), hold_ratio, true)
		air_state = AirState.AIRBORNE
	elif wall_slide.try_wall_jump(locomotion.camera_relative(locomotion.read_move_input())):
		# Contra una pared el salto SIEMPRE es rebote hacia afuera (aunque el slide se
		# haya cortado este frame): no consume ni recarga el doble salto.
		_cancel_jump_impulse()
		_cancel_attack_for_bounce()
		enemy_bounce.cancel()  # un rebote en enemigo en pausa no puede pisarle la salida
		floater.cancel_float()  # el rebote impone su propia vertical: el hang la re-pisaria a 0
		air_state = AirState.AIRBORNE
	elif enemy_bounce.try_bounce(locomotion.camera_relative(locomotion.read_move_input())):
		_cancel_jump_impulse()
		_cancel_attack_for_bounce()
		mover.cancel_mover(Mover.CancelReason.ATTACK_RULE)
		floater.cancel_float()  # el rebote impone su propia vertical: el hang la re-pisaria a 0
		air_state = AirState.AIRBORNE
	elif World.real_now() < _coyote_until:
		# Caerse de un borde NO gasta el doble salto: dentro de la ventana el salto sigue siendo el
		# de piso, con su alcance mínimo y todo. _start_jump_impulse cierra la ventana al despegar.
		_start_jump_impulse(_jump_direction_from_input(), hold_ratio, true)
		air_state = AirState.AIRBORNE
	elif _can_double_jump and double_jump_enabled and not mover.blocks_jump():
		_set_double_jump_available(false)
		_start_jump_impulse(_jump_direction_from_input(), hold_ratio, false)
		air_state = AirState.AIRBORNE
		_burst_double_jump()

## Salto de APOYO: el salto de piso completo, pedido desde un estado que sostenia al jugador en el
## aire (hoy el agarre del Brazo, ver PlayerArmGrab). No entra en la cadena de _on_jump — o sea que
## no consume el doble salto ni depende del coyote: mientras estabas agarrado tenias piso, y al
## soltarte el impulso sale como si despegaras de el. `hold_ratio` 1.0 = potencia maxima.
## `forced_direction` (horizontal, ya en coordenadas de mundo) pisa el rumbo del stick: lo usa el
## salto que CORTA un recorrido en curso, donde la direccion la eligio el recorrido y no el input.
## `power_scale` > 1 agranda el salto entero (altura y avance) sin cambiar su duracion: lo usa la
## cuerda del filo, que premia la velocidad del pendulo.
func jump_from_support(hold_ratio := 1.0, forced_direction := Vector3.ZERO, power_scale := 1.0) -> void:
	_dodge_queued = false
	pusher.release()
	_cancel_jump_charge()
	var direction := forced_direction if forced_direction.length_squared() > 0.0001 			else _jump_direction_from_input()
	_start_jump_impulse(direction, hold_ratio, true, power_scale)
	air_state = AirState.AIRBORNE

## Subida de un doble salto a potencia maxima, recto hacia arriba, sin gastar el doble salto ni
## heredar la velocidad de una plataforma. La usa el rebote en enemigos con el stick neutro
## (PlayerEnemyBounce._fire): sale con la misma potencia que el doble salto.
func jump_straight_up_like_double_jump() -> void:
	_cancel_jump_charge()
	_start_jump_impulse(Vector3.ZERO, 1.0, false)
	air_state = AirState.AIRBORNE

## Salto base y doble salto comparten una parabola dirigida definida por altura, distancia y
## duracion. La fuerza vertical y la gravedad se calculan: no son knobs de tuning.
func _start_jump_impulse(direction: Vector3, hold_ratio: float, from_ground: bool, power_scale := 1.0) -> void:
	Sfx.play(self, Sfx.Event.JUMP)
	# Todo salto propulsado cancela cualquier ataque en curso y su recovery post-cadena (jump-cancel)
	# para que se pueda volver a atacar en el primer frame tras despegar.
	combat.cancel_attack_routines()
	var ac := get_node_or_null("AnimationController") as PlayerAnimationController
	if ac != null:
		ac.cancel_attack_pose()
	# Todo salto propulsado arranca con gravedad normal: si un Floater siguiera activo su fall_scale
	# escalaria la subida (o con 0.0 la anularia pisando vertical_velocity a 0), asi que el hang muere
	# al saltar. Vale para el salto de piso y el doble salto (ambos entran por aca).
	floater.cancel_float()
	# Un hop/plunge PARTIAL del golpe sigue escribiendo la vertical cada frame: le pisaria el impulso
	# al salto. SUPERSEDED y no ATTACK_RULE: con stop_on HIT esa via detonaria su Floater.
	if mover.is_partial():
		mover.cancel_mover(Mover.CancelReason.SUPERSEDED)
	_cancel_launch_arc()  # saltar es una salida del arco: le devuelve la vertical al player
	# Suelta lunge, lock_facing y lock_movement del golpe anterior (p. ej. el launcher o el push de
	# tap adelante + Y, 0.4 s) para que el salto salga con direccion y avance limpios.
	locomotion.cancel_lunge()
	_coyote_until = -INF  # todo salto propulsado gasta la gracia: nunca rinde dos veces
	_jump_direction = Vector3(direction.x, 0.0, direction.z).normalized()
	_jump_forward_scale = (_ground_jump_forward_scale() if from_ground else 1.0) * power_scale
	# La lista de colisiones puede limpiarse entre el input y este salto. Conservamos la velocidad
	# del último apoyo válido, actualizada después de cada move_and_slide mientras hay piso real.
	_jump_platform_velocity = _grounded_platform_velocity if from_ground else Vector3.ZERO
	_jump_control = JumpControl.LOCKED
	_jump_elapsed = 0.0
	_jump_apex_height = lerpf(tuning.jump_min_apex_height, tuning.jump_max_apex_height,
			clampf(hold_ratio, 0.0, 1.0)) * sprint_scale(PlayerSprint.JUMP_HEIGHT) * power_scale
	_jump_gravity = -8.0 * _jump_apex_height \
			/ maxf(0.001, tuning.jump_duration * tuning.jump_duration)
	vertical_velocity = _jump_launch_vertical_speed()
	_refresh_jump_horizontal_velocity()
	locomotion.set_air_velocity(Vector3.ZERO)

## Estela verde a los pies al gastar el doble salto (mismo verde de traversal que el
## bloque/dodge). World.spawn_trail_burst emite motas continuamente en los pies del jugador
## mientras dura, y las deja atras en el mundo (no pegadas) para que se vean como una estela
## que lo sigue, cada una desvaneciendose sola.
func _burst_double_jump() -> void:
	# Acostado mirando arriba: el impulso del doble salto sale hacia arriba, contra el aire.
	_burst_air_impulse(Vector3.UP, tuning.double_jump_burst_vfx_offset)

## Feedback del empujón del dodge aéreo: el nuevo trail evaporativo verde (y/o el dash de humo si
## `replace_dash_smoke` está apagado), con `aim` como dirección de salida. El fallback (sin ninguno)
## es el estallido del doble salto con el aro PARADO detrás del jugador.
func burst_air_push(aim: Vector3) -> void:
	var used_trail := false
	if dash_trail != null and dash_trail.tuning != null and dash_trail.tuning.enabled:
		dash_trail.burst(aim)
		used_trail = true
	if dash_smoke != null and not (used_trail and dash_trail.replaces_dash_smoke()):
		dash_smoke.burst(aim)
		return
	if used_trail:
		return
	_burst_air_impulse(aim, tuning.airdash_push_vfx_offset, tuning.airdash_push_vfx_duration_scale)

## Aro + siluetas + estela verde: el paquete entero del doble salto, compartido con el empujón aéreo.
func _burst_air_impulse(aim: Vector3, offset: Vector3, duration_scale := 1.0) -> void:
	_spawn_traversal_burst(tuning.double_jump_burst_vfx, offset,
			tuning.double_jump_burst_vfx_scale, aim, duration_scale)
	# Siluetas del impulso (las mismas del sprint, con el perfil del doble salto). Es la única fuente
	# que se pide UNA vez y no por frame: el impulso es un instante, no un estado, así que su ventana
	# la define entera su `active_time`.
	if afterimages != null:
		afterimages.activate(MeshAfterimages.Source.DOUBLE_JUMP)
	if not tuning.double_jump_burst_enabled:
		return
	World.spawn_trail_burst(self, Vector3(0.0, 0.1, 0.0),
			World.COLOR_TRAVERSAL_DASH, World.COLOR_TRAVERSAL_DASH_EMISSION,
			tuning.double_jump_burst_amount, tuning.double_jump_burst_speed,
			tuning.double_jump_burst_gravity, tuning.double_jump_burst_lifetime,
			tuning.double_jump_burst_size)

## Suelta el estallido EN EL MUNDO, no colgando del jugador: el doble salto lo saca volando en el
## mismo frame, y un efecto pegado a él viajaría con el cuerpo en vez de quedarse marcando el punto
## donde arrancó la habilidad. Sin escena asignada no pasa nada.
##
## `aim` orienta el plano del estallido: es la dirección en la que sale la energía, así que un
## salto lo deja ACOSTADO mirando arriba (la patada va contra el suelo). El efecto no es billboard
## justamente para que esa orientación se lea.
func _spawn_traversal_burst(scene: PackedScene, offset: Vector3, burst_scale: float,
		aim: Vector3, duration_scale := 1.0) -> void:
	if scene == null:
		return
	var host := get_parent()
	VfxInjector.spawn_impact(scene, host if host != null else self,
			global_position + offset, burst_scale, false, Color.WHITE, Color.WHITE, 1.0, aim,
			duration_scale)

## Impacto blanco comun de traversal. El modulo que dispara conserva la normal/direccion del
## contacto; Player solo centraliza el tuning y el padre para que wall/enemy/pusher no diverjan.
func spawn_traversal_bounce_vfx(at: Vector3, aim: Vector3) -> void:
	if tuning.traversal_bounce_vfx == null:
		return
	var host := get_parent()
	VfxInjector.spawn_impact(tuning.traversal_bounce_vfx, host if host != null else self,
			at, tuning.traversal_bounce_vfx_scale, false, Color.WHITE, Color.WHITE, 1.0, aim)

## Aros expansivos del bloque de sprint: la misma escena visual del sweet spot, recoloreada por
## reemplazo al lima de traversal. Nacen en el centro del Player pero cuelgan del mundo para que
## éste salga del aro al recibir el impulso.
func spawn_sprint_block_vfx(_at: Vector3, _aim: Vector3) -> void:
	if tuning.sprint_block_vfx == null:
		return
	var host := get_parent()
	VfxInjector.spawn_impact_recolored(tuning.sprint_block_vfx, host if host != null else self,
			global_position + tuning.sprint_block_vfx_offset,
			tuning.sprint_block_vfx_scale,
			World.COLOR_TRAVERSAL_DASH, World.COLOR_TRAVERSAL_DASH,
			tuning.sprint_block_vfx_brightness)

func _jump_direction_from_input() -> Vector3:
	var input := locomotion.read_move_input()
	var camera_dir := locomotion.camera_relative(input)
	return locomotion.movement_direction(input, camera_dir)

func _tick_jump_impulse(delta: float) -> bool:
	if _jump_control == JumpControl.NONE:
		return false
	_jump_elapsed += delta
	_refresh_jump_horizontal_velocity()
	if _jump_control == JumpControl.RELEASED:
		return false
	var release_ratio := clampf(tuning.jump_control_release_percent / 100.0, 0.0, 1.0)
	if _jump_elapsed / maxf(0.001, tuning.jump_duration) >= release_ratio:
		_jump_control = JumpControl.RELEASED
		locomotion.set_air_velocity(_jump_horizontal_velocity)
		return false
	return true

func _refresh_jump_horizontal_velocity() -> void:
	var base_speed := _jump_launch_vertical_speed() * tuning.jump_forward_impulse_ratio
	_jump_horizontal_velocity = _jump_direction * base_speed \
			* sprint_scale(PlayerSprint.JUMP_FORWARD) * _jump_forward_scale

## La colisión de piso del último `move_and_slide()` identifica la plataforma de apoyo. Solo
## `Platform` presta velocidad: el resto del mundo sigue siendo suelo estático. Se pide POR PUNTO
## porque una plataforma que gira lanza distinto en el borde que en el eje.
func _moving_platform_velocity() -> Vector3:
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		if collision == null or collision.get_normal().dot(up_direction) < 0.5:
			continue
		var platform := collision.get_collider() as Platform
		if platform != null:
			var platform_velocity := platform.velocity_at(global_position)
			return Vector3(platform_velocity.x, 0.0, platform_velocity.z)
	return Vector3.ZERO

## Solo las superficies marcadas explícitamente con MovementSurface modifican la velocidad.
func ground_surface_move_speed_multiplier() -> float:
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		if collision == null or collision.get_normal().dot(up_direction) < 0.5:
			continue
		var collider := collision.get_collider() as Node
		if collider == null:
			continue
		var surface := collider.get_node_or_null("MovementSurface")
		if surface != null and surface.get_script() == MOVEMENT_SURFACE_SCRIPT:
			return clampf(float(surface.get("move_speed_multiplier")), 0.0, 1.0)
	return 1.0

func _landing_help_velocity() -> Vector3:
	if vertical_velocity >= 0.0:
		return Vector3.ZERO
	var best_velocity := Vector3.ZERO
	for node in get_tree().get_nodes_in_group("movement_surfaces"):
		var surface := node as Node3D
		if surface == null:
			continue
		var help_velocity := surface.call("landing_help_velocity", global_position, vertical_velocity) as Vector3
		if help_velocity == null:
			continue
		if help_velocity.length_squared() > best_velocity.length_squared():
			best_velocity = help_velocity
	return best_velocity

## El salto de piso solo alcanza su distancia maxima cuando ya llevaba velocidad en la direccion
## elegida. Pedir direccion desde quieto conserva un minimo legible; el doble salto no entra aqui.
func _ground_jump_forward_scale() -> float:
	if _jump_direction.length_squared() < 0.0001:
		return 0.0
	var planar_velocity := Vector3(velocity.x, 0.0, velocity.z)
	var forward_speed := maxf(0.0, planar_velocity.dot(_jump_direction))
	var run_speed := tuning.move_speed * sprint_scale(PlayerSprint.MOVE_SPEED)
	var momentum_ratio := forward_speed / maxf(0.001, run_speed)
	var minimum := clampf(tuning.ground_jump_min_forward_percent / 100.0, 0.0, 1.0)
	return lerpf(minimum, 1.0, clampf(momentum_ratio, 0.0, 1.0))

func _refresh_jump_vertical_trajectory() -> void:
	return

func _jump_launch_vertical_speed() -> float:
	return 4.0 * _jump_apex_height / maxf(0.001, tuning.jump_duration)

## Curva cosenoidal centrada en la cuspide: frena sin esquinas y compensa antes/despues para
## que el area bajo la velocidad siga siendo uno; sin input, distancia y duracion no cambian.
func _jump_apex_speed_multiplier() -> float:
	var half_window := clampf(tuning.jump_apex_slowdown_window_percent / 200.0, 0.0, 0.5)
	if half_window <= 0.0:
		return 1.0
	var normalized_time := clampf(_jump_elapsed / maxf(0.001, tuning.jump_duration), 0.0, 1.0)
	var distance_from_apex := absf(normalized_time - 0.5)
	var shape := 0.0
	if distance_from_apex < half_window:
		var phase := distance_from_apex / half_window
		shape = 0.5 + 0.5 * cos(PI * phase)
	var strength := clampf(tuning.jump_apex_slowdown_strength, 0.0, 1.0)
	var average_multiplier := 1.0 - strength * half_window
	return (1.0 - strength * shape) / maxf(0.001, average_multiplier)

## Un salto en curso gana sobre el arco del bloque (saltar cancela el launch, es una de las salidas
## que el jugador tiene), y el arco gana sobre la gravedad normal mientras dure.
func _active_gravity() -> float:
	if _jump_control != JumpControl.NONE:
		return _jump_gravity
	if World.real_now() < _launch_until and _launch_gravity < 0.0:
		return _launch_gravity
	return tuning.gravity

## Suelta la autoridad vertical del player. Cancela también el arco de un launch de bloque: salto y
## arco son la MISMA autoridad (los dos imponen su gravedad), así que todo lo que corta uno corta el
## otro — aterrizar, ser golpeado, dashear, un Mover o un bump nuevo. Unificarlo acá evita tener que
## acordarse de cancelar el arco en cada uno de esos puntos por separado.
func _cancel_jump_impulse() -> void:
	_cancel_launch_arc()
	# Aterrizar, el wall jump, el rebote y el stun entran por acá: todos cierran la gracia. Sin esto
	# un aterrizaje corto dejaría viva la ventana abierta al caerse del borde anterior.
	_coyote_until = -INF
	_jump_control = JumpControl.NONE
	_jump_direction = Vector3.ZERO
	_jump_elapsed = 0.0
	_jump_gravity = 0.0
	_jump_apex_height = 0.0
	_jump_horizontal_velocity = Vector3.ZERO
	_jump_platform_velocity = Vector3.ZERO
	_jump_forward_scale = 1.0

func _on_dodge() -> void:
	# En el filo B bombea el pendulo: no cancela el agarre ni consume airdash.
	if arm_grab.is_grabbing() and not arm_grab.release_into_dash():
		return
	_cancel_jump_charge()
	# Golpe casi completo (pasado el umbral): no lo cortamos, se buferea y sale al terminar.
	# Golpe temprano o sin golpe: dashea ya (cancela el ataque).
	if locomotion.is_attacking() and locomotion.attack_progress() >= tuning.dodge_cancel_attack_threshold:
		_dodge_queued = true
		return
	_dodge_queued = false
	combat.cancel_attack_routines()
	mover.cancel_mover(Mover.CancelReason.ATTACK_RULE)
	pusher.release()
	dash.dodge()

# ---- API pública (armas, pickups, combate, traversal) ----

func restore_double_jump() -> void:
	_set_double_jump_available(true)

func has_double_jump() -> bool:
	return _can_double_jump and double_jump_enabled

## Corta el arco del salto (normal o doble) desde afuera. Lo pide el dodge: el dash elige rumbo
## propio, y si la parabola le sobrevive el jugador vuelve a la direccion con la que despego —
## mientras sigue LOCKED porque el horizontal se lo pisa _jump_horizontal_velocity, y ya
## RELEASED porque esa misma velocidad es la air_idle_velocity a la que tiende sin input.
func cancel_jump_arc() -> void:
	_cancel_jump_impulse()

func restore_airdash() -> void:
	dash.restore_airdash()

## Empezar una carga en el aire cuelga al jugador con un Floater, igual que cualquier otro ataque
## que sostiene. Antes era un freno de caida propio con desgaste por uso (air_charge_fall_control);
## ahora es el mismo primitivo que todo lo demas y sin escalado.
func apply_air_charge_float() -> void:
	if is_on_floor():
		return
	var f := tuning.air_charge_floater
	if f != null:
		floater.start_float(f.duration, f.fall_scale)

func apply_air_kill_reset() -> void:
	air_kill_reset.apply_air_kill_reset()

## Verbo de atacante de Hurtbox: corre antes de que un golpe del Player cobre daño.
func before_dealing_hit(hurtbox: Hurtbox) -> void:
	finisher.before_dealing_hit(hurtbox)

func activate_action_world_switch() -> void:
	action_world_switch.activate()

func take_damage(amount: float) -> bool:
	return player_health.take_damage(amount)

func receive_stun(stun_settings: StunSettings, mode := PlayerStun.Mode.STILL,
		push_direction := Vector3.ZERO, horizontal_speed := 0.0, vertical_speed := 0.0) -> bool:
	if stun_settings == null or escape.is_invulnerable():
		return false
	var stunned := try_apply_stun(
			stun_settings.duration_for(is_airborne()),
			stun_settings.poise_damage,
			mode,
			push_direction,
			horizontal_speed,
			vertical_speed)
	# Despues del stun: si este golpe llena la barra, el escape cancela el stun que acaba de entrar.
	_register_hit(push_direction, stun_settings.escape_fill)
	return stunned

## Todo golpe que te conecta: sangre, fogonazo blanco y un pedazo de la barra de escape.
func _register_hit(hit_direction: Vector3, escape_fill: float) -> void:
	if escape.is_invulnerable():
		return
	_blood.burst(global_position + Vector3.UP * 1.0, hit_direction)
	play_combat_flash(tuning.hit_flash_color, tuning.hit_flash_energy, tuning.hit_flash_time, true)
	escape.add_fill(escape_fill)

## La barra se lleno: sale el stun, vuelve el control y empiezan los i-frames (PlayerEscape).
func _on_escaped(duration: float) -> void:
	_end_juggle()
	stun.cancel()
	pusher.cancel()
	if tuning.escape_restores_air_resources:
		restore_double_jump()
		restore_airdash()
	play_combat_flash(tuning.escape_flash_color, tuning.escape_flash_energy, duration, true)

## Gate del stun: el golpe come poise y solo stunea si quiebra la reserva. Ya stuneado no hay
## poise que romper (está quebrado): el golpe entra directo y extiende.
## Único embudo de stun del player (melee/ranged enemigo y spike_wall llaman esto o receive_stun,
## que redirige aquí) — por eso los i-frames del dodge se cortan ACÁ, no en Hurtbox.can_receive_hit:
## el stun de los ataques enemigos llega directo por este método, sin pasar por el Hurtbox.
func try_apply_stun(duration: float, poise_damage: float, mode := PlayerStun.Mode.STILL,
		push_direction := Vector3.ZERO, horizontal_speed := 0.0, vertical_speed := 0.0,
		feedback_color := Color.TRANSPARENT) -> bool:
	if dash.is_invulnerable() or escape.is_invulnerable():
		return false
	if not is_stunned() and not poise.take_poise_damage(poise_damage, is_armored()):
		_play_poise_chip_flash()  # aguanté: fogonazo blanco, sin stun
		return false
	apply_stun(duration, mode, push_direction, horizontal_speed, vertical_speed, feedback_color)
	return true

func apply_stun(duration: float = -1.0, mode := PlayerStun.Mode.STILL,
		push_direction := Vector3.ZERO, horizontal_speed := 0.0, vertical_speed := 0.0,
		feedback_color := Color.TRANSPARENT) -> void:
	if pusher.is_grab_pull():
		return  # el tiron GRABBED del Brazo solo lo cortan el salto y el dash
	var stun_duration := tuning.default_stun_duration if duration < 0.0 else duration
	_stun_feedback_color = feedback_color if feedback_color.a > 0.0 else tuning.stun_color
	_dodge_queued = false
	locomotion.cancel_lunge()
	wall_slide.cancel()
	floor_slide.cancel()
	landing_roll.cancel()
	enemy_bounce.cancel()
	var keep_juggle := is_juggling()
	if not keep_juggle:
		_juggle = false
		mover.cancel_mover(Mover.CancelReason.STUN)  # el stun corta un launch en curso
		floater.cancel_float()  # el stun corta cualquier hang del Floater
	pusher.cancel()
	dash.cancel()
	_cancel_jump_charge()
	_cancel_jump_impulse()
	sprint.cancel()  # comerse un golpe apaga la carrera: el sprint se vuelve a ganar corriendo
	if combat != null:
		combat.cancel_input()
	if keep_juggle:
		# El golpe que re-stunea en el juggle no toca la vertical: la manda el Mover/Floater del atacante.
		bump_velocity = Vector3.ZERO
		stun.apply(stun_duration, mode)
		return
	match mode:
		PlayerStun.Mode.PUSH:
			push_direction.y = 0.0
			if push_direction.length_squared() > 0.0001:
				set_momentum(push_direction.normalized() * horizontal_speed)
			else:
				bump_velocity = Vector3.ZERO
			vertical_velocity = vertical_speed
			air_state = AirState.AIRBORNE
		_:
			bump_velocity = Vector3.ZERO
			if is_on_floor():
				vertical_velocity = -1.0
	stun.apply(stun_duration, mode)

func fire_action_world_switch() -> void:
	action_world_switch.fire_action()

## Pide un Floater para el propio jugador (lo usan los golpes que conectan en el aire: air-hit-stall
## y el impacto del dash ofensivo, ver WeaponBase._register_air_hit_float y PlayerDash._on_dash_hit
## — sus dos unicos llamadores, ambos "al conectar"). En el aire TOMA la autoridad vertical: cancela
## el salto en curso —suba o caiga— y snapea la vertical a 0 para que el hitstop se lea como una
## pausa real, tambien si el golpe te agarro subiendo. Es la contraparte simetrica de saltar, que a
## su vez cancela el Floater (ver _start_jump_impulse): salto y hang nunca coexisten, gana el ultimo
## pedido. No actúa en piso. `fall_scale` 0 = hold total; 0.15 = deriva lenta (como el air stall). No
## gasta el doble salto: la ventana existe para que el jugador lo use. La duración y el fall_scale
## los define el ataque (por arma/ataque, en su tuning). Ver combat/floater.gd.
func request_float(duration: float, fall_scale: float) -> void:
	# El dash es dueño de su propia vertical mientras corre (el glue hace return temprano y dash.tick
	# pisa velocity). Un float pedido durante el dash arrancaria un hang fantasma que deja al jugador
	# flotando a ras de piso con is_on_floor() en false (el bloque de piso nunca lo re-asienta ni le
	# devuelve el doble salto), y el impacto del cargado borraria un salto recien buffereado. El dash
	# termina y recien ahi el jugador vuelve a aceptar floats.
	if is_on_floor() or dash.is_dashing:
		return
	_cancel_jump_impulse()
	vertical_velocity = 0.0
	air_state = AirState.AIRBORNE
	floater.start_float(duration, fall_scale)

## Ejecuta un recorrido vertical ya decidido por un ataque. El Player solo prepara su estado fisico
## y entrega el perfil al Mover: distancia, velocidad, contactos y Float final viven en el arma.
func request_mover(settings: MoverSettings) -> void:
	if settings == null or pusher.is_grab_pull():
		return
	# Solo-Floater condicionado a conectar: arma el pendiente en Mover sin cortar salto/caida si
	# el golpe pasa de largo (whiff). Al conectar, Mover.mark_owner_landed_hit pide `request_float`.
	if settings.only_floater and settings.floater_activated_on_hit:
		mover.start_mover(settings)
		return
	_dodge_queued = false
	# Los slides los corta el Mover que TOMA el cuerpo (mode TOTAL ejecuta su propio move_and_slide,
	# ver Mover.tick). Un `only_floater` no mueve nada —solo pide hang— y ademas IGNORA `mode`, asi
	# que ahi el modo es un valor que nadie eligio: vale el default TOTAL. Sin este guard, un golpe
	# aereo cuyo unico efecto es colgar cancelaba el wall slide en silencio, y que lo hiciera o no
	# dependia de si su .tres arrastraba un `mode = 1` de cuando tenia recorrido real (el paso 2 del
	# combo aereo de la Espada lo cortaba; el paso 1, identico en efecto, no).
	if settings.mode == MoverSettings.Mode.TOTAL and not settings.only_floater:
		wall_slide.cancel()
		floor_slide.cancel()
		landing_roll.cancel()
		enemy_bounce.cancel()
	pusher.cancel()
	# Un atacante enemigo que te sube/cuelga MIENTRAS estas stuneado (el lanzador de la esfera): el stun
	# no se cancela, entra el juggle aereo (ver _tick_stunned). Tu propia arma no puede llegar aca
	# stuneado, asi que cualquier request_mover con stun activo es de un enemigo.
	var juggle := is_stunned()
	if juggle:
		_juggle = true
	else:
		stun.cancel()
	dash.cancel()
	floater.cancel_float()
	_cancel_jump_impulse()
	air_state = AirState.AIRBORNE
	# only_floater no mueve al cuerpo (Mover.start_mover lo despacha directo al Floater, ver
	# combat/mover.gd): zanjar la vertical entera mataria una subida en curso igual que el bug
	# que se corrigio en request_float. Un Mover con recorrido real si necesita partir en 0: es
	# la autoridad EXCLUSIVA de la vertical mientras dura (ver Mover.tick).
	if settings.only_floater:
		if vertical_velocity < 0.0:
			vertical_velocity = 0.0
	else:
		vertical_velocity = 0.0
	mover.start_mover(settings)
	# Tracking (MoverSettings.tracking): fija el objetivo al arrancar y lo persigue cada tick.
	_mover_track_target = null
	_mover_track_stop = settings.tracking_stop_distance
	_mover_track_vertical = settings.tracking_vertical
	if settings.tracking and not settings.only_floater and not juggle:
		_mover_track_target = lock_on.attack_target()
		_steer_mover_tracking()
	if juggle:
		_extend_juggle_stun(settings)

## Hay objetivo para un Mover con tracking (ver MoverSettings.tracking_requires_target).
func has_tracking_target() -> bool:
	return lock_on.attack_target() != null

## Reorienta el Mover en curso hacia el objetivo del tracking y lo termina al llegar. Sin objetivo
## valido (o con el Mover ya parado) se apaga y el recorrido sigue recto.
func _steer_mover_tracking() -> void:
	if _mover_track_target == null:
		return
	if not is_instance_valid(_mover_track_target) or not mover.is_moving():
		_mover_track_target = null
		return
	var to_target := lock_on.aim_point(_mover_track_target) - global_position
	if not _mover_track_vertical:
		to_target.y = 0.0
	if to_target.length() <= _mover_track_stop:
		_mover_track_target = null
		mover.arrive()
		return
	mover.steer(to_target)
	var flat := Vector3(to_target.x, 0.0, to_target.z)
	if flat.length_squared() > 0.0001:
		locomotion.set_facing(flat.normalized())

## Empujon en arco de un ataque enemigo (AttackMovementProfile.enemy_push). Contrato duck-typed
## identico a EnemyBase.push(direction, settings), que es lo que AttackGlue._push_target espera de
## CUALQUIER cuerpo golpeado, Player incluido — "cada enemigo tiene un jugador ahi" tambien vale
## al reves.
##
## A diferencia de EnemyBase.push, esto NO es un arco balistico propio con rebotes: reusa el modo
## PUSH que el Player ya tiene para el stun (ver PlayerStun.Mode, Player._tick_stunned), que deja
## que el momentum se sienta y decaiga en vez de frenar en seco. El poise/stun YA lo consumio
## Hurtbox.receive_hit antes de que este golpe emita `landed` (mismo orden que en EnemyBase.push:
## "todos los pushes corren DESPUES de que el golpe cobro el poise"), asi que alcanza con
## is_stunned() — si el poise aguanto, no hay push.
func push(direction: Vector3, settings: PushSettings) -> void:
	if not is_stunned() or dash.is_invulnerable():
		return
	_end_juggle()  # el remate te manda volando: corta la subida y el hang
	direction.y = 0.0
	if direction.length_squared() < 0.0001 or settings == null:
		return
	var launch := settings.initial_velocity()
	stun.mode = PlayerStun.Mode.PUSH
	set_momentum(direction.normalized() * launch.x)
	vertical_velocity = launch.y
	air_state = AirState.AIRBORNE

## Verbo de atacante enemigo (duck typing, ver Hurtbox): te lleva AL AIRE con `launch_velocity`
## (horizontal + vertical, ya en mundo) y te deja stuneado en modo PUSH para que el combo siga en el
## aire. Entra aunque el golpe no haya stuneado antes: es el stun mismo. Invulnerable no se lanza.
func launch_up(launch_velocity: Vector3, stun_duration := -1.0) -> void:
	if dash.is_invulnerable() or escape.is_invulnerable():
		return
	var planar := Vector3(launch_velocity.x, 0.0, launch_velocity.z)
	apply_stun(stun_duration, PlayerStun.Mode.PUSH, planar, planar.length(), launch_velocity.y)

## Verbo de atacante enemigo (duck typing): el agarre desde lejos. Te jala en linea recta hacia
## `point` a `speed` m/s y te deja plantado ahi. Es el tiron GRABBED del Brazo (Pusher): mientras dura
## nada lo corta salvo SALTAR o DASHEAR, asi que escapar del agarre es un gesto del jugador.
## `locked`: el agarre que no se suelta. El tiron va con stun, asi que no hay input (ni salto ni dash
## que lo corten); `_tick_stunned` le deja el cuerpo al tiron mientras dura.
func pull_toward(point: Vector3, speed: float, locked := false) -> void:
	if dash.is_invulnerable() or escape.is_invulnerable() or speed <= 0.0:
		return
	var direction := point - global_position
	direction.y = 0.0
	if direction.length_squared() < 0.01:
		return
	var settings := PushSettings.new()
	settings.initial_speed = speed
	settings.angle_degrees = 0.0
	settings.acceleration = 0.0  # linea recta: sin gravedad durante el tiron
	settings.floor_bounce_times = 0
	# Un tiron a ras de piso termina al primer frame (el pusher cierra al tocar suelo): se apunta un
	# poco por encima para que despegue y llegue en el aire.
	request_pusher(settings, direction, point + Vector3.UP * 0.4, true)
	_enemy_pull = pusher.is_grab_pull()
	if locked and _enemy_pull:
		stun.apply(0.1, PlayerStun.Mode.STILL)

## Verbo de atacante enemigo (duck typing): te deja stuneado en el lugar `duration` segundos sin
## pasar por el poise: mientras dura no hay input. Lo usa el agarre que no se suelta (RangedAttack).
func seize(duration: float) -> void:
	if escape.is_invulnerable():
		return
	apply_stun(duration, PlayerStun.Mode.STILL)

## Pide un arco cinematico para el Player. Solo lo llama WeaponBase al resolver el Pusher que
## vive dentro del MoverSettings del ataque.
## `grab`: el tiron GRABBED del Brazo (ver PlayerPusher.start_pusher). Mientras dura, ningun otro
## pusher, Mover, bump, force_dash ni stun lo pisa: solo el salto y el dash lo sueltan.
func request_pusher(settings: PushSettings, direction: Vector3, aim_at := Vector3.INF,
		grab := false) -> void:
	if settings == null or pusher.is_grab_pull():
		return
	_dodge_queued = false
	mover.cancel_mover(Mover.CancelReason.SUPERSEDED)
	wall_slide.cancel()
	floor_slide.cancel()
	landing_roll.cancel()
	enemy_bounce.cancel()
	stun.cancel()
	dash.cancel()
	floater.cancel_float()
	_cancel_jump_impulse()
	air_state = AirState.AIRBORNE
	vertical_velocity = 0.0
	pusher.start_pusher(settings, direction, aim_at, grab)

func attack_step(duration: float) -> void:
	locomotion.attack_step(duration)

func hold_airborne_for_attack() -> void:
	if not is_on_floor():
		air_state = AirState.AIRBORNE

## Un rebote en enemigo corta cualquier golpe en curso, como el dodge temprano: rutinas de las armas
## (hoja, combo, cargados), el lunge, un dodge encolado, el pusher y la pose del golpe.
func _cancel_attack_for_bounce() -> void:
	_dodge_queued = false
	combat.cancel_attack_routines()
	locomotion.cancel_lunge()
	pusher.release()
	var ac := get_node_or_null("AnimationController") as PlayerAnimationController
	if ac != null:
		ac.cancel_attack_pose()

## Hooks del Mover con `maintain_animation` (ver combat/mover.gd). El recorrido abre la ventana al
## arrancar y la cierra al terminar; adentro, el AnimationController congela el esqueleto en el
## ultimo frame visible del golpe durante el hueco entre el fin del clip y el fin del recorrido.
func begin_maintain_animation() -> void:
	var ac := get_node_or_null("AnimationController") as PlayerAnimationController
	if ac != null:
		ac.begin_maintain_animation()

func end_maintain_animation() -> void:
	var ac := get_node_or_null("AnimationController") as PlayerAnimationController
	if ac != null:
		ac.end_maintain_animation()

## Techo del momentum. `sprint_scaled` decide QUIÉN es dueño de la velocidad resultante:
## - false (default): la fuente es EXTERNA y manda ella — bloque de launch, knockback, spike wall.
##   Capea contra el techo base para que el impulso sea el mismo se venga corriendo o sprinteando:
##   un bloque que promete una distancia tiene que cumplirla siempre. (Los bloques suelen pedir MÁS
##   de lo que el techo permite, así que este recorte no es un detalle: ES la distancia que entregan.)
## - true: la velocidad la generó el propio jugador con su movimiento (wall jump, Wall Impulse), y
##   ahí el sprint sí tiene que poder empujar el techo o el recorte se come el bono en las cadenas.
## Techo DURO de la velocidad horizontal real, aplicado al final sobre la suma de locomocion +
## momentum + slide. A diferencia de `momentum_max_speed` (que techa solo el exceso y por eso
## depende de cuanto valga `move_speed`), este es el numero que se ve en pantalla. El dash no
## pasa por aca: corta antes en _physics_process porque es dueño de su propia velocidad.
func clamp_max_speed(horizontal: Vector3) -> Vector3:
	if tuning.max_speed <= 0.0:
		return horizontal
	return horizontal.limit_length(tuning.max_speed)

func _momentum_max_speed(sprint_scaled: bool) -> float:
	if not sprint_scaled:
		return tuning.momentum_max_speed
	return tuning.momentum_max_speed * sprint_scale(PlayerSprint.MOMENTUM_MAX)

func add_momentum(v: Vector3, sprint_scaled := false) -> void:
	bump_velocity = (bump_velocity + v).limit_length(_momentum_max_speed(sprint_scaled))

func set_momentum(v: Vector3, sprint_scaled := false) -> void:
	bump_velocity = v.limit_length(_momentum_max_speed(sprint_scaled))

## Launch de un bloque: el bloque manda el arco completo. A diferencia de `bump`, trae su propia
## gravedad (derivada de altura + duración, igual que el salto del player) y un lock que apaga el
## stick, así la distancia que promete el inspector es la que se recorre. Salto y dash lo cancelan:
## el lock solo apaga el movimiento, no las acciones.
func launch_arc(dir: Vector3, h_speed: float, v_speed: float, arc_gravity: float,
		lock_time: float) -> void:
	bump(dir, h_speed, v_speed)
	if arc_gravity >= 0.0:
		return
	_launch_gravity = arc_gravity
	# La gravedad propia dura todo el vuelo; el lock del stick, solo el tramo pedido.
	_launch_until = World.real_now() + maxf(0.0, lock_time) + _launch_air_time(v_speed, arc_gravity)
	_launch_lock_until = World.real_now() + maxf(0.0, lock_time)

## Segundos hasta que el arco vuelve a la altura de salida, con la gravedad del propio launch.
func _launch_air_time(v_speed: float, arc_gravity: float) -> float:
	return 2.0 * v_speed / -arc_gravity if arc_gravity < 0.0 else 0.0

## El launch bloquea SOLO el input de movimiento (mismo criterio que el wall jump). Saltar o
## dashear siguen disponibles y cancelan el arco por su cuenta.
func launch_blocks_move_input() -> bool:
	return World.real_now() < _launch_lock_until and not is_on_floor()

## Apaga el input de movimiento por unos segundos, sin tocar la vertical ni el momentum: lo pide
## quien ya eligio la direccion del cuerpo y no quiere que el stick se la corrija (hoy, cortar el
## viaje al ledge). Mismo criterio que los otros locks: saltar y dashear siguen disponibles.
func lock_move_input(seconds: float) -> void:
	if seconds <= 0.0:
		return
	_momentum_lock_until = World.real_now() + seconds

func momentum_blocks_move_input() -> bool:
	return World.real_now() < _momentum_lock_until and not is_on_floor()

func _cancel_launch_arc() -> void:
	_launch_gravity = 0.0
	_launch_until = -999.0
	_launch_lock_until = -999.0

func bump(dir: Vector3, h_speed: float, v_speed: float) -> void:
	if pusher.is_grab_pull():
		return
	_dodge_queued = false
	wall_slide.cancel()
	floor_slide.cancel()
	landing_roll.cancel()
	enemy_bounce.cancel()
	mover.cancel_mover(Mover.CancelReason.SUPERSEDED)  # un bump corta un launch en curso
	pusher.cancel()
	floater.cancel_float()  # un bump (knockback/rebote) corta el hang del Floater
	dash.cancel()
	_cancel_jump_impulse()
	# La fuente PISA tu momentum, no se le suma: un bloque que promete una distancia tiene que
	# entregarla igual vengas parado, corriendo o encadenando paredes. (Antes sumaba, y por eso la
	# distancia real dependía de con cuánto llegabas y del recorte del techo global.)
	var horizontal := Vector3(dir.x, 0.0, dir.z)
	if horizontal.length_squared() > 0.0001:
		set_momentum(horizontal.normalized() * h_speed)
	else:
		bump_velocity = Vector3.ZERO
	vertical_velocity = v_speed
	air_state = AirState.AIRBORNE

func force_dash(dir: Vector3, distance: float, duration: float, boost_bump_momentum := false,
		deals_damage := false) -> void:
	if pusher.is_grab_pull():
		return
	_dodge_queued = false
	mover.cancel_mover(Mover.CancelReason.SUPERSEDED)
	pusher.cancel()
	wall_slide.cancel()
	floor_slide.cancel()
	landing_roll.cancel()
	enemy_bounce.cancel()
	dash.force_dash(dir, distance, duration, boost_bump_momentum, deals_damage)

## Reorienta el force_dash activo sin reiniciarlo. Lo usa el sweet spot aereo de la Espada para
## seguir al objetivo; en un dodge normal PlayerDash ignora esta llamada.
func steer_force_dash(dir: Vector3) -> void:
	dash.steer_force_dash(dir)

## Programa un impulso que PlayerDash aplica solo al terminar naturalmente el dash actual.
func set_dash_exit_bop(dir: Vector3, forward_speed: float, vertical_speed: float) -> void:
	dash.set_exit_bop(dir, forward_speed, vertical_speed)

## Cualquier movimiento dirigido por locomocion cancela el control vertical de combate en curso.
func _cancel_controlled_movement() -> void:
	mover.cancel_mover(Mover.CancelReason.SUPERSEDED)
	pusher.cancel()
	floater.cancel_float()
	_cancel_jump_impulse()

func _tick_stunned(delta: float) -> void:
	wall_slide.cancel()
	floor_slide.cancel()
	landing_roll.cancel()
	enemy_bounce.cancel()
	# Agarre enemigo sin escape (pull_toward locked): el tiron sigue siendo dueño del cuerpo y el
	# stun solo quita el input. Se estira mientras el tiron dure.
	if _enemy_pull and pusher.is_grab_pull():
		pusher.tick(delta)
		vertical_velocity = velocity.y
		air_state = AirState.GROUNDED if is_on_floor() else AirState.AIRBORNE
		stun.extend(0.1)
		return
	if _juggle and _tick_juggle(delta):
		return
	locomotion.set_air_velocity(Vector3.ZERO)  # el golpe pisa la inercia del input; el knockback vive en bump
	vertical_velocity += tuning.gravity * tuning.stun_gravity_scale * delta
	# Aunque esté stuneado, un cuerpo apilado sobre otro debe despegarse (el stun no lo debe dejar
	# clavado en la cabeza del otro): el knockback vive en bump, el desapilado se suma aparte.
	var unstack := World.character_unstack_velocity(self, World.CHARACTER_UNSTACK_SPEED)
	velocity = bump_velocity + unstack + Vector3(0.0, vertical_velocity, 0.0)
	World.move_and_slide(self)
	if is_on_floor():
		vertical_velocity = -1.0
		air_state = AirState.GROUNDED
	else:
		air_state = AirState.AIRBORNE
	if stun.mode == PlayerStun.Mode.PUSH:
		_bleed_momentum(delta, tuning.stun_bump_decay)
	else:
		bump_velocity = Vector3.ZERO

## Juggle aereo: el Mover del atacante sube al player (TOTAL, dueno del cuerpo) y despues el Floater lo
## deja colgado. Devuelve true si este frame lo resolvio el juggle; false = se acabo y cae como un stun.
func _tick_juggle(delta: float) -> bool:
	if mover.is_moving():
		mover.tick(delta)
		vertical_velocity = 0.0
		air_state = AirState.AIRBORNE
		stun.extend(0.1)
		return true
	if floater.is_floating():
		vertical_velocity = floater.apply_fall(vertical_velocity, tuning.gravity, delta)
		velocity = Vector3(0.0, vertical_velocity, 0.0)
		World.move_and_slide(self)
		air_state = AirState.AIRBORNE
		stun.extend(0.1)
		return true
	_juggle = false
	return false

## Drena el exceso de velocidad a rate constante, escalado por la superficie actual.
func _bleed_momentum(delta: float, override_rate := -1.0) -> void:
	if bump_velocity.length_squared() < 0.01:
		bump_velocity = Vector3.ZERO
		return
	var rate := override_rate
	var surface_scale := 1.0
	if override_rate < 0.0:
		rate = tuning.move_speed / maxf(0.001, tuning.momentum_bleed_seconds_per_unit)
		surface_scale = _bleed_scale()
	_bleed_momentum_for_scale(delta, rate, surface_scale)

## En que esta apoyado el jugador ahora. El orden importa: el suelo gana sobre la pared.
func _bleed_scale() -> float:
	if is_on_floor():
		return tuning.momentum_bleed_ground
	if wall_slide.is_sliding:
		return tuning.momentum_bleed_wall
	return tuning.momentum_bleed_air

func _bleed_momentum_for_scale(delta: float, rate: float, surface_scale: float) -> void:
	bump_velocity = bump_velocity.move_toward(Vector3.ZERO, rate * surface_scale * delta)

## Cuándo hay humo de correr, y son DOS reglas distintas según el sprint:
##
##   sin sprint  una ráfaga al ARRANCAR (`run_dust_burst_duration`) y se corta
##   con sprint  continuo, todo el tiempo que dure
##
## Correr normal soltando humo todo el trayecto convertía al humo en "me estoy moviendo", que es un
## estado y no un evento — y encima le sacaba la exclusiva al sprint, que es el que de verdad tiene
## algo que anunciar. Acotado al arranque, el humo dice "despegué" y el trayecto sostenido vuelve a
## ser señal de sprint. *(2026-08-14)*
##
## El re-arranque sale solo: dejar de correr baja `_was_running`, así que volver a cruzar el umbral
## abre una ráfaga nueva.
func _update_run_smoke(delta: float) -> void:
	var planar_speed := Vector2(velocity.x, velocity.z).length()
	var running := World.on_solid_floor(self) and planar_speed >= tuning.run_dust_min_speed
	if running and not _was_running:
		_run_dust_burst_until = World.real_now() + tuning.run_dust_burst_duration
	_was_running = running
	_update_step_smoke(delta, running, planar_speed)
	if not running:
		_set_run_smoke(false)
		return
	var sprinting := sprint_level() >= tuning.sprint_afterimages_min_level
	_set_run_smoke(sprinting or World.real_now() < _run_dust_burst_until)

## Pisadas: un puff chico y corto cada `run_step_smoke_distance` metros de avance. Es una capa
## APARTE de RunSmoke — la ráfaga de arranque dice "arranqué" y el sprint dice "voy lanzado";
## esto dice "estoy pisando", y por eso es el humo más chico de los tres.
##
## El acumulador se resetea al dejar de correr para que volver a arrancar no suelte una pisada en el
## primer frame: ese momento ya lo cubre la ráfaga de RunSmoke.
func _update_step_smoke(delta: float, running: bool, planar_speed: float) -> void:
	if _step_smoke == null or tuning.run_step_smoke_distance <= 0.0:
		return
	if not running:
		_step_smoke_distance = 0.0
		return
	_step_smoke_distance += planar_speed * delta
	if _step_smoke_distance < tuning.run_step_smoke_distance:
		return
	_step_smoke_distance = 0.0
	_step_smoke.play()

## Polvo del aterrizaje: el remate del arco aéreo, lo que le da peso al salto. Solo sale si la caída
## traía fuerza de verdad — bajar un bordillo o un escalón no es un impacto y anunciarlo convertiría
## el efecto en ruido de fondo.
func _burst_land_smoke(fall_speed: float) -> void:
	if _land_smoke == null or fall_speed < tuning.land_smoke_min_fall_speed:
		return
	_land_smoke.play()

func _set_run_smoke(active: bool) -> void:
	if _run_smoke == null:
		return
	if active:
		# El look sale ENTERO del emisor: el humo ya no se tinta de verde con el sprint. Ese verde
		# competía con las siluetas de [[Afterimages]], que dicen lo mismo y lo dicen mejor — el humo
		# vuelve a ser polvo del piso y nada más. *(2026-08-14)*
		if not _run_smoke.emitting:
			_run_smoke.restart()
			_run_smoke.emitting = true
	elif _run_smoke.emitting:
		# Cortar emision deja que las nubes vivas terminen su lifetime y dissolve, como el push.
		_run_smoke.emitting = false

## Estela del Player Pusher. Igual que PushSmoke del enemigo: las particulas quedan en mundo y al
## terminar solo se corta la emision, para que la cola se disuelva naturalmente.
func _start_push_smoke() -> void:
	if _push_smoke == null:
		return
	if not _push_smoke.emitting:
		_push_smoke.restart()
		_push_smoke.emitting = true

func _stop_push_smoke() -> void:
	if _push_smoke != null:
		_push_smoke.emitting = false

## Corta los FX de movimiento de una. Lo usan los cortes tempranos del frame (stun, Mover total,
## dash): ahí el player no se mueve por locomoción y el cálculo normal nunca llega a correr, así que
## sin esto el humo quedaría emitiendo colgado.
##
## Las siluetas NO se cortan acá: no son un emisor con estado que haya que apagar, sino una ventana
## que se extiende sola mientras alguien la pida. Dejar de pedirla ES apagarla, y la cola que ya
## salió se desvanece por su propio fade — que es justo lo que se quiere al entrar en stun.
func _stop_movement_fx() -> void:
	_set_run_smoke(false)
	# Las pisadas ya emitidas se apagan solas (son one-shot), pero el contador sí se reinicia: salir
	# de un dash o de un stun no puede soltar una pisada en el primer frame de vuelta.
	_step_smoke_distance = 0.0

## Dash de humo de los golpes pagados: lo pide cada frame mientras el gesto que costo barra siga
## corriendo; DashSmoke.follow decide con la velocidad si el cuerpo se esta moviendo.
func _update_meter_dash_smoke() -> void:
	if meter_dash_smoke == null:
		return
	var weapon := combat.active_weapon()
	var paid := weapon != null and weapon.is_paid_attack_playing() and not is_stunned()
	meter_dash_smoke.follow(velocity, paid, paid and weapon.sweet_spot)

## Siluetas de los dos estados SOSTENIDOS de traversal (ver visual/mesh_afterimages.gd). Se piden
## cada frame a propósito: `activate` extiende la ventana en vez de reiniciarla, así que pedirlas
## mientras el estado dure es todo el control que hace falta — no hay un timer que mantener.
##
## El dash no está acá: su frame corta antes (ver _physics_process) y las pide PlayerDash.tick.
func _set_traversal_afterimages() -> void:
	if afterimages == null:
		return
	# La pared gana si se dan las dos: el wall slide es el estado más específico, y su perfil está
	# tuneado para un cuerpo que casi no cambia de pose.
	if wall_slide.is_sliding:
		# La pared por sí sola ya no deja siluetas: son la firma visual del boost obtenido del bloque.
		if sprint.is_block_boost_active():
			afterimages.activate(MeshAfterimages.Source.WALL_SLIDE, false,
					sprint.block_boost_remaining_ratio())
	elif sprint_level() >= tuning.sprint_afterimages_min_level:
		var boost_brightness := sprint.block_boost_remaining_ratio() \
				if sprint.is_block_boost_active() else 1.0
		afterimages.activate(MeshAfterimages.Source.SPRINT, false, boost_brightness)

func _set_double_jump_available(available: bool) -> void:
	if _can_double_jump == available:
		return
	_can_double_jump = available
	double_jump_changed.emit(_can_double_jump)

## Carga el medidor de poise desde el tuning. Publico: cambiar el .tres en caliente
## necesita re-aplicarlo, porque Poise guarda los valores, no lee el Resource cada golpe.
func setup_poise() -> void:
	poise.poise_max = tuning.poise_max
	poise.armor_bonus = tuning.armor_poise_bonus
	poise.decay_per_second = tuning.poise_decay_per_second
	poise.break_levels = tuning.poise_break_levels
	poise.recovery_time = tuning.poise_recovery_time
	poise.clock_owner = self
	poise.reset()

## Fogonazo blanco del golpe que comió poise sin quebrarme. Solo emisión: el material vuelve a
## null al apagarse, así que no deja rastro ni compite con el amarillo del stun.
func _play_poise_chip_flash() -> void:
	if _mesh == null or is_stunned():
		return
	if _chip_tween != null and _chip_tween.is_valid():
		_chip_tween.kill()
	if _chip_material == null:
		_chip_material = StandardMaterial3D.new()
		_chip_material.emission_enabled = true
	_chip_material.albedo_color = tuning.poise_chip_color
	_chip_material.emission = tuning.poise_chip_color
	_chip_material.emission_energy_multiplier = tuning.poise_chip_emission_energy
	_mesh.set_surface_override_material(0, _chip_material)
	_chip_tween = create_tween()
	_chip_tween.tween_property(_chip_material, "emission_energy_multiplier", 0.0,
			tuning.poise_chip_time)
	_chip_tween.tween_callback(_clear_poise_chip_flash)

# Si el stun entró durante el destello, el material amarillo ya está puesto: no lo pisamos.
func _clear_poise_chip_flash() -> void:
	if _mesh != null and not is_stunned():
		_mesh.set_surface_override_material(0, null)

## Igual que el wall slide, el flash recorre las mallas reales bajo Visual. El nodo Mesh es solo
## la capsula placeholder y queda invisible cuando el modelo esta activo.
func _collect_combat_flash_meshes(root: Node) -> void:
	if root == null:
		return
	var mesh := root as MeshInstance3D
	if mesh != null:
		_combat_flash_meshes.append(mesh)
	for child in root.get_children():
		_collect_combat_flash_meshes(child)

## Da emision al material toon sin modificar el Resource compartido por otras instancias.
## Los flashes siguen usando `material_overlay`, asi que se componen encima de este brillo base.
func _setup_player_emission() -> void:
	_player_emission_materials.clear()
	for mesh in _combat_flash_meshes:
		if mesh.mesh == null:
			continue
		# El Brazo tiene su propio color (ver `arm_tuning.tres`), no el del cuerpo: se queda
		# afuera de este barrido para que su emision no la pise `player_tuning`.
		if mesh.is_in_group(&"emision_propia"):
			continue
		for surface in range(mesh.mesh.get_surface_count()):
			var base := mesh.get_surface_override_material(surface)
			if base == null:
				base = mesh.mesh.surface_get_material(surface)
			var shader_material := base as ShaderMaterial
			if shader_material == null or shader_material.shader == null \
					or shader_material.shader.resource_path != \
							"res://visual/pixel_art/shaders/pixel_toon.gdshader":
				continue
			var local_material := shader_material.duplicate() as ShaderMaterial
			mesh.set_surface_override_material(surface, local_material)
			_player_emission_materials.append(local_material)
	_refresh_player_emission()
	if not tuning.changed.is_connected(_refresh_player_emission):
		tuning.changed.connect(_refresh_player_emission)

func _refresh_player_emission() -> void:
	for material in _player_emission_materials:
		material.set_shader_parameter(&"emission_color", tuning.player_emission_color)
		material.set_shader_parameter(&"emission_energy", maxf(0.0, tuning.player_emission_energy))
	if _player_glow_light != null:
		_player_glow_light.light_color = tuning.player_emission_color
		_player_glow_light.light_energy = maxf(0.0, tuning.player_glow_light_energy)
		_player_glow_light.omni_range = maxf(0.01, tuning.player_glow_light_range)
		_player_glow_light.visible = tuning.player_glow_light_energy > 0.0 \
				and tuning.player_glow_light_range > 0.0

## Fogonazo aditivo de un ataque que gasto meter. Usa el mismo material_overlay HDR del wall slide:
## conserva el material original del personaje y multiplica el RGB para que el Environment haga bloom.
## `force` lo pinta aunque estes stuneado: lo piden el golpe recibido y el escape.
func play_combat_flash(color: Color, energy: float, duration: float, force := false) -> void:
	if _combat_flash_meshes.is_empty() or (is_stunned() and not force) or duration <= 0.0:
		return
	if _combat_flash_tween != null and _combat_flash_tween.is_valid():
		_combat_flash_tween.kill()
	if _combat_flash_material == null:
		_combat_flash_material = StandardMaterial3D.new()
		_combat_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_combat_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_combat_flash_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_combat_flash_material.albedo_color = Color(color.r * energy, color.g * energy,
			color.b * energy, color.a)
	for mesh in _combat_flash_meshes:
		mesh.material_overlay = _combat_flash_material
	_combat_flash_tween = create_tween()
	_combat_flash_tween.tween_property(_combat_flash_material, "albedo_color:a", 0.0, duration)
	_combat_flash_tween.tween_callback(_clear_combat_flash)

func _clear_combat_flash() -> void:
	for mesh in _combat_flash_meshes:
		if mesh.material_overlay == _combat_flash_material:
			mesh.material_overlay = null

func _on_stunned_started(_duration: float, _mode: PlayerStun.Mode) -> void:
	arm_grab.release()  # un golpe te baja del punto: el stun manda sobre el agarre
	if _mesh == null:
		return
	if _combat_flash_tween != null and _combat_flash_tween.is_valid():
		_combat_flash_tween.kill()
	_clear_combat_flash()
	if _chip_tween != null and _chip_tween.is_valid():
		_chip_tween.kill()  # manda el stun: el fogonazo blanco no le pelea la emisión al amarillo
	if _stun_material == null:
		_stun_material = StandardMaterial3D.new()
		_stun_material.emission_enabled = true
	_stun_material.albedo_color = _stun_feedback_color
	_stun_material.emission = _stun_feedback_color
	_stun_material.emission_energy_multiplier = tuning.stun_emission_energy
	_mesh.set_surface_override_material(0, _stun_material)

func _on_stunned_ended() -> void:
	if _mesh != null:
		_mesh.set_surface_override_material(0, null)

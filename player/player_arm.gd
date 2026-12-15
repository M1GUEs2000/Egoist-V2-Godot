class_name PlayerArm extends Node
## Brazo: puño remoto, habilidad permanente del jugador (ver obsidian/Gameplay/Brazo). No es
## WeaponBase: no ocupa slot X/Y ni usa su motor de combos/swing orbital. Sus taps usan un
## AttackSequence mecanico, pero conservan el ciclo propio de hitbox remoto.
## Un solo boton (tap) con varios usos segun el target resuelto:
## - Combate: golpea al target del lock-on pasivo (lockeado si hay uno, si no el más cercano en
##   el cono de mira — mismo target que usa PlayerLocomotion para el snap del golpe normal). El
##   golpe viaja: sale la cuerda con el antebrazo y conecta cuando el puño llega (ver
##   PlayerArmGrab.start_enemy_reach). Al conectar solo le pega: no hay tiron. En el aire, el
##   impacto deja flotando un instante a los dos cuerpos (ver _apply_hit_float). Daño
##   y poise bajos; genera meter propio y bajo al conectar. Sin limite de golpes ni recarga: cada
##   golpe dispara el siguiente paso de `tuning.tap_sequence` en ronda (pum, pum, pum). No pega mas
##   rapido que `tuning.tap_cadence`: mashear no acelera, encola UN tap de mas.
## - Interaccion: si no hay enemigo, marca el objeto interactuable (fucsia, `ArmInteractable`) mas
##   centrado dentro de la MISMA caja que los filos. El tap le tira la cuerda y el objeto se
##   activa cuando la punta llega; no gasta cargas. El cooldown lo pone el objeto, no el brazo.
## - Ledge: si no hay enemigo ni objeto marcado, marca el borde mas centrado dentro de la caja del lock-on. Los
##   bordes NO se colocan a mano: se detectan en la geometria del nivel (ver LedgeProbe). El tap
##   acerca al jugador, lo deja colgado y conserva el tether durante el recorrido.
## Los bloques de traversal no tienen rama propia: son interactuables (ver TraversalBlockArmHandle).

@export var tuning: ArmTuning

const LEDGE_MARKER_SHADER := preload("res://visual/ledge_lock_marker.gdshader")

## Salio el jalon del tap de empujon (la cuerda llego al punto). Lo escucha la animacion.
signal tap_push_fired

## Interruptor de debug (menu F3, PlayerDebugMenu): apagado, L1 no hace nada y no se dibujan los
## marcadores. Soltar lo que ya estaba agarrado sigue andando, para no dejar al jugador colgado.
var enabled := true

## Golpes al enemigo lanzados: elige el paso de `tap_sequence` en ronda. No hay limite ni recarga.
var _taps_fired := 0
var _player: Player
var _swing_id := 0

## Solo un segundo tap puede esperar a la cadencia. Vence rapido para que mashear no convierta un
## input aislado en una rafaga tardia.
var _pending_tap := false
var _pending_tap_expires_at := -999.0
var _next_tap_ready_at := -999.0

## Cuando se apreto L1 por ultima vez, y si ese apreton puede volverse el TAP de empujon al soltarlo
## rapido: solo si fue al filo o a nada (combate e interactuables tienen su propio tap).
var _press_at := -INF
var _tap_push_eligible := false

@onready var _hitbox: Hitbox = $ArmHitbox
@onready var _marker: MeshInstance3D = $ArmMarker
var _ledge_marker: MeshInstance3D
var _ledge_marker_material: ShaderMaterial
## El atenuado que tiene puesto el circulo ahora (1 = entero). Se guarda para no tocar los uniforms
## del material todos los frames.
var _ledge_marker_dim := 1.0
## El filo que el lock-on tiene marcado. Se sostiene mientras el barrido nuevo caiga cerca de el
## (ver _nearest_ledge): asi el marcador no tiembla con los rayos.
var _held_ledge: LedgeProbe
## Ultima vez que el barrido encontro un filo. De aca corre la gracia de `_held_ledge`.
var _held_ledge_seen_at := -999.0
## El interactuable que el lock-on tiene marcado, para poder apagarlo cuando deje de estarlo.
var _marked_interactable: ArmInteractable
## Caja de debug del lock-on. Se redibuja entera cada frame en vez de cachearse: asi refleja el
## tuning en vivo sin tener que invalidar nada cuando movés una medida en el inspector.
var _lock_box: MeshInstance3D
## Semiesfera de debug del lock-on de PARED, en azul. Es el volumen que manda mientras deslizas, con
## su alcance y su apertura propios (ver ArmTuning "Ledges: lock-on en pared").
var _wall_dome: MeshInstance3D
## El material del domo, para poder recolorearlo por frame sin rearmarlo.
var _wall_dome_material: StandardMaterial3D
## Caja de debug del tap de empujon, en naranja, con una cruz en el punto al que iria el tap ahora.
var _tap_push_box: MeshInstance3D
## Los rayos de debug de los tres volumenes (ver ArmTuning.debug_scan_rays).
var _scan_rays: MeshInstance3D

## Azul del volumen de pared, y el VERDE con el que se pinta cuando el muro esta rindiendo de mas
## (ver PlayerWallSlide.is_boosted): asi se ve de un vistazo cuando el bono esta entrando y cuanto
## crecio el alcance. Viven aca y no en World porque son exclusivos de esta ayuda de tuning: no los
## usa ninguna pieza del juego, a diferencia del fucsia del Brazo.
const DOME_COLOR := Color(0.2, 0.55, 1.0)
const DOME_EMISSION := Color(0.1, 0.35, 0.85)
const DOME_BOOST_COLOR := Color(0.25, 1.0, 0.4)
const DOME_BOOST_EMISSION := Color(0.1, 0.7, 0.25)
const TAP_PUSH_COLOR := Color(1.0, 0.5, 0.1)
const TAP_PUSH_EMISSION := Color(0.9, 0.35, 0.05)
## Medio largo de los brazos de la cruz que marca el punto del tap, en metros.
const TAP_PUSH_CROSS_SIZE := 0.35
## Cuanto se apaga un rayo que no golpeo nada respecto de su color pleno (ver _draw_scan_rays).
const RAY_MISS_DIM := 0.25

## El paso que ya se pago y espera a que la cuerda llegue al enemigo (ver _tap_enemy y
## connect_enemy). Se elige al lanzar: el golpe ya salio, aunque todavia vuele.
var _queued_step: AttackStep

## Anti-spam del hold: golpes de Brazo seguidos que ya sostuvieron a cada enemigo (instance_id -> n).
## Lo resetea cualquier otro golpe del jugador sobre ese enemigo (ver _on_watched_hurtbox_hit).
var _arm_float_streak := {}
## Golpes de Brazo seguidos que ya te sostuvieron en el aire: cada uno sube la gravedad del floater
## del jugador (`air_hit_player_float_gravity_growth`). Lo resetea aterrizar o cualquier golpe de arma
## que conecte (ComboTracker.hit_registered: el Brazo no registra ahi, las armas si).
var _player_float_streak := 0
## El hurtbox que el Brazo esta golpeando AHORA (entre about_to_hit y landed): ese `hit` es nuestro.
var _arm_hitting: Hurtbox
## Recorrido de Brazo-link cuyo cierre debe colgar a AMBOS cuerpos, no solo al que viaja.
var _brazo_link_mover: Mover
## Brazo-link con el puño todavia volando al enemigo: el tiron arranca en `_brazo_link_pull_at`
## (reloj del Player). Sin enemigo pendiente no hay vuelo.
var _brazo_link_pending: EnemyBase
var _brazo_link_pending_mover: MoverSettings
var _brazo_link_pending_stop := 0.0
var _brazo_link_pull_at := INF
var _brazo_link_target: EnemyBase
var _brazo_link_float_duration := 0.0
var _brazo_link_float_fall_scale := 0.0
## Un mismo press puede llegar por evento y por el tick de fisica; solo activa un enlace.
var _brazo_link_press_consumed := false
## Hold al enemigo (ver _tick_enemy_hold): el enemigo sobre el que se apreto L1 y si el hold ya quedo
## listo (estrella + float). Mientras `_hold_target` exista el press todavia no decidio tap o hold.
var _hold_target: EnemyBase
var _hold_ready := false
## La estrella que late en el brazo mientras el hold esta listo, y cuando sale la proxima.
var _hold_star: Node
var _hold_star_next_at := INF

## Hombro del maniqui: de ahi cuelga el aura permanente y de ahi sale el estallido de "interactuable
## listo" (ver _setup_aura y _set_ready_motes).
var _shoulder: BoneAttachment3D
## Objeto que ya se anuncio, por instance_id (0 = ninguno). El estallido es one-shot y sale al
## ENTRAR: sin esto, _process lo repetiria cada frame mientras estes parado dentro del area.
var _ready_vfx_for := 0
## Instante desde el que se puede volver a anunciar OTRO objeto (`tuning.ready_vfx_cooldown`).
var _ready_vfx_ready_at := -999.0

func _ready() -> void:
	if tuning == null:
		tuning = ArmTuning.new()
		_marker.visible = false

## Punto morado sobre quien recibiria el golpe/teletransporte AHORA (lock-on pasivo del Brazo):
## no depende de armas afuera ni de estar atacando, a diferencia del reticle de combate (ver
## LockOn._process). Prioriza enemigo, interactuable y finalmente cornisa.
func _process(_delta: float) -> void:
	if _player == null:
		return
	# Soltar L1 cancela la cuerda en vuelo y libera la trepada o el giro.
	if not Input.is_action_pressed("arm_attack"):
		_player.wall_slide.release_ledge_swing()
		_player.arm_grab.cancel_ledge_reach()  # la cuerda en vuelo tampoco sobrevive a soltar L1
		# Y el GIRO tampoco: el prisma y el tubo se sostienen con el boton, y soltarlo te larga con la
		# salida que declare la pieza. El filo conserva su velocidad al soltar.
		_player.arm_grab.release_on_input_release()
	_update_lock_debug()
	_tick_brazo_link_reach()
	_tick_enemy_hold()
	_player.arm_grab.sync_tether()  # el columpio cuelga de la cuerda sin ser un agarre: hay que dibujarla igual
	_flush_tap_buffer()
	_marker.visible = false
	_ledge_marker.visible = false
	if not enabled:
		_pending_tap = false
		_set_ready_motes(null)
		return
	# El circulo vuelve a su tamaño de filo cada frame; la rama del interactuable es la unica que lo
	# agranda, asi que no hace falta devolverlo en todas las demas salidas.
	_ledge_marker.scale = Vector3.ONE
	_set_ledge_marker_dim(1.0)  # idem con el atenuado: solo lo baja la rama del interactuable
	if _player.arm_grab.is_grabbing():
		_set_ready_motes(null)
		return
	var target := _resolve_target()
	if target != null:
		_marker.visible = true
		_marker.global_position = _player.lock_on.head_position(target)
		_set_ready_motes(null)
		return
	# Con la cuerda en vuelo el marcador se queda en el objeto al que va, igual que con el filo: si
	# se re-escanea, salta a otro candidato mientras la punta viaja hacia el primero.
	var interactable := _player.arm_grab.interactable_reach_target()
	if interactable == null:
		interactable = _nearest_interactable()
	if interactable != null:
		# El CIRCULO, no el punto morado: el circulo significa "el brazo llega hasta aca y te podes
		# enganchar", y desde que el alcance del objeto es el mismo lock-on del filo, un interactuable
		# es exactamente eso. El punto morado queda para el enemigo y el bloque verde, que son otra
		# cosa. Agrandado para que un objeto no se lea como un filo.
		_ledge_marker.visible = true
		# Despegado hacia el jugador: el punto cae SOBRE la superficie del cuerpo, y ahi el quad
		# pelearia el z-buffer con la cara que lo sostiene. Es el mismo knob con el que el filo se
		# separa de su pared.
		var marker_at := interactable.marker_position(_tether_origin())
		var away := _tether_origin() - marker_at
		if away.length_squared() > 0.0001:
			marker_at += away.normalized() * tuning.ledge_marker_outward_offset
		_ledge_marker.global_position = marker_at
		_ledge_marker.scale = Vector3.ONE * tuning.ledge_marker_interactable_scale \
				* interactable.marker_scale
		# Con el antebrazo volviendo el brazo no sale (ver el gate en `_input`): el circulo
		# se queda donde va pero apagado, y recupera el brillo cuando el brazo encaja en el hombro.
		if _player.arm_grab.is_arm_returning():
			_set_ledge_marker_dim(tuning.ledge_marker_returning_dim)
		_set_ready_motes(interactable)
		return
	_set_ready_motes(null)
	# Colgado de la cuerda el marcador NO se reescanea: se queda en el filo que agarraste hasta que
	# lo sueltes. Si no, mientras el arco te pasea por medio nivel el candidato salta de cornisa en
	# cornisa y el marcador señala una que no es la tuya.
	var ledge := _player.wall_slide.ledge_swing_target
	if ledge == null:
		ledge = _player.arm_grab.ledge_reach_target()
	if ledge == null:
		ledge = _player.arm_grab.leash_ledge()
	if ledge == null:
		ledge = _nearest_ledge()
	if ledge != null:
		_ledge_marker.visible = true
		_ledge_marker.global_position = ledge.marker_position(tuning)

## Ejecuta el unico segundo tap bufferizado cuando toca la cadencia. Si no alcanza a salir dentro
## de `tap_buffer_duration`, se descarta; el stun tambien lo descarta.
func _flush_tap_buffer() -> void:
	if _player.is_stunned():
		_pending_tap = false
		return
	if not _pending_tap:
		return
	# Con la cuerda volando al enemigo el tap en cola espera a que conecte, y su vencimiento no corre:
	# un enemigo lejano tarda mas en alcanzarse que el buffer, y el segundo golpe no tiene por que
	# perderse por eso.
	if _player.arm_grab.is_reaching_enemy():
		_pending_tap_expires_at = maxf(_pending_tap_expires_at,
				World.real_now() + tuning.tap_buffer_duration)
		return
	if World.real_now() > _pending_tap_expires_at:
		_pending_tap = false
		return
	if World.real_now() < _next_tap_ready_at:
		return
	_pending_tap = false
	var target := _resolve_target()
	if target != null:
		_fire_tap(target)  # si el target ya no existe, el tap en cola se pierde (no hay a quien pegarle)

## Segunda lectura del flanco: cubre el press recibido justo antes de abrir la estrella en fisica.
func _physics_process(_delta: float) -> void:
	# Aterrizar devuelve la gravedad del floater del jugador a la base (ver _apply_hit_float).
	if _player_float_streak > 0 and _player != null and _player.is_on_floor():
		_player_float_streak = 0
	if not Input.is_action_pressed("arm_attack"):
		_brazo_link_press_consumed = false
	elif enabled and _player != null and not _brazo_link_press_consumed \
			and Input.is_action_just_pressed("arm_attack"):
		_brazo_link_press_consumed = _try_brazo_link()

func _input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventKey and (event as InputEventKey).is_echo():
		return  # mantener la tecla no genera taps adicionales
	if event.is_action_released("arm_attack"):
		_brazo_link_press_consumed = false
	if event.is_action_pressed("arm_attack") and _player != null \
			and not _brazo_link_press_consumed and _try_brazo_link():
		_brazo_link_press_consumed = true
		get_viewport().set_input_as_handled()
		return
	if _player != null and _player.is_stunned():
		return
	if event.is_action_pressed("arm_attack"):
		if _player != null and _player.arm_grab.is_arm_returning():
			# El antebrazo todavia vuelve: el tap no sale (sin buffer), pero el hold al enemigo si
			# arranca; si se suelta rapido y sigue volviendo, ese tap se pierde (ver _tick_enemy_hold).
			var returning_target := _resolve_target()
			if returning_target != null:
				_press_at = World.real_now()
				_hold_target = returning_target
				_hold_ready = false
			return
		_press_at = World.real_now()
		_tap_push_eligible = false
		_try_tap()
	elif event.is_action_released("arm_attack") and _tap_push_eligible:
		_tap_push_eligible = false
		if World.real_now() - _press_at <= tuning.tap_push_max_press:
			_tap_push()

func setup(player: Player) -> void:
	_player = player
	_hitbox.source = player
	_hitbox.damage = tuning.damage
	_hitbox.stun = tuning.stun
	_hitbox.about_to_hit.connect(func(hurtbox: Hurtbox) -> void: _arm_hitting = hurtbox)
	_hitbox.landed.connect(_on_hit)
	ComboTracker.hit_registered.connect(_on_weapon_hit_registered)
	_setup_ledge_marker()
	_setup_lock_box()
	_setup_aura()

## Las aristas de la caja del lock-on. `ImmediateMesh` porque son doce lineas por frame y no vale la
## pena una malla cacheada que despues haya que rehacer cada vez que se toca un knob.
func _setup_lock_box() -> void:
	_lock_box = MeshInstance3D.new()
	_lock_box.name = "LockBox"
	_lock_box.top_level = true  # los vertices se escriben ya en coordenadas de mundo
	_lock_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lock_box.mesh = ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = World.COLOR_ARM_INTERACT
	material.emission_enabled = true
	material.emission = World.COLOR_ARM_INTERACT_EMISSION
	# Se ve a traves del mundo a proposito: es una ayuda para tunear, y una caja que se esconde detras
	# de la pared que estas midiendo no sirve para lo unico que se dibuja.
	material.no_depth_test = true
	_lock_box.material_override = material
	_lock_box.visible = false
	add_child(_lock_box)

	# La semiesfera de pared va en su propia malla y su propio color: son dos volumenes distintos, con
	# knobs distintos, y se prenden por separado. Compartir la malla obligaria a redibujar los dos
	# juntos y no se podria mirar uno solo.
	_wall_dome = MeshInstance3D.new()
	_wall_dome.name = "WallLockDome"
	_wall_dome.top_level = true
	_wall_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wall_dome.mesh = ImmediateMesh.new()
	_wall_dome_material = StandardMaterial3D.new()
	_wall_dome_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wall_dome_material.albedo_color = DOME_COLOR
	_wall_dome_material.emission_enabled = true
	_wall_dome_material.emission = DOME_EMISSION
	_wall_dome_material.no_depth_test = true
	_wall_dome.material_override = _wall_dome_material
	_wall_dome.visible = false
	add_child(_wall_dome)

	# La caja naranja del tap de empujon: otro volumen con sus propios knobs, y su propio interruptor.
	_tap_push_box = MeshInstance3D.new()
	_tap_push_box.name = "TapPushBox"
	_tap_push_box.top_level = true
	_tap_push_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tap_push_box.mesh = ImmediateMesh.new()
	var push_material := StandardMaterial3D.new()
	push_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	push_material.albedo_color = TAP_PUSH_COLOR
	push_material.emission_enabled = true
	push_material.emission = TAP_PUSH_EMISSION
	push_material.no_depth_test = true
	_tap_push_box.material_override = push_material
	_tap_push_box.visible = false
	add_child(_tap_push_box)

	# Los rayos de los tres volumenes en una sola malla: el color va por vertice, asi que cada volumen
	# se distingue sin necesitar un material propio.
	_scan_rays = MeshInstance3D.new()
	_scan_rays.name = "ScanRays"
	_scan_rays.top_level = true
	_scan_rays.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scan_rays.mesh = ImmediateMesh.new()
	var rays_material := StandardMaterial3D.new()
	rays_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rays_material.vertex_color_use_as_albedo = true
	rays_material.no_depth_test = true
	_scan_rays.material_override = rays_material
	_scan_rays.visible = false
	add_child(_scan_rays)

## Redibuja los dos volumenes del lock-on. Cada uno sale de los MISMOS knobs que usa la seleccion,
## asi que lo dibujado es literalmente lo que se mide — si un volumen miente, es un bug del dibujo.
func _update_lock_debug() -> void:
	_draw_lock_box()
	_draw_wall_dome()
	_draw_tap_push_box()
	_draw_scan_rays()

## Los rayos de los tres volumenes, grabados mientras se tiran (ver LedgeProbe.cast). Los tres se
## barren aca a proposito, mande el que mande: un barrido de mas que solo existe con el debug prendido.
func _draw_scan_rays() -> void:
	if _scan_rays == null:
		return
	_scan_rays.visible = tuning.debug_scan_rays
	if not _scan_rays.visible:
		return
	_scan_rays.global_position = Vector3.ZERO
	var mesh := _scan_rays.mesh as ImmediateMesh
	mesh.clear_surfaces()
	var volumes: Array[Color] = [World.COLOR_ARM_INTERACT, DOME_COLOR, TAP_PUSH_COLOR]
	var started := false
	for index in range(volumes.size()):
		LedgeProbe.begin_ray_record()
		match index:
			0: LedgeProbe.scan_volume(_player, tuning, false)
			1: LedgeProbe.scan_volume(_player, tuning, true)
			2: _tap_push_target()
		LedgeProbe.end_ray_record()
		var segments := LedgeProbe.recorded_segments
		if segments.is_empty():
			continue
		if not started:
			mesh.surface_begin(Mesh.PRIMITIVE_LINES)
			started = true
		var hit_color := volumes[index]
		var miss_color := hit_color.darkened(1.0 - RAY_MISS_DIM)
		for pair in range(LedgeProbe.recorded_hits.size()):
			mesh.surface_set_color(hit_color if LedgeProbe.recorded_hits[pair] == 1 else miss_color)
			_add_segment(mesh, segments[pair * 2], segments[pair * 2 + 1])
	if started:
		mesh.surface_end()

## La caja del lock-on: sus doce aristas, plantadas en los pies y giradas con el frente del cuerpo.
## Se dibuja tambien deslizando (con su interruptor prendido) para poder tunearla en cualquier lado,
## pero ahi no mide nada: en la pared filos e interactuables pasan a la semiesfera.
func _draw_lock_box() -> void:
	if _lock_box == null:
		return
	_lock_box.visible = tuning.debug_lock_box
	if not tuning.debug_lock_box:
		return
	# El MISMO frente y el MISMO marco que usa la seleccion (ver LedgeProbe.lock_box_forward).
	var forward := LedgeProbe.lock_box_forward(_player)
	if forward == Vector3.ZERO:
		return
	# Los vertices se escriben en coordenadas de MUNDO, asi que el nodo tiene que estar clavado en el
	# origen. Se reafirma cada frame y no una vez al crearlo: PlayerArm es un Node pelado y el
	# transform de un hijo Node3D suyo no siempre esta resuelto todavia cuando corre `_ready`.
	_lock_box.global_position = Vector3.ZERO
	var mesh := _lock_box.mesh as ImmediateMesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	_add_box(mesh, forward, tuning.ledge_lock_box_width, tuning.ledge_lock_box_length,
			tuning.ledge_lock_box_height, tuning.ledge_lock_box_bottom)
	mesh.surface_end()

## La caja naranja del tap de empujon, con una cruz en el punto al que iria el tap si soltaras ahora.
## El punto sale de la MISMA eleccion que usa el tap (ver _tap_push_destination).
func _draw_tap_push_box() -> void:
	if _tap_push_box == null:
		return
	_tap_push_box.visible = tuning.debug_tap_push_box and tuning.tap_push_enabled
	if not _tap_push_box.visible:
		return
	var forward := LedgeProbe.lock_box_forward(_player)
	if forward == Vector3.ZERO:
		return
	_tap_push_box.global_position = Vector3.ZERO
	var mesh := _tap_push_box.mesh as ImmediateMesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	_add_tap_push_frustum(mesh, forward)
	var target := _tap_push_destination()
	if target.is_finite():
		for axis: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
			_add_segment(mesh, target - axis * TAP_PUSH_CROSS_SIZE, target + axis * TAP_PUSH_CROSS_SIZE)
	mesh.surface_end()

## Las doce aristas de la piramide truncada del tap: la cara cercana en los pies, la lejana a
## `tap_push_box_length`, y las cuatro aristas que las unen.
func _add_tap_push_frustum(mesh: ImmediateMesh, forward: Vector3) -> void:
	var right := forward.cross(Vector3.UP)
	var feet := _player.global_position
	var faces: Array = []
	for ahead: float in [0.0, tuning.tap_push_box_length]:
		var section := _tap_push_section(ahead)
		var side := right * (section.x * 0.5)
		var base := feet + forward * ahead + Vector3.UP * section.y
		var up := Vector3.UP * section.z
		faces.append([base - side, base + side, base + side + up, base - side + up])
	for index in range(4):
		var next := (index + 1) % 4
		_add_segment(mesh, faces[0][index], faces[0][next])  # cara cercana
		_add_segment(mesh, faces[1][index], faces[1][next])  # cara lejana
		_add_segment(mesh, faces[0][index], faces[1][index])  # arista que las une

## Las doce aristas de una caja plantada en los pies y girada con `forward`.
func _add_box(mesh: ImmediateMesh, forward: Vector3, width: float, length: float, height: float,
		bottom: float) -> void:
	var right := forward.cross(Vector3.UP) * (width * 0.5)
	var ahead := forward * length
	var base := _player.global_position + Vector3.UP * bottom
	var up := Vector3.UP * height
	# Las cuatro esquinas de la base, en orden alrededor del rectangulo.
	var corners: Array[Vector3] = [base - right, base + right, base + right + ahead, base - right + ahead]
	for index in range(4):
		var corner := corners[index]
		var next := corners[(index + 1) % 4]
		_add_segment(mesh, corner, next)  # base
		_add_segment(mesh, corner + up, next + up)  # techo
		_add_segment(mesh, corner, corner + up)  # arista vertical

## La semiesfera del lock-on de pared. Se dibuja SIEMPRE que el interruptor este prendido, tambien
## fuera del slide: es el unico modo de tunear su alcance y sus aperturas sin tener que estar pegado
## a un muro. Ojo entonces con lo que muestra — el volumen solo MIDE deslizando; en el piso o en el
## aire los filos siguen saliendo de la caja.
##
## Se dibuja simple: las DOS aperturas que se miden y nada mas. La de a lo
## ancho como un abanico alrededor de la vertical de la mira, la de a lo alto como otro abanico de
## costado. Con las dos en 90 los dos abanicos son medios circulos y entre ellos queda la semiesfera.
func _draw_wall_dome() -> void:
	if _wall_dome == null:
		return
	_wall_dome.visible = tuning.debug_wall_lock_dome
	if not _wall_dome.visible:
		return
	var aim := _player.aim_forward()
	if aim.length_squared() < 0.0001:
		return
	aim = aim.normalized()
	var side := aim.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		return
	side = side.normalized()
	var up_axis := side.cross(aim).normalized()
	_wall_dome.global_position = Vector3.ZERO
	var mesh := _wall_dome.mesh as ImmediateMesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	var origin := _tether_origin()
	# Verde y mas grande mientras el muro rinde de mas, con el MISMO factor que usa la seleccion: lo
	# que se ve es el volumen que de verdad esta midiendo.
	var boosted := _player.wall_slide.is_boosted
	_wall_dome_material.albedo_color = DOME_BOOST_COLOR if boosted else DOME_COLOR
	_wall_dome_material.emission = DOME_BOOST_EMISSION if boosted else DOME_EMISSION
	var reach := tuning.wall_ledge_lock_max_range * tuning.wall_boost_scale(boosted)
	var half := tuning.wall_ledge_lock_half_angle
	var vertical := tuning.wall_ledge_lock_vertical_half_angle

	# A LO ANCHO: los dos bordes y el arco que los cierra, girando sobre la vertical de la mira.
	var left := aim.rotated(up_axis, deg_to_rad(half))
	var right := aim.rotated(up_axis, deg_to_rad(-half))
	_add_segment(mesh, origin, origin + left * reach)
	_add_segment(mesh, origin, origin + right * reach)
	_add_arc(mesh, origin, right, up_axis, half * 2.0, reach)

	# A LO ALTO: lo mismo de costado, girando sobre el lateral. Es el limite que antes no existia.
	var up := aim.rotated(side, deg_to_rad(vertical))
	var down := aim.rotated(side, deg_to_rad(-vertical))
	_add_segment(mesh, origin, origin + up * reach)
	_add_segment(mesh, origin, origin + down * reach)
	_add_arc(mesh, origin, down, side, vertical * 2.0, reach)
	mesh.surface_end()

func _add_segment(mesh: ImmediateMesh, from: Vector3, to: Vector3) -> void:
	mesh.surface_add_vertex(from)
	mesh.surface_add_vertex(to)

## Arco de `degrees` grados girando `start` alrededor de `axis`, a `radius` del origen.
func _add_arc(mesh: ImmediateMesh, origin: Vector3, start: Vector3, axis: Vector3, degrees: float,
		radius: float) -> void:
	const STEPS := 16
	var previous := origin + start * radius
	for index in range(1, STEPS + 1):
		var angle: float = deg_to_rad(degrees) * (float(index) / float(STEPS))
		var point := origin + start.rotated(axis, angle) * radius
		_add_segment(mesh, previous, point)
		previous = point

## Circulo procedural exclusivo del ledge. Base y highlight viven en un solo quad billboard para
## que siga legible desde la camara isometrica sin sumar texturas, luces ni varias transparencias.
func _setup_ledge_marker() -> void:
	_ledge_marker = MeshInstance3D.new()
	_ledge_marker.name = "LedgeMarker"
	_ledge_marker.top_level = true
	_ledge_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * tuning.ledge_marker_size
	var material := ShaderMaterial.new()
	material.shader = LEDGE_MARKER_SHADER
	material.set_shader_parameter(&"color", World.COLOR_ARM_INTERACT)
	material.set_shader_parameter(&"brightness", tuning.ledge_marker_brightness)
	quad.material = material
	_ledge_marker_material = material
	_ledge_marker.mesh = quad
	_ledge_marker.visible = false
	add_child(_ledge_marker)

## Apaga el circulo a una fraccion de su brillo: baja el brillo del aro y la opacidad juntos, porque
## solo con el brillo el aro sigue leyendose entero (el halo y el piso de 0.8 del shader no dependen
## de el).
func _set_ledge_marker_dim(dim: float) -> void:
	if is_equal_approx(dim, _ledge_marker_dim):
		return
	_ledge_marker_dim = dim
	var color := World.COLOR_ARM_INTERACT
	color.a *= dim
	_ledge_marker_material.set_shader_parameter(&"color", color)
	_ledge_marker_material.set_shader_parameter(&"brightness", tuning.ledge_marker_brightness * dim)

## Aura permanente del brazo: instancia `vfx_scene` colgada de un BoneAttachment3D sobre el
## hombro izquierdo del maniqui (mismo patron que la copia de arma en mano del
## PlayerAnimationController) y la deja en loop. Solo visual.
func _setup_aura() -> void:
	var skeleton := _find_skeleton(_player)
	if skeleton == null:
		push_warning("PlayerArm: sin Skeleton3D bajo el player; el aura del brazo no se adjunta.")
		return
	var attach := BoneAttachment3D.new()
	attach.name = "ArmVfxAttachment"
	skeleton.add_child(attach)
	attach.bone_name = tuning.vfx_aura_bone
	_shoulder = attach
	if tuning.vfx_scene == null:
		return  # sin aura, pero el hombro queda ubicado para las motas de interactuable listo
	var aura := tuning.vfx_scene.instantiate()
	attach.add_child(aura)
	if aura is Node3D:
		var n := aura as Node3D
		n.position = tuning.vfx_aura_offset
		n.scale = Vector3.ONE * tuning.vfx_aura_scale
	VfxInjector.apply_look(aura, tuning.vfx_tint, tuning.vfx_primary_color,
			tuning.vfx_secondary_color, tuning.vfx_emission)
	VfxInjector.play(aura, true)

## Aviso de "este objeto se puede usar AHORA": el estallido de aros del sweet spot
## (`VfxSweetSpotActivate`) sale UNA VEZ en las dos puntas del gesto — fucsia sobre el objeto y
## morado en el hombro del jugador. `marked` es el interactuable marcado, o null si no hay ninguno.
##
## Sale al ENTRAR, no todo el tiempo: es un escalon ("desde ahora podes"), y el efecto es one-shot.
## El aviso permanente ya lo llevan el glow del objeto y el punto morado del marcador; repetir el
## estallido cada X segundos lo convertiria en ruido de fondo justo cuando el jugador esta decidiendo.
##
## Sale de ACA y no del propio ArmInteractable a proposito: el aviso es del BRAZO —dice "voy a ir
## ahi si apretas"—, asi que sigue la misma prioridad que el marcador morado. Con un enemigo en el
## cono el tap no va al objeto, y un objeto anunciandose solo mentiria. De paso, el interactuable no
## aprende nada: la escena se declara una sola vez, en el ArmTuning.
func _set_ready_motes(marked: ArmInteractable) -> void:
	var id := marked.get_instance_id() if marked != null else 0
	if id == _ready_vfx_for:
		return  # mismo objeto que el frame pasado (o ninguno): el estallido ya salio
	# El objeto se enciende por estar MARCADO y no por tenerte cerca (ver ArmInteractable), asi que
	# el encendido y el apagado viajan por el mismo cambio que el estallido.
	if is_instance_valid(_marked_interactable):
		_marked_interactable.set_marked(false)
	_marked_interactable = marked
	if marked != null:
		marked.set_marked(true)
	_ready_vfx_for = id
	if marked == null or not tuning.ready_vfx_enabled or tuning.ready_vfx_scene == null:
		return
	if World.real_now() < _ready_vfx_ready_at:
		return  # otro objeto se anuncio recien; este se pierde el suyo (no se encola)
	_ready_vfx_ready_at = World.real_now() + tuning.ready_vfx_cooldown
	# Cuelga del OBJETO para que un interruptor montado sobre una plataforma movil se lo lleve.
	VfxInjector.spawn_impact_recolored(tuning.ready_vfx_scene, marked, marked.activation_point(),
			tuning.ready_vfx_scale, World.COLOR_ARM_INTERACT, World.COLOR_ARM_INTERACT_EMISSION,
			tuning.ready_vfx_brightness)
	if tuning.ready_vfx_arm_scale <= 0.0:
		return  # 0 = solo el objeto se anuncia
	# Sin esqueleto no hay hombro (ver _setup_aura): el cuerpo del jugador es el fallback.
	var arm: Node3D = _player
	if _shoulder != null:
		arm = _shoulder
	VfxInjector.spawn_impact_recolored(tuning.ready_vfx_scene, arm, arm.global_position,
			tuning.ready_vfx_arm_scale, tuning.ready_vfx_arm_color, tuning.ready_vfx_arm_color,
			tuning.ready_vfx_brightness)

func _find_skeleton(root: Node) -> Skeleton3D:
	if root == null:
		return null
	if root is Skeleton3D:
		return root as Skeleton3D
	for child in root.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

## Un tap de combate no pega mas rapido que `tuning.tap_cadence`: solo un segundo press puede
## quedar bufferizado y vence en `tap_buffer_duration`. El traversal no se bufferiza.
func _try_tap() -> void:
	if _player.arm_grab.cancel_ledge_reach():
		return  # el mismo L1 con la cuerda en vuelo la corta: nunca llego a agarrar nada
	if _player.arm_grab.is_on_ledge():
		return  # el mismo L1 no vuelve a enganchar el tramo mientras ya lo estas recorriendo
	var target := _resolve_target()
	if target != null:
		# Sobre un enemigo el press todavia no decide: soltar rapido es el tap (el golpe sale al
		# soltar), mantener `hold_ready_time` es el hold (ver _tick_enemy_hold).
		_hold_target = target
		_hold_ready = false
		return
	var interactable := _nearest_interactable()
	if interactable != null:
		# El apreton solo LANZA la cuerda; el objeto se activa cuando la punta llega, igual que el
		# filo (ver connect_interactable).
		_player.arm_grab.start_interactable_reach(interactable)
		return
	# Colgado de la cuerda el marcador NO se reescanea: se queda en el filo que agarraste hasta que
	# lo sueltes. Si no, mientras el arco te pasea por medio nivel el candidato salta de cornisa en
	# cornisa y el marcador señala una que no es la tuya.
	var ledge := _player.wall_slide.ledge_swing_target
	if ledge == null:
		ledge = _nearest_ledge()
	if ledge != null:
		_grab_ledge(ledge)
	# sin enemigo, objeto ni cornisa marcados
	# Al filo o a nada: si se suelta rapido es el tap de empujon (ver _tap_push).
	_tap_push_eligible = tuning.tap_push_enabled

## El tap al enemigo: sale ya si toca la cadencia y no hay otra cuerda volando; si no, queda UN tap
## en cola (ver _flush_tap_buffer).
func _tap_or_buffer(target: EnemyBase) -> void:
	if not _pending_tap and World.real_now() >= _next_tap_ready_at \
			and not _player.arm_grab.is_reaching_enemy():
		_fire_tap(target)
	elif not _pending_tap:
		_pending_tap = true
		_pending_tap_expires_at = World.real_now() + tuning.tap_buffer_duration

## Hold al enemigo. Con L1 apretado sobre un enemigo, a los `hold_ready_time` el hold queda LISTO:
## sale la estrella del agarre sobre el y el jugador flota `hold_ready_float_*` (solo en el aire). Al
## soltar: listo = el puño vuela y tira (quien viaja lo decide el enemigo, ver _apply_arm_pull); no
## listo = es un tap y sale el golpe normal. Un stun corta el press sin golpe ni tiron.
func _tick_enemy_hold() -> void:
	if _hold_target == null:
		return
	if not enabled or _player.is_stunned():
		_clear_enemy_hold()
		return
	if not Input.is_action_pressed("arm_attack"):
		var target := _hold_target
		var was_ready := _hold_ready
		_clear_enemy_hold()
		if was_ready:
			if is_instance_valid(target) and target.can_receive_hit():
				_start_hold_pull(target)
			return
		if _player.arm_grab.is_arm_returning():
			return  # el antebrazo no encajo todavia: el tap no sale (sin buffer)
		if not is_instance_valid(target):
			target = _resolve_target()
		if target != null:
			_tap_or_buffer(target)
		return
	if _hold_ready:
		_pulse_hold_star()
		return
	if World.real_now() - _press_at < tuning.hold_ready_time:
		return
	if not _can_hold(_hold_target):
		return  # este enemigo no responde al tiron: soltar sigue siendo un tap
	_hold_ready = true
	_hold_star_next_at = World.real_now()
	_pulse_hold_star()
	if tuning.hold_ready_float_duration > 0.0:
		_player.request_float(tuning.hold_ready_float_duration, tuning.hold_ready_float_fall_scale)

## La estrella del hold late en el brazo: una nueva cada `hold_star_pulse_interval`, sobre el puño.
func _pulse_hold_star() -> void:
	if World.real_now() < _hold_star_next_at:
		return
	_hold_star_next_at = World.real_now() + tuning.hold_star_pulse_interval
	if is_instance_valid(_hold_star):
		_hold_star.queue_free()
	_hold_star = _player.arm_grab.spawn_arm_star()

## Engancha si el enemigo sabe responder al tiron. Sin limite de distancia, como el Brazo-link: el
## puño vuela hasta donde este, aunque sueltes mucho despues y se haya alejado.
func _can_hold(target: EnemyBase) -> bool:
	return is_instance_valid(target) and target.can_receive_hit() \
			and target.apex_arm_response != EnemyBase.ApexArmResponse.NONE \
			and tuning.hold_pull_mover != null

func _clear_enemy_hold() -> void:
	_hold_target = null
	_hold_ready = false
	_hold_star_next_at = INF
	if is_instance_valid(_hold_star):
		_hold_star.queue_free()
	_hold_star = null

## Soltar con el hold listo: el mismo vuelo + tiron del Brazo-link, con los knobs del hold.
func _start_hold_pull(target: EnemyBase) -> void:
	_take_arm_for_pull()
	_start_arm_pull(target, tuning.hold_reach_speed, tuning.hold_pull_mover,
			tuning.hold_pull_stop_distance)

## El tiron toma el control tambien si el brazo estaba volando, colgado o volviendo.
func _take_arm_for_pull() -> void:
	_pending_tap = false
	_tap_push_eligible = false
	_queued_step = null
	_swing_id += 1
	_hitbox.end_swing()
	_player.arm_grab.release()
	_player.pusher.cancel()

func _fire_tap(target: EnemyBase) -> void:
	_next_tap_ready_at = World.real_now() + tuning.tap_cadence
	_tap_enemy(target)

func _tap_enemy(target: EnemyBase) -> void:
	var sequence := tuning.tap_sequence
	if sequence == null or sequence.steps.is_empty():
		return  # sin secuencia no hay golpe
	var step: AttackStep = sequence.steps[_taps_fired % sequence.steps.size()]
	_taps_fired += 1

	# El golpe no aparece encima del enemigo: sale la cuerda y el paso corre cuando el puño llega.
	_queued_step = step
	_player.arm_grab.start_enemy_reach(target)

## El puño llego al enemigo (lo llama PlayerArmGrab.tick_reach): recien ahora corre el paso que se
## pago al lanzar.
func connect_enemy(target: EnemyBase) -> void:
	var step := _queued_step
	_queued_step = null
	if step == null or tuning.tap_sequence == null:
		return
	_swing_id += 1
	_run_tap_step(target, step, _swing_id)

## Cuanto queda abierto el hitbox de un golpe (`AttackSequence.step_time`).
func hit_window() -> float:
	var sequence := tuning.tap_sequence
	return sequence.step_time if sequence != null and sequence.step_time > 0.0 else 0.1

## Un golpe = un paso de `tap_sequence`, sin repeat: cada press dispara UN paso (elegido por
## posicion en la reserva, ver _tap_enemy), no una vuelta completa como antes. Abre el hitbox
## sobre el target, espera su ventana y lo cierra solo si no empezo un tap nuevo mientras tanto.
func _run_tap_step(target: EnemyBase, step: AttackStep, id: int) -> void:
	if not is_instance_valid(target):
		return
	var profile: StunSettings = step.stun if step.stun != null else tuning.stun
	var base_damage := tuning.damage if profile == null or profile.damage < 0.0 else profile.damage
	_hitbox.damage = base_damage * step.damage_scale
	_hitbox.stun = profile
	_hitbox.global_position = target.global_position
	_hitbox.begin_swing()
	var duration := hit_window()
	await World.wait_player_seconds(get_tree(), maxf(0.01, duration))
	if id != _swing_id:
		return
	_hitbox.end_swing()

## Interactuable marcado por el LOCK-ON del brazo: el mismo volumen que los filos (la caja
## `ledge_lock_box_*`, o la semiesfera deslizando), y gana el mas centrado. Antes cada objeto traia
## su propia esfera y se usaba mires donde mires; ahora hay que apuntarle, y por eso un objeto puede
## quedar detras tuyo sin responder aunque lo tengas al lado.
##
## No hay excepciones: la esquina tambien pasa por aca. Sus cajas de entrada siguen existiendo, pero
## deciden por que LADO la recorres (ver ArmCurvePrism._entry_side), no si la alcanzas.
func _nearest_interactable() -> ArmInteractable:
	var from := _tether_origin()
	var forward := LedgeProbe.lock_box_forward(_player)
	if forward == Vector3.ZERO:
		return null
	# Deslizando manda el volumen de PARED, igual que con los filos: su alcance y su apertura. Pegado
	# al muro el brazo llega distinto, y dejar los objetos con la caja de a pie hacia que un agarre
	# que la camara ya te esta mostrando no respondiera hasta tenerlo a tres metros.
	#
	# La apertura VERTICAL no entra: en la pared los objetos no tienen cono vertical (ver abajo). Y el
	# angulo se mide en planta, asi que la mira inclinada da la misma sombra que el forward.
	var on_wall := _player.wall_slide.is_sliding
	# Con el muro empujando el volumen se estira, igual que para los filos.
	var reach: float = tuning.wall_ledge_lock_max_range \
			* tuning.wall_boost_scale(_player.wall_slide.is_boosted)
	var feet := _player.global_position
	var best: ArmInteractable = null
	var best_angle := INF
	for node in get_tree().get_nodes_in_group("arm_interactable"):
		var interactable := node as ArmInteractable
		if interactable == null or not interactable.can_interact():
			continue
		# Alcanza con TOPARLO: el volumen se mide contra la CAJA del cuerpo y no contra un punto suyo,
		# asi que un objeto se prende apenas el borde del volumen lo roza. Midiendo el punto habia que
		# cubrirlo entero para que respondiera, que no es lo que se ve.
		var bounds: AABB = interactable.world_bounds()
		if on_wall:
			# Sin cono vertical: un interruptor a tus pies queda a 80 grados por debajo del hombro
			# aunque lo tengas tocando. Para un objeto "esta hacia donde miro" es una pregunta
			# horizontal; el rango 3D ya se encarga de lo que esta demasiado arriba o abajo.
			var closest: Vector3 = interactable.closest_bounds_point(from)
			if from.distance_to(closest) > reach:
				continue  # ni el punto mas cercano del cuerpo llega
		elif not LedgeProbe.lock_box_touches(bounds, feet, forward, tuning):
			continue
		var angle := _bounds_aim_angle(bounds, from, forward)
		if on_wall and angle > tuning.wall_ledge_lock_half_angle:
			continue
		if angle >= best_angle:
			continue
		best = interactable
		best_angle = angle
	# Si la cuerda no puede llegar, el objeto no se ofrece. Antes daba igual porque el area no
	# dibujaba nada; ahora la cuerda VIAJA, y verla atravesar una pared para encender algo del otro
	# lado es peor que no poder usarlo.
	# ponytail: solo se prueba el mejor. Si queda tapado no hay interactuable, en vez de ir bajando
	# por la lista — con objetos sueltos por el nivel el segundo candidato casi nunca es el que el
	# jugador queria.
	#
	# Se prueba contra el MARCADOR, que es adonde la cuerda va de verdad (ver
	# PlayerArmGrab._reach_target_position), y no contra el centro del cuerpo. Un grab point sale de
	# una pared con la base metida adentro: su centro puede quedar del otro lado del muro y la linea
	# hasta ahi choca siempre, asi que el agarre no se ofrecia nunca aunque el cilindro estuviera
	# entero a la vista. La pregunta correcta es si se puede llegar a donde el jugador ve el circulo.
	if best != null and _tether_blocked(from, best.marker_position(from), best):
		return null
	return best

## El angulo horizontal MINIMO desde `from` hasta la caja: lo que hay que mirar para decir si el
## volumen de pared la TOCA, y con lo que se elige la mas centrada. Cero significa que la mira la
## atraviesa.
##
## La caja en planta es convexa, asi que desde afuera abarca un ARCO, y ese arco lo definen sus
## esquinas. Por eso se resuelve por intervalo y no probando puntos sueltos: probar las esquinas y
## quedarse con la menor da de mas cuando la mira entra por el MEDIO de un lado — ahi ninguna esquina
## esta alineada, el minimo verdadero es cero y el muestreo devolvia el angulo a la esquina mas
## proxima. Una barra larga cruzada delante tuyo caia justo en ese caso: el volumen la tocaba y no se
## ofrecia hasta que la tenias bastante mas adentro.
static func _bounds_aim_angle(bounds: AABB, from: Vector3, forward: Vector3) -> float:
	var flat_from := Vector2(from.x, from.z)
	# Parado sobre la caja no hay arco que medir: te responde mires donde mires.
	if flat_from.x >= bounds.position.x and flat_from.x <= bounds.end.x \
			and flat_from.y >= bounds.position.z and flat_from.y <= bounds.end.z:
		return 0.0
	var flat_forward := Vector2(forward.x, forward.z)
	var corners: Array[Vector2] = [
		Vector2(bounds.position.x, bounds.position.z),
		Vector2(bounds.position.x, bounds.end.z),
		Vector2(bounds.end.x, bounds.position.z),
		Vector2(bounds.end.x, bounds.end.z),
	]
	# Los angulos de las esquinas RESPECTO DE LA MIRA, con signo. Desde afuera la caja abarca menos
	# de media vuelta, asi que su arco es simplemente [el menor, el mayor].
	var lowest := INF
	var highest := -INF
	for corner in corners:
		var to := corner - flat_from
		if to.length_squared() < 0.0001:
			return 0.0
		var signed := rad_to_deg(flat_forward.angle_to(to))
		lowest = minf(lowest, signed)
		highest = maxf(highest, signed)
	# La mira cae dentro del arco: lo atraviesa.
	if lowest <= 0.0 and highest >= 0.0:
		return 0.0
	return minf(absf(lowest), absf(highest))

## De donde sale la cuerda, en coordenadas de mundo. Es el mismo ancla que dibuja el tether, asi que
## el alcance se mide desde donde el jugador VE que nace la cuerda y no desde sus pies.
func _tether_origin() -> Vector3:
	return _player.global_position + Vector3.UP * tuning.grab_tether_player_offset_y

## Cuanto ANTES del objeto se corta la linea de vision. El punto de llegada esta sobre la SUPERFICIE
## del cuerpo, y un objeto montado en una pared la toca: sin este margen el ultimo tramo raspa el
## muro del que sale y el propio soporte lo tapa.
const TETHER_SIGHT_MARGIN := 0.25

## Hay mundo solido entre el brazo y el punto. Se excluyen los cuerpos de los que CUELGA el objeto:
## un interruptor va montado sobre su plataforma y el marcador le queda pegado, asi que el propio
## cuerpo que lo lleva tapaba la linea siempre y el objeto no se ofrecia nunca.
func _tether_blocked(from: Vector3, to: Vector3, target: Node3D) -> bool:
	var exclude: Array[RID] = [_player.get_rid()]
	var node: Node = target
	while node != null:
		var body := node as CollisionObject3D
		if body != null:
			exclude.append(body.get_rid())
		node = node.get_parent()
	# La linea se corta justo antes de tocar el objeto: lo que interesa es si hay una pared EN EL
	# CAMINO, no la pared en la que el objeto esta apoyado.
	var span := to - from
	var distance := span.length()
	if distance <= TETHER_SIGHT_MARGIN:
		return false  # lo tenes encima: no hay tramo donde meter un muro
	to = from + span / distance * (distance - TETHER_SIGHT_MARGIN)
	var params := PhysicsRayQueryParameters3D.create(from, to, World.LAYER_WORLD, exclude)
	params.hit_back_faces = false
	return not LedgeProbe.cast(_player.get_world_3d().direct_space_state, params).is_empty()

## La cuerda toco el objeto: recien ACA se activa. Gemelo de `connect_ledge` — lo llama
## PlayerArmGrab.tick_reach cuando la punta llega.
func connect_interactable(interactable: ArmInteractable) -> void:
	if not is_instance_valid(interactable) or not interactable.can_interact():
		return  # se escondio o entro en cooldown mientras la cuerda volaba
	_use_interactable(interactable)

## Usa el brazo sobre el objeto marcado, sin moverse ni gastar cargas de combate: el puño va y
## vuelve solo. El limite de repeticion es el `interaction_cooldown` del objeto, no un cooldown del
## brazo — cada objeto decide cada cuanto se lo puede volver a usar.
func _use_interactable(interactable: ArmInteractable) -> void:
	if not interactable.interact(_player):
		return  # en cooldown: el apreton no hace nada
	_spawn_reach_vfx_at(interactable, interactable.activation_point())

## El apreton solo LANZA la cuerda. Que hace el filo se decide cuando la punta llega
## (ver connect_ledge): hasta entonces no pasa nada.
func _grab_ledge(ledge: LedgeProbe) -> void:
	_player.arm_grab.start_ledge_reach(ledge)

## La cuerda toco el filo: recien ACA se decide que pasa. Lo llama PlayerArmGrab.tick_reach.
##
## La decision se toma al conectar y no al apretar a proposito: mientras la cuerda vuela el jugador
## se sigue moviendo, asi que lo que vale es como llega, no como salio.
func connect_ledge(ledge: LedgeProbe) -> void:
	if _player.wall_slide.is_sliding:
		_player.wall_slide.start_ledge_swing(ledge)
	else:
		_player.arm_grab.grab_ledge(ledge)
	_spawn_reach_vfx_at(ledge.collider, ledge.anchor)

## El apreton al filo todavia puede ser un tap: L1 sigue apretado y no paso `tap_push_max_press`. La
## cuerda que llega al filo en esta ventana espera antes de agarrar (ver PlayerArmGrab.tick_reach).
func is_tap_undecided() -> bool:
	return _tap_push_eligible and Input.is_action_pressed("arm_attack") \
			and World.real_now() - _press_at <= tuning.tap_push_max_press

## TAP de L1: en vez de colgarse, la cuerda va al filo fucsia (o, sin filo, al punto mas lejano de la
## caja naranja) y al llegar te tira hacia el. La cuerda que volaba al filo se reemplaza: nunca llego
## a agarrar.
func _tap_push() -> void:
	if _player.is_stunned() or _player.arm_grab.is_grabbing():
		return
	var target := _tap_push_destination()
	if not target.is_finite():
		return  # ni filo fucsia ni nada que topar en la caja: el tap no hace nada
	_player.wall_slide.release_ledge_swing()
	_player.arm_grab.start_push_reach(target)

## La cuerda del tap llego al punto: recien ahora sale el jalon (ver PlayerArmGrab.push_toward).
func connect_tap_push(point: Vector3) -> void:
	_player.arm_grab.push_toward(point, tuning.tap_push_angle, tuning.tap_push_overshoot_percent,
			tuning.tap_push_max_speed, tuning.tap_push_vertical_ignore_percent)
	_spawn_reach_vfx_at(null, point)
	tap_push_fired.emit()

## Adonde va el tap: SOLO el volumen naranja, nunca el filo fucsia (ese es de mantener).
func _tap_push_destination() -> Vector3:
	return _tap_push_target()

## Corte del volumen naranja a `ahead` metros de los pies: (ancho, base, alto). Lineal entre la cara
## cercana (`tap_push_near_*`) y la lejana (`tap_push_far_*`).
func _tap_push_section(ahead: float) -> Vector3:
	var t := clampf(ahead / tuning.tap_push_box_length, 0.0, 1.0)
	return Vector3(lerpf(tuning.tap_push_near_width, tuning.tap_push_far_width, t),
			lerpf(tuning.tap_push_near_bottom, tuning.tap_push_far_bottom, t),
			lerpf(tuning.tap_push_near_height, tuning.tap_push_far_height, t))

## El punto de superficie MAS LEJANO dentro del volumen naranja, sea piso o pared. Dos barridos:
## - PISOS: rayos verticales que bajan desde el techo del volumen en una grilla de
##   `tap_push_scan_lanes` x `tap_push_scan_rows`, recorrida del fondo hacia el jugador: gana la
##   primera fila que toca algo (la mas lejana) y, dentro de ella, el carril mas centrado. Cada fila
##   usa el ancho, la base y el alto del corte a su distancia (ver _tap_push_section).
## - PAREDES: un rayo vertical nunca toca la cara de un muro, asi que ademas se tiran rayos que
##   cruzan el volumen a lo largo, de un punto de la cara cercana al MISMO punto (en fraccion) de la
##   lejana, en una grilla de `tap_push_scan_lanes` x `tap_push_scan_levels`. Siguen la forma de la
##   piramide, nunca se salen de ella.
## Entre los dos gana el que esta mas adelante; a igual distancia, el mas centrado. En el piso solo
## valen superficies por encima de los pies (`tap_push_ground_min_rise`). La cuerda tiene que poder
## llegar: un punto tapado por el mundo se saltea. INF = no hay.
func _tap_push_target() -> Vector3:
	var forward := LedgeProbe.lock_box_forward(_player)
	if forward == Vector3.ZERO:
		return Vector3.INF
	var feet := _player.global_position
	var right := forward.cross(Vector3.UP)
	var min_y := -INF
	if World.on_solid_floor(_player):
		min_y = feet.y + tuning.tap_push_ground_min_rise
	var lanes := maxi(2, tuning.tap_push_scan_lanes)
	var rows := maxi(2, tuning.tap_push_scan_rows)
	var levels := maxi(2, tuning.tap_push_scan_levels)
	# Carriles como fraccion del ancho, del centro hacia afuera: en cada fila gana el mas centrado.
	var lane_fractions: Array[float] = []
	for lane in range(lanes):
		lane_fractions.append(float(lane) / float(lanes - 1) - 0.5)
	lane_fractions.sort_custom(func(a: float, b: float) -> bool: return absf(a) < absf(b))
	var best := _tap_push_floor_hit(forward, right, min_y, rows, lane_fractions)
	var best_ahead := (best - feet).dot(forward) if best.is_finite() else -INF
	var near := _tap_push_section(0.0)
	var far := _tap_push_section(tuning.tap_push_box_length)
	for level in range(levels):
		var rise := float(level) / float(levels - 1)
		for fraction in lane_fractions:
			var from := feet + right * (fraction * near.x) + Vector3.UP * (near.y + rise * near.z)
			var to := feet + forward * tuning.tap_push_box_length + right * (fraction * far.x) \
					+ Vector3.UP * (far.y + rise * far.z)
			var point := _tap_push_cast(from, to, min_y)
			if not point.is_finite():
				continue
			var ahead := (point - feet).dot(forward)
			if ahead > best_ahead + 0.01:  # los carriles van del centro afuera: el empate lo gana el centrado
				best = point
				best_ahead = ahead
	return best

## El barrido de PISOS de _tap_push_target: rayos verticales, del fondo hacia el jugador.
func _tap_push_floor_hit(forward: Vector3, right: Vector3, min_y: float, rows: int,
		lane_fractions: Array[float]) -> Vector3:
	var feet := _player.global_position
	for row in range(rows):
		var ahead := tuning.tap_push_box_length * (1.0 - float(row) / float(rows))
		var section := _tap_push_section(ahead)
		var top := feet.y + section.y + section.z
		var lowest := maxf(feet.y + section.y, min_y)
		if lowest >= top:
			continue
		for fraction in lane_fractions:
			var column := feet + forward * ahead + right * (fraction * section.x)
			var point := _tap_push_cast(Vector3(column.x, top, column.z),
					Vector3(column.x, lowest, column.z), min_y)
			if point.is_finite():
				return point
	return Vector3.INF

## Un rayo del tap contra el mundo. Devuelve el punto si toca algo por encima de `min_y` y la cuerda
## puede llegar hasta ahi; si no, INF.
func _tap_push_cast(from: Vector3, to: Vector3, min_y: float) -> Vector3:
	var space := _player.get_world_3d().direct_space_state
	var params := PhysicsRayQueryParameters3D.create(from, to, World.LAYER_WORLD, [_player.get_rid()])
	params.hit_back_faces = false
	var hit := LedgeProbe.cast(space, params)  # pasa por el grabador del debug de rayos
	if hit.is_empty():
		return Vector3.INF
	var point: Vector3 = hit.position
	if point.y < min_y or _tether_blocked(_tether_origin(), point, hit.collider as Node3D):
		return Vector3.INF
	return point

## Borde mas centrado hacia donde mira el jugador, dentro del volumen del lock-on. NO hay nodos colocados a
## mano: `LedgeProbe` lee la geometria del nivel, asi que cualquier filo del mundo es agarrable sin
## que nadie lo declare. El volumen sigue siendo del Brazo (`ledge_lock_box_*`).
##
## Con histeresis: si el barrido nuevo cae a menos de `ledge_lock_hold_distance` del filo que ya
## estaba marcado, se devuelve el VIEJO. El marcador y el agarre no se corren hasta que el punto de
## verdad se movio. Si el barrido no encuentra nada, el ultimo filo sigue marcado durante
## `ledge_lock_grace_duration`: salirse un instante del volumen no tiene que borrar el circulo.
func _nearest_ledge() -> LedgeProbe:
	var fresh := LedgeProbe.scan(_player, tuning)
	if fresh == null:
		if _held_ledge != null and World.real_now() - _held_ledge_seen_at <= tuning.ledge_lock_grace_duration:
			return _held_ledge
		_held_ledge = null
		return null
	_held_ledge_seen_at = World.real_now()
	if _held_ledge != null \
			and fresh.anchor.distance_to(_held_ledge.anchor) <= tuning.ledge_lock_hold_distance:
		return _held_ledge
	_held_ledge = fresh
	return fresh

## Mismo target que el snap del golpe normal sin lock (ver PlayerLocomotion): lockeado si hay
## uno, si no el enemigo mas centrado en el cono de mira.
func _resolve_target() -> EnemyBase:
	if _player.lock_on.is_locked:
		return _player.lock_on.current_target
	return _player.lock_on.nearest_in_cone(_player.forward())

## Brazo-link: un press mientras esta la estrella consume la ventana de inmediato.
## Prioriza el target habitual; si quedo fuera del cono, encuentra al enemigo enlazado por este
## Player. No depende del alcance, la cadencia ni el viaje del golpe normal del Brazo.
func _try_brazo_link() -> bool:
	var candidates: Array[Node] = get_tree().get_nodes_in_group("enemy")
	var preferred := _resolve_target()
	if preferred != null:
		candidates.erase(preferred)
		candidates.push_front(preferred)
	for node: Node in candidates:
		var target := node as EnemyBase
		if target == null:
			continue
		var settings := target.consume_brazo_link(_player)
		if settings == null:
			continue
		_clear_enemy_hold()  # el press fue del enlace, no de un hold
		_take_arm_for_pull()
		_start_arm_pull(target, settings.apex_arm_reach_speed, settings.apex_arm_mover,
				settings.apex_arm_stop_distance)
		return true
	return false

## El puño sale primero: el tiron recien arranca cuando llega. Mientras vuela, los dos quedan
## sostenidos en el aire (Floater sin caida) para que ninguno se vaya del punto. Lo usan el Brazo-link
## (knobs del PushSettings) y el hold al enemigo (knobs de ArmTuning).
func _start_arm_pull(target: EnemyBase, reach_speed: float, mover: MoverSettings,
		stop_distance: float) -> void:
	_clear_brazo_link_finish()
	var reach := _player.arm_grab.start_link_reach(target, reach_speed)
	if reach <= 0.0:
		_apply_arm_pull(target, mover, stop_distance)
		return
	var hold := reach + mover.float_duration
	target.floater.cancel_float()
	target.request_float(hold, 0.0)
	_player.floater.cancel_float()
	_player.request_float(hold, 0.0)
	_brazo_link_pending = target
	_brazo_link_pending_mover = mover
	_brazo_link_pending_stop = stop_distance
	_brazo_link_pull_at = World.real_now() + reach

func _tick_brazo_link_reach() -> void:
	if _brazo_link_pending_mover == null or World.real_now() < _brazo_link_pull_at:
		return
	var target := _brazo_link_pending
	var mover := _brazo_link_pending_mover
	var stop_distance := _brazo_link_pending_stop
	_clear_brazo_link_pending()
	if not is_instance_valid(target) or not target.can_receive_hit():
		_player.arm_grab.end_link_reach()
		return
	_apply_arm_pull(target, mover, stop_distance)
	if _brazo_link_mover == null:
		_player.arm_grab.end_link_reach()  # no hubo recorrido: el puño vuelve ya

func _clear_brazo_link_pending() -> void:
	_brazo_link_pending = null
	_brazo_link_pending_mover = null
	_brazo_link_pending_stop = 0.0
	_brazo_link_pull_at = INF

func _on_hit(hurtbox: Hurtbox, died: bool) -> void:
	_arm_hitting = null
	_apply_hit_float(hurtbox)  # como la Espada: tambien en el golpe que mata (el hold del remate)
	if _player.meter != null:
		_player.meter.gain_bars(tuning.meter_gain_on_hit)
	# El Brazo es UN gesto para la variedad: no se desglosa por golpe como los kinds de un arma.
	if _player.meter_boost != null:
		_player.meter_boost.register_hit(&"arm", PlayerMeterBoost.Action.ARM)
	_spawn_impact_vfx(hurtbox)

## El Mover existente resuelve con colisiones la atraccion (Brazo-link y hold al enemigo). Quien viaja
## lo decide el enemigo: PULL_PLAYER te lleva a el; si no, el viene hacia vos.
func _apply_arm_pull(target: EnemyBase, mover: MoverSettings, stop_distance: float) -> void:
	if not is_instance_valid(target):
		return
	_clear_brazo_link_finish()
	var pull_player := target.apex_arm_response == EnemyBase.ApexArmResponse.PULL_PLAYER
	var moving: Node3D = _player if pull_player else target
	var destination: Node3D = target if pull_player else _player
	var to := destination.global_position - moving.global_position
	var travel := mover.duplicate() as MoverSettings
	travel.distance = maxf(0.0, to.length() - stop_distance)
	if travel.distance <= 0.0:
		_float_brazo_link_pair(target, travel.float_duration, travel.float_fall_scale)
		return
	travel.aimed_direction = to.normalized()
	# Sostener al cuerpo que espera evita que caiga fuera del punto al que viaja el otro.
	var hold_time := travel.distance / maxf(travel.speed, 0.1) + travel.float_duration
	if pull_player:
		target.request_float(hold_time, travel.float_fall_scale)
		_player.pusher.cancel()  # request_mover descarta pedidos mientras un grab-pull siga activo
		_player.request_mover(travel)
		_brazo_link_mover = _player.mover
	else:
		_player.request_float(hold_time, travel.float_fall_scale)
		if not target.request_mover(travel, null, true):
			return
		_brazo_link_mover = target.mover
	if not _brazo_link_mover.is_moving():
		_brazo_link_mover = null
		return
	_brazo_link_target = target
	_brazo_link_float_duration = travel.float_duration
	_brazo_link_float_fall_scale = travel.float_fall_scale
	_brazo_link_mover.mover_finished.connect(_on_brazo_link_finished, CONNECT_ONE_SHOT)
	_brazo_link_mover.mover_cancelled.connect(_on_brazo_link_cancelled, CONNECT_ONE_SHOT)

func _on_brazo_link_finished(_reason: int) -> void:
	_float_brazo_link_pair(_brazo_link_target, _brazo_link_float_duration, _brazo_link_float_fall_scale)
	_clear_brazo_link_finish()
	_player.arm_grab.end_link_reach()  # el otro llego: el puño se recoge

func _on_brazo_link_cancelled(_reason: int) -> void:
	_clear_brazo_link_finish()
	_player.arm_grab.end_link_reach()

func _float_brazo_link_pair(target: EnemyBase, duration: float, fall_scale: float) -> void:
	if is_instance_valid(_player):
		_player.floater.cancel_float()
		_player.request_float(duration, fall_scale)
	if is_instance_valid(target):
		target.floater.cancel_float()
		target.request_float(duration, fall_scale)

func _clear_brazo_link_finish() -> void:
	_clear_brazo_link_pending()
	if is_instance_valid(_brazo_link_mover):
		if _brazo_link_mover.mover_finished.is_connected(_on_brazo_link_finished):
			_brazo_link_mover.mover_finished.disconnect(_on_brazo_link_finished)
		if _brazo_link_mover.mover_cancelled.is_connected(_on_brazo_link_cancelled):
			_brazo_link_mover.mover_cancelled.disconnect(_on_brazo_link_cancelled)
	_brazo_link_mover = null
	_brazo_link_target = null

## El Brazo ya no te lleva al enemigo ni lo trae: el puño llega y solo le pega. Al impactar, cada
## cuerpo que este en el AIRE recibe su MoverSettings (por defecto `only_floater`: solo cuelga, como
## los floaters de la Espada; apagandolo es un recorrido real con su Floater al terminar):
## - Jugador: `air_hit_player_mover` si el hurtbox dispara el air-hit-stall y no esta en piso ni en
##   dash. Cada golpe de Brazo seguido en el aire sube su `float_fall_scale` (ver _player_float_streak).
## - Enemigo: `air_hit_enemy_mover` SIN mirar donde esta el jugador: pegarle cayendo desde el piso es
##   el juggle comun. Tiene que estar en el aire; EnemyBase.request_mover exige ademas que el golpe lo
##   haya dejado aceptando control vertical. Para que mashear no lo deje colgado para siempre, cada
##   golpe de Brazo seguido le acorta el hang a `float_duration / base^n`; otro golpe lo resetea.
func _apply_hit_float(hurtbox: Hurtbox) -> void:
	if hurtbox == null:
		return
	var pm := _resolve_hit_mover(tuning.air_hit_player_mover)
	if pm != null and hurtbox.triggers_air_hit_stall 			and not _player.is_on_floor() and not _player.dash.is_dashing:
		# Golpe 1 = fall_scale base, golpe 2 = x1.33, golpe 3 = x1.33^2... (el Floater topa en 1).
		var growth := pow(maxf(1.0, tuning.air_hit_player_float_gravity_growth), _player_float_streak)
		pm.float_fall_scale = clampf(pm.float_fall_scale * growth, 0.0, 1.0)
		_player.request_mover(pm)
		_player_float_streak += 1
	var em := _resolve_hit_mover(tuning.air_hit_enemy_mover)
	if em == null:
		return
	var target: Node = hurtbox.owner_node
	if target is EnemyBase:
		var enemy := target as EnemyBase
		if not enemy.is_airborne():
			return
		var id := enemy.get_instance_id()
		_watch_streak_reset(hurtbox, id)
		var streak: int = _arm_float_streak.get(id, 0)
		# Golpe 1 = hang / 1.1, golpe 2 = / 1.1^2, golpe 3 = / 1.1^3...
		em.float_duration /= pow(maxf(1.0, tuning.air_hit_enemy_float_decay_base), streak + 1)
		if enemy.request_mover(em):
			_arm_float_streak[id] = streak + 1
	elif target != null and target.has_method("request_mover"):
		target.call("request_mover", em)

## Copia del perfil lista para pedir (nunca se toca el .tres): resuelve FORWARD/BACK contra el facing
## del jugador, como AttackMovement, y apaga `floater_activated_on_hit` porque el golpe YA conecto
## (si no, el Floater quedaria pendiente de un aviso que nunca llega). null = no hace nada.
func _resolve_hit_mover(settings: MoverSettings) -> MoverSettings:
	if settings == null or (settings.only_floater and settings.float_duration <= 0.0):
		return null
	var resolved := settings.duplicate() as MoverSettings
	if resolved.aimed_direction.length_squared() < 0.0001:
		resolved.aimed_direction = resolved.direction_vector(_player.forward())
	resolved.floater_activated_on_hit = false
	return resolved

## Escucha los golpes que recibe este enemigo para cortar la racha del Brazo (una sola vez por enemigo).
func _watch_streak_reset(hurtbox: Hurtbox, id: int) -> void:
	var on_hit := _on_watched_hurtbox_hit.bind(hurtbox, id)
	if hurtbox.hit.is_connected(on_hit):
		return
	hurtbox.hit.connect(on_hit)
	# El enemigo liberado no deja su racha colgada en el diccionario.
	hurtbox.tree_exiting.connect(_forget_streak.bind(id))

## Un golpe de arma conecto (Espada, Mazo...): la gravedad del floater del jugador vuelve a la base.
## count 0 es el combo que se vencio por tiempo, no un golpe: no resetea.
func _on_weapon_hit_registered(count: int) -> void:
	if count > 0:
		_player_float_streak = 0

func _forget_streak(id: int) -> void:
	_arm_float_streak.erase(id)

## Cualquier golpe del jugador que NO sea el del Brazo (Espada, Mazo...) resetea la racha del hold.
func _on_watched_hurtbox_hit(from: Node, _damage: float, hurtbox: Hurtbox, id: int) -> void:
	if from == _player and hurtbox != _arm_hitting:
		_arm_float_streak.erase(id)

## One-shot clavado en el punto de impacto. Con `hit_vfx_scene` es el zarpazo propio del Brazo, que
## cuelga del ENEMIGO (lo acompana si el golpe lo mueve) y se ubica contra la caja de sus meshes
## visibles, igual que el tajo de la Espada. Sin el, cae al VFX del aura pegado al mundo.
func _spawn_impact_vfx(hurtbox: Hurtbox) -> void:
	var at := hurtbox.global_position if hurtbox != null else _hitbox.global_position
	_spawn_hit_vfx_at((hurtbox.owner_node if hurtbox != null else null) as Node3D, at)

## El puño LLEGO a algo que no es un enemigo (un filo, el punto del tap, un objeto): agarra, no
## golpea, asi que sale la estrella del agarre. El zarpazo queda solo para los golpes. Sin estrella en
## ArmTuning cae al zarpazo, como estuvo hasta ahora.
func _spawn_reach_vfx_at(host: Node3D, at: Vector3) -> void:
	if not _player.arm_grab.spawn_grab_star(at):
		_spawn_hit_vfx_at(host, at)

## El zarpazo del Brazo en un punto concreto, colgado de `host` si hay uno (asi acompaña al cuerpo
## si el golpe lo mueve). Es el del golpe a un enemigo; lo demas pasa por `_spawn_reach_vfx_at`.
func _spawn_hit_vfx_at(host: Node3D, at: Vector3) -> void:
	if tuning.hit_vfx_scene == null:
		VfxInjector.spawn_impact(tuning.vfx_scene, _player.get_parent(), at, tuning.vfx_impact_scale,
				tuning.vfx_tint, tuning.vfx_primary_color, tuning.vfx_secondary_color,
				tuning.vfx_emission)
		return
	var parent: Node = host if host != null else _player.get_parent()
	var bounds := VfxInjector.visible_bounds(host, at)
	var contact := VfxInjector.clamp_to_bounds(at, bounds)
	var point := contact.lerp(bounds.get_center(), clampf(tuning.hit_vfx_inset, 0.0, 1.0))
	# El zarpazo no tiene swing: su eje es el LATERAL del jugador, que es lo que deja los dos tajos
	# cruzados de frente a la camara. Con el forward el eje apuntaria a la camara y la X se veria de
	# canto (el billboard cilindrico se queda sin plano, ver vfx_slash_impact.gdshader).
	var aim := _player.global_basis.x.normalized()
	VfxInjector.spawn_impact(tuning.hit_vfx_scene, parent, point, tuning.hit_vfx_scale,
			false, Color.WHITE, Color.WHITE, 1.0, aim)

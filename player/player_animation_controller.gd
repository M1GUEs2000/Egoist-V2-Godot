class_name PlayerAnimationController extends Node
## Capa VISUAL del player (mismo patrón que EnemyAnimationController): traduce estados ya
## resueltos (locomoción, salto, wall slide y golpes de arma) a clips del maniquí UAL.
## No mueve el CharacterBody, no abre hitboxes ni decide impactos. AttackClipPlayer reproduce
## cada tramo y solo avisa los límites temporales de su ventana; el consumidor decide el daño.
##
## Capas por prioridad, cada physics frame:
##   1. Golpe de arma (WeaponBase.visual_clip_started): tramo de clip escalado a la
##      duración mecánica del golpe.
##   2. Slide: Slide_Start → Slide_Loop → Slide_Exit. Contra la pared el maniquí rota hacia
##      ella; en el slide de suelo usa los mismos clips derecho, sin rotar.
##   3. Aire: NinjaJump_Start → NinjaJump_Idle_Loop → NinjaJump_Land al aterrizar.
##   4. Locomoción: Idle / Walk / Sprint por velocidad horizontal.
##
## UAL2 (maniquí de la escena) aporta idle, ninja jump, slide y los clips de combate;
## UAL1 completa Walk_Loop / Sprint_Loop sobre el mismo esqueleto de 67 huesos, así que
## se copian en runtime al AnimationPlayer de UAL2 (igual que en el piloto de enemigos).

const UAL1_SCENE := preload("res://assets/animations/Universal Animation Library[Standard]/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb")
const UAL1_ANIMATIONS := [&"Idle", &"Walk", &"Sprint", &"Roll"]

# Clips WIP fuera de UAL1/UAL2, todavia sin aprobar jugando.
# Mismo mecanismo de copia a la libreria que _import_ual1_animations.
const SWORD_LAUNCHER_SCENE := preload("res://animaciones/Sword_LauncherV1.glb")
## Hecho en Blender sobre el Llucho; el .glb lleva solo los 65 huesos UAL (sin poncho ni brazo rojo,
## que siguen con sus overlays y su BrazoIdlePlayer).
const SWORD_LUNGE_SCENE := preload("res://animaciones/Sword_Lunge.glb")
const SWORD_STAB_IDLE_SCENE := preload("res://animaciones/Sword_Stab_Idle.glb")
## Agarrado al filo (LEDGE_HOLD): cuelgue quieto y shimmy. Mismo origen que Sword_Lunge.
const HANGING_IDLE_SCENE := preload("res://animaciones/Hanging_Idle.glb")
const HANGING_MOVING_SCENE := preload("res://animaciones/Hanging_Moving.glb")
## Cada fuente WIP con los clips que aporta. Agregar un clip nuevo = una línea acá (y su gemela en
## tools/generate_clip_names.gd, que mantiene copia deliberada).
const CUSTOM_ANIMATION_SOURCES := [
	[SWORD_LAUNCHER_SCENE, [&"Sword_Launcher"]],
	[SWORD_LUNGE_SCENE, [&"Sword_Lunge"]],
	[SWORD_STAB_IDLE_SCENE, [&"Sword_Stab_Idle"]],
	[HANGING_IDLE_SCENE, [&"Hanging_Idle"]],
	[HANGING_MOVING_SCENE, [&"Hanging_Moving"]],
]
const HAND_ATTACHMENT_PAYLOAD_GROUP := &"hand_attachment_payload"

# Nombres REALES de los .glb importados (verificados con Godot listando get_animation_list):
# la bóveda planeaba sufijos _Loop (Walk_Loop, NinjaJump_Idle_Loop…) que no existen en el
# import. Idle_No_Loop tampoco existe: se usa Idle de UAL1, el mismo del enemigo.
@export var idle_animation: StringName = &"Idle"
@export var walk_animation: StringName = &"Walk"
@export var sprint_animation: StringName = &"Sprint"
@export var jump_start_animation: StringName = &"NinjaJump_Start"
@export var jump_loop_animation: StringName = &"NinjaJump_Idle"
@export var jump_land_animation: StringName = &"NinjaJump_Land"
@export var slide_start_animation: StringName = &"Slide_Start"
# El ciclo del wall slide es el MISMO Sprint del suelo, puesto perpendicular a la pared por
# wall_slide_tilt_degrees. Hubo un clip propio (Wall_Run, de Mixamo) y se descartó.
@export var slide_loop_animation: StringName = &"Sprint"
@export var slide_exit_animation: StringName = &"Slide_Exit"
## Rol al aterrizar rapido (PlayerLandingRoll). Es el mismo clip del esquive enemigo (UAL1); se
## estira o comprime para durar landing_roll_duration.
@export var roll_animation: StringName = &"Roll"
## Pose mientras el Player esta clavado en un enemigo (Stab_State, ver SwordStab). Corre en loop.
@export var stab_animation: StringName = &"Sword_Stab_Idle"
## Agarrado al filo y quieto (PlayerArmGrab, LEDGE_HOLD). Corre en loop.
@export var ledge_hang_animation: StringName = &"Hanging_Idle"
## Agarrado al filo recorriendolo (shimmy). El clip va hacia UN lado; hacia el otro se reproduce su
## espejo, que se arma en runtime (ver _mirrored_animation).
@export var ledge_shimmy_animation: StringName = &"Hanging_Moving"
## true = ledge_shimmy_animation recorre el filo hacia la DERECHA del personaje (mirando la pared).
@export var ledge_shimmy_clip_goes_right := true
## Tramo del shimmy que se repite, en segundos. Lo de antes de loop_start es la entrada desde el
## cuelgue quieto y se ve una sola vez por recorrido.
@export_range(0.0, 5.0, 0.001) var ledge_shimmy_loop_start := 0.333
@export_range(0.0, 5.0, 0.001) var ledge_shimmy_loop_end := 1.333
## Velocidad (m/s) a lo largo del filo desde la que se ve el shimmy en vez del cuelgue quieto.
@export var ledge_shimmy_min_speed := 0.05
## Tiempo (s) que tarda el maniqui en girar hasta encarar la pared al agarrarse al filo.
@export_range(0.0, 0.5, 0.01) var ledge_hang_orientation_blend_time := 0.12
## Cuanto baja el maniqui agarrado al filo (m), quieto o en shimmy, para que las manos caigan sobre
## el filo. Solo visual: la capsula sigue en la pose de agarre.
@export var ledge_hang_visual_drop := 0.3
## Cuanto se acerca el maniqui a la pared en el cuelgue QUIETO (m). El shimmy no lo lleva: su clip ya
## queda pegado. Solo visual, igual que el drop.
@export var ledge_hang_visual_wall_offset := 0.15
## Agarrado al filo, IK encima del clip: las manos se pegan al filo y los pies a la pared (ver
## LedgeHangLimbIK). Apagarlo deja el clip tal cual.
@export var ledge_hang_limb_ik := true
## Donde queda la muñeca respecto del filo (m): x = hacia afuera de la pared, y = hacia arriba.
@export var ledge_hand_offset := Vector2(0.05, 0.03)
## Distancia del tobillo a la pared (m). El hueso del pie es el tobillo: la suela queda mas cerca.
@export var ledge_foot_wall_gap := 0.12
## Ropa horneada en Blender que se suma a un clip: clave = clip, valor = Animation con solo los
## huesos de la ropa (hoy los flecos de atras del poncho, `poncho_back_*`). Ver _apply_cloth_overlays.
@export var cloth_overlays: Dictionary[StringName, Animation] = {
	&"Sprint": preload("res://animaciones/Poncho_Sprint.tres"),
}
var _cloth_bones: PackedStringArray = []
var _cloth_skeleton: Skeleton3D
# Arma en mano: los nodos marcados hand_attachment_payload en la escena del arma (meshes y
# BladeHitbox) se sacan juntos del Pivot orbital y cuelgan del hueso. Queda una sola arma:
# lo que se ve es lo que golpea. Hand/Pivot permanece vacío como puente mientras otro trabajo
# elimina los tweens procedurales de WeaponBase.
## Hueso del esqueleto UAL del que cuelgan el arma visible y su hitbox.
@export var hand_bone_name: StringName = &"hand_r"
## Offset local en metros del arma completa respecto del hueso de la mano.
@export var hand_attach_offset := Vector3.ZERO
## Rotación local en grados que compensa el forward +Z del esqueleto UAL.
@export var hand_attach_rotation_degrees := Vector3(0.0, 180.0, 0.0)
# Stun: fuera del plan original de la bóveda — espeja al enemigo (EnemyAnimationController):
# tramo del clip y pose final congelada mientras dure el stun.
@export var ground_stun_animation: StringName = &"Zombie_Scratch"
@export var air_stun_animation: StringName = &"Hit_Knockback"
@export_range(0.0, 2.0, 0.01) var ground_stun_start := 0.0
@export_range(0.0, 2.0, 0.01) var ground_stun_end := 0.4
@export_range(0.0, 2.0, 0.01) var air_stun_start := 0.15
@export_range(0.0, 2.0, 0.01) var air_stun_end := 0.25
## Golpes de arma EN EL AIRE: mezcla por mitades de cuerpo. La parte baja (piernas/pelvis)
## sostiene la pose del loop de salto y solo el torso/brazos reproducen el clip de ataque.
## Se logra generando en runtime un clip compuesto por golpe (sin AnimationTree). Apagarlo
## vuelve al clip de ataque de cuerpo completo también en el aire.
@export var air_upper_body_blend := true
## Huesos de las PIERNAS (nombres reales del esqueleto UAL/Unreal, verificados en el .glb):
## en golpes aéreos estos siguen el loop de salto. Root y pelvis conservan el clip de ataque
## para que torso, brazo y espada mantengan su orientación frontal. Mover el corte = editar
## esta lista.
@export var air_lower_body_bones: PackedStringArray = ["thigh_l", "thigh_r", "calf_l", "calf_r",
		"foot_l", "foot_r", "ball_l", "ball_r", "ball_leaf_l", "ball_leaf_r"]
## Golpes de arma CONTRA LA PARED: lo mismo que air_upper_body_blend pero con el loop del slide
## abajo, así el cuerpo sigue pegado al muro (acostado por wall_slide_tilt_degrees y encarando su
## rumbo) mientras el torso ejecuta el golpe. Tiene prioridad sobre el blend aéreo: deslizar la
## pared ya es estar en el aire, y la pose que se ve antes del golpe es la del slide. Usa la misma
## lista de huesos (air_lower_body_bones): el corte de cintura es el mismo, cambia el clip de abajo.
@export var wall_slide_upper_body_blend := true
## Cargando cualquier ataque EN TIERRA (quieto o caminando): mezcla por mitades de cuerpo igual
## que air_upper_body_blend, pero al revés en duración. La locomoción (Idle/Walk) sigue en loop
## normal para el grupo de abajo; torso/brazos quedan congelados en la pose de
## ground_charge_pose_animation en ground_charge_pose_time. Apagarlo vuelve a Idle/Walk de
## cuerpo completo también cargando.
@export var ground_charge_blend := true
## Huesos que en el blend de carga SIGUEN la locomoción (Idle/Walk). A diferencia de
## air_lower_body_bones, acá van root y pelvis ademas de las piernas: pelvis es PADRE de los
## muslos en el esqueleto (root → pelvis → thigh_l/r), asi que si queda del lado congelado los
## muslos del Walk giran contra una cadera que no acompaña el paso y el mesh se ve corrido/en
## diagonal. Todo lo que NO está en esta lista (columna, brazos, cabeza) es lo que se congela.
@export var ground_charge_lower_body_bones: PackedStringArray = ["root", "pelvis", "thigh_l",
		"thigh_r", "calf_l", "calf_r", "foot_l", "foot_r", "ball_l", "ball_r", "ball_leaf_l",
		"ball_leaf_r"]
## Clip fuente de la pose de torso/brazos al cargar en tierra (WIP, sin aprobar jugando).
@export var ground_charge_pose_animation: StringName = &"Sword_Launcher"
## Segundo de ground_charge_pose_animation que se congela para el torso mientras se camina
## cargando cualquier ataque.
@export_range(0.0, 1.0, 0.01) var ground_charge_pose_time := 0.15
## Velocidad horizontal (m/s) mínima para dejar el Idle y caminar.
@export var moving_speed_threshold := 0.15
## Velocidad horizontal (m/s) a partir de la cual el Walk pasa a Sprint. El player corre a
## move_speed (PlayerTuning); con stick parcial va más lento, por eso el corte queda debajo.
@export var sprint_speed_threshold := 5.0
## Crossfade (s) entre clips de locomoción/aire/slide. Los golpes de arma cortan seco.
@export_range(0.0, 0.5, 0.01) var blend_time := 0.15
## Cuánto (s) se sostiene NinjaJump_Land al aterrizar antes de ceder a la locomoción.
## Se ve siempre que se toque el piso, también llegando corriendo: si traba el feel de
## correr, se baja este número (no se corta por velocidad).
@export_range(0.0, 1.5, 0.01) var land_hold_time := 0.15
## El maniquí encara la pared durante el wall slide (false = de espaldas a la pared).
@export var face_wall := true
## Giro local que acuesta el clip contra el muro, sin tocar la orientación física del Player.
## -90 lo deja perpendicular a la pared.
@export_range(-180.0, 180.0, 1.0) var wall_slide_tilt_degrees := -90.0
## Suaviza la transición visual de salto a wall slide; no afecta el estado mecánico.
@export_range(0.0, 0.5, 0.01) var wall_slide_orientation_blend_time := 0.18
## Velocidad mínima sobre la pared para orientar la pose hacia el movimiento real.
@export_range(0.0, 2.0, 0.01) var wall_slide_orientation_min_speed := 0.15

enum AirPhase { NONE, START, LOOP }

var _player: Player
var _animation_player: AnimationPlayer
var _visual: Node3D
var _air_phase := AirPhase.NONE
var _air_start_ends_at := -INF
var _was_airborne := false
var _prev_vertical_velocity := 0.0
var _land_until := -INF
var _slide_active := false
var _roll_active := false
var _ledge_hang_active := false
## Donde esta el Visual en la escena; el cuelgue lo corre y al soltarse vuelve aca.
var _visual_rest_position := Vector3.ZERO
var _ledge_ik: LedgeHangLimbIK
var _slide_loop_starts_at := -INF
var _slide_exit_until := -INF
var _override_active := false
var _stun_visual_active := false
var _stun_animation_frozen := false
var _stun_segment_end := 0.0
var _stun_segment_ends_at := -INF
var _attack_clip_player: AttackClipPlayer
var _hand_attachment: BoneAttachment3D
var _hand_payloads: Dictionary[WeaponBase, Node3D] = {}
## Ventana abierta por un Mover con `maintain_animation` (ver combat/mover.gd). Mientras dura, al
## terminar el clip del golpe el esqueleto queda congelado en su ultimo frame visible.
var _maintain_hold := false
var _maintain_frozen := false
## Stop-motion (PlayerTuning.animation_fps): con el muestreo manual encendido el AnimationPlayer deja
## de avanzar solo y este nodo le da pasos fijos. `_animation_step_carry` es el resto de tiempo real
## que todavia no completo un paso — mientras se acumula, la pose se queda quieta: eso ES el snap.
var _manual_stepping := false
var _animation_step_carry := 0.0
## Emisores de humo del player (RunSmoke, PushSmoke, WallSlideSmoke, StepSmoke, LandSmoke). Comparten
## el reloj del maniqui, ver _sync_smoke_stop_motion. `_applied_smoke_fps` arranca en -1 (ningun fps
## valido) para que la primera pasada siempre escriba, incluso con el stop-motion apagado.
var _smoke_emitters: Array[SmokeStylizedVFX] = []
var _applied_smoke_fps := -1.0
## AttackClip del ultimo golpe recibido: de el sale el segundo exacto que se congela.
var _last_attack_clip: AttackClip

func _ready() -> void:
	_player = get_parent() as Player
	if _player == null:
		push_warning("PlayerAnimationController necesita ser hijo de Player.")
		set_physics_process(false)
		set_process(false)
		return
	_visual = _player.get_node_or_null("Visual") as Node3D
	if _visual != null:
		_visual_rest_position = _visual.position
	_animation_player = _find_animation_player(_visual)
	if _animation_player == null:
		push_warning("No se encontró AnimationPlayer bajo Visual; el player queda sin animación.")
		set_physics_process(false)
		set_process(false)
		return
	_setup_attack_clip_player()
	_import_ual1_animations()
	_import_custom_animations()
	_apply_cloth_overlays()
	# Se arma ya y no en el primer shimmy: son unos miles de transforms, mejor en la carga que en juego.
	_mirrored_animation(ledge_shimmy_animation)
	_setup_ledge_ik()
	_connect_weapons()
	_collect_smoke_emitters()
	# Un arma equipada después (menú de loadout) también tiene que avisar sus clips.
	var combat := _player.get_node_or_null("Combat") as PlayerCombat
	if combat != null and not combat.slots_changed.is_connected(_on_slots_changed):
		combat.slots_changed.connect(_on_slots_changed)
	# La señal (no solo el polling) cubre la EXTENSIÓN del stun: cada golpe que extiende
	# re-dispara el tramo, igual que stun_started en el enemigo. Por path y no por
	# _player.stun: los @onready del Player todavía no corrieron (hijo antes que padre).
	var stun := _player.get_node_or_null("Stun") as PlayerStun
	if stun != null and not stun.stunned_started.is_connected(_on_stunned_started):
		stun.stunned_started.connect(_on_stunned_started)
	# Diferido: espera a que los _ready de las armas corran (glow de carga incluido) para
	# que las copias en mano compartan sus materiales ya preparados.
	_setup_hand_attachment.call_deferred()
	_play_loop(idle_animation)

func _on_slots_changed(_slot_x: WeaponBase, _slot_y: WeaponBase) -> void:
	_connect_weapons()
	_attach_missing_weapons()

## Señal hacia arriba: cada arma avisa qué tramo de clip muestra su golpe.
func _connect_weapons() -> void:
	for child in _player.get_children():
		var weapon := child as WeaponBase
		if weapon == null:
			continue
		if not weapon.visual_clip_started.is_connected(_on_weapon_clip_started):
			weapon.visual_clip_started.connect(_on_weapon_clip_started)
		if not weapon.visual_clip_ended.is_connected(_release_override):
			weapon.visual_clip_ended.connect(_release_override)
		if not weapon.visual_hit_slow.is_connected(_on_weapon_hit_slow):
			weapon.visual_hit_slow.connect(_on_weapon_hit_slow)

func _physics_process(delta: float) -> void:
	delta = World.unscaled_delta(delta)  # corre al ritmo del Player: la camara lenta no lo frena
	if _player == null or _animation_player == null:
		return
	_sync_attached_weapons_visibility()
	_sync_ledge_ik()
	# Stun o dash cancelan el golpe en curso: soltamos el override. El stun tiene capa
	# propia (abajo); el dash no tiene clip en el plan y cae a aire/locomoción.
	if _player.is_stunned() or _player.dash.is_dashing:
		# El dash/dodge también rompe la pose congelada: es una acción deliberada del jugador
		# y tiene que devolver el control del maniquí en el acto, sin esperar a que el Mover
		# cierre (aunque el dodge además lo cancele, ver Player._start_dodge).
		end_maintain_animation()
		_release_override()
	if _player.is_stunned():
		_update_stun_visual()
		return
	_stop_stun_visual()
	if _update_stab_visual():
		return
	if _override_active:
		_hold_wall_slide_orientation(delta)
		return
	# Mover con maintain_animation: el clip del golpe ya terminó pero el recorrido sigue. El
	# esqueleto queda congelado en el último frame visible del golpe hasta que el Mover cierre
	# (piso, distancia) o lo cancelen. Sin esto las capas de abajo lo pisan con el loop de aire
	# apenas termina el clip y el resto del viaje se ve como una caída normal.
	if _maintain_hold:
		if not _maintain_frozen:
			_freeze_attack_pose()
		return
	if _update_ledge_hang_visual(delta):
		return
	if _update_slide_visual(delta):
		return
	if _update_roll_visual():
		return
	if _update_air_visual():
		return
	_update_locomotion_animation()

# ---- Stop-motion: muestreo a paso fijo ----

## Va en _process y no en _physics_process porque es puro ritmo visual: el snap se cuenta contra el
## reloj de render, igual que lo ve el ojo, y no contra el tick de física.
func _process(delta: float) -> void:
	delta = World.unscaled_delta(delta)  # corre al ritmo del Player: la camara lenta no lo frena
	if _animation_player == null:
		return
	var fps := 0.0 if _player == null or _player.tuning == null else _player.tuning.animation_fps
	# Antes del corte por fps <= 0: apagar el stop-motion tiene que devolver el humo a suave tambien.
	_sync_smoke_stop_motion(fps)
	if fps <= 0.0:
		_set_manual_stepping(false)
		return
	_set_manual_stepping(true)
	# `is_playing()` da false con el player pausado: AttackClipPlayer._finish y las poses congeladas
	# usan pause(), y advance() lo ignoraría y las descongelaría por la espalda. Con speed_scale 0
	# (el otro congelador) sigue "playing", pero avanza 0 y la pose queda quieta igual.
	if not _animation_player.is_playing():
		return
	var step := 1.0 / fps
	_animation_step_carry += delta
	# while y no if: con fps altos (o un frame largo) puede tocar más de un paso en el mismo frame.
	while _animation_step_carry >= step:
		_animation_step_carry -= step
		# advance() aplica speed_scale y la velocidad custom del play(), así que el escalado de los
		# AttackClip y los freezes siguen valiendo exactamente igual que con el avance automático.
		_animation_player.advance(step)

func _collect_smoke_emitters() -> void:
	_smoke_emitters.clear()
	for child in _player.get_children():
		var smoke := child as SmokeStylizedVFX
		if smoke != null:
			_smoke_emitters.append(smoke)

## El humo del player corre al MISMO reloj que el maniqui: un solo `animation_fps` manda sobre los
## dos. Cableados por separado, tunear el stop-motion dejaba medio personaje saltando de pose en pose
## y su propio polvo deslizandose suave debajo.
##
## No hay muestreo manual como en el AnimationPlayer: `GPUParticles3D` ya trae el mecanismo entero.
## `fixed_fps` es el paso de simulacion e `interpolate` es justo el suavizado ENTRE pasos, asi que sin
## apagarlo bajar los fps no se nota — el motor devuelve el movimiento suave interpolando. El shader
## de la nube no usa TIME (posicion, escala y dissolve salen todos de la vida de la particula), asi
## que cuantizar la simulacion cuantiza el efecto entero.
func _sync_smoke_stop_motion(fps: float) -> void:
	if is_equal_approx(fps, _applied_smoke_fps):
		return
	_applied_smoke_fps = fps
	var enabled := fps > 0.0
	for smoke in _smoke_emitters:
		# fps 0 = stop-motion apagado: paso libre por frame de render y suavizado de vuelta.
		smoke.fixed_fps = int(roundf(fps)) if enabled else 0
		smoke.interpolate = not enabled

## Cambiar el knob en caliente prende y apaga el modo manual sin reiniciar la escena.
func _set_manual_stepping(enabled: bool) -> void:
	if enabled == _manual_stepping:
		return
	_manual_stepping = enabled
	_animation_step_carry = 0.0
	_animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL \
			if enabled else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE

# ---- Capa 1: golpes de arma ----

## El AttackClip llega ENTERO desde el arma y se le pasa entero a AttackClipPlayer: el recorte del
## tramo y el escalado a la duración mecánica los hace él. Acá solo queda lo que es del Player y el
## arma no puede saber — que esté stuneado, y el blend de tren superior en el aire.
##
## El Resource que llega es del arma (vive en un .tres), así que NO se escribe: cuando hay que
## cambiarle el nombre del clip por su variante aérea se duplica primero.
func _on_weapon_clip_started(attack_clip: AttackClip) -> void:
	if attack_clip == null or not _has_animation(attack_clip.clip):
		return
	# El stun manda (capa de prioridad máxima). PlayerStun.apply NO cancela las rutinas de
	# arma en vuelo: sin este guard, el golpe que despierta a mitad del stun pisa la pose
	# congelada por la espalda — y como _stun_animation_frozen ya es true, _update_stun_visual
	# sale temprano y nunca la restaura (el maniquí sigue atacando stuneado).
	if _player.is_stunned():
		return
	# Contra la pared la rotación del maniquí NO se suelta: el golpe sale desde el slide, así que el
	# cuerpo tiene que seguir acostado contra el muro (la mantiene _hold_wall_slide_orientation
	# mientras el override manda, porque la capa 2 no corre durante el golpe).
	if not _is_on_wall_visual():
		_stop_slide_rotation()
	# Versión compuesta del clip: mismos tiempos/longitud que el original, así el tramo y el escalado
	# no cambian; solo se reemplaza el tren inferior por el del estado que se está sosteniendo.
	# OJO en el aire: se chequea contacto físico real (is_on_floor), no is_airborne(). Player.request_mover
	# marca air_state = AIRBORNE para CUALQUIER Mover pedido por un golpe, incluido un empujón
	# chiquito de un combo terrestre que nunca despega — is_airborne() da true ese mismo frame
	# aunque el Y no se mueva, y el golpe entero queda con las piernas en pose de salto.
	if wall_slide_upper_body_blend and _is_on_wall_visual():
		attack_clip = _with_composite_clip(attack_clip,
				_lower_body_composite_for(attack_clip.clip, slide_loop_animation, "_WallUpper"))
	elif air_upper_body_blend and not _player.is_on_floor():
		attack_clip = _with_composite_clip(attack_clip,
				_lower_body_composite_for(attack_clip.clip, jump_loop_animation, "_AirUpper"))
	_override_active = true
	_last_attack_clip = attack_clip
	_attack_clip_player.play_attack_clip(attack_clip)

## True cuando la capa 2 es dueña de la pose Y es contra una pared (no el slide de suelo). Es la
## condición del blend y de la orientación durante el golpe.
##
## Pide `_slide_active` además del contacto para que el reseteo de la rotación siga siendo
## responsabilidad de la capa 2: si el maniquí se acostara contra un muro que la capa 2 nunca llegó a
## tomar, al soltarse el golpe nadie lo enderezaría y quedaría torcido en pleno aire.
func _is_on_wall_visual() -> bool:
	return _slide_active and _player.wall_slide.can_attach

## Duplica el AttackClip para cambiarle SOLO el nombre del clip por su variante compuesta. El
## Resource que llega es del arma (vive en un .tres), así que no se escribe.
func _with_composite_clip(attack_clip: AttackClip, composite: StringName) -> AttackClip:
	if composite == attack_clip.clip:
		return attack_clip
	var copy := attack_clip.duplicate() as AttackClip
	copy.clip = composite
	return copy

## Mientras el golpe manda, la capa 2 no corre: sin esto el maniquí conservaría la rotación del frame
## en que empezó el golpe y se despegaría del muro apenas cambiara el rumbo del slide.
func _hold_wall_slide_orientation(delta: float) -> void:
	if not wall_slide_upper_body_blend or not _is_on_wall_visual():
		return
	_face_wall_normal(_player.wall_slide.contact_normal, delta)

func _release_override() -> void:
	if not _override_active:
		return
	_override_active = false
	# Con la ventana de maintain_animation abierta, soltar la capa 1 NO puede tocar el
	# AnimationPlayer: `cancel()` hace `stop()` y devuelve el esqueleto a la pose de reposo, así
	# que el freeze del frame siguiente congelaría eso en vez del último frame del golpe.
	if _maintain_hold:
		return
	if _attack_clip_player != null:
		_attack_clip_player.cancel()
	_animation_player.speed_scale = 1.0

## Solo frena si la capa 1 es dueña de la pose: un golpe sin AttackClip (especiales) no tiene clip
## que frenar, y el stun o la pose congelada del maintain no se tocan.
func _on_weapon_hit_slow(min_speed: float, hold: float, recover: float) -> void:
	if _override_active and _attack_clip_player != null:
		_attack_clip_player.apply_hit_slow(min_speed, hold, recover)

func _on_attack_clip_finished() -> void:
	_override_active = false

# ---- Reproductor de AttackClip ----

func _setup_attack_clip_player() -> void:
	_attack_clip_player = AttackClipPlayer.new()
	_attack_clip_player.name = "AttackClipPlayer"
	add_child(_attack_clip_player)
	_attack_clip_player._bind_animation_player(_animation_player)
	_attack_clip_player.clip_finished.connect(_on_attack_clip_finished)

# ---- Arma e hitbox en mano (BoneAttachment3D sobre el hueso de la mano) ----

## Construye el attachment y mueve a él el payload real de cada arma. La llamada diferida
## ocurre después de los @onready de WeaponBase, que conservan referencias válidas a esos nodos.
func _setup_hand_attachment() -> void:
	var skeleton := _find_skeleton(_visual)
	if skeleton == null:
		push_warning("Sin Skeleton3D bajo Visual: el arma no se adjunta a la mano.")
		return
	_hand_attachment = BoneAttachment3D.new()
	_hand_attachment.name = "HandAttachment"
	skeleton.add_child(_hand_attachment)
	_hand_attachment.bone_name = hand_bone_name
	_attach_missing_weapons()

## Un arma equipada después también mueve su payload real al hueso.
func _attach_missing_weapons() -> void:
	if _hand_attachment == null:
		return
	for child in _player.get_children():
		var weapon := child as WeaponBase
		if weapon == null or weapon in _hand_payloads:
			continue
		var payload := _attach_weapon_to_hand(weapon)
		if payload != null:
			_hand_payloads[weapon] = payload
	_sync_attached_weapons_visibility()

func _attach_weapon_to_hand(weapon: WeaponBase) -> Node3D:
	var pivot := weapon.get_node_or_null("Hand/Pivot") as Node3D
	if pivot == null:
		push_warning("%s no tiene Hand/Pivot; no se pudo adjuntar a la mano." % weapon.name)
		return null
	var payload := Node3D.new()
	payload.name = weapon.name + "HandPayload"
	payload.position = hand_attach_offset
	payload.rotation_degrees = hand_attach_rotation_degrees
	_hand_attachment.add_child(payload)
	var found := false
	for child in pivot.get_children():
		if not child.is_in_group(HAND_ATTACHMENT_PAYLOAD_GROUP):
			continue
		child.reparent(payload, false)
		found = true
	if not found:
		payload.queue_free()
		push_warning("%s no tiene nodos hand_attachment_payload." % weapon.name)
		return null
	var child_added := _on_orbital_child_added.bind(weapon)
	if not pivot.child_entered_tree.is_connected(child_added):
		pivot.child_entered_tree.connect(child_added)
	weapon.tree_exiting.connect(_on_weapon_tree_exiting.bind(weapon), CONNECT_ONE_SHOT)
	return payload

## WeaponBase crea las motas de sweet spot bajo Pivot al usarlas por primera vez. Se mueven
## diferidas al mismo payload para que tampoco quede feedback visual orbitando al Player.
func _on_orbital_child_added(child: Node, weapon: WeaponBase) -> void:
	if child is GPUParticles3D:
		_move_runtime_payload.call_deferred(child, weapon)

func _move_runtime_payload(child: Node, weapon: WeaponBase) -> void:
	if not is_instance_valid(child) or not is_instance_valid(weapon):
		return
	var payload := _hand_payloads.get(weapon) as Node3D
	var pivot := weapon.get_node_or_null("Hand/Pivot")
	if payload != null and child.get_parent() == pivot:
		child.reparent(payload, false)

func _on_weapon_tree_exiting(weapon: WeaponBase) -> void:
	var payload := _hand_payloads.get(weapon) as Node3D
	_hand_payloads.erase(weapon)
	if is_instance_valid(payload):
		payload.queue_free()

# ---- Freeze de maintain_animation (lo abre y cierra el Mover; ver combat/mover.gd) ----

## Abre la ventana: mientras dure, al terminar el clip del golpe el esqueleto se congela en su
## último frame visible y las capas 2-4 no lo pisan. Es open-ended a propósito — el que sabe cuánto
## dura es el Mover, que la cierra al terminar el recorrido.
func begin_maintain_animation() -> void:
	_maintain_hold = true
	_maintain_frozen = false

## Cierra la ventana: descongela y la cascada vuelve a mandar el mismo frame (al aterrizar eso es
## NinjaJump_Land, que es justo lo que se quiere ver al tocar el piso).
func end_maintain_animation() -> void:
	if not _maintain_hold:
		return
	_maintain_hold = false
	if _maintain_frozen:
		_maintain_frozen = false
		_animation_player.speed_scale = 1.0

## Congela el esqueleto en el último frame visible del tramo del golpe.
##
## Por qué hace falta el seek y no alcanza con la pausa: AttackClipPlayer ya deja el maniquí parado
## en el frame correcto cuando el tramo termina solo, pero un golpe que se suelta ANTES (el arma
## emite visual_clip_ended al cerrar su ventana) queda a mitad del swing. El seek lleva los dos
## casos al mismo lugar — el final declarado del tramo, que con play_backwards es `start_time`.
##
## El destino sale del AttackClip y NO del largo del clip: el plunge es el tramo 2.4→2.7 de
## Sword_Heavy_Combo, así que el final del clip completo es el final de otro swing distinto.
func _freeze_attack_pose() -> void:
	_maintain_frozen = true
	# Que el reproductor deje de manejar el clip, pero sin resetear la pose que vamos a congelar.
	if _attack_clip_player != null:
		_attack_clip_player.release_without_reset()
	if _last_attack_clip != null and _has_animation(_last_attack_clip.clip):
		if _animation_player.current_animation != _last_attack_clip.clip:
			_animation_player.play(_last_attack_clip.clip)
		_animation_player.seek(_clip_freeze_time(_last_attack_clip), true)
	_animation_player.speed_scale = 0.0

## Último segundo visible del tramo, con la misma resolución que usa AttackClipPlayer para
## reproducirlo (end_time negativo = hasta el final del clip; al revés, el último es `start_time`).
func _clip_freeze_time(c: AttackClip) -> float:
	var animation := _animation_player.get_animation(c.clip)
	var start := clampf(c.start_time, 0.0, animation.length)
	if c.play_backwards:
		return start
	return animation.length if c.end_time < 0.0 \
			else clampf(c.end_time, start, animation.length)

## El payload sigue la visibilidad del arma (PlayerCombat muestra solo la activa).
func _sync_attached_weapons_visibility() -> void:
	for weapon: WeaponBase in _hand_payloads:
		var payload: Node3D = _hand_payloads[weapon]
		if is_instance_valid(weapon) and is_instance_valid(payload) \
				and payload.visible != weapon.visible:
			payload.visible = weapon.visible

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

# ---- Capa de stun (prioridad máxima, mismo patrón que EnemyAnimationController) ----

func _on_stunned_started(_duration: float, _mode: PlayerStun.Mode) -> void:
	_release_override()
	# apply_stun ya canceló el wall slide: se limpia también el estado visual del slide
	# para que al salir del stun no quede una salida de slide fantasma.
	_slide_active = false
	_stop_slide_rotation()
	if _player.is_airborne():
		_start_stun_visual(air_stun_animation, air_stun_start, air_stun_end)
	else:
		_start_stun_visual(ground_stun_animation, ground_stun_start, ground_stun_end)

## Reproduce un tramo y sostiene su pose final hasta que el stun termina.
func _start_stun_visual(animation: StringName, start_time: float, end_time: float) -> void:
	if not _has_animation(animation):
		return
	var clip := _animation_player.get_animation(animation)
	var start := clampf(start_time, 0.0, clip.length)
	_stun_segment_end = clampf(maxf(start, end_time), start, clip.length)
	_stun_segment_ends_at = World.real_now() + (_stun_segment_end - start)
	_stun_visual_active = true
	_stun_animation_frozen = false
	_animation_player.speed_scale = 1.0
	_animation_player.play(animation)
	_animation_player.seek(start, true)

func _update_stun_visual() -> void:
	if not _stun_visual_active:
		_on_stunned_started(0.0, _player.stun.mode)
		return
	if World.real_now() < _stun_segment_ends_at or _stun_animation_frozen:
		return
	_animation_player.seek(_stun_segment_end, true)
	_animation_player.speed_scale = 0.0
	_stun_animation_frozen = true

func _stop_stun_visual() -> void:
	if not _stun_visual_active:
		return
	if _stun_animation_frozen:
		_animation_player.speed_scale = 1.0
	_stun_visual_active = false
	_stun_animation_frozen = false

# ---- Capa 2: slide (pared y suelo) ----

## True si esta capa es dueña del frame (pegado a la pared, deslizando en el suelo, o saliendo).
##
## Contra la PARED la condición es el CONTACTO (`can_attach`), no el slide: en cuanto el jugador
## está en posición de engancharse, el maniquí ya adopta la pose contra la pared aunque todavía no
## haya apretado el botón. Así la pose es el aviso visual de que el wall slide está disponible, y
## apretar el botón solo agrega el movimiento — el personaje no cambia de forma al enganchar.
##
## En el SUELO la condición es el slide real (`floor_slide.is_sliding`). Usa los mismos tres clips
## y se diferencia solo en la orientación: la pared acuesta el maniquí con el tilt, el suelo lo
## deja derecho sobre el forward normal del player. La pared tiene prioridad si se dan las dos.
func _update_slide_visual(delta: float) -> bool:
	var on_wall := _player.wall_slide.can_attach
	if on_wall or _player.floor_slide.is_sliding:
		if not _slide_active:
			_slide_active = true
			_slide_exit_until = -INF
			_slide_loop_starts_at = World.real_now() + _animation_length(slide_start_animation)
			_play_one_shot(slide_start_animation)
		elif World.real_now() >= _slide_loop_starts_at \
				or _animation_player.current_animation != slide_start_animation:
			# Entrada terminada — o pisada por un override de arma: sostiene el loop.
			_play_loop(slide_loop_animation)
		if on_wall:
			_face_wall_normal(_player.wall_slide.contact_normal, delta)
		else:
			# Slide de suelo: sin tilt ni look_at. El maniquí queda derecho, mirando adonde
			# apunta el player, que es lo que lo distingue visualmente del slide de pared.
			_stop_slide_rotation()
		return true
	if _slide_active:
		_slide_active = false
		_stop_slide_rotation()
		# La salida solo se ve si el slide terminó sin salir disparado: un wall jump ya es
		# aire (la capa de salto pisa el exit) y aterrizar corta a locomoción.
		if _player.is_airborne():
			# Re-entra limpio a la capa de aire: wall jump re-dispara el despegue y un
			# despegue perdido cae al loop (sin esto el maniquí queda pegado en Slide_Loop).
			_was_airborne = false
			_air_phase = AirPhase.NONE
			return false
		_slide_exit_until = World.real_now() + _animation_length(slide_exit_animation)
		_play_one_shot(slide_exit_animation)
	if World.real_now() < _slide_exit_until:
		if _player.is_airborne():
			_slide_exit_until = -INF
			return false
		return true
	return false

## [[Wall Slide y Wall Jump]]: el maniquí rota según la dirección de la pared, no queda
## fijo al forward del player. Solo gira el Visual: el forward de gameplay no se toca.
## El maniquí UAL (estilo Unreal) mira +Z, por eso va con 180° en Y dentro de Visual
## (en player.tscn) — y por eso acá el look_at apunta al REVÉS de lo que se quiere que
## el maniquí encare: face_wall=true → look_at hacia AFUERA de la pared.
func _face_wall_normal(wall_normal: Vector3, delta: float) -> void:
	if _visual == null:
		return
	var facing := wall_normal if face_wall else -wall_normal
	facing.y = 0.0
	if facing.length_squared() < 0.0001:
		return
	var target_transform := _visual.global_transform.looking_at(
			_visual.global_position + facing.normalized(), Vector3.UP)
	# look_at alinea el frente del maniquí con la normal; el giro local lo deja perpendicular a
	# la pared, apoyado contra ella.
	target_transform.basis = target_transform.basis * Basis(
			Vector3.RIGHT, deg_to_rad(wall_slide_tilt_degrees))
	# El cuerpo apunta hacia su desplazamiento sobre el plano del muro: conserva el
	# impulso lateral de entrada y se endereza con los pies abajo al dominar la caída.
	var wall_velocity := _player.velocity.slide(wall_normal)
	if wall_velocity.length() >= wall_slide_orientation_min_speed:
		var default_slide_direction := -target_transform.basis.z
		var turn := default_slide_direction.signed_angle_to(
				wall_velocity.normalized(), wall_normal)
		target_transform.basis = Basis(wall_normal, turn) * target_transform.basis
	var blend_weight := 1.0
	if wall_slide_orientation_blend_time > 0.0:
		blend_weight = clampf(delta / wall_slide_orientation_blend_time, 0.0, 1.0)
	# slerp convierte ambas Basis a Quaternion: tras componer tilt + giro sobre la pared pueden
	# quedar con un error decimal de ortogonalidad. Ortonormalizarlas acá evita el error de Godot
	# sin cambiar la orientación visual buscada.
	var current_basis := _visual.global_basis.orthonormalized()
	var target_basis := target_transform.basis.orthonormalized()
	_visual.global_basis = current_basis.slerp(target_basis, blend_weight)

func _stop_slide_rotation() -> void:
	if _visual != null:
		_visual.rotation = Vector3.ZERO

# ---- Agarrado al filo (LEDGE_HOLD) ----

## [[Ledge Grab]]: cuelgue quieto o shimmy, siempre encarando la pared. Como el wall slide, solo gira
## el Visual: el encare de gameplay no se toca. El shimmy elige entre el clip y su espejo segun hacia
## que lado del personaje se recorre el filo.
func _update_ledge_hang_visual(delta: float) -> bool:
	var ledge := _player.arm_grab.grabbed_ledge()
	if ledge == null:
		if _ledge_hang_active:
			_ledge_hang_active = false
			_stop_slide_rotation()
			_visual.position = _visual_rest_position
			# Re-entra limpio a la capa de aire: saltar del filo dispara el despegue.
			_was_airborne = false
			_air_phase = AirPhase.NONE
		return false
	_ledge_hang_active = true
	var inward := ledge.inward()
	_face_ledge_wall(inward, delta)
	var shimmy := _player.arm_grab.ledge_shimmy_velocity()
	var idle := shimmy.length() < ledge_shimmy_min_speed
	_place_ledge_hang_visual(inward, idle, delta)
	if idle:
		_play_loop(ledge_hang_animation)
		return true
	# Mirando la pared, la derecha del personaje es inward x UP.
	var goes_right := shimmy.dot(inward.cross(Vector3.UP)) > 0.0
	_play_shimmy(ledge_shimmy_animation if goes_right == ledge_shimmy_clip_goes_right \
			else _mirrored_animation(ledge_shimmy_animation))
	return true

## El maniqui va girado 180° dentro de Visual, asi que su frente es el -Z del Visual: el look_at
## HACIA la pared deja las manos contra ella. (El wall slide mira al reves porque ademas lo acuesta.)
func _face_ledge_wall(inward: Vector3, delta: float) -> void:
	var facing := Vector3(inward.x, 0.0, inward.z)
	if _visual == null or facing.length_squared() < 0.0001:
		return
	var target_basis := _visual.global_transform.looking_at(
			_visual.global_position + facing.normalized(), Vector3.UP).basis
	var blend_weight := 1.0
	if ledge_hang_orientation_blend_time > 0.0:
		blend_weight = clampf(delta / ledge_hang_orientation_blend_time, 0.0, 1.0)
	_visual.global_basis = _visual.global_basis.orthonormalized().slerp(
			target_basis.orthonormalized(), blend_weight)

## El IK de manos y pies cuelga del esqueleto real (los SkeletonModifier3D tienen que ser sus hijos).
func _setup_ledge_ik() -> void:
	var skeleton := _find_skeleton(_visual)
	if skeleton == null:
		return
	_ledge_ik = LedgeHangLimbIK.new()
	_ledge_ik.name = "LedgeHangLimbIK"
	skeleton.add_child(_ledge_ik)

## Se decide aparte de las capas: un golpe o un stun agarrado al filo cortan la cascada antes de la
## capa del cuelgue, y el IK no puede quedar pegando las manos a un filo mientras el clip es otro.
func _sync_ledge_ik() -> void:
	if _ledge_ik == null:
		return
	var ledge := _player.arm_grab.grabbed_ledge()
	if not ledge_hang_limb_ik or ledge == null or _override_active or _player.is_stunned():
		_ledge_ik.clear_ledge()
		return
	_ledge_ik.hand_offset = ledge_hand_offset
	_ledge_ik.foot_wall_gap = ledge_foot_wall_gap
	_ledge_ik.blend_time = ledge_hang_orientation_blend_time
	_ledge_ik.set_ledge(ledge.anchor, ledge.tangent, ledge.outward)

## Baja el maniqui y, en el cuelgue quieto, lo acerca a la pared. El acercamiento entra y sale con
## ledge_hang_orientation_blend_time, para que pasar de quieto a shimmy no lo haga saltar.
func _place_ledge_hang_visual(inward: Vector3, idle: bool, delta: float) -> void:
	# inward viene en mundo; el Visual se corre en ejes del Player.
	var toward_wall := _player.global_basis.orthonormalized().inverse() * inward
	var target := _visual_rest_position + Vector3.DOWN * ledge_hang_visual_drop
	if idle:
		target += toward_wall * ledge_hang_visual_wall_offset
	var blend_weight := 1.0
	if ledge_hang_orientation_blend_time > 0.0:
		blend_weight = clampf(delta / ledge_hang_orientation_blend_time, 0.0, 1.0)
	_visual.position = _visual.position.lerp(target, blend_weight)

## El shimmy entra por su arranque (desde el cuelgue quieto) y despues repite solo el tramo
## ledge_shimmy_loop_start..end. Cambiar de lado salta al mismo segundo del otro clip: el espejo dura
## lo mismo, asi que no se vuelve a ver la entrada.
func _play_shimmy(clip: StringName) -> void:
	if not _has_animation(clip):
		return
	_animation_player.speed_scale = 1.0
	var current := _animation_player.current_animation
	if current != clip:
		var from_shimmy := current == ledge_shimmy_animation \
				or current == _mirror_name(ledge_shimmy_animation)
		var start := _animation_player.current_animation_position if from_shimmy else 0.0
		_animation_player.play(clip, blend_time)
		_animation_player.seek(start, true)
		return
	var loop_length := ledge_shimmy_loop_end - ledge_shimmy_loop_start
	if loop_length > 0.0 and _animation_player.current_animation_position >= ledge_shimmy_loop_end:
		_animation_player.seek(_animation_player.current_animation_position - loop_length, true)

func _mirror_name(clip: StringName) -> StringName:
	return StringName(String(clip) + "_Mirror")

## Devuelve (creandola la primera vez) la version espejada del clip: lo que hacia el lado izquierdo lo
## hace el derecho. Se espeja la pose ENTERA en espacio del esqueleto (el plano X = 0 parte al maniqui
## UAL en dos) y se vuelve a pasar a local. Intercambiar los tracks _l/_r no alcanza: las rotaciones
## locales de un hueso y de su gemelo no son espejo una de la otra.
func _mirrored_animation(clip: StringName) -> StringName:
	var mirror_name := _mirror_name(clip)
	if _has_animation(mirror_name):
		return mirror_name
	var skeleton := _find_skeleton(_visual)
	var library := _animation_player.get_animation_library(&"")
	if skeleton == null or library == null or not _has_animation(clip):
		return clip
	var source := _animation_player.get_animation(clip)
	var mirrored := source.duplicate(true) as Animation
	var twins := PackedInt32Array()
	for bone in skeleton.get_bone_count():
		twins.append(_mirror_twin(skeleton, bone))
	var poses_by_time := {}
	for t in mirrored.get_track_count():
		var type := mirrored.track_get_type(t)
		if type != Animation.TYPE_POSITION_3D and type != Animation.TYPE_ROTATION_3D \
				and type != Animation.TYPE_SCALE_3D:
			continue
		var path := mirrored.track_get_path(t)
		if path.get_subname_count() == 0:
			continue
		var bone := skeleton.find_bone(String(path.get_subname(path.get_subname_count() - 1)))
		if bone < 0:
			continue
		for k in mirrored.track_get_key_count(t):
			var time := mirrored.track_get_key_time(t, k)
			if not poses_by_time.has(time):
				poses_by_time[time] = _mirrored_local_poses(source, skeleton, twins, time)
			var pose: Transform3D = poses_by_time[time][bone]
			match type:
				Animation.TYPE_POSITION_3D:
					mirrored.track_set_key_value(t, k, pose.origin)
				Animation.TYPE_ROTATION_3D:
					mirrored.track_set_key_value(t, k, pose.basis.get_rotation_quaternion())
				Animation.TYPE_SCALE_3D:
					mirrored.track_set_key_value(t, k, pose.basis.get_scale())
	library.add_animation(mirror_name, mirrored)
	return mirror_name

## El gemelo de un hueso es el del otro lado (`hand_l` <-> `hand_r`); los del medio son su propio gemelo.
func _mirror_twin(skeleton: Skeleton3D, bone: int) -> int:
	var bone_name := skeleton.get_bone_name(bone)
	var twin_name := bone_name
	if bone_name.ends_with("_l"):
		twin_name = bone_name.left(-2) + "_r"
	elif bone_name.ends_with("_r"):
		twin_name = bone_name.left(-2) + "_l"
	var twin := skeleton.find_bone(twin_name)
	return twin if twin >= 0 else bone

## Pose local de cada hueso en `time`, espejada: cada hueso toma la pose de su gemelo reflejada en el
## plano X = 0 (flip * pose * flip, que vuelve a ser una rotacion propia).
func _mirrored_local_poses(source: Animation, skeleton: Skeleton3D, twins: PackedInt32Array,
		time: float) -> Array[Transform3D]:
	var count := skeleton.get_bone_count()
	var prefix := String(source.track_get_path(0)).get_slice(":", 0)
	var local: Array[Transform3D] = []
	for bone in count:
		local.append(_sampled_bone_pose(source, skeleton, prefix, bone, time))
	var flip := Transform3D(Basis.from_scale(Vector3(-1.0, 1.0, 1.0)), Vector3.ZERO)
	var mirrored_model: Array[Transform3D] = []
	for bone in count:
		mirrored_model.append(flip * _model_pose(skeleton, local, twins[bone]) * flip)
	var result: Array[Transform3D] = []
	for bone in count:
		var parent := skeleton.get_bone_parent(bone)
		result.append(mirrored_model[bone] if parent < 0
				else mirrored_model[parent].affine_inverse() * mirrored_model[bone])
	return result

## Pose local del hueso en `time` segun el clip; lo que el clip no anima queda en reposo.
func _sampled_bone_pose(source: Animation, skeleton: Skeleton3D, prefix: String, bone: int,
		time: float) -> Transform3D:
	var rest := skeleton.get_bone_rest(bone)
	var path := NodePath(prefix + ":" + skeleton.get_bone_name(bone))
	var position := rest.origin
	var rotation := rest.basis.get_rotation_quaternion()
	var scale := rest.basis.get_scale()
	var track := source.find_track(path, Animation.TYPE_POSITION_3D)
	if track != -1:
		position = source.position_track_interpolate(track, time)
	track = source.find_track(path, Animation.TYPE_ROTATION_3D)
	if track != -1:
		rotation = source.rotation_track_interpolate(track, time)
	track = source.find_track(path, Animation.TYPE_SCALE_3D)
	if track != -1:
		scale = source.scale_track_interpolate(track, time)
	return Transform3D(Basis(rotation) * Basis.from_scale(scale), position)

## Pose del hueso en espacio del esqueleto: su local compuesta con la de todos sus padres.
func _model_pose(skeleton: Skeleton3D, local: Array[Transform3D], bone: int) -> Transform3D:
	var pose := local[bone]
	var parent := skeleton.get_bone_parent(bone)
	while parent >= 0:
		pose = local[parent] * pose
		parent = skeleton.get_bone_parent(parent)
	return pose

# ---- Rol al aterrizar ----

## Reemplaza al NinjaJump_Land: el rol arranca en el frame del aterrizaje, asi que la capa de aire
## no tiene que ver ese aterrizaje (si no, al terminar el rol re-dispararia el Land).
func _update_roll_visual() -> bool:
	if not _player.landing_roll.is_rolling:
		_roll_active = false
		return false
	if not _roll_active:
		_roll_active = true
		_was_airborne = false
		_air_phase = AirPhase.NONE
		_land_until = -INF
		_play_one_shot(roll_animation)
		var duration := maxf(0.01, _player.tuning.landing_roll_duration)
		_animation_player.speed_scale = _animation_length(roll_animation) / duration
	return true

# ---- Stab_State: clavado en el enemigo ----

## Manda sobre el golpe y su pose congelada: el clip del X cargado que trajo el stab (y la ventana de
## maintain_animation de su Mover) pueden seguir abiertos cuando el Player ya quedo clavado. Al
## soltarse, la cascada sigue sola: aire, o el clip de la salida (X), que vuelve a tomar la capa 1.
func _update_stab_visual() -> bool:
	if not _player.combat.is_stabbing():
		return false
	end_maintain_animation()
	_release_override()
	_play_loop(stab_animation)
	return true

# ---- Capa 3: aire (ninja jump) ----

## True si esta capa es dueña del frame (en el aire o sosteniendo el aterrizaje).
func _update_air_visual() -> bool:
	var airborne := _player.is_airborne()
	var vertical := _player.vertical_velocity
	if airborne:
		if not _was_airborne:
			# Despegue con impulso = salto; caer de un borde va directo al loop de aire.
			if vertical > 0.0:
				_start_jump()
			else:
				_air_phase = AirPhase.LOOP
				_play_loop(jump_loop_animation)
		elif _air_phase == AirPhase.START:
			# El despegue terminó — o un override de arma lo pisó: pasa al loop sostenido.
			if World.real_now() >= _air_start_ends_at \
					or _animation_player.current_animation != jump_start_animation:
				_air_phase = AirPhase.LOOP
				_play_loop(jump_loop_animation)
		elif _prev_vertical_velocity <= 0.0 and vertical > 0.5:
			_start_jump()  # doble salto / launcher: re-dispara el despegue
		else:
			# Estado sostenido: re-asegura el loop. Sin esto, al soltarse un override de
			# arma en el aire nadie vuelve a poner el clip y el maniquí queda congelado
			# en la pose del golpe (lo atrapó el probe).
			_play_loop(jump_loop_animation)
		_was_airborne = true
		_prev_vertical_velocity = vertical
		return true
	if _was_airborne:
		_was_airborne = false
		_air_phase = AirPhase.NONE
		_land_until = World.real_now() + land_hold_time
		_play_one_shot(jump_land_animation)
	_prev_vertical_velocity = vertical
	if World.real_now() < _land_until:
		# El aterrizaje se ve SIEMPRE que se toque el piso, corriendo o quieto: recién cuando
		# se agota land_hold_time entra la locomoción. Lo único que lo invalida es un override
		# de arma que pisó el clip — al soltarse no hay pose de Land que sostener.
		if _animation_player.current_animation != jump_land_animation:
			_land_until = -INF
			return false
		return true
	return false

func _start_jump() -> void:
	_air_phase = AirPhase.START
	_air_start_ends_at = World.real_now() + _animation_length(jump_start_animation)
	_play_one_shot(jump_start_animation)

# ---- Capa 4: locomoción ----

func _update_locomotion_animation() -> void:
	var speed := _horizontal_speed()
	# La cadencia visual sigue exactamente el canal que escala la velocidad horizontal real. Asi un
	# bonus de +50% del sprint corre el clip a 1.5x, sin afectar ataques, saltos ni wall slide.
	var playback_speed := _player.sprint_scale(PlayerSprint.MOVE_SPEED)
	if speed >= sprint_speed_threshold:
		_play_loop(sprint_animation, playback_speed)
		return
	var base_animation := walk_animation if speed >= moving_speed_threshold else idle_animation
	var charging := ground_charge_blend and _player.combat != null and _player.combat.is_charging()
	_play_loop(_locomotion_charge_composite(base_animation) if charging else base_animation, playback_speed)

func _horizontal_speed() -> float:
	return Vector2(_player.velocity.x, _player.velocity.z).length()

# ---- Helpers (mismos que EnemyAnimationController) ----

func _find_animation_player(root: Node) -> AnimationPlayer:
	if root == null:
		return null
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for child in root.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null

## UAL2 aporta idle/salto/slide/combate; UAL1 completa la locomoción sobre el mismo esqueleto.
func _import_ual1_animations() -> void:
	var source_root := UAL1_SCENE.instantiate()
	var source_player := _find_animation_player(source_root)
	if source_player == null:
		source_root.free()
		return
	var library := _animation_player.get_animation_library(&"")
	if library != null:
		for animation_name in UAL1_ANIMATIONS:
			if _has_animation(animation_name):
				continue
			var source_animation := source_player.get_animation(animation_name)
			if source_animation != null:
				library.add_animation(animation_name, source_animation.duplicate(true))
	source_root.free()

## Suma a cada clip de `cloth_overlays` los tracks de ropa horneados en Blender (los flecos del
## poncho). Solo agrega huesos que el clip no anima, reescalados al largo del clip, y con el mismo
## prefijo de ruta que el clip. En los clips sin overlay esos huesos quedan en reposo.
func _apply_cloth_overlays() -> void:
	_cloth_skeleton = _find_skeleton(_visual)
	if _cloth_skeleton != null and not _animation_player.animation_started.is_connected(_rest_cloth_bones):
		_animation_player.animation_started.connect(_rest_cloth_bones)
	for clip: StringName in cloth_overlays:
		var overlay: Animation = cloth_overlays[clip]
		if overlay == null or overlay.length <= 0.0 or not _has_animation(clip):
			continue
		var target := _animation_player.get_animation(clip)
		if target.get_track_count() == 0:
			continue
		var prefix := String(target.track_get_path(0)).get_slice(":", 0)
		var time_scale := target.length / overlay.length
		for t in overlay.get_track_count():
			if overlay.track_get_type(t) != Animation.TYPE_ROTATION_3D:
				continue
			var bone := String(overlay.track_get_path(t)).get_slice(":", 1)
			if not _cloth_bones.has(bone):
				_cloth_bones.append(bone)
			var path := NodePath(prefix + ":" + bone)
			if target.find_track(path, Animation.TYPE_ROTATION_3D) != -1:
				continue
			var added := target.add_track(Animation.TYPE_ROTATION_3D)
			target.track_set_path(added, path)
			target.track_set_interpolation_type(added, overlay.track_get_interpolation_type(t))
			target.track_set_interpolation_loop_wrap(added, true)
			for k in overlay.track_get_key_count(t):
				target.rotation_track_insert_key(added, overlay.track_get_key_time(t, k) * time_scale,
						overlay.track_get_key_value(t, k))

## El AnimationPlayer no es determinista: un clip que no anima la ropa la dejaria congelada en la
## ultima pose del overlay. Al arrancar uno asi, los huesos de la ropa vuelven a reposo.
func _rest_cloth_bones(clip: StringName) -> void:
	var animation := _animation_player.get_animation(clip)
	for bone in _cloth_bones:
		var index := _cloth_skeleton.find_bone(bone)
		if index < 0:
			continue
		var prefix := "" if animation == null or animation.get_track_count() == 0 \
				else String(animation.track_get_path(0)).get_slice(":", 0)
		if animation != null and animation.find_track(NodePath(prefix + ":" + bone),
				Animation.TYPE_ROTATION_3D) != -1:
			continue
		_cloth_skeleton.reset_bone_pose(index)

## Clips WIP fuera de UAL1/UAL2 (ver CUSTOM_ANIMATION_SOURCES): mismo mecanismo de copia.
func _import_custom_animations() -> void:
	var library := _animation_player.get_animation_library(&"")
	if library == null:
		return
	for source: Array in CUSTOM_ANIMATION_SOURCES:
		var source_root: Node = (source[0] as PackedScene).instantiate()
		var source_player := _find_animation_player(source_root)
		if source_player == null:
			source_root.free()
			continue
		for animation_name: StringName in source[1]:
			if _has_animation(animation_name):
				continue
			var source_animation := source_player.get_animation(animation_name)
			if source_animation != null:
				library.add_animation(animation_name, source_animation.duplicate(true))
		source_root.free()

## Devuelve (creándola la primera vez) la versión "solo torso" del clip de ataque: los tracks de los
## huesos de air_lower_body_bones se reemplazan por los de `lower_body_clip`, así el tren inferior
## sostiene el estado en curso (el loop de salto en el aire, el del slide contra la pared) mientras
## el torso ejecuta el golpe. El compuesto conserva la longitud del clip original (los tramos
## start/end siguen valiendo tal cual); si el clip de abajo es más corto, sus piernas sostienen la
## última pose (son loops: empiezan y terminan casi igual). Se cachea en la librería con `suffix`,
## que es lo único que distingue la variante aérea de la de pared.
func _lower_body_composite_for(clip: StringName, lower_body_clip: StringName,
		suffix: String) -> StringName:
	var composite_name := StringName(String(clip) + suffix)
	if _has_animation(composite_name):
		return composite_name
	if not _has_animation(clip) or not _has_animation(lower_body_clip):
		return clip
	var library := _animation_player.get_animation_library(&"")
	if library == null:
		return clip
	var composite := _animation_player.get_animation(clip).duplicate(true) as Animation
	var base_clip := _animation_player.get_animation(lower_body_clip)
	for i in range(composite.get_track_count() - 1, -1, -1):
		if _is_lower_body_track(composite.track_get_path(i)):
			composite.remove_track(i)
	for i in base_clip.get_track_count():
		if _is_lower_body_track(base_clip.track_get_path(i)):
			_copy_track(base_clip, i, composite)
	library.add_animation(composite_name, composite)
	return composite_name

## El último subname del path del track es el hueso ("Skeleton3D:thigh_l" → "thigh_l").
func _is_lower_body_track(path: NodePath) -> bool:
	if path.get_subname_count() == 0:
		return false
	return air_lower_body_bones.has(String(path.get_subname(path.get_subname_count() - 1)))

func _copy_track(source: Animation, index: int, target: Animation) -> void:
	var t := target.add_track(source.track_get_type(index))
	target.track_set_path(t, source.track_get_path(index))
	target.track_set_interpolation_type(t, source.track_get_interpolation_type(index))
	for k in source.track_get_key_count(index):
		target.track_insert_key(t, source.track_get_key_time(index, k),
				source.track_get_key_value(index, k))

## Cachea (por clip base) el compuesto de "cargando en tierra": el grupo de abajo
## (ground_charge_lower_body_bones) sigue `base_animation` (Idle o Walk) en loop normal; torso y
## brazos quedan congelados en la pose de ground_charge_pose_animation a ground_charge_pose_time.
## Mismo mecanismo que _lower_body_composite_for (clip compuesto en runtime, sin AnimationTree), pero
## al revés en duración: acá el grupo de abajo lleva el clip largo/loop y el de arriba la pose fija.
func _locomotion_charge_composite(base_animation: StringName) -> StringName:
	var composite_name := StringName(String(base_animation) + "_ChargeUpper")
	if _has_animation(composite_name):
		return composite_name
	if not _has_animation(base_animation) or not _has_animation(ground_charge_pose_animation):
		return base_animation
	var library := _animation_player.get_animation_library(&"")
	if library == null:
		return base_animation
	var base_clip := _animation_player.get_animation(base_animation)
	var composite := base_clip.duplicate(true) as Animation
	for i in range(composite.get_track_count() - 1, -1, -1):
		if not _is_ground_charge_lower_body_track(composite.track_get_path(i)):
			composite.remove_track(i)
	_bake_ground_charge_pose(base_clip, composite)
	library.add_animation(composite_name, composite)
	return composite_name

## El último subname del path del track es el hueso ("Skeleton3D:pelvis" → "pelvis").
func _is_ground_charge_lower_body_track(path: NodePath) -> bool:
	if path.get_subname_count() == 0:
		return false
	return ground_charge_lower_body_bones.has(String(path.get_subname(path.get_subname_count() - 1)))

## Instancia ground_charge_pose_animation en un esqueleto temporal (no toca el AnimationPlayer
## real ni su pose en pantalla), la sostiene en ground_charge_pose_time y copia esa pose como
## un único key —constante durante todo el loop de `target`— para cada hueso de arriba que
## `reference` (el clip base) ya anima.
func _bake_ground_charge_pose(reference: Animation, target: Animation) -> void:
	var source_root := SWORD_LAUNCHER_SCENE.instantiate()
	var source_player := _find_animation_player(source_root)
	var source_skeleton := _find_skeleton(source_root)
	if source_player == null or source_skeleton == null \
			or not source_player.has_animation(ground_charge_pose_animation):
		source_root.free()
		return
	source_player.play(ground_charge_pose_animation)
	source_player.seek(ground_charge_pose_time, true)
	for i in reference.get_track_count():
		var path := reference.track_get_path(i)
		if path.get_subname_count() == 0 or _is_ground_charge_lower_body_track(path):
			continue
		var bone_idx := source_skeleton.find_bone(String(path.get_subname(path.get_subname_count() - 1)))
		if bone_idx < 0:
			continue
		var type := reference.track_get_type(i)
		var value: Variant
		match type:
			Animation.TYPE_POSITION_3D:
				value = source_skeleton.get_bone_pose_position(bone_idx)
			Animation.TYPE_ROTATION_3D:
				value = source_skeleton.get_bone_pose_rotation(bone_idx)
			Animation.TYPE_SCALE_3D:
				value = source_skeleton.get_bone_pose_scale(bone_idx)
			_:
				continue
		var t := target.add_track(type)
		target.track_set_path(t, path)
		target.track_insert_key(t, 0.0, value)
	source_root.free()

func _animation_length(animation: StringName) -> float:
	if not _has_animation(animation):
		return 0.0
	return _animation_player.get_animation(animation).length

func _play_loop(animation: StringName, playback_speed := 1.0) -> void:
	if not _has_animation(animation):
		return
	# Se actualiza aun si el clip ya estaba corriendo: el nivel de sprint cambia continuamente.
	_animation_player.speed_scale = playback_speed
	if _animation_player.current_animation == animation and _animation_player.is_playing():
		return
	_animation_player.play(animation, blend_time)

func _play_one_shot(animation: StringName) -> void:
	if not _has_animation(animation):
		return
	_animation_player.speed_scale = 1.0
	_animation_player.play(animation, blend_time)
	_animation_player.seek(0.0, true)

func _has_animation(animation: StringName) -> bool:
	return _animation_player != null and _animation_player.has_animation(animation)

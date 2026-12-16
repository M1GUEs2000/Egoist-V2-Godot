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
## X X X del combo terrestre de la Espada, un solo clip a 30 fps cortado por paso en
## sword_ground_combo.tres: 4-11, 11-20, 20-25 y 25-31 (el tercer press son dos golpes).
const SWORD_GROUND_COMBO_SCENE := preload("res://animaciones/Sword_Ground_Combo.glb")
## Cada fuente WIP con los clips que aporta. Agregar un clip nuevo = una línea acá (y su gemela en
## tools/generate_clip_names.gd, que mantiene copia deliberada).
const CUSTOM_ANIMATION_SOURCES := [
	[SWORD_LAUNCHER_SCENE, [&"Sword_Launcher"]],
	[SWORD_LUNGE_SCENE, [&"Sword_Lunge"]],
	[SWORD_STAB_IDLE_SCENE, [&"Sword_Stab_Idle"]],
	[SWORD_GROUND_COMBO_SCENE, [&"Sword_Ground_Combo"]],
]
## Clips Mixamo del Llucho: un .glb por clip en LLUCHO_ANIMATION_DIR, y el clip se llama igual que el
## archivo. Traen los 76 huesos con el poncho horneado (aprobado), asi que _rest_cloth_bones no los
## toca. Son in-place: el movimiento lo pone el codigo. Solo se listan los que algun estado usa.
const LLUCHO_ANIMATION_DIR := "res://animaciones/llucho/"
## [clip, loop_mode]: el glTF no guarda el loop, se pone al copiarlos. Los During del balanceo no
## cierran en loop: van en ping-pong (ida y vuelta), que no tiene salto.
## Sin cablear todavia: Braced_Hang_Hop_Left/Right (no hay salto lateral en el filo) y
## Climbing_A_Rope (sin asignar).
const LLUCHO_ANIMATIONS := [
	[&"Hanging_Idle", Animation.LOOP_LINEAR],
	[&"Braced_Hang_Shimmy_Left", Animation.LOOP_LINEAR],
	[&"Braced_Hang_Shimmy_Right", Animation.LOOP_LINEAR],
	[&"Fast_Run", Animation.LOOP_LINEAR],
	[&"Falling_Idle", Animation.LOOP_LINEAR],
	[&"WallRun_During", Animation.LOOP_LINEAR],
	[&"Hanging", Animation.LOOP_LINEAR],
	[&"Rope_Climb", Animation.LOOP_LINEAR],
	[&"Running_Forward_Flip", Animation.LOOP_NONE],
	[&"Front_Twist_Flip", Animation.LOOP_NONE],
	[&"Run_To_Flip", Animation.LOOP_NONE],
	[&"Corkscrew_Evade", Animation.LOOP_NONE],
	[&"Quick_Roll_To_Run", Animation.LOOP_NONE],
	[&"Start_Swinging_Adelante_a_Atras_Inicio", Animation.LOOP_NONE],
	[&"Start_Swinging_Izq_a_Der_Inicio", Animation.LOOP_NONE],
	[&"Start_Swinging_Der_a_Izq_Inicio", Animation.LOOP_NONE],
	[&"Start_Swinging_Adelante_a_Atras_During", Animation.LOOP_PINGPONG],
	[&"Start_Swinging_Izq_a_Der_During", Animation.LOOP_PINGPONG],
	[&"Start_Swinging_Der_a_Izq_During", Animation.LOOP_PINGPONG],
]
## Clips del braced en el filo: al importarlos se les acomoda la pelvis (ver
## PlayerTuning.ledge_clip_pelvis_height) para que todos cuelguen a la misma altura.
const LEDGE_CLIPS := [&"Hanging_Idle", &"Braced_Hang_Shimmy_Left", &"Braced_Hang_Shimmy_Right"]
## Balanceo colgado del Brazo: Start_Swinging_<dir>_Inicio una vez y despues <dir>_During.
const SWING_CLIP_FORMAT := "Start_Swinging_%s_%s"
const HAND_ATTACHMENT_PAYLOAD_GROUP := &"hand_attachment_payload"

# Nombres REALES de los .glb importados (verificados con Godot listando get_animation_list):
# la bóveda planeaba sufijos _Loop (Walk_Loop, NinjaJump_Idle_Loop…) que no existen en el
# import. Idle_No_Loop tampoco existe: se usa Idle de UAL1, el mismo del enemigo.
@export var idle_animation: StringName = &"Idle"
@export var walk_animation: StringName = &"Walk"
@export var sprint_animation: StringName = &"Fast_Run"
## Salto desde el suelo (y re-despegues: launcher, rebotes, wall jump).
@export var jump_start_animation: StringName = &"Running_Forward_Flip"
## Lo que se ve en el aire cuando no hay otra animacion aerea activa.
@export var jump_loop_animation: StringName = &"Falling_Idle"
@export var jump_land_animation: StringName = &"NinjaJump_Land"
## Doble salto. Con el stick hacia atras de lo que venias (ver PlayerTuning.run_to_flip_*) sale
## double_jump_back_animation.
@export var double_jump_animation: StringName = &"Front_Twist_Flip"
@export var double_jump_back_animation: StringName = &"Run_To_Flip"
## Dash aereo (el empujon de PlayerDash._air_push).
@export var air_dash_animation: StringName = &"Corkscrew_Evade"
## Cuantas veces seguidas suena el clip del dash aereo en el dash jump.
@export_range(1, 5, 1) var dash_jump_corkscrew_loops := 2
## Colgado de la cuerda del Brazo: quieto y trepando (bajando corre al reves).
@export var arm_hang_animation: StringName = &"Hanging"
@export var arm_climb_animation: StringName = &"Rope_Climb"
## Dando vueltas en el tubo negro (ArmSpinBar): colgado del brazo moviendo las piernas. Es el During
## del balanceo adelante-atras de la cuerda, en loop ida y vuelta.
@export var spin_bar_animation: StringName = &"Start_Swinging_Adelante_a_Atras_During"
@export var slide_start_animation: StringName = &"Slide_Start"
## Ciclo del slide de SUELO.
@export var slide_loop_animation: StringName = &"Sprint"
## Wall slide, puesto contra la pared por wall_slide_tilt_degrees: primero corre (la rampa, mientras la
## pared sostiene) y al empezar la caida entra Slide_Start y despues este loop.
@export var wall_slide_loop_animation: StringName = &"WallRun_During"
@export var wall_slide_fall_animation: StringName = &"Slide"
@export var slide_exit_animation: StringName = &"Slide_Exit"
## Rol al aterrizar rapido (PlayerLandingRoll). Se estira o comprime para durar landing_roll_duration.
@export var roll_animation: StringName = &"Quick_Roll_To_Run"
## Clips de golpe que el maniqui SI reproduce (capa 1). Los demas AttackClip siguen eligiendo solo
## su slash card: los clips viejos de UAL eran placeholder y se apagaron el 2026-10-28. Una
## animacion de combate nueva entra sumando su nombre aca. Mientras suena uno de estos clips la
## espada se queda en la mano (no se presta a la carta).
@export var combat_clips: Array[StringName] = [&"Sword_Ground_Combo"]
## Agarrado al filo y quieto (PlayerArmGrab, LEDGE_HOLD). Corre en loop.
@export var ledge_hang_animation: StringName = &"Hanging_Idle"
## Agarrado al filo recorriendolo (shimmy) hacia la derecha / izquierda del personaje, mirando la
## pared. Corren en loop entero.
@export var ledge_shimmy_right_animation: StringName = &"Braced_Hang_Shimmy_Right"
@export var ledge_shimmy_left_animation: StringName = &"Braced_Hang_Shimmy_Left"
## Velocidad (m/s) a lo largo del filo desde la que se ve el shimmy en vez del cuelgue quieto.
@export var ledge_shimmy_min_speed := 0.05
## Tiempo (s) que tarda el maniqui en girar hasta encarar la pared al agarrarse al filo.
@export_range(0.0, 0.5, 0.01) var ledge_hang_orientation_blend_time := 0.12
## Cuanto baja el maniqui agarrado al filo (m), quieto o en shimmy, para que las manos caigan sobre
## el filo. Solo visual: la capsula sigue en la pose de agarre.
@export var ledge_hang_visual_drop := 0.3
## Cuanto se acerca el maniqui a la pared en el cuelgue QUIETO (m). El shimmy usa el suyo
## (`ArmTuning.ledge_shimmy_visual_wall_offset`). Solo visual, igual que el drop.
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
## Mientras suena un clip de `combat_clips` el arma cuelga de este hueso: el de la espada en el rig
## de Blender (`weapon_r`, hijo de `root`), que el clip trae animado. Asi la hoja sigue exacto lo
## que se animo, sin pasar por el agarre de la mano. Si el esqueleto no lo tiene, queda en la mano.
@export var weapon_bone_name: StringName = &"weapon_r"
## Offset en metros y rotacion en grados (orden YXZ) del arma respecto de `weapon_bone_name`. Salen
## de `animaciones combos.blend`: la espada verde colgada de `weapon_r`.
## OJO al recalcularlos: el `.tscn` escribe cada Transform3D por FILAS de la base (no columnas), y
## el payload lleva debajo BladeMesh + EspadaVerde de `sword.tscn`. Leidos por columnas la hoja sale
## girada (paso el 2026-12-15, mismo error en `hand_attach_rotation_degrees`).
@export var weapon_bone_attach_offset := Vector3.ZERO
@export var weapon_bone_attach_rotation_degrees := Vector3.ZERO
## Con la espada colgando de `weapon_bone_name`, la mano derecha la sigue por IK (ver
## WeaponGripHandIK), como en el rig de Blender. Apagado, entre keys de los giros rapidos la mano se
## despega de la hoja.
@export var weapon_grip_hand_ik := true
## Fundido (s) del IK de la mano al entrar y salir del clip.
@export var weapon_grip_hand_ik_blend_time := 0.06
## Fuera del ataque el arma se guarda en la espalda: hueso del que cuelga mientras tanto.
@export var back_bone_name: StringName = &"clavicle_r"
## Offset en metros de la empuñadura guardada respecto del hueso, en ejes del CUERPO (no del hueso):
## X = izquierda, Y = arriba, Z = adelante. Negativo en Z la saca hacia la espalda.
@export var back_attach_offset := Vector3(0.0, 0.05, -0.15)
## Rotación en grados del arma guardada, en ejes del CUERPO (la hoja apunta por -Z del payload). Se
## convierte a los del hueso con su pose de reposo: los ejes de los huesos UAL no son los del cuerpo.
## El default deja la hoja en diagonal hacia abajo, cruzando la espalda hacia la cadera izquierda.
@export var back_attach_rotation_degrees := Vector3(-60.0, -90.0, 180.0)
## Segundos sin atacar antes de guardar el arma: evita que salte a la espalda entre golpes del combo.
@export_range(0.0, 3.0, 0.05) var back_sheath_delay := 0.4
# Stun: fuera del plan original de la bóveda — espeja al enemigo (EnemyAnimationController):
# tramo del clip y pose final congelada mientras dure el stun.
@export var ground_stun_animation: StringName = &"Zombie_Scratch"
@export var air_stun_animation: StringName = &"Hit_Knockback"
# Los MISMOS tramos que el stun del enemigo (data/enemies/grounded_enemy_animations.tres, slots
# ground_stun y air_stun): Zombie_Scratch en suelo y Hit_Knockback 0.15-0.25 en el aire. No el push.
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
## Distancia, en el clip del wall run, del origen del maniquí al plano de la pared que pisan los pies
## (WallRun_During los apoya a ~0.5 a su izquierda). El Visual se corre para que ese plano caiga en el muro.
@export_range(0.0, 1.0, 0.01) var wall_run_wall_distance := 0.5
## Inclinacion hacia adelante del maniquí en el wall run, en grados: el clip trae el torso tirado
## hacia atras. Gira sobre el eje perpendicular a la pared, asi que los pies no se despegan de ella.
@export_range(-45.0, 45.0, 1.0) var wall_run_lean_degrees := 15.0
## Segundos que tarda en entrar la pose del wall run: la inclinacion y el corrimiento hacia la pared
## crecen de 0 al valor completo en este tiempo, a la par del crossfade del clip. 0 = de golpe.
@export_range(0.0, 0.5, 0.01) var wall_run_enter_blend_time := 0.3
## El wall run pasa al slide cuando la velocidad vertical llega a esta fraccion de la horizontal:
## 1 = cuando se igualan, 0.8 = un 20% antes.
@export_range(0.1, 2.0, 0.05) var wall_run_vertical_ratio := 0.6

## ACTION = una animacion aerea de una vez (doble salto, dash aereo) que manda hasta terminar.
enum AirPhase { NONE, START, LOOP, ACTION }
enum SwingPhase { NONE, START, LOOP }

var _player: Player
var _animation_player: AnimationPlayer
var _visual: Node3D
var _air_phase := AirPhase.NONE
var _air_start_ends_at := -INF
## El clip de una vez que esta sonando en la capa de aire (despegue, doble salto o dash aereo).
var _air_one_shot: StringName
var _was_airborne := false
var _prev_vertical_velocity := 0.0
var _land_until := -INF
var _slide_active := false
## Ya entro el tramo de deslizar (Slide_Start y su loop); contra la pared, antes de eso se corre.
var _slide_falling := false
## El slide activo esta en el wall run; decide si al salir suena Slide_Exit.
var _slide_on_wall := false
## Wall run: el Visual esta corrido y quiza espejado (scale.x = -1); la rotacion se lleva aparte
## porque una Basis espejada no se puede interpolar.
var _wall_run_active := false
var _wall_run_basis := Basis.IDENTITY
var _wall_run_side := 1.0
## 0..1: cuanto de la inclinacion y del corrimiento del wall run ya entro (ver wall_run_enter_blend_time).
var _wall_run_weight := 0.0
## Radio de la capsula del player: con contacto, a esa distancia del centro esta la pared.
var _body_radius := 0.4
## Altura del centro de la capsula sobre los pies: pivote del giro del dash jump.
var _body_center_height := 0.97
## Suena el clip del dash jump y el Visual esta inclinado segun la curva.
var _dash_jump_curve := false
## Vueltas del clip del dash jump que faltan despues de la que esta sonando.
var _dash_jump_loops_left := 0
var _roll_active := false
var _ledge_hang_active := false
## Colgado del Brazo: largo de la cuerda y posicion del frame anterior (de ahi salen trepar y vaiven).
var _arm_hang_active := false
var _arm_rope_previous := 0.0
var _arm_hang_previous_position := Vector3.ZERO
var _swing_phase := SwingPhase.NONE
var _swing_direction := ""
var _swing_loop_starts_at := -INF
var _swing_quiet_since := -INF
## Colgado: el giro con que el maniqui sigue la cuerda (fundido) y el agarre de las manos en mundo, hasta
## donde se dibuja la cuerda. Vector3.INF = no cuelga.
var _rope_tilt := Quaternion.IDENTITY
var _rope_grip := Vector3.INF
## Giro en un ArmSpinBar (ver `_update_spin_visual`): el eje del tubo deducido de la vuelta, la
## posicion del frame anterior respecto del eje y cuanto entro ya el giro del maniqui (0 a 1).
var _spin_active := false
var _spin_axis := Vector3.ZERO
var _spin_previous_radial := Vector3.ZERO
var _spin_entry_weight := 0.0
var _spin_quiet_since := -INF
## Donde esta el Visual en la escena; el cuelgue lo corre y al soltarse vuelve aca.
var _visual_rest_position := Vector3.ZERO
var _ledge_ik: LedgeHangLimbIK
var _rope_grip_ik: RopeGripHandIK
var _weapon_grip_ik: WeaponGripHandIK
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
## Armas cuyo payload esta prestado a su slash card (ver `_lend_payload_to_card`).
var _lent_payloads: Dictionary[WeaponBase, bool] = {}
var _back_attachment: BoneAttachment3D
## Attachment sobre `weapon_bone_name`; null si el esqueleto no tiene ese hueso.
var _weapon_bone_attachment: BoneAttachment3D
## El arma cuelga de `_weapon_bone_attachment` (hay un clip de combate sonando).
var _weapons_on_weapon_bone := false
## El clip de combate en curso trae pista de `weapon_bone_name`. Sin ella el hueso queda en reposo
## (a los pies) y la hoja se iria con el, asi que se queda en la mano.
var _clip_moves_weapon_bone := false
## Pose de reposo del hueso de la espalda en espacio del esqueleto: pasa los knobs de ejes del cuerpo
## a ejes del hueso.
var _back_bone_rest := Basis.IDENTITY
## Último instante (real) en que el Player estaba atacando: de acá sale cuándo se guarda el arma.
var _last_attacking_at := -INF
var _weapons_on_back := false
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
## Arma del golpe que esta sonando (para saber si su cadena sigue viva).
var _clip_weapon: WeaponBase
## El tramo termino pero la cadena espera el siguiente tap: la pose queda en el ultimo frame del
## respiro hasta que llegue el golpe o se cierre la cadena.
var _holding_chain_pose := false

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
	var body_shape := _player.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if body_shape != null and body_shape.shape is CapsuleShape3D:
		_body_radius = (body_shape.shape as CapsuleShape3D).radius
		_body_center_height = body_shape.position.y
	_animation_player = _find_animation_player(_visual)
	if _animation_player == null:
		push_warning("No se encontró AnimationPlayer bajo Visual; el player queda sin animación.")
		set_physics_process(false)
		set_process(false)
		return
	_setup_attack_clip_player()
	_import_ual1_animations()
	_import_custom_animations()
	_import_llucho_animations()
	_apply_cloth_overlays()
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
	# Doble salto y dash aereo tienen clip propio: lo dispara el gasto del recurso, no la velocidad.
	_player.double_jump_changed.connect(_on_double_jump_changed)
	_player.dash_jumped.connect(_on_dash_jumped)
	# Por nodo y no por `_player.arm`: este _ready corre antes que el del Player, y su @onready
	# todavia es null.
	var arm := _player.get_node_or_null("Arm") as PlayerArm
	if arm != null:
		arm.tap_push_fired.connect(_on_tap_push_fired)
	var dash := _player.get_node_or_null("Dash") as PlayerDash
	if dash != null:
		dash.airdash_changed.connect(_on_airdash_changed)
	# Diferido: espera a que los _ready de las armas corran (glow de carga incluido) para
	# que las copias en mano compartan sus materiales ya preparados.
	_setup_hand_attachment.call_deferred()
	_play_loop(idle_animation)

func _on_slots_changed(_slot_x: WeaponBase, _slot_y: WeaponBase) -> void:
	_connect_weapons()
	_attach_missing_weapons()

## Señal hacia arriba: cada arma avisa cuando su hoja recorre la slash card del golpe.
##
## Los clips de combate (`visual_clip_started`) volvieron a conectarse, pero solo suenan los de
## `combat_clips` (las animaciones nuevas de Tutupa). El resto eran placeholder y siguen apagados
## desde el 2026-10-28: ese golpe lo dibuja la carta (ver [[Slash Card]]) y el maniqui sigue en su
## capa de locomocion mientras ataca.
func _connect_weapons() -> void:
	for child in _player.get_children():
		var weapon := child as WeaponBase
		if weapon == null:
			continue
		var clip_started := _on_weapon_clip_started.bind(weapon)
		if not weapon.visual_clip_started.is_connected(clip_started):
			weapon.visual_clip_started.connect(clip_started)
		var lend := _lend_payload_to_card.bind(weapon)
		if not weapon.card_swing_started.is_connected(lend):
			weapon.card_swing_started.connect(lend)
		var reclaim := _reclaim_payload_from_card.bind(weapon)
		if not weapon.card_swing_ended.is_connected(reclaim):
			weapon.card_swing_ended.connect(reclaim)

func _physics_process(delta: float) -> void:
	delta = World.unscaled_delta(delta)  # corre al ritmo del Player: la camara lenta no lo frena
	if _player == null or _animation_player == null:
		return
	_sync_attached_weapons_visibility()
	_sync_weapon_grip_ik()
	_sync_ledge_ik()
	_sync_rope_grip_ik()
	# Antes de cualquier capa: si un stun te bajo del tubo, su capa corta la cadena y el maniqui
	# quedaria girado.
	if _spin_active and _player.arm_grab.spin_focus() == Vector3.INF:
		_end_spin_visual()
	# Stun o dash cancelan el golpe en curso: soltamos el override. El stun tiene capa
	# propia (abajo); el dash no tiene clip en el plan y cae a aire/locomoción.
	if _player.is_stun_pose() or _player.dash.is_dashing:
		# El dash/dodge también rompe la pose congelada: es una acción deliberada del jugador
		# y tiene que devolver el control del maniquí en el acto, sin esperar a que el Mover
		# cierre (aunque el dodge además lo cancele, ver Player._start_dodge).
		end_maintain_animation()
		_release_override()
	if _player.is_stun_pose():
		_update_stun_visual()
		return
	_stop_stun_visual()
	_update_dash_jump_curve()
	# La cadena se cerro sin otro tap: la pose del respiro se suelta sin stop() (el clip ya termino y
	# esta pausado), asi la locomocion de abajo entra con su blend desde esa pose.
	if _holding_chain_pose and not (is_instance_valid(_clip_weapon) and _clip_weapon.is_chain_playing()):
		_holding_chain_pose = false
		_override_active = false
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
	if _update_spin_visual(delta):
		return
	if _update_arm_hang_visual(delta):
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
func _on_weapon_clip_started(attack_clip: AttackClip, weapon: WeaponBase) -> void:
	if attack_clip == null or not attack_clip.clip in combat_clips:
		# Golpe sin animacion propia: si la cadena venia sosteniendo la pose del respiro, se suelta y
		# vuelve la locomocion, como en cualquier otro golpe dibujado solo por la carta.
		if _holding_chain_pose:
			_release_override()
		return
	if not _has_animation(attack_clip.clip):
		push_warning("PlayerAnimationController: el clip de combate '%s' no esta en la libreria."
				% attack_clip.clip)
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
				_lower_body_composite_for(attack_clip.clip, wall_slide_loop_animation, "_WallUpper"))
	elif air_upper_body_blend and not _player.is_on_floor():
		attack_clip = _with_composite_clip(attack_clip,
				_lower_body_composite_for(attack_clip.clip, jump_loop_animation, "_AirUpper"))
	_override_active = true
	_holding_chain_pose = false
	_clip_weapon = weapon
	_last_attack_clip = attack_clip
	_clip_moves_weapon_bone = _animation_moves_bone(attack_clip.clip, weapon_bone_name)
	_attack_clip_player.play_attack_clip(attack_clip)
	_sync_weapons_sheath()  # la hoja pasa a `weapon_bone_name` en este mismo frame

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
	if _wall_run_active:
		_face_wall_run(_player.wall_slide.contact_normal, delta)
	else:
		_face_wall_normal(_player.wall_slide.contact_normal, delta)

## Suelta el clip del golpe y la pose congelada en el acto. La pide el Player cuando un rebote en
## enemigo cancela el ataque en curso.
func cancel_attack_pose() -> void:
	end_maintain_animation()
	_release_override()

func _release_override() -> void:
	_holding_chain_pose = false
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

## Con la cadena todavia viva (la ventana de encadene esperando el siguiente tap) la capa 1 no se
## suelta: AttackClipPlayer ya dejo el clip pausado en el ultimo frame del tramo, que en los combos
## nuevos es el final del respiro. Se suelta en `_physics_process` cuando la cadena se cierra.
func _on_attack_clip_finished() -> void:
	if is_instance_valid(_clip_weapon) and _clip_weapon.is_chain_playing():
		_holding_chain_pose = true
		return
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
	_back_attachment = BoneAttachment3D.new()
	_back_attachment.name = "BackAttachment"
	skeleton.add_child(_back_attachment)
	_back_attachment.bone_name = back_bone_name
	var back_bone := skeleton.find_bone(back_bone_name)
	if back_bone >= 0:
		_back_bone_rest = skeleton.get_bone_global_rest(back_bone).basis.orthonormalized()
	if skeleton.find_bone(weapon_bone_name) >= 0:
		_weapon_bone_attachment = BoneAttachment3D.new()
		_weapon_bone_attachment.name = "WeaponBoneAttachment"
		skeleton.add_child(_weapon_bone_attachment)
		_weapon_bone_attachment.bone_name = weapon_bone_name
		_weapon_grip_ik = WeaponGripHandIK.new()
		_weapon_grip_ik.name = "WeaponGripHandIK"
		skeleton.add_child(_weapon_grip_ik)
	_attach_missing_weapons()

## La mano va adonde el agarre de `hand_r` dejaria la misma hoja que cuelga de `weapon_bone_name`:
## mano = hueso del arma * agarre del hueso * inversa del agarre de la mano.
func _sync_weapon_grip_ik() -> void:
	if _weapon_grip_ik == null:
		return
	_weapon_grip_ik.weapon_bone = weapon_bone_name
	_weapon_grip_ik.blend_time = weapon_grip_hand_ik_blend_time
	_weapon_grip_ik.hand_in_weapon = _attach_transform(weapon_bone_attach_offset,
			weapon_bone_attach_rotation_degrees) 			* _attach_transform(hand_attach_offset, hand_attach_rotation_degrees).affine_inverse()
	_weapon_grip_ik.set_gripping(weapon_grip_hand_ik and _weapons_on_weapon_bone)

static func _attach_transform(offset: Vector3, rotation_degrees: Vector3) -> Transform3D:
	var node_basis := Basis.from_euler(rotation_degrees * (PI / 180.0))
	return Transform3D(node_basis, offset)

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
	if _weapons_on_back:
		_place_payload(payload, true)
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

## La hoja recorre la slash card (CardBlade mueve el `Hand/Pivot` del arma): el payload vuelve al
## Pivot, en la pose de escena, mientras dure. La mano/espalda no lo reclaman mientras este prestado.
func _lend_payload_to_card(weapon: WeaponBase) -> void:
	# Con una animacion de combate sonando la espada la mueve el clip, pegada a la mano.
	if _override_active:
		return
	var payload := _hand_payloads.get(weapon) as Node3D
	var pivot := weapon.get_node_or_null("Hand/Pivot") as Node3D
	if not is_instance_valid(payload) or pivot == null:
		return
	_lent_payloads[weapon] = true
	if payload.get_parent() != pivot:
		payload.reparent(pivot, false)
	payload.transform = Transform3D.IDENTITY

## Diferido: el cierre puede llegar desde una señal de area (un golpe que cancela la rutina) y ahi
## Godot no deja sacar un Area3D del arbol. Si la hoja volvio a la carta en el medio, se queda.
func _reclaim_payload_from_card(weapon: WeaponBase) -> void:
	_lent_payloads.erase(weapon)
	_return_payload.call_deferred(weapon)

func _return_payload(weapon: WeaponBase) -> void:
	if weapon in _lent_payloads:
		return
	var payload := _hand_payloads.get(weapon) as Node3D
	if is_instance_valid(payload):
		_place_payload(payload, _weapons_on_back)

func _on_weapon_tree_exiting(weapon: WeaponBase) -> void:
	var payload := _hand_payloads.get(weapon) as Node3D
	_lent_payloads.erase(weapon)
	_hand_payloads.erase(weapon)
	if is_instance_valid(payload):
		payload.queue_free()

# ---- Freeze de maintain_animation (lo abre y cierra el Mover; ver combat/mover.gd) ----

## Abriria la ventana en la que, al terminar el clip del golpe, el esqueleto se congela en su ultimo
## frame visible mientras dure el recorrido del Mover.
##
## Sin clips de combate no hay pose de golpe que sostener: congelar ahora dejaria al maniqui
## clavado en la pose de locomocion durante todo el recorrido. Vuelve con las animaciones nuevas.
func begin_maintain_animation() -> void:
	pass

## La misma ventana que `begin_maintain_animation`, pero pedida por un gesto sin Mover: al terminar
## el clip del golpe el esqueleto queda congelado en su ultimo frame hasta `end_maintain_animation()`
## (o un dash). La usa el agarre de Atras + X con RT de la Espada para dejar la estocada extendida.
func hold_attack_pose() -> void:
	_maintain_hold = true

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
	_sync_weapons_sheath()

## Atacando (gesto, carga, clip o pose sostenida) el arma va en la mano; pasado
## `back_sheath_delay` sin atacar se muda entera a la espalda. Mueve el payload completo, hitbox
## incluido: fuera de la ventana de daño no monitorea, así que en la espalda no golpea nada.
func _sync_weapons_sheath() -> void:
	if _back_attachment == null:
		return
	if _is_attacking():
		_last_attacking_at = World.real_now()
	var on_back := World.real_now() - _last_attacking_at >= back_sheath_delay
	var on_weapon_bone := _override_active and _clip_moves_weapon_bone \
			and _weapon_bone_attachment != null
	if on_back == _weapons_on_back and on_weapon_bone == _weapons_on_weapon_bone:
		return
	_weapons_on_back = on_back
	_weapons_on_weapon_bone = on_weapon_bone
	for weapon: WeaponBase in _hand_payloads:
		var payload: Node3D = _hand_payloads[weapon]
		if is_instance_valid(payload) and not _lent_payloads.has(weapon):
			_place_payload(payload, on_back)

func _is_attacking() -> bool:
	if _override_active or _maintain_hold or _player.combat.is_charging():
		return true
	for weapon: WeaponBase in _hand_payloads:
		if is_instance_valid(weapon) and weapon.is_gesture_running():
			return true
	return false

## El clip trae pista de posicion del hueso (con el mismo prefijo de ruta que el resto del clip).
func _animation_moves_bone(clip: StringName, bone: StringName) -> bool:
	if not _has_animation(clip):
		return false
	var animation := _animation_player.get_animation(clip)
	if animation.get_track_count() == 0:
		return false
	var prefix := String(animation.track_get_path(0)).get_slice(":", 0)
	return animation.find_track(NodePath(prefix + ":" + bone), Animation.TYPE_POSITION_3D) != -1

func _place_payload(payload: Node3D, on_back: bool) -> void:
	var on_weapon_bone := not on_back and _weapons_on_weapon_bone
	var target := _back_attachment if on_back \
			else _weapon_bone_attachment if on_weapon_bone else _hand_attachment
	if payload.get_parent() != target:
		payload.reparent(target, false)
	if on_weapon_bone:
		payload.position = weapon_bone_attach_offset
		payload.rotation_degrees = weapon_bone_attach_rotation_degrees
		return
	if not on_back:
		payload.position = hand_attach_offset
		payload.rotation_degrees = hand_attach_rotation_degrees
		return
	var to_bone := _back_bone_rest.inverse()
	var body_rotation := Basis.from_euler(back_attach_rotation_degrees * (PI / 180.0))
	payload.transform = Transform3D(to_bone * body_rotation, to_bone * back_attach_offset)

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
		# El wall run es solo el wall slide ejecutado, mientras se corre mas de lo que se cae: la
		# rampa dura decimas de segundo y la caida arranca con casi toda la rapidez lateral, asi que
		# se corta cuando la vertical alcanza esa fraccion de la horizontal (wall_run_vertical_ratio). Pegado sin engancharlo suena el slide.
		var wall_running := false
		if on_wall and _player.wall_slide.is_sliding:
			var vertical := absf(_player.velocity.y)
			var horizontal := Vector2(_player.velocity.x, _player.velocity.z).length()
			wall_running = vertical < horizontal * wall_run_vertical_ratio
		_slide_on_wall = wall_running
		if not _slide_active:
			_slide_active = true
			_slide_exit_until = -INF
			_slide_falling = false
			if not wall_running:
				_start_slide_entry()
		if wall_running:
			_slide_falling = false
			_play_loop(wall_slide_loop_animation, _wall_slide_animation_scale())
		else:
			if not _slide_falling:
				_start_slide_entry()
			elif World.real_now() >= _slide_loop_starts_at \
					or _animation_player.current_animation != slide_start_animation:
				# Entrada terminada — o pisada por un override de arma: sostiene el loop.
				if on_wall:
					_play_loop(wall_slide_fall_animation, _wall_slide_animation_scale())
				else:
					_play_loop(slide_loop_animation)
		if wall_running:
			_face_wall_run(_player.wall_slide.contact_normal, delta)
		elif on_wall:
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
		if _slide_on_wall:
			# Sin Slide_Exit al soltar el wall run: corta directo a locomocion.
			return false
		_slide_exit_until = World.real_now() + _animation_length(slide_exit_animation)
		_play_one_shot(slide_exit_animation)
	if World.real_now() < _slide_exit_until:
		if _player.is_airborne():
			_slide_exit_until = -INF
			return false
		return true
	return false

## Cadencia de los clips de pared: interpola entre `wall_slide_animation_speed_min/max_percent`
## según la rapidez del slide. Pegado sin enganchar (la pose de aviso) no hay rapidez que leer y el
## clip corre al 100%.
func _wall_slide_animation_scale() -> float:
	if not _player.wall_slide.is_sliding:
		return 1.0
	var t := _player.tuning
	return lerpf(t.wall_slide_animation_speed_min_percent, t.wall_slide_animation_speed_max_percent,
			_player.wall_slide.slide_speed_frac) * 0.01

## Fase del clip de wall run, para que la camara marque las pisadas (`CameraRig._update_wall_steps`):
## cuanto del ciclo va corrido, 0..1 (un ciclo = dos pisadas). -1 si no estas corriendo por la pared.
func wall_run_step_phase() -> float:
	if not _slide_active or not _slide_on_wall or _animation_player == null \
			or _animation_player.current_animation != wall_slide_loop_animation:
		return -1.0
	var length := _animation_length(wall_slide_loop_animation)
	if length <= 0.0:
		return -1.0
	return fposmod(_animation_player.current_animation_position, length) / length

func _start_slide_entry() -> void:
	_slide_falling = true
	_slide_loop_starts_at = World.real_now() + _animation_length(slide_start_animation)
	_play_one_shot(slide_start_animation)

## [[Wall Slide y Wall Jump]]: el maniquí rota según la dirección de la pared, no queda
## fijo al forward del player. Solo gira el Visual: el forward de gameplay no se toca.
## El maniquí UAL (estilo Unreal) mira +Z, por eso va con 180° en Y dentro de Visual
## (en player.tscn) — y por eso acá el look_at apunta al REVÉS de lo que se quiere que
## el maniquí encare: face_wall=true → look_at hacia AFUERA de la pared.
func _face_wall_normal(wall_normal: Vector3, delta: float) -> void:
	if _visual == null:
		return
	if _wall_run_active:
		# Viene del wall run: se le saca el corrimiento y el espejo, y el slerp de abajo lo acuesta
		# desde el rumbo que traia.
		_wall_run_active = false
		_visual.global_basis = _wall_run_basis
		_visual.position = _visual_rest_position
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

## Wall run: WallRun_During corre derecho con la pared a su izquierda, asi que no lleva el tilt del
## slide. El maniquí encara el recorrido sobre el muro; si va hacia el otro lado se espeja el Visual
## para que los pies sigan del lado de la pared. El Visual se corre para apoyarlos en ella.
func _face_wall_run(wall_normal: Vector3, delta: float) -> void:
	if _visual == null:
		return
	var normal := Vector3(wall_normal.x, 0.0, wall_normal.z)
	if normal.length_squared() < 0.0001:
		return
	normal = normal.normalized()
	if not _wall_run_active:
		_wall_run_active = true
		_wall_run_weight = 0.0
		_wall_run_basis = _visual.global_basis.orthonormalized()
		# Sin rumbo propio todavia, el lado sale de adonde mira el player.
		_wall_run_side = 1.0 if (-_player.global_basis.z).dot(Vector3.UP.cross(normal)) >= 0.0 else -1.0
	# UP x normal es el rumbo con la pared a la izquierda.
	var along := Vector3.UP.cross(normal)
	var wall_velocity := _player.velocity.slide(normal)
	wall_velocity.y = 0.0
	if wall_velocity.length() >= wall_slide_orientation_min_speed:
		_wall_run_side = 1.0 if wall_velocity.dot(along) >= 0.0 else -1.0
	var target_basis := Basis.looking_at(along * _wall_run_side, Vector3.UP)
	var blend_weight := 1.0
	if wall_slide_orientation_blend_time > 0.0:
		blend_weight = clampf(delta / wall_slide_orientation_blend_time, 0.0, 1.0)
	_wall_run_basis = _wall_run_basis.orthonormalized().slerp(target_basis, blend_weight)
	# Inclinacion y corrimiento entran en rampa: sin esto la pose saltaba de golpe al enganchar.
	if wall_run_enter_blend_time > 0.0:
		_wall_run_weight = move_toward(_wall_run_weight, 1.0, delta / wall_run_enter_blend_time)
	else:
		_wall_run_weight = 1.0
	# El giro de la inclinacion es sobre X, el mismo eje del espejo: conmutan y el orden no importa.
	_visual.global_basis = _wall_run_basis \
			* Basis(Vector3.RIGHT, -deg_to_rad(wall_run_lean_degrees) * _wall_run_weight) \
			* Basis.from_scale(Vector3(_wall_run_side, 1.0, 1.0))
	_visual.global_position = _player.global_transform * _visual_rest_position \
			+ normal * (wall_run_wall_distance - _body_radius) * _wall_run_weight

func _stop_slide_rotation() -> void:
	if _visual == null:
		return
	if _wall_run_active:
		_wall_run_active = false
		_visual.basis = Basis.IDENTITY
		_visual.position = _visual_rest_position
	_visual.rotation = Vector3.ZERO

# ---- Agarrado al filo (LEDGE_HOLD) ----

## [[Ledge Grab]]: cuelgue quieto o shimmy, siempre encarando la pared. Como el wall slide, solo gira
## el Visual: el encare de gameplay no se toca. El shimmy elige su clip segun hacia que lado del
## personaje se recorre el filo.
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
	_play_shimmy(ledge_shimmy_right_animation if goes_right else ledge_shimmy_left_animation,
			_shimmy_animation_scale(shimmy.length()))
	return true

## Cadencia del clip de shimmy: interpola entre `ledge_shimmy_animation_speed_min/max_percent` segun
## la rapidez del recorrido sobre `ledge_traverse_speed` (stick a fondo). Con los dos en 100 corre igual.
func _shimmy_animation_scale(speed: float) -> float:
	var t: ArmTuning = _player.arm.tuning
	var frac := clampf(speed / maxf(t.ledge_traverse_speed, 0.001), 0.0, 1.0)
	return lerpf(t.ledge_shimmy_animation_speed_min_percent,
			t.ledge_shimmy_animation_speed_max_percent, frac) * 0.01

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
	_rope_grip_ik = RopeGripHandIK.new()
	_rope_grip_ik.name = "RopeGripHandIK"
	skeleton.add_child(_rope_grip_ik)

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

## Columpio al filo desde el wall slide: el clip es el del wall slide, sin manos arriba, asi que la
## mano izquierda se cierra sobre la cuerda del Brazo por IK (ver RopeGripHandIK).
func _sync_rope_grip_ik() -> void:
	if _rope_grip_ik == null:
		return
	var t: ArmTuning = _player.arm.tuning
	var grip := Vector3.INF
	if t.ledge_swing_hand_grip_enabled and not _override_active and not _player.is_stunned():
		grip = _player.arm_grab.ledge_swing_grip_point(t.ledge_swing_hand_grip_distance)
	if grip == Vector3.INF:
		_rope_grip_ik.clear_target()
		return
	_rope_grip_ik.set_target(grip)

## Baja el maniqui y, en el cuelgue quieto, lo acerca a la pared. El acercamiento entra y sale con
## ledge_hang_orientation_blend_time, para que pasar de quieto a shimmy no lo haga saltar.
func _place_ledge_hang_visual(inward: Vector3, idle: bool, delta: float) -> void:
	# inward viene en mundo; el Visual se corre en ejes del Player.
	var toward_wall := _player.global_basis.orthonormalized().inverse() * inward
	var target := _visual_rest_position + Vector3.DOWN * ledge_hang_visual_drop
	var wall_offset := ledge_hang_visual_wall_offset if idle \
			else _player.arm.tuning.ledge_shimmy_visual_wall_offset
	target += toward_wall * wall_offset
	var blend_weight := 1.0
	if ledge_hang_orientation_blend_time > 0.0:
		blend_weight = clampf(delta / ledge_hang_orientation_blend_time, 0.0, 1.0)
	_visual.position = _visual.position.lerp(target, blend_weight)

## Cambiar de lado salta al mismo segundo del otro clip, asi el paso no vuelve a empezar.
func _play_shimmy(clip: StringName, speed_scale: float) -> void:
	if not _has_animation(clip):
		return
	_animation_player.speed_scale = speed_scale
	var current := _animation_player.current_animation
	if current == clip and _animation_player.is_playing():
		return
	var from_shimmy := current == ledge_shimmy_right_animation \
			or current == ledge_shimmy_left_animation
	var start := _animation_player.current_animation_position if from_shimmy else 0.0
	_animation_player.play(clip, blend_time)
	_animation_player.seek(start, true)

# ---- Vueltas en el tubo negro (ArmSpinBar) ----

## Dando vueltas en un ArmSpinBar: colgado del brazo estirado moviendo las piernas
## (`spin_bar_animation`; quieto abajo, `arm_hang_animation`) y el maniqui girado ALREDEDOR DEL EJE del tubo, manos hacia el eje y pies hacia afuera,
## asi rota con la vuelta como un gimnasta. Solo gira el Visual: la capsula orbita como la mueve
## PlayerArmGrab. Al engancharse el giro entra en `hang_rope_align_blend_time`; despues sigue la vuelta
## sin retraso (a 700 grados por segundo cualquier suavizado lo dejaria atrasado).
##
## El eje sale de la vuelta misma (el centro y como se mueve el cuerpo alrededor), asi no hace falta
## leer la pieza.
func _update_spin_visual(delta: float) -> bool:
	var center: Vector3 = _player.arm_grab.spin_focus()
	if center == Vector3.INF:
		if _spin_active:
			_end_spin_visual()
		return false
	var position := _player.global_position
	var radial := position - center
	if not _spin_active:
		_spin_active = true
		_slide_active = false
		_stop_slide_rotation()
		_spin_axis = Vector3.ZERO
		_spin_previous_radial = radial
		_spin_entry_weight = 0.0
		_spin_quiet_since = -INF
	# Girando, las piernas acompañan: el balanceo adelante-atras (el giro es en el plano que encaras).
	# Recien quieto colgando abajo, pasado `hang_swing_settle_time`, vuelve al cuelgue quieto.
	var now := World.real_now()
	var speed := (radial - _spin_previous_radial).length() / maxf(delta, 0.0001)
	if speed >= _player.tuning.hang_swing_min_speed or _spin_quiet_since == -INF:
		_spin_quiet_since = now
	if now - _spin_quiet_since < _player.tuning.hang_swing_settle_time:
		_play_loop(spin_bar_animation)
	else:
		_play_loop(arm_hang_animation)
	_update_spin_axis(radial)
	_spin_previous_radial = radial
	var target := Quaternion.IDENTITY
	if _spin_axis != Vector3.ZERO and radial.length_squared() > 0.0001:
		var down_in_plane := Vector3.DOWN - _spin_axis * Vector3.DOWN.dot(_spin_axis)
		if down_in_plane.length_squared() > 0.0001:
			var angle := down_in_plane.normalized().signed_angle_to(radial.normalized(), _spin_axis)
			target = Quaternion(_spin_axis, angle)
	var blend := _player.tuning.hang_rope_align_blend_time
	_spin_entry_weight = 1.0 if blend <= 0.0 else minf(1.0, _spin_entry_weight + delta / blend)
	var tilt := Quaternion.IDENTITY.slerp(target, _spin_entry_weight)
	var rest := _player.global_transform * Transform3D(Basis.from_scale(_visual.scale), _visual_rest_position)
	_visual.global_transform = Transform3D(Basis(tilt), position) \
			* Transform3D(Basis.IDENTITY, -position) * rest
	return true

## Suelta el giro del tubo: el Visual vuelve derecho a su lugar y la capa de aire arranca de cero.
func _end_spin_visual() -> void:
	_spin_active = false
	_stop_slide_rotation()
	_visual.position = _visual_rest_position
	_was_airborne = false
	_air_phase = AirPhase.NONE

## El eje del tubo, sin signo fijo pero estable: el plano de la vuelta lo dan dos posiciones
## seguidas; quieto (colgando abajo) se conserva el ultimo. Antes del primer movimiento se aproxima
## con abajo x radial, que en un tubo horizontal ya es el eje. El signo se mantiene de frame a frame
## para que el angulo no salte 180 grados al pasar por arriba o por abajo.
func _update_spin_axis(radial: Vector3) -> void:
	var candidate := _spin_previous_radial.cross(radial)
	if candidate.length_squared() < 0.000001:
		if _spin_axis != Vector3.ZERO:
			return
		candidate = Vector3.DOWN.cross(radial)
		if candidate.length_squared() < 0.0001:
			return
	candidate = candidate.normalized()
	if _spin_axis != Vector3.ZERO and candidate.dot(_spin_axis) < 0.0:
		candidate = -candidate
	_spin_axis = candidate

# ---- Colgado del Brazo (HANG y LEDGE_ROPE) ----

## Quieto (Hanging), trepando la cuerda (Rope_Climb, al reves si se baja) o balanceandose
## (Start_Swinging_<dir>_Inicio y despues su During). Trepar le gana al balanceo.
func _update_arm_hang_visual(delta: float) -> bool:
	# El columpio al filo NO cuelga: sigue viendose el wall slide (lo toma _update_slide_visual).
	# Llevado por la Helping Hand hold tambien es colgar de la cuerda del Brazo (la de la bola), salvo
	# que vaya pegado a una pared: ahi la mano no corta el wall slide y se sigue viendo el slide.
	var held_by_hand := _player.holder != null and not _player.wall_slide.can_attach
	var hanging: bool = _player.arm_grab.is_hanging_from_arm() or held_by_hand
	var position := _player.global_position
	if not hanging:
		if _arm_hang_active:
			_arm_hang_active = false
			_rope_grip = Vector3.INF
			_stop_slide_rotation()
			_visual.position = _visual_rest_position
			_swing_phase = SwingPhase.NONE
			_was_airborne = false
			_air_phase = AirPhase.NONE
		return false
	var rope: float = _player.arm_grab.arm_rope_length()
	if not _arm_hang_active:
		_arm_hang_active = true
		_slide_active = false
		_stop_slide_rotation()
		_arm_rope_previous = rope
		_arm_hang_previous_position = position
		_swing_phase = SwingPhase.NONE
		_rope_tilt = Quaternion.IDENTITY
	_align_to_rope(delta)
	var safe_delta := maxf(delta, 0.0001)
	var climb_rate: float = (rope - _arm_rope_previous) / safe_delta
	# El vaiven es el movimiento horizontal propio: lo que viaja el punto no cuenta.
	var swing := (position - _arm_hang_previous_position) / safe_delta \
			- _player.arm_grab.hang_travel_velocity()
	swing.y = 0.0
	_arm_rope_previous = rope
	_arm_hang_previous_position = position
	var tuning := _player.tuning
	if absf(climb_rate) >= tuning.hang_climb_min_speed:
		_swing_phase = SwingPhase.NONE
		# La cuerda se acorta al subir: subiendo el clip va para adelante, bajando para atras.
		_play_loop(arm_climb_animation, 1.0 if climb_rate < 0.0 else -1.0)
		return true
	var now := World.real_now()
	if swing.length() >= tuning.hang_swing_min_speed:
		_swing_quiet_since = now
		if _swing_phase == SwingPhase.NONE:
			_start_swing(swing)
	elif _swing_phase != SwingPhase.NONE and now - _swing_quiet_since >= tuning.hang_swing_settle_time:
		_swing_phase = SwingPhase.NONE
	match _swing_phase:
		SwingPhase.START:
			if now >= _swing_loop_starts_at:
				_swing_phase = SwingPhase.LOOP
				_play_loop(StringName(SWING_CLIP_FORMAT % [_swing_direction, "During"]))
		SwingPhase.LOOP:
			_play_loop(StringName(SWING_CLIP_FORMAT % [_swing_direction, "During"]))
		SwingPhase.NONE:
			_play_loop(arm_hang_animation)
	return true

## Colgado, el cuerpo sigue la RECTA de la cuerda y la cuerda llega a las MANOS: el maniqui gira
## alrededor del agarre hasta que pivote -> manos -> pies quede en linea. Solo gira el Visual: la
## capsula cuelga como la resuelve PlayerArmGrab. Las manos se leen en ejes del Visual, asi el calculo
## no depende de cuanto estaba girado el frame anterior.
func _align_to_rope(delta: float) -> void:
	_rope_grip = Vector3.INF
	var skeleton := _find_skeleton(_visual)
	var pivot: Vector3 = _player.arm_grab.hang_rope_pivot()
	if skeleton == null or pivot == Vector3.INF:
		return
	var hand_l := skeleton.find_bone(&"hand_l")
	var hand_r := skeleton.find_bone(&"hand_r")
	if hand_l < 0 or hand_r < 0:
		return
	var hands := (skeleton.get_bone_global_pose(hand_l).origin
			+ skeleton.get_bone_global_pose(hand_r).origin) * 0.5
	var grip_local := _visual.global_transform.affine_inverse() * (skeleton.global_transform * hands)
	var rest := _player.global_transform * Transform3D(Basis.from_scale(_visual.scale), _visual_rest_position)
	var grip := rest * grip_local
	var rope := grip - pivot
	# Con las manos pegadas al pivote (o por encima, cuerda floja) la direccion no dice nada: derecho.
	var target := Quaternion.IDENTITY
	if rope.length() > 0.2 and rope.y < 0.0:
		target = Quaternion(Vector3.DOWN, rope.normalized())
	var blend_weight := 1.0
	if _player.tuning.hang_rope_align_blend_time > 0.0:
		blend_weight = clampf(delta / _player.tuning.hang_rope_align_blend_time, 0.0, 1.0)
	_rope_tilt = _rope_tilt.slerp(target, blend_weight)
	_visual.global_transform = Transform3D(Basis(_rope_tilt), grip) \
			* Transform3D(Basis.IDENTITY, -grip) * rest
	_rope_grip = grip

## Hasta donde se dibuja la cuerda colgado: el agarre de las manos, o Vector3.INF si no cuelga.
func rope_grip() -> Vector3:
	return _rope_grip

## Elige el clip por hacia donde arranca el vaiven respecto del frente del personaje.
func _start_swing(swing: Vector3) -> void:
	var forward := _player.forward()
	var right := forward.cross(Vector3.UP)
	var along := swing.dot(forward)
	var side := swing.dot(right)
	if absf(along) >= absf(side):
		_swing_direction = "Adelante_a_Atras"
	else:
		_swing_direction = "Izq_a_Der" if side > 0.0 else "Der_a_Izq"
	var start := StringName(SWING_CLIP_FORMAT % [_swing_direction, "Inicio"])
	_swing_phase = SwingPhase.START
	_swing_loop_starts_at = World.real_now() + _animation_length(start)
	_play_one_shot(start)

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
		elif _air_phase == AirPhase.START or _air_phase == AirPhase.ACTION:
			# El despegue (o el doble salto / dash aereo) terminó — o un override de arma lo pisó:
			# pasa al loop sostenido. Mientras dura no se re-dispara el despegue.
			if World.real_now() >= _air_start_ends_at \
					or _animation_player.current_animation != _air_one_shot:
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
	_start_air_one_shot(jump_start_animation, AirPhase.START)

func _start_air_one_shot(clip: StringName, phase: AirPhase) -> void:
	_air_phase = phase
	_air_one_shot = clip
	_air_start_ends_at = World.real_now() + _animation_length(clip)
	_play_one_shot(clip)

## Gastar el doble salto. Llega ANTES del impulso (Player._on_jump), asi que la velocidad todavia es
## la que se traia: si venias hacia adelante y el stick apunta para atras, sale Run_To_Flip.
func _on_double_jump_changed(available: bool) -> void:
	if available or not _air_layer_free():
		return
	var flat := Vector3(_player.velocity.x, 0.0, _player.velocity.z)
	var stick := _player.locomotion.camera_relative(_player.locomotion.read_move_input())
	var back: bool = flat.length() >= _player.tuning.run_to_flip_min_speed \
			and stick.length_squared() > 0.0001 \
			and stick.normalized().dot(flat.normalized()) <= _player.tuning.run_to_flip_back_dot
	_start_air_one_shot(double_jump_back_animation if back else double_jump_animation, AirPhase.ACTION)
	_was_airborne = true

func _on_airdash_changed(available: bool) -> void:
	if available or not _air_layer_free():
		return
	_end_dash_jump_curve()
	_start_air_one_shot(air_dash_animation, AirPhase.ACTION)
	_was_airborne = true

## El dash jump sale con el clip del dash aereo en vez del despegue. Llega en el frame del salto, con
## el piso todavia debajo: por eso no pasa por `_air_layer_free`, que pide estar en el aire.
func _on_dash_jumped() -> void:
	if _override_active or _maintain_hold or _player.is_stunned() \
			or _ledge_hang_active or _arm_hang_active:
		return
	_start_air_one_shot(air_dash_animation, AirPhase.ACTION)
	_was_airborne = true
	_dash_jump_curve = true
	_dash_jump_loops_left = dash_jump_corkscrew_loops - 1

## El jalon del tap de empujon sale con el clip del dash aereo (Corkscrew_Evade). Como el dash jump,
## puede salir desde el piso: no pasa por `_air_layer_free`.
func _on_tap_push_fired() -> void:
	if _override_active or _maintain_hold or _player.is_stunned() \
			or _ledge_hang_active or _arm_hang_active:
		return
	_end_dash_jump_curve()
	_start_air_one_shot(air_dash_animation, AirPhase.ACTION)
	_was_airborne = true

## Mientras suena el clip del dash jump el cuerpo apunta segun la curva: sube mirando hacia arriba y
## baja mirando hacia abajo. Gira sobre el centro de la capsula, no sobre los pies. Cuando el clip
## termina, lo pisa otra capa o se aterriza, el maniquí vuelve derecho.
func _update_dash_jump_curve() -> void:
	if not _dash_jump_curve:
		return
	# Termino una vuelta del clip y quedan mas: arranca de nuevo antes de que la capa de aire pase al loop.
	# La vuelta termino si el clip se vacio (el AnimationPlayer puede cerrarlo un frame antes que el
	# reloj real) o si sigue puesto y ya paso su largo. Si otro clip lo piso (un golpe), no se lo pisa.
	var current := _animation_player.current_animation
	var loop_done := current.is_empty() \
			or (current == air_dash_animation and World.real_now() >= _air_start_ends_at)
	if _dash_jump_loops_left > 0 and _air_phase == AirPhase.ACTION and _player.is_airborne() \
			and not _override_active and not _maintain_hold and loop_done:
		_dash_jump_loops_left -= 1
		_start_air_one_shot(air_dash_animation, AirPhase.ACTION)
	if not _player.is_airborne() or _air_phase != AirPhase.ACTION \
			or _animation_player.current_animation != air_dash_animation \
			or _override_active or _ledge_hang_active or _arm_hang_active or _slide_active:
		_end_dash_jump_curve()
		return
	var pitch := atan2(_player.velocity.y, _horizontal_speed())
	var tilt := Basis(Vector3.RIGHT, pitch)
	var pivot := _visual_rest_position + Vector3.UP * _body_center_height
	_visual.transform = Transform3D(tilt, tilt * (_visual_rest_position - pivot) + pivot)

func _end_dash_jump_curve() -> void:
	if not _dash_jump_curve:
		return
	_dash_jump_curve = false
	_visual.transform = Transform3D(Basis.IDENTITY, _visual_rest_position)
## Las animaciones aereas de una vez solo arrancan si ninguna capa de arriba es duena de la pose.
func _air_layer_free() -> bool:
	return not _override_active and not _maintain_hold and not _player.is_stunned() \
			and not _ledge_hang_active and not _arm_hang_active and not _slide_active \
			and not _player.is_on_floor()

# ---- Capa 4: locomoción ----

func _update_locomotion_animation() -> void:
	var speed := _horizontal_speed()
	# Fast_Run ajusta su cadencia base y conserva el multiplicador de sprint.
	var playback_speed := _player.sprint_scale(PlayerSprint.MOVE_SPEED)
	if speed >= sprint_speed_threshold:
		var run_scale := _player.tuning.run_animation_speed_percent / 100.0
		_play_loop(sprint_animation, playback_speed * run_scale)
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

## Clips Mixamo del Llucho (ver LLUCHO_ANIMATIONS): mismo mecanismo de copia, un .glb por clip.
func _import_llucho_animations() -> void:
	var library := _animation_player.get_animation_library(&"")
	if library == null:
		return
	for entry: Array in LLUCHO_ANIMATIONS:
		var animation_name: StringName = entry[0]
		if _has_animation(animation_name):
			push_warning("Clip Llucho %s ya existe en la libreria; se saltea." % animation_name)
			continue
		var scene := load(LLUCHO_ANIMATION_DIR + String(animation_name) + ".glb") as PackedScene
		if scene == null:
			continue
		var source_root := scene.instantiate()
		var source_player := _find_animation_player(source_root)
		if source_player != null and source_player.has_animation(animation_name):
			var animation := source_player.get_animation(animation_name).duplicate(true) as Animation
			animation.loop_mode = entry[1]
			if animation_name in LEDGE_CLIPS:
				_align_ledge_clip_pelvis(animation)
			library.add_animation(animation_name, animation)
		source_root.free()

## Corre toda la pista de la pelvis para que su frame 0 quede en ledge_clip_pelvis_height /
## _forward: Mixamo trae cada clip del braced a otra altura (el shimmy 0.43 m mas arriba que el
## idle), y sin esto el cuerpo quedaba sobre el filo y el IK doblaba los brazos al reves.
func _align_ledge_clip_pelvis(animation: Animation) -> void:
	if animation.get_track_count() == 0 or _player.tuning == null:
		return
	var prefix := String(animation.track_get_path(0)).get_slice(":", 0)
	var track := animation.find_track(NodePath(prefix + ":pelvis"), Animation.TYPE_POSITION_3D)
	if track == -1 or animation.track_get_key_count(track) == 0:
		return
	# La pelvis vive en el espacio del hueso root, que Mixamo trae girado -90 en X (su Z es el arriba):
	# la altura y el adelante se miden en el espacio del clip y el corrimiento se pasa de vuelta a local.
	var root_basis := Basis.IDENTITY
	var root_track := animation.find_track(NodePath(prefix + ":root"), Animation.TYPE_ROTATION_3D)
	if root_track != -1 and animation.track_get_key_count(root_track) > 0:
		root_basis = Basis(animation.track_get_key_value(root_track, 0) as Quaternion)
	var first: Vector3 = root_basis * (animation.track_get_key_value(track, 0) as Vector3)
	var shift := root_basis.inverse() * Vector3(0.0, _player.tuning.ledge_clip_pelvis_height - first.y,
			_player.tuning.ledge_clip_pelvis_forward - first.z)
	for k in animation.track_get_key_count(track):
		animation.track_set_key_value(track, k, animation.track_get_key_value(track, k) + shift)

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

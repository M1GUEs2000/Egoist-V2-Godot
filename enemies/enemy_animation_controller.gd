@tool
extends Node
## Traduce el estado ya decidido por GroundedEnemy a los clips del maniqui UAL.
## No mueve al CharacterBody ni abre hitboxes: esas responsabilidades siguen en locomocion y ataques.
##
## Que tramo se ve en cada estado es DATO: `animation_set` (EnemyAnimationSet), un AnimationSegment
## por estado. Este nodo solo decide CUANDO entra cada uno y si corre en loop o sostiene la pose.
##
## Golpes de MeleeAttack: mismo patron que PlayerAnimationController. MeleeAttack (AttackGlue) avisa
## por senal que tramo de clip corresponde a cada paso de su AttackSequence (visual_clip_started/
## visual_clip_ended); un AttackClipPlayer propio lo reproduce sobre el maniqui. El payload real
## (mesh + BladeHitbox, tag hand_attachment_payload) se reparenta UNA vez al hueso de la mano: lo
## que se ve es lo que golpea, igual que el Player. Hand/Pivot queda vacio como puente (el tween
## procedural de MeleeAttack sigue corriendo sobre el, pero ya no mueve nada visible ni el hitbox).
##
## Es @tool SOLO por el preview del inspector (grupo "Preview en el editor"): en el editor no corre
## nada del gameplay. El preview monta un AnimationPlayer temporal sin owner (no se guarda en la
## escena) y devuelve el esqueleto a su pose al parar o al guardar.

const UAL1_SCENE := preload("res://assets/animations/Universal Animation Library[Standard]/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb")
const UAL1_ANIMATIONS := [&"Idle", &"Walk", &"Jog_Fwd", &"Sprint", &"Roll", &"Death01"]
# Sword_Launcher no vive en UAL1/UAL2: es un clip WIP (ver PlayerAnimationController,
# CUSTOM_ANIMATION_SOURCES) que hay que copiar igual a la libreria del enemigo para que el
# launcher del combo tenga clip real.
const SWORD_LAUNCHER_SCENE := preload("res://animaciones/Sword_LauncherV1.glb")
const CUSTOM_ANIMATIONS := [&"Sword_Launcher"]
const HAND_ATTACHMENT_PAYLOAD_GROUP := &"hand_attachment_payload"
## Estados que corren en loop; el resto corre una vez y sostiene la pose final.
const LOOP_SLOTS := [&"idle", &"roam", &"chase", &"flee", &"evade", &"defend"]
const PREVIEW_LIBRARY := &"preview_extra"
## Estados que en juego se ven con el cuerpo acostado (EnemyBase.lie_angle): el preview los acuesta
## igual para que se vea la pose real del vuelo, no el clip parado.
const LYING_SLOTS := [&"air_stun", &"push"]

## Tramo de animacion de cada estado del enemigo.
@export var animation_set: EnemyAnimationSet = preload("res://data/enemies/grounded_enemy_animations.tres")
@export var moving_speed_threshold := 0.15
## Deja respirar la pose inicial del primer golpe del combo antes de congelarla durante el windup
## real del melee (opening_windup en try_attack).
@export_range(0.0, 0.5, 0.01) var windup_preview_time := 0.10
## Hueso del esqueleto UAL del que cuelgan el arma visible y su hitbox. Mismo campo que
## PlayerAnimationController.
@export var hand_bone_name: StringName = &"hand_r"
## Offset local en metros del arma completa respecto del hueso de la mano.
@export var hand_attach_offset := Vector3.ZERO
## Los 180° en Y compensan el giro del maniqui: el arma orbital apunta a -Z (forward de Godot) pero
## el payload cuelga del hueso, dentro del UAL2_Standard ya rotado 180°.
@export var hand_attach_rotation_degrees := Vector3(0.0, 180.0, 0.0)
## Hueso que se mantiene centrado sobre la capsula del cuerpo. Los clips que desplazan la cadera
## (Hit_Knockback, Death01, Roll...) corren al maniqui fuera de la colision y el Hurtbox; cada frame
## se cancela ese corrimiento en el plano del modelo. La altura solo se centra EN EL AIRE: acostado,
## la altura del modelo es el largo de la capsula y el clip lo corria hacia los pies; en el piso se
## respeta, para que agacharse o caer muerto sigan tocando el suelo. Vacio = sin centrado.
@export var center_bone_name: StringName = &"pelvis"
## Hueso del final del torso. Con el cuerpo acostado, el eje cadera -> este hueso se alinea con la
## capsula, asi el maniqui queda horizontal aunque el clip lo incline. Vacio = sin alinear.
@export var spine_end_bone_name: StringName = &"neck_01"

@export_group("Preview en el editor")
## Que reproducir: un estado del `animation_set` o un paso de golpe del MeleeAttack. Lo que se
## cambie en el .tres se ve al volver a apretar Play.
@export var preview_target := ""
## Acuesta al maniqui como en el juego (lie_angle del enemigo) en los estados que se ven en el aire:
## air_stun y push. Apagado, se ven parados.
@export var preview_lying := true
## Reproduce el tramo elegido en loop sobre el maniqui del viewport.
@export_tool_button("Play", "Play") var preview_play_button: Callable = _preview_play
## Para el preview y devuelve el maniqui a su pose.
@export_tool_button("Stop", "Stop") var preview_stop_button: Callable = _preview_stop

var _enemy: GroundedEnemy
var _animation_player: AnimationPlayer
var _was_attacking := false
var _death_started := false
var _attack_preview_ends_at := -INF
var _attack_telegraph_frozen := false
var _stun_visual_active := false
var _getup_animation_active := false
var _getup_animation_ends_at := -INF
var _attack_clip_player: AttackClipPlayer
## True mientras un AttackClip real de MeleeAttack manda el maniqui (capa de prioridad maxima
## junto al stun). Distinto del telegrafo de windup, que solo sostiene la pose inicial.
var _override_active := false
var _hand_attachment: BoneAttachment3D
var _hand_payloads: Dictionary[MeleeAttack, Node3D] = {}

# Centrado del maniqui (ver center_bone_name).
var _center_skeleton: Skeleton3D
var _center_model: Node3D
var _center_bone := -1
var _center_rest := Vector3.ZERO
var _center_model_rest := Vector3.ZERO
var _center_model_rest_basis := Basis.IDENTITY
## Del esqueleto al modelo, por transforms LOCALES: constante, porque el centrado solo toca al
## modelo. Con global_transform se leia un frame atrasado dentro de skeleton_updated y la
## correccion del torso se quedaba a mitad de camino.
var _skeleton_in_model := Transform3D.IDENTITY
## Hueso del pecho/cuello: con la cadera da el eje del torso que se alinea con la capsula acostada.
var _spine_end_bone := -1
## El preview no tiene enemigo vivo que diga si esta en el aire: lo decide la entrada elegida.
var _preview_center_vertical := false

# Tramo de estado en curso (null mientras manda un golpe o el telegrafo).
var _segment: AnimationSegment
var _segment_loops := false
var _segment_start := 0.0
var _segment_end := 0.0
var _segment_held := false

# Preview del editor.
var _preview_player: AnimationPlayer
var _preview_skeleton: Skeleton3D
## Pose de cada hueso antes del preview: [position, rotation, scale] por hueso, sin pasar por Basis
## (reconstruir el quaternion desde una Basis escalada no devuelve exactamente el mismo).
var _preview_poses: Array[Array] = []
var _preview_start := 0.0
var _preview_end := 0.0
var _preview_backwards := false
var _preview_animation: StringName
var _preview_speed := 1.0
var _preview_visual: Node3D
var _preview_visual_rest := Transform3D.IDENTITY

func _ready() -> void:
	set_process(false)
	if Engine.is_editor_hint():
		set_physics_process(false)
		return
	_enemy = get_parent() as GroundedEnemy
	if _enemy == null:
		push_warning("EnemyAnimationController necesita ser hijo de GroundedEnemy.")
		set_physics_process(false)
		return
	_animation_player = _find_animation_player(_enemy)
	if _animation_player == null:
		push_warning("No se encontro AnimationPlayer bajo Visual; se conserva el enemigo sin animacion.")
		set_physics_process(false)
		return
	if animation_set == null:
		push_warning("EnemyAnimationController sin animation_set: el enemigo queda sin animaciones de estado.")
	_import_ual1_animations(_animation_player.get_animation_library(&""))
	_import_custom_animations(_animation_player.get_animation_library(&""))
	_setup_attack_clip_player()
	var health := _enemy.get_node_or_null("Health") as Health
	if health != null and not health.died.is_connected(_on_enemy_died):
		health.died.connect(_on_enemy_died)
	if not _enemy.stun_started.is_connected(_on_stun_started):
		_enemy.stun_started.connect(_on_stun_started)
	if not _enemy.push_started.is_connected(_on_push_started):
		_enemy.push_started.connect(_on_push_started)
	if not _enemy.ragdoll_recovered.is_connected(_on_ragdoll_recovered):
		_enemy.ragdoll_recovered.connect(_on_ragdoll_recovered)
	_connect_melee_attacks()
	# Diferido: espera a que los _ready de MeleeAttack corran antes de mover su payload real.
	_setup_hand_attachment.call_deferred()
	_play_slot(&"idle")

func _notification(what: int) -> void:
	# Guardar con el preview andando escribiria la pose animada del esqueleto en la escena.
	if what == NOTIFICATION_EDITOR_PRE_SAVE or what == NOTIFICATION_EXIT_TREE:
		_preview_stop()

func _validate_property(property: Dictionary) -> void:
	if property.name != "preview_target":
		return
	# Solo inspector: es un selector del editor, no tuning, y no tiene que ensuciar el .tscn.
	property.usage = PROPERTY_USAGE_EDITOR
	if not Engine.is_editor_hint():
		return
	var labels := PackedStringArray()
	for entry in _preview_entries():
		labels.append(String(entry.label).replace(",", " "))
	property.hint = PROPERTY_HINT_ENUM_SUGGESTION
	property.hint_string = ",".join(labels)

func _setup_attack_clip_player() -> void:
	_attack_clip_player = AttackClipPlayer.new()
	_attack_clip_player.name = "AttackClipPlayer"
	add_child(_attack_clip_player)
	_attack_clip_player._bind_animation_player(_animation_player)
	_attack_clip_player.clip_finished.connect(_on_attack_clip_finished)

# ---- Arma en mano (BoneAttachment3D sobre el hueso de la mano, real: no una copia) ----

func _setup_hand_attachment() -> void:
	var skeleton := _find_skeleton(_enemy.get_node_or_null("Visual"))
	if skeleton == null:
		push_warning("Sin Skeleton3D bajo Visual: el arma no se adjunta a la mano.")
		return
	_hand_attachment = BoneAttachment3D.new()
	_hand_attachment.name = "HandAttachment"
	skeleton.add_child(_hand_attachment)
	_hand_attachment.bone_name = hand_bone_name
	_attach_missing_melee_attacks()
	_setup_centering(skeleton)

## Engancha el centrado al final de cada actualizacion del esqueleto, despues de que el
## AnimationPlayer escribio la pose del frame.
func _setup_centering(skeleton: Skeleton3D) -> void:
	if center_bone_name == &"":
		return
	_center_bone = skeleton.find_bone(center_bone_name)
	if _center_bone < 0:
		push_warning("Hueso '%s' no existe: el maniqui no se centra." % center_bone_name)
		return
	_center_skeleton = skeleton
	_center_model = _model_root(skeleton)
	_center_model_rest = _center_model.position
	_center_model_rest_basis = _center_model.basis
	_skeleton_in_model = Transform3D.IDENTITY
	var node: Node = skeleton
	while node != _center_model and node is Node3D:
		_skeleton_in_model = (node as Node3D).transform * _skeleton_in_model
		node = node.get_parent()
	_spine_end_bone = skeleton.find_bone(spine_end_bone_name)
	_center_rest = _bone_in_model(skeleton.get_bone_global_rest(_center_bone).origin)
	if not skeleton.skeleton_updated.is_connected(_recenter_model):
		skeleton.skeleton_updated.connect(_recenter_model)

## Corre el modelo (el UAL2_Standard, hijo del Visual) para que el hueso de centrado quede en el
## X/Z de su pose de reposo. El corrimiento se mide en espacio del modelo, asi vale igual parado
## que acostado: el Visual gira con todo adentro.
func _recenter_model() -> void:
	if _center_model == null or _center_bone < 0:
		return
	var pelvis := _bone_in_model(_center_skeleton.get_bone_global_pose(_center_bone).origin)
	var lying := (1.0 if _preview_center_vertical else 0.0) if Engine.is_editor_hint() 			else _lying_weight()
	# Acostado, el torso del clip se alinea con el eje de la capsula (el "arriba" del modelo, que
	# el Visual ya giro a horizontal). Un clip que tira el cuerpo hacia atras (Hit_Knockback) se
	# sumaba a los 90 grados de la pose acostada y dejaba al maniqui vertical, cabeza abajo.
	# Se mezcla con lo inclinado que este el cuerpo, asi no pega un salto al acostarse/pararse.
	var correction := Basis.IDENTITY
	if lying > 0.0 and _spine_end_bone >= 0:
		var neck := _bone_in_model(_center_skeleton.get_bone_global_pose(_spine_end_bone).origin)
		var spine := neck - pelvis
		if spine.length_squared() > 0.0001:
			var full := Quaternion(spine.normalized(), Vector3.UP)
			correction = Basis(Quaternion.IDENTITY.slerp(full, lying))
	var basis := _center_model_rest_basis * correction
	# La cadera va al punto de reposo: en X/Z siempre, en altura solo acostado.
	var target := Vector3(_center_rest.x, lerpf(pelvis.y, _center_rest.y, lying), _center_rest.z)
	_center_model.basis = basis
	_center_model.position = _center_model_rest + _center_model_rest_basis * target - basis * pelvis

## 0 parado, 1 acostado: cuanto esta inclinado el Visual respecto de la pose acostada plena
## (EnemyBase.lie_angle). Inclinado, la altura del modelo ya no es la vertical del mundo sino el largo de la
## capsula, y el torso del clip tiene que seguir a la capsula.
func _lying_weight() -> float:
	if _enemy == null or _enemy.visual == null:
		return 0.0
	var full := deg_to_rad(maxf(_enemy.lie_angle, 1.0))
	return clampf(_enemy.visual.quaternion.get_angle() / full, 0.0, 1.0)

## Punto del espacio del esqueleto expresado en el del modelo, sin contar la posicion del modelo
## (que es justo lo que este centrado escribe).
func _bone_in_model(point: Vector3) -> Vector3:
	return _skeleton_in_model * point

## El nodo del modelo importado: el hijo directo del Visual que contiene al esqueleto.
func _model_root(skeleton: Skeleton3D) -> Node3D:
	var node: Node = skeleton
	while node.get_parent() != null and node.get_parent().name != &"Visual":
		node = node.get_parent()
	return node as Node3D

func _melee_attacks() -> Array[MeleeAttack]:
	var out: Array[MeleeAttack] = []
	for child in _enemy.get_children():
		var melee := child as MeleeAttack
		if melee != null:
			out.append(melee)
	return out

func _attach_missing_melee_attacks() -> void:
	if _hand_attachment == null:
		return
	for melee in _melee_attacks():
		if melee in _hand_payloads:
			continue
		var payload := _attach_melee_to_hand(melee)
		if payload != null:
			_hand_payloads[melee] = payload

## Saca del Pivot orbital los nodos hand_attachment_payload (mesh + BladeHitbox) y los cuelga del
## hueso real. Hand/Pivot queda vacio: su tween procedural sigue corriendo pero ya no mueve nada.
func _attach_melee_to_hand(melee: MeleeAttack) -> Node3D:
	var pivot := melee.get_node_or_null("Hand/Pivot") as Node3D
	if pivot == null:
		push_warning("%s no tiene Hand/Pivot; no se pudo adjuntar a la mano." % melee.name)
		return null
	var payload := Node3D.new()
	payload.name = melee.name + "HandPayload"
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
		push_warning("%s no tiene nodos hand_attachment_payload." % melee.name)
		return null
	return payload

func _connect_melee_attacks() -> void:
	for melee in _melee_attacks():
		if not melee.visual_clip_started.is_connected(_on_melee_clip_started):
			melee.visual_clip_started.connect(_on_melee_clip_started)
		if not melee.visual_clip_ended.is_connected(_release_attack_override):
			melee.visual_clip_ended.connect(_release_attack_override)

func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		_update_preview()

func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or _enemy == null or _animation_player == null:
		return
	_update_segment()
	# Ademas de skeleton_updated: con el clip congelado (pose sostenida) el esqueleto deja de
	# actualizarse, pero el Visual sigue girando hacia la pose acostada y la correccion tiene que
	# seguirlo. Sin esto quedaba trabada en el valor del frame en que se congelo el clip.
	_recenter_model()
	if _enemy.is_dead():
		_start_death()
		return
	# El getup dura lo que su tramo, pero _end_ragdoll devuelve el control a la IA al instante: si el
	# enemigo ya arranco a moverse, sostener el getup lo deja patinando de lado en la pose de
	# levantarse. Moverse lo corta, igual que land_hold_time en el player.
	if _getup_animation_active:
		var getting_up_speed := Vector2(_enemy.velocity.x, _enemy.velocity.z).length()
		# Tambien mientras dure el stun que pidio hold_stun_for_getup: si termina un frame despues
		# del clip, el stun no tiene que asomarse con su propia animacion. Un golpe real lo corta
		# por _on_stun_started.
		var still_down := World.now() < _getup_animation_ends_at or _enemy.is_stunned()
		if still_down and getting_up_speed < moving_speed_threshold:
			return
		_getup_animation_active = false
	if _enemy.is_stunned():
		_cancel_attack_visual()
		_was_attacking = false
		if not _stun_visual_active:
			_on_stun_started(_enemy.is_airborne())
		return
	_stun_visual_active = false
	var attacking := _enemy.limbo_is_attacking()
	if attacking and not _was_attacking:
		_start_attack_telegraph()
		_attack_preview_ends_at = World.now() + windup_preview_time
	if attacking or _override_active:
		# Con el golpe real en curso (_override_active) el AttackClipPlayer manda solo: no hay
		# nada que sostener aca, incluso si la IA ya bajo el flag de "atacando".
		if not _override_active:
			_update_attack_windup_visual()
		_was_attacking = true
		return
	_was_attacking = false
	var horizontal_speed := Vector2(_enemy.velocity.x, _enemy.velocity.z).length()
	_update_locomotion_animation(horizontal_speed)

func _on_stun_started(is_airborne: bool) -> void:
	_cancel_attack_visual()
	_getup_animation_active = false  # un golpe mientras se levanta lo interrumpe
	_stun_visual_active = true
	_play_slot(&"air_stun" if is_airborne else &"ground_stun", true)

func _on_push_started() -> void:
	_cancel_attack_visual()
	_stun_visual_active = true
	_play_slot(&"push", true)

func _on_ragdoll_recovered() -> void:
	var length := _slot_duration(&"ragdoll_recovery")
	if length < 0.0:
		return
	_cancel_attack_visual()
	_stun_visual_active = false
	_getup_animation_active = true
	_getup_animation_ends_at = World.now() + length
	# El levantarse se juega ENTERO antes de cualquier otra cosa: el enemigo queda stuneado lo que
	# dura el clip, asi la IA no lo pone a caminar a mitad de la incorporacion.
	_enemy.hold_stun_for_getup(length)
	_play_slot(&"ragdoll_recovery", true)

func _on_enemy_died() -> void:
	_start_death()

func _start_death() -> void:
	if _death_started:
		return
	_death_started = true
	_getup_animation_active = false
	_cancel_attack_visual()
	_stun_visual_active = false
	_play_slot(&"death", true)

func _update_locomotion_animation(horizontal_speed: float) -> void:
	var moving := horizontal_speed >= moving_speed_threshold
	match _enemy.ai_state:
		GroundedEnemy.AIState.EVADE:
			# AIState.EVADE es compartido: tambien lo usa el reposicionamiento de combate
			# (strafe/backpedal), no solo el esquive reactivo del telegraph. El roll solo
			# corresponde al esquive real, que es el unico que emite IntentKind.EVADE.
			if _enemy.blackboard.navigation_intent_kind == EnemyAIBlackboard.IntentKind.EVADE:
				_play_slot(&"evade")
			else:
				_play_slot(&"chase" if moving else &"idle")
		GroundedEnemy.AIState.FLEE:
			_play_slot(&"flee")
		GroundedEnemy.AIState.DEFEND:
			_play_slot(&"defend")
		GroundedEnemy.AIState.ROAM:
			_play_slot(&"roam" if moving else &"idle")
		_:
			_play_slot(&"chase" if moving else &"idle")

# ---- Tramos de estado (EnemyAnimationSet) ----

func _slot_segment(slot: StringName) -> AnimationSegment:
	if animation_set == null:
		return null
	var segment := animation_set.get(slot) as AnimationSegment
	if segment == null or not _has_animation(segment.clip):
		return null
	return segment

## Segundos reales del tramo del estado, o -1 si el estado no tiene clip.
func _slot_duration(slot: StringName) -> float:
	var segment := _slot_segment(slot)
	if segment == null:
		return -1.0
	return segment.real_duration(_animation_player.get_animation(segment.clip).length)

## Arranca el tramo del estado. Si ya es el que corre, no lo reinicia salvo `restart`
## (los stuns y el push lo reinician cada vez que entran o se extienden).
func _play_slot(slot: StringName, restart := false) -> void:
	var segment := _slot_segment(slot)
	if segment == null:
		return
	if segment == _segment and not restart and _animation_player.assigned_animation == segment.clip:
		return
	var length := _animation_player.get_animation(segment.clip).length
	_segment = segment
	_segment_loops = slot in LOOP_SLOTS
	_segment_start = segment.resolved_start(length)
	_segment_end = segment.resolved_end(length)
	_segment_held = false
	_restart_segment()

func _restart_segment() -> void:
	var speed := _segment.playback_speed()
	var backwards := _segment.play_backwards
	_animation_player.speed_scale = 1.0
	_animation_player.play(_segment.clip, -1.0, -speed if backwards else speed, backwards)
	_animation_player.seek(_segment_end if backwards else _segment_start, true)

## Mantiene el tramo dentro de sus limites: lo da la vuelta si es loop, o congela la pose final.
func _update_segment() -> void:
	if _segment == null or _segment_held or _animation_player.assigned_animation != _segment.clip:
		return
	var backwards := _segment.play_backwards
	# Un clip que termino solo ya no tiene posicion legible: cuenta como tramo terminado.
	if _animation_player.is_playing():
		var position := _animation_player.current_animation_position
		var reached_end := position <= _segment_start if backwards else position >= _segment_end
		# Un clip que loopea nativo puede dar la vuelta solo y caer fuera del tramo por el otro lado.
		var wrapped_out := position > _segment_end if backwards else position < _segment_start
		if not reached_end and not wrapped_out:
			return
	if _segment_loops:
		_restart_segment()
		return
	if not _animation_player.is_playing():
		_animation_player.play(_segment.clip)
	_animation_player.seek(_segment_start if backwards else _segment_end, true)
	_animation_player.pause()
	_segment_held = true

# ---- Golpes: capa 1, prioridad maxima junto con el stun (mismo patron que PlayerAnimationController) ----

## MeleeAttack (AttackGlue) manda el AttackClip entero del paso que acaba de arrancar; el recorte
## del tramo y el escalado a la duracion mecanica los hace AttackClipPlayer.
func _on_melee_clip_started(attack_clip: AttackClip) -> void:
	if attack_clip == null or not _has_animation(attack_clip.clip):
		return
	if _enemy.is_stunned():
		return
	_segment = null
	_attack_telegraph_frozen = false
	_animation_player.speed_scale = 1.0
	_override_active = true
	_attack_clip_player.play_attack_clip(attack_clip)

func _release_attack_override() -> void:
	if not _override_active:
		return
	_override_active = false
	_attack_clip_player.cancel()
	_animation_player.speed_scale = 1.0

func _on_attack_clip_finished() -> void:
	_override_active = false

## Stun/muerte/push cortan tanto un golpe real en curso como el telegrafo de windup congelado.
func _cancel_attack_visual() -> void:
	_attack_telegraph_frozen = false
	_release_attack_override()
	_animation_player.speed_scale = 1.0

## Muestra la pose inicial del PRIMER golpe del combo mientras la IA telegrafea el ataque
## (MeleeAttack.is_in_opening_windup), antes de que arranque la secuencia real.
func _start_attack_telegraph() -> void:
	var clip_name := _first_combo_clip_name()
	if clip_name == &"" or not _has_animation(clip_name):
		return
	_segment = null
	_animation_player.speed_scale = 1.0
	_animation_player.play(clip_name)
	_animation_player.seek(0.0, true)
	_attack_telegraph_frozen = false

func _first_combo_clip_name() -> StringName:
	var active := _active_melee_attack()
	if active != null:
		var active_clip := _first_clip_name(active.active_sequence())
		if active_clip != &"":
			return active_clip
	for melee in _melee_attacks():
		var clip_name := _first_clip_name(melee.combo_sequence)
		if clip_name != &"":
			return clip_name
	return &""

func _update_attack_windup_visual() -> void:
	var melee := _active_melee_attack()
	if melee == null or not melee.is_in_opening_windup:
		return
	if World.now() >= _attack_preview_ends_at and not _attack_telegraph_frozen:
		_animation_player.speed_scale = 0.0
		_attack_telegraph_frozen = true

func _active_melee_attack() -> MeleeAttack:
	for melee in _melee_attacks():
		if melee.is_attacking:
			return melee
	return null

func _first_clip_name(sequence: AttackSequence) -> StringName:
	if sequence == null or sequence.steps.is_empty():
		return &""
	var clip := sequence.steps[0].clip
	return clip.clip if clip != null else &""

# ---- Preview del editor ----

## Todo lo que el enemigo puede mostrar: los estados del set y cada paso de golpe de sus MeleeAttack.
## Lee los MeleeAttack con get() porque en el editor sus scripts no corren (no son @tool).
func _preview_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if animation_set != null:
		for slot in EnemyAnimationSet.SLOTS:
			var segment := animation_set.get(slot) as AnimationSegment
			if segment == null or segment.clip == &"":
				continue
			out.append({label = "Estado %s (%s)" % [slot, segment.clip], clip = segment.clip,
					start = segment.start_time, end = segment.end_time,
					speed = segment.playback_speed(), backwards = segment.play_backwards,
					lying = slot in LYING_SLOTS})
	var parent := get_parent()
	if parent == null:
		return out
	for child in parent.get_children():
		if not child is MeleeAttack:
			continue
		var sequences: Array[AttackSequence] = []
		var combo := child.get("combo_sequence") as AttackSequence
		if combo != null:
			sequences.append(combo)
		var options: Array = child.get("attack_options") if child.get("attack_options") != null else []
		for option: Resource in options:
			var option_sequence := option.get("sequence") as AttackSequence if option != null else null
			if option_sequence != null and not sequences.has(option_sequence):
				sequences.append(option_sequence)
		for sequence in sequences:
			var sequence_name := sequence.resource_path.get_file().get_basename()
			var steps: Array = sequence.get("steps")
			for i in steps.size():
				var step: Resource = steps[i]
				var clip := step.get("clip") as AttackClip if step != null else null
				if clip == null or clip.clip == &"":
					continue
				out.append({label = "Golpe %s #%d (%s)" % [sequence_name, i + 1, clip.clip],
						clip = clip.clip, start = clip.start_time, end = clip.end_time,
						speed = maxf(0.1, 1.0 + clip.speed_bonus / 100.0),
						backwards = clip.play_backwards, lying = false})
	return out

func _preview_play() -> void:
	_preview_stop()
	var entries := _preview_entries()
	if entries.is_empty():
		push_warning("Preview: no hay estados ni golpes con clip para mostrar.")
		return
	var entry: Dictionary = entries[0]
	for candidate in entries:
		if String(candidate.label).replace(",", " ") == preview_target:
			entry = candidate
			break
	preview_target = String(entry.label).replace(",", " ")
	notify_property_list_changed()

	var visual := get_parent().get_node_or_null("Visual") if get_parent() != null else null
	var source := _find_animation_player(visual)
	_preview_skeleton = _find_skeleton(visual)
	if source == null or _preview_skeleton == null:
		push_warning("Preview: no encontre el AnimationPlayer o el Skeleton3D bajo Visual.")
		return
	_preview_poses.clear()
	for bone in _preview_skeleton.get_bone_count():
		_preview_poses.append([_preview_skeleton.get_bone_pose_position(bone),
				_preview_skeleton.get_bone_pose_rotation(bone),
				_preview_skeleton.get_bone_pose_scale(bone)])

	# AnimationPlayer propio y sin owner: no se guarda en la escena y no toca el del maniqui.
	_preview_player = AnimationPlayer.new()
	_preview_player.name = "EditorPreviewPlayer"
	add_child(_preview_player)
	_preview_player.root_node = _preview_player.get_path_to(source.get_node(source.root_node))
	var base_library := source.get_animation_library(&"")
	_preview_player.add_animation_library(&"", base_library)
	var extra := AnimationLibrary.new()
	_import_ual1_animations(extra, base_library)
	_import_custom_animations(extra, base_library)
	_preview_player.add_animation_library(PREVIEW_LIBRARY, extra)

	var clip_name := StringName(entry.clip)
	var animation_name := clip_name if base_library.has_animation(clip_name) \
			else StringName("%s/%s" % [PREVIEW_LIBRARY, clip_name])
	if not _preview_player.has_animation(animation_name):
		push_warning("Preview: el clip '%s' no existe en la libreria del enemigo." % clip_name)
		_preview_stop()
		return
	var length := _preview_player.get_animation(animation_name).length
	_preview_start = clampf(entry.start, 0.0, length)
	_preview_end = length if entry.end < 0.0 else clampf(entry.end, _preview_start, length)
	_preview_backwards = entry.backwards
	_preview_animation = animation_name
	_preview_speed = entry.speed
	if preview_lying and entry.lying:
		_preview_lie(visual)
	# El preview tambien centra, para ver lo mismo que en juego. Se deshace al parar.
	_preview_center_vertical = entry.lying
	_setup_centering(_preview_skeleton)
	_restart_preview()
	set_process(true)

func _restart_preview() -> void:
	_preview_player.play(_preview_animation, -1.0,
			-_preview_speed if _preview_backwards else _preview_speed, _preview_backwards)
	_preview_player.seek(_preview_end if _preview_backwards else _preview_start, true)

func _update_preview() -> void:
	if _preview_player == null:
		set_process(false)
		return
	if _preview_player.is_playing():
		var position := _preview_player.current_animation_position
		var in_range := position > _preview_start and position <= _preview_end if _preview_backwards \
				else position < _preview_end and position >= _preview_start
		if in_range:
			return
	_restart_preview()

## Misma pose que EnemyBase._set_lying con un golpe de frente: gira `lie_angle` hacia atras sobre el
## centro de la capsula del cuerpo.
func _preview_lie(visual: Node3D) -> void:
	var angle: Variant = get_parent().get("lie_angle")
	var body_shape := get_parent().get_node_or_null("CollisionShape3D") as Node3D
	var pivot := Vector3.UP * (body_shape.position.y if body_shape != null else 0.9)
	_preview_visual = visual
	_preview_visual_rest = visual.transform
	var q := Quaternion(Vector3.RIGHT, deg_to_rad(float(angle) if angle != null else 90.0))
	visual.quaternion = q
	visual.position = pivot - Basis(q) * pivot

func _preview_stop() -> void:
	set_process(false)
	if is_instance_valid(_center_skeleton) and _center_skeleton.skeleton_updated.is_connected(_recenter_model):
		_center_skeleton.skeleton_updated.disconnect(_recenter_model)
	if is_instance_valid(_center_model):
		_center_model.position = _center_model_rest
		_center_model.basis = _center_model_rest_basis
	_center_skeleton = null
	_center_model = null
	_center_bone = -1
	if is_instance_valid(_preview_visual):
		_preview_visual.transform = _preview_visual_rest
	_preview_visual = null
	if _preview_player != null:
		_preview_player.stop()
		_preview_player.queue_free()
		_preview_player = null
	if is_instance_valid(_preview_skeleton) and _preview_poses.size() == _preview_skeleton.get_bone_count():
		for bone in _preview_poses.size():
			var pose := _preview_poses[bone]
			_preview_skeleton.set_bone_pose_position(bone, pose[0])
			_preview_skeleton.set_bone_pose_rotation(bone, pose[1])
			_preview_skeleton.set_bone_pose_scale(bone, pose[2])
	_preview_poses.clear()
	_preview_skeleton = null

# ---- Helpers ----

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

## UAL2 aporta el combate; UAL1 completa locomocion, esquive y muerte sobre el mismo esqueleto.
## `skip` es la libreria que ya trae el maniqui: lo que ya esta ahi no se copia.
func _import_ual1_animations(library: AnimationLibrary, skip: AnimationLibrary = null) -> void:
	_copy_animations(UAL1_SCENE, UAL1_ANIMATIONS, library, skip)

## Clips WIP fuera de UAL1/UAL2 (Sword_Launcher). Mismo mecanismo de copia que UAL1.
func _import_custom_animations(library: AnimationLibrary, skip: AnimationLibrary = null) -> void:
	_copy_animations(SWORD_LAUNCHER_SCENE, CUSTOM_ANIMATIONS, library, skip)

func _copy_animations(scene: PackedScene, names: Array, library: AnimationLibrary,
		skip: AnimationLibrary) -> void:
	if library == null:
		return
	var source_root := scene.instantiate()
	var source_player := _find_animation_player(source_root)
	if source_player != null:
		for animation_name: StringName in names:
			if library.has_animation(animation_name) \
					or (skip != null and skip.has_animation(animation_name)):
				continue
			var source_animation := source_player.get_animation(animation_name)
			if source_animation != null:
				library.add_animation(animation_name, source_animation.duplicate(true))
	source_root.free()

func _has_animation(animation: StringName) -> bool:
	return _animation_player != null and _animation_player.has_animation(animation)

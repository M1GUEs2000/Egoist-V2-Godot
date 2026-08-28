extends Node
## Traduce el estado ya decidido por GroundedEnemy a los clips del maniqui UAL.
## No mueve al CharacterBody ni abre hitboxes: esas responsabilidades siguen en locomocion y ataques.
##
## Golpes de MeleeAttack: mismo patron que PlayerAnimationController. MeleeAttack (AttackGlue) avisa
## por senal que tramo de clip corresponde a cada paso de su AttackSequence (visual_clip_started/
## visual_clip_ended); un AttackClipPlayer propio lo reproduce sobre el maniqui. El payload real
## (mesh + BladeHitbox, tag hand_attachment_payload) se reparenta UNA vez al hueso de la mano: lo
## que se ve es lo que golpea, igual que el Player. Hand/Pivot queda vacio como puente (el tween
## procedural de MeleeAttack sigue corriendo sobre el, pero ya no mueve nada visible ni el hitbox).

const UAL1_SCENE := preload("res://assets/animations/Universal Animation Library[Standard]/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb")
const UAL1_ANIMATIONS := [&"Idle", &"Walk", &"Jog_Fwd", &"Sprint", &"Roll", &"Death01"]
# Sword_Launcher no vive en UAL1/UAL2: es un clip WIP (ver PlayerAnimationController,
# CUSTOM_ANIMATION_SOURCES) que hay que copiar igual a la libreria del enemigo para que el
# launcher del combo tenga clip real.
const SWORD_LAUNCHER_SCENE := preload("res://animaciones/Sword_LauncherV1.glb")
const CUSTOM_ANIMATIONS := [&"Sword_Launcher"]
const HAND_ATTACHMENT_PAYLOAD_GROUP := &"hand_attachment_payload"

@export var moving_speed_threshold := 0.15
@export var idle_animation: StringName = &"Idle"
@export var roam_animation: StringName = &"Walk"
@export var chase_animation: StringName = &"Jog_Fwd"
@export var flee_animation: StringName = &"Sprint"
@export var evade_animation: StringName = &"Roll"
@export var defend_animation: StringName = &"Sword_Block"
@export var ground_stun_animation: StringName = &"Zombie_Scratch"
@export var air_stun_animation: StringName = &"Hit_Knockback"
@export var push_animation: StringName = &"Hit_Knockback"
@export var ragdoll_recovery_animation: StringName = &"LayToIdle"
@export var death_animation: StringName = &"Death01"
## Deja respirar la pose inicial del primer golpe del combo antes de congelarla durante el windup
## real del melee (opening_windup en try_attack).
@export_range(0.0, 0.5, 0.01) var windup_preview_time := 0.10
@export_range(0.0, 2.0, 0.01) var ground_stun_start := 0.0
@export_range(0.0, 2.0, 0.01) var ground_stun_end := 0.4
@export_range(0.0, 2.0, 0.01) var air_stun_start := 0.15
@export_range(0.0, 2.0, 0.01) var air_stun_end := 0.25
## Hueso del esqueleto UAL del que cuelgan el arma visible y su hitbox. Mismo campo que
## PlayerAnimationController.
@export var hand_bone_name: StringName = &"hand_r"
## Offset local en metros del arma completa respecto del hueso de la mano.
@export var hand_attach_offset := Vector3.ZERO
## Los 180° en Y compensan el giro del maniqui: el arma orbital apunta a -Z (forward de Godot) pero
## el payload cuelga del hueso, dentro del UAL2_Standard ya rotado 180°.
@export var hand_attach_rotation_degrees := Vector3(0.0, 180.0, 0.0)

var _enemy: GroundedEnemy
var _animation_player: AnimationPlayer
var _was_attacking := false
var _death_started := false
var _attack_preview_ends_at := -INF
var _attack_telegraph_frozen := false
var _stun_visual_active := false
var _stun_animation_frozen := false
var _stun_segment_end := 0.0
var _stun_segment_ends_at := -INF
var _getup_animation_active := false
var _getup_animation_ends_at := -INF
var _attack_clip_player: AttackClipPlayer
## True mientras un AttackClip real de MeleeAttack manda el maniqui (capa de prioridad maxima
## junto al stun). Distinto del telegrafo de windup, que solo sostiene la pose inicial.
var _override_active := false
var _hand_attachment: BoneAttachment3D
var _hand_payloads: Dictionary[MeleeAttack, Node3D] = {}

func _ready() -> void:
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
	_import_ual1_animations()
	_import_custom_animations()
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
	_play_loop(idle_animation)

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

func _physics_process(_delta: float) -> void:
	if _enemy == null or _animation_player == null:
		return
	if _enemy.is_dead():
		_start_death()
		return
	# El getup dura 1.53 s, pero _end_ragdoll devuelve el control a la IA al instante: si el
	# enemigo ya arranco a moverse, sostener LayToIdle lo deja patinando de lado en la pose de
	# levantarse. Moverse lo corta, igual que land_hold_time en el player.
	if _getup_animation_active:
		var getting_up_speed := Vector2(_enemy.velocity.x, _enemy.velocity.z).length()
		if World.now() < _getup_animation_ends_at and getting_up_speed < moving_speed_threshold:
			return
		_getup_animation_active = false
	if _enemy.is_stunned():
		_cancel_attack_visual()
		_was_attacking = false
		_update_stun_visual()
		return
	_stop_stun_visual()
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
	if is_airborne:
		_start_stun_visual(air_stun_animation, air_stun_start, air_stun_end)
	else:
		_start_stun_visual(ground_stun_animation, ground_stun_start, ground_stun_end)

func _on_push_started() -> void:
	_cancel_attack_visual()
	var animation := _animation_player.get_animation(push_animation) if _has_animation(push_animation) else null
	if animation != null:
		_start_stun_visual(push_animation, 0.0, animation.length)

func _on_ragdoll_recovered() -> void:
	if not _has_animation(ragdoll_recovery_animation):
		return
	_cancel_attack_visual()
	_stop_stun_visual()
	_getup_animation_active = true
	_getup_animation_ends_at = World.now() \
			+ _animation_player.get_animation(ragdoll_recovery_animation).length
	_animation_player.speed_scale = 1.0
	_play_one_shot(ragdoll_recovery_animation)

func _on_enemy_died() -> void:
	_start_death()

func _start_death() -> void:
	if _death_started:
		return
	_death_started = true
	_getup_animation_active = false
	_cancel_attack_visual()
	_stop_stun_visual()
	_play_one_shot(death_animation)

## Reproduce un tramo y sostiene su pose final hasta que EnemyBase abandona STUNNED.
func _start_stun_visual(animation: StringName, start_time: float, end_time: float) -> void:
	if not _has_animation(animation):
		return
	var clip := _animation_player.get_animation(animation)
	var start := clampf(start_time, 0.0, clip.length)
	_stun_segment_end = clampf(maxf(start, end_time), start, clip.length)
	_stun_segment_ends_at = World.now() + (_stun_segment_end - start)
	_stun_visual_active = true
	_stun_animation_frozen = false
	_animation_player.speed_scale = 1.0
	_animation_player.play(animation)
	_animation_player.seek(start, true)

func _update_stun_visual() -> void:
	if not _stun_visual_active:
		_on_stun_started(_enemy.is_airborne())
		return
	if World.now() < _stun_segment_ends_at or _stun_animation_frozen:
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

func _update_locomotion_animation(horizontal_speed: float) -> void:
	match _enemy.ai_state:
		GroundedEnemy.AIState.EVADE:
			# AIState.EVADE es compartido: tambien lo usa el reposicionamiento de combate
			# (strafe/backpedal), no solo el esquive reactivo del telegraph. El roll solo
			# corresponde al esquive real, que es el unico que emite IntentKind.EVADE.
			if _enemy.blackboard.navigation_intent_kind == EnemyAIBlackboard.IntentKind.EVADE:
				_play_one_shot(evade_animation)
			else:
				_play_loop(chase_animation if horizontal_speed >= moving_speed_threshold else idle_animation)
		GroundedEnemy.AIState.FLEE:
			_play_loop(flee_animation)
		GroundedEnemy.AIState.DEFEND:
			_play_loop(defend_animation)
		GroundedEnemy.AIState.ROAM:
			_play_loop(roam_animation if horizontal_speed >= moving_speed_threshold else idle_animation)
		GroundedEnemy.AIState.CHASE, GroundedEnemy.AIState.SEARCH:
			_play_loop(chase_animation if horizontal_speed >= moving_speed_threshold else idle_animation)
		_:
			_play_loop(chase_animation if horizontal_speed >= moving_speed_threshold else idle_animation)

# ---- Golpes: capa 1, prioridad maxima junto con el stun (mismo patron que PlayerAnimationController) ----

## MeleeAttack (AttackGlue) manda el AttackClip entero del paso que acaba de arrancar; el recorte
## del tramo y el escalado a la duracion mecanica los hace AttackClipPlayer.
func _on_melee_clip_started(attack_clip: AttackClip) -> void:
	if attack_clip == null or not _has_animation(attack_clip.clip):
		return
	if _enemy.is_stunned():
		return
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

## Clips WIP fuera de UAL1/UAL2 (Sword_Launcher). Mismo mecanismo de copia que _import_ual1_animations.
func _import_custom_animations() -> void:
	var library := _animation_player.get_animation_library(&"")
	if library == null:
		return
	var source_root := SWORD_LAUNCHER_SCENE.instantiate()
	var source_player := _find_animation_player(source_root)
	if source_player == null:
		source_root.free()
		return
	for animation_name: StringName in CUSTOM_ANIMATIONS:
		if _has_animation(animation_name):
			continue
		var source_animation := source_player.get_animation(animation_name)
		if source_animation != null:
			library.add_animation(animation_name, source_animation.duplicate(true))
	source_root.free()

func _play_loop(animation: StringName) -> void:
	if not _has_animation(animation):
		return
	if _animation_player.current_animation == animation and _animation_player.is_playing():
		return
	_animation_player.play(animation)

func _play_one_shot(animation: StringName) -> void:
	if not _has_animation(animation):
		return
	if _animation_player.current_animation == animation and _animation_player.is_playing():
		return
	_animation_player.play(animation)

func _has_animation(animation: StringName) -> bool:
	return _animation_player != null and _animation_player.has_animation(animation)

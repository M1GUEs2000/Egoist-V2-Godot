extends Node3D
## Probe visual y automatizado del puente Player -> PlayerAnimationController, incluyendo
## la capa de arma (Espada y Mazo via WeaponBase.visual_clip_started).
## Corre con: Godot --path . res://world/probe_animaciones_player.tscn
##
## Mismo patron que probe_animaciones_ia: el probe decide cada fase de forma determinista
## (apaga el physics del Player y fuerza velocity/air_state/wall_slide a mano) y tickea el
## controlador directo antes de cada assert, asi ningun assert depende del orden de frames.
##
## Consecuencia de apagar el physics: `is_on_floor()` queda en false para siempre (no vuelve a correr
## move_and_slide y el piso del escenario no tiene colision), asi que TODO golpe sale por el blend de
## tren superior. Los asserts de clip de arma esperan el compuesto, no el nombre crudo — ver
## _attack_clip_name.

const PLAYER_SCENE := preload("res://player/player.tscn")
const SWORD_LAUNCHER_SEQUENCE := preload("res://data/weapons/sword/attacks/sword_tap_back_y_dash_ground.tres")

const SECTION_COUNT := 7

var _player: Player
var _controller: Node
var _animation_player: AnimationPlayer
var _visual: Node3D
var _sword: Sword
var _mace: Mace
var _sections_done := 0

func _ready() -> void:
	_add_stage()  # la camara tiene que existir ANTES del Player (Locomotion/LockOn la piden en _ready)
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	_player.global_position = Vector3.ZERO

	await get_tree().physics_frame
	# El probe maneja el estado a mano; el controlador visual sigue procesando.
	_player.set_physics_process(false)
	_controller = _player.get_node_or_null("AnimationController")
	_visual = _player.get_node_or_null("Visual") as Node3D
	_animation_player = _find_animation_player(_visual)
	_sword = _player.get_node_or_null("Sword") as Sword
	_mace = _player.get_node_or_null("Maso") as Mace
	assert(_controller != null)
	assert(_visual != null)
	assert(_animation_player != null)
	assert(_sword != null)
	assert(_mace != null)
	_assert_clips()
	# El attachment de mano se arma por call_deferred: darle un frame de proceso.
	await get_tree().process_frame
	_run_hand_attachment()
	await _run_locomotion()
	await _run_jump()
	await _run_wall_slide()
	await _run_sword()
	await _run_mace()
	await _run_interruptions()
	# Un assert fallido aborta su sección pero el await de _ready continúa: el veredicto
	# solo es OK si TODAS las secciones llegaron al final.
	if _sections_done == SECTION_COUNT:
		print("PROBE animaciones_player=OK")
	else:
		print("PROBE animaciones_player=FALLO (secciones completas: %d/%d)"
				% [_sections_done, SECTION_COUNT])
	if DisplayServer.get_name() == "headless":
		get_tree().quit()

## Nombres de clip verificados contra el maniqui real: si UAL2 no trae alguno (o fallo la
## copia de Walk/Sprint desde UAL1) el probe explota aca, antes de cualquier fase.
func _assert_clips() -> void:
	for property: StringName in [&"idle_animation", &"walk_animation", &"sprint_animation",
			&"jump_start_animation", &"jump_loop_animation", &"jump_land_animation",
			&"slide_start_animation", &"slide_loop_animation", &"slide_exit_animation",
			&"ground_stun_animation", &"air_stun_animation"]:
		assert(_animation_player.has_animation(_clip(property)))
	for clip: StringName in [Sword.ANIM_REGULAR_A, Sword.ANIM_REGULAR_B, Sword.ANIM_REGULAR_C,
			Sword.ANIM_DASH, Sword.ANIM_HEAVY]:
		assert(_animation_player.has_animation(clip))
	# Sword_Launcher dejo de ser constante: lo declara el AttackClip del Y cargado terrestre.
	assert(_animation_player.has_animation(_sword_launcher_clip().clip))
	# El Mazo ya no tiene constantes de clip: sus tramos viven en las AttackSequence del tuning.
	assert(_animation_player.has_animation(_mace_clip(0).clip))
	print("PROBE animaciones_player=clips_presentes")

# ---- Arma en mano: una sola arma, meshes E HITBOX colgando del hueso ----

func _run_hand_attachment() -> void:
	var skeleton: Skeleton3D = null
	var stack: Array[Node] = [_visual]
	while not stack.is_empty() and skeleton == null:
		var node: Node = stack.pop_back()
		if node is Skeleton3D:
			skeleton = node as Skeleton3D
		else:
			stack.append_array(node.get_children())
	assert(skeleton != null)
	var attachment := skeleton.get_node_or_null("HandAttachment") as BoneAttachment3D
	assert(attachment != null)
	assert(attachment.bone_name == StringName(_controller.get(&"hand_bone_name")))
	var sword_payload := attachment.get_node_or_null("SwordHandPayload") as Node3D
	var mace_payload := attachment.get_node_or_null("MasoHandPayload") as Node3D
	assert(sword_payload != null and sword_payload.get_child_count() == 2)  # BladeMesh + BladeHitbox
	assert(mace_payload != null and mace_payload.get_child_count() == 3)  # Handle + Head + BladeHitbox
	# El invariante de todo el refactor: la que se ve y la que golpea son la MISMA arma.
	# No hay copia: los nodos originales se reparentaron, asi que el Pivot orbital quedo vacio.
	assert(sword_payload.get_node_or_null("BladeMesh") != null)
	assert(_sword.get_node("Hand/Pivot").get_child_count() == 0)
	assert(_mace.get_node("Hand/Pivot").get_child_count() == 0)
	var sword_hitbox := _sword.get(&"_blade_hitbox") as Node
	assert(sword_hitbox != null and sword_hitbox.get_parent() == sword_payload)
	var mace_hitbox := _mace.get(&"_blade_hitbox") as Node
	assert(mace_hitbox != null and mace_hitbox.get_parent() == mace_payload)
	# El payload sigue la visibilidad del arma activa (PlayerCombat muestra una a la vez).
	_sword.visible = true
	_mace.visible = false
	_tick_controller()
	assert(sword_payload.visible and not mace_payload.visible)
	_mace.visible = true
	_sword.visible = false
	_tick_controller()
	assert(mace_payload.visible and not sword_payload.visible)
	_sword.visible = true
	_mace.visible = false
	_tick_controller()
	print("PROBE animaciones_player=arma_en_mano")
	_sections_done += 1

# ---- Locomocion: Idle / Walk / Sprint por velocidad ----

func _run_locomotion() -> void:
	_ground(Vector3.ZERO)
	_tick_controller()
	assert(_animation_player.current_animation == _clip(&"idle_animation"))
	print("PROBE animaciones_player=idle")
	await _hold(0.6)

	var walk_speed: float = (float(_controller.get(&"moving_speed_threshold"))
			+ float(_controller.get(&"sprint_speed_threshold"))) * 0.5
	_ground(Vector3(walk_speed, 0.0, 0.0))
	_tick_controller()
	assert(_animation_player.current_animation == _clip(&"walk_animation"))
	print("PROBE animaciones_player=walk")
	await _hold(0.6)

	_ground(Vector3(float(_controller.get(&"sprint_speed_threshold")) + 2.0, 0.0, 0.0))
	_tick_controller()
	assert(_animation_player.current_animation == _clip(&"sprint_animation"))
	print("PROBE animaciones_player=sprint")
	await _hold(0.6)

	_ground(Vector3.ZERO)
	_tick_controller()
	assert(_animation_player.current_animation == _clip(&"idle_animation"))
	print("PROBE animaciones_player=regreso_a_idle")
	_sections_done += 1

# ---- Salto: Start -> Idle_Loop -> (doble salto re-dispara) -> Land (tambien en movimiento) ----

func _run_jump() -> void:
	_player.air_state = Player.AirState.AIRBORNE
	_player.vertical_velocity = 8.0
	_tick_controller()
	assert(_animation_player.current_animation == _clip(&"jump_start_animation"))
	print("PROBE animaciones_player=salto_despegue")
	await _hold(_length(_clip(&"jump_start_animation")) + 0.1)
	_tick_controller()
	assert(_animation_player.current_animation == _clip(&"jump_loop_animation"))
	print("PROBE animaciones_player=salto_loop")

	# Doble salto: la velocidad vertical pasa de caida a impulso -> re-dispara el despegue.
	_player.vertical_velocity = -2.0
	_tick_controller()
	_player.vertical_velocity = 8.0
	_tick_controller()
	assert(_animation_player.current_animation == _clip(&"jump_start_animation"))
	print("PROBE animaciones_player=doble_salto_redispara")
	await _hold(_length(_clip(&"jump_start_animation")) + 0.1)

	# Aterrizaje quieto: Land se sostiene land_hold_time.
	_ground(Vector3.ZERO)
	_tick_controller()
	assert(_animation_player.current_animation == _clip(&"jump_land_animation"))
	print("PROBE animaciones_player=aterrizaje")

	# Moverse NO corta el aterrizaje: caer corriendo tambien muestra el Land.
	_ground(Vector3(2.0, 0.0, 0.0))
	_tick_controller()
	assert(_animation_player.current_animation == _clip(&"jump_land_animation"))
	print("PROBE animaciones_player=aterrizaje_en_movimiento")

	# Recien al agotarse land_hold_time entra la locomocion.
	await _hold(float(_controller.get(&"land_hold_time")) + 0.05)
	_tick_controller()
	assert(_animation_player.current_animation == _clip(&"walk_animation"))
	print("PROBE animaciones_player=aterrizaje_cede_a_locomocion")
	_ground(Vector3.ZERO)
	_tick_controller()
	await _hold(0.4)
	_sections_done += 1

# ---- Wall slide: Start -> Loop (+ golpe solo torso) -> Exit; desprenderse NO deja pose pegada ----

func _run_wall_slide() -> void:
	_player.air_state = Player.AirState.AIRBORNE
	_player.vertical_velocity = -1.0
	_attach_wall(Vector3(1.0, 0.0, 0.0))
	_tick_controller(1.0)
	assert(_animation_player.current_animation == _clip(&"slide_start_animation"))
	assert(absf(_visual.rotation.y) > 0.1)  # el maniqui roto hacia la pared, no al forward
	print("PROBE animaciones_player=slide_entrada_rotado")
	await _hold(_length(_clip(&"slide_start_animation")) + 0.1)
	_tick_controller(1.0)
	assert(_animation_player.current_animation == _clip(&"slide_loop_animation"))
	print("PROBE animaciones_player=slide_loop")

	# Golpe DESLIZANDO: sale la variante compuesta (torso atacando, piernas en el loop del slide) y el
	# maniqui NO se endereza — sigue acostado contra el muro mientras dura el golpe.
	_sword.play_visual_clip(Sword.ANIM_REGULAR_A, 0.0, -1.0, 0.4)
	_tick_controller(1.0)
	assert(_animation_player.current_animation == _wall_upper_clip(Sword.ANIM_REGULAR_A))
	assert(absf(_visual.rotation.y) > 0.1)
	print("PROBE animaciones_player=slide_golpe_solo_torso")
	_sword.cancel_routines()
	await _wait_override_release()
	# Soltado el golpe, la capa del slide recupera el frame (nada de pose congelada en la pared).
	assert(_animation_player.current_animation == _clip(&"slide_loop_animation"))

	# Aterrizar deslizando: sale por Slide_Exit y la rotacion del maniqui vuelve a cero.
	_detach_wall()
	_ground(Vector3.ZERO)
	_tick_controller()
	assert(_animation_player.current_animation == _clip(&"slide_exit_animation"))
	assert(absf(_visual.rotation.y) < 0.01)
	print("PROBE animaciones_player=slide_salida")
	await _hold(_length(_clip(&"slide_exit_animation")) + 0.1)
	_tick_controller()
	assert(_animation_player.current_animation == _clip(&"idle_animation"))

	# Desprenderse en el aire: nada de Slide_Exit ni pose pegada, cae directo al loop de aire.
	_player.air_state = Player.AirState.AIRBORNE
	_player.vertical_velocity = -1.0
	_attach_wall(Vector3(1.0, 0.0, 0.0))
	_tick_controller(1.0)
	await _hold(_length(_clip(&"slide_start_animation")) + 0.1)
	_tick_controller(1.0)
	assert(_animation_player.current_animation == _clip(&"slide_loop_animation"))
	_detach_wall()
	_player.vertical_velocity = -3.0
	_tick_controller()
	_tick_controller()  # 1er tick sale del slide; 2do re-entra a la capa de aire
	assert(_animation_player.current_animation == _clip(&"jump_loop_animation"))
	print("PROBE animaciones_player=slide_desprendido_en_aire")
	_settle_on_ground()
	_sections_done += 1

# ---- Espada: combo tap por la ruta real + tramos cargados ----

func _run_sword() -> void:
	# Ruta real completa: tap() -> run_attack_sequence -> _begin_sequence_step -> visual_clip_started.
	_sword.tap(World.Slot.X)
	_tick_controller()
	assert(_animation_player.current_animation == _attack_clip_name(Sword.ANIM_REGULAR_A))
	_assert_speed(_length(Sword.ANIM_REGULAR_A), _sword.tuning.swing_time)
	print("PROBE animaciones_player=espada_tap_regular_a")
	_sword.cancel_routines()
	await _wait_override_release()

	# Mapeo paso->clip del combo terrestre, ahora declarado en data/sword_ground_combo.tres:
	# A,B,A,B sin espera / A,B,C,C con espera (la rama reemplaza los golpes 3-4).
	var ground: AttackSequence = (_sword.tuning as SwordTuning).ground_combo
	assert(ground.steps.size() == 4)
	assert(ground.steps[0].clip.clip == Sword.ANIM_REGULAR_A)
	assert(ground.steps[1].clip.clip == Sword.ANIM_REGULAR_B)
	assert(ground.steps[2].clip.clip == Sword.ANIM_REGULAR_A)
	assert(ground.steps[3].clip.clip == Sword.ANIM_REGULAR_B)
	# La rama cuelga del paso que la dispara, no de la secuencia: la espera del terrestre sale del
	# golpe 2 y solo de ese.
	assert(is_zero_approx(ground.steps[0].wait_threshold))
	var ground_wait: AttackStep = ground.steps[1]
	assert(ground_wait.wait_threshold > 0.0)
	assert(ground_wait.wait_steps.size() == 2)
	assert(ground_wait.wait_steps[0].clip.clip == Sword.ANIM_REGULAR_C)
	assert(ground_wait.wait_steps[1].clip.clip == Sword.ANIM_REGULAR_C)
	assert(ground_wait.wait_steps[1].pushes)
	# El aereo encadena DOS esperas en puntos distintos, que es lo que el modelo viejo (un
	# `after_step` absoluto por secuencia, una rama por corrida) no podia expresar.
	var air: AttackSequence = (_sword.tuning as SwordTuning).air_combo
	assert(air.steps[0].wait_steps.size() == 2)  # X espera X X -> vueltas
	assert(air.steps[1].wait_steps.size() == 1)  # X X espera X -> plunge
	print("PROBE animaciones_player=espada_mapeo_combo")

	# X cargado: Sword_Dash completo escalado a la duracion del dash.
	_sword.play_visual_clip(Sword.ANIM_DASH, 0.0, -1.0, 0.5)
	_tick_controller()
	assert(_animation_player.current_animation == _attack_clip_name(Sword.ANIM_DASH))
	_assert_speed(_length(Sword.ANIM_DASH), 0.5)
	print("PROBE animaciones_player=espada_x_cargado_dash")
	await _hold(0.6)
	_tick_controller()

	# Atras + Y terrestre: el tramo de Sword_Launcher lo declara el AttackClip de su paso, no una
	# constante del arma (la Espada migro a AttackSequence antes que el Mazo).
	var launcher_sequence := SWORD_LAUNCHER_SEQUENCE
	var launcher := _sword_launcher_clip()
	var launcher_seconds := _step_seconds(launcher_sequence, launcher, _sword)
	_sword.play_attack_clip(launcher, launcher_seconds)
	_tick_controller()
	assert(_animation_player.current_animation == _attack_clip_name(launcher.clip))
	assert(_animation_player.current_animation_position >= launcher.start_time - 0.02)
	_assert_speed(_clip_span(launcher), launcher_seconds)
	print("PROBE animaciones_player=espada_y_cargado_launcher")
	await _wait_override_release()
	# tap() llamó hold_airborne_for_attack: sin piso con colisión, el player quedó AIRBORNE.
	_settle_on_ground()
	_sections_done += 1

# ---- Mazo: tramos de Sword_Heavy_Combo por paso + corte anticipado del Y aereo ----

## El Mazo dejo de tener constantes de tramo (2026-08-06): cada golpe declara el suyo en el
## AttackClip de su paso, dentro de data/weapons/mace/attacks/. El probe recorre esos datos en vez
## de literales, asi que retunear un tramo desde el inspector no deja este test mintiendo.
func _run_mace() -> void:
	var t := _mace.tuning as MaceTuning
	var ground := t.ground_combo

	# Paso 1 del combo terrestre.
	var step_1 := _mace_clip(0)
	var step_1_seconds := _step_seconds(ground, step_1, _mace)
	_mace.play_attack_clip(step_1, step_1_seconds)
	_tick_controller()
	assert(_animation_player.current_animation == _attack_clip_name(step_1.clip))
	assert(_animation_player.current_animation_position <= step_1.end_time)
	_assert_speed(_clip_span(step_1), step_1_seconds)
	print("PROBE animaciones_player=mazo_paso_1")
	await _wait_override_release()

	# Smash intermedio (rama espera tras el paso 2) vs finisher: comparten arranque pero el
	# finisher remata hasta el final del clip (span mas largo -> speed_scale distinto).
	var mid := ground.steps[1].wait_steps[0].clip
	var mid_seconds := _step_seconds(ground, mid, _mace)
	_mace.play_attack_clip(mid, mid_seconds)
	_tick_controller()
	assert(_animation_player.current_animation_position >= mid.start_time - 0.02)
	_assert_speed(_clip_span(mid), mid_seconds)
	print("PROBE animaciones_player=mazo_smash_intermedio")
	await _wait_override_release()

	var finisher := _mace_clip(2)
	var finisher_seconds := _step_seconds(ground, finisher, _mace)
	_mace.play_attack_clip(finisher, finisher_seconds)
	_tick_controller()
	assert(_animation_player.current_animation_position >= finisher.start_time - 0.02)
	_assert_speed(_clip_span(finisher), finisher_seconds)
	print("PROBE animaciones_player=mazo_smash_finisher")
	await _wait_override_release()

	# Vuelta del X cargado: un tramo por vuelta, al step_time de la secuencia de su nivel.
	var spin_sequence := t.charged_x_level_sequences[0]
	var spin := spin_sequence.steps[0].clip
	var spin_seconds := _step_seconds(spin_sequence, spin, _mace)
	_mace.play_attack_clip(spin, spin_seconds)
	_tick_controller()
	_assert_speed(_clip_span(spin), spin_seconds)
	print("PROBE animaciones_player=mazo_x_cargado_vuelta")
	await _wait_override_release()

	# Y cargado terrestre: tramo propio, cortado por end_visual_clip como cualquier otro golpe.
	var launcher := t.ground_y_sequence.steps[0].clip
	_mace.play_attack_clip(launcher, 2.0)
	_tick_controller()
	assert(_animation_player.current_animation == _attack_clip_name(launcher.clip))
	await _hold(0.3)
	_mace.end_visual_clip()
	_tick_controller()
	assert(is_equal_approx(_animation_player.speed_scale, 1.0))
	assert(_animation_player.current_animation == _clip(&"idle_animation"))
	print("PROBE animaciones_player=mazo_y_terrestre_cortado")
	_sections_done += 1

# ---- Interrupciones: stun y dash sueltan el clip de arma ----

func _run_interruptions() -> void:
	_settle_on_ground()
	# Stun en suelo: suelta el clip de arma y anima el tramo de stun; al terminar el tramo
	# la pose queda congelada mientras dure el stun (mismo patron que el enemigo).
	_sword.play_visual_clip(Sword.ANIM_DASH, 0.0, -1.0, 2.0)
	_tick_controller()
	assert(_animation_player.current_animation == _attack_clip_name(Sword.ANIM_DASH))
	_player.stun.apply(1.0)
	_tick_controller()
	assert(is_equal_approx(_animation_player.speed_scale, 1.0))
	assert(_animation_player.current_animation == _clip(&"ground_stun_animation"))
	print("PROBE animaciones_player=stun_suelta_clip_y_anima")
	var stun_segment: float = float(_controller.get(&"ground_stun_end")) \
			- float(_controller.get(&"ground_stun_start"))
	await _hold(stun_segment + 0.1)
	_tick_controller()
	assert(is_zero_approx(_animation_player.speed_scale))
	print("PROBE animaciones_player=stun_pose_congelada")
	# Regresion: una rutina de arma que despierta a mitad del stun NO puede pisar la pose
	# congelada. El stun es la capa de maxima prioridad y PlayerStun no cancela las rutinas.
	_sword.play_visual_clip(Sword.ANIM_REGULAR_A, 0.0, -1.0, 0.25)
	_tick_controller()
	assert(is_zero_approx(_animation_player.speed_scale))
	assert(_animation_player.current_animation == _clip(&"ground_stun_animation"))
	print("PROBE animaciones_player=stun_ignora_clip_de_arma")
	_player.stun.cancel()
	_tick_controller()
	assert(is_equal_approx(_animation_player.speed_scale, 1.0))
	assert(_animation_player.current_animation == _clip(&"idle_animation"))
	print("PROBE animaciones_player=stun_fin_vuelve_idle")

	# Stun en el aire: usa el tramo aereo (Hit_Knockback).
	_player.air_state = Player.AirState.AIRBORNE
	_player.vertical_velocity = -1.0
	_tick_controller()
	_player.stun.apply(0.5)
	_tick_controller()
	assert(_animation_player.current_animation == _clip(&"air_stun_animation"))
	print("PROBE animaciones_player=stun_aire")
	_player.stun.cancel()
	_settle_on_ground()

	_sword.play_visual_clip(Sword.ANIM_DASH, 0.0, -1.0, 2.0)
	_tick_controller()
	assert(_animation_player.current_animation == _attack_clip_name(Sword.ANIM_DASH))
	_player.dash.is_dashing = true
	_tick_controller()
	assert(is_equal_approx(_animation_player.speed_scale, 1.0))
	assert(_animation_player.current_animation == _clip(&"idle_animation"))
	print("PROBE animaciones_player=dash_suelta_clip")
	_player.dash.is_dashing = false
	_tick_controller()

	# Regresión del bug atrapado por este probe: en el aire, al soltarse un override de
	# arma el maniquí tiene que VOLVER al loop de aire (no quedarse congelado en el golpe).
	_player.air_state = Player.AirState.AIRBORNE
	_player.vertical_velocity = -1.0
	_tick_controller()
	_sword.play_visual_clip(Sword.ANIM_DASH, 0.0, -1.0, 0.4)
	_tick_controller()
	assert(_animation_player.current_animation == _attack_clip_name(Sword.ANIM_DASH))
	await _wait_override_release()
	_tick_controller()
	assert(_animation_player.current_animation == _clip(&"jump_loop_animation"))
	print("PROBE animaciones_player=aire_recupera_loop_tras_override")
	_settle_on_ground()
	_sections_done += 1

# ---- Helpers (estado forzado del Player + lecturas del maniqui) ----

## Contacto real con una pared. La capa visual se dispara por CONTACTO (`can_attach`/`contact_normal`,
## la pose avisa que el enganche esta disponible antes de apretar el boton), no por `is_sliding`:
## forzar solo el slide dejaba al probe pidiendole a la capa 2 un frame que nunca iba a tomar.
func _attach_wall(normal: Vector3) -> void:
	# `is_sliding` es de solo lectura: se fuerza el estado de la maquina directamente, y de paso
	# el probe declara CUAL finge (el slide) en vez de un booleano que no distinguia.
	_player.wall_slide.state = PlayerWallSlide.State.SLIDE
	_player.wall_slide.can_attach = true
	_player.wall_slide.wall_normal = normal
	_player.wall_slide.contact_normal = normal

func _detach_wall() -> void:
	_player.wall_slide.state = PlayerWallSlide.State.NONE
	_player.wall_slide.can_attach = false
	_player.wall_slide.contact_normal = Vector3.ZERO

## Nombre del compuesto "solo torso" contra la pared que arma el controlador en runtime.
func _wall_upper_clip(clip: StringName) -> StringName:
	return StringName(String(clip) + "_WallUpper")

## Clip que el controlador reproduce REALMENTE para un golpe. El probe apaga el physics del Player,
## asi que `is_on_floor()` nunca vuelve a ser true (el piso del escenario no tiene colision y
## move_and_slide no corre): todo golpe sale por el blend de tren superior, con el loop de salto
## abajo. Comparar contra el nombre crudo del clip dejaba estos asserts fallando desde que existe
## `air_upper_body_blend`.
func _attack_clip_name(clip: StringName) -> StringName:
	return StringName(String(clip) + "_AirUpper")

## Estado de suelo limpio: sin slide, sin caida, con la velocidad pedida.
func _ground(velocity: Vector3) -> void:
	_player.air_state = Player.AirState.GROUNDED
	_player.vertical_velocity = 0.0
	_player.velocity = velocity

## Aterriza determinista y deja el maniqui en Idle, venga de donde venga (aire, slide,
## aterrizaje sostenido). El Land ya no se corta moviendose, asi que se vence su hold a mano
## (_land_until) en vez de esperar land_hold_time con un timer.
func _settle_on_ground() -> void:
	_ground(Vector3.ZERO)
	_tick_controller()
	_controller.set(&"_land_until", -INF)
	_tick_controller()
	assert(_animation_player.current_animation == _clip(&"idle_animation"))

## El tramo tiene que reproducirse escalado a la duracion mecanica del golpe.
func _assert_speed(span: float, duration: float) -> void:
	assert(absf(_animation_player.speed_scale - span / duration) < 0.01)

## Espera a que el override de arma expire y el controlador vuelva a locomocion.
func _wait_override_release() -> void:
	while bool(_controller.get(&"_override_active")):
		await get_tree().physics_frame
	_tick_controller()
	assert(is_equal_approx(_animation_player.speed_scale, 1.0))

func _hold(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _length(animation: StringName) -> float:
	return _animation_player.get_animation(animation).length

## AttackClip del paso N (0-based) del combo terrestre del Mazo.
func _mace_clip(step: int) -> AttackClip:
	return (_mace.tuning as MaceTuning).ground_combo.steps[step].clip

## AttackClip de atras + Y terrestre de la Espada (el recorte de Sword_Launcher).
func _sword_launcher_clip() -> AttackClip:
	return SWORD_LAUNCHER_SEQUENCE.steps[0].clip

## Segundos reales de ese clip dentro de la linea de tiempo del maniqui: `end_time` en -1 significa
## "hasta el final del clip", asi que el span sale del largo real de la animacion.
func _clip_span(clip: AttackClip) -> float:
	var end_time := clip.end_time if clip.end_time >= 0.0 else _length(clip.clip)
	return end_time - clip.start_time

## Cuanto dura un paso de esta secuencia: la base la pone `step_time` (o el `swing_time` del arma) y
## el clip la escala con su `speed_bonus`. Misma cuenta que AttackSequenceRunner._step_duration.
func _step_seconds(sequence: AttackSequence, clip: AttackClip, weapon: WeaponBase) -> float:
	var base := sequence.step_time if sequence.step_time > 0.0 else weapon.tuning.swing_time
	return clip.scaled_duration(base)

func _clip(property: StringName) -> StringName:
	return StringName(_controller.get(property))

## El delta solo lo usa la orientacion contra la pared (se interpola por
## wall_slide_orientation_blend_time). Por eso el default es 0.0 —ningun otro assert depende del
## tiempo— y la seccion del wall slide tickea con un delta grande para completar el giro de una.
func _tick_controller(delta := 0.0) -> void:
	_controller.call("_physics_process", delta)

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

func _add_stage() -> void:
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.035, 0.045, 0.07)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.78)
	env.ambient_light_energy = 0.45
	environment.environment = env
	add_child(environment)

	var floor := MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(16.0, 16.0)
	floor.mesh = floor_mesh
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color(0.12, 0.15, 0.22)
	floor.material_override = floor_material
	add_child(floor)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55.0, -30.0, 0.0)
	light.light_energy = 1.5
	light.shadow_enabled = true
	add_child(light)

	var camera := Camera3D.new()
	camera.position = Vector3(4.5, 2.7, 5.5)
	add_child(camera)
	camera.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)

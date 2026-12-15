@tool
class_name TraversalBlock extends Node3D
## Bloque componible de traversal. Cada instancia activa una o varias funciones por export.
## @tool solo para previsualizar en el viewport del editor la flecha del dash verde y la
## trayectoria completa de dash/launch; el gameplay corre normal (ver la guarda
## `Engine.is_editor_hint()` en `_ready` y `_process`).

@export var tuning: TraversalBlockTuning

@export_group("Caracteristicas")
## Al togglearlo en el editor, la parabola de preview (roja) aparece/desaparece en el viewport.
@export var enable_launch := false:
	set(value):
		enable_launch = value
		if Engine.is_editor_hint() and is_node_ready():
			_refresh_editor_previews()
## Al togglearlo en el editor, la flecha y la trayectoria de preview (verde) aparecen/desaparecen.
@export var enable_dash := false:
	set(value):
		enable_dash = value
		if Engine.is_editor_hint() and is_node_ready():
			_refresh_editor_previews()
@export var enable_meter := false
@export var enable_action_curse := false
@export var enable_world_switch := false
## Velocidad del frente de la onda de este switch, en m/s (ver WorldManager.switch_world /
## WorldScanTuning.speed, que es el default cuando un trigger no pasa la suya). Solo importa si
## enable_world_switch está prendido.
@export var world_switch_speed := 60.0
## Alcance de la onda de este switch, en metros (ver WorldManager.switch_world /
## WorldScanTuning.max_radius, que es el default cuando un trigger no pasa el suyo). Mas alla de
## este radio la onda se apaga y lo que quede se voltea sin esperar. Solo importa si
## enable_world_switch está prendido.
@export var world_switch_max_radius := 130.0
## Cooldown entre activaciones de este bloque, sin importar que feature dispare (launch, dash,
## meter, maldicion o world switch): un golpe durante el cooldown no hace nada. Mientras dura,
## la emision de superficie, la luz real y las particulas de derrame se apagan del todo (ver
## _update_glow) como aviso de que el bloque no va a responder todavia.
@export var hit_cooldown := 0.3

@export_group("Launch / bump")
# El launch se define por el ARCO que querés, no por velocidades: distancia, altura y duración
# describen literalmente dónde cae el jugador. El bloque deriva las velocidades y además impone su
# propia gravedad durante el vuelo (igual que el salto del player, que también sale de altura +
# duración), así los tres números se cumplen exactos en vez de quedar a merced de la gravedad global.
# El bloque es DUEÑO del impulso: pisa el momentum que traías, no se le suma.
## Distancia horizontal recorrida, en metros. Ya compensa el frenado del momentum en el aire, así
## que es donde el jugador aterriza de verdad (si no toca nada antes y no corrige con el stick).
@export var launch_distance := 6.43:
	set(value):
		launch_distance = value
		if Engine.is_editor_hint() and is_node_ready():
			_refresh_editor_previews()
## Altura de la cúspide del arco, en metros sobre el punto de salida.
@export var launch_apex_height := 5.0:
	set(value):
		launch_apex_height = value
		if Engine.is_editor_hint() and is_node_ready():
			_refresh_editor_previews()
## Duración del vuelo, en segundos, hasta volver a la altura de salida. Es el knob de "velocidad":
## a igual distancia y altura, más bajo = arco tenso y rápido, más alto = flotado.
@export var launch_duration := 1.0:
	set(value):
		launch_duration = value
		if Engine.is_editor_hint() and is_node_ready():
			_refresh_editor_previews()
## Segundos en que el bloque manda y el stick no puede estirar ni acortar el arco. Saltar o dashear
## lo cancelan igual (son las salidas del jugador). 0 = control aéreo inmediato.
@export var launch_lock_time := 0.35

@export_group("Dash")
@export var dash_distance := 4.0:
	set(value):
		dash_distance = value
		if Engine.is_editor_hint() and is_node_ready():
			_refresh_editor_previews()
## Velocidad del dash forzado, en m/s. Reemplaza a `dash_duration`: antes la duracion medía la
## velocidad de forma indirecta (velocidad = distancia / duracion); ahora se tunea directo.
@export var dash_speed := 33.0
## Empujon horizontal extra al salir, en la proyeccion de la flecha. 0 = sin empujon.
@export var dash_bop_forward_speed := 4.0:
	set(value):
		dash_bop_forward_speed = value
		if Engine.is_editor_hint() and is_node_ready():
			_refresh_editor_previews()
## Pequeno impulso vertical que queda al terminar el dash. 0 = sin rebote.
@export var dash_vertical_bop_speed := 4.0:
	set(value):
		dash_vertical_bop_speed = value
		if Engine.is_editor_hint() and is_node_ready():
			_refresh_editor_previews()
@export var boost_existing_bump_momentum := false
## Si el dash forzado por el bloque verde prende el DashHitbox del player y daña al atravesar.
@export var dash_deals_damage := true

@export_group("Meter")
@export var meter_bars := 1.0

@export_group("Rotura")
## 0 = indestructible; >0 = cantidad de golpes antes de romperse.
@export var hits_to_break := 0

const INDESTRUCTIBLE_HEALTH := 999999.0
## Resolucion de los gajos del glow (anillos a lo largo del corte y pasos del giro).
const SEGMENT_MESH_RINGS := 12
const SEGMENT_MESH_RADIAL := 32

# --- Forma del nucleo -----------------------------------------------------------------------
# El cuerpo del bloque es un rombo de lados concavos partido en tres piezas (ver
# assets/models/blocks/traversal_block.blend): dos puntas oscuras y un NUCLEO al medio, que es
# lo unico que prende. Los gajos del glow envuelven solo ese nucleo, asi que tienen que seguir
# su superficie exacta: estas constantes son el contrato con el .blend y si cambian alla,
# cambian aca. `_read_core_shape` deriva del AABB real todo lo que si es medible (radio del
# ecuador y altura), asi reescalar el modelo no pide tocar codigo.
## Exponente de la superelipse del perfil: <1 = lados concavos. Igual que `N` en el .blend.
const CORE_PROFILE_EXPONENT := 0.75
## Caras del cuerpo. Igual que `SIDES` en el .blend.
const CORE_SIDES := 4
## Giro del poligono: con PI/4 una CARA mira a -Z local (el rumbo del dash) y la camara
## isometrica, que esta a 45, ve la diagonal ancha. Igual que `YAW` en el .blend.
const CORE_YAW := PI / 4.0
## Fraccion de la altura total que ocupa el nucleo. Igual que `CORE` en el .blend.
const CORE_HEIGHT_RATIO := 1.0 / 3.0
## Cuanto se infla el gajo hacia los lados sobre la superficie del nucleo. Tiene que sobrarle:
## con el gajo justo encima, apenas la emision baja (el jugador lejos) el mesh del nucleo empieza
## a asomar por entre el gajo y el bloque se ve rayado.
const CORE_GLOW_INFLATE := 1.06
## Cuanto se pasa el gajo por arriba y por abajo de los cortes del nucleo, como fraccion de su
## semialtura. El inflado radial no alcanza solo: los cortes son tapas planas y ahi el gajo
## terminaba justo al ras, dejando ver el borde del mesh. Se mete en el hueco que separa al
## nucleo de las puntas, asi que no conviene subirlo hasta tocarlas.
const CORE_GLOW_OVERHANG := 0.12
## El gajo de world switch no usa StandardMaterial3D como los demas: se rompe en bandas con este
## shader (ver _make_segment_material). Los gajos con glitch necesitan mas anillos que los lisos,
## porque el corrimiento lateral se aplica por vertice: con pocos anillos las bandas se estiran en
## diagonal en vez de cortarse limpio.
const GLITCH_SHADER := preload("res://visual/traversal_glitch.gdshader")
const GLITCH_MESH_RINGS := 48
const IMPACT_SLASH_VFX := preload("res://visual/vfx_sword_impact.tscn")
const IMPACT_SWEETSPOT_VFX := preload("res://visual/vfx_sweetspot_activate.tscn")

var _last_hit_time := -999.0
## Mezcla StandardMaterial3D (gajos normales) y ShaderMaterial (el gajo de world switch). El color y
## la energia se escriben por los helpers _set_segment_colors / _set_segment_energy, que saben cual
## es cual: no acceder a las propiedades directo desde afuera de ellos.
var _segment_materials: Array[Material] = []
var _light: OmniLight3D
var _down_lights: Array[SpotLight3D] = []
var _down_particles: Array[GPUParticles3D] = []
var _down_particle_materials: Array[StandardMaterial3D] = []
## Una cinta por feature, en el mismo orden que _feature_colors (ver _rebuild_tethers).
var _tethers: Array[VfxTether] = []
## Cuerpos de fisica propios (colision del bloque + Hurtbox), para que el raycast que recorta las
## cintas contra las paredes no choque contra el bloque mismo (ver _clip_to_walls).
var _own_collider_rids: Array[RID] = []
var _dash_arrow: Node3D
var _dash_trajectory: Node3D
var _launch_trajectory: Node3D

## Forma real del NUCLEO, leida en `_read_core_shape`: centro, radio del ecuador y semialtura.
## El glow, la luz real y las cintas se paran de estos numeros — todo lo que prende sale del
## nucleo, nunca de las puntas. Si el modelo se reescala, el overlay lo sigue solo.
var _body_center := Vector3(0.0, 1.583, 0.0)
var _body_radius := 0.99
var _body_half_height := 0.48
## Semi-alto del cuerpo COMPLETO si no estuviera cortado (ver `_read_core_shape`): es el `B` de
## la superelipse, del que sale el perfil del nucleo. No es la altura de la pieza.
var _profile_half_height := 1.44
## Piso de la figura entera (punta de abajo incluida), en local. El derrame hacia abajo nace de
## aca y no del nucleo: si naciera del nucleo, los conos y las particulas atravesarian la punta.
var _body_bottom_y := 0.0
## Techo de la figura entera (punta de arriba incluida), en local. Ahi se para el reticle del soft.
var _body_top_y := 3.166
## Caja de la figura entera, en local. La lee el Brazo cada frame (ver `world_body_bounds`).
var _body_box := AABB(Vector3(-1.0, 0.0, -1.0), Vector3(2.0, 3.166, 2.0))

@onready var _health: Health = $Health
@onready var _hurtbox: Hurtbox = $Hurtbox
@onready var _break_on_death: BreakOnDeath = $BreakOnDeath
@onready var _glow_segments: Node3D = $GlowSegments
## Las tres piezas del cuerpo importadas del .blend. `find_child` en vez de un path fijo porque
## el nivel de anidado depende de como Godot arme la escena importada del .glb.
@onready var _body: Node3D = $Body
@onready var _core: MeshInstance3D = _body.find_child("Core", true, false) as MeshInstance3D

func _ready() -> void:
	if tuning == null:
		tuning = TraversalBlockTuning.new()
	if Engine.is_editor_hint():
		# En el editor solo dibujamos los previews (flecha + trayectorias); nada de wiring de
		# gameplay (Health, Hurtbox, WorldManager) que en modo @tool no tiene sentido y romperia.
		# Las trayectorias se hornean en espacio global (top_level), asi que necesitan
		# reconstruirse cuando el bloque se mueve o rota en el editor, no solo al tocar un
		# export: sin esto quedaban congeladas en la posicion de cuando se instancio el bloque.
		set_notify_transform(true)
		# La flecha y las trayectorias nacen del borde del nucleo, asi que el preview del editor
		# necesita la forma medida igual que el gameplay (ver _build_dash_arrow).
		_read_core_shape()
		_refresh_editor_previews()
		return
	_configure_health()
	_hurtbox.hit.connect(_on_hit)
	add_to_group(LockOn.SOFT_TARGET_GROUP)  # el soft lock-on y el X cargado aereo me eligen
	WorldManager.world_changed.connect(_on_world_changed)
	_read_core_shape()
	_collect_own_colliders()
	_setup_light()
	_rebuild_glow_segments()
	_update_glow()
	if enable_dash:
		_build_dash_arrow()
	# Todo bloque es tambien un interactuable del Brazo: la cuerda te cuelga de su cintura como de un
	# filo. El brazo NO lo activa; se activa pegandole, tambien colgado.
	var arm_handle := TraversalBlockArmHandle.new()
	arm_handle.name = "ArmHandle"
	arm_handle.setup(self)
	add_child(arm_handle)

## Todo cuerpo de fisica del bloque, sin importar como este armada la escena. Se lee una sola vez:
## el bloque no gana ni pierde colisionadores en runtime (al romperse desaparece entero).
func _collect_own_colliders() -> void:
	_own_collider_rids.clear()
	for node in find_children("*", "CollisionObject3D", true, false):
		_own_collider_rids.append((node as CollisionObject3D).get_rid())

## Luz real (no solo emision del material) para que el bloque ilumine el entorno.
## El color y el encendido se ajustan en _repaint_segments y _update_glow.
func _setup_light() -> void:
	_light = OmniLight3D.new()
	_light.position = _body_center
	_light.shadow_enabled = false
	add_child(_light)

func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_update_glow()

## set_notify_transform(true) en _ready pide este aviso cuando el bloque se mueve/rota en el
## editor (gizmo o inspector). Las trayectorias estan horneadas en global, asi que sin esto se
## quedaban pegadas en la posicion vieja hasta cerrar y reabrir la escena.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and Engine.is_editor_hint() and is_node_ready():
		_refresh_editor_previews()

## Mide el NUCLEO real (la pieza `Core` del modelo) para que el glow, la luz y las cintas se
## paren de el y no de la figura entera: las puntas son decoracion oscura y nunca prenden.
## Del AABB salen las dos medidas que si son medibles — el radio del ecuador y la altura del
## nucleo — y de ahi se reconstruye el `B` de la superelipse con CORE_HEIGHT_RATIO. Asi
## reescalar el modelo en Blender no pide tocar nada aca.
## `_body_bottom_y` sale de la figura COMPLETA, porque el derrame hacia abajo tiene que salir
## por debajo de la punta inferior, no del nucleo.
func _read_core_shape() -> void:
	if _core == null or _core.mesh == null:
		return
	var aabb := _core.mesh.get_aabb()
	# El nucleo cuelga de `Body`, asi que hay que componer las dos transforms para dejar el
	# centro en el espacio del TraversalBlock, que es donde viven la omni y los gajos.
	var to_block := _body.transform * _core.transform
	_body_center = to_block * aabb.get_center()
	var extent := aabb.size * 0.5
	# El ancho del AABB no es el radio: el poligono esta girado CORE_YAW, asi que su vertice
	# mas saliente en X proyecta solo una fraccion del circunradio. Se despeja esa fraccion.
	var extent_factor := 0.0
	for j in range(CORE_SIDES):
		extent_factor = maxf(extent_factor, absf(cos(CORE_YAW + TAU * float(j) / float(CORE_SIDES))))
	_body_radius = extent.x / maxf(0.001, extent_factor)
	_body_half_height = extent.y
	_profile_half_height = extent.y / maxf(0.001, CORE_HEIGHT_RATIO)
	var body_box := _body.transform * _body_aabb()
	_body_box = body_box
	_body_bottom_y = body_box.position.y
	_body_top_y = body_box.end.y

## AABB de las tres piezas juntas, en el espacio de `Body`. Se usa para saber donde termina la
## figura hacia abajo (ver `_read_core_shape`), no para el glow.
func _body_aabb() -> AABB:
	var total := AABB()
	var first := true
	for node in _body.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var piece := mesh_instance.transform * mesh_instance.mesh.get_aabb()
		total = piece if first else total.merge(piece)
		first = false
	return total

func _configure_health() -> void:
	if hits_to_break > 0:
		_health.set_max(float(hits_to_break))
		_break_on_death.free_owner = true
	else:
		_health.set_max(INDESTRUCTIBLE_HEALTH)
		_break_on_death.free_owner = false

func _on_hit(from: Node, _damage: float) -> void:
	activate(from, true)

## Dispara todas las features activas del bloque sobre quien lo activa, sea jugador o enemigo.
## Mismo efecto por golpe de arma (`_hurtbox.hit` -> `_on_hit`, `from` = el atacante, ver
## Hitbox.source) o por el Brazo, que teletransporta al jugador encima del bloque de dash marcado
## y activa directo, sin pegarle (ver PlayerArm).
func activate(from: Node, show_hit_feedback := false) -> bool:
	if World.now() - _last_hit_time < hit_cooldown:
		return false
	_last_hit_time = World.now()
	if enable_world_switch:
		# La onda del scan nace en el bloque activado, con SU velocidad y alcance.
		WorldManager.switch_world(global_position, world_switch_speed, world_switch_max_radius)
	var activator := _resolve_activator(from)
	if activator is Player:
		_apply_to_player(activator as Player)
	elif activator is EnemyBase:
		_apply_to_enemy(activator as EnemyBase)
	if show_hit_feedback:
		_spawn_hit_vfx(from)
	return true

## Color representativo del bloque para feedback que ocurre fuera de su escena (ej. el dash del
## Player). Un bloque mixto promedia sus features, igual que la OmniLight que ilumina el entorno.
func activation_color() -> Color:
	return _average_feature_color(_feature_colors())

## Variante de emision del color de activacion: es el segundo tono de los VFX y mantiene legible
## un bloque de world switch, cuyos colores dependen del mundo destino.
func activation_emission() -> Color:
	return _average_feature_color(_feature_emissions())

## Contrato del soft lock-on (ver LockOn.SOFT_TARGET_GROUP): elegible mientras se pueda golpear.
func can_be_soft_targeted() -> bool:
	return is_visible_in_tree() and _hurtbox.can_receive_hit()

## Adonde apuntan el soft y el tracking del X cargado aereo: el nucleo, con la escala y el giro de
## la instancia (hay bloques escalados 2x-5x).
func lock_on_aim_point() -> Vector3:
	return to_global(_body_center)

## Punta de arriba de la figura, en global: el reticle del soft se para encima.
func lock_on_top_position() -> Vector3:
	return to_global(Vector3(_body_center.x, _body_top_y, _body_center.z))

## True si alguna feature desplaza al jugador (launch o dash). Golpearlo colgado de el te suelta antes
## de aplicarlas (ver `_apply_to_player`): el empujon es la salida.
func moves_player() -> bool:
	return enable_launch or enable_dash

## Punto de la CINTURA del rombo (su anillo mas ancho, a la altura del centro del nucleo) en el
## angulo LOCAL `theta`, en global. Es el filo del que te colgas con el Brazo (ver BlockLedgeProbe):
## sigue las caras planas del modelo y respeta la escala y el giro de la instancia.
func ring_point(theta: float) -> Vector3:
	return to_global(_body_center + _core_surface_point(_body_radius, 0.0, theta))

## Angulo local del anillo que mira hacia `from`: de que lado del bloque te enganchaste.
func ring_theta_toward(from: Vector3) -> float:
	var local := to_local(from) - _body_center
	return atan2(local.z, local.x)

## Caja de las tres piezas en global: lo que mide el lock-on del Brazo para saber si lo toca.
func world_body_bounds() -> AABB:
	return global_transform * _body_box

## Punto visual del impacto: el nucleo encendido, no el origen al pie del rombo.
func activation_point() -> Vector3:
	return global_position + _body_center

## Feedback comun de CUALQUIER golpe: suma el corte de
## Espada mas el aro de sweet spot. Ambos reutilizan escenas existentes y toman la paleta de las
## features activas, incluida la mezcla de un bloque compuesto.
func _spawn_hit_vfx(from: Node) -> void:
	var host := get_parent()
	if host == null:
		host = self
	var aim := Vector3.ZERO
	var attacker := from as Node3D
	if attacker != null:
		aim = (activation_point() - attacker.global_position).normalized()
	var color := activation_color()
	var emission := activation_emission()
	VfxInjector.spawn_impact(IMPACT_SLASH_VFX, host, activation_point(),
			tuning.impact_slash_scale, true, color, emission, 1.0, aim)
	VfxInjector.spawn_impact_recolored(IMPACT_SWEETSPOT_VFX, host, activation_point(),
			tuning.impact_sweetspot_scale, color, emission,
			tuning.impact_sweetspot_brightness)

func _apply_to_player(player: Player) -> void:
	# Colgado de ESTE bloque con el Brazo: si el bloque te mueve, primero te suelta. El agarre es
	# autoridad total sobre el cuerpo y se comeria el launch o el dash.
	if moves_player() and player.arm_grab.is_grabbing_point(self):
		player.arm_grab.release()
	if enable_launch:
		_apply_launch(player)
	if enable_dash:
		_apply_dash(player)
	if enable_meter and player.meter != null:
		player.meter.gain_bars(meter_bars)
	if enable_action_curse:
		player.activate_action_world_switch()

## El enemigo no tiene dash ni meter: launch usa su propio `launch()` (mismo arco altura/duracion
## que ya definen los exports del bloque) y dash se traduce al equivalente que sí tiene, `push()`
## (settings null = defaults seguros de PushSettings, ver EnemyBase.push).
func _apply_to_enemy(enemy: EnemyBase) -> void:
	if enable_launch:
		enemy.launch(launch_apex_height, launch_duration)
	if enable_dash:
		_apply_dash_enemy(enemy)

func _on_world_changed(_world: World.Kind) -> void:
	_repaint_segments()

## Solo Player o EnemyBase activan el bloque: quien lo golpeó de verdad (`Hitbox.source`, ver
## `_on_hit`) o el jugador que el Brazo teletransporta encima (ya llega tipado, ver PlayerArm).
func _resolve_activator(from: Node) -> Node:
	if from is Player or from is EnemyBase:
		return from
	return null

## Pone la camara detras del jugador en el sentido opuesto a `direction` (ver
## CameraRig.snap_behind), para que el jugador siempre vea hacia donde lo manda el launch/dash.
func _snap_camera_behind(direction: Vector3) -> void:
	var camera_rig := get_tree().get_first_node_in_group("camera_rig") as CameraRig
	if camera_rig != null:
		camera_rig.snap_behind(direction)

func _apply_launch(player: Player) -> void:
	var dir := player.locomotion.last_move_dir
	if dir.length_squared() < 0.0001:
		dir = player.forward()
	player.launch_arc(dir, _launch_horizontal_speed(), _launch_vertical_speed(),
			_launch_arc_gravity(), launch_lock_time)
	player.restore_double_jump()
	player.restore_airdash()
	_snap_camera_behind(dir)

## Velocidad horizontal de salida para que, YA frenado por el drenaje del momentum, el jugador
## recorra `launch_distance` en `launch_duration`. Es la inversa exacta de _horizontal_distance:
## con frenado `a`, o alcanza el tiempo completo (caso lineal) o se detiene antes de llegar a él.
func _launch_horizontal_speed() -> float:
	var t := maxf(0.001, launch_duration)
	var decay := _trajectory_horizontal_decay()
	if decay <= 0.0:
		return launch_distance / t
	# Si la distancia pedida es menor que la que se recorre frenando desde el reposo del tramo,
	# el jugador se detiene antes de que termine el vuelo: ahí la distancia sola define la velocidad.
	if launch_distance < 0.5 * decay * t * t:
		return sqrt(2.0 * decay * maxf(0.0, launch_distance))
	return launch_distance / t + decay * t * 0.5

## Impulso vertical para llegar a `launch_apex_height` en la mitad de `launch_duration`, bajo la
## gravedad propia del arco. Misma fórmula que Player._jump_launch_vertical_speed.
func _launch_vertical_speed() -> float:
	return 4.0 * launch_apex_height / maxf(0.001, launch_duration)

## Gravedad que impone el bloque durante el vuelo. Misma fórmula que Player._refresh_jump_vertical_
## trajectory: es lo que hace que altura y duración se cumplan sin depender de la gravedad global.
func _launch_arc_gravity() -> float:
	var t := maxf(0.001, launch_duration)
	return -8.0 * launch_apex_height / (t * t)

## Velocidad horizontal REAL tras el techo global del player (`momentum_max_speed`), que sigue
## mandando sobre todo impulso. Si recorta, el bloque no puede cumplir la distancia pedida: el
## preview dibuja este valor y `_launch_exceeds_momentum_cap` lo avisa en el editor.
func _launch_capped_horizontal_speed() -> float:
	var wanted := _launch_horizontal_speed()
	if tuning.player_tuning == null:
		return wanted
	return minf(wanted, tuning.player_tuning.momentum_max_speed)

## True si la combinación de distancia/altura/duración pide más velocidad que el techo del player.
func _launch_exceeds_momentum_cap() -> bool:
	return _launch_horizontal_speed() > _launch_capped_horizontal_speed() + 0.01

## El dash le gana a cualquier ataque: sale diferido al final del frame y antes corta el ataque
## entero (secuencia, recovery, lunge, float y pose). El golpe que activa el bloque avisa a la
## Hurtbox ANTES de que el arma corra sus reacciones al impacto (float aereo, Mover del golpe) y la
## secuencia seguiria con su proximo paso: si el dash saliera en el acto, todo eso lo pisaria.
func _apply_dash(player: Player) -> void:
	_dash_cancelling_attack.call_deferred(player)

func _dash_cancelling_attack(player: Player) -> void:
	if not is_instance_valid(player):
		return
	player.combat.cancel_attack_routines()
	player.locomotion.cancel_lunge()
	player.floater.cancel_float()
	var animation := player.get_node_or_null("AnimationController") as PlayerAnimationController
	if animation != null:
		animation.cancel_attack_pose()
	_force_player_dash(player)

## Empuja siempre hacia la cara -Z del bloque (misma convencion que Player.forward()), sin
## importar por donde llego el jugador: rotarlo en el editor cambia el rumbo, incluida Y.
func _force_player_dash(player: Player) -> void:
	var dash_dir := -global_transform.basis.z
	var dash_duration := dash_distance / maxf(0.001, dash_speed)
	player.force_dash(dash_dir, dash_distance, dash_duration,
			boost_existing_bump_momentum, dash_deals_damage)
	# El dash conserva la inclinacion; el bop se aplica solo cuando termina.
	player.set_dash_exit_bop(dash_dir, dash_bop_forward_speed, dash_vertical_bop_speed)
	_snap_camera_behind(dash_dir)

## Mismo rumbo que _apply_dash, pero traducido al push del enemigo (no tiene dash).
func _apply_dash_enemy(enemy: EnemyBase) -> void:
	enemy.push(-global_transform.basis.z, null)

func _rebuild_glow_segments() -> void:
	for child in _glow_segments.get_children():
		child.queue_free()
	_segment_materials.clear()
	var colors := _feature_colors()
	if colors.is_empty():
		return
	var count := colors.size()
	var glitch_index := _world_switch_segment_index(count)
	# Segmentos radiales por gajo: se reparte el detalle total (SEGMENT_MESH_RADIAL) entre los
	# gajos para que el poligonaje no crezca con la cantidad de features.
	var radial_segments := maxi(4, roundi(float(SEGMENT_MESH_RADIAL) / float(count)))
	for i in range(count):
		var is_glitch := i == glitch_index
		var segment := MeshInstance3D.new()
		# Cada segmento es un gajo angular alrededor del eje Y (como rebanar una torta desde
		# arriba), no una franja cortada en X: asi cada gajo recorre TODA la altura del NUCLEO
		# sin importar cuantas features tenga el bloque. Las puntas quedan afuera a proposito —
		# son las unicas partes de la figura que nunca prenden. La forma sale de _body_radius /
		# _profile_half_height (ver _read_core_shape), leidos del modelo real -> si el nucleo
		# cambia de tamano, el gajo lo sigue solo.
		var theta0 := TAU * float(i) / float(count)
		var theta1 := TAU * float(i + 1) / float(count)
		var rings := GLITCH_MESH_RINGS if is_glitch else SEGMENT_MESH_RINGS
		segment.mesh = _build_core_wedge_mesh(theta0, theta1, radial_segments, rings)
		segment.position = _body_center
		var material := _make_segment_material(is_glitch)
		segment.set_surface_override_material(0, material)
		if is_glitch:
			# El corrimiento lateral de las bandas saca vertices fuera del AABB horneado del mesh.
			# Sin este margen Godot cullea el gajo apenas el bloque toca el borde de la pantalla y
			# el glitch desaparece de golpe justo cuando mas se mira.
			segment.extra_cull_margin = tuning.glitch_displace * tuning.glitch_max_force
		_glow_segments.add_child(segment)
		_segment_materials.append(material)
	_rebuild_down_emitters(count)
	_repaint_segments()

## Indice del gajo de world switch dentro de _feature_colors, o -1 si el bloque no tiene esa feature.
## _feature_colors la agrega SIEMPRE al final, asi que le toca el ultimo gajo; si algun dia se
## reordenan las features, este es el unico lugar a tocar.
func _world_switch_segment_index(count: int) -> int:
	return count - 1 if enable_world_switch else -1

## El gajo de world switch se rompe en bandas (visual/traversal_glitch.gdshader); los demas son
## StandardMaterial3D lisos. Los dos exponen lo mismo hacia afuera (color, emision y energia) a
## traves de _set_segment_colors / _set_segment_energy, que es lo unico que los distingue.
## Los knobs de forma del glitch se escriben una sola vez aca; solo la energia se mueve por frame.
func _make_segment_material(is_glitch: bool) -> Material:
	if not is_glitch:
		var standard := StandardMaterial3D.new()
		standard.emission_enabled = true
		return standard
	var glitch := ShaderMaterial.new()
	glitch.shader = GLITCH_SHADER
	glitch.set_shader_parameter("force", _glitch_force())
	glitch.set_shader_parameter("band_count", tuning.glitch_band_count)
	glitch.set_shader_parameter("displace", tuning.glitch_displace)
	glitch.set_shader_parameter("rgb_split", tuning.glitch_rgb_split)
	glitch.set_shader_parameter("color_bleed", tuning.glitch_color_bleed)
	glitch.set_shader_parameter("fringe_thickness", tuning.glitch_fringe_thickness)
	glitch.set_shader_parameter("dropout", tuning.glitch_dropout)
	glitch.set_shader_parameter("churn", tuning.glitch_churn)
	glitch.set_shader_parameter("band_activity", tuning.glitch_band_activity)
	glitch.set_shader_parameter("scanline_density", tuning.glitch_scanline_density)
	glitch.set_shader_parameter("scanline_strength", tuning.glitch_scanline_strength)
	glitch.set_shader_parameter("scanline_scroll", tuning.glitch_scanline_scroll)
	return glitch

## Fuerza del glitch de ESTE bloque: sale de su `world_switch_speed`, contada en escalones de
## `glitch_speed_step`, donde cada escalon suma `glitch_force_per_step` de la base. Con base 1.0,
## escalon 10 y +0.1 por escalon, una onda de 60 m/s da 1.6 (6 escalones = +60%). El techo
## `glitch_max_force` existe porque muy arriba el gajo se desarma tanto que deja de leerse como
## bloque. La fuerza mueve amplitud, cantidad de bandas rotas y ritmo a la vez (ver el shader).
func _glitch_force() -> float:
	var step := maxf(0.001, tuning.glitch_speed_step)
	var steps := maxf(0.0, world_switch_speed) / step
	var force := tuning.glitch_base_force * (1.0 + steps * tuning.glitch_force_per_step)
	return minf(force, tuning.glitch_max_force)

## Color base + emision de un gajo, sea liso o glitcheado. El albedo va apagado a proposito: de
## lejos el gajo se distingue por color pero esta "apagado", y el encendido lo lleva la emision,
## que sube por proximidad en _update_glow. Con el albedo pleno el sol lo iluminaria siempre y el
## "prende al acercarse" no se leeria.
func _set_segment_colors(material: Material, color: Color, emission: Color) -> void:
	var dimmed := color.darkened(0.8)
	if material is ShaderMaterial:
		var glitch := material as ShaderMaterial
		glitch.set_shader_parameter("albedo_color", dimmed)
		glitch.set_shader_parameter("emission_color", emission)
		# El `color` que llega es el del mundo DESTINO (asi lo arma _feature_colors para esta
		# feature), o sea a donde te manda el bloque. El fringe es el contrario: el mundo que estas
		# pisando ahora, el que el switch esta por tapar. Se relee en cada _repaint_segments, que
		# corre en _on_world_changed, asi que los dos colores se dan vuelta juntos al cambiar de mundo.
		# OJO: es `current` pelado, no `opposite_world(current)`. _feature_colors ya le da al gajo el
		# opuesto (el destino), asi que pasar el opuesto de nuevo dejaria fringe y base del mismo
		# color y las bandas teñidas no se verian.
		glitch.set_shader_parameter("fringe_albedo", World.world_color(WorldManager.current).darkened(0.8))
		glitch.set_shader_parameter("fringe_color", World.world_emission(WorldManager.current))
		return
	var standard := material as StandardMaterial3D
	standard.albedo_color = dimmed
	standard.emission = emission

## Energia de emision de un gajo, sea liso o glitcheado. Es lo unico que se toca por frame.
func _set_segment_energy(material: Material, energy: float) -> void:
	if material is ShaderMaterial:
		(material as ShaderMaterial).set_shader_parameter("emission_energy", energy)
		return
	(material as StandardMaterial3D).emission_energy_multiplier = energy

## Direccion (en el plano XZ) del gajo i, con el cuerpo partido en `count` porciones angulares
## iguales alrededor de Y. Usada para ubicar el derrame hacia abajo de cada feature bajo su
## propio gajo (ver _rebuild_down_emitters).
func _segment_direction(i: int, count: int) -> Vector2:
	var theta := TAU * (float(i) + 0.5) / float(count)
	return Vector2(cos(theta), sin(theta))

## Gajo angular del NUCLEO: la porcion de su superficie entre los angulos `theta0` y `theta1`
## alrededor del eje Y, recorriendo la altura completa del nucleo. Replica la forma del modelo
## — perfil de superelipse concava en la vertical, seccion poligonal de CORE_SIDES caras en la
## horizontal — inflada CORE_GLOW_INFLATE para apoyarse encima sin pelear el z-buffer.
## Cerrado arriba y abajo (ver _add_wedge_cap): el nucleo no termina en punta como la capsula
## vieja sino en tapas planas, y sin cierre se ven. `rings` es la densidad a lo largo de la
## altura: el gajo con glitch pide mas que los lisos (ver GLITCH_MESH_RINGS), porque sus bandas
## se cortan por vertice.
func _build_core_wedge_mesh(theta0: float, theta1: float, radial_segments: int,
		rings: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(rings):
		var y_a := _core_ring_y(float(i) / float(rings))
		var y_b := _core_ring_y(float(i + 1) / float(rings))
		var r_a := _core_ring_radius(y_a)
		var r_b := _core_ring_radius(y_b)
		for j in range(radial_segments):
			var theta_a := lerpf(theta0, theta1, float(j) / float(radial_segments))
			var theta_b := lerpf(theta0, theta1, float(j + 1) / float(radial_segments))
			var p00 := _core_surface_point(r_a, y_a, theta_a)
			var p01 := _core_surface_point(r_a, y_a, theta_b)
			var p10 := _core_surface_point(r_b, y_b, theta_a)
			var p11 := _core_surface_point(r_b, y_b, theta_b)
			_add_slab_triangle(st, p00, p01, p10)
			_add_slab_triangle(st, p01, p11, p10)
	_add_wedge_cap(st, theta0, theta1, radial_segments, 0.0)
	_add_wedge_cap(st, theta0, theta1, radial_segments, 1.0)
	return st.commit()

## Cierra el gajo con un abanico de triangulos en uno de sus extremos (`u` 0 = abajo, 1 = arriba).
## El nucleo no termina en punta como terminaba la capsula vieja: termina en una TAPA PLANA que
## mira al hueco que lo separa de la punta. Sin este cierre la camara isometrica, que mira desde
## arriba, ve esa tapa por el hueco iluminada de lleno por el sol — es el brillo que se colaba
## cuando el bloque quedaba lejos y su emision no alcanzaba para disimularlo.
func _add_wedge_cap(st: SurfaceTool, theta0: float, theta1: float, radial_segments: int,
		u: float) -> void:
	var y := _core_ring_y(u)
	var radius := _core_ring_radius(y)
	var center := Vector3(0.0, y, 0.0)
	for j in range(radial_segments):
		var theta_a := lerpf(theta0, theta1, float(j) / float(radial_segments))
		var theta_b := lerpf(theta0, theta1, float(j + 1) / float(radial_segments))
		var a := _core_surface_point(radius, y, theta_a)
		var b := _core_surface_point(radius, y, theta_b)
		# La tapa de arriba mira a +Y y la de abajo a -Y: se invierte el orden para que cada una
		# quede de cara al afuera y no se la coma el back-face culling.
		if u > 0.5:
			_add_slab_triangle(st, center, a, b)
		else:
			_add_slab_triangle(st, center, b, a)

## Altura (relativa al centro del nucleo) del anillo `u`, con 0 = abajo y 1 = arriba. Se pasa
## CORE_GLOW_OVERHANG de los cortes del nucleo hacia el hueco que lo separa de las puntas, para
## que el gajo envuelva el borde en vez de morir al ras. Como el perfil de la superelipse sigue
## definido mas alla del corte, el gajo se cierra ahi solo, siguiendo la misma silueta.
func _core_ring_y(u: float) -> float:
	var reach := _body_half_height * (1.0 + CORE_GLOW_OVERHANG)
	return lerpf(-reach, reach, clampf(u, 0.0, 1.0))

## Circunradio del nucleo a la altura `y`: la superelipse |r/A|^n + |y/B|^n = 1 despejada en r,
## donde A es _body_radius (radio del ecuador) y B es _profile_half_height. Con el exponente
## por debajo de 1 los lados salen concavos, que es lo que le da la panza al rombo.
func _core_ring_radius(y: float) -> float:
	var t := absf(y / maxf(0.001, _profile_half_height))
	var inner := maxf(1.0 - pow(t, CORE_PROFILE_EXPONENT), 0.0)
	return _body_radius * pow(inner, 1.0 / CORE_PROFILE_EXPONENT) * CORE_GLOW_INFLATE

## Punto de la superficie del nucleo: el anillo de circunradio `radius` no es un circulo sino
## el poligono de CORE_SIDES caras girado CORE_YAW, asi que el radio efectivo en la direccion
## `theta` se estira desde la apotema hasta el vertice. Sin esto el gajo seria un tubo redondo
## y se despegaria de las caras planas del modelo en el medio de cada una.
func _core_surface_point(radius: float, y: float, theta: float) -> Vector3:
	var apothem := radius * cos(PI / float(CORE_SIDES))
	var sector := TAU / float(CORE_SIDES)
	# Angulo respecto de la bisectriz de la cara mas cercana: 0 en el medio de una cara,
	# +-PI/CORE_SIDES en un vertice (donde el radio vuelve a ser el circunradio entero).
	var alpha := fposmod(theta - CORE_YAW, sector) - sector * 0.5
	var effective := apothem / maxf(0.001, cos(alpha))
	return Vector3(effective * cos(theta), y, effective * sin(theta))

## Triangulo con winding horario visto desde afuera (front face en Godot). La normal se calcula
## por cara (no por vertice) para que el gajo quede facetado como el modelo, que esta en flat
## shading: interpolarla redondearia las aristas del rombo y delataria que son dos mallas.
func _add_slab_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (b - a).cross(c - a).normalized()
	for vertex in [a, b, c]:
		st.set_normal(normal)
		st.add_vertex(vertex)

## Derrame hacia abajo: un cono de luz + una columna de particulas POR FEATURE, alineados con
## la franja de color que le toca en el cuerpo. Asi el bloque marca el piso debajo y se lee
## desde lejos, incluso flotando. La OmniLight del centro sigue existiendo aparte.
func _rebuild_down_emitters(count: int) -> void:
	for light in _down_lights:
		light.queue_free()
	for particles in _down_particles:
		particles.queue_free()
	_down_lights.clear()
	_down_particles.clear()
	_down_particle_materials.clear()
	if count == 0:
		return
	# Ancho aproximado (arco) del gajo, para el tamano del emisor de particulas.
	var width := TAU * _body_radius / float(count)
	for i in range(count):
		var dir := _segment_direction(i, count)
		_down_lights.append(_make_down_light(dir))
		if tuning.particles_enabled and tuning.particle_amount > 0:
			_down_particles.append(_make_down_particles(dir, width))
	_rebuild_tethers(count)

## Una cinta por feature, que se tiende hasta el jugador mientras esta dentro de proximity_radius.
## Mismo criterio de color que el derrame hacia abajo: cada una lleva el color PURO de su feature,
## no el promedio de la omni, porque es lo que dice que te ofrece el bloque antes de golpearlo.
func _rebuild_tethers(count: int) -> void:
	for tether in _tethers:
		tether.queue_free()
	_tethers.clear()
	if count == 0 or not tuning.tether_enabled:
		return
	for i in range(count):
		var tether := VfxTether.new()
		add_child(tether)
		tether.configure(tuning)  # despues de add_child: configure necesita el _ready ya corrido
		_tethers.append(tether)

func _make_down_light(dir: Vector2) -> SpotLight3D:
	var light := SpotLight3D.new()
	# A mitad de camino del radio, en la direccion del gajo, justo debajo de la figura ENTERA
	# (_body_bottom_y, ver _read_core_shape): si naciera bajo el nucleo, el cono saldria desde
	# adentro de la punta de abajo.
	var offset := dir * _body_radius * 0.5
	light.position = Vector3(offset.x, _body_bottom_y, offset.y)
	light.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	light.shadow_enabled = false
	light.spot_range = tuning.down_light_range
	light.spot_angle = tuning.down_light_angle_degrees
	add_child(light)
	return light

func _make_down_particles(dir: Vector2, width: float) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	var offset := dir * _body_radius * 0.5
	particles.position = Vector3(offset.x, _body_bottom_y, offset.y)
	particles.amount = tuning.particle_amount
	particles.lifetime = tuning.particle_lifetime
	particles.local_coords = false  # las motas quedan atras si el bloque se mueve

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(width * 0.5, 0.01, width * 0.5)
	process.direction = Vector3(0.0, -1.0, 0.0)
	process.spread = 0.0
	process.gravity = Vector3(0.0, -tuning.particle_fall_speed, 0.0)
	process.initial_velocity_min = tuning.particle_fall_speed * 0.2
	process.initial_velocity_max = tuning.particle_fall_speed * 0.5
	process.scale_min = 0.6
	process.scale_max = 1.0
	particles.process_material = process

	var mesh := QuadMesh.new()
	mesh.size = Vector2(tuning.particle_size, tuning.particle_size)
	particles.draw_pass_1 = mesh

	# Unshaded + billboard + additive: la mota es puro color, siempre mira a la camara y suma
	# luz en vez de taparla. El color lo pone _repaint_down_emitters.
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.emission_enabled = true
	material.vertex_color_use_as_albedo = true
	mesh.material = material
	_down_particle_materials.append(material)

	add_child(particles)
	return particles

func _repaint_segments() -> void:
	var colors := _feature_colors()
	var emissions := _feature_emissions()
	for i in range(mini(_segment_materials.size(), colors.size())):
		_set_segment_colors(_segment_materials[i], colors[i], emissions[i])
	_repaint_light(emissions)
	_repaint_down_emitters(colors, emissions)
	for i in range(mini(_tethers.size(), colors.size())):
		_tethers[i].set_colors(colors[i], emissions[i])

## Cada cono y cada columna de particulas lleva el color PURO de su feature (no el promedio
## que usa la omni): el derrame del piso es lo que dice de que tipo es el bloque.
##
## El CONO se tiñe con la emision, no con el albedo: lo que un bloque tira sobre el piso es su
## brillo. Ver la nota de _repaint_light — el albedo aca solo pinta las motas.
func _repaint_down_emitters(colors: Array[Color], emissions: Array[Color]) -> void:
	for i in range(mini(_down_lights.size(), emissions.size())):
		var light := _down_lights[i]
		light.light_color = emissions[i]
		light.spot_range = tuning.down_light_range
		light.spot_angle = tuning.down_light_angle_degrees
	for i in range(mini(_down_particle_materials.size(), emissions.size())):
		var material := _down_particle_materials[i]
		material.albedo_color = colors[i]
		material.emission = emissions[i]

## Tiñe la luz con el promedio de las EMISIONES de las features (una sola luz por bloque,
## aunque tenga varias features). Sin features no hay luz.
##
## Emision y no albedo a proposito: el albedo es el color del bloque APAGADO (de hecho el gajo lo
## oscurece un 80% antes de usarlo, ver _set_segment_colors), y la emision es de que color BRILLA.
## Una luz es brillo, asi que va con la emision. Con las features de traversal daba igual — su
## albedo y su emision son el mismo tono — pero los colores de mundo son un par libre
## (world_colors_tuning.tres) y ahi la diferencia decide todo: pintar la luz desde el albedo hacia
## que un mundo de albedo claro y acromatico saturara los tres canales a blanco con
## light_energy_max, y que uno de albedo oscuro no iluminara nada, sin importar que emision tuviera.
func _repaint_light(emissions: Array[Color]) -> void:
	if _light == null:
		return
	if emissions.is_empty():
		_light.visible = false
		return
	_light.visible = true
	var blended := Color(0.0, 0.0, 0.0)
	for emission in emissions:
		blended += emission
	_light.light_color = blended / float(emissions.size())
	_light.omni_range = tuning.light_range

## Preview del viewport (solo editor): reconstruye flecha + trayectorias cuando cambia una
## feature o un knob que las afecta, para tunear sin entrar a jugar. En runtime nada de esto
## se arma (ver _ready).
func _refresh_editor_previews() -> void:
	if tuning == null:
		tuning = TraversalBlockTuning.new()
	if _dash_arrow != null:
		_dash_arrow.queue_free()
		_dash_arrow = null
	if _dash_trajectory != null:
		_dash_trajectory.queue_free()
		_dash_trajectory = null
	if _launch_trajectory != null:
		_launch_trajectory.queue_free()
		_launch_trajectory = null
	if enable_dash:
		_build_dash_arrow()
		_build_dash_trajectory()
	if enable_launch:
		_build_launch_trajectory()

## Cono + vara semitransparente pegada a la cara -Z del bloque: marca hacia donde empuja el
## dash sin depender de por donde llegue el jugador. Vive fija en local; rotar el TraversalBlock
## en el editor la mueve junto con el empuje real (ver _apply_dash).
func _build_dash_arrow() -> void:
	_dash_arrow = Node3D.new()
	add_child(_dash_arrow)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(World.COLOR_TRAVERSAL_DASH, tuning.arrow_alpha)
	material.emission_enabled = true
	material.emission = World.COLOR_TRAVERSAL_DASH_EMISSION
	material.cull_mode = BaseMaterial3D.CULL_DISABLED

	# CylinderMesh nace con el largo en +Y local; -90 en X lo acuesta apuntando a -Z (la misma
	# cara que usa _apply_dash / Player.forward()).
	var shaft := MeshInstance3D.new()
	var shaft_mesh := CylinderMesh.new()
	shaft_mesh.top_radius = tuning.arrow_shaft_radius
	shaft_mesh.bottom_radius = tuning.arrow_shaft_radius
	shaft_mesh.height = tuning.arrow_shaft_length
	shaft.mesh = shaft_mesh
	shaft.set_surface_override_material(0, material)
	shaft.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	shaft.position = Vector3(0.0, _body_center.y, _dash_arrow_start_z() - tuning.arrow_shaft_length * 0.5)
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dash_arrow.add_child(shaft)

	var head := MeshInstance3D.new()
	var head_mesh := CylinderMesh.new()
	head_mesh.bottom_radius = tuning.arrow_head_radius  # base ancha, pegada a la vara
	head_mesh.top_radius = 0.0                          # punta, apuntando lejos del bloque
	head_mesh.height = tuning.arrow_head_length
	head.mesh = head_mesh
	head.set_surface_override_material(0, material)
	head.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	head.position = Vector3(0.0, _body_center.y,
			_dash_arrow_start_z() - tuning.arrow_shaft_length - tuning.arrow_head_length * 0.5)
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dash_arrow.add_child(head)

## Z local donde arranca la flecha (y el dash): la CARA -Z del nucleo, no su vertice. El modelo
## esta girado para que una cara mire justo ahi, asi que la distancia al eje es la apotema y no
## el circunradio; con el circunradio la flecha arrancaria flotando lejos de la superficie.
func _dash_arrow_start_z() -> float:
	return -_body_radius * cos(PI / float(CORE_SIDES))

## Trayectoria completa del dash verde: tramo recto (dash_distance por la cara -Z del bloque,
## con su inclinacion si esta rotado) seguido del arco balistico del bop de salida, si tiene
## velocidad. Mismo origen y direccion que _apply_dash / _build_dash_arrow: to_global() en vez
## de sumar un offset fijo en global_position, para que respete la escala del bloque (varios
## bloques de la escena estan escalados 2x-5x; sumar un offset plano los desalineaba del todo).
func _build_dash_trajectory() -> void:
	var origin := to_global(Vector3(0.0, _body_center.y, _dash_arrow_start_z()))
	var dash_dir := (-global_transform.basis.z).normalized()
	var dash_end := origin + dash_dir * dash_distance
	var points := PackedVector3Array([origin, dash_end])
	# El bop de salida solo empuja horizontal (ver Player.set_exit_bop): se pierde la
	# inclinacion del dash en ese tramo, igual que en gameplay real.
	var bop_horizontal := Vector3(dash_dir.x, 0.0, dash_dir.z)
	var bop_dir := bop_horizontal.normalized() if bop_horizontal.length_squared() > 0.0001 else Vector3.ZERO
	points.append_array(_sample_ballistic_arc(dash_end, bop_dir, dash_bop_forward_speed, dash_vertical_bop_speed))
	_dash_trajectory = _build_trajectory_tube(points, World.COLOR_TRAVERSAL_DASH, World.COLOR_TRAVERSAL_DASH_EMISSION)

## Trayectoria completa del launch: la parabola que describen launch_distance / launch_apex_height /
## launch_duration, ya con la gravedad propia del arco y el frenado del momentum aplicados.
## La direccion real en gameplay depende del input del jugador (last_move_dir); el preview asume
## fija la cara -Z del bloque, la misma convencion que ya usa el dash, solo para poder dibujar
## algo util en el editor.
func _build_launch_trajectory() -> void:
	var origin := to_global(Vector3(0.0, _body_center.y, 0.0))
	var forward := -global_transform.basis.z
	var horizontal_dir := Vector3(forward.x, 0.0, forward.z)
	if horizontal_dir.length_squared() < 0.0001:
		horizontal_dir = Vector3.FORWARD
	else:
		horizontal_dir = horizontal_dir.normalized()
	var points := PackedVector3Array([origin])
	# Se dibuja la velocidad YA recortada por el techo del player: el preview tiene que mostrar el
	# arco que el jugador va a volar de verdad, no el que el bloque querría.
	points.append_array(_sample_ballistic_arc(origin, horizontal_dir,
			_launch_capped_horizontal_speed(), _launch_vertical_speed(), _launch_arc_gravity()))
	# Cuando el techo recorta, el tubo se pinta AMARILLO (el color de aviso del proyecto, el mismo
	# del stun) en vez de rojo: es la señal de que el bloque no puede cumplir la distancia pedida y
	# hay que bajar la distancia, subir la duración o subir momentum_max_speed en PlayerTuning.
	var color := World.COLOR_TRAVERSAL_LAUNCH
	var emission := World.COLOR_TRAVERSAL_LAUNCH_EMISSION
	if _launch_exceeds_momentum_cap():
		color = Color(1.0, 0.85, 0.15)
		emission = Color(1.0, 0.65, 0.05)
		push_warning("TraversalBlock '%s': el launch pide %.1f m/s pero el techo del player (momentum_max_speed) es %.1f. La distancia real va a ser menor que launch_distance." % [
				name, _launch_horizontal_speed(), _launch_capped_horizontal_speed()])
	_launch_trajectory = _build_trajectory_tube(points, color, emission)

## Muestrea una parabola balistica desde `start` hasta que vuelve a esa altura, leyendo gravedad
## y frenado de momentum en vivo de tuning.player_tuning (ver _trajectory_gravity /
## _trajectory_horizontal_decay). No incluye el punto inicial (el llamador ya lo tiene). Sin
## impulso vertical o sin PlayerTuning asignado no hay forma de cerrar la parabola, asi que no
## dibuja nada.
## `arc_gravity` en 0 usa la gravedad global del player (el caso del bop del dash, que cae con la
## gravedad normal). El launch pasa la suya, que es la que hace que su arco sea el del inspector.
func _sample_ballistic_arc(start: Vector3, horizontal_dir: Vector3, h_speed: float, v_speed: float,
		arc_gravity := 0.0) -> PackedVector3Array:
	var points := PackedVector3Array()
	var gravity := arc_gravity if arc_gravity < 0.0 else _trajectory_gravity()
	if gravity >= 0.0 or v_speed <= 0.0:
		return points
	var t_total := -2.0 * v_speed / gravity
	var segments := maxi(tuning.trajectory_segments, 1)
	for i in range(1, segments + 1):
		var t := t_total * float(i) / float(segments)
		var vertical := v_speed * t + 0.5 * gravity * t * t
		var offset := horizontal_dir * _horizontal_distance(h_speed, t) + Vector3(0.0, vertical, 0.0)
		points.append(start + offset)
	return points

## Distancia horizontal recorrida en `t` segundos con velocidad inicial `h_speed` que frena
## linealmente a _trajectory_horizontal_decay() m/s^2 (integra Player._bleed_momentum, que usa
## move_toward: la velocidad baja pareja hasta 0 y se queda ahi, nunca reversa).
func _horizontal_distance(h_speed: float, t: float) -> float:
	var decay := _trajectory_horizontal_decay()
	if decay <= 0.0:
		return h_speed * t
	var t_stop := h_speed / decay
	if t <= t_stop:
		return h_speed * t - 0.5 * decay * t * t
	return h_speed * t_stop - 0.5 * decay * t_stop * t_stop

## 0.0 (parabola degenerada, _sample_ballistic_arc no dibuja nada) si no hay PlayerTuning
## asignado en tuning.player_tuning.
func _trajectory_gravity() -> float:
	if tuning.player_tuning == null:
		return 0.0
	return tuning.player_tuning.gravity

## Mismo calculo que Player._bleed_momentum en el aire: move_speed / momentum_bleed_seconds_per_unit
## da el rate base, escalado por momentum_bleed_air (siempre airborne durante el arco).
func _trajectory_horizontal_decay() -> float:
	var t := tuning.player_tuning
	if t == null:
		return 0.0
	var rate := t.move_speed / maxf(0.001, t.momentum_bleed_seconds_per_unit)
	return rate * t.momentum_bleed_air

## Tubo generico para dibujar una polilinea 3D en el viewport del editor: un CylinderMesh por
## segmento, mismo patron que _build_dash_arrow. `top_level = true` porque los puntos ya vienen
## en espacio global (no hay que heredar la rotacion del bloque de nuevo).
func _build_trajectory_tube(points: PackedVector3Array, color: Color, emission: Color) -> Node3D:
	var container := Node3D.new()
	add_child(container)
	container.top_level = true
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(color, tuning.trajectory_alpha)
	material.emission_enabled = true
	material.emission = emission
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		var segment_dir := b - a
		var length := segment_dir.length()
		if length < 0.001:
			continue
		var segment := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = tuning.trajectory_line_radius
		mesh.bottom_radius = tuning.trajectory_line_radius
		mesh.height = length
		segment.mesh = mesh
		segment.set_surface_override_material(0, material)
		segment.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		container.add_child(segment)
		segment.global_transform = Transform3D(
				Basis(Quaternion(Vector3.UP, segment_dir.normalized())), a + segment_dir * 0.5)
	return container

func _update_glow() -> void:
	if World.now() - _last_hit_time < hit_cooldown:
		_set_glow_off()
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var proximity := 0.0
	if player != null and tuning.proximity_radius > 0.0:
		var distance := global_position.distance_to(player.global_position)
		proximity = clampf(1.0 - distance / tuning.proximity_radius, 0.0, 1.0)
	var energy := lerpf(tuning.glow_min_energy, tuning.glow_max_energy, proximity)
	for material in _segment_materials:
		_set_segment_energy(material, energy)
	# La luz real sigue la misma proximidad: apagada de lejos, prende al acercarse.
	if _light != null:
		_light.light_energy = lerpf(0.0, tuning.light_energy_max, proximity)
	# El derrame hacia abajo sigue la MISMA proximidad que la emision y la omni: apagado de
	# lejos, prende al acercarse. Las particulas dejan de emitir fuera del radio para no
	# pagar simulacion de bloques que el jugador ni ve.
	var down_energy := lerpf(tuning.down_light_min_energy, tuning.down_light_max_energy, proximity)
	for light in _down_lights:
		light.light_energy = down_energy
	for material in _down_particle_materials:
		material.emission_energy_multiplier = energy
	var emitting := proximity > 0.0
	for particles in _down_particles:
		particles.emitting = emitting
	_update_tethers(player, proximity)

## Tiende la cinta de cada feature hasta el jugador. Conecta punta a punta apenas entra al radio:
## lo que sube con la proximidad es la INTENSIDAD (brillo y opacidad), no el largo. Fuera del radio
## (proximity 0) no hay cinta.
##
## Cada cinta nace en la superficie del gajo de SU feature, no en el centro del bloque: es lo que
## hace que un bloque con dos features tienda dos cintas separadas en vez de dos superpuestas.
func _update_tethers(player: Node3D, proximity: float) -> void:
	if _tethers.is_empty():
		return
	if player == null or proximity <= 0.0:
		for tether in _tethers:
			tether.clear_tether()
		return
	var target := player.global_position + Vector3(0.0, tuning.tether_player_offset_y, 0.0)
	var intensity := lerpf(tuning.tether_min_intensity, tuning.tether_max_intensity, proximity)
	var space := get_world_3d().direct_space_state
	var count := _tethers.size()
	for i in range(count):
		var dir := _segment_direction(i, count)
		var origin := to_global(_body_center + Vector3(dir.x, 0.0, dir.y) * _body_radius)
		_tethers[i].update_tether(origin, _clip_to_walls(space, origin, target), intensity)

## Recorta el destino de una cinta contra la geometria del nivel: con una pared en el medio, la cinta
## muere ahi en vez de atravesarla. El corte lo decide el BLOQUE y no VfxTether a proposito: la capa
## visual traduce estados ya resueltos y no consulta el mundo (ver la nota VFX de la boveda).
##
## Solo mira LAYER_WORLD. El jugador, los enemigos y las hurtbox no cortan el vinculo: la cinta VA
## hacia el jugador, asi que chocar contra el seria cortarla siempre justo antes de llegar.
func _clip_to_walls(space: PhysicsDirectSpaceState3D, from: Vector3, target: Vector3) -> Vector3:
	if not tuning.tether_blocked_by_walls:
		return target
	var query := PhysicsRayQueryParameters3D.create(from, target, World.LAYER_WORLD)
	# Sin esto el rayo choca contra el propio bloque apenas el jugador esta del lado opuesto al gajo
	# (el rayo lo cruza de lado a lado) y la cinta se corta contra si misma.
	query.exclude = _own_collider_rids
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return target
	var contact: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	return contact + normal * tuning.tether_wall_margin

## Apaga emision, luz real, luces de derrame y particulas sin importar la proximidad: es el
## aviso visual de que el bloque esta en `hit_cooldown` y no va a responder a un golpe todavia.
func _set_glow_off() -> void:
	for material in _segment_materials:
		_set_segment_energy(material, 0.0)
	if _light != null:
		_light.light_energy = 0.0
	for light in _down_lights:
		light.light_energy = 0.0
	for material in _down_particle_materials:
		material.emission_energy_multiplier = 0.0
	for particles in _down_particles:
		particles.emitting = false
	for tether in _tethers:
		tether.clear_tether()

func _feature_colors() -> Array[Color]:
	var colors: Array[Color] = []
	if enable_launch:
		colors.append(World.COLOR_TRAVERSAL_LAUNCH)
	if enable_dash:
		colors.append(World.COLOR_TRAVERSAL_DASH)
	if enable_meter:
		colors.append(World.COLOR_TRAVERSAL_METER)
	if enable_action_curse:
		colors.append(World.COLOR_TRAVERSAL_CURSE)
	if enable_world_switch:
		colors.append(World.world_color(World.opposite_world(WorldManager.current)))
	return colors

func _feature_emissions() -> Array[Color]:
	var colors: Array[Color] = []
	if enable_launch:
		colors.append(World.COLOR_TRAVERSAL_LAUNCH_EMISSION)
	if enable_dash:
		colors.append(World.COLOR_TRAVERSAL_DASH_EMISSION)
	if enable_meter:
		colors.append(World.COLOR_TRAVERSAL_METER_EMISSION)
	if enable_action_curse:
		colors.append(World.COLOR_TRAVERSAL_CURSE_EMISSION)
	if enable_world_switch:
		colors.append(World.world_emission(World.opposite_world(WorldManager.current)))
	return colors

func _average_feature_color(colors: Array[Color]) -> Color:
	if colors.is_empty():
		return Color.WHITE
	var blended := Color(0.0, 0.0, 0.0)
	for color in colors:
		blended += color
	return blended / float(colors.size())

@tool
class_name MovingPlatform
extends AnimatableBody3D
const ACTIVATION_POINTER_SCRIPT := preload("res://visual/activation_pointer.gd")
## Plataforma de greybox que viaja entre su posición inicial y `direction`.
## La línea turquesa y sus extremos aparecen únicamente en el editor.
##
## Puede moverse sola (default) o quedarse esperando al Brazo: con `needs_activation` la plataforma
## arranca quieta y se prende cuando el jugador usa su interruptor — cualquier ArmInteractable
## (ver obsidian/Gameplay/Brazo/brazo-interactuables), porque lo único que escucha es su señal
## `interacted`. Ese interruptor puede ser el que trae PEGADO (`has_self_activation`, el hijo que
## viaja con ella) o uno externo del nivel (`activator`). Encendida echa un chorro de partículas
## hacia arriba, que es como se lee de lejos que está viva.

## La plataforma se prendió o se apagó. Lo emite tanto el interactuable como `set_active`.
signal activation_changed(active: bool)

## Las mismas cuatro opciones de mundo que la pared de pinchos (ver `SpikeWall.WorldMode`): que la
## plataforma y el hazard se configuren igual es parte de que el nivel se lea igual.
enum WorldMode { BOTH, LIVING, DEAD, TIMED }

@export_group("Movimiento")
## Metros por segundo mientras la plataforma recorre un tramo.
@export_range(0.01, 100.0, 0.01, "suffix:m/s") var speed: float = 4.0:
	set(value):
		speed = maxf(0.01, value)

## Segundos de espera al llegar a cada extremo de la trayectoria.
@export_range(0.0, 30.0, 0.05, "suffix:s") var pause_between_trips: float = 0.5

## Ciclos completos ida y vuelta antes de detenerse. Se ignora si `moves_forever` está activo.
@export_range(1, 100, 1, "or_greater") var trip_count: int = 1

## Si está activo, la plataforma repite indefinidamente el ciclo ida y vuelta.
@export var moves_forever: bool = true

## Eje local hacia el que viaja la plataforma. Su longitud no afecta la distancia.
@export var direction: Vector3 = Vector3.FORWARD:
	set(value):
		direction = value
		_refresh_editor_trajectory()

## Metros que recorre la plataforma desde el origen hasta el extremo.
@export_range(0.0, 500.0, 0.1, "suffix:m") var distance: float = 12.0:
	set(value):
		distance = maxf(0.0, value)
		_refresh_editor_trajectory()

@export_group("Activacion")
## Apagado (default) la plataforma se mueve sola desde el primer frame, como siempre.
## Encendido queda quieta hasta que el Brazo use su interruptor: es el interruptor del nivel.
@export var needs_activation: bool = false:
	set(value):
		needs_activation = value
		_refresh_self_activator()
		update_configuration_warnings()

## Encendido usa el interactuable PEGADO a la plataforma —el primer ArmInteractable hijo de la
## escena, que viaja con ella— y se ignora `activator`. Apagado ese hijo se esconde y deja de existir
## para el Brazo, y quien la prende es el `activator` externo que elijas.
##
## Es la diferencia entre un interruptor que te llevás puesto y uno que quedó en la otra punta del
## nivel: la plataforma soporta las dos, pero solo una a la vez.
@export var has_self_activation: bool = false:
	set(value):
		has_self_activation = value
		_refresh_self_activator()
		update_configuration_warnings()

## Interactuable EXTERNO del Brazo que la prende: un ArmGrabPoint, el bloque fucsia genérico, lo que
## sea. Solo se escucha su señal `interacted`, así que sirve cualquier ArmInteractable de la escena.
## Se ignora mientras `has_self_activation` esté encendido.
@export var activator: ArmInteractable:
	set(value):
		activator = value
		update_configuration_warnings()

## Cada uso del interactuable alterna prendido/apagado. Apagado, el primer tap la prende y ya no hay
## forma de frenarla: es la palanca de un solo sentido.
@export var interaction_toggles: bool = true

## Estado con el que nace cuando `needs_activation` está activo. Apagado = espera el primer tap.
@export var starts_active: bool = false

## Segundos entre prenderse y empezar a moverse. La plataforma ya está encendida durante esa espera
## —brilla y echa partículas—, solo no viaja todavía: es el respiro que deja ver que el tap hizo
## efecto antes de que el cuerpo se mueva.
@export_range(0.0, 30.0, 0.05, "suffix:s") var time_till_start: float = 1.0

## Al prenderse, la cámara GIRA en torno al jugador hasta apuntar a la plataforma y vuelve sola (ver
## `CameraRig.focus_on_node`). No viaja hasta acá: orbita al jugador, que nunca sale del cuadro.
## Es lo que hace legible un interruptor lejano: prendés algo que no tenés en pantalla y lo ves.
@export var camera_focus_on_activate: bool = false

## Segundos que tarda la cámara en completar el giro, esté la plataforma donde esté. Es tiempo y no
## velocidad angular: girar media vuelta dura lo mismo que corregir unos pocos grados.
@export_range(0.1, 10.0, 0.05, "suffix:s") var camera_focus_travel: float = 2.0

@export_group("Señal al activar")
## Muestra una flecha temporal sobre el jugador que apunta a esta plataforma al prenderse.
@export var show_activation_pointer := true
## Segundos que la flecha permanece visible. No afecta la espera ni el movimiento de la plataforma.
@export_range(0.1, 10.0, 0.05, "suffix:s") var activation_pointer_duration := 2.5

@export_group("Mundo")
## En que mundo existe la plataforma. Ambos no se quema ni cambia de colision. Intermitente alterna
## entre vivo y muerto sola, sin tocar el mundo de nadie: cada vuelta se barre con su propia onda de
## world burn. Misma tabla que la pared de pinchos (ver `SpikeWall.world`).
@export_enum("Ambos", "Vivo", "Muerto", "Intermitente") var world: int = 0

## Solo Intermitente: en que mundo arranca. Desde ahi alterna sola.
@export_enum("Vivo", "Muerto") var blink_start_world: int = 0

## Solo Intermitente: segundos que pasa en cada mundo. Es un unico intervalo, parejo en los dos
## lados — la plataforma esta presente tanto tiempo como ausente.
@export_range(0.1, 30.0, 0.05, "suffix:s") var blink_interval: float = 3.0

## Solo Intermitente: velocidad del frente de SU onda de burn, en m/s. Mas alto = aparece de golpe;
## mas bajo = el fuego la cruza despacio y se ve venir.
@export_range(0.5, 80.0, 0.5, "suffix:m/s") var blink_burn_speed: float = 12.0

@export_group("Presentacion")
## Color de ENCENDIDA: lo hablan las partículas y el brillo de la mesh. El default es el verde de
## TRAVERSAL (`World.COLOR_TRAVERSAL_DASH`), el mismo que el dash, el bloque verde y la estela del
## sprint: la plataforma prendida pertenece a ese vocabulario. No se hardcodea el tono acá — sale de
## World, como toda pieza de la convención.
@export var particle_color: Color = World.COLOR_TRAVERSAL_DASH:
	set(value):
		particle_color = value
		_apply_particle_look()
		_apply_glow_look()

## Valle y cresta del LATIDO de la mesh prendida. El brillo no se queda quieto: va y viene entre los
## dos, que es lo que hace que la plataforma se lea viva y no simplemente iluminada. Los dos en el
## mismo valor = brillo constante. Apagada la emisión siempre es 0, sin importar el mínimo.
@export_range(0.0, 16.0, 0.1) var glow_min_energy: float = 0.8:
	set(value):
		glow_min_energy = maxf(0.0, value)
		_apply_glow_look()

@export_range(0.0, 16.0, 0.1) var glow_max_energy: float = 3.5:
	set(value):
		glow_max_energy = maxf(0.0, value)
		_apply_glow_look()

## Latidos por segundo. Es el mismo reloj que el borde del cuerpo fuera de mundo
## (`WorldMembership.other_world_pulse_speed`): una senoide, no un parpadeo.
@export_range(0.05, 8.0, 0.05, "suffix:/s") var glow_pulse_speed: float = 0.8

## Segundos del fundido entre apagada y prendida. Es lo que convierte el encendido en un gesto que
## se ve; en 0 la mesh cambia de golpe.
@export_range(0.0, 3.0, 0.01, "suffix:s") var glow_fade_duration: float = 0.35

@export_group("Particulas")
## Chorro de partículas hacia arriba mientras la plataforma está encendida. En el editor emite
## siempre, para poder tunearlo viéndolo sin entrar a jugar.
@export var emits_particles: bool = true:
	set(value):
		emits_particles = value
		_apply_particle_look()

## Cuántas motas vivas a la vez.
@export_range(1, 512, 1) var particle_amount: int = 48:
	set(value):
		particle_amount = maxi(1, value)
		_apply_particle_look()

## Segundos que vive cada mota: cuánto sube antes de apagarse.
@export_range(0.1, 8.0, 0.05, "suffix:s") var particle_lifetime: float = 1.1:
	set(value):
		particle_lifetime = maxf(0.1, value)
		_apply_particle_look()

## Velocidad de subida de las motas, en metros por segundo.
@export_range(0.1, 30.0, 0.1, "suffix:m/s") var particle_speed: float = 3.5:
	set(value):
		particle_speed = maxf(0.1, value)
		_apply_particle_look()

## Largo de cada mota, en metros. El ancho sale de acá también, en proporción fija.
@export_range(0.02, 3.0, 0.01, "suffix:m") var particle_size: float = 0.32:
	set(value):
		particle_size = maxf(0.02, value)
		_apply_particle_look()

@export_group("Editor")
## Muestra la línea de trayectoria y los dos marcadores cuando la escena no está ejecutándose.
@export var show_trajectory: bool = true:
	set(value):
		show_trajectory = value
		_refresh_editor_trajectory()

var _origin: Vector3
var _heading_to_end := true
var _completed_cycles := 0
var _pause_remaining := 0.0
var _active := true

## Interruptor pegado a la plataforma, cacheado (ver `_self_activator`).
var _self_switch: ArmInteractable

var _trajectory_mesh: MeshInstance3D
var _particles: GPUParticles3D
## Materiales de world burn de la mesh, uno por superficie: son propios de esta instancia (dos
## plataformas comparten el material de la escena, encender una encendería las dos) y además son
## los que la onda del switch barre. El brillo de encendida va por su `extra_emission`.
var _burn_materials: Array[ShaderMaterial] = []
## Afiliación de mundo de la plataforma. Es opcional: sin el nodo hijo la plataforma existe siempre,
## como antes de que el mundo la tocara.
var _membership: WorldMembership
## Cuán encendida está la mesh (0 apagada, 1 prendida). Es SOLO el fundido de la activación: el
## latido va aparte y se multiplica por esto, así que prenderse es un fundido y no un salto, y
## apagarse baja el latido a cero en vez de cortarlo en seco.
var _glow_blend := 0.0

func _ready() -> void:
	collision_layer = World.LAYER_WORLD
	sync_to_physics = true
	_origin = global_position
	_active = not needs_activation or starts_active
	_ensure_trajectory_mesh()
	_refresh_editor_trajectory()
	_ensure_particles()
	_apply_particle_look()
	_refresh_self_activator()
	if Engine.is_editor_hint():
		return
	# El vestido de burn se arma solo en juego: en el editor habría que pisarle los materiales a la
	# instancia, y eso ensucia la escena guardada. El preview del editor son las partículas.
	_setup_world_burn()
	_glow_blend = 1.0 if _active else 0.0
	_apply_glow_look()
	var switch := resolved_activator()
	if needs_activation and switch != null:
		switch.interacted.connect(_on_activator_interacted)

func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _burn_materials.is_empty():
		return
	var goal := 1.0 if _active else 0.0
	if not is_equal_approx(_glow_blend, goal):
		if glow_fade_duration <= 0.0:
			_glow_blend = goal
		else:
			_glow_blend = move_toward(_glow_blend, goal, delta / glow_fade_duration)
	elif goal <= 0.0:
		return  # apagada y ya en cero: no hay latido que animar
	_apply_glow_look()

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or not _is_running():
		return
	if _pause_remaining > 0.0:
		_pause_remaining = maxf(0.0, _pause_remaining - delta)
		return

	var target := _end_position() if _heading_to_end else _origin
	global_position = global_position.move_toward(target, speed * delta)
	if global_position.is_equal_approx(target):
		_on_endpoint_reached()

## Velocidad lineal actual para que quien salta desde la plataforma herede su inercia.
func travel_velocity() -> Vector3:
	if Engine.is_editor_hint() or not _is_running() or _pause_remaining > 0.0:
		return Vector3.ZERO
	var target := _end_position() if _heading_to_end else _origin
	var travel := target - global_position
	return travel.normalized() * speed if travel.length_squared() > 0.000001 else Vector3.ZERO

## True si la plataforma está prendida. Sin `needs_activation` siempre lo está.
func is_active() -> bool:
	return _active

## Prende o apaga la plataforma. Apagada congela donde quedó: al volver a prenderse sigue el tramo
## que estaba haciendo, no vuelve al origen.
##
## Prenderla NO la larga de una: primero corre su `time_till_start`. Durante esa espera la plataforma
## ya está encendida —brilla y echa partículas— y, si `camera_focus_on_activate` está activo, la
## cámara se va a mirarla. Sin ese respiro el tap y el arranque caen en el mismo frame y no se lee
## ninguno de los dos.
func set_active(value: bool) -> void:
	if _active == value:
		return
	_active = value
	if _active:
		_pause_remaining = time_till_start
		_show_activation_pointer()
		_focus_camera()
	_refresh_particles()
	activation_changed.emit(_active)

## Gira la cámara a mirar el encendido y la trae de vuelta justo cuando la plataforma arranca: el
## sostén es lo que queda de `time_till_start` DESPUÉS del giro. Con una espera más corta que el giro
## el sostén es cero y la cámara pega la vuelta apenas llega — la plataforma ya está andando.
func _focus_camera() -> void:
	if not camera_focus_on_activate:
		return
	var rig := get_tree().get_first_node_in_group("camera_rig") as CameraRig
	if rig == null:
		return
	rig.focus_on_node(self, camera_focus_travel, maxf(0.0, time_till_start - camera_focus_travel))

## Señala el resultado del tap sin sacar la cámara del jugador. El indicador sigue al jugador,
## así que conserva la dirección correcta aunque el jugador se mueva durante el feedback.
func _show_activation_pointer() -> void:
	if not show_activation_pointer:
		return
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		return
	var pointer: Node = ACTIVATION_POINTER_SCRIPT.new()
	pointer.call("setup", player, self, particle_color, activation_pointer_duration)
	player.add_child(pointer)

func _on_activator_interacted(_by: Node) -> void:
	set_active(not _active if interaction_toggles else true)

func _get_configuration_warnings() -> PackedStringArray:
	if not needs_activation:
		return PackedStringArray()
	if has_self_activation and _self_activator() == null:
		return PackedStringArray([
			"has_self_activation está activo pero la plataforma no tiene ningún ArmInteractable hijo "
			+ "que haga de interruptor pegado."
		])
	if not has_self_activation and activator == null:
		return PackedStringArray([
			"needs_activation está activo pero no hay activator: nada puede prender la plataforma. "
			+ "Elegí uno externo o prendé has_self_activation para usar el que trae pegado."
		])
	return PackedStringArray()

## El interruptor que manda: el pegado a la plataforma con `has_self_activation`, o el externo.
func resolved_activator() -> ArmInteractable:
	return _self_activator() if has_self_activation else activator

## Primer ArmInteractable hijo directo: el interruptor que la plataforma trae pegado. Se busca por
## tipo y no por nombre para que se lo pueda renombrar o cambiar por otro interactuable sin tocar
## código. Sin hijo así, devuelve null y el warning del editor lo avisa.
func _self_activator() -> ArmInteractable:
	if is_instance_valid(_self_switch):
		return _self_switch
	_self_switch = null
	for child in get_children():
		var interactable := child as ArmInteractable
		if interactable != null:
			_self_switch = interactable
			break
	return _self_switch

## El interruptor pegado solo se ve cuando la plataforma realmente lo usa: sin `needs_activation` no
## hay nada que prender, y con `has_self_activation` apagado el que manda es el externo. Escondido no
## solo desaparece de la vista — `ArmInteractable.can_interact` descarta lo invisible, así que
## tampoco se lo puede usar ni lo marca el punto morado del brazo.
func _refresh_self_activator() -> void:
	if not is_node_ready():
		return
	var switch := _self_activator()
	if switch != null:
		switch.visible = needs_activation and has_self_activation

## Prendida, con ciclos por delante y con un recorrido real que hacer.
func _is_running() -> bool:
	if not _active or _has_finished():
		return false
	return not direction.is_zero_approx() and not is_zero_approx(distance)

func _end_position() -> Vector3:
	return _origin + global_transform.basis * _travel_offset()

func _has_finished() -> bool:
	return not moves_forever and _completed_cycles >= trip_count

func _on_endpoint_reached() -> void:
	if _heading_to_end:
		_heading_to_end = false
	else:
		_heading_to_end = true
		_completed_cycles += 1
	_pause_remaining = pause_between_trips
	if _has_finished():
		_refresh_particles()

## Viste la mesh con `world_burn.gdshader` (por instancia: dos plataformas comparten el material de
## la escena, encender una encendería las dos) y le conecta la afiliación de mundo al hijo
## `WorldMembership`. El brillo de encendida ya no vive en un StandardMaterial3D: va por el
## `extra_emission` del shader, que es lo que le permite latir Y quemarse con el switch a la vez.
##
## La pieza de referencia es `SpikeWall`: mismo reparto de trabajo, mismos knobs.
func _setup_world_burn() -> void:
	_membership = get_node_or_null("WorldMembership") as WorldMembership
	_burn_materials = WorldBurnPaint.apply(self, _burn_affiliation())
	if _membership == null:
		return
	_membership.mode = _membership_mode()
	_membership.affiliation = _membership_affiliation()
	# La plataforma sigue viajando fuera de mundo: es un cuerpo, no un agente, y quien apaga su
	# colisión es la membresía por sus propios shapes.
	_membership.other_world_echo_enabled = true
	_membership.other_world_echo_tail_distance = WorldBurnPaint.tail_distance(self)
	if world == WorldMode.TIMED:
		# Se voltea sola, así que la onda global del switch no la barre nunca: se barre con la suya.
		# Sin esto aparecería y desaparecería de golpe.
		_membership.shift_interval = blink_interval
		_membership.local_burn_enabled = true
		_membership.local_burn_speed = blink_burn_speed
		_membership.changed.connect(_on_membership_changed)
	_membership.refresh()  # el _ready del módulo ya corrió con la afiliación vieja

## Solo la intermitente lo necesita: repinta al color del mundo nuevo sin recrear materiales
## (recrearlos dejaría a WorldMembership barriendo materiales viejos).
func _on_membership_changed(_active: bool) -> void:
	WorldBurnPaint.recolor(_burn_materials, World.world_color(_membership.affiliation))

func _burn_affiliation() -> int:
	return WorldBurnPaint.AFFILIATION_BOTH if world == WorldMode.BOTH else int(_membership_affiliation())

func _membership_mode() -> WorldMembership.Mode:
	match world:
		WorldMode.BOTH:
			return WorldMembership.Mode.BOTH
		WorldMode.TIMED:
			return WorldMembership.Mode.TIMED
		_:
			return WorldMembership.Mode.FIXED

func _membership_affiliation() -> World.Kind:
	if world == WorldMode.TIMED:
		return World.Kind.DEAD if blink_start_world == 1 else World.Kind.LIVING
	return World.Kind.DEAD if world == WorldMode.DEAD else World.Kind.LIVING

func _apply_glow_look() -> void:
	if _burn_materials.is_empty():
		return
	var beat := lerpf(glow_min_energy, glow_max_energy, _glow_pulse())
	WorldBurnPaint.set_emission(_burn_materials, particle_color, beat * _glow_blend)

## El latido, 0 en el valle y 1 en la cresta. Senoide sobre `World.now()` — el mismo reloj y la
## misma forma que el borde del cuerpo fuera de mundo (ver `WorldMembership._smoke_pulse`), para que
## las cosas que laten en este juego laten todas igual. Sobre el tiempo del mundo y no sobre un
## acumulador propio, así dos plataformas prendidas laten juntas en vez de cada una por su lado.
func _glow_pulse() -> float:
	return 0.5 + 0.5 * sin(World.now() * TAU * glow_pulse_speed)

## Emisor propio, armado por código: la caja de emisión sale del mesh de la instancia, así que una
## plataforma más grande echa el chorro en toda su cara sin tocar nada. No se guarda en la escena
## (no tiene owner), igual que la guía de trayectoria.
func _ensure_particles() -> void:
	if is_instance_valid(_particles):
		return
	_particles = GPUParticles3D.new()
	_particles.name = "TraversalParticles"
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# En coordenadas de mundo: las motas se quedan atrás mientras la plataforma viaja, que es lo que
	# convierte el chorro en estela en vez de en una columna pegada al cuerpo.
	_particles.local_coords = false
	_particles.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	add_child(_particles)

func _apply_particle_look() -> void:
	if not is_instance_valid(_particles):
		return
	var top := _platform_top()
	_particles.position = Vector3(0.0, top.y, 0.0)
	_particles.amount = particle_amount
	_particles.lifetime = particle_lifetime

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(top.x, 0.05, top.z)
	process.direction = Vector3.UP
	process.spread = 10.0
	process.initial_velocity_min = particle_speed * 0.55
	process.initial_velocity_max = particle_speed
	process.gravity = Vector3.ZERO
	process.damping_min = 0.4
	process.damping_max = 1.2
	process.scale_min = 0.55
	process.scale_max = 1.0
	process.color = particle_color
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	ramp.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var ramp_texture := GradientTexture1D.new()
	ramp_texture.gradient = ramp
	process.color_ramp = ramp_texture
	_particles.process_material = process

	var quad := QuadMesh.new()
	quad.size = Vector2(particle_size * 0.28, particle_size)
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.albedo_color = particle_color
	material.emission_enabled = true
	material.emission = particle_color
	material.emission_energy_multiplier = 3.0
	material.disable_receive_shadows = true
	quad.material = material
	_particles.draw_pass_1 = quad

	_refresh_particles()

## Media caja del mesh de la plataforma: X/Z son la mitad de su ancho (la caja de emisión) e Y es la
## cara de arriba, donde nace el chorro. Sin mesh cae a una plataforma de 1 m.
func _platform_top() -> Vector3:
	var mesh_node := get_node_or_null("Mesh") as MeshInstance3D
	if mesh_node == null or mesh_node.mesh == null:
		return Vector3(0.5, 0.5, 0.5)
	var aabb := mesh_node.transform * mesh_node.mesh.get_aabb()
	return Vector3(aabb.size.x * 0.5, aabb.end.y, aabb.size.z * 0.5)

func _refresh_particles() -> void:
	if not is_instance_valid(_particles):
		return
	_particles.visible = emits_particles
	# El chorro comunica que la plataforma está ENCENDIDA, no que ya se está desplazando. Debe
	# aparecer desde el tap y mantenerse durante `time_till_start` y las pausas de los extremos;
	# `_is_running()` lo apagaba precisamente durante esos momentos de feedback.
	_particles.emitting = emits_particles and (Engine.is_editor_hint() or _active)

func _ensure_trajectory_mesh() -> void:
	if _trajectory_mesh != null:
		return
	_trajectory_mesh = MeshInstance3D.new()
	_trajectory_mesh.name = "EditorTrajectory"
	_trajectory_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_trajectory_mesh)

func _refresh_editor_trajectory() -> void:
	if not is_instance_valid(_trajectory_mesh):
		return
	_trajectory_mesh.visible = Engine.is_editor_hint() and show_trajectory
	if not _trajectory_mesh.visible:
		return

	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	mesh.surface_add_vertex(Vector3.ZERO)
	mesh.surface_add_vertex(_travel_offset())
	_add_marker(mesh, Vector3.ZERO)
	_add_marker(mesh, _travel_offset())
	mesh.surface_end()

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.1, 0.95, 0.85, 1.0)
	material.emission_enabled = true
	material.emission = material.albedo_color
	material.no_depth_test = true
	mesh.surface_set_material(0, material)
	_trajectory_mesh.mesh = mesh

func _add_marker(mesh: ImmediateMesh, point: Vector3) -> void:
	const MARKER_SIZE := 0.45
	mesh.surface_add_vertex(point - Vector3.RIGHT * MARKER_SIZE)
	mesh.surface_add_vertex(point + Vector3.RIGHT * MARKER_SIZE)
	mesh.surface_add_vertex(point - Vector3.FORWARD * MARKER_SIZE)
	mesh.surface_add_vertex(point + Vector3.FORWARD * MARKER_SIZE)

func _travel_offset() -> Vector3:
	return direction.normalized() * distance

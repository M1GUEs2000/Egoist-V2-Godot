@tool
class_name FallingPlatform
extends AnimatableBody3D
## Plataforma de greybox que se cae bajo los pies. Antes de caer TIEMBLA durante `fall_delay`
## —el aviso, lo único que separa una trampa legible de una injusta— y recién entonces se suelta.
##
## Qué la suelta lo decide `activation`: con `TOUCH` espera a que el jugador la pise (la trampa que
## disparás vos) y con `ALWAYS` se cae sola, la toque alguien o no (el reloj que hay que leer de
## lejos para cruzar cuando toca).
##
## Con `returns` vuelve sola a su lugar después de `return_delay` (el ritmo de un circuito que se
## puede reintentar); apagado se cae una sola vez y no vuelve nunca: el puente de un solo uso.
##
## El temblor lo hace la MESH, no el cuerpo: el jugador parado encima no se sacude ni se despega del
## suelo mientras dura el aviso. Lo que se cae después sí es el cuerpo entero.

## Alguien la pisó y empezó el temblor.
signal shake_started()
## Se soltó y empezó a caer.
signal fell()
## Volvió a su lugar y es suelo otra vez. Nunca se emite con `returns` apagado.
signal restored()

enum State {
	IDLE,      ## En su lugar, esperando el disparo.
	SHAKING,   ## Disparada: tiembla y cuenta hacia la caída.
	FALLING,   ## Cayendo; ya no es suelo confiable.
	GONE,      ## Fuera de juego. Con `returns` cuenta hacia el regreso; sin él, es definitivo.
}

enum Activation {
	TOUCH,   ## Se cae porque la pisaste. Es una trampa: existe por tu culpa.
	ALWAYS,  ## Se cae sola, la pises o no. Es un reloj: existe aunque mires de lejos.
}

## Las mismas cuatro opciones de mundo que la pared de pinchos (ver `SpikeWall.WorldMode`): que la
## plataforma y el hazard se configuren igual es parte de que el nivel se lea igual.
enum WorldMode { BOTH, LIVING, DEAD, TIMED }

@export_group("Activacion")
## Qué suelta la plataforma. `TOUCH` (default) espera a que el jugador la pise: la trampa que
## disparás vos. `ALWAYS` la cae sola apenas está en su lugar, sin que nadie la toque — con `returns`
## eso la convierte en un ciclo que late solo, y el jugador tiene que leer el ritmo desde lejos y
## cruzar cuando toca.
@export var activation: Activation = Activation.TOUCH

@export_group("Caida")
## Segundos entre que la disparan y que se cae: con `TOUCH`, cuánto tarda en soltarse desde que la
## pisás. Tiembla durante toda esa espera, así que es la ventana de reacción del jugador — en 0 se
## suelta en el mismo frame y no hay aviso que leer.
@export_range(0.0, 10.0, 0.05, "suffix:s") var fall_delay: float = 0.7

## Aceleración de la caída, en m/s². Independiente de la gravedad del jugador a propósito: una
## plataforma que cae más lento que él se le escapa hacia arriba y se puede seguir pisando un rato.
@export_range(0.1, 100.0, 0.1, "suffix:m/s2") var fall_gravity: float = 24.0

## Metros que cae por debajo de su lugar antes de desaparecer. No es solo cuánto se ve caer: mientras
## cae sigue siendo un cuerpo sólido, así que también es cuánto estorba abajo.
@export_range(0.5, 200.0, 0.5, "suffix:m") var fall_depth: float = 18.0

@export_group("Regreso")
## Encendido la plataforma vuelve sola a su lugar y el circuito se puede reintentar. Apagado se cae
## una sola vez y no vuelve nunca: el camino que se gasta al usarlo.
@export var returns: bool = true

## Segundos entre que desaparece y que vuelve a estar en su lugar. Se ignora con `returns` apagado.
@export_range(0.0, 60.0, 0.05, "suffix:s") var return_delay: float = 2.5

## Segundos que dura el destello con el que reaparece: vuelve encendida en `warning_color` y se
## apaga. Es un aviso de "estoy de vuelta, ya se puede pisar", no una ventana — desde el primer
## frame del destello ya es suelo sólido.
@export_range(0.0, 3.0, 0.01, "suffix:s") var return_fade: float = 0.35

@export_group("Temblor")
## Metros que se desplaza la mesh en el pico del temblor. Es amplitud visual pura — la colisión no se
## mueve, así que subirlo no empuja al jugador.
@export_range(0.0, 1.0, 0.005, "suffix:m") var shake_amplitude: float = 0.09

## Sacudidas por segundo. Alto se lee como vibración eléctrica; bajo, como algo pesado que cede.
@export_range(0.5, 60.0, 0.5, "suffix:/s") var shake_frequency: float = 14.0

## Con qué fracción de la amplitud arranca el temblor. Menos de 1 hace que crezca durante la espera,
## y ese crecimiento es lo que avisa cuánto falta para que se suelte.
@export_range(0.0, 1.0, 0.05) var shake_ramp_start: float = 0.25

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
## Color del aviso: la emisión de la mesh sube hacia este tono mientras tiembla. El default es el
## amarillo de MALDICIÓN (`World.COLOR_TRAVERSAL_CURSE`), el vocabulario de lo que castiga si te
## quedás — la plataforma que se cae pertenece a esa familia, no a la del dash.
@export var warning_color: Color = World.COLOR_TRAVERSAL_CURSE:
	set(value):
		warning_color = value
		_apply_visual_look()

## Emisión de la mesh en el pico del temblor. En 0 la plataforma tiembla en silencio visual.
@export_range(0.0, 16.0, 0.1) var warning_energy: float = 3.0:
	set(value):
		warning_energy = maxf(0.0, value)
		_apply_visual_look()

@export_group("Disparador")
## Metros que sobresale la zona de pisada por encima de la cara superior. Cubre el margen del snap al
## suelo del jugador: muy chica y correr rápido por encima puede no dispararla.
@export_range(0.05, 3.0, 0.05, "suffix:m") var trigger_height: float = 0.6:
	set(value):
		trigger_height = maxf(0.05, value)
		_apply_trigger_area()

var _origin: Vector3
var _state: State = State.IDLE
var _state_time := 0.0
var _fall_speed := 0.0

var _trigger_area: Area3D
var _trigger_shape: CollisionShape3D
var _mesh_node: MeshInstance3D
var _mesh_rest: Vector3
## Materiales de world burn de la mesh, uno por superficie: son propios de esta instancia y son los
## que la onda del switch barre. El aviso del temblor va por su `extra_emission`.
var _burn_materials: Array[ShaderMaterial] = []
## Afiliación de mundo. Opcional: sin el nodo hijo la plataforma existe siempre.
var _membership: WorldMembership
## Cuánto queda del destello de reaparición (1 recién vuelta, 0 apagado).
var _return_flash := 0.0
## Cuán encendido está el aviso (0 apagado, 1 pico del temblor).
var _warning_blend := 0.0

func _ready() -> void:
	collision_layer = World.LAYER_WORLD
	sync_to_physics = true
	_origin = global_position
	_mesh_node = get_node_or_null("Mesh") as MeshInstance3D
	if _mesh_node != null:
		_mesh_rest = _mesh_node.position
	_ensure_trigger_area()
	_apply_trigger_area()
	if Engine.is_editor_hint():
		return
	# El vestido de burn se arma solo en juego: en el editor habría que pisarle los materiales a la
	# instancia y eso ensucia la escena guardada.
	_setup_world_burn()
	_apply_visual_look()
	_trigger_area.body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	match _state:
		State.IDLE:
			_tick_idle()
		State.SHAKING:
			_tick_shake(delta)
		State.FALLING:
			_tick_fall(delta)
		State.GONE:
			_tick_gone(delta)
		_:
			pass

func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _burn_materials.is_empty() or _return_flash <= 0.0:
		return
	_return_flash = 0.0 if return_fade <= 0.0 else maxf(0.0, _return_flash - delta / return_fade)
	_apply_visual_look()

## True si la plataforma es suelo confiable ahora mismo: está en su lugar y nadie la pisó todavía.
func is_idle() -> bool:
	return _state == State.IDLE

## Estado actual, por si un nivel quiere encadenar algo a la caída sin escuchar las señales.
func state() -> State:
	return _state

## Arranca el temblor a mano, como si la hubieran pisado. Sirve para que otra cosa —un interruptor,
## una plataforma vecina— la suelte. No hace nada si ya se está cayendo o si ya cayó.
func trigger() -> void:
	if _state != State.IDLE:
		return
	_state = State.SHAKING
	_state_time = 0.0
	shake_started.emit()

## La devuelve a su lugar ahora mismo, sin esperar `return_delay` y aunque `returns` esté apagado.
func restore() -> void:
	_state = State.IDLE
	_state_time = 0.0
	_fall_speed = 0.0
	_warning_blend = 0.0
	global_position = _origin
	_reset_mesh_offset()
	_set_mesh_visible(true)
	collision_layer = World.LAYER_WORLD
	_return_flash = 1.0 if return_fade > 0.0 else 0.0
	_apply_visual_look()
	restored.emit()

## `ALWAYS` no espera a nadie: apenas la plataforma está en su lugar se suelta de nuevo. Se resuelve
## acá y no al restaurar para que valga igual en el primer frame de la partida que después de cada
## regreso — un solo camino, sin arranque especial.
func _tick_idle() -> void:
	if activation == Activation.ALWAYS:
		trigger()

func _on_body_entered(body: Node3D) -> void:
	if activation == Activation.TOUCH and body.is_in_group("player"):
		trigger()

func _tick_shake(delta: float) -> void:
	_state_time += delta
	var progress := 1.0 if fall_delay <= 0.0 else clampf(_state_time / fall_delay, 0.0, 1.0)
	_warning_blend = progress
	_apply_shake_offset(progress)
	_apply_visual_look()
	if _state_time >= fall_delay:
		_start_fall()

func _start_fall() -> void:
	_state = State.FALLING
	_state_time = 0.0
	_fall_speed = 0.0
	_warning_blend = 1.0
	_reset_mesh_offset()
	_apply_visual_look()
	fell.emit()

func _tick_fall(delta: float) -> void:
	_fall_speed += fall_gravity * delta
	global_position.y -= _fall_speed * delta
	if _origin.y - global_position.y >= fall_depth:
		_vanish()

## Al desaparecer el cuerpo VUELVE a su lugar escondido en vez de quedarse hundido abajo: así la zona
## de pisada —que viaja con él— está donde tiene que estar para saber si el sitio quedó despejado
## antes de reaparecer.
func _vanish() -> void:
	_state = State.GONE
	_state_time = 0.0
	_fall_speed = 0.0
	_warning_blend = 0.0
	global_position = _origin
	_set_mesh_visible(false)
	collision_layer = 0
	_apply_visual_look()

## Se esconde la MESH, no el cuerpo. `WorldMembership` es dueño de la visibilidad del cuerpo (la
## apaga y la prende al cruzar de mundo), así que apagar el nodo raíz acá se pelearía con él: un
## switch de mundo mientras la plataforma no está la haría reaparecer flotando y hueca.
func _set_mesh_visible(value: bool) -> void:
	if _mesh_node != null:
		_mesh_node.visible = value

func _tick_gone(delta: float) -> void:
	if not returns:
		return
	_state_time += delta
	if _state_time < return_delay:
		return
	# Reaparecer encima de alguien lo dejaría incrustado en la plataforma: si el sitio sigue ocupado,
	# se espera. El regreso se demora, nunca atrapa.
	if is_instance_valid(_trigger_area) and not _trigger_area.get_overlapping_bodies().is_empty():
		return
	restore()

func _apply_shake_offset(progress: float) -> void:
	if _mesh_node == null:
		return
	var amplitude := shake_amplitude * lerpf(clampf(shake_ramp_start, 0.0, 1.0), 1.0, progress)
	var phase := _state_time * TAU * shake_frequency
	_mesh_node.position = _mesh_rest + Vector3(
		sin(phase) * amplitude,
		sin(phase * 0.5) * amplitude * 0.3,
		sin(phase * 1.37 + 1.1) * amplitude,
	)

func _reset_mesh_offset() -> void:
	if _mesh_node != null:
		_mesh_node.position = _mesh_rest

## Viste la mesh con `world_burn.gdshader` y le conecta la afiliación de mundo al hijo
## `WorldMembership`. El aviso del temblor ya no vive en un StandardMaterial3D: va por el
## `extra_emission` del shader, que es lo que le permite avisar Y quemarse con el switch a la vez.
##
## La pieza de referencia es `SpikeWall`: mismo reparto de trabajo, mismos knobs.
func _setup_world_burn() -> void:
	_membership = get_node_or_null("WorldMembership") as WorldMembership
	_burn_materials = WorldBurnPaint.apply(self, _burn_affiliation())
	if _membership == null:
		return
	_membership.mode = _membership_mode()
	_membership.affiliation = _membership_affiliation()
	_membership.other_world_echo_enabled = true
	_membership.other_world_echo_tail_distance = WorldBurnPaint.tail_distance(self)
	if world == WorldMode.TIMED:
		# Se voltea sola, así que la onda global del switch no la barre nunca: se barre con la suya.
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

## Una sola emisión para dos cosas que nunca pasan juntas: el aviso que crece mientras tiembla y el
## destello con el que vuelve. Se toma la más fuerte en vez de sumarlas — sumadas, volver justo
## cuando algo la vuelve a pisar daría un pico que no significa nada.
func _apply_visual_look() -> void:
	if _burn_materials.is_empty():
		return
	var energy := warning_energy * maxf(_warning_blend, _return_flash)
	WorldBurnPaint.set_emission(_burn_materials, warning_color, energy)

## Zona de pisada armada por código: sale del mesh de la instancia, así que una plataforma más grande
## se dispara en toda su cara sin tocar nada. No se guarda en la escena (no tiene owner), igual que
## la guía de trayectoria de MovingPlatform.
func _ensure_trigger_area() -> void:
	if is_instance_valid(_trigger_area):
		return
	_trigger_area = Area3D.new()
	_trigger_area.name = "StepTrigger"
	_trigger_area.collision_layer = 0
	_trigger_area.collision_mask = World.LAYER_PLAYER
	_trigger_shape = CollisionShape3D.new()
	_trigger_shape.shape = BoxShape3D.new()
	_trigger_area.add_child(_trigger_shape)
	add_child(_trigger_area)

func _apply_trigger_area() -> void:
	if not is_instance_valid(_trigger_shape):
		return
	var top := _platform_top()
	var box := _trigger_shape.shape as BoxShape3D
	box.size = Vector3(maxf(0.1, top.x * 2.0), trigger_height, maxf(0.1, top.z * 2.0))
	_trigger_shape.position = Vector3(0.0, top.y + trigger_height * 0.5, 0.0)

## Media caja del mesh: X/Z son la mitad de su ancho e Y la cara de arriba, donde se pisa. Sin mesh
## cae a una plataforma de 1 m.
func _platform_top() -> Vector3:
	var mesh_node := get_node_or_null("Mesh") as MeshInstance3D
	if mesh_node == null or mesh_node.mesh == null:
		return Vector3(0.5, 0.5, 0.5)
	var aabb := mesh_node.transform * mesh_node.mesh.get_aabb()
	return Vector3(aabb.size.x * 0.5, aabb.end.y, aabb.size.z * 0.5)

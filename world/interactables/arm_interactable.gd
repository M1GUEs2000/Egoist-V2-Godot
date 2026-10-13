@tool
class_name ArmInteractable extends Node3D
## Objeto que se usa con el Brazo (ver obsidian/Gameplay/Brazo). No es un bloque de traversal: no
## teletransporta al jugador ni lo empuja — el brazo tira la cuerda y el objeto se activa cuando la
## punta llega.
##
## EL ALCANCE NO ES SUYO: lo pone el lock-on del Brazo, el mismo volumen que los filos
## (`ledge_lock_box_*`), y lo resuelve `PlayerArm._nearest_interactable`. El objeto solo dice si esta
## disponible —visible y sin cooldown—; donde y hacia donde hay que estar para usarlo es del brazo.
## Antes cada instancia declaraba su propia esfera de 1 a 20 m y por eso se usaba mires donde mires;
## ahora hay que apuntarle, y un interactuable siempre le gana al filo que tenga detras.
##
## Que HACE la interaccion no lo decide este nodo: emite `interacted(by)` y quien escuche (puerta,
## palanca, plataforma, ascensor...) hace lo suyo. Esta primera pasada es el objeto de prueba: el
## bloque fucsia que solo hace el fogonazo de su propia activacion.
##
## @tool para que el cuerpo se vea pintado en el viewport del editor; el gameplay corre normal (ver
## la guarda `Engine.is_editor_hint()`).

## Alguien uso el brazo sobre este objeto. `by` es el Player que lo activo.
signal interacted(by: Node)

## Segundos entre dos usos de ESTE objeto. Un tap durante el cooldown no hace nada (y el objeto se
## apaga mientras dura, igual que el bloque de traversal en `hit_cooldown`).
@export var interaction_cooldown := 0.6
@export_group("Marcador")
## Corrimiento fino del circulo, en metros y en ejes de MUNDO. Se pone por instancia, en la escena
## de cada uno.
##
## En cero el circulo ya cae solo donde corresponde —sobre el cuerpo, del lado en el que estas—, asi
## que esto es para corregir un caso puntual, no para colocarlo. Es de mundo y no local porque
## varios de estos nodos estan rotados 90 grados (el grab point mira hacia afuera de su pared) y un
## offset local saldria de costado.
@export var marker_offset := Vector3.ZERO
## Cuanto se agranda o achica el circulo en ESTE objeto. Multiplica al tamaño que ya trae el brazo
## para los interactuables (`ledge_marker_interactable_scale`), asi que 1 deja el de siempre.
@export_range(0.1, 6.0, 0.1) var marker_scale := 1.0

@export_group("Presentacion")
## Energia de emision del cuerpo SIN estar marcado por el brazo.
@export var glow_min_energy := 0.6
## Energia de emision del cuerpo MARCADO. Ya no interpola por distancia: con el alcance puesto en una
## caja, estar cerca no quiere decir nada — lo que hay que leer es "el brazo esta apuntando a esto".
@export var glow_max_energy := 3.5
## Pico de emision del fogonazo al usarse, y cuanto tarda en volver al brillo normal.
@export var flash_energy := 9.0
@export var flash_duration := 0.25

var _cooldown_until := -999.0
var _flash_until := -999.0
## Lo pone PlayerArm cada frame: este es el objeto que el lock-on tiene marcado.
var _marked := false
var _body_material: StandardMaterial3D
var _light: OmniLight3D

## Opcional como nodo de escena: una pieza que arma su cuerpo por codigo (ArmRailGrab) lo asigna
## ella misma antes de llamar a `super._ready()`.
@onready var _body: MeshInstance3D = get_node_or_null(^"Body")
## Opcional: a que mundo pertenece la pieza (ver `can_interact`).
@onready var _membership: WorldMembership = get_node_or_null(^"WorldMembership") as WorldMembership

func _ready() -> void:
	_paint_body()
	if Engine.is_editor_hint():
		return
	_setup_light()
	add_to_group("arm_interactable")  # PlayerArm me encuentra por aca

## Donde sale el circulo del brazo sobre este objeto, visto desde `from`.
##
## NO es un punto fijo: es el punto del CUERPO mas cercano a quien mira, asi que el circulo se
## desliza por el objeto siguiendo la altura y el costado del jugador en vez de quedarse clavado en
## un rincon. En una barra larga te acompaña a lo largo de la barra; en un cubo salta al borde que
## tenes enfrente. Es lo mismo que hacen los filos con su `closest_anchor`.
##
## Se resuelve encajando `from` dentro del AABB del cuerpo: eso da el punto de la caja mas cercano
## y garantiza que el circulo nunca se despegue del objeto.
## ponytail: el AABB alcanza porque estas piezas son cajas y barras. Una forma concreta pediria el
## punto mas cercano de la malla, que es otro precio.
func marker_position(from: Vector3) -> Vector3:
	if _body == null:
		return global_position + marker_offset
	return closest_bounds_point(from) + marker_offset

## La caja del cuerpo, en coordenadas de mundo. Es la FORMA que el lock-on mide para saber si el
## lock-on lo toca (ver PlayerArm._nearest_interactable) y de la que sale el punto del circulo.
##
## Se devuelve la caja y no un radio: una esfera envolvente exagera muchisimo en una pieza larga
## —la semidiagonal de una barra no tiene nada que ver con su grosor— y esas se ofrecian bastante
## antes de que el volumen las rozara.
func world_bounds() -> AABB:
	if _body == null:
		return AABB(global_position, Vector3.ZERO)
	return _body.global_transform * _body.get_aabb()

## El punto de la caja mas cercano a `point`.
func closest_bounds_point(point: Vector3) -> Vector3:
	var bounds := world_bounds()
	return Vector3(
			clampf(point.x, bounds.position.x, bounds.end.x),
			clampf(point.y, bounds.position.y, bounds.end.y),
			clampf(point.z, bounds.position.z, bounds.end.z))

## Donde nace el VFX del brazo al usarlo: el centro visible del cuerpo, no el pie del objeto.
func activation_point() -> Vector3:
	if _body == null:
		return global_position
	var aabb := _body.global_transform * _body.get_aabb()
	return aabb.get_center()

## True si el brazo puede usar este objeto AHORA: visible y sin cooldown. El alcance NO se pregunta
## aca — es del lock-on del brazo (ver PlayerArm._nearest_interactable). Lo invisible no existe para
## el brazo: es lo que le permite a un dueño (la MovingPlatform con su interruptor pegado) apagar un
## interactuable entero con solo esconderlo.
##
## Tampoco existe fuera de su mundo: si la pieza trae un `WorldMembership` hijo (lo pone el import de
## niveles de Blender, ver world/levels/level_import.gd), en el otro mundo se ve como cascara pero el
## brazo no la agarra. Sin ese hijo la pieza es de los dos mundos, como siempre.
func can_interact() -> bool:
	return is_visible_in_tree() and World.now() >= _cooldown_until \
			and (_membership == null or _membership.is_active)

## Lo llama PlayerArm con el objeto que el lock-on tiene marcado este frame.
func set_marked(marked: bool) -> void:
	_marked = marked

## Usa el objeto. Devuelve false si estaba en cooldown (el apreton se pierde, como en TraversalBlock).
## El efecto real lo decide quien escuche `interacted`; aca solo vive el feedback propio del objeto.
func interact(by: Node) -> bool:
	if World.now() < _cooldown_until:
		return false
	_cooldown_until = World.now() + interaction_cooldown
	_flash_until = World.now() + flash_duration
	interacted.emit(by)
	return true

func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_update_glow()

## Fucsia del proyecto (World.COLOR_ARM_INTERACT). El albedo va oscurecido y el encendido lo lleva
## la emision, igual que los gajos del bloque de traversal: de lejos el objeto se lee apagado.
func _paint_body() -> void:
	if _body == null:
		return
	_body_material = StandardMaterial3D.new()
	_body_material.albedo_color = World.COLOR_ARM_INTERACT.darkened(0.6)
	_body_material.emission_enabled = true
	_body_material.emission = World.COLOR_ARM_INTERACT_EMISSION
	_body_material.emission_energy_multiplier = glow_min_energy
	_body.set_surface_override_material(0, _body_material)

func _setup_light() -> void:
	_light = OmniLight3D.new()
	# Altura fija y no atada al marcador: el marcador ahora se mueve con el jugador y la luz del
	# objeto no tiene por que perseguirlo.
	_light.position = Vector3.UP * 0.8
	_light.light_color = World.COLOR_ARM_INTERACT_EMISSION
	_light.shadow_enabled = false
	_light.omni_range = 6.0
	add_child(_light)

## El objeto se enciende cuando el brazo lo tiene MARCADO y se apaga del todo en cooldown, igual que
## el bloque de traversal. Antes era un gradiente por cercania; con el alcance en un volumen la
## distancia dejo de significar nada, y lo unico que vale la pena leer es si te responde o no.
func _update_glow() -> void:
	var in_cooldown := World.now() < _cooldown_until
	var energy := glow_max_energy if _marked else glow_min_energy
	if World.now() < _flash_until:
		energy = flash_energy
	elif in_cooldown:
		energy = 0.0
	if _body_material != null:
		_body_material.emission_energy_multiplier = energy
	if _light != null:
		_light.light_energy = 0.0 if in_cooldown or not _marked else 2.0

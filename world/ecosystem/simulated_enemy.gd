class_name SimulatedEnemy
extends RefCounted
## Un enemigo cuando NO es un nodo: la ficha que existe siempre, esté el jugador cerca o en la
## otra punta del mapa.
##
## Es `RefCounted` y no `Node` a propósito, y es la decisión que sostiene todo el sistema. Un
## `Node` cuesta un lugar en el SceneTree, un RID, notificaciones del árbol y una llamada de
## proceso; mil de estos cuestan mil structs y nada más. En el momento en que esto extienda `Node`
## volvimos al problema original por la puerta de atrás.
##
## Guarda intención y no comportamiento: `intent` habla el MISMO vocabulario que
## `EnemyAIBlackboard.IntentKind`, así que al realizarse el cuerpo retoma el deseo tal cual, sin
## traducir entre dos idiomas. Ahí es donde estos sistemas se suelen pudrir.

var id: int
var position: Vector3
var health: float
var max_health: float
## `EnemyBase.Hostility`. Es identidad: decide con quién pelea acá y con quién peleará al despertar.
var hostility: int
## `World.Kind`. Sin esto, un enemigo del mundo muerto se realizaría en el vivo.
var world: int
## `EnemyAIBlackboard.IntentKind`.
var intent: int
var intent_point: Vector3
var dead := false

## El cuerpo prestado del pool mientras está despierto; `null` mientras duerme. Es la única
## referencia a un nodo que esta clase toca, y es temporal por definición.
var body: Node3D


func is_awake() -> bool:
	return body != null


## Vuelca al registro lo que cambió mientras fue un cuerpo de verdad.
##
## Esto corre al DORMIRSE, no al morir, y olvidarlo es el bug clásico del patrón: te alejás,
## volvés, y el enemigo al que le sacaste media vida está entero otra vez. No falla en voz alta —
## simplemente el mundo miente.
func absorb_from_body() -> void:
	if body == null:
		return
	position = body.global_position
	var h: Node = body.get_node_or_null("Health")
	if h != null:
		health = h.current
		max_health = h.max_health
		dead = dead or h.is_dead()
	var bb: Object = body.get("blackboard")
	if bb != null:
		intent = bb.get("navigation_intent_kind")
		intent_point = bb.get("navigation_intent_point")


## Escribe el registro sobre un cuerpo recién prestado.
##
## La salud se asigna directa en vez de pasar por `set_max(refill)`: un enemigo al que le pegaste
## y se durmió tiene que volver herido, y refill lo curaría justo en el viaje.
func apply_to_body() -> void:
	if body == null:
		return
	body.global_position = position
	var h: Node = body.get_node_or_null("Health")
	if h != null:
		h.max_health = max_health
		h.current = health
	if body.get("hostility") != null:
		body.set("hostility", hostility)
	var wm: Node = body.get_node_or_null("WorldMembership")
	if wm != null:
		wm.set("affiliation", world)
		# `affiliation` por código no re-evalúa sola: el módulo ya corrió su _ready con la
		# afiliación vieja. `refresh()` existe para exactamente este caso (ver SpikeWall).
		if wm.has_method("refresh"):
			wm.call("refresh")
	var bb: Object = body.get("blackboard")
	if bb != null:
		bb.set("navigation_intent_kind", intent)
		bb.set("navigation_intent_point", intent_point)

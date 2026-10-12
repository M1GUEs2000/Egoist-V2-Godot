extends Node
## Reparte el derecho a atacar entre los enemigos que pelean contra un mismo target (attack
## tokens). Autoload: AttackDirector.
##
## Sin el, cada enemigo atacaba cuando su propia cadencia lo dejaba: con varios cerca salian
## rafagas aleatorias. Ahora el enemigo PIDE un token antes de comprometerse (acercarse a pegar o
## lanzar el ataque) y lo suelta al terminar. Sin token orbita mas abierto y espera turno.
##
## Servicio fino a proposito: no decide QUE ataca nadie ni lo mueve. Solo contesta "si / todavia
## no". La decision sigue en GroundedEnemy; el que suelta el token es el propio enemigo.
##
## Pools por target y por familia (melee / ranged): dos tiradores no le roban el turno a un
## espadachin, y lo que pasa contra el jugador no afecta a una pelea entre enemigos.

## Un enemigo cuenta como "esperando turno" mientras siga pidiendo. Los enemigos piden en cada tick
## con la ventana abierta; si dejan de pedir (se fue, perdio el target, lo stunearon) salen solos
## de la fila en este lapso.
const WAITER_STALE_TIME := 0.25

const KIND_MELEE := &"melee"
const KIND_RANGED := &"ranged"

var tuning: AttackDirectorTuning = preload("res://data/attack_director_tuning.tres")

## enemy instance id -> {key, enemy, since}
var _holders := {}
## pool key -> {enemy instance id: World.now() de cuando empezo a esperar}
var _waiters := {}
## enemy instance id -> World.now() del ultimo pedido
var _waiter_seen := {}
## target instance id -> World.now() del ultimo disparo concedido
var _last_ranged_at := {}
## target instance id -> World.now() hasta el que no se conceden tokens nuevos
var _quiet_until := {}
## target instance id -> true si ya se engancho a su Health
var _watched_targets := {}

## Pide un token de `kind` contra `target`. true = puede comprometerse a atacar ahora. Pedirlo de
## nuevo teniendolo devuelve true sin gastar otro. Llamarlo en cada tick mientras se espera es lo
## esperado: asi el director sabe quien sigue en la fila.
func request(enemy: Node, kind: StringName, target: Node) -> bool:
	if enemy == null or target == null:
		return false
	if not tuning.enabled:
		return true
	var enemy_id := enemy.get_instance_id()
	var key := _pool_key(kind, target)
	var held: Dictionary = _holders.get(enemy_id, {})
	if not held.is_empty():
		if held.key == key:
			return true
		_holders.erase(enemy_id)  # cambio de familia o de target: suelta el anterior
	_watch_target(target)
	var now := World.now()
	var line: Dictionary = _waiters.get_or_add(key, {})
	if not line.has(enemy_id):
		line[enemy_id] = now
	_waiter_seen[enemy_id] = now
	_prune_waiters(key, now)
	if not _can_grant(key, kind, target, enemy_id, now):
		return false
	line.erase(enemy_id)
	_waiter_seen.erase(enemy_id)
	_holders[enemy_id] = {key = key, enemy = weakref(enemy), since = now}
	if kind == KIND_RANGED:
		_last_ranged_at[target.get_instance_id()] = now
	return true

## Suelta el token que tenga `enemy`, si tiene. Idempotente.
func release(enemy: Node) -> void:
	if enemy == null:
		return
	var enemy_id := enemy.get_instance_id()
	_holders.erase(enemy_id)
	_waiter_seen.erase(enemy_id)

func holds_token(enemy: Node) -> bool:
	return enemy != null and _holders.has(enemy.get_instance_id())

## Segundos que `enemy` lleva con su token (0 si no tiene). Lo usa el enemigo para soltar un token
## de acercamiento que nunca llego a convertirse en ataque (ver `approach_timeout`).
func held_time(enemy: Node) -> float:
	if enemy == null:
		return 0.0
	var held: Dictionary = _holders.get(enemy.get_instance_id(), {})
	return World.now() - float(held.since) if not held.is_empty() else 0.0

## True mientras `enemy` este en la fila esperando un token que todavia no le dieron.
func is_waiting(enemy: Node) -> bool:
	if enemy == null or not tuning.enabled:
		return false
	var seen: float = _waiter_seen.get(enemy.get_instance_id(), -INF)
	return World.now() - seen <= WAITER_STALE_TIME

## Escala del ring de espera para `enemy`: abre la orbita de los que esperan turno.
func waiting_ring_scale_for(enemy: Node) -> float:
	return tuning.waiting_ring_scale if is_waiting(enemy) else 1.0

func approach_timeout() -> float:
	return tuning.approach_timeout

func _can_grant(key: String, kind: StringName, target: Node, enemy_id: int, now: float) -> bool:
	var target_id := target.get_instance_id()
	if now < float(_quiet_until.get(target_id, -INF)):
		return false
	if kind == KIND_RANGED and now - float(_last_ranged_at.get(target_id, -INF)) < tuning.ranged_gap:
		return false
	var free := _limit_for(kind) - _count_holders(key)
	if free <= 0:
		return false
	# Turno por antiguedad: solo entran los `free` que mas tiempo llevan esperando. Sin esto ganaria
	# siempre el primero del arbol de escena, porque todos piden en el mismo frame.
	return _waiters_ahead(key, enemy_id) < free

## Cuantos de la fila llevan esperando mas que `enemy_id` (empate: decide el id, para que sea
## estable de un frame al otro).
func _waiters_ahead(key: String, enemy_id: int) -> int:
	var line: Dictionary = _waiters.get(key, {})
	var mine: float = line.get(enemy_id, INF)
	var ahead := 0
	for other_id: int in line:
		if other_id == enemy_id:
			continue
		var since: float = line[other_id]
		if since < mine or (since == mine and other_id < enemy_id):
			ahead += 1
	return ahead

## Holders vivos en `key`. Un enemigo liberado o muerto que no alcanzo a soltar su token (murio a
## mitad del ragdoll, donde no corre su cadencia) se limpia aca en vez de bloquear el pool.
func _count_holders(key: String) -> int:
	var count := 0
	for enemy_id: int in _holders.keys():
		var held: Dictionary = _holders[enemy_id]
		var enemy := (held.enemy as WeakRef).get_ref() as Node
		if enemy == null or (enemy.has_method("is_dead") and enemy.call("is_dead")):
			_holders.erase(enemy_id)
			continue
		if held.key == key:
			count += 1
	return count

func _prune_waiters(key: String, now: float) -> void:
	var line: Dictionary = _waiters.get(key, {})
	for enemy_id: int in line.keys():
		if now - float(_waiter_seen.get(enemy_id, -INF)) > WAITER_STALE_TIME \
				or instance_from_id(enemy_id) == null:
			line.erase(enemy_id)

func _limit_for(kind: StringName) -> int:
	return tuning.ranged_tokens if kind == KIND_RANGED else tuning.melee_tokens

func _pool_key(kind: StringName, target: Node) -> String:
	return "%d:%s" % [target.get_instance_id(), kind]

## El respiro tras recibir dano se engancha al Health del target la primera vez que alguien pide
## contra el. Player y EnemyBase exponen los dos `health`.
func _watch_target(target: Node) -> void:
	var target_id := target.get_instance_id()
	if _watched_targets.has(target_id):
		return
	_watched_targets[target_id] = true
	var health := target.get("health") as Health
	if health != null:
		health.damaged.connect(_on_target_damaged.bind(target_id))

func _on_target_damaged(_amount: float, target_id: int) -> void:
	if tuning.quiet_after_target_hit > 0.0:
		_quiet_until[target_id] = World.now() + tuning.quiet_after_target_hit

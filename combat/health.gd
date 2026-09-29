class_name Health extends Node
## Módulo de vida compartido por TODO lo golpeable (ex Health.cs): jugador (HP), enemigos
## (golpes) y objetos (1 golpe). Solo lleva la cuenta y avisa por señales; NO decide qué
## pasa al morir (física de muerte, HUD, cambio de mundo) — eso lo enganchan los dueños.

signal damaged(amount: float)
signal died

@export var max_health := 1.0

var current := 0.0

var _initialized := false
## Quienes retienen la muerte (el Finisher del Player, ver PlayerFinisher). Con alguien aca, llegar
## a 0 NO emite `died`: la vida queda en 0 y la muerte espera a que el ultimo la suelte. Retener
## gana sobre toda fuente de daño, no solo sobre la que retuvo.
var _death_holders: Array[Object] = []

func _ready() -> void:
	_ensure_init()

func is_dead() -> bool:
	return _initialized and current <= 0.0 and _death_holders.is_empty()

## En 0 pero vivo: un Finisher retiene la muerte hasta que termine su gesto.
func is_death_pending() -> bool:
	return _initialized and current <= 0.0 and not _death_holders.is_empty()

## Retiene la muerte a nombre de `holder`. Idempotente; no revive a lo que ya murio.
func hold_death(holder: Object) -> void:
	_ensure_init()
	if is_dead() or holder in _death_holders:
		return
	_death_holders.append(holder)

## Suelta la retencion de `holder`. Devuelve true si esta liberacion lo mato (era el ultimo que la
## retenia y la vida ya estaba en 0).
func release_death(holder: Object) -> bool:
	if not holder in _death_holders:
		return false
	_death_holders.erase(holder)
	if _death_holders.is_empty() and _initialized and current <= 0.0:
		died.emit()
		return true
	return false

## Para dueños que exponen la vida con otro nombre en SU inspector y la empujan acá
## (PlayerHealth, objetos con hits_to_break). Los enemigos configuran max_health directo.
## Funciona sin importar el orden de _ready entre dueño y módulo.
func set_max(new_max: float, should_refill := true) -> void:
	max_health = maxf(1.0, new_max)
	if should_refill or not _initialized:
		current = max_health
	_initialized = true

## Devuelve true si este golpe lo mató (para que el dueño decida recompensas, etc).
func take_damage(amount: float) -> bool:
	_ensure_init()
	if is_dead() or amount <= 0.0:
		return false
	current = maxf(0.0, current - amount)
	damaged.emit(amount)
	if current <= 0.0 and _death_holders.is_empty():
		died.emit()
		return true
	return false

func kill() -> void:
	_ensure_init()
	if is_dead():
		return
	current = 0.0
	if _death_holders.is_empty():
		died.emit()

func refill() -> void:
	_ensure_init()
	current = max_health

func _ensure_init() -> void:
	if _initialized:
		return
	current = max_health
	_initialized = true

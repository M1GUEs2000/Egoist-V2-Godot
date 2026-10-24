class_name PlayerRead extends RefCounted
## Lo que un enemigo sabe de lo que HACE su rival, no solo de donde esta: si tiene un gesto en
## curso, si acaba de cerrarlo (la ventana para castigarlo) y a que ritmo viene atacando. Cada
## enemigo tiene el suyo: es su lectura, no un dato global. Lee al Player (`tick`, blackboard
## `player_*`) y, con otra instancia, al enemigo con el que pelea (`sample`, blackboard `foe_*`).

var _attack_times: Array[float] = []
var _was_gesture_running := false
var _recovery_until := -999.0

## Muestrea el gesto del Player una vez por tick. Al cerrarse un gesto abre la ventana de castigo
## por `punish_window` segundos.
func tick(combat: PlayerCombat, punish_window: float) -> void:
	var weapon: WeaponBase = combat.active_weapon() if combat != null else null
	sample(weapon != null and weapon.is_gesture_running(), punish_window)

## Muestrea un gesto cualquiera (el de un enemigo: si esta atacando). True en el tick en que
## arranca: para un enemigo, ese arranque es su telegraph.
func sample(running: bool, punish_window: float) -> bool:
	var started := running and not _was_gesture_running
	if _was_gesture_running and not running:
		_recovery_until = World.now() + punish_window
	_was_gesture_running = running
	return started

## Anota un ataque del rival (el telegraph de su press) que este enemigo vio.
func record_attack() -> void:
	_attack_times.append(World.now())

func is_gesture_running() -> bool:
	return _was_gesture_running

## El Player cerro un gesto hace menos de `punish_window`: esta recuperandose.
func is_recovering() -> bool:
	return World.now() < _recovery_until

## Ataques por segundo que tiro en los ultimos `window` segundos. Descarta los mas viejos.
func attack_rate(window: float) -> float:
	var since := World.now() - window
	while not _attack_times.is_empty() and _attack_times[0] < since:
		_attack_times.pop_front()
	return _attack_times.size() / maxf(0.01, window)

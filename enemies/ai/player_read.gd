class_name PlayerRead extends RefCounted
## Lo que un enemigo sabe de lo que HACE el Player, no solo de donde esta: si tiene un gesto en
## curso, si acaba de cerrarlo (la ventana para castigarlo) y a que ritmo viene atacando. Cada
## enemigo tiene el suyo: es su lectura, no un dato global. La escribe GroundedEnemy en el
## blackboard (`player_*`) y la decision la consume.

var _attack_times: Array[float] = []
var _was_gesture_running := false
var _recovery_until := -999.0

## Muestrea el gesto del Player una vez por tick. Al cerrarse un gesto abre la ventana de castigo
## por `punish_window` segundos.
func tick(combat: PlayerCombat, punish_window: float) -> void:
	var weapon: WeaponBase = combat.active_weapon() if combat != null else null
	var running := weapon != null and weapon.is_gesture_running()
	if _was_gesture_running and not running:
		_recovery_until = World.now() + punish_window
	_was_gesture_running = running

## Anota un ataque del Player (el telegraph de su press) que este enemigo vio.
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

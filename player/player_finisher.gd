class_name PlayerFinisher extends Node
## Finisher: un gesto cargado, de sweet spot o pagado con meter (RT) no mata a mitad de camino. Si
## un golpe del gesto deja al enemigo en 0, la muerte queda RETENIDA en su Health (ver
## `Health.hold_death`) y recien se cobra cuando el gesto termina — asi los golpes que faltan, el
## launcher y el remate le siguen pegando a un cuerpo vivo en vez de a uno que ya se apago.
##
## Cuando se libera, por orden:
##   - el gesto TERMINO (su arma ya no tiene nada corriendo en esa rutina): muere en el acto.
##   - el gesto se CORTO (dodge, te pegan, otro ataque, cambio de arma: la rutina ya no es la
##     actual): muere `finisher_cut_death_delay` segundos despues del corte.
##   - tope de seguridad `finisher_max_hold` desde que se retuvo, pase lo que pase.
## Un `pin` (ver abajo) posterga los dos primeros: lo usa un efecto del gesto que sigue vivo despues
## de la rutina, como el launcher del sweet spot del X cargado de suelo.
##
## Retener gana sobre toda fuente de daño: mientras esta retenido, nada lo mata (lo hace Health).
## Los premios por kill (reset aereo, progresion del arma) se cobran al liberar, con el arma del
## gesto que lo retuvo.

var _body: Player
## Health retenida -> _Hold. El Health es la clave: un mismo enemigo tiene una sola retencion, que
## pasa al gesto nuevo si otro Finisher lo vuelve a golpear.
var _holds: Dictionary = {}

class _Hold:
	var weapon: WeaponBase
	var routine_id := -1
	var started_at := 0.0
	var cut_at := -1.0
	var pins := 0

func setup(body: Player) -> void:
	_body = body
	set_physics_process(false)

## Antes de que un golpe del Player cobre daño (ver Hurtbox.before_dealing_hit). Retiene la muerte
## del objetivo si el arma esta en un gesto Finisher; si no, no hace nada y el golpe mata normal.
func before_dealing_hit(hurtbox: Hurtbox) -> void:
	var health := hurtbox.health
	var weapon := _body.combat.active_weapon()
	if health == null or health.is_dead() or weapon == null or not weapon.is_finisher_gesture():
		return
	var hold: _Hold = _holds.get(health)
	if hold == null:
		hold = _Hold.new()
		hold.started_at = World.real_now()
		_holds[health] = hold
		health.hold_death(self)
	hold.weapon = weapon
	hold.routine_id = weapon.current_routine_id()
	hold.cut_at = -1.0
	set_physics_process(true)

## Un efecto del gesto que sigue vivo despues de su rutina (un launcher con timer propio) mantiene
## retenido al objetivo hasta su `unpin`. Solo vale para lo que ya esta retenido.
func pin(health: Health) -> void:
	var hold: _Hold = _holds.get(health)
	if hold != null:
		hold.pins += 1

func unpin(health: Health) -> void:
	var hold: _Hold = _holds.get(health)
	if hold != null:
		hold.pins = maxi(0, hold.pins - 1)

func _physics_process(_delta: float) -> void:
	var now := World.real_now()
	for key: Variant in _holds.keys():
		var hold: _Hold = _holds[key]
		if not is_instance_valid(key) or not is_instance_valid(hold.weapon):
			_holds.erase(key)
			continue
		var health := key as Health
		var t := hold.weapon.tuning
		if now - hold.started_at >= t.finisher_max_hold:
			_release(health, hold)
			continue
		if hold.pins > 0:
			continue
		if hold.cut_at < 0.0:
			if not hold.weapon.is_routine_current(hold.routine_id):
				hold.cut_at = now
			elif not hold.weapon.is_gesture_running():
				_release(health, hold)
				continue
		if hold.cut_at >= 0.0 and now - hold.cut_at >= t.finisher_cut_death_delay:
			_release(health, hold)
	if _holds.is_empty():
		set_physics_process(false)

func _release(health: Health, hold: _Hold) -> void:
	_holds.erase(health)
	if health.release_death(self):
		# Todo Finisher costo barra (cargado, sweet spot o RT): el meter por kill no aplica.
		hold.weapon.reward_kill(true)
		GameManager.slow_motion(GameManager.SlowMotionTrigger.FINISHER_KILL)

## El Player muere o sale del arbol: nadie queda colgado en 0.
func _exit_tree() -> void:
	for key: Variant in _holds.keys():
		if is_instance_valid(key):
			(key as Health).release_death(self)
	_holds.clear()

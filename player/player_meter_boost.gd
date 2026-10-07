class_name PlayerMeterBoost extends Node
## Medidor 0-100 que premia la VARIEDAD del combate. No se gasta ni se gatilla: es un estado que
## subis peleando variado y que, al tope, MULTIPLICA todo el meter que generes (ver PlayerMeter._add).
## Es la contracara del meter — el meter es el recurso que gastas, el boost es la tasa a la que lo
## ganas. Nota de diseño: obsidian/Gameplay/Combate/Meter Boost.md.
##
## Lo que sube el boost no es pegar, es pegar ALGO DISTINTO de lo ultimo que pegaste. Cada gesto
## tiene una identidad (arma + kind + tier) y una FRESCURA: recien usado rinde `boost_repeat_floor`,
## y vuelve a rendir entero recien tras `boost_variety_recovery` segundos sin usarlo. Machacar el
## mismo boton no acelera; encadenar cosas distintas si.

signal boost_changed(current: float, max_value: float)

## Que tipo de accion conecto. Cada uno trae su ganancia base de PlayerTuning, y ademas ENTRA EN LA
## IDENTIDAD: la variante RT de un tap y el tap pelado son gestos distintos para la variedad, igual
## que ya los trata AttackGlue.note_attack_started.
enum Action { NORMAL, CHARGED, RT, SWEET_SPOT, ARM, PARRY, DEFLECT }

var _body: Player
var _boost := 0.0
## Identidad de gesto -> `World.real_now()` de la ultima vez que conecto. El set de identidades es chico
## y acotado (armas x kinds x tiers), asi que no crece sin control.
var _last_used: Dictionary[StringName, float] = {}
var _last_gain_time := -999.0
## Cuantos golpes seguidos comiste dentro de la ventana. Es el escalon del castigo, no un contador
## de vida: 1 = -20%, 2 = -40%, y asi.
var _damage_streak := 0
var _last_damage_time := -999.0
## Ultimo golpe conectado que ya no rendia (frescura bajo el umbral). Mientras sea reciente, el
## decaimiento corre acelerado: es la marca de que estas machacando. Ver `_decay_rate`.
var _last_stale_hit_time := -999.0

func setup(body: Player) -> void:
	_body = body
	set_process(false)
	boost_changed.emit(_boost, max_value())

func max_value() -> float:
	return maxf(1.0, _body.tuning.boost_max)

func value() -> float:
	return _boost

func is_full() -> bool:
	return _boost >= max_value()

## Lo que vale cada punto de meter ganado ahora mismo. Lo pregunta PlayerMeter en cada ganancia.
func multiplier() -> float:
	return _body.tuning.boost_full_multiplier if is_full() else 1.0

## Un gesto conecto. `identity` distingue gestos entre si (la arma la mete el llamador, porque
## `charged_x` existe en Espada Y en Mazo y sin el prefijo se pisarian).
##
## Lo llaman los ganchos de IMPACTO (WeaponBase._on_hit, PlayerArm._on_hit), no los de input: pegarle
## al aire no paga. Y el llamador ya filtro por ventana de daño, asi que un golpe que toca a tres
## enemigos entra una sola vez.
func register_hit(identity: StringName, action: Action) -> void:
	var freshness := _freshness(identity)
	_last_used[identity] = World.real_now()
	# Un gesto repetido NO compra tregua: solo uno lo bastante fresco posterga el decaimiento.
	# Sin esta condicion, machacar el mismo boton congelaba el medidor —cada golpe reiniciaba la
	# gracia— en vez de dejarlo caer, que es exactamente lo que la mecanica quiere castigar.
	if freshness >= _body.tuning.boost_decay_pause_freshness:
		_last_gain_time = World.real_now()
	else:
		# Golpe gastado: marca que estas MACHACANDO, que se castiga mas duro que no hacer nada
		# (ver _decay_rate). Insistir con el mismo gesto tiene que costar, no solo no rendir.
		_last_stale_hit_time = World.real_now()
	_add(_gain_for(action) * freshness)

## Frescura del gesto: `boost_repeat_floor` recien usado, 1.0 tras `boost_variety_recovery` segundos,
## lineal en el medio. Es lo que hace que repetir rinda poco y se recupere solo con el tiempo.
func _freshness(identity: StringName) -> float:
	var recovery := _body.tuning.boost_variety_recovery
	if recovery <= 0.0:
		return 1.0
	# `.get()` devuelve Variant aunque el Dictionary este tipado: el tipo va explicito.
	var last_used: float = _last_used.get(identity, -999.0)
	var elapsed := World.real_now() - last_used
	var floor_scale := clampf(_body.tuning.boost_repeat_floor, 0.0, 1.0)
	return lerpf(floor_scale, 1.0, clampf(elapsed / recovery, 0.0, 1.0))

func _gain_for(action: Action) -> float:
	var t := _body.tuning
	match action:
		Action.CHARGED:
			return t.boost_gain_charged
		Action.RT:
			return t.boost_gain_rt
		Action.SWEET_SPOT:
			return t.boost_gain_sweet_spot
		Action.ARM:
			return t.boost_gain_arm
		Action.PARRY:
			return t.boost_gain_parry
		Action.DEFLECT:
			return t.boost_gain_deflect
		_:
			return t.boost_gain_normal

## Comer un golpe cuesta boost, y comerlos SEGUIDOS cuesta cada vez mas: el primero saca un escalon
## (`boost_damage_penalty_step`, 20% del techo), y cada golpe dentro de `boost_damage_chain_window`
## sube un escalon mas (40%, 60%...). Lo llama PlayerHealth.
##
## La escalera se reinicia por dos vias: dejar pasar la ventana sin comer nada, o quedarte en 0
## —tocar fondo ya es el castigo maximo, seguir escalando sobre un medidor vacio no castiga nada.
func on_damaged() -> void:
	var t := _body.tuning
	var chained := World.real_now() - _last_damage_time <= t.boost_damage_chain_window
	_damage_streak = _damage_streak + 1 if chained else 1
	_last_damage_time = World.real_now()
	_add(-max_value() * t.boost_damage_penalty_step * float(_damage_streak))
	if _boost <= 0.0:
		_damage_streak = 0

## El medidor SIEMPRE quiere caer: tras `boost_idle_grace` segundos sin un golpe fresco arranca el
## decaimiento, lento pero constante. Sostener el boost cuesta variedad continua — dejar de pelear
## lo baja, y seguir pegando lo mismo tambien, porque un golpe repetido no posterga esto.
func _process(delta: float) -> void:
	delta = World.unscaled_delta(delta)  # corre al ritmo del Player: la camara lenta no lo frena
	if World.real_now() - _last_gain_time < _body.tuning.boost_idle_grace:
		return
	_add(-_decay_rate() * delta)

## Puntos por segundo que se pierden ahora mismo. Dos cosas lo modulan, y las dos son a proposito:
##
##   QUE ESTAS HACIENDO — dejar de pelear cuesta el ritmo base, pero MACHACAR cuesta
##   `boost_repeat_decay_scale` veces mas. Insistir con un gesto gastado tiene que ser peor que
##   quedarse quieto: si costara lo mismo, no habria motivo para soltar el boton y buscar otra cosa.
##
##   QUE TAN ALTO ESTAS — el medidor se vuelve mas resbaladizo cerca del tope
##   (`boost_decay_top_scale`), interpolado desde el piso. Sostener 100 cuesta mas que sostener 30,
##   asi el premio no se queda pegado solo, pero los tramos bajos siguen siendo comodos de construir.
func _decay_rate() -> float:
	var t := _body.tuning
	var spamming := World.real_now() - _last_stale_hit_time <= t.boost_idle_grace
	var rate := t.boost_decay_per_second * (t.boost_repeat_decay_scale if spamming else 1.0)
	return rate * lerpf(1.0, t.boost_decay_top_scale, _boost / max_value())

func _add(amount: float) -> void:
	var next := clampf(_boost + amount, 0.0, max_value())
	if is_equal_approx(next, _boost):
		return
	_boost = next
	# Solo late mientras haya algo que decaer.
	set_process(_boost > 0.0)
	boost_changed.emit(_boost, max_value())

class_name PlayerEscape extends Node
## Barra de escape: se llena con cada golpe que te conecta (`StunSettings.escape_fill`) y se vacia
## sola si dejan de pegarte. Al llenarse te LIBERA del combo: sale el stun, recuperas el control y
## tienes invulnerabilidad (`escape_iframe_duration`) para huir. Se instancia por codigo en
## Player._ready, como Floater/Mover/Pusher.
##
## No es el poise: el poise decide si un golpe te stunea; esta barra mide cuanto tiempo llevas
## siendo golpeado y es la valvula que te saca del combo.

signal fill_changed(current: float, maximum: float)
## La barra se lleno: `duration` es lo que dura la invulnerabilidad.
signal escaped(duration: float)
signal escape_ended

var _player: Player
var _fill := 0.0
var _last_hit_at := -999.0
var _invulnerable_until := -999.0
var _was_invulnerable := false

func setup(player: Player) -> void:
	_player = player

func _process(delta: float) -> void:
	if _player == null:
		return
	var now := World.real_now()
	if _was_invulnerable and now >= _invulnerable_until:
		_was_invulnerable = false
		escape_ended.emit()
	if _fill <= 0.0 or is_invulnerable() or now - _last_hit_at < _player.tuning.escape_decay_delay:
		return
	_fill = maxf(0.0, _fill - _player.tuning.escape_decay_per_second * delta)
	fill_changed.emit(_fill, _max())

## Suma un golpe a la barra. Devuelve true si se lleno y te libero. Durante la invulnerabilidad no
## cuenta: nada te llega.
func add_fill(amount: float) -> bool:
	if _player == null or amount <= 0.0 or is_invulnerable():
		return false
	_last_hit_at = World.real_now()
	_fill = minf(_fill + amount, _max())
	fill_changed.emit(_fill, _max())
	if _fill < _max():
		return false
	_fill = 0.0
	var duration: float = _player.tuning.escape_iframe_duration
	_invulnerable_until = World.real_now() + duration
	_was_invulnerable = true
	fill_changed.emit(_fill, _max())
	escaped.emit(duration)
	return true

func is_invulnerable() -> bool:
	return World.real_now() < _invulnerable_until

func fill() -> float:
	return _fill

func fraction() -> float:
	return _fill / _max()

## Vacia la barra y corta la invulnerabilidad (respawn).
func reset() -> void:
	_fill = 0.0
	_invulnerable_until = -999.0
	_was_invulnerable = false
	fill_changed.emit(_fill, _max())

func _max() -> float:
	return maxf(0.01, _player.tuning.escape_max_fill)

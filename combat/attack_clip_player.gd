class_name AttackClipPlayer extends Node
## Reproduce el tramo de animación que declara un AttackClip: recorta de `start_time` a `end_time`
## y estira o comprime el tramo con speed_scale para que entre en `duration`. No conoce armas, daño
## ni Hitbox.
##
## POR QUE NO ABRE EL HITBOX. Nació con dos señales, `hitbox_should_open` y `hitbox_should_close`,
## para que el arma colgara su ventana de daño de la animación. Se quitaron al integrarlo:
##
##   1. La ventana la tiene que abrir el arma igual, porque los gestos que todavía no tienen
##      AttackClip (todos los especiales) no pasan por acá. Dos caminos para lo mismo.
##   2. `play_attack_clip` emite la apertura EN EL ACTO cuando `hitbox_open` es 0, que es el caso
##      normal. El arma nunca llegaría a tiempo a conectarse: se perdería el golpe entero.
##   3. Este nodo es uno solo, colgado del Player, y no sabe qué arma pidió el clip. Habría que
##      enrutar la señal de vuelta al arma correcta.
##
## Los dos relojes son el mismo reloj: este cuenta `_elapsed` en segundos y WeaponBase espera con
## timers los mismos segundos, los dos derivados de `duration`. No hay de qué desincronizarse.
## WeaponBase.begin_damage_window lee `hitbox_open`/`hitbox_close` del mismo AttackClip.
##
## HIT-SLOW. `apply_hit_slow` frena SOLO la animacion al conectar, via `speed_scale` (libre durante el
## golpe: el estirado del tramo va por la velocidad custom del play()). `_elapsed` sigue contando en
## tiempo real, asi que el frenon deja a la animacion ATRASADA respecto del golpe; la recuperacion le
## devuelve ese tiempo acelerando por encima de 1 y termina en 1 justo cuando se puso al dia. El reloj
## del golpe manda: si el frenon no entra en lo que le queda al clip, se comprime para terminar con el
## (ver `apply_hit_slow`), asi la animacion siempre llega al final del tramo.
signal clip_finished

## Fraccion del frenon que tarda la velocidad en caer a la minima (cuarto de seno); el resto se
## sostiene abajo.
const HIT_SLOW_BRAKE_FRACTION := 0.3

var _animation_player: AnimationPlayer
var _playing := false
var _elapsed := 0.0
var _duration := 0.0
var _playback_id := 0

var _slow_active := false
var _slow_t := 0.0
var _slow_min := 1.0
var _slow_hold := 0.0
var _slow_recover := 0.0
## Segundos de clip que la animacion tiene de atraso. Crece en el frenon y es lo que la
## recuperacion devuelve.
var _slow_debt := 0.0
var _slow_debt_at_recover := 0.0

func _ready() -> void:
	set_process(false)

func _process(delta: float) -> void:
	delta = World.unscaled_delta(delta)  # corre al ritmo del Player: la camara lenta no lo frena
	if not _playing:
		return
	if _slow_active and _animation_player != null:
		_animation_player.speed_scale = _hit_slow_speed(delta)
	_elapsed = minf(_elapsed + delta, _duration)
	if _elapsed >= _duration:
		_finish(_playback_id)

## Frena la animacion del golpe en curso a `min_speed` durante `hold` y la pone al dia en `recover`.
## Un segundo pedido a mitad de uno anterior reinicia la curva pero conserva el atraso acumulado,
## asi la recuperacion devuelve los dos.
func apply_hit_slow(min_speed: float, hold: float, recover: float) -> void:
	if not _playing or _animation_player == null:
		return
	if not _slow_active:
		_slow_debt = 0.0
	_slow_active = true
	_slow_t = 0.0
	_slow_min = clampf(min_speed, 0.0, 1.0)
	_slow_hold = maxf(hold, 0.0)
	_slow_recover = maxf(recover, 0.001)
	# El frenon tiene que devolver su atraso ANTES de que el clip termine: si dura mas que lo que le
	# queda al tramo, el clip se cerraba con la animacion atrasada y el golpe se veia cortado (un
	# launcher corto que conecta a mitad perdia su segunda mitad). Se comprime entero, frenon y
	# recuperacion en la misma proporcion, para que la curva conserve su forma.
	var remaining := _duration - _elapsed
	var total := _slow_hold + _slow_recover
	if remaining > 0.0 and total > remaining:
		var fit := remaining / total
		_slow_hold *= fit
		_slow_recover = maxf(_slow_recover * fit, 0.001)
	_slow_debt_at_recover = _slow_debt

## Velocidad de la animacion este frame.
##
## Frenon: cuarto de seno de 1 a `_slow_min` y se sostiene. Recuperacion: el ATRASO (no la velocidad)
## sigue un Hermite cubico de `_slow_debt_at_recover` a 0, con la pendiente del frenon al entrar y 0
## al salir; la velocidad es 1 menos la derivada del atraso. Asi arranca continua en la minima, pasa
## por encima de 1 para devolver el tiempo y cae suave a 1 justo al ponerse al dia.
func _hit_slow_speed(delta: float) -> float:
	_slow_t += delta
	var depth := 1.0 - _slow_min
	if _slow_t <= _slow_hold:
		var brake := clampf(_slow_t / maxf(_slow_hold * HIT_SLOW_BRAKE_FRACTION, 0.001), 0.0, 1.0)
		var speed := 1.0 - depth * sin(brake * PI * 0.5)
		_slow_debt += (1.0 - speed) * delta
		_slow_debt_at_recover = _slow_debt
		return speed
	var u := (_slow_t - _slow_hold) / _slow_recover
	if u >= 1.0:
		_slow_active = false
		_slow_debt = 0.0
		return 1.0
	# Pendiente de entrada en unidades de u: la animacion sigue perdiendo `depth` s por segundo.
	var m0 := depth * _slow_recover
	var debt_du := (6.0 * u * u - 6.0 * u) * _slow_debt_at_recover + (3.0 * u * u - 4.0 * u + 1.0) * m0
	return maxf(0.0, 1.0 - debt_du / _slow_recover)

func play_attack_clip(c: AttackClip) -> void:
	cancel()
	if c == null:
		push_warning("AttackClipPlayer recibió un AttackClip nulo.")
		return
	if _animation_player == null:
		push_warning("AttackClipPlayer no tiene AnimationPlayer asignado.")
		return
	if not _animation_player.has_animation(c.clip):
		push_warning("AttackClipPlayer no encontró el clip '%s'." % c.clip)
		return

	var animation := _animation_player.get_animation(c.clip)
	var start := clampf(c.start_time, 0.0, animation.length)
	var end := animation.length if c.end_time < 0.0 \
			else clampf(c.end_time, start, animation.length)
	var span := end - start
	# Con `duration` ya resuelta manda esa (el arma calculó la del paso y la escribió acá). Sin ella
	# —un AttackClip disparado fuera de una secuencia— la base es el largo natural del tramo, y el
	# `speed_bonus` del clip sigue valiendo igual.
	var real_duration := c.duration if c.duration > 0.0 else c.scaled_duration(span)

	_playback_id += 1
	_elapsed = 0.0
	_duration = maxf(0.0, real_duration)
	_playing = true

	var playback_speed := span / _duration if _duration > 0.0 else 1.0
	# `from_end` es necesario con velocidad negativa: iniciar el clip como reproducción normal y
	# luego hacer seek al final deja algunos AnimationPlayers detenidos en el primer frame.
	_animation_player.speed_scale = 1.0
	_animation_player.play(c.clip, -1.0, -playback_speed if c.play_backwards else playback_speed,
			c.play_backwards)
	_animation_player.seek(end if c.play_backwards else start, true)
	set_process(true)

	if _duration <= 0.0:
		_finish(_playback_id)

func cancel() -> void:
	release_without_reset()
	if _animation_player != null:
		_animation_player.speed_scale = 1.0
		_animation_player.stop()

## Suelta el control del tramo SIN tocar la pose en pantalla. `cancel()` hace `stop()`, que devuelve
## el esqueleto a la pose de reposo: eso sirve para abortar un golpe, pero no para el freeze de
## `maintain_animation`, donde la pose visible es justamente la que hay que conservar. Tampoco
## restaura `speed_scale`, que el congelador deja en 0.
func release_without_reset() -> void:
	_playback_id += 1
	_playing = false
	_slow_active = false
	_elapsed = 0.0
	_duration = 0.0
	set_process(false)

## Inyección interna usada por PlayerAnimationController. No forma parte del contrato
## que consumen las armas.
func _bind_animation_player(animation_player: AnimationPlayer) -> void:
	cancel()
	_animation_player = animation_player

func _finish(id: int) -> void:
	if id != _playback_id or not _playing:
		return
	_playing = false
	_slow_active = false
	set_process(false)
	if _animation_player != null:
		_animation_player.pause()
		_animation_player.speed_scale = 1.0
	clip_finished.emit()

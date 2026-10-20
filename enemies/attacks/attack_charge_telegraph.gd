class_name AttackChargeTelegraph extends Node3D
## Telegraph de la carga de un ataque enemigo: un aro tipo reloj (SweetSpotIndicator) que se contrae
## hasta coincidir justo cuando sale el golpe, y el cuerpo que crece mientras carga. Solo le escucha
## `charge_started`/`charge_ended` a los ataques (MeleeAttack, RangedAttack): el ataque no sabe como
## se ve su carga.

## Ataques cuya carga se dibuja. Por defecto, el MeleeAttack hermano.
@export var attack_paths: Array[NodePath] = [^"../MeleeAttack"]
## Como se ve la carga (aro y crecimiento del cuerpo).
@export var tuning: ChargeTelegraphTuning

var _ring: SweetSpotIndicator
var _body: Node3D
var _body_rest_scale := Vector3.ONE
var _duration := 0.0
var _started_at := 0.0
var _charging := false
var _color := Color.WHITE
var _release_tween: Tween

func _ready() -> void:
	set_process(false)
	if tuning == null:
		push_warning("AttackChargeTelegraph: falta el tuning.")
		return
	_body = (get_parent() as EnemyBase).visual if get_parent() is EnemyBase else null
	if _body != null:
		_body_rest_scale = _body.scale
	if tuning.ring_scene != null:
		_ring = tuning.ring_scene.instantiate() as SweetSpotIndicator
		if _ring != null:
			# El reloj cuenta desde el primer frame: la carga ya es el aviso.
			_ring.reveal_delay = 0.0
			_ring.scale = Vector3.ONE * tuning.ring_scale
			_ring.position = Vector3.UP * tuning.ring_height
			add_child(_ring)
	for path in attack_paths:
		var attack := get_node_or_null(path)
		if attack == null or not attack.has_signal(&"charge_started"):
			push_warning("AttackChargeTelegraph: %s no existe o no emite charge_started." % path)
			continue
		attack.connect(&"charge_started", _on_charge_started)
		attack.connect(&"charge_ended", _on_charge_ended)

func _process(_delta: float) -> void:
	var held := minf(World.now() - _started_at, _duration)
	var progress := held / maxf(_duration, 0.001)
	if _ring != null:
		# El aro cierra exacto al final: la "ventana" es el instante del golpe.
		_ring.update_charge(held, _duration, 1.0, _color, true)
	if _body != null:
		_body.scale = _body_rest_scale * lerpf(1.0, tuning.body_scale_peak, smoothstep(0.0, 1.0, progress))

func _on_charge_started(duration: float, color: Color) -> void:
	if _release_tween != null and _release_tween.is_valid():
		_release_tween.kill()
	_duration = duration
	_color = color if color.a > 0.0 else tuning.ring_color
	_started_at = World.now()
	_charging = true
	set_process(true)

func _on_charge_ended() -> void:
	if not _charging:
		return
	_charging = false
	set_process(false)
	if _ring != null:
		_ring.hide_indicator()
	if _body != null:
		_release_tween = create_tween()
		_release_tween.tween_property(_body, "scale", _body_rest_scale, tuning.body_release_time)

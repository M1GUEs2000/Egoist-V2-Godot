class_name SwordRingWave extends Node3D
## Onda circular del proyectil heavy (Y cargado, variante "Proyectil"): nace en el Player al cerrar la
## vuelta y se expande en el plano hasta su radio maximo; le pega UNA vez a cada hurtbox que alcanza
## el frente. Queda donde nacio: no sigue al Player.
##
## La forma (alto del cilindro del hitbox, grosor y color del anillo) es de la escena
## (sword_ring_wave.tscn); alcance, duracion y dano los pone la Espada desde su SwordTuning.

## Radio con el que arranca la onda, en metros: sin esto el primer frame tiene un hitbox de radio 0.
signal landed(hurtbox: Hurtbox, died: bool)

const START_RADIUS := 0.3

@onready var _hitbox: Hitbox = $Hitbox
@onready var _ring: MeshInstance3D = $Ring

var _shape: CylinderShape3D
var _max_radius := 6.0
var _duration := 0.4
var _elapsed := 0.0

func _ready() -> void:
	# Cada onda crece su propio cilindro: el shape de la escena es compartido entre instancias.
	var collision := _hitbox.get_node("CollisionShape3D") as CollisionShape3D
	_shape = collision.shape.duplicate() as CylinderShape3D
	collision.shape = _shape
	_hitbox.landed.connect(landed.emit)
	set_physics_process(false)

func launch(origin: Vector3, shooter: Node, max_radius: float, duration: float, damage: float,
		stun: StunSettings) -> void:
	global_position = origin
	_max_radius = maxf(START_RADIUS, max_radius)
	_duration = maxf(0.05, duration)
	_hitbox.source = shooter
	_hitbox.damage = damage
	_hitbox.stun = stun
	# Una onda no es una hoja en mid-swing: no hay parry contra ella.
	_hitbox.can_be_parried = false
	# El gizmo de debug se arma con el cilindro de la escena y no sigue al radio: el anillo ya lo
	# muestra.
	_hitbox.set_debug_enabled(false)
	_apply_radius(START_RADIUS, 0.0)
	_hitbox.begin_swing()
	set_physics_process(true)

func _physics_process(delta: float) -> void:
	_elapsed += delta
	var t := clampf(_elapsed / _duration, 0.0, 1.0)
	# Sale rapido y frena al final, como un golpe que empuja aire.
	_apply_radius(lerpf(START_RADIUS, _max_radius, ease(t, 0.4)), t)
	if t >= 1.0:
		_hitbox.end_swing()
		queue_free()

func _apply_radius(radius: float, t: float) -> void:
	_shape.radius = radius
	_ring.scale = Vector3(radius, 1.0, radius)
	_ring.transparency = t * t

class_name TrainingDummy extends GroundedEnemy
## Dummy para practicar combos: el GroundedEnemy de siempre (stun, launch, juggle y el clip de
## levantarse) sin IA ni ataques, que nunca muere y que despues del ultimo golpe vuelve caminando a
## donde lo pusieron en el nivel y queda encarando al Player.

enum DummyType { VELOZ, INTERMEDIO, PESADO }

## Tipo para practicar Brazo-link: veloz/intermedio vienen al Player; pesado atrae al Player.
@export var dummy_type := DummyType.VELOZ:
	set(value):
		dummy_type = value
		_sync_dummy_type()

## Segundos sin recibir golpes antes de volver a su lugar. Cuenta desde el ultimo golpe y solo
## arranca con el dummy en el piso, fuera de stun y ya levantado.
@export var return_delay := 1.0
## Distancia (m) a su lugar a la que se planta y deja de caminar.
@export var home_tolerance := 0.3

var _last_hit_at := -INF
var _returning := false

func _ready() -> void:
	_sync_dummy_type()
	super._ready()
	add_to_group("training_dummy")
	health.damaged.connect(_on_dummy_damaged)

func _sync_dummy_type() -> void:
	set("apex_arm_response", EnemyBase.ApexArmResponse.PULL_PLAYER if dummy_type == DummyType.PESADO
			else EnemyBase.ApexArmResponse.PULL_ENEMY)

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	_tick_return(delta)

## Sin arbol de decision: no persigue, no ataca, no esquiva. tick_base (stun, vuelo, aterrizaje,
## getup) sigue corriendo como en cualquier enemigo.
func _setup_limbo_backend() -> void:
	_limbo_ready = false

## Vida infinita: el golpe se descuenta y se rellena antes de que Health mire si llego a 0, asi
## nunca emite `died` y el stun del golpe se aplica igual.
func _on_dummy_damaged(_amount: float) -> void:
	health.refill()
	_last_hit_at = World.now()
	_returning = true

func _tick_return(delta: float) -> void:
	if not _returning or locomotion == null:
		return
	if is_stunned() or is_airborne() or is_ragdolling():
		return
	if World.now() - _last_hit_at < return_delay:
		return
	var home := locomotion.home_position()
	var to_home := home - global_position
	to_home.y = 0.0
	if to_home.length() > home_tolerance:
		blackboard.move_to(home)
		execute_ai_intent(delta)
		return
	# Se planta en seco: la frenada de la locomocion se pasa del punto y oscila (ver arena_combos).
	velocity.x = 0.0
	velocity.z = 0.0
	blackboard.clear_intent()
	if _player != null:
		locomotion.face_target(_player.global_position)
	_returning = false

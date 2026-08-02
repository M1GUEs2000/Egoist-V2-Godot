extends SceneTree
## Check enfocado: la onda de corte del tap atras + X con RT.
##
## Verifica UNA cosa concreta —que el gesto declare la onda como escena, que salga a mitad del paso
## y que atraviese— porque las tres son datos repartidos entre un .tres y una .tscn, y ninguna falla
## en voz alta: sin escena el disparo se saltea en silencio, y un `projectile_at` en 0 solo se nota
## jugando.
##
##   godot --headless --path . --script res://tools/check_slash_projectile.gd
##
## OJO CON EL RUIDO: `--script` no registra autoloads, asi que al leer el .tscn Godot intenta
## compilar projectile.gd y escupe "Identifier not found: WorldManager". Es del entorno, no del
## contrato — el veredicto es la ultima linea (OK / los FAIL), no ese error.

const TUNING := "res://data/sword_tuning.tres"

var _failures: Array[String] = []

func _init() -> void:
	var tuning := load(TUNING) as SwordTuning
	if tuning == null:
		push_error("no se pudo cargar %s" % TUNING)
		quit(1)
		return

	_check_scene(tuning)
	_check_sequence(tuning.tap_back_x_ground_sequence, "suelo")
	_check_sequence(tuning.tap_back_x_air_sequence, "aire")
	if not is_zero_approx(tuning.tap_x_meter_projectile_turn_rate):
		_failures.append("turn_rate deberia ser 0 (la onda va recta), es %s"
				% tuning.tap_x_meter_projectile_turn_rate)

	if _failures.is_empty():
		print("OK: la onda de corte sale a mitad del paso, atraviesa y va recta.")
		quit(0)
		return
	for failure in _failures:
		push_error(failure)
	quit(1)

## Se lee el SceneState en vez de instanciar: `--script` no registra los autoloads, asi que
## projectile.gd —que usa WorldManager— no compila y un instantiate() devolveria null SIEMPRE, o sea
## un check que falla por el entorno y no por el contrato. El estado serializado alcanza: lo que se
## verifica son overrides del .tscn.
func _check_scene(tuning: SwordTuning) -> void:
	var scene := tuning.tap_x_meter_projectile_scene
	if scene == null:
		_failures.append("tap_x_meter_projectile_scene sin escena: el gesto no dispara nada")
		return
	var state := scene.get_state()
	var root_script := _node_property(state, 0, "script") as Script
	if root_script == null or root_script.resource_path != "res://enemies/attacks/projectile.gd":
		_failures.append("la escena del proyectil no tiene un Projectile de raiz")
	if _node_property(state, 0, "pierce") != true:
		_failures.append("la onda no atraviesa (pierce = false)")
	if _node_property(state, 0, "parryable") != false:
		_failures.append("la onda del player no deberia ser parriable por el player")
	if not _has_collision_shape(state):
		_failures.append("la onda no trae hitbox propio (sin CollisionShape3D con forma)")

## null si el nodo no sobreescribe esa propiedad en el .tscn. Alcanza para este check: lo que se
## valida es justamente que el .tscn declare el valor, no que la clase lo tenga por default.
func _node_property(state: SceneState, node: int, property: StringName) -> Variant:
	for index in state.get_node_property_count(node):
		if state.get_node_property_name(node, index) == property:
			return state.get_node_property_value(node, index)
	return null

func _has_collision_shape(state: SceneState) -> bool:
	for node in state.get_node_count():
		if state.get_node_type(node) == &"CollisionShape3D" \
				and _node_property(state, node, "shape") != null:
			return true
	return false

## Cada paso que dispara tiene que hacerlo dentro del swing, no con su primer frame: ese era
## justamente el sintoma a corregir.
func _check_sequence(sequence: AttackSequence, label: String) -> void:
	if sequence == null:
		_failures.append("%s: sin AttackSequence" % label)
		return
	var firing := 0
	for step in sequence.steps:
		if not step.fires_projectile:
			continue
		firing += 1
		if step.projectile_at <= 0.0:
			_failures.append("%s: el paso dispara con su primer frame (projectile_at = 0)" % label)
	if firing == 0:
		_failures.append("%s: ningun paso declara fires_projectile" % label)
	elif firing > 1:
		_failures.append("%s: %d pasos disparan; el gesto tira UNA onda" % [label, firing])

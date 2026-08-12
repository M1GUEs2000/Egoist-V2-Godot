extends Node3D
## Verificacion enfocada del split de WeaponBase en dos subsistemas (2026-08-04): el motor de
## cadenas se fue a `AttackSequenceRunner` y el perfil de movimiento a `AttackMovement`, los dos
## como nodos hijos del arma.
##
## Lo que este check protege es UNA cosa: que el runner, ahora en OTRO nodo, siga abriendo la ventana
## de dano del arma UNA VEZ POR PASO. Es el punto exacto que el split puede romper en silencio —el
## runner ya no toca los hitboxes, se los pide de vuelta a WeaponBase por
## `begin_sequence_step_damage_window`— y si ese callback se cortara, el sintoma seria el bug viejo
## que la migracion a AttackSequence justamente arreglo: N golpes visibles cobrando UNA sola vez.
## Nada de eso falla al parsear ni al arrancar, asi que el `--quit-after 2` no lo ve.
##
## Se usa `tap adelante + X` terrestre porque es un GESTO (`auto_chain`) de un solo paso con
## `repeat = 2` / `repeat_with_meter = 4`: sale solo, sin taps, y las dos variantes prueban ademas
## que el eje RT sigue llegando al runner a traves del limite.
##
## Es una ESCENA y no un `--script` como los demas checks de tools/: necesita el Player real, y los
## autoloads (WorldManager, ComboTracker) no existen cuando Godot corre con un SceneTree propio.
## Mismo patron que world/probe_animaciones_player.tscn.
##
##   & $GODOT --headless --path . res://tools/check_weapon_split.tscn

const PLAYER_SCENE := preload("res://player/player.tscn")

var _failures: PackedStringArray = []

func _ready() -> void:
	_run()

func _run() -> void:
	# La camara tiene que existir ANTES del Player: Locomotion y LockOn la piden en su _ready.
	var camera := Camera3D.new()
	camera.position = Vector3(4.5, 2.7, 5.5)
	add_child(camera)

	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	await get_tree().physics_frame

	var sword := _find_sword(player)
	if sword != null:
		_check_subsystems(sword)
		await _check_window_per_step(sword, false)
		await _check_window_per_step(sword, true)

	if _failures.is_empty():
		print("CHECK weapon_split=OK")
	else:
		for failure in _failures:
			printerr("CHECK weapon_split=FAIL %s" % failure)
	get_tree().quit(0 if _failures.is_empty() else 1)

## Las armas son hijas DIRECTAS del Player (PlayerCombat las busca asi); ver boveda Armas.
func _find_sword(player: Player) -> Sword:
	for child in player.get_children():
		if child is Sword:
			return child as Sword
	_fail("el Player no tiene una Sword como hija directa.")
	return null

## Los dos subsistemas se crean por codigo en WeaponBase._ready. Si un rename los dejara sin crear,
## el arma reventaria con un null en la primera llamada; verlo aca da el mensaje util.
func _check_subsystems(sword: Sword) -> void:
	if sword.get_node_or_null("SequenceRunner") as AttackSequenceRunner == null:
		_fail("la espada no tiene su nodo `SequenceRunner` (AttackSequenceRunner).")
	if sword.get_node_or_null("Movement") as AttackMovement == null:
		_fail("la espada no tiene su nodo `Movement` (AttackMovement).")
	# La propiedad publica tiene que leer a traves del runner, no quedarse en un 0.0 propio.
	if not is_zero_approx(sword.chain_wait_before_step):
		_fail("chain_wait_before_step deberia arrancar en 0.0 y vale %f."
				% sword.chain_wait_before_step)

## El corazon del check: correr el gesto y contar ventanas de dano abiertas.
func _check_window_per_step(sword: Sword, with_meter: bool) -> void:
	var tuning := sword.tuning as SwordTuning
	if tuning == null:
		_fail("la espada no tiene SwordTuning.")
		return
	var sequence := tuning.tap_forward_x_ground_sequence
	if sequence == null or sequence.steps.is_empty():
		_fail("tap_forward_x_ground_sequence esta vacia: el check no puede medir nada.")
		return
	var expected := _expected_windows(sequence, with_meter)
	if expected <= 0:
		_fail("tap_forward_x_ground_sequence no declara pasos que salgan con RT=%s." % with_meter)
		return

	# `_window_id` sube una vez por `begin_damage_window`, y una vez mas por el `end_damage_window`
	# que hace `begin_routine` al arrancar la cadena. Ese +1 es el offset que se descuenta abajo.
	var before: int = sword._window_id
	await sword.run_attack_sequence(&"check_split", sequence, with_meter)
	var opened: int = sword._window_id - before - 1
	if opened != expected:
		_fail("con RT=%s la cadena abrio %d ventanas de dano y la secuencia declara %d pasos. "
				% [with_meter, opened, expected]
				+ "Una ventana por paso es lo que hace que N golpes cobren N veces.")

## Misma cuenta que hace el runner, escrita aparte a proposito: si las dos coinciden, el dato y el
## motor siguen de acuerdo.
func _expected_windows(sequence: AttackSequence, with_meter: bool) -> int:
	var total := 0
	for step in sequence.steps:
		if step.movement != null and step.movement.rt_only and not with_meter:
			continue
		if step.requires_previous_hit:
			continue  # en headless no conecta nada, asi que el runner lo saltea
		total += step.repeat_with_meter if with_meter and step.repeat_with_meter >= 0 \
				else step.repeat
	return total

func _fail(message: String) -> void:
	_failures.append(message)

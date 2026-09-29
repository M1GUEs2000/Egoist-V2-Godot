extends SceneTree
## Check enfocado del contrato de los X cargados de la Espada (suelo y aire).
##
##   & $GODOT --headless --path . --log-file .godot/codex-charged-x.log \
##       --script res://tools/check_sword_charged_x.gd

const TUNING_PATH := "res://data/weapons/sword/sword_tuning.tres"

func _initialize() -> void:
	var failures: Array[String] = []
	var tuning := load(TUNING_PATH) as SwordTuning
	if tuning == null:
		failures.append("sword_tuning.tres no carga como SwordTuning")
	else:
		_check_tuning(tuning, failures)
	if failures.is_empty():
		print("SWORD CHARGED X OK")
		quit()
		return
	for failure in failures:
		printerr("  FAIL: %s" % failure)
	printerr("SWORD CHARGED X FAIL (%d)" % failures.size())
	quit(1)

func _check_tuning(tuning: SwordTuning, failures: Array[String]) -> void:
	if tuning.charged_x_dash_hit_radius <= 0.0:
		failures.append("charged_x_dash_hit_radius debe ser positivo")
	_check_travel_step("charged_x_sequence", tuning.charged_x_sequence, &"air_charged_x", failures)
	_check_travel_step("ground_charged_x_sequence", tuning.ground_charged_x_sequence,
			&"ground_charged_x", failures)
	if tuning.charged_x_follow_up == null or tuning.charged_x_follow_up.steps.is_empty():
		failures.append("charged_x_follow_up vacio: el aereo sin sweet spot no remata")
	if tuning.charged_x_hit_gap < 0.0:
		failures.append("charged_x_hit_gap no puede ser negativo")
	if tuning.charged_x_sweet_overshoot < 0.0:
		failures.append("charged_x_sweet_overshoot no puede ser negativo")
	if tuning.charged_x_sweet_return_gap < 0.0:
		failures.append("charged_x_sweet_return_gap no puede ser negativo")
	for field: String in ["charged_x_sweet_first_floater", "charged_x_sweet_second_floater"]:
		var floater := tuning.get(field) as FloaterSettings
		if floater == null or floater.duration <= 0.0:
			failures.append("%s vacio: el sweet spot aereo deja caer a Player y enemigo" % field)
	if tuning.ground_charged_x_sweet_launch == null:
		failures.append("ground_charged_x_sweet_launch es null: el sweet spot de suelo no lanza")

## Los dos X cargados son un solo paso cuyo Mover del Player ES el recorrido: sin `player_travel`
## no se mueve, sin `maintain_animation` pierde la pose de Sword_Dash y sin WALL atraviesa paredes.
func _check_travel_step(field: String, sequence: AttackSequence, choreography: StringName,
		failures: Array[String]) -> void:
	if sequence == null or sequence.steps.size() != 1:
		failures.append("%s debe tener exactamente 1 paso" % field)
		return
	var step := sequence.steps[0]
	if step.choreography != choreography:
		failures.append("%s: el paso debe ser %s" % [field, choreography])
	if step.movement == null or step.movement.player_travel == null:
		failures.append("%s: el paso debe declarar player_travel (es el recorrido)" % field)
		return
	var travel := step.movement.player_travel
	if not travel.maintain_animation:
		failures.append("%s: el recorrido debe sostener la pose (maintain_animation)" % field)
	if (travel.stop_on & MoverSettings.STOP_ON_WALL) == 0:
		failures.append("%s: el recorrido debe cortar en pared" % field)

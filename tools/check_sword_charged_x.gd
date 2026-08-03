extends SceneTree
## Check enfocado del contrato especial de X cargado de la Espada.
##
##   & $GODOT --headless --path . --log-file .godot/codex-charged-x.log \
##       --script res://tools/check_sword_charged_x.gd

func _initialize() -> void:
	var failures: Array[String] = []
	var tuning := load("res://data/sword_tuning.tres") as SwordTuning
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
	if tuning.charged_x_dash_distance <= 0.0:
		failures.append("charged_x_dash_distance debe ser positiva")
	if tuning.charged_x_dash_hit_radius <= 0.0:
		failures.append("charged_x_dash_hit_radius debe ser positivo")
	if tuning.charged_x_dash_exit_offset <= 0.0:
		failures.append("charged_x_dash_exit_offset debe ser positivo")
	var sequence := tuning.charged_x_sequence
	if sequence == null or sequence.steps.size() != 2:
		failures.append("charged_x_sequence debe contener dash + launcher sweet")
		return
	var dash_step := sequence.steps[0]
	var launcher_step := sequence.steps[1]
	if dash_step.choreography != &"charged_x_dash" or dash_step.movement != null:
		failures.append("el primer paso debe delegar movimiento a force_dash")
	if launcher_step.choreography != &"charged_x_sweet_launcher":
		failures.append("el segundo paso debe ser charged_x_sweet_launcher")
	if not launcher_step.uses_vertical_hitbox or not launcher_step.requires_previous_hit:
		failures.append("el launcher debe usar VerticalHitbox y exigir impacto del dash")
	if launcher_step.repeat != 0 or launcher_step.repeat_with_meter != 1:
		failures.append("el launcher debe existir solo en la variante sweet")
	if launcher_step.movement == null or not launcher_step.movement.rt_only:
		failures.append("el perfil del launcher debe ser rt_only")
	elif launcher_step.movement.enemy_travel_at \
			!= AttackMovementProfile.EnemyTravelAt.BEFORE_DAMAGE:
		failures.append("el launcher debe elevar al enemigo antes del dano")

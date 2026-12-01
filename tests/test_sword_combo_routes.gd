@tool
extends McpTestSuite
## Los combos emparejados deben conservar indices y ramas al cambiar de boton.

func suite_name() -> String:
	return "sword_combo_routes"

func test_templates_match_the_simplified_combos() -> void:
	var tuning := _load_tuning()
	var overlay := ComboListOverlay.new()
	for button: String in ["X", "Y"]:
		var ground := tuning.ground_combo if button == "X" else tuning.heavy_ground_combo
		# X alarga sus ramas con un press mas (2026-11-12); Y las conserva. Una Y en la rama de X
		# que ya no tiene par en Y saca el ultimo golpe de la rama de Y (runner).
		var ground_expected: Array[String] = ["B B B B",
				"B B espera B B B" if button == "X" else "B B espera B B",
				"B B B espera B B" if button == "X" else "B B B espera B"]
		_check_templates(overlay._combos_of(ground, button), ground_expected, button)
	_check_templates(overlay._combos_of(tuning.air_combo, "X"),
			["B B B", "B B espera B B", "B B espera B espera B B"], "X")
	overlay.free()

func test_paired_routes_have_matching_indices_and_cuts() -> void:
	var tuning := _load_tuning()
	_check_pair(tuning.ground_combo.steps, tuning.heavy_ground_combo.steps, false, true)

func test_air_y_push_and_plunge() -> void:
	var tuning := _load_tuning()
	var neutral := tuning.tap_neutral_y_air_sequence
	assert_true(neutral.auto_chain and neutral.steps.size() == 1, "Y neutro tiene un solo golpe")
	var push := neutral.steps[0].movement
	assert_true(is_zero_approx(push.enemy_push.angle_degrees) and push.enemy_push.especial != null
			and push.enemy_push.apex_allow_horizontal, "push especial a cero grados")
	assert_true(push.player_travel.only_floater and push.player_travel.float_fall_scale > 0.0
			and push.player_travel.float_fall_scale < 1.0, "Floater de caida parcial")
	var plunge := tuning.tap_back_y_air_plunge_sequence
	assert_true(plunge.auto_chain and plunge.steps.size() == 1, "plunge de un golpe")
	var down := plunge.steps[0].movement
	assert_true(down.player_hit_travel == null and down.player_travel_at_window_end
			and down.player_travel.direction == MoverSettings.Direction.DOWN,
			"el jugador baja al terminar la ventana aunque falle")
	assert_true(down.enemy_travel_at == AttackMovementProfile.EnemyTravelAt.WINDOW_END
			and down.enemy_travel.direction == MoverSettings.Direction.DOWN,
			"el enemigo golpeado baja con el jugador")

func test_sword_medium_and_long_reach_and_charged_y() -> void:
	var tuning := _load_tuning()
	assert_true(tuning.extension_reach > 0.0 and tuning.extension_x_rt_reach > tuning.extension_reach,
			"X con RT conserva mas alcance que X normal")
	var charged_y := tuning.charged_y_projectile_sequence
	assert_true(charged_y.resource_path.ends_with("/sword_charged_x_projectile.tres"),
			"Y cargado usa la secuencia del tajo recto de X")
	assert_true(charged_y.steps.size() == 1, "un paso de disparo repetible")
	var shot := charged_y.steps[0]
	assert_true(shot.fires_projectile and shot.choreography == &""
			and shot.repeat == 1 and shot.repeat_with_meter == 2,
			"un tajo normal y dos con sweet spot")

func _load_tuning() -> SwordTuning:
	return ResourceLoader.load("res://data/weapons/sword/sword_tuning.tres", "",
			ResourceLoader.CACHE_MODE_IGNORE_DEEP) as SwordTuning

func _check_templates(actual: Array[String], templates: Array[String], button: String) -> void:
	assert_true(actual.size() == templates.size(), "exactamente tres rutas de %s: %s" % [button, actual])
	for template: String in templates:
		var expected := template.replace("B", button)
		assert_true(actual.has(expected), "existe " + expected)

## Los pasos que piden un press: un doble corte (`auto_advance`) es un solo press y cuenta como su
## ULTIMO paso, que es el que lleva la espera y la rama.
func _presses(steps: Array[AttackStep]) -> Array[AttackStep]:
	var presses: Array[AttackStep] = []
	for step: AttackStep in steps:
		if not step.auto_advance:
			presses.append(step)
	return presses

func _check_pair(x_all: Array[AttackStep], y_all: Array[AttackStep], vertical: bool,
		free_ground_cuts := false, in_branch := false) -> void:
	# Con cortes libres (los eligio Tutupa golpe por golpe, con dobles cortes de un press) X/Y se
	# alinean por press; sin ellos, paso a paso. Hoy tierra y aire van libres.
	var x_steps := _presses(x_all) if free_ground_cuts else x_all
	var y_steps := _presses(y_all) if free_ground_cuts else y_all
	# En una rama X puede tener mas presses que Y: los que sobran caen en el finisher de Y.
	if in_branch:
		assert_true(x_steps.size() >= y_steps.size(), "la rama de X no es mas corta que la de Y")
	else:
		assert_true(x_steps.size() == y_steps.size(), "X/Y conservan el mismo numero de presses")
	if x_steps.size() < y_steps.size() or (not in_branch and x_steps.size() != y_steps.size()):
		return
	for index: int in y_steps.size():
		var x := x_steps[index]
		var y := y_steps[index]
		assert_true(x.button == "X" and y.button == "Y", "cada perfil conserva su boton")
		assert_true((x.wait_threshold > 0.0) == (y.wait_threshold > 0.0), "mismos puntos de ramificacion")
		if not x.wait_steps.is_empty():
			assert_true(is_equal_approx(x.wait_threshold, 0.2), "espera X de 0.20 s")
			assert_true(is_equal_approx(y.wait_threshold, 0.13), "espera Y de 0.13 s")
		for step: AttackStep in [x, y]:
			assert_true(step.repeat == 1, "un golpe por paso")
			assert_true(step.y_steps.is_empty() and step.wait_y_steps.is_empty(), "sin ramas mixtas antiguas")
			# Los cortes terrestres los eligio Tutupa golpe por golpe (2026-11-11, X e Y): horizontal,
			# diagonales, vertical, estocadas ("tabla" = la carta del clip o la recta de `slash`),
			# dobles cortes y slam. Solo se exige que sean validos; el patron de abajo queda para el aire.
			if free_ground_cuts:
				assert_true(step.cut == "tabla" or AttackStep.CUTS.has(step.cut), "corte valido: %s" % step.cut)
				continue
			assert_true(not step.auto_advance, "un tap por golpe")
			assert_true(step.slash == null, "carta basica, sin slash propio: %s" % step.resource_path)
			assert_true(step.resolved_slash() != null, "carta orientada por corte: %s" % step.cut)
			if vertical:
				var family := "horizontal_" if x_steps.size() == 1 else "vertical_"
				assert_true(step.cut.begins_with(family), "la espera final es horizontal; la rama de dos golpes es vertical")
			else:
				var expected := "diagonal_izquierda_arriba_a_derecha_abajo" if index % 2 == 0 \
						else "diagonal_derecha_arriba_a_izquierda_abajo"
				assert_true(step.cut == expected, "diagonales descendentes alternadas desde izquierda")
		_check_pair(x.wait_steps, y.wait_steps, true, free_ground_cuts, true)

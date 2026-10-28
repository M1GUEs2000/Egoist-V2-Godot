@tool
extends McpTestSuite
## Vigila la tabla de slash cards por animacion de la Espada (WeaponTuning.slash_by_clip): cada clip
## que usa la Espada tiene su arco, asi todo golpe que repita esa animacion lo dibuja. Desde que la
## hoja recorre la carta (CardBlade) es mas que un dibujo: un golpe sin carta no mueve la hoja.

const TUNING := "res://data/weapons/sword/sword_tuning.tres"
const CLIPS := [&"Sword_Regular_A", &"Sword_Regular_B", &"Sword_Regular_C", &"Sword_Dash",
		&"Sword_Launcher", &"Sword_Heavy_Combo", &"Sword_Lunge"]
const ARCS := ["res://visual/vfx_slash_basico.tscn", "res://visual/vfx_slash_recto.tscn",
		"res://visual/vfx_slash_circulo.tscn", "res://visual/vfx_slash_blanco.tscn"]

func suite_name() -> String:
	return "slash_by_clip"

func test_sword_clips_have_a_slash() -> void:
	var tuning := ResourceLoader.load(TUNING, "", ResourceLoader.CACHE_MODE_REPLACE_DEEP) as WeaponTuning
	assert_true(tuning != null, "carga el tuning de la Espada")
	for clip: StringName in CLIPS:
		var placement := tuning.slash_by_clip.get(clip) as SlashPlacement
		assert_true(placement != null, "%s tiene slash card" % clip)
		if placement != null:
			assert_true(placement.scene != null, "%s tiene escena de arco" % clip)

## Gestos con card propia por golpe (AttackStep.slash), que pisa la de su animacion: si el paso la
## pierde, el golpe vuelve en silencio a la card compartida del clip.
func test_gesture_steps_override_their_slash() -> void:
	var cases := {
		"res://data/weapons/sword/attacks/sword_x_jump.tres": "res://visual/vfx_slash_recto.tscn",
		"res://data/weapons/sword/attacks/sword_tap_forward_x_ground.tres": "res://visual/vfx_slash_circulo.tscn",
	}
	for path: String in cases:
		var seq := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE_DEEP) as AttackSequence
		assert_true(seq != null, "carga %s" % path)
		if seq == null:
			continue
		var with_card := 0
		for step: AttackStep in seq.steps:
			if step.slash != null and step.slash.scene != null \
					and step.slash.scene.resource_path == cases[path]:
				with_card += 1
		assert_true(with_card >= 2, "%s: %d pasos con %s" % [path.get_file(), with_card, cases[path].get_file()])

## El recto del X + Salto acompana la subida: su largo (-Z del arco) apunta arriba y al frente, como
## el Mover del Player (pitch 70), y su filo convexo (+X del arco) mira al frente.
func test_x_jump_slash_follows_the_rise() -> void:
	var seq := ResourceLoader.load("res://data/weapons/sword/attacks/sword_x_jump.tres", "",
			ResourceLoader.CACHE_MODE_REPLACE_DEEP) as AttackSequence
	var slash := seq.steps[0].slash
	assert_true(slash != null, "la subida tiene card propia")
	if slash == null:
		return
	var basis := Basis.from_euler(slash.rotation_degrees * (PI / 180.0))
	var length_dir := basis * Vector3.FORWARD
	assert_true(length_dir.y > 0.9 and length_dir.z < -0.2, "el largo sube hacia el frente: %s" % length_dir)
	assert_true((basis * Vector3.RIGHT).z < -0.5, "el filo mira al frente: %s" % (basis * Vector3.RIGHT))

## El glb nuevo tiene que traer las cuatro capas con el nombre que VfxSlashArc busca por sufijo.
func test_new_arcs_bind_four_layers() -> void:
	for path: String in ["res://visual/vfx_slash_recto.tscn", "res://visual/vfx_slash_circulo.tscn",
			"res://visual/vfx_slash_blanco.tscn"]:
		var scene := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE_DEEP) as PackedScene
		assert_true(scene != null, "carga %s" % path)
		if scene == null:
			continue
		var arc := scene.instantiate() as VfxSlashArc
		assert_true(arc != null, "%s es un VfxSlashArc" % path)
		if arc == null:
			continue
		arc.one_shot = false
		arc._bind_layers()
		assert_eq(arc._meshes.size(), 4, "%s liga Wind/Base/Highlight/Specks" % path.get_file())
		arc.free()

## Cada `AttackStep.cut` barre hacia donde dice su nombre: se mide la cabeza de la carta basica a un
## cuarto y a tres cuartos del corte (el tramo del frente) con el giro y el espejo que arma el paso.
## Signo esperado de (derecha, arriba) entre esos dos puntos.
const CUT_SWEEPS := {
	"horizontal_izquierda_a_derecha": Vector2(1, 0), "horizontal_derecha_a_izquierda": Vector2(-1, 0),
	"vertical_arriba_a_abajo": Vector2(0, -1), "vertical_abajo_a_arriba": Vector2(0, 1),
	"diagonal_izquierda_abajo_a_derecha_arriba": Vector2(1, 1),
	"diagonal_izquierda_arriba_a_derecha_abajo": Vector2(1, -1),
	"diagonal_derecha_abajo_a_izquierda_arriba": Vector2(-1, 1),
	"diagonal_derecha_arriba_a_izquierda_abajo": Vector2(-1, -1),
}

func test_every_cut_sweeps_where_it_says() -> void:
	assert_eq(CUT_SWEEPS.size(), AttackStep.CUTS.size(), "cada direccion tiene su caso")
	var arc := (load(ARCS[0]) as PackedScene).instantiate() as VfxSlashArc
	arc.one_shot = false
	arc._bind_layers()
	var step := AttackStep.new()
	for cut: String in CUT_SWEEPS:
		step.cut = cut
		var p := step.resolved_slash()
		assert_true(p != null and p.scene != null, "%s arma una carta" % cut)
		if p == null:
			continue
		var local := Transform3D(Basis.from_euler(p.rotation_degrees * (PI / 180.0)), Vector3.ZERO)
		local = local.scaled_local(Vector3(-1.0 if p.mirror else 1.0, 1.0, 1.0))
		var delta := local * arc.head_edges(0.75)[1] - local * arc.head_edges(0.25)[1]
		var want: Vector2 = CUT_SWEEPS[cut]
		var got := Vector2(signf(snappedf(delta.x, 0.01)), signf(snappedf(delta.y, 0.01)))
		assert_eq(got, want, "%s barre %s (delta %s)" % [cut, want, delta])
	arc.free()

## CardBlade para la hoja en la cabeza del corte: cada carta tiene que poder decir donde esta, con el
## borde externo afuera del interno y la cabeza avanzando a lo largo.
func test_arcs_report_their_head() -> void:
	for path: String in ARCS:
		var scene := ResourceLoader.load(path) as PackedScene
		var arc := scene.instantiate() as VfxSlashArc if scene != null else null
		assert_true(arc != null, "carga %s" % path)
		if arc == null:
			continue
		arc.one_shot = false
		arc._bind_layers()
		var start := arc.head_edges(0.0)
		# A mitad y no al final: el circulo cierra donde arranco.
		var middle := arc.head_edges(0.5)
		assert_eq(start.size(), 2, "%s: bordes al arrancar" % path.get_file())
		if start.size() == 2 and middle.size() == 2:
			assert_true(start[0].distance_to(start[1]) > 0.1, "%s: la carta tiene ancho" % path.get_file())
			assert_true(start[1].distance_to(middle[1]) > 0.5, "%s: la cabeza recorre la carta" % path.get_file())
		arc.free()

@tool
extends McpTestSuite
## Vigila la tabla de slash cards por animacion de la Espada (WeaponTuning.slash_by_clip): cada clip
## del combo terrestre tiene su arco, asi todo golpe que repita esa animacion lo dibuja.

const TUNING := "res://data/weapons/sword/sword_tuning.tres"
const CLIPS := [&"Sword_Regular_A", &"Sword_Dash", &"Sword_Regular_C", &"Sword_Launcher"]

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

## El glb nuevo tiene que traer las cuatro capas con el nombre que VfxSlashArc busca por sufijo.
func test_new_arcs_bind_four_layers() -> void:
	for path: String in ["res://visual/vfx_slash_recto.tscn", "res://visual/vfx_slash_circulo.tscn"]:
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

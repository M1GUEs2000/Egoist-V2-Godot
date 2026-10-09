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

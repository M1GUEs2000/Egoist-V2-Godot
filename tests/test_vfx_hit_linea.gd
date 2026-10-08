@tool
extends McpTestSuite
## Vigila el puente Blender -> Godot del impacto "linea" (VfxHitLinea):
##   - cada capa del glb recibe SU material de Godot por el mapeo del .import (si un re-export de
##     Blender renombra un material, la capa sale con el PBR que exporta Blender y no avisa);
##   - el glb trae UNA animacion (el modo de export por objeto deja 35 sueltas que nadie reproduce);
##   - la escena cumple el duck typing de VfxInjector, incluido el escalon del golpe potenciado.

const SCENE := "res://visual/vfx_hit_linea.tscn"

const MATERIALS := {
	"HitLinea_Linea": "res://visual/vfx_hit_linea_linea.tres",
	"HitLinea_Chispa": "res://visual/vfx_hit_linea_chispa.tres",
	"HitLinea_Destello": "res://visual/vfx_hit_linea_destello.tres",
}

func suite_name() -> String:
	return "vfx_hit_linea"

func test_each_layer_gets_its_godot_material() -> void:
	var vfx := (load(SCENE) as PackedScene).instantiate()
	var counts := {}
	for node in vfx.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for prefix: String in MATERIALS:
			if mesh.name.begins_with(prefix):
				var mat := mesh.mesh.surface_get_material(0)
				assert_true(mat != null, "%s sin material" % mesh.name)
				if mat != null:
					assert_eq(mat.resource_path, MATERIALS[prefix], "%s con material equivocado" % mesh.name)
				counts[prefix] = int(counts.get(prefix, 0)) + 1
	assert_eq(counts.get("HitLinea_Linea", 0), 1, "una sola linea")
	assert_eq(counts.get("HitLinea_Chispa", 0), 24, "24 chispas")
	assert_eq(counts.get("HitLinea_Destello", 0), 10, "destello central + 9")
	vfx.free()

func test_glb_brings_one_animation() -> void:
	var vfx := (load(SCENE) as PackedScene).instantiate()
	var players := vfx.find_children("*", "AnimationPlayer", true, false)
	assert_eq(players.size(), 1)
	if players.size() == 1:
		var names := Array((players[0] as AnimationPlayer).get_animation_list()).filter(
				func(n: StringName) -> bool: return n != &"RESET")
		assert_eq(names.size(), 1, "una sola animacion con todo el timing")
		if names.size() == 1:
			assert_gt((players[0] as AnimationPlayer).get_animation(names[0]).length, 0.3)
	vfx.free()

func test_scene_honours_vfx_injector_contract() -> void:
	var vfx := (load(SCENE) as PackedScene).instantiate()
	for prop in ["one_shot", "duration", "tint_color", "fringe_color", "brightness", "slash_width"]:
		assert_true(prop in vfx, "falta %s" % prop)
	assert_true(vfx.has_method("play"))
	assert_true(vfx.has_signal("finished"))
	vfx.free()

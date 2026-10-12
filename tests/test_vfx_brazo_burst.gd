@tool
extends McpTestSuite
## Vigila el estallido de salida/vuelta del Brazo (VfxBrazoBurst + assets/vfx/BrazoSalida.glb): que
## el glb traiga sus tres capas con los materiales del Brazo, que el script las encuentre y que el
## color se pueda cambiar desde afuera (apply_look), porque se piensa reusar en otros colores.

const SCENE := "res://visual/vfx_brazo_salida.tscn"
const TUNING := "res://data/arm_tuning.tres"
const STAR_SCENE := "res://visual/vfx_brazo_agarre.tscn"

func suite_name() -> String:
	return "vfx_brazo_burst"

func _instance() -> VfxBrazoBurst:
	var scene := ResourceLoader.load(SCENE, "", ResourceLoader.CACHE_MODE_REPLACE_DEEP) as PackedScene
	assert_true(scene != null, "carga %s" % SCENE)
	if scene == null:
		return null
	var vfx := scene.instantiate() as VfxBrazoBurst
	assert_true(vfx != null, "la raiz es VfxBrazoBurst")
	return vfx

## Cada capa lleva el .tres del Brazo (mapeo por nombre de material en el .import del glb). Sin el
## mapeo el glb cae al material de Blender, que en Godot sale opaco y sin dither.
func test_layers_use_arm_materials() -> void:
	var vfx := _instance()
	if vfx == null:
		return
	var expected := {"Lengua": "vfx_brazo_lengua.tres", "Chispa": "vfx_brazo_chispa.tres",
			"Destello": "vfx_brazo_destello.tres"}
	var counts := {"Lengua": 0, "Chispa": 0, "Destello": 0}
	for node in vfx.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for tag: String in expected:
			if String(mesh.name).contains(tag):
				counts[tag] += 1
				var mat := mesh.mesh.surface_get_material(0)
				assert_true(mat != null and mat.resource_path.ends_with(expected[tag]),
						"%s usa %s (tiene %s)" % [mesh.name, expected[tag],
						mat.resource_path if mat != null else "nada"])
	assert_eq(counts["Lengua"], 11, "11 lenguas")
	assert_eq(counts["Chispa"], 14, "14 chispas")
	assert_eq(counts["Destello"], 1, "1 estrella")
	vfx.free()

## El glb trae UNA animacion (todas las acciones fusionadas) y dura lo de Blender: 0.4 s.
func test_single_animation() -> void:
	var vfx := _instance()
	if vfx == null:
		return
	var players := vfx.find_children("*", "AnimationPlayer", true, false)
	assert_eq(players.size(), 1, "un AnimationPlayer")
	if players.size() == 1:
		var anim := players[0] as AnimationPlayer
		var names := Array(anim.get_animation_list()).filter(func(n: StringName) -> bool: return n != &"RESET")
		assert_eq(names.size(), 1, "una sola animacion: %s" % [names])
		if names.size() == 1:
			assert_true(absf(anim.get_animation(names[0]).length - 0.4) < 0.05,
					"dura ~0.4 s (%.3f)" % anim.get_animation(names[0]).length)
	vfx.free()

## El import glTF (Z-arriba -> Y-arriba) acuesta el efecto en XZ: VfxBrazoBurst._UPRIGHT lo levanta.
## Si un re-export cambiara el eje, el efecto volveria a verse aplastado.
func test_glb_lies_flat_on_xz() -> void:
	var vfx := _instance()
	if vfx == null:
		return
	for node in vfx.find_children("*Lengua*", "MeshInstance3D", true, false):
		var box := (node as MeshInstance3D).mesh.get_aabb()
		assert_true(box.size.y < 0.001 and box.size.z > 0.5, "lengua acostada en XZ: %s" % box.size)
		break
	vfx.free()

## El estallido es REDONDO: en su pico las lenguas llegan igual de lejos para los cuatro lados. La
## version vieja (de impacto contra el piso) tenia las de abajo a la mitad y se leia aplastada.
func test_burst_is_round() -> void:
	var vfx := _instance()
	if vfx == null:
		return
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(vfx)
	var model := vfx.get_child(0) as Node3D
	model.global_transform = Transform3D.IDENTITY
	var anim := vfx.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for n in anim.get_animation_list():
		if n != &"RESET":
			anim.play(n)
	anim.seek(0.25, true)
	var box := AABB()
	var first := true
	for node in model.find_children("*Lengua*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var b := mesh.global_transform * mesh.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var ratio := box.size.x / maxf(box.size.z, 0.0001)
	assert_true(ratio > 0.85 and ratio < 1.15, "lenguas redondas en el pico: %s" % box.size)
	assert_true(absf(box.get_center().x) < 0.25 and absf(box.get_center().z) < 0.25,
			"centradas en el muñon: %s" % box.get_center())
	root.remove_child(vfx)
	vfx.free()

## apply_look pinta el efecto: tint/fringe/brightness llegan como propiedades del nodo.
func test_color_is_replaceable() -> void:
	var vfx := _instance()
	if vfx == null:
		return
	VfxInjector.apply_look(vfx, true, Color.GREEN, Color.BLUE, 2.0)
	assert_eq(vfx.tint_color, Color.GREEN, "tint_color reemplazable")
	assert_eq(vfx.fringe_color, Color.BLUE, "fringe_color reemplazable")
	assert_eq(vfx.brightness, 2.0, "brightness reemplazable")
	vfx.free()

## La cinta del Brazo se pinta con la cuerda trenzada; la de los bloques de traversal NO cambia.
func test_arm_tether_uses_rope_shader() -> void:
	var tuning := ResourceLoader.load(TUNING, "", ResourceLoader.CACHE_MODE_REPLACE_DEEP) as ArmTuning
	if tuning == null:
		return
	var arm := VfxTether.new()
	arm.configure_arm(tuning)
	var arm_mat := arm.get("_material") as ShaderMaterial
	assert_true(arm_mat != null and arm_mat.shader == VfxTether.ARM_ROPE_SHADER, "el Brazo usa vfx_arm_rope")
	var block := VfxTether.new()
	block.configure(TraversalBlockTuning.new())
	var block_mat := block.get("_material") as ShaderMaterial
	assert_true(block_mat != null and block_mat.shader == VfxTether.SHADER, "los bloques siguen con vfx_tether")
	arm.free()
	block.free()

## El Brazo lo dispara desde ArmTuning: si se pierde la escena, la salida queda sin efecto en silencio.
func test_arm_tuning_points_to_burst() -> void:
	var tuning := ResourceLoader.load(TUNING, "", ResourceLoader.CACHE_MODE_REPLACE_DEEP) as ArmTuning
	assert_true(tuning != null, "carga ArmTuning")
	if tuning == null:
		return
	assert_true(tuning.burst_vfx_scene != null and tuning.burst_vfx_scene.resource_path == SCENE,
			"burst_vfx_scene apunta a %s" % SCENE)

## La estrella del agarre (BrazoAgarre.glb) es SOLO la estrella, con el material del Brazo, y
## ArmTuning la apunta: sin ella el filo vuelve al zarpazo viejo en silencio.
func test_grab_star() -> void:
	var tuning := ResourceLoader.load(TUNING, "", ResourceLoader.CACHE_MODE_REPLACE_DEEP) as ArmTuning
	assert_true(tuning != null and tuning.grab_star_vfx_scene != null
			and tuning.grab_star_vfx_scene.resource_path == STAR_SCENE,
			"grab_star_vfx_scene apunta a %s" % STAR_SCENE)
	var scene := ResourceLoader.load(STAR_SCENE, "", ResourceLoader.CACHE_MODE_REPLACE_DEEP) as PackedScene
	assert_true(scene != null, "carga %s" % STAR_SCENE)
	if scene == null:
		return
	var vfx := scene.instantiate() as VfxBrazoBurst
	assert_true(vfx != null, "la raiz es VfxBrazoBurst")
	if vfx == null:
		return
	var meshes := vfx.find_children("*", "MeshInstance3D", true, false)
	assert_eq(meshes.size(), 1, "solo la estrella")
	for node in meshes:
		var mat := (node as MeshInstance3D).mesh.surface_get_material(0)
		assert_true(mat != null and mat.resource_path.ends_with("vfx_brazo_destello.tres"),
				"la estrella usa vfx_brazo_destello.tres")
	vfx.free()

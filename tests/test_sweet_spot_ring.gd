@tool
extends McpTestSuite
## Vigila el reloj del sweet spot de las armas (SweetSpotRing + assets/vfx/CirculoCierre.glb): que el
## glb traiga sus cinco clips completos con los materiales de vfx_hit_linea, y que cada momento de la
## carga dispare el clip que le toca:
##   cargando -> Previo · ventana -> Unido · soltar en la ventana -> UnidoRevienta
##   soltar antes o pasarse -> PulsaRevienta · cortar sin cargado -> PulsaApaga

const SCENE := "res://visual/sweet_spot_ring.tscn"
const WEAPONS := ["res://combat/weapons/sword/sword.tscn", "res://combat/weapons/mace/mace.tscn"]
## Ventana de prueba (la de la Espada): abre a 0.4 s y dura 0.15 s.
const START := 0.4
const DURATION := 0.15
## Piezas del glb: 2 arcos, anillo, 16 chispas y la estrella.
const PIECES := 20

func suite_name() -> String:
	return "sweet_spot_ring"

func _ring() -> SweetSpotRing:
	var scene := ResourceLoader.load(SCENE, "", ResourceLoader.CACHE_MODE_REPLACE_DEEP) as PackedScene
	assert_true(scene != null, "carga %s" % SCENE)
	if scene == null:
		return null
	var ring := scene.instantiate() as SweetSpotRing
	assert_true(ring != null, "la raiz es SweetSpotRing")
	if ring == null:
		return null
	(Engine.get_main_loop() as SceneTree).root.add_child(ring)
	track(ring)
	return ring

func _anim(ring: SweetSpotRing) -> AnimationPlayer:
	return ring.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer

func _charge(ring: SweetSpotRing, held: float, charging := true) -> void:
	ring.update_charge(held, START, DURATION, Color.WHITE, charging)

func _clip(ring: SweetSpotRing) -> String:
	return String(_anim(ring).current_animation) if (ring.get_child(0) as Node3D).visible else ""

## Cada clip fija TODAS las piezas: si el import borra los tracks constantes, un clip hereda lo que
## dejo el anterior (el anillo del Unido apareceria en medio del Previo siguiente).
func test_glb_has_five_complete_clips() -> void:
	var ring := _ring()
	if ring == null:
		return
	var anim := _anim(ring)
	for clip: StringName in [&"Previo", &"Unido", &"UnidoRevienta", &"PulsaRevienta", &"PulsaApaga"]:
		assert_true(anim.has_animation(clip), "trae el clip %s" % clip)
		if not anim.has_animation(clip):
			continue
		var animation := anim.get_animation(clip)
		var nodes := {}
		for track_index in animation.get_track_count():
			nodes[String(animation.track_get_path(track_index)).get_slice(":", 0)] = true
		assert_eq(nodes.size(), PIECES, "%s anima las %d piezas" % [clip, PIECES])

## Sin el mapeo del .import el glb cae al material de Blender: opaco y sin dither.
func test_pieces_use_hit_linea_shader() -> void:
	var ring := _ring()
	if ring == null:
		return
	var meshes := ring.find_children("*", "MeshInstance3D", true, false)
	assert_eq(meshes.size(), PIECES, "el glb trae las %d piezas" % PIECES)
	for node in meshes:
		var mesh := node as MeshInstance3D
		var mat := mesh.get_active_material(0) as ShaderMaterial
		assert_true(mat != null and mat.shader != null
				and mat.shader.resource_path == "res://visual/vfx_hit_linea.gdshader",
				"%s usa vfx_hit_linea.gdshader" % mesh.name)

func test_weapons_mount_the_ring() -> void:
	for path: String in WEAPONS:
		var source := FileAccess.get_file_as_string(path)
		assert_true(source.contains(SCENE)
				and source.contains("[node name=\"SweetSpotRing\" parent=\"Hand/Pivot\""),
				"%s monta SweetSpotRing bajo Hand/Pivot" % path.get_file())

func test_tap_draws_nothing() -> void:
	var ring := _ring()
	if ring == null:
		return
	_charge(ring, 0.1)
	assert_eq(_clip(ring), "", "un tap no dibuja el reloj")

## El Previo se posiciona con el tiempo sostenido: el circulo se cierra justo en sweet_spot_start.
func test_charge_closes_on_window_start() -> void:
	var ring := _ring()
	if ring == null:
		return
	var anim := _anim(ring)
	_charge(ring, ring.reveal_delay + (START - ring.reveal_delay) * 0.5)
	assert_eq(_clip(ring), "Previo", "cargando muestra el Previo")
	var half := anim.get_animation(&"Previo").length * 0.5
	assert_true(absf(anim.current_animation_position - half) < 0.02,
			"a mitad de camino el Previo va por la mitad (%s)" % anim.current_animation_position)
	_charge(ring, START + 0.01)
	assert_eq(_clip(ring), "Unido", "al entrar a la ventana pasa al Unido")

func test_release_in_window_bursts() -> void:
	var ring := _ring()
	if ring == null:
		return
	_charge(ring, 0.3)
	_charge(ring, 0.45)
	_charge(ring, 0.45, false)
	ring.resolve(true)
	assert_eq(_clip(ring), "UnidoRevienta", "soltar en la ventana revienta unido")
	assert_true(ring.top_level, "el final se suelta de la mano y queda en el mundo")

func test_release_early_is_a_miss() -> void:
	var ring := _ring()
	if ring == null:
		return
	_charge(ring, 0.3)
	_charge(ring, 0.3, false)
	ring.resolve(false)
	assert_eq(_clip(ring), "PulsaRevienta", "soltar antes de unirse revienta pulsando")

func test_window_passing_is_a_miss() -> void:
	var ring := _ring()
	if ring == null:
		return
	_charge(ring, 0.3)
	_charge(ring, 0.45)
	_charge(ring, START + DURATION + 0.01)
	assert_eq(_clip(ring), "PulsaRevienta", "pasarse sosteniendo revienta pulsando")
	# Sigue el MISMO press: ni reabre el reloj ni el resolve de despues pisa el final.
	_charge(ring, 0.8)
	ring.resolve(false)
	assert_eq(_clip(ring), "PulsaRevienta", "el resto del press no lo pisa")

func test_cut_without_charged_fades() -> void:
	var ring := _ring()
	if ring == null:
		return
	ring.release_grace = 0.0
	_charge(ring, 0.45)
	_charge(ring, 0.45, false)
	ring._tick(0.0)
	assert_eq(_clip(ring), "PulsaApaga", "cortar la carga sin cargado se apaga pulsando")

## Un final no bloquea el press siguiente.
func test_new_press_restarts_the_clock() -> void:
	var ring := _ring()
	if ring == null:
		return
	_charge(ring, 0.45)
	_charge(ring, 0.45, false)
	ring.resolve(true)
	_charge(ring, 0.05)
	_charge(ring, 0.3)
	assert_eq(_clip(ring), "Previo", "el press siguiente vuelve a cargar")
	assert_false(ring.top_level, "y el reloj vuelve a la mano")

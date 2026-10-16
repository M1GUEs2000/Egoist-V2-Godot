@tool
extends McpTestSuite
## Vigila el reloj del sweet spot de las armas (SweetSpotRing + assets/vfx/CirculoCierre.glb): que el
## glb traiga sus cinco clips completos con los materiales de vfx_hit_linea, y que cada momento de la
## carga dispare el clip que le toca:
##   cargando -> Previo · ventana -> Unido · soltar en la ventana -> UnidoRevienta
##   seguir sosteniendo -> sigue Unido · soltar antes o despues de la ventana -> PulsaApaga
##   cortar sin cargado -> PulsaApaga
## Todo se queda en el arma salvo el UnidoRevienta, que queda donde revento.

const SCENE := "res://visual/sweet_spot_ring.tscn"
const WEAPONS := ["res://combat/weapons/sword/sword.tscn", "res://combat/weapons/mace/mace.tscn"]
## Ventana de prueba (la de la Espada): abre a 0.4 s y dura 0.15 s.
const START := 0.4
const DURATION := 0.15
## Piezas del glb: 2 arcos, anillo, 16 chispas y la estrella, mas el campo de estrellas del
## UnidoRevienta (14 astros con su nucleo y 5 chispitas cada uno).
const PIECES := 118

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
	assert_true(ring.top_level, "el UnidoRevienta queda en el mundo: no sigue al Player")
	# El press siguiente lo vuelve a colgar del arma, en su lugar.
	_charge(ring, 0.05)
	_charge(ring, 0.3)
	assert_false(ring.top_level, "al volver a cargar el reloj vuelve al arma")

func test_release_early_is_a_miss() -> void:
	var ring := _ring()
	if ring == null:
		return
	_charge(ring, 0.3)
	_charge(ring, 0.3, false)
	ring.resolve(false)
	assert_eq(_clip(ring), "PulsaApaga", "soltar antes de unirse se apaga suave")
	assert_false(ring.top_level, "el fallo se queda en el arma")

## Mientras no sueltes, el reloj sigue unido: pasarse de la ventana no revienta nada.
func test_holding_past_window_stays_joined() -> void:
	var ring := _ring()
	if ring == null:
		return
	var anim := _anim(ring)
	_charge(ring, 0.3)
	_charge(ring, 0.45)
	_charge(ring, START + DURATION + 0.5)
	assert_eq(_clip(ring), "Unido", "sosteniendo despues de la ventana sigue Unido")
	# Pasado el final del clip, la estrella vuelve a girar desde el tramo de loop.
	ring._tick(anim.get_animation(&"Unido").length + 0.1)
	assert_eq(_clip(ring), "Unido", "el Unido no se termina mientras sostenes")
	assert_true(anim.current_animation_position >= ring.window_loop_from - 0.001
			and anim.current_animation_position < 0.9,
			"loopea desde %s (va por %s)" % [ring.window_loop_from, anim.current_animation_position])
	_charge(ring, 2.0, false)
	ring.resolve(false)
	assert_eq(_clip(ring), "PulsaApaga", "soltar despues de la ventana se apaga suave")

## El loop no salta: chispas y onda ya se apagaron y la estrella esta a un multiplo de 90° del final
## (tiene 4 puntas).
func test_window_loop_is_seamless() -> void:
	var ring := _ring()
	if ring == null:
		return
	var anim := _anim(ring)
	var length := anim.get_animation(&"Unido").length
	_charge(ring, 0.45)
	var star := ring.find_children("*Estrella*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	anim.seek(ring.window_loop_from, true)
	var from_rot := star.rotation.y
	var from_scale := star.scale
	# El area del quad, no `scale.x`: la chispa esta rotada y el import reparte largo y ancho entre
	# x y z. Apagada queda en 0.001 de largo por 0.015 de ancho; viva pasa de 0.6 x 0.07.
	var sparks_on := 0
	for node in ring.find_children("*Chispa*", "MeshInstance3D", true, false):
		if absf((node as MeshInstance3D).basis.determinant()) > 0.001:
			sparks_on += 1
	anim.seek(length - 0.0001, true)
	var steps := (from_rot - star.rotation.y) / (PI * 0.5)
	assert_true(absf(steps - roundf(steps)) < 0.15 and absf(steps) >= 0.85,
			"la estrella gira un multiplo de 90° en el loop (%s cuartos)" % steps)
	assert_true(from_scale.is_equal_approx(star.scale), "la estrella no cambia de tamaño en el loop")
	assert_eq(sparks_on, 0, "en el tramo de loop ya no quedan chispas")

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

## Un cargado que sale con el boton todavia apretado deja `charging` prendido: el mismo press no
## puede volver a abrir el reloj encima de su final.
func test_resolved_press_does_not_reopen() -> void:
	var ring := _ring()
	if ring == null:
		return
	_charge(ring, 0.45)
	ring.resolve(true)
	_charge(ring, 0.5)
	assert_eq(_clip(ring), "UnidoRevienta", "el resto del mismo press no pisa el final")

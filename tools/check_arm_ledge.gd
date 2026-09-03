extends SceneTree
## Verifica el contrato que no falla en voz alta del ledge: orientacion, recorrido, rango de 3 m,
## salida al 80%, marcador procedural y reutilizacion del tether del Brazo.

const LEDGE_SCENE := "res://world/interactables/arm_ledge.tscn"
const ARM_TUNING := "res://data/arm_tuning.tres"
const MARKER_SHADER := "res://visual/ledge_lock_marker.gdshader"
const ARM_SOURCE := "res://player/player_arm.gd"
const GRAB_SOURCE := "res://player/player_arm_grab.gd"

var _failures: PackedStringArray = []

func _initialize() -> void:
	_run()

func _run() -> void:
	await process_frame
	_check_ledge_geometry()
	_check_tuning()
	_check_visual_contract()
	if _failures.is_empty():
		print("CHECK arm_ledge=OK")
	else:
		for failure in _failures:
			printerr("CHECK arm_ledge=FAIL %s" % failure)
	quit(0 if _failures.is_empty() else 1)

func _check_ledge_geometry() -> void:
	var packed := load(LEDGE_SCENE) as PackedScene
	if packed == null:
		_fail("no se pudo cargar %s." % LEDGE_SCENE)
		return
	var ledge := packed.instantiate() as ArmLedge
	root.add_child(ledge)
	ledge.ledge_length = 4.0
	ledge.global_transform = Transform3D.IDENTITY
	if not ledge.anchor_at(-99.0).is_equal_approx(Vector3(-2.0, 0.0, 0.0)):
		_fail("el inicio no clampea al extremo -X del recorrido.")
	if not ledge.anchor_at(99.0).is_equal_approx(Vector3(2.0, 0.0, 0.0)):
		_fail("el final no clampea al extremo +X del recorrido.")
	if not ledge.outward().is_equal_approx(Vector3.FORWARD):
		_fail("-Z local dejo de ser la salida hacia afuera de la pared.")
	if not is_equal_approx(ledge.hang_position(0.0).y, -ledge.hang_drop):
		_fail("la pose colgada no respeta hang_drop.")
	ledge.free()

func _check_tuning() -> void:
	var tuning := load(ARM_TUNING) as ArmTuning
	if tuning == null:
		_fail("no se pudo cargar %s." % ARM_TUNING)
		return
	if not is_equal_approx(tuning.ledge_lock_max_range, 3.0):
		_fail("el lock-on del ledge debe tener exactamente 3 m de rango.")
	if not is_equal_approx(tuning.ledge_wall_jump_power_percent, 80.0):
		_fail("la salida lateral debe usar 80% del wall jump maximo.")

func _check_visual_contract() -> void:
	var shader := FileAccess.get_file_as_string(MARKER_SHADER)
	if not shader.contains("MODELVIEW_MATRIX") or not shader.contains("ring_distance"):
		_fail("el marcador perdio el billboard o el aro SDF procedural.")
	var arm := FileAccess.get_file_as_string(ARM_SOURCE)
	if not arm.contains("_nearest_ledge") or not arm.contains("LedgeMarker"):
		_fail("PlayerArm ya no adquiere o muestra el ArmLedge.")
	var grab := FileAccess.get_file_as_string(GRAB_SOURCE)
	if not grab.contains("configure_arm") or not grab.contains("ledge_wall_jump_power_percent"):
		_fail("el agarre dejo de reutilizar VfxTether o la salida al 80%.")

func _fail(message: String) -> void:
	_failures.append(message)

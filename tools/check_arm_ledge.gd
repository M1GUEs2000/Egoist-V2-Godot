extends SceneTree
## Verifica el contrato que no falla en voz alta del ledge: la geometria que LedgeProbe deriva de
## un filo (pose colgada, marcador, trepada, tangente), el tuning del lock-on y los consumidores.
## Lo que NO cubre es la deteccion contra el mundo real: eso pide fisica y nivel cargado, y se
## aprueba jugando.

const ARM_TUNING := "res://data/arm_tuning.tres"
const MARKER_SHADER := "res://visual/ledge_lock_marker.gdshader"
const ARM_SOURCE := "res://player/player_arm.gd"
const GRAB_SOURCE := "res://player/player_arm_grab.gd"

var _failures: PackedStringArray = []

func _initialize() -> void:
	_run()

func _run() -> void:
	await process_frame
	_check_probe_geometry()
	_check_tuning()
	_check_visual_contract()
	if _failures.is_empty():
		print("CHECK arm_ledge=OK")
	else:
		for failure in _failures:
			printerr("CHECK arm_ledge=FAIL %s" % failure)
	quit(0 if _failures.is_empty() else 1)

## Un filo sintetico mirando hacia -Z: todo lo que el agarre le pide tiene que caer donde debe.
func _check_probe_geometry() -> void:
	var tuning := load(ARM_TUNING) as ArmTuning
	if tuning == null:
		_fail("no se pudo cargar %s." % ARM_TUNING)
		return
	var probe := LedgeProbe.new()
	probe.anchor = Vector3.ZERO
	probe.outward = Vector3.FORWARD
	probe.tangent = Vector3.UP.cross(probe.outward).normalized()

	if not is_equal_approx(probe.tangent.dot(probe.outward), 0.0):
		_fail("el recorrido dejo de ser perpendicular a la pared.")
	if not is_equal_approx(probe.hang_position(tuning).y, -tuning.ledge_hang_drop):
		_fail("la pose colgada no respeta ledge_hang_drop.")
	if probe.hang_position(tuning).dot(probe.outward) <= 0.0:
		_fail("la pose colgada no se separa de la pared hacia afuera.")
	if probe.climb_position(tuning).dot(probe.inward()) <= 0.0:
		_fail("la trepada no entra hacia adentro de la plataforma.")
	if probe.marker_position(tuning).dot(probe.outward) <= 0.0:
		_fail("el circulo de lock-on no se despega de la pared.")
	if not probe.wants_climb(probe.inward(), tuning):
		_fail("el stick contra la pared dejo de pedir trepada.")
	if probe.wants_climb(probe.outward, tuning):
		_fail("el stick hacia afuera pide trepada en vez de rebotar.")

func _check_tuning() -> void:
	var tuning := load(ARM_TUNING) as ArmTuning
	if tuning == null:
		return
	if not is_equal_approx(tuning.ledge_lock_max_range, 3.0):
		_fail("el lock-on del ledge debe tener exactamente 3 m de rango.")
	if not is_equal_approx(tuning.ledge_wall_jump_power_percent, 80.0):
		_fail("la salida lateral debe usar 80% del wall jump maximo.")
	if tuning.ledge_probe_min_height >= tuning.ledge_probe_max_height:
		_fail("la banda de altura del borde quedo invertida o vacia.")

func _check_visual_contract() -> void:
	var shader := FileAccess.get_file_as_string(MARKER_SHADER)
	if not shader.contains("MODELVIEW_MATRIX") or not shader.contains("ring_distance"):
		_fail("el marcador perdio el billboard o el aro SDF procedural.")
	var arm := FileAccess.get_file_as_string(ARM_SOURCE)
	if not arm.contains("LedgeProbe.scan") or not arm.contains("LedgeMarker"):
		_fail("PlayerArm ya no detecta o ya no muestra el borde.")
	var grab := FileAccess.get_file_as_string(GRAB_SOURCE)
	if not grab.contains("step_along"):
		_fail("el shimmy dejo de re-sondear el borde: volvio a depender de un largo declarado.")
	if not grab.contains("configure_arm") or not grab.contains("ledge_wall_jump_power_percent"):
		_fail("el agarre dejo de reutilizar VfxTether o la salida al 80%.")

func _fail(message: String) -> void:
	_failures.append(message)

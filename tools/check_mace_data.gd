extends SceneTree
## Verificacion enfocada de la migracion del Mazo a AttackSequence (2026-08-06).
##
## Carga el tuning REAL y comprueba las dos cosas que un typo o un guardado a destiempo rompen en
## silencio: que los siete gestos resuelvan a una AttackSequence con pasos, y que la cuenta de
## golpes por variante sea la que declara la boveda — en particular el "2 / 4 / 6" del X cargado,
## que ahora sale de `repeat_with_meter` y no de codigo. No corre gameplay.
##
##   & $GODOT --headless --path . --script res://tools/check_mace_data.gd

const TUNING_PATH := "res://data/mace_tuning.tres"

## Gestos que tienen que existir si o si. El X cargado va aparte: es un array por nivel.
const REQUIRED_SEQUENCES := [
	"ground_combo",
	"air_combo",
	"air_charged_x_sequence",
	"ground_y_sequence",
	"air_y_sequence",
]

## nivel -> [golpes sin sweet spot, golpes con sweet spot]. Es la tabla de la boveda: cargar a
## nivel N da N vueltas, y acertar el sweet spot las duplica.
const EXPECTED_SPINS := {1: [1, 2], 2: [2, 4], 3: [3, 6]}

var _failures: Array[String] = []

func _initialize() -> void:
	var tuning: Resource = load(TUNING_PATH)
	if tuning == null:
		_fail("%s no carga" % TUNING_PATH)
		_report()
		return
	for field in REQUIRED_SEQUENCES:
		var sequence: Resource = tuning.get(field)
		if sequence == null:
			_fail("%s esta en null: el gesto no existe" % field)
		elif (sequence.get("steps") as Array).is_empty():
			_fail("%s no tiene pasos" % field)
		else:
			print("  %s -> %d pasos" % [field, (sequence.get("steps") as Array).size()])
	_check_charged_x(tuning)
	_check_ground_y(tuning)
	_report()

## El X cargado: una secuencia por nivel, y la cuenta de golpes de cada variante.
func _check_charged_x(tuning: Resource) -> void:
	var levels: Array = tuning.get("charged_x_level_sequences")
	if levels == null or levels.size() != int(tuning.get("max_charge_level")):
		_fail("charged_x_level_sequences tiene %d entradas y max_charge_level es %s"
				% [0 if levels == null else levels.size(), tuning.get("max_charge_level")])
		return
	for index in levels.size():
		var level := index + 1
		var sequence: Resource = levels[index]
		if sequence == null:
			_fail("charged_x nivel %d esta en null" % level)
			continue
		var plain := _hit_count(sequence, false)
		var sweet := _hit_count(sequence, true)
		var expected: Array = EXPECTED_SPINS[level]
		if plain != expected[0] or sweet != expected[1]:
			_fail("charged_x nivel %d da %d/%d golpes (normal/sweet), se esperaba %d/%d"
					% [level, plain, sweet, expected[0], expected[1]])
		else:
			print("  charged_x nivel %d -> %d golpes, %d con sweet spot" % [level, plain, sweet])

## El Y terrestre: el shockwave solo existe con sweet spot, asi que la variante pagada tiene que
## traer exactamente un golpe mas que la gratis.
func _check_ground_y(tuning: Resource) -> void:
	var sequence: Resource = tuning.get("ground_y_sequence")
	if sequence == null:
		return
	var plain := _hit_count(sequence, false)
	var sweet := _hit_count(sequence, true)
	if sweet != plain + 1:
		_fail("ground_y da %d/%d golpes (normal/sweet): el shockwave del sweet spot no suma uno"
				% [plain, sweet])
	else:
		print("  ground_y -> %d golpe, %d con shockwave de sweet spot" % [plain, sweet])

## Golpes reales de una secuencia en esta variante. Misma cuenta que
## AttackSequenceRunner._sequence_step_repeat_count.
func _hit_count(sequence: Resource, with_meter: bool) -> int:
	var total := 0
	for step in (sequence.get("steps") as Array):
		var movement = step.get("movement")
		if movement != null and bool(movement.get("rt_only")) and not with_meter:
			continue
		var repeat_with_meter := int(step.get("repeat_with_meter"))
		total += repeat_with_meter if with_meter and repeat_with_meter >= 0 \
				else int(step.get("repeat"))
	return total

func _fail(message: String) -> void:
	_failures.append(message)

func _report() -> void:
	if _failures.is_empty():
		print("CHECK check_mace_data=OK")
	else:
		for message in _failures:
			printerr("CHECK check_mace_data FALLO: %s" % message)
		print("CHECK check_mace_data=FALLO (%d)" % _failures.size())
	quit(0 if _failures.is_empty() else 1)

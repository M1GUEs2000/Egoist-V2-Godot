class_name PlayerArmForearm extends Node3D
## Antebrazo del Brazo: se separa en el codo y viaja como la PUNTA del agarre. La cuerda nace del
## corte, en el muñon que queda en el hombro, y termina en el antebrazo que vuela.
##
## Capa SOLO visual. `PlayerArmGrab` le dice donde esta la punta cada frame que dibuja la cuerda; el
## alcance, las distancias y el vuelo siguen midiendose desde el torso (`grab_tether_player_offset_y`),
## asi que mover o cambiar esta pieza no toca el feel del agarre.
##
## Su transform local en la escena ES el corte: origen en el centro del codo y +Y hacia el puño.
## Cuelga del HOMBRO (su padre, el pivote donde el brazo sale del cuerpo): mientras hay cuerda el
## hombro gira para que el muñon apunte hacia ella, asi el brazo que queda pegado sigue al hilo.
##
## Al soltar no se teletransporta: VUELVE recogiendo la cuerda como un latigo (`retract`). Esa vuelta
## es lo unico que corre en su propio _process — ya no hay agarre que la dibuje.

## El antebrazo encajo en el muñon al terminar la vuelta. `aim` es de donde venia, para orientar
## el estallido.
signal retracted(at: Vector3, aim: Vector3)

## Del corte a los nudillos, en metros. Sale de la malla: lo que toca el filo es el puño, no el codo.
@export var fist_reach: float = 0.213

var _dock: Transform3D
var _shoulder: Node3D
var _shoulder_rest: Transform3D

var _tether: VfxTether
var _tuning: ArmTuning
var _retract_speed := 0.0
var _retract_from := 0.0

func _ready() -> void:
	_dock = transform
	_shoulder = get_parent() as Node3D
	_shoulder_rest = _shoulder.transform
	set_process(false)

func _process(delta: float) -> void:
	delta = World.unscaled_delta(delta)  # corre al ritmo del Player: la camara lenta no lo frena
	_tick_retract(delta)

## Donde nace la cuerda: el corte del muñon, este el antebrazo pegado o volando.
func split_point() -> Vector3:
	return _shoulder.global_transform * _dock.origin

## El brazo salio de su pose: el hombro apunta a una cuerda o el antebrazo esta afuera. Mientras sea
## true, `PlayerArmBoneDriver` pisa el idle de los huesos con estos nodos.
func is_driving() -> bool:
	return top_level or _shoulder.transform != _shoulder_rest

## Esta volviendo al muñon: la cuerda la dibuja el antebrazo, no el agarre.
func is_retracting() -> bool:
	return is_processing()

## Gira el hombro para que el muñon apunte a `target` (el primer punto de la cuerda despues del
## corte). Se calcula siempre desde la pose de reposo, asi no acumula giro frame a frame.
func aim_at(target: Vector3) -> void:
	var rest := (_shoulder.get_parent() as Node3D).global_transform * _shoulder_rest
	var from_dir := rest.basis * _dock.origin
	var to_dir := target - rest.origin
	if from_dir.length_squared() < 0.000001 or to_dir.length_squared() < 0.000001:
		return
	var turn := Basis(Quaternion(from_dir.normalized(), to_dir.normalized()))
	_shoulder.global_transform = Transform3D(turn * rest.basis, rest.origin)

## Pone el puño en `tip`, apuntando en `direction`, y devuelve el corte del antebrazo en vuelo: ahi
## termina la cuerda. Con la punta todavia mas cerca que el largo del antebrazo, el corte se queda en
## el muñon y el puño asoma por delante. Una cuerda nueva corta la vuelta que estuviera en curso.
func fly_to(tip: Vector3, direction: Vector3) -> Vector3:
	_stop_retract()
	var origin := split_point()
	if direction.length_squared() < 0.000001:
		direction = tip - origin
	if direction.length_squared() < 0.000001:
		dock()
		return origin
	var axis := direction.normalized()
	# Los nudillos van EN la punta y el corte queda un antebrazo atras, sobre el ultimo tramo. No se
	# proyecta desde el muñon: con la cuerda ondulada (la correa) el ultimo tramo no apunta al muñon y
	# la proyeccion dejaba el puño pasado del filo.
	# "Mas cerca que el antebrazo" es por DISTANCIA real al muñon, no proyectada sobre el ultimo tramo.
	# Con la cuerda enrollada (un pilar que rodeaste) ese tramo apunta lejos de vos, la proyeccion daba
	# negativa y el corte caia en el muñon: la cinta salia RECTA del brazo al ancla y se veian dos cuerdas.
	var cut := origin
	if tip.distance_to(origin) > fist_reach:
		cut = tip - axis * fist_reach
	_place(cut, axis)
	return cut

## Se solto la cuerda: si el antebrazo esta afuera arranca la vuelta y devuelve true (desde ahi la
## cinta es suya hasta encajar). Pegado o ya volviendo, no hace nada y devuelve lo que corresponda.
func retract(tether: VfxTether, tuning: ArmTuning) -> bool:
	if is_retracting():
		return true
	if not top_level or tether == null or tuning == null:
		dock()
		return false
	_tether = tether
	_tuning = tuning
	var speed_scale := maxf(0.01, tuning.retract_speed_scale)
	_retract_speed = maxf(0.0, tuning.ledge_reach_speed) * speed_scale
	_retract_from = maxf(global_position.distance_to(split_point()), 0.001)
	set_process(true)
	return true

## Vuelve a pegarse al muñon, y el hombro a su pose.
func dock() -> void:
	_stop_retract()
	_shoulder.transform = _shoulder_rest
	if not top_level:
		return
	top_level = false
	transform = _dock

## Recoge la cuerda un frame: acelera como la de ida (x `retract_speed_scale`), el muñon sigue al
## antebrazo y la cinta serpentea con una amplitud que se achica con lo que queda por recoger.
func _tick_retract(delta: float) -> void:
	var speed_scale := maxf(0.01, _tuning.retract_speed_scale)
	_retract_speed += maxf(0.0, _tuning.ledge_reach_acceleration) * speed_scale * delta
	aim_at(global_position)
	var split := split_point()
	var away := global_position - split
	var left := away.length()
	var step := _retract_speed * delta
	if step >= left:
		var from_dir := away / left if left > 0.0001 else _shoulder.global_basis * _dock.origin.normalized()
		dock()
		retracted.emit(split, from_dir)
		return
	var axis := away / left
	var cut := split + axis * (left - step)
	_place(cut, axis)
	var slack := (left - step) / _retract_from
	_tether.set_wave(_tuning.retract_wave_amplitude * slack, _tuning.retract_wave_frequency,
			_tuning.retract_wave_speed, _tuning.retract_segments)
	_tether.update_tether(cut, split, 1.0)

## Corta la vuelta y deja la cinta recta y apagada, lista para el proximo agarre.
func _stop_retract() -> void:
	if not is_retracting():
		return
	set_process(false)
	_tether.set_wave(0.0, 0.0, 0.0, _tuning.grab_tether_segments)
	_tether.clear_tether()

func _place(cut: Vector3, axis: Vector3) -> void:
	top_level = true
	global_transform = Transform3D(_basis_along(axis).scaled_local(_dock.basis.get_scale()), cut)

## Base con +Y sobre `axis`. El giro alrededor del eje no importa: es un puño.
static func _basis_along(axis: Vector3) -> Basis:
	var reference := Vector3.UP if absf(axis.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var x := reference.cross(axis).normalized()
	return Basis(x, axis, x.cross(axis))

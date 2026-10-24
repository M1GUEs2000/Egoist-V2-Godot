class_name LevelNumberLabel extends Label3D
## Numero grande sobre un enemigo del escenario Ecosistema de la arena de IA: su nivel (1-5), en
## rojo si esta loco. Es la unica representacion del nivel por ahora (ver boveda: Escena Prueba IA).
##
## Lee `enemy.creature` (la ficha del ecosistema) por duck typing; sin ficha, el nivel que la arena
## le anoto en la meta `eco_level` (siembra sin EcosystemPopulation). Sin ninguno de los dos, se
## esconde.

## Altura del numero sobre el origen del enemigo, en metros (arriba de la AIDebugLabel).
const HEIGHT := 4.8
const SANE_COLOR := Color(1.0, 1.0, 1.0)
const INSANE_COLOR := Color(1.0, 0.25, 0.25)

var _enemy: Node3D

func setup(enemy: Node3D) -> void:
	_enemy = enemy
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true
	pixel_size = 0.01
	font_size = 128
	outline_size = 24
	outline_modulate = Color(0, 0, 0, 0.9)
	position = Vector3(0, HEIGHT, 0)

func _process(_delta: float) -> void:
	if not is_instance_valid(_enemy):
		return
	var level := _level()
	visible = level > 0
	text = str(level)
	modulate = INSANE_COLOR if _is_insane() else SANE_COLOR

func _level() -> int:
	var creature: Object = _creature()
	if creature != null:
		return int(creature.get("level"))
	return int(_enemy.get_meta(&"eco_level", 0))

func _is_insane() -> bool:
	var creature: Object = _creature()
	if creature != null:
		return creature.has_method(&"is_insane") and bool(creature.call(&"is_insane"))
	return float(_enemy.get_meta(&"eco_sanity", 1.0)) <= 0.0

func _creature() -> Object:
	return _enemy.get("creature") as Object if "creature" in _enemy else null

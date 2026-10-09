@tool
class_name AnimationSegment extends Resource
## Un tramo de animacion del maniqui que NO es un golpe: que clip, desde donde hasta donde, a que
## velocidad y en que sentido. Es la mitad visual de AttackClip sin la ventana de dano, para los
## estados del enemigo (idle, carrera, stun, muerte...). Lo agrupa EnemyAnimationSet.
##
## Por que no reusar AttackClip: es un CONTRATO CONGELADO entre animador y secuenciador, y sus campos
## `hitbox_open`/`hitbox_close` no significan nada en un idle. Mostrarlos en cada estado invitaba a
## tunear algo que nadie lee.
##
## UNIDADES: `start_time` y `end_time` en SEGUNDOS del clip, igual que AttackClip.

## Nombre del clip en el AnimationPlayer del maniqui. Desplegable con la misma lista que AttackClip
## (data/clip_names.txt); acepta texto libre.
@export var clip: StringName = &""

## Segundo del clip donde arranca el tramo.
@export var start_time := 0.0

## Segundo del clip donde termina el tramo. -1 = hasta el final del clip.
@export var end_time := -1.0

## Reproduce el tramo desde `end_time` hacia `start_time`.
@export var play_backwards := false

## Cuanto mas rapido corre el tramo, en porcentaje. 0 = velocidad natural del clip; 20 = un 20% mas
## rapido; -50 = la mitad de velocidad. Misma convencion que AttackClip.speed_bonus.
@export_range(-90.0, 300.0, 1.0, "or_greater", "suffix:%") var speed_bonus := 0.0

## Velocidad de reproduccion, siempre positiva. Recortada en 0.1 por el mismo motivo que
## AttackClip.scaled_duration: un .tres viejo puede traer cualquier cosa.
func playback_speed() -> float:
	return maxf(0.1, 1.0 + speed_bonus / 100.0)

## Segundo de arranque recortado al largo real del clip.
func resolved_start(clip_length: float) -> float:
	return clampf(start_time, 0.0, clip_length)

## Segundo final recortado al largo real del clip (-1 = el final).
func resolved_end(clip_length: float) -> float:
	var start := resolved_start(clip_length)
	return clip_length if end_time < 0.0 else clampf(end_time, start, clip_length)

## Segundos reales que tarda el tramo a la velocidad pedida.
func real_duration(clip_length: float) -> float:
	return (resolved_end(clip_length) - resolved_start(clip_length)) / playback_speed()

func _validate_property(property: Dictionary) -> void:
	if property.name != "clip" or not Engine.is_editor_hint():
		return
	var names := AttackClip._available_clips()
	if names.is_empty():
		return
	property.hint = PROPERTY_HINT_ENUM_SUGGESTION
	property.hint_string = ",".join(names)

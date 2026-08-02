class_name PushSettings extends Resource
## Parametros de un empujon aereo en arco. Lo define QUIEN ataca, no el enemigo: cada
## fuente de push lleva su propio arco. Las instancias .tres/embebidas viven en data/.
##
## MODELO CINEMATICO: `initial_speed` lanza el cuerpo en `angle_degrees` y `acceleration`
## modifica su velocidad vertical durante el vuelo. El piso, la pared, un golpe nuevo o los botes
## declarados deciden cuando termina el arco.

## Condiciones que detienen el impulso. Coinciden con MoverSettings para que ambos inspectores
## expresen la misma intencion.
const STOP_ON_FLOOR := 2
const STOP_ON_WALL := 4
const STOP_ON_HIT := 8

## Inclinacion inicial respecto de la horizontal. Negativo empuja hacia abajo; positivo levanta.
## +/-80 evita una direccion casi vertical sin componente horizontal.
@export_range(-80.0, 80.0) var angle_degrees := 25.0
## Magnitud del impulso inicial, en m/s. El angulo reparte esta velocidad entre horizontal y Y.
@export var initial_speed := 15.112016
## Cambio de velocidad vertical, en m/s^2. Negativo curva hacia abajo; positivo hacia arriba.
@export var acceleration := -20.0
## Condiciones de fin combinables. Por defecto piso, pared y golpe nuevo cortan el push.
@export_flags("Floor:2", "Wall:4", "Hit:8") var stop_on := \
		STOP_ON_FLOOR | STOP_ON_WALL | STOP_ON_HIT
## Cuantas veces rebota contra el piso. 0 desactiva los rebotes. Si es mayor que 0, el arco debe
## aterrizar, consumir todos los botes y recien entonces slide.
@export_range(0, 8, 1) var floor_bounce_times := 0
## Porcentaje que pierde cada rebote de piso despues del primero. Escala su impulso inicial:
## 25 significa 100%, 75%, 56.25%...; 0 conserva todos los botes iguales.
@export_range(0.0, 100.0, 1.0, "suffix:%") var floor_bounce_decay_percent := 25.0
## Cuanto pierde de velocidad horizontal el slide por segundo, en m/s². Cuando llega a 0, termina
## el slide. 0 lo desactiva; 30 es el feel base.
@export var floor_slide_deceleration := 30.0

## Devuelve (velocidad horizontal, velocidad vertical inicial) en m/s.
func initial_velocity() -> Vector2:
	var angle := deg_to_rad(clampf(angle_degrees, -80.0, 80.0))
	var speed := maxf(0.0, initial_speed)
	return Vector2(speed * cos(angle), speed * sin(angle))

## Escala del rebote de piso `index` (0 = primero). Se aplica al impulso inicial.
func floor_bounce_scale(index: int) -> float:
	var retained := clampf(1.0 - floor_bounce_decay_percent * 0.01, 0.0, 1.0)
	return pow(retained, max(0, index))

func stops_on(condition: int) -> bool:
	return (stop_on & condition) != 0

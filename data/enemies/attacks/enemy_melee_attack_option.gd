@tool
class_name EnemyMeleeAttackOption extends Resource
## Variante de un MeleeAttack elegible dentro de una banda de distancia.
##
## La IA decide si este gesto es legal usando `min_distance`/`max_distance`; MeleeAttack se
## encarga de sortear entre las variantes legales y ejecutar su secuencia. El lunge es solo un
## posible movimiento de entrada: dejar `lunge_max_distance` en 0 produce un ataque sin avance.

## Distancia minima al objetivo desde la que esta variante puede empezar, en metros.
@export var min_distance := 0.0
## Distancia maxima al objetivo desde la que esta variante puede empezar, en metros.
@export var max_distance := 1.8
## Peso relativo cuando varias variantes comparten banda. 0 desactiva esta opcion sin borrarla.
@export_range(0.0, 20.0, 0.1) var selection_weight := 1.0
## Carga visible antes de ejecutar la secuencia, en segundos.
@export var windup := 0.0
## Distancia maxima que recorre el atacante al empezar el gesto. 0 = sin lunge.
@export var lunge_max_distance := 0.0
## Distancia que intenta conservar respecto al punto donde estaba el objetivo al comprometerse.
@export var lunge_stop_distance := 1.2
## Duracion del recorrido del lunge. Menor = mas explosivo para la misma distancia.
@export var lunge_duration := 0.35
## Velocidad vertical (m/s) con la que este golpe LANZA al Player al aire si conecta (verbo
## `launch_up` del Player, duck typing). 0 = no lanza. Es el lanzador: deja al Player en el aire.
@export_range(0.0, 60.0, 0.5, "suffix:m/s") var player_launch_up_speed := 0.0
## Velocidad horizontal (m/s) del lanzamiento, alejandolo del atacante. Solo cuenta si hay
## `player_launch_up_speed`.
@export_range(0.0, 40.0, 0.5, "suffix:m/s") var player_launch_forward_speed := 0.0
## Recorrido con el que el atacante SUBE al conectar el golpe, para seguir al Player en el aire
## (verbo `begin_attack_rise` del dueno). Es un MoverSettings hacia arriba: `distance`/`speed` son
## cuanto y que tan rapido sube, y `float_duration` cuanto se sostiene en el aire para el combo
## aereo. null = no sube.
@export var self_rise: MoverSettings
## Color del aro de carga de esta variante (ver AttackChargeTelegraph): cada ataque se lee por su
## color. Transparente = el color por defecto del tuning del telegraph.
@export var charge_color := Color.TRANSPARENT
## Golpes, clips, ventanas de dano y efectos que ejecuta esta variante.
@export var sequence: AttackSequence

func contains_distance(distance: float) -> bool:
	return distance >= min_distance and distance <= maxf(min_distance, max_distance)

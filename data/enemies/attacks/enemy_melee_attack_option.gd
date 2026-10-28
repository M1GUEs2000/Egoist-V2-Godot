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
## Color del aro de carga de esta variante (ver AttackChargeTelegraph): cada ataque se lee por su
## color. Transparente = el color por defecto del tuning del telegraph.
@export var charge_color := Color.TRANSPARENT
## Golpes, clips, ventanas de dano y efectos que ejecuta esta variante.
@export var sequence: AttackSequence

@export_group("Dash profundo", "lunge_pass_")
## El lunge no frena en el objetivo: pasa de largo atravesandolo (y a cualquier cuerpo en el camino)
## mientras la secuencia sigue pegando. Pedido de Tutupa 2026-10-28 para la capsula veloz.
@export var lunge_pass_through := false
## Metros que sigue pasado el objetivo. Respeta `lunge_max_distance` como tope.
@export var lunge_pass_distance := 3.0

@export_group("Seguir al blanco (vs enemigos)", "lunge_track_")
## Contra OTRO enemigo (nunca contra el Player), el lunge corrige su direccion en vuelo hacia el
## blanco, a lo sumo estos grados por segundo. 0 = direccion fija, como contra el Player. Pedido de
## Tutupa 2026-10-28 para los dashes de la capsula veloz.
@export_range(0.0, 2000.0, 10.0, "suffix:°/s") var lunge_track_turn_rate := 0.0
## Contra otro enemigo, el lunge sale apuntado a donde VA a estar el blanco al terminar el recorrido
## (su velocidad horizontal por `lunge_duration`): 0 = donde esta, 1 = adelanto completo.
@export_range(0.0, 1.5, 0.05) var lunge_track_lead := 0.0

@export_group("Lunge aereo", "lunge_air_")
## Si al terminar la carga el objetivo esta en el aire, el lunge sale en DIAGONAL recto hacia donde
## esta en ese instante (no solo por el piso) y el atacante queda colgado alla arriba. Apagado = el
## lunge de siempre, que pasa por debajo de un objetivo que salto.
@export var lunge_air_enabled := false
## Metros que el objetivo tiene que estar por encima de los pies del atacante (y sin piso bajo los
## suyos) para que el lunge salga aereo. Evita que un saltito o un escalon lo disparen.
@export var lunge_air_min_height := 1.0
## Segundos que el atacante queda colgado (Floater, hold total) al terminar el lunge aereo, para
## seguir pegando a esa altura. Al vencer cae como cualquier enemigo aereo.
@export var lunge_air_hang := 1.4
## Secuencia que corre en lugar de `sequence` cuando el lunge salio aereo. null = la misma.
@export var lunge_air_sequence: AttackSequence

func contains_distance(distance: float) -> bool:
	return distance >= min_distance and distance <= maxf(min_distance, max_distance)

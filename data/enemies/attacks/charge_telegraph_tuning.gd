class_name ChargeTelegraphTuning extends Resource
## Como se ve la carga de un ataque enemigo (ver AttackChargeTelegraph): un aro tipo reloj que se
## contrae sobre el cuerpo y el cuerpo que crece. Los TIEMPOS de la carga no viven aca: salen del
## `windup` de cada EnemyMeleeAttackOption.

@export_group("Aro")
## Escena del reloj. Es el mismo aro de sweet spot que usa la carga de la cuerda del Brazo.
@export var ring_scene: PackedScene = preload("res://visual/sweet_spot_indicator.tscn")
## Tamano del aro respecto de la escena. Mas grande = se lee desde mas lejos.
@export_range(0.05, 4.0, 0.05) var ring_scale := 0.8
## Altura del centro del aro sobre los pies del enemigo, en metros.
@export_range(0.0, 3.0, 0.05, "suffix:m") var ring_height := 0.5
## Color del aro. Distinto del rosa de la cuerda del Brazo para que no se confundan.
@export var ring_color := Color(1.0, 0.85, 0.2)

@export_group("Cuerpo")
## Escala que alcanza el cuerpo (nodo Visual) justo al terminar la carga. 1 = no crece.
@export_range(1.0, 3.0, 0.01) var body_scale_peak := 1.4
## Tras la carga el cuerpo vuelve a su escala en este tiempo, en segundos.
@export_range(0.0, 1.0, 0.01, "suffix:s") var body_release_time := 0.12

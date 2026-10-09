class_name SlashPlacement extends Resource
## Donde y como sale el arco de slash de UN golpe (AttackStep.slash). El arco es plano y recto — no
## sigue el hueso de la hoja como la estela — asi que cada golpe lo orienta a mano contra su
## animacion. Todo es relativo al Player: X = derecha, Y = arriba, -Z = frente.
##
## El arco sin girar esta acostado (horizontal), centrado en `offset`, y barre de DERECHA a
## IZQUIERDA pasando por el frente (ver VfxSlashArc).

## Efecto a instanciar (un VfxSlashArc: SlashBasico, SlashCargado...).
@export var scene: PackedScene = preload("res://visual/vfx_slash_basico.tscn")
## Centro del arco respecto de los pies del Player, en metros.
@export var offset := Vector3(0.0, 1.0, 0.0)
## Giro del arco en grados (X = cabeceo, Y = guinada, Z = alabeo). Un alabeo inclina el corte en
## diagonal: Z negativo baja el lado derecho y sube el izquierdo.
@export var rotation_degrees := Vector3.ZERO
## Barre de IZQUIERDA a DERECHA en vez de derecha a izquierda.
@export var mirror := false
## Escala uniforme. 1 = el radio de Blender (0.55 m adentro, 1.65 m afuera). 1.9 lo pone del
## porte del hitbox de la hoja y un poco por fuera: ~1.05 m adentro, ~3.1 m afuera.
@export_range(0.1, 4.0, 0.01) var scale := 1.9
## Multiplica el largo del barrido. 1 = la cabeza recorre el arco en lo que dura la ventana de dano.
@export_range(0.1, 4.0, 0.01) var sweep_scale := 1.0
## true = el arco viaja con el Player. false (el de siempre) = queda clavado en el aire donde salio.
@export var follow_player := false

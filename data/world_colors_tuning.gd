class_name WorldColorsTuning extends Resource
## Colores de los dos mundos (greybox). Unica fuente que consumen World.world_color() y
## World.world_emission() — cambiar aca cambia en todos lados que se pinte por afiliacion de
## mundo (bloques, spike wall, enemigos, grietas, eco del otro mundo). Instancia editable:
## data/world_colors_tuning.tres.
##
## Convencion del proyecto: NARANJA = vivo, MORADO = muerto (ver bóveda Gameplay/Traversal >
## Colores de mundo). Los colores de FEATURE de traversal (launch, dash, meter, maldicion) son
## independientes y no viven aca.

@export_group("Vivo")
## Albedo del mundo vivo.
@export var living := Color(1.0, 0.55, 0.05)
## Emision/glow del mundo vivo.
@export var living_emission := Color(0.9, 0.4, 0.03)

@export_group("Muerto")
## Albedo del mundo muerto.
@export var dead := Color(0.55, 0.15, 0.9)
## Emision/glow del mundo muerto.
@export var dead_emission := Color(0.35, 0.05, 0.8)

@export_group("Prototipo V3 (piezas de Structures)")
## Pieza en Mode.BOTH: existe en los dos mundos, no compite con living/dead.
@export var prototype_both := Color(0.75, 0.75, 0.75)
## Pieza sin WorldMembership: no participa del sistema de mundos.
@export var prototype_none := Color(0.2, 0.75, 0.25)

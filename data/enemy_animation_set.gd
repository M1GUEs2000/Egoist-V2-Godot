@tool
class_name EnemyAnimationSet extends Resource
## Que tramo de animacion muestra el enemigo en cada estado: el equivalente de AttackSequence para
## todo lo que NO es un golpe. Lo lee EnemyAnimationController; los golpes siguen saliendo de los
## AttackClip del MeleeAttack.
##
## Cada estado se reproduce de una de dos formas, fijadas por el controlador:
##   - EN LOOP: idle, roam, chase, flee, evade, defend. El tramo se repite entre start y end.
##   - SE SOSTIENE: stuns, push, levantarse, muerte. El tramo corre una vez y congela la pose final.

## Quieto: guardia, idle, actividad sin desplazamiento.
@export var idle: AnimationSegment
## Deambulando (ROAM con velocidad).
@export var roam: AnimationSegment
## Persiguiendo o buscando (CHASE / SEARCH con velocidad), y el reposicionamiento de combate.
@export var chase: AnimationSegment
## Huyendo (FLEE).
@export var flee: AnimationSegment
## Esquive real del telegrafo (EVADE con IntentKind.EVADE).
@export var evade: AnimationSegment
## Defendiendo (DEFEND).
@export var defend: AnimationSegment
## Stun en suelo: corre el tramo y sostiene la pose final hasta que termina el stun.
@export var ground_stun: AnimationSegment
## Stun en el aire: igual que el de suelo.
@export var air_stun: AnimationSegment
## Empujon valido sobre el enemigo stuneado.
@export var push: AnimationSegment
## Levantarse del ragdoll. Moverse lo corta.
@export var ragdoll_recovery: AnimationSegment
## Muerte.
@export var death: AnimationSegment

## Nombres de los estados en el orden del inspector. Los usa el preview del editor.
const SLOTS: Array[StringName] = [&"idle", &"roam", &"chase", &"flee", &"evade", &"defend",
		&"ground_stun", &"air_stun", &"push", &"ragdoll_recovery", &"death"]

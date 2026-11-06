class_name CapsuleLevelStats
extends Resource
## Los valores de una capsula en cada nivel (tabla de Tutupa, 2026-11-05, ver boveda: Capsulas).
## Indice 0 = nivel 1. Niveles 1-3 son suyos; 4-5 siguen el paso de N2 a N3 (propuesta de Claude). Viven
## en `EcologyTuning.capsule_levels` y los aplica `EcosystemPopulation.spawn`; la sinergia de las
## parejas mixtas multiplica encima. La columna 0 tiene que coincidir con la escena.

@export var scene: PackedScene
## Vida maxima. El fusionado tiene la de su nivel, no la suma de los padres.
@export var health: PackedFloat32Array
## Dano por golpe. Escala todos sus golpes: nivel / nivel 1.
@export var damage: PackedFloat32Array
## Velocidad de ataque cuerda: divide todos sus tiempos. La locura le suma `madness_attack_speed_bonus`.
@export var attack_speed: PackedFloat32Array
## Promedio de las cargas de sus ataques a velocidad 1 (sin los combos, que no cargan). Si cambia un
## `windup`, actualizarlo.
@export_range(0.05, 3.0, 0.0001, "suffix:s") var charge_base := 0.5
## Carga promedio con locura total, en segundos. Manda sobre `attack_speed` solo para las cargas.
@export var madness_charge: PackedFloat32Array
## Velocidad de persecucion y strafe, m/s. El retroceso guarda su proporcion con la de la escena.
@export var move_speed: PackedFloat32Array
## Velocidad del esquive, m/s: fija `evade_distance` (la duracion, y con ella los i-frames, no cambia).
@export var evade_speed: PackedFloat32Array
## Chance de esquivar con locura total (0-1). Cuerda es `evade_chance` de la escena.
@export var madness_evade_chance: PackedFloat32Array

## El valor de `values` en `level`. Fuera de la tabla, la ultima entrada. `boost` es la fraccion de la
## subida sobre el nivel 1 que recibe (`Creature.fusion_boost`).
func at(values: PackedFloat32Array, level: int, boost := 1.0) -> float:
	return values[0] + (values[clampi(level - 1, 0, values.size() - 1)] - values[0]) * boost

func damage_scale(level: int, boost := 1.0) -> float:
	return at(damage, level, boost) / damage[0]

## Velocidad que le da a sus cargas la carga promedio de `madness_charge`.
func madness_charge_speed(level: int, boost := 1.0) -> float:
	return charge_base / at(madness_charge, level, boost)

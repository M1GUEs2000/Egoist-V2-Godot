class_name CapsuleLevelStats
extends Resource
## Los valores de una capsula en cada nivel (tabla de Tutupa, ver boveda: Capsulas). Indice 0 = nivel 1.
## Niveles 1-3 son suyos; 4-5 siguen el paso de N2 a N3 (propuesta de Claude). Las puras viven en
## `EcologyTuning.capsule_levels`; los hibridos y las fusiones con intermedia, en `FusionSynergy.stats`.
## Los aplica `EcosystemPopulation.spawn`. La columna 0 de las puras tiene que coincidir con la escena.

@export var scene: PackedScene
## Vida maxima. El fusionado tiene la de su nivel, no la suma de los padres.
@export var health: PackedFloat32Array
## `attack_damage` de la escena: los golpes se escalan por dano / este valor.
@export var damage_base := 1.0
## Dano por golpe: cada golpe sale al azar entre el minimo y el maximo (lectura de Claude, sin confirmar).
@export var damage_min: PackedFloat32Array
@export var damage_max: PackedFloat32Array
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
## Armadura de nacimiento: chance de nacer con ella (0-1), fraccion de dano que saca y puntos.
@export var armor_chance: PackedFloat32Array
@export var armor_reduction: PackedFloat32Array
@export var armor_points_min: PackedFloat32Array
@export var armor_points_max: PackedFloat32Array

## El valor de `values` en `level`. Fuera de la tabla, la ultima entrada.
func at(values: PackedFloat32Array, level: int) -> float:
	return values[clampi(level - 1, 0, values.size() - 1)]

func damage_scale_min(level: int) -> float:
	return at(damage_min, level) / damage_base

func damage_scale_max(level: int) -> float:
	return at(damage_max, level) / damage_base

## Pesos del dado de puntos: todos los valores del rango con la misma chance (lectura de Claude, sin
## confirmar). Ver `EnemyBase.armor_roll_weights`.
func armor_weights(level: int) -> PackedFloat32Array:
	var weights := PackedFloat32Array()
	weights.resize(int(at(armor_points_max, level) - at(armor_points_min, level)) + 1)
	weights.fill(1.0)
	return weights

## Velocidad que le da a sus cargas la carga promedio de `madness_charge`.
func madness_charge_speed(level: int) -> float:
	return charge_base / at(madness_charge, level)

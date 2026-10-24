class_name Creature
extends Resource
## La ficha de un individuo del ecosistema: lo que sobrevive a su muerte. El cuerpo (`body`) se
## libera al morir y se vuelve a instanciar al empezar el ciclo; la ficha no. Por eso la cordura
## puede bajar "por muerte" y dos muertos pueden volver fusionados.
##
## Se construye con `Creature.new()` seteando los campos; el `id` lo pone EcosystemPopulation.spawn.

const MAX_LEVEL := 5
## Desde este nivel no hay cordura: estan locos de por si.
const INSANE_LEVEL := 4

## Nivel 1-5. Vale 1, 2, 4, 8, 16 (ver `value`): dos del mismo nivel hacen uno del siguiente.
@export_range(1, 5) var level := 1
## Cordura 0-1. Solo cuenta en niveles 1-3; en 0 esta totalmente loco.
@export_range(0.0, 1.0, 0.01) var sanity := 1.0
@export_range(0.0, 1.0, 0.01) var sympathy := 0.5
@export_range(0.0, 1.0, 0.01) var energy := 0.5
@export_range(0.0, 1.0, 0.01) var courage := 0.5
@export var zone_id: StringName
## Cuerpo del individuo. Null = el `default_scene` de la poblacion. El fusionado usa el del primero.
@export var scene: PackedScene

var id := 0
var deaths := 0
## Vida maxima propia. 0 = la de su escena (se anota al primer spawn). La fusion la suma.
var max_health := 0.0
var mutations: Array[StringName] = []
var dead := false
var death_position := Vector3.ZERO
## Donde vuelve a aparecer al empezar un ciclo.
var home := Transform3D.IDENTITY
## Id del loco del mismo nivel que lo mato (0 = nadie): el proximo ciclo vuelven fusionados.
var killed_by_id := 0
var body: EnemyBase

func is_insane() -> bool:
	return level >= INSANE_LEVEL or sanity <= 0.0

func value() -> int:
	return 1 << (level - 1)

## Derivados de los tres rasgos base, al estilo Rain World: no son tipos, son numeros que la IA lee.
## Las formulas son una propuesta de Claude, sin confirmar.
func nerves() -> float:
	return clampf(energy * (1.0 - courage), 0.0, 1.0)

func aggression() -> float:
	return clampf(energy * (1.0 - sympathy), 0.0, 1.0)

func dominance() -> float:
	return clampf((courage + energy) * 0.5 * (1.0 - 0.5 * sympathy), 0.0, 1.0)

## Hostilidad hacia el Player. Niveles 1-3 por cordura; el 4 es manada agresiva y el 5 berserker.
func hostility(tuning: EcologyTuning) -> int:
	if level >= MAX_LEVEL:
		return EnemyBase.Hostility.ULTRA_AGGRESSIVE
	if level >= INSANE_LEVEL:
		return EnemyBase.Hostility.AGGRESSIVE
	if sanity <= 0.0:
		return EnemyBase.Hostility.ULTRA_AGGRESSIVE
	if sanity >= tuning.passive_sanity:
		return EnemyBase.Hostility.PASSIVE
	if sanity >= tuning.reactive_sanity:
		return EnemyBase.Hostility.REACTIVE
	return EnemyBase.Hostility.AGGRESSIVE

## Quien puede atacar a quien entre criaturas. Manda sobre la tabla de alianzas por hostilidad:
## - nadie ataca a uno de nivel mas alto, aunque este loco;
## - del 4 para arriba atacan a todo lo de abajo; del 1 al 3 solo a los de su nivel;
## - entre iguales solo hay pelea loco contra cuerdo (el loco caza, el cuerdo se defiende). Dos
##   locos iguales no se pelean: se fusionan.
## - Dos nivel 5 se pelean (propuesta de Claude: no hay a que fusionarse).
static func can_attack(attacker: Creature, target: Creature) -> bool:
	if attacker.level < target.level:
		return false
	if attacker.level > target.level:
		return attacker.level >= INSANE_LEVEL
	if attacker.level >= MAX_LEVEL:
		return true
	return attacker.is_insane() != target.is_insane()

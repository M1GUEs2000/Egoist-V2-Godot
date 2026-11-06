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
## Solo la sonda de peleas (`tools/eco_combat_probe.gd`): el nivel deja de decidir quien ataca a quien
## y manda loco contra cuerdo, para medir una N3 contra niveles menores. El juego lo deja apagado.
static var probe_ignore_levels := false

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
## Sinergia de combinacion acumulada (ver `FusionSynergy`): multiplicadores de vida, velocidad de
## ataque y dano, y fraccion de dano que la armadura le saca al golpe recibido (0-1). La fusion los
## hereda (promedio de los padres) y les suma la fila de su pareja. Se aplican al nacer el cuerpo.
var synergy_health := 1.0
var synergy_speed := 1.0
var synergy_damage := 1.0
var synergy_armor := 0.0
## Fraccion de lo que sube por nivel que tiene este cuerpo: promedio de sus fusiones (1 = todas
## perfectas, ver `FusionSynergy.level_boost`).
var fusion_boost := 1.0
## Linaje fijo (decision de Tutupa 2026-10-28): la fila de cuerpo decidido (Veloz + Fuerte, sale veloz
## o sale fuerte) que le toco en una fusion. Desde ahi cada fusion le suma solo esa fila y sale con
## ese cuerpo, sin volver a tirar la moneda. Null = la fila se busca por los cuerpos de los padres.
var synergy_lineage: FusionSynergy
## El proximo cuerpo nace sin armadura de nacimiento (ver EcosystemPopulation): revivio loco, o se
## fusiono con el Player presente. Se consume al nacer.
var skip_birth_armor := false
var dead := false
var death_position := Vector3.ZERO
## Donde vuelve a aparecer al empezar un ciclo.
var home := Transform3D.IDENTITY
## Id del loco del mismo nivel que lo mato (0 = nadie): el proximo ciclo vuelven fusionados.
var killed_by_id := 0
## Ids de los de nivel mas alto que lo atacaron en esta vida: a ellos si puede atacarlos (ver
## `can_attack`). Se vacia al volver a nacer.
var grudges: Array[int] = []
## Turba (decision de Tutupa 2026-10-24): id del grande de su zona contra el que va con los locos de
## su nivel (0 = ninguno), o del que huye porque murio el mas valiente de la turba. Los pone
## EcosystemPopulation cada `leader_interval`.
var mob_target_id := 0
var mob_flee_id := 0
## El EnemyBase que lo encarna. Tipado como Node3D a proposito: EnemyBase ya conoce a Creature, y
## que esta clase lo nombre de vuelta arma una referencia circular que el editor recarga mal.
var body: Node3D

## Le suma una fila de la sinergia a lo que ya trae (una fusion).
func add_synergy(row: FusionSynergy) -> void:
	synergy_health *= 1.0 + row.health / 100.0
	synergy_speed *= 1.0 + row.speed / 100.0
	synergy_damage *= 1.0 + row.damage / 100.0
	# La armadura se compone sobre el golpe que queda: nunca llega al 100 %.
	synergy_armor = 1.0 - (1.0 - synergy_armor) * (1.0 - row.armor / 100.0)

func is_insane() -> bool:
	return level >= INSANE_LEVEL or sanity <= 0.0

## Cuan loco esta, 0-1: 1 - cordura en niveles 1-3; del 4 para arriba, 1. Lo lee la IA (mas
## armadura, menos esquive, ver GroundedEnemy `madness_*`).
func madness() -> float:
	return 1.0 if level >= INSANE_LEVEL else clampf(1.0 - sanity, 0.0, 1.0)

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

## Le pego uno de nivel mas alto: desde ahora puede devolverselo.
func note_attacked_by(attacker: Creature) -> void:
	if attacker != null and attacker.level > level and not attacker.id in grudges:
		grudges.append(attacker.id)

## Quien puede atacar a quien entre criaturas. Manda sobre la tabla de alianzas por hostilidad:
## - nadie ataca a uno de nivel mas alto, aunque este loco, salvo que ese lo haya atacado antes
##   (`grudges`, decision de Tutupa 2026-10-24: el atacado por un 4 le puede pegar de vuelta);
## - del 4 para arriba atacan a todo lo de abajo; del 1 al 3 solo a los de su nivel;
## - entre iguales solo hay pelea loco contra cuerdo (el loco caza, el cuerdo se defiende). Dos
##   locos iguales no se pelean: se fusionan.
## - Dos nivel 5 se pelean (propuesta de Claude: no hay a que fusionarse).
## - Turba: el de la turba ataca a su grande y a nadie de su nivel; el que huye no le pega al grande.
static func can_attack(attacker: Creature, target: Creature) -> bool:
	if target.id == attacker.mob_flee_id:
		return false
	if probe_ignore_levels:
		return attacker.is_insane() != target.is_insane()
	if attacker.mob_target_id != 0 and attacker.level == target.level:
		return false
	if attacker.level < target.level:
		return target.id == attacker.mob_target_id or target.id in attacker.grudges
	if attacker.level > target.level:
		return attacker.level >= INSANE_LEVEL
	if attacker.level >= MAX_LEVEL:
		return true
	return attacker.is_insane() != target.is_insane()

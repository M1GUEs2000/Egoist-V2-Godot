class_name EcosystemPopulation
extends Node
## Las reglas del ecosistema de niveles: lleva la ficha (`Creature`) de cada individuo y decide que
## pasa cuando muere el Player (un CICLO): los muertos pierden cordura y vuelven, y los que tocan se
## fusionan en uno del nivel siguiente. Tambien fusiona en vivo a dos locos iguales que se cruzan
## y elige quien lidera a quien. Uno por escena; la escena le siembra las criaturas con `spawn`.
##
## Las tres puertas de la fusion (dos iguales en uno de nivel +1):
## 1. Murieron cerca (`fusion_radius` entre sus puntos de muerte): vuelven fusionados el proximo ciclo.
## 2. Un loco mato a un cuerdo de su nivel: el proximo ciclo, si el loco sigue loco, se fusionan.
## 3. Dos totalmente locos del mismo nivel se cruzan vivos: se fusionan ahi mismo, sin morir.

signal cycle_started(cycle: int)
signal creature_died(creature: Creature)
signal creatures_fused(a: Creature, b: Creature, result: Creature)
signal sanity_changed(creature: Creature, old_sanity: float)

@export var tuning: EcologyTuning
## Cuerpo de las criaturas sin `scene` propia. El nivel no cambia el cuerpo: se lee en la etiqueta.
@export var default_scene: PackedScene

var cycle := 0

var _creatures: Array[Creature] = []
var _next_id := 1
var _parent: Node
var _fusion_clock := 0.0
var _leader_clock := 0.0
## Turba por "zona|nivel": id del mas valiente y del grande del que huye (ver `_assign_mobs`).
var _mob_anchor := {}
var _mob_routed := {}

func _ready() -> void:
	if tuning == null:
		tuning = EcologyTuning.new()
	var player := get_tree().get_first_node_in_group("player") as Player
	if player != null and player.health != null:
		player.health.died.connect(start_cycle)

func _physics_process(delta: float) -> void:
	_fusion_clock -= delta
	if _fusion_clock <= 0.0:
		_fusion_clock = tuning.live_fusion_interval
		_fuse_insane_pairs()
	_leader_clock -= delta
	if _leader_clock <= 0.0:
		_leader_clock = tuning.leader_interval
		# La turba primero: los lideres leen quien va contra quien.
		_assign_mobs()
		_assign_leaders()

## Olvida todas las criaturas y vuelve el ciclo a 0. Los cuerpos los libera quien los sembro.
func reset() -> void:
	_creatures.clear()
	_next_id = 1
	cycle = 0

## Instancia el cuerpo de `creature` en `xform` (global) bajo `parent`. Si es nueva le da id y la
## anota; `xform` queda como su punto de reaparicion.
func spawn(creature: Creature, xform: Transform3D, parent: Node) -> EnemyBase:
	if creature.id == 0:
		creature.id = _next_id
		_next_id += 1
	if not creature in _creatures:
		_creatures.append(creature)
	_parent = parent
	creature.home = xform
	creature.dead = false
	creature.grudges.clear()
	creature.mob_target_id = 0
	creature.mob_flee_id = 0
	var packed := creature.scene if creature.scene != null else default_scene
	if packed == null:
		push_warning("EcosystemPopulation: sin escena para la criatura %d" % creature.id)
		return null
	var enemy := packed.instantiate() as EnemyBase
	if enemy == null:
		return null
	# Antes de entrar al arbol: GroundedEnemy toma `hostility` como base en su _ready.
	enemy.creature = creature
	enemy.hostility = hostility_for(creature)
	# Nivel y sinergia de combinacion se suman: el nivel da su velocidad y la sinergia va encima.
	var stats: CapsuleLevelStats = creature.level_stats if creature.level_stats != null else tuning.stats_for(packed)
	var level_speed := stats.at(stats.attack_speed, creature.level) if stats != null \
			else tuning.attack_speed_for(creature.level)
	enemy.attack_speed = level_speed * creature.synergy_speed \
			* (1.0 + creature.madness() * tuning.madness_attack_speed_bonus)
	if stats != null:
		enemy.charge_speed = creature.synergy_speed * lerpf(level_speed,
				stats.madness_charge_speed(creature.level), creature.madness())
	enemy.skip_armor_roll = creature.skip_birth_armor
	creature.skip_birth_armor = false
	enemy.damage_scale = creature.synergy_damage * (stats.damage_scale_min(creature.level) if stats != null else 1.0)
	if stats != null:
		enemy.damage_scale_max = creature.synergy_damage * stats.damage_scale_max(creature.level)
		enemy.armor_spawn_chance = stats.at(stats.armor_chance, creature.level)
		enemy.armor_damage_reduction = stats.at(stats.armor_reduction, creature.level)
		enemy.armor_hits_to_break = int(stats.at(stats.armor_points_min, creature.level))
		enemy.armor_roll_weights = stats.armor_weights(creature.level)
	enemy.damage_reduction = creature.synergy_armor
	var grounded := enemy as GroundedEnemy
	if grounded != null:
		grounded.apply_personality(creature, tuning.personality_strength)
		grounded.ai_zone = _zone(creature.zone_id)
		grounded.zone_margin = tuning.zone_margin
		grounded.zone_return_margin = tuning.zone_return_margin
		grounded.pack_spacing = tuning.pack_spacing
		grounded.pack_catchup_distance = tuning.pack_catchup_distance
		grounded.leader_watch_distance = tuning.leader_watch_distance
		grounded.mob_flee_distance = tuning.mob_flee_distance
		grounded.madness_damage_armor = tuning.madness_damage_armor
		if stats != null:
			grounded.evade_distance = stats.at(stats.evade_speed, creature.level) * grounded.evade_duration
			grounded.madness_evade_chance = stats.at(stats.madness_evade_chance, creature.level)
	parent.add_child(enemy)
	enemy.global_transform = xform
	if stats != null and grounded != null and grounded.locomotion != null:
		var legs := grounded.locomotion
		var move_speed := stats.at(stats.move_speed, creature.level)
		legs.backpedal_speed *= move_speed / legs.chase_speed
		legs.chase_speed = move_speed
		legs.strafe_speed = move_speed
	if enemy.health != null:
		# Capsula: la vida de su nivel, aunque sea un fusionado.
		if stats != null:
			creature.max_health = stats.at(stats.health, creature.level)
		if creature.max_health <= 0.0:
			creature.max_health = enemy.health.max_health
		# La ficha guarda la vida sin sinergia: la fusion suma bases, no multiplicadores ya aplicados.
		enemy.health.set_max(creature.max_health * creature.synergy_health)
		enemy.health.died.connect(_on_died.bind(creature))
	creature.body = enemy
	return enemy

## Nuevo ciclo (muere el Player): cordura, fusiones de los muertos y reaparicion.
func start_cycle() -> void:
	cycle += 1
	_mob_anchor.clear()
	_mob_routed.clear()
	var revived: Array[Creature] = []
	for creature in _creatures:
		if not creature.dead:
			_heal_survivor(creature)
			continue
		creature.deaths += 1
		_lose_sanity(creature)
		revived.append(creature)
	# Los fusionados van aparte: no vuelven a entrar al sorteo de parejas en el mismo ciclo.
	var fused: Array[Creature] = []
	# Puerta 2: el loco que mato a un cuerdo de su nivel, si sigue loco (vivo o muerto).
	for victim in revived.duplicate():
		if victim.killed_by_id == 0:
			continue
		var killer := _by_id(victim.killed_by_id)
		victim.killed_by_id = 0
		if killer == null or not killer.is_insane() or killer.level != victim.level \
				or not victim in revived:
			continue
		revived.erase(killer)
		revived.erase(victim)
		_free_body(killer)
		fused.append(_fuse(killer, victim, killer.home))
	# Puerta 1: dos muertos del mismo nivel cerca.
	var i := 0
	while i < revived.size():
		var a := revived[i]
		var partner := _closest_dead_partner(a, revived)
		if partner == null:
			i += 1
			continue
		revived.erase(a)
		revived.erase(partner)
		var midpoint := Transform3D(a.home.basis, (a.death_position + partner.death_position) * 0.5)
		fused.append(_fuse(a, partner, midpoint))
	# Al revivir tira el dado de armadura solo el que no esta loco. Los fusionados del ciclo lo tiran:
	# el Player acaba de morir, no esta presente.
	for creature in revived:
		creature.skip_birth_armor = creature.is_insane()
	revived.append_array(fused)
	for creature in revived:
		if creature.body == null or not is_instance_valid(creature.body):
			spawn(creature, creature.home, _parent)
	cycle_started.emit(cycle)

## El que sobrevivio al ciclo recupera `cycle_heal_fraction` de la vida que le falta. Los que
## reviven ya vuelven con la vida llena (cuerpo nuevo).
func _heal_survivor(creature: Creature) -> void:
	if not is_instance_valid(creature.body):
		return
	var enemy := creature.body as EnemyBase
	if enemy == null or enemy.health == null or enemy.health.is_dead():
		return
	var health := enemy.health
	health.current = minf(health.max_health,
			health.current + (health.max_health - health.current) * tuning.cycle_heal_fraction)

## Valor de la zona: 1, 2, 4, 8, 16 por nivel, vivos y muertos (los muertos vuelven). Se conserva
## con la fusion, asi que fija el techo de la zona juegue como juegue el Player.
func zone_value(zone_id: StringName) -> int:
	var total := 0
	for creature in creatures_in(zone_id):
		total += creature.value()
	return total

## Nivel mas alto que se puede llegar a formar en la zona: el N con 2^(N-1) <= valor.
func zone_ceiling(zone_id: StringName) -> int:
	var value := zone_value(zone_id)
	var level := 0
	while level < Creature.MAX_LEVEL and (1 << level) <= value:
		level += 1
	return level

## Hostilidad hacia el Player. Niveles 1-3 por cordura; el 4 es manada agresiva y el 5 berserker.
func hostility_for(creature: Creature) -> EnemyBase.Hostility:
	if creature.level >= Creature.MAX_LEVEL:
		return EnemyBase.Hostility.ULTRA_AGGRESSIVE
	if creature.level >= Creature.INSANE_LEVEL:
		return EnemyBase.Hostility.AGGRESSIVE
	if creature.sanity <= 0.0:
		return EnemyBase.Hostility.ULTRA_AGGRESSIVE
	if creature.sanity >= tuning.passive_sanity:
		return EnemyBase.Hostility.PASSIVE
	if creature.sanity >= tuning.reactive_sanity:
		return EnemyBase.Hostility.REACTIVE
	return EnemyBase.Hostility.AGGRESSIVE

func creatures_in(zone_id: StringName) -> Array[Creature]:
	var result: Array[Creature] = []
	for creature in _creatures:
		if creature.zone_id == zone_id:
			result.append(creature)
	return result

func all_creatures() -> Array[Creature]:
	return _creatures.duplicate()

func _on_died(creature: Creature) -> void:
	creature.dead = true
	var body := creature.body
	if is_instance_valid(body):
		creature.death_position = body.global_position
		var grounded := body as GroundedEnemy
		var killer: EnemyBase = grounded.last_attacker \
				if grounded != null and is_instance_valid(grounded.last_attacker) else null
		if killer != null and killer.creature != null \
				and killer.creature.level == creature.level and killer.creature.is_insane() \
				and not creature.is_insane():
			creature.killed_by_id = killer.creature.id
	creature.body = null
	_check_mob_rout(creature)
	creature_died.emit(creature)

func _lose_sanity(creature: Creature) -> void:
	if creature.level >= Creature.INSANE_LEVEL or creature.sanity <= 0.0:
		return
	var scale := 1.0 + creature.nerves() * tuning.nerves_loss_weight \
			- creature.courage * tuning.courage_protection
	var old := creature.sanity
	creature.sanity = maxf(0.0, creature.sanity - tuning.sanity_loss_per_death * maxf(0.0, scale))
	if creature.sanity != old:
		sanity_changed.emit(creature, old)

func _closest_dead_partner(creature: Creature, pool: Array[Creature]) -> Creature:
	if creature.level >= Creature.MAX_LEVEL:
		return null
	var best: Creature
	var best_distance := tuning.fusion_radius
	for other in pool:
		if other == creature or other.level != creature.level:
			continue
		var distance := creature.death_position.distance_to(other.death_position)
		if distance <= best_distance:
			best = other
			best_distance = distance
	return best

## Puerta 3: dos totalmente locos del mismo nivel, vivos y cerca, se fusionan sin morir.
func _fuse_insane_pairs() -> void:
	# La turba se pregunta en el momento, no por `mob_target_id`: la arma `_assign_mobs` cada
	# `leader_interval`, mas lento que este reloj, y si no dos locos se fusionaban antes de armarla.
	var alive := _creatures.filter(func(c: Creature) -> bool:
		return not c.dead and c.is_insane() and c.level < Creature.MAX_LEVEL \
				and is_instance_valid(c.body) and not _in_mob(c))
	for a: Creature in alive:
		if a.dead or not is_instance_valid(a.body):
			continue
		for b: Creature in alive:
			if b == a or b.dead or b.level != a.level or not is_instance_valid(b.body):
				continue
			var from := a.body.global_position
			var to := b.body.global_position
			if from.distance_to(to) > tuning.fusion_radius:
				continue
			var where := Transform3D(a.body.global_basis, (from + to) * 0.5)
			_free_body(a)
			_free_body(b)
			var result := _fuse(a, b, where)
			result.skip_birth_armor = _player_in_zone(result.zone_id)
			spawn(result, where, _parent)
			break

## Uno de nivel +1 con la vida sumada (o la de su nivel, si su cuerpo esta en
## `capsule_levels`: ver `spawn`), las mutaciones de los dos y la personalidad promediada mas
## una mutacion de un rasgo. La cordura del fusionado es `fusion_sanity` (0.5) sean como sean los
## padres (decision de Tutupa 2026-10-28); del 4 para arriba es 0. Los padres salen de la poblacion.
func _fuse(a: Creature, b: Creature, where: Transform3D) -> Creature:
	var result := Creature.new()
	result.level = mini(a.level + 1, Creature.MAX_LEVEL)
	result.sanity = 0.0 if result.level >= Creature.INSANE_LEVEL else tuning.fusion_sanity
	result.sympathy = (a.sympathy + b.sympathy) * 0.5
	result.energy = (a.energy + b.energy) * 0.5
	result.courage = (a.courage + b.courage) * 0.5
	var shift := randf_range(-tuning.fusion_trait_mutation, tuning.fusion_trait_mutation)
	match randi() % 3:
		0: result.sympathy = clampf(result.sympathy + shift, 0.0, 1.0)
		1: result.energy = clampf(result.energy + shift, 0.0, 1.0)
		_: result.courage = clampf(result.courage + shift, 0.0, 1.0)
	result.zone_id = a.zone_id
	_apply_synergy(result, a, b)
	result.max_health = a.max_health + b.max_health
	for mutation in a.mutations + b.mutations:
		if not mutation in result.mutations:
			result.mutations.append(mutation)
	result.home = where
	result.dead = true
	result.id = _next_id
	_next_id += 1
	_creatures.erase(a)
	_creatures.erase(b)
	_creatures.append(result)
	creatures_fused.emit(a, b, result)
	return result

## Sinergia de combinacion (tabla de Tutupa 2026-10-28): el cuerpo del fusionado sale de la fila de
## su pareja o por moneda 50/50 entre los padres, y hereda el promedio de lo que traian los dos con
## la fila sumada encima (acumula entre fusiones: propuesta de Claude, aprobada). Un padre con linaje
## fijo (`Creature.synergy_lineage`) lo pasa: el fusionado sigue con ese cuerpo, y la fila que suma
## sale de con quien se junto (veloz+fuerte con una veloz suma la de veloz+veloz; con una fuerte, la de
## veloz + fuerte que sale veloz). Decision de Tutupa 2026-10-28.
func _apply_synergy(result: Creature, a: Creature, b: Creature) -> void:
	var lineage := _lineage_of(a, b)
	var locked: PackedScene = lineage.result if lineage != null else null
	var row := tuning.synergy_for(_body_scene(a), _body_scene(b), locked)
	var body: PackedScene = [a.scene, b.scene].pick_random()
	if locked != null:
		result.scene = locked
		result.synergy_lineage = lineage
	elif row != null and row.result != null:
		result.scene = row.result
		if row.hybrid:
			result.synergy_lineage = row
	else:
		result.scene = body
	result.synergy_health = (a.synergy_health + b.synergy_health) * 0.5
	result.synergy_speed = (a.synergy_speed + b.synergy_speed) * 0.5
	result.synergy_damage = (a.synergy_damage + b.synergy_damage) * 0.5
	result.synergy_armor = (a.synergy_armor + b.synergy_armor) * 0.5
	if row != null:
		result.add_synergy(row)
	result.level_stats = _level_stats_of(result, row, a, b)

## La fila de la tabla del fusionado: la de su linaje, la de su pareja o la que trae un padre de su
## mismo cuerpo (basta una fusion con intermedia para quedar en esa fila: lectura de Claude, sin
## confirmar). Null = la pura de su cuerpo.
func _level_stats_of(result: Creature, row: FusionSynergy, a: Creature, b: Creature) -> CapsuleLevelStats:
	if result.synergy_lineage != null:
		return result.synergy_lineage.stats
	if row != null and row.stats != null:
		return row.stats
	for parent: Creature in [a, b]:
		if parent.level_stats != null and parent.level_stats.scene == result.scene:
			return parent.level_stats
	return null

## El linaje fijo de los padres: el de uno si solo uno lo tiene; si los dos tienen uno distinto, moneda
## (lectura de Claude, sin confirmar). Null si ninguno.
func _lineage_of(a: Creature, b: Creature) -> FusionSynergy:
	var rows: Array[FusionSynergy] = []
	for parent: Creature in [a, b]:
		if parent.synergy_lineage != null:
			rows.append(parent.synergy_lineage)
	return rows.pick_random() if not rows.is_empty() else null

func _body_scene(creature: Creature) -> PackedScene:
	return creature.scene if creature.scene != null else default_scene

## Lidera el de mas nivel; entre iguales, el de mas dominancia. Los de nivel 1-4 siguen al lider de
## su zona, salvo los que van en turba contra el; el 5 anda solo y no lidera a nadie.
func _assign_leaders() -> void:
	var leaders := {}
	for creature in _creatures:
		if creature.dead or not is_instance_valid(creature.body) \
				or creature.level >= Creature.MAX_LEVEL:
			continue
		var current: Creature = leaders.get(creature.zone_id)
		if current == null or creature.level > current.level \
				or (creature.level == current.level and creature.dominance() > current.dominance()):
			leaders[creature.zone_id] = creature
	# Cada seguidor recibe su lugar en la manada en orden de llegada: estable mientras nadie muera.
	var next_slot := {}
	for creature in _creatures:
		if creature.dead or not is_instance_valid(creature.body):
			continue
		var grounded := creature.body as GroundedEnemy
		if grounded == null:
			continue
		var leader: Creature = leaders.get(creature.zone_id)
		grounded.is_pack_leader = leader == creature
		grounded.watched_fight = Vector3.INF
		# El que va en turba contra el lider (o huye de el) no lo sigue: sin target volvia a su
		# lugar en la manada, pegado al grande.
		if leader == null or leader == creature or creature.level >= Creature.MAX_LEVEL \
				or leader.id == creature.mob_target_id or leader.id == creature.mob_flee_id:
			grounded.ai_leader = null
		else:
			grounded.ai_leader = leader.body
			grounded.pack_slot = next_slot.get(creature.zone_id, 0)
			next_slot[creature.zone_id] = grounded.pack_slot + 1
	_assign_watched_fights(leaders)

## Quien mira que pelea:
## - Jerarquia (decision de Tutupa 2026-10-28): si en la zona pelean los de mas nivel (contra otro
##   enemigo o contra el Player), los de menos nivel no pelean: miran el centro de esas peleas
##   hasta que terminen y les toque. Entre iguales no hay espera.
## - El lider de cada zona mira la pelea de su manada: el centro de los suyos que estan peleando.
## La turba (y el grande peleando contra ella) no cuenta: es la excepcion de la jerarquia.
func _assign_watched_fights(leaders: Dictionary) -> void:
	if Creature.probe_ignore_levels:
		return
	# Por zona: el nivel mas alto peleando y el centro de esas peleas, y el centro de la manada.
	var top_level := {}
	var top_sum := {}
	var top_count := {}
	var pack_sum := {}
	var pack_count := {}
	for creature in _creatures:
		if creature.dead or not is_instance_valid(creature.body):
			continue
		var grounded := creature.body as GroundedEnemy
		if grounded == null or not grounded.is_fighting() or _is_mob_fight(creature, grounded):
			continue
		var at := grounded.global_position
		for zone_id in _fight_zones(creature):
			var level: int = top_level.get(zone_id, 0)
			if creature.level > level:
				top_level[zone_id] = creature.level
				top_sum[zone_id] = at
				top_count[zone_id] = 1
			elif creature.level == level:
				top_sum[zone_id] += at
				top_count[zone_id] += 1
		if leaders.get(creature.zone_id) != creature:
			pack_sum[creature.zone_id] = pack_sum.get(creature.zone_id, Vector3.ZERO) + at
			pack_count[creature.zone_id] = pack_count.get(creature.zone_id, 0) + 1
	for creature in _creatures:
		if creature.dead or not is_instance_valid(creature.body):
			continue
		var grounded := creature.body as GroundedEnemy
		if grounded == null or creature.mob_target_id != 0 or creature.mob_flee_id != 0:
			continue
		var zone_id := creature.zone_id
		if creature.level < int(top_level.get(zone_id, 0)):
			grounded.watched_fight = top_sum[zone_id] / float(top_count[zone_id])
		elif leaders.get(zone_id) == creature and pack_count.has(zone_id):
			grounded.watched_fight = pack_sum[zone_id] / float(pack_count[zone_id])

## La turba pelea contra el grande, y el grande contra ella: esas peleas no las mira nadie.
func _is_mob_fight(creature: Creature, grounded: GroundedEnemy) -> bool:
	if creature.mob_target_id != 0:
		return true
	var foe: EnemyBase = grounded.perception.target as EnemyBase if grounded.perception != null else null
	return foe != null and foe.creature != null and foe.creature.mob_target_id == creature.id

## Zonas a las que les pesa la pelea de `creature`: la suya y, si es un 4+ que cruza, la que pisa.
func _fight_zones(creature: Creature) -> Array[StringName]:
	var result: Array[StringName] = [creature.zone_id]
	for node in get_tree().get_nodes_in_group("ecosystem_zone"):
		var zone := node as EcosystemZone
		if zone != null and not zone.zone_id in result and zone.contains(creature.body.global_position):
			result.append(zone.zone_id)
	return result

## Turba (decision de Tutupa 2026-10-24): si en la zona hay un grande (nivel 4+ para los nivel 1;
## nivel 5 para los 2 y 3), los locos de cada nivel 1-3 dejan de pelearse entre ellos y van todos
## contra el. Si muere el mas valiente de la turba (`_mob_anchor`), los demas huyen de ese grande
## (`_mob_routed`) hasta que se vaya de la zona, muera o empiece otro ciclo.
func _assign_mobs() -> void:
	var bravest := {}
	for creature in _creatures:
		creature.mob_target_id = 0
		creature.mob_flee_id = 0
		if creature.dead or not is_instance_valid(creature.body) \
				or creature.level >= Creature.INSANE_LEVEL or not creature.is_insane():
			_apply_mob(creature, null)
			continue
		var big := _mob_big_for(creature)
		var key := _mob_key(creature)
		if big != null and _mob_routed.get(key, 0) == big.id:
			creature.mob_flee_id = big.id
		elif big != null:
			creature.mob_target_id = big.id
			var current: Creature = bravest.get(key)
			if current == null or creature.courage > current.courage:
				bravest[key] = creature
		_apply_mob(creature, big)
	_mob_anchor.clear()
	for key in bravest:
		_mob_anchor[key] = (bravest[key] as Creature).id
	for key in _mob_routed.keys():
		var big := _by_id(_mob_routed[key])
		if big == null or big.dead or not is_instance_valid(big.body) \
				or not _zone_has(StringName(String(key).get_slice("|", 0)), big.body.global_position):
			_mob_routed.erase(key)

## Va en turba o huye de una: un loco 1-3 con un grande que le toca en su zona.
func _in_mob(creature: Creature) -> bool:
	return creature.mob_target_id != 0 or creature.mob_flee_id != 0 \
			or (creature.level < Creature.INSANE_LEVEL and _mob_big_for(creature) != null)

## El grande mas cercano que pisa la zona de `creature` y le toca a su nivel.
func _mob_big_for(creature: Creature) -> Creature:
	var min_level := Creature.INSANE_LEVEL if creature.level == 1 else Creature.MAX_LEVEL
	var best: Creature
	var best_distance := INF
	for other in _creatures:
		if other.dead or other.level < min_level or not is_instance_valid(other.body):
			continue
		if not _zone_has(creature.zone_id, other.body.global_position):
			continue
		var distance := creature.body.global_position.distance_to(other.body.global_position)
		if distance < best_distance:
			best = other
			best_distance = distance
	return best

func _apply_mob(creature: Creature, big: Creature) -> void:
	# `_assign_mobs` llega aca con cuerpos ya liberados: castear uno frena el juego.
	if not is_instance_valid(creature.body):
		return
	var grounded := creature.body as GroundedEnemy
	if grounded == null:
		return
	grounded.mob_target = big.body if big != null and creature.mob_target_id != 0 else null
	grounded.mob_flee_from = big.body if big != null and creature.mob_flee_id != 0 else null

func _mob_key(creature: Creature) -> String:
	return "%s|%d" % [creature.zone_id, creature.level]

func _zone_has(zone_id: StringName, point: Vector3) -> bool:
	var zone := _zone(zone_id)
	return zone != null and zone.contains(point)

## Murio el mas valiente de una turba: los demas de su nivel huyen del grande.
func _check_mob_rout(creature: Creature) -> void:
	var key := _mob_key(creature)
	if creature.mob_target_id != 0 and _mob_anchor.get(key, 0) == creature.id:
		_mob_routed[key] = creature.mob_target_id
		_assign_mobs()

## El Player esta presente en esa zona: una fusion ahi nace sin armadura de nacimiento.
func _player_in_zone(zone_id: StringName) -> bool:
	var player := get_tree().get_first_node_in_group("player") as Player
	return player != null and _zone_has(zone_id, player.global_position)

## Saca el cuerpo de una criatura que se fusiona sin morir: no pasa por `Health.died`, asi que no
## cuenta como muerte.
func _free_body(creature: Creature) -> void:
	if is_instance_valid(creature.body):
		creature.body.queue_free()
	creature.body = null
	creature.dead = true

func _by_id(id: int) -> Creature:
	for creature in _creatures:
		if creature.id == id:
			return creature
	return null

func _zone(zone_id: StringName) -> EcosystemZone:
	for node in get_tree().get_nodes_in_group("ecosystem_zone"):
		var zone := node as EcosystemZone
		if zone != null and zone.zone_id == zone_id:
			return zone
	return null

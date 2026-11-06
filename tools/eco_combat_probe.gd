extends Node
## Sonda TEMPORAL de las pruebas de pelea del ecosistema (arena F10). Solo mira: se cuelga de la
## arena con game_eval y anota cada golpe (dano, armadura de locura, stun), cada ventana de la hoja
## que conecta o no, cada proyectil y cada esquive/guardia. No decide nada.

var events: PackedStringArray = []
var stats := {}
var _known := {}        # instance_id -> {enemy, name, blade, monitoring, win_start, win_seq, win_dist}
var _pending := {}      # victim instance_id -> registro del golpe en curso
var _projectiles := {}  # instance_id -> {shooter, hit}
var _arena: Node

func setup(arena: Node) -> void:
	_arena = arena
	get_tree().node_added.connect(_on_node_added)

func clear() -> void:
	events.clear()
	stats.clear()
	_pending.clear()

func _stat(key: String, field: String, amount := 1.0) -> void:
	if not stats.has(key):
		stats[key] = {}
	stats[key][field] = float(stats[key].get(field, 0.0)) + amount

func _now() -> String:
	return "%6.2f" % World.now()

func _type_of(enemy) -> String:
	if enemy == null or not is_instance_valid(enemy):
		return "?"
	var path: String = enemy.scene_file_path.get_file().get_basename().replace("capsula_", "")
	var c: Creature = enemy.get(&"creature")
	if c == null or c.level_stats == null:
		return path
	if c.synergy_lineage != null:
		return path + ("+fuerte" if path == "veloz" else "+veloz")
	return path + "+intermedia"

func _name_of(enemy) -> String:
	if enemy == null or not is_instance_valid(enemy):
		return "?"
	if enemy is Player:
		return "PLAYER"
	if not enemy is EnemyBase:
		return enemy.name
	var c: Creature = enemy.get(&"creature")
	if c == null:
		return "%s" % _type_of(enemy)
	return "%s#%d N%d %s" % [_type_of(enemy), c.id, c.level, "LOCO" if c.madness() >= 0.99 else "c%d%%" % roundi(c.sanity * 100.0)]

func _physics_process(_delta: float) -> void:
	for enemy in get_tree().get_nodes_in_group(&"enemy"):
		if not enemy is GroundedEnemy:
			continue
		var id := enemy.get_instance_id()
		if not _known.has(id):
			_track(enemy)
		_tick_blade(_known[id])
	for victim_id in _pending.keys():
		var rec: Dictionary = _pending[victim_id]
		if Engine.get_physics_frames() > int(rec.frame):
			_finish_hit(rec)
			_pending.erase(victim_id)

func _track(enemy: GroundedEnemy) -> void:
	var blade := enemy.find_child("BladeHitbox", true, false) as Hitbox
	var entry := {enemy = enemy, blade = blade, monitoring = false, win_start = 0.0, win_seq = "", win_dist = 0.0,
			busy = {}, win_iframes = false, birth = enemy._armor_points}
	_known[enemy.get_instance_id()] = entry
	if enemy.hurtbox != null:
		enemy.hurtbox.hit.connect(_on_hit.bind(enemy))
	if enemy.health != null:
		enemy.health.damaged.connect(_on_damaged.bind(enemy))
		enemy.health.died.connect(_on_died.bind(enemy))
	enemy.stun_started.connect(_on_stun.bind(enemy))
	enemy.ai_decision_changed.connect(_on_decision.bind(enemy))
	events.append("%s nace %s  vida %.0f  locura %.2f (aguanta %d golpes sin stun, dano x%.2f)" % [_now(),
			_name_of(enemy), enemy.health.max_health if enemy.health else 0.0, enemy._madness(),
			enemy._madness_points_left(), enemy.incoming_damage_multiplier()])

func _seq_name(enemy: GroundedEnemy) -> String:
	var melee := enemy.find_child("MeleeAttack", true, false)
	if melee == null:
		return "?"
	var seq: AttackSequence = melee.get(&"_current_sequence")
	if seq == null:
		return "combo?"
	return seq.resource_path.get_file().get_basename().replace("_sequence", "")

func _tick_blade(entry: Dictionary) -> void:
	var enemy: GroundedEnemy = entry.enemy
	if not is_instance_valid(enemy):
		return
	var blade: Hitbox = entry.blade
	if blade == null or not is_instance_valid(blade):
		return
	_tick_uses(entry)
	var on := blade.monitoring
	if on:
		var t = entry.get("win_target")
		if is_instance_valid(t) and t.has_method("is_invulnerable") and t.is_invulnerable():
			entry.win_iframes = true
	if on and not entry.monitoring:
		entry.win_iframes = false
		entry.win_start = World.now()
		entry.win_seq = _seq_name(enemy)
		var target: Node3D = enemy.perception.target if enemy.perception != null and is_instance_valid(enemy.perception.target) else null
		entry.win_dist = enemy.global_position.distance_to(target.global_position) if target else -1.0
		entry.win_target = target
		entry.win_target_state = _state_name(target)
	elif not on and entry.monitoring:
		var key := "%s:%s" % [_type_of(enemy), entry.win_seq]
		_stat(key, "ventanas")
		if blade.has_landed():
			_stat(key, "conectan")
		elif entry.win_iframes:
			_stat(key, "esquivadas_con_iframes")
			events.append("%s ESQUIVA CON I-FRAMES %s [%s]" % [_now(), _name_of(entry.get("win_target")), entry.win_seq])
		else:
			var target = entry.get("win_target")
			var now_dist := enemy.global_position.distance_to(target.global_position) if is_instance_valid(target) else -1.0
			events.append("%s FALLA %s [%s] dist inicio %.2f fin %.2f; target %s estado %s->%s" % [_now(),
					_name_of(enemy), entry.win_seq, entry.win_dist, now_dist,
					_name_of(target) if is_instance_valid(target) else "ninguno", entry.get("win_target_state", "?"),
					_state_name(target)])
	entry.monitoring = on

## Cuantas veces SALE cada ataque: flanco de subida de `is_attacking` de cada ataque hijo. El melee se
## nombra por su secuencia (un frame despues, cuando ya la eligio).
func _tick_uses(entry: Dictionary) -> void:
	var enemy: GroundedEnemy = entry.enemy
	var busy: Dictionary = entry.busy
	for attack in enemy.get(&"_attacks"):
		if not is_instance_valid(attack):
			continue
		var on := bool(attack.get(&"is_attacking"))
		var id: int = attack.get_instance_id()
		var was := int(busy.get(id, 0))
		if on and was == 0:
			busy[id] = 1
		elif on and was == 1:
			busy[id] = 2
			var attack_name: String = _seq_name(enemy) if attack is MeleeAttack else String(attack.name)
			_stat("%s:%s" % [_type_of(enemy), attack_name], "sale")
		elif not on:
			busy[id] = 0

func _state_name(node) -> String:
	if node == null or not is_instance_valid(node):
		return "-"
	if node is GroundedEnemy:
		var g := node as GroundedEnemy
		var s: String = GroundedEnemy.AIState.keys()[g.ai_state]
		if g.is_stunned():
			s += "+STUN"
		if g.is_airborne():
			s += "+AIRE"
		return s
	return node.get_class()

func _on_node_added(node: Node) -> void:
	if node is Projectile:
		_projectiles[node.get_instance_id()] = {hit = false, shooter = "", node = node}
		node.tree_exiting.connect(_on_projectile_gone.bind(node.get_instance_id()))
		# El shooter se setea en launch(), despues de entrar al arbol.
		get_tree().physics_frame.connect(func() -> void:
			if is_instance_valid(node) and _projectiles.has(node.get_instance_id()):
				_projectiles[node.get_instance_id()].shooter = _type_of(node.get(&"_shooter")) if node.get(&"_shooter") else "?"
		, CONNECT_ONE_SHOT)

func _on_projectile_gone(id: int) -> void:
	var p: Dictionary = _projectiles.get(id, {})
	_projectiles.erase(id)
	var key := "%s:proyectil" % p.get("shooter", "?")
	_stat(key, "disparos")
	if p.get("hit", false):
		_stat(key, "conectan")

func _source_of(attacker, victim: Node3D) -> String:
	if not is_instance_valid(attacker):
		return "atacante liberado"
	if attacker is GroundedEnemy:
		var entry: Dictionary = _known.get(attacker.get_instance_id(), {})
		var blade: Hitbox = entry.get("blade")
		if blade != null and is_instance_valid(blade) and blade.monitoring:
			return "melee:" + _seq_name(attacker)
	for id in _projectiles:
		var p: Dictionary = _projectiles[id]
		var node: Node3D = p.node
		if is_instance_valid(node) and node.get(&"_shooter") == attacker \
				and node.global_position.distance_to(victim.global_position) < 4.0:
			p.hit = true
			return "proyectil"
	if attacker is GroundedEnemy:
		return "otro(%s, %s)" % [_seq_name(attacker), _state_name(attacker)]
	return "otro"

func _on_hit(from: Node, damage: float, victim: GroundedEnemy) -> void:
	# La armadura ya cobro (on_hurtbox_hit corre antes de `hit`): lo gastado es la diferencia.
	var entry: Dictionary = _known.get(victim.get_instance_id(), {})
	var birth_spent: float = float(entry.get("birth", victim._armor_points)) - victim._armor_points
	entry.birth = victim._armor_points
	var rec := {
		birth_spent = birth_spent, birth_left = victim._armor_points,
		frame = Engine.get_physics_frames(), victim = victim, attacker = from, raw = damage,
		source = _source_of(from, victim), hp_before = victim.health.current, dealt = 0.0,
		absorbed_before = victim._madness_points_spent, hits_left = victim._madness_points_left(),
		stunned_before = victim.is_stunned() and int(_stun_frame.get(victim.get_instance_id(), -1)) != Engine.get_physics_frames(),
		absorbed_now = int(victim.get(&"_madness_absorbed_frame")) == Engine.get_physics_frames(),
		defending = victim.is_defending(),
		mult = victim.incoming_damage_multiplier(), via = "hurtbox",
		victim_state = _state_name(victim),
	}
	_pending[victim.get_instance_id()] = rec

func _on_damaged(amount: float, victim: GroundedEnemy) -> void:
	var id := victim.get_instance_id()
	if _pending.has(id):
		_pending[id].dealt += amount
		return
	# Dano sin pasar por la Hurtbox: proyectil por el cuerpo (take_hit_from_enemy) u otra via.
	var attacker = victim.get(&"last_attacker")
	if not is_instance_valid(attacker):
		attacker = null
	var rec := {
		frame = Engine.get_physics_frames(), victim = victim, attacker = attacker, raw = amount,
		source = "SIN HURTBOX (%s)" % _source_of(attacker, victim), hp_before = victim.health.current + amount,
		dealt = amount, absorbed_before = victim._madness_points_spent, hits_left = victim._madness_points_left(),
		stunned_before = victim.is_stunned(), defending = victim.is_defending(),
		mult = 1.0, via = "cuerpo", victim_state = _state_name(victim),
	}
	_pending[id] = rec

func _finish_hit(rec: Dictionary) -> void:
	var victim = rec.victim  # Sin tipo: al limpiar una zona con un golpe pendiente ya esta liberado.
	var alive: bool = is_instance_valid(victim)
	var stunned_after: bool = alive and victim.is_stunned()
	var armor := ""
	if float(rec.get("birth_spent", 0.0)) > 0.0:
		armor = "%s NACIMIENTO (le quedan %.2f)" % ["ROMPE armadura" if stunned_after else "ARMADURA aguanta",
				rec.birth_left]
	elif bool(rec.get("absorbed_now", false)):
		armor = "ARMADURA LOCURA aguanta (le quedan %.2f)" % rec.hits_left
	elif float(rec.hits_left) > 0.0 and stunned_after and not bool(rec.stunned_before):
		armor = "ROMPE armadura locura (le quedaban %.2f)" % rec.hits_left
	elif victim_madness(rec) > 0.0 and stunned_after and not bool(rec.stunned_before):
		armor = "armadura locura AGOTADA"
	elif bool(rec.stunned_before):
		armor = "ya stuneado"
	var stun_txt := "STUN" if stunned_after and not bool(rec.stunned_before) else ("sigue stun" if stunned_after else "sin stun")
	var atk = rec.attacker if is_instance_valid(rec.attacker) else null
	var atk_type := _type_of(atk) if atk is GroundedEnemy else _name_of(atk)
	_count_fight_hit(atk, victim if alive else null, float(rec.dealt))
	var key := "%s:%s" % [atk_type, String(rec.source).split(":")[0] if String(rec.source).begins_with("melee") else rec.source]
	_stat(key, "golpes")
	_stat(key, "dano_crudo", float(rec.raw))
	_stat(key, "dano_real", float(rec.dealt))
	if stun_txt == "STUN":
		_stat(key, "stunean")
	if armor.begins_with("ARMADURA LOCURA"):
		_stat(key, "absorbidos_por_locura")
	if armor.begins_with("ARMADURA aguanta"):
		_stat(key, "absorbidos_por_nacimiento")
	if armor.begins_with("ROMPE armadura NAC"):
		_stat(key, "stunean_con_nacimiento")
	if armor.begins_with("ROMPE armadura locura"):
		_stat(key, "rompen_locura")
	events.append("%s GOLPE %s -> %s [%s] crudo %.1f real %.1f (x%.2f%s) vida %.0f->%.0f %s %s  (victima %s)" % [
			_now(), _name_of(atk), _name_of(victim) if alive else "muerto", rec.source, rec.raw, rec.dealt,
			rec.mult, " GUARDIA" if rec.defending else "", rec.hp_before, rec.hp_before - rec.dealt,
			stun_txt, armor, rec.victim_state])

## Suma el golpe a la pelea de su zona: por el loco y por cada tipo de cuerdo, quien pega y quien recibe.
func _count_fight_hit(attacker, victim, dealt: float) -> void:
	var body = attacker if attacker is GroundedEnemy else victim
	if not body is GroundedEnemy or body.creature == null:
		return
	for fight: Dictionary in _active:
		if fight.over or fight.zone_id != body.creature.zone_id:
			continue
		if not fight.has("damage"):
			fight.damage = {}
		if attacker is GroundedEnemy:
			var row := _damage_row(fight, attacker)
			row.golpes += 1
			row.quita += dealt
		if victim is GroundedEnemy:
			var row := _damage_row(fight, victim)
			row.recibidos += 1
			row.recibe += dealt
		return

func _damage_row(fight: Dictionary, enemy: GroundedEnemy) -> Dictionary:
	var key := "loco" if enemy.creature.madness() >= 0.99 else _type_of(enemy)
	if not fight.damage.has(key):
		fight.damage[key] = {golpes = 0, quita = 0.0, recibidos = 0, recibe = 0.0}
	return fight.damage[key]

var _stun_frame := {}

func victim_madness(rec: Dictionary) -> float:
	var v = rec.victim
	return v._madness() if is_instance_valid(v) else 0.0

func _on_stun(airborne: bool, enemy: GroundedEnemy) -> void:
	_stun_frame[enemy.get_instance_id()] = Engine.get_physics_frames()
	_stat(_type_of(enemy), "stuns_recibidos")
	if airborne:
		_stat(_type_of(enemy), "stuns_aereos")

func _on_died(enemy: GroundedEnemy) -> void:
	var last = enemy.get(&"last_attacker")
	events.append("%s MUERE %s (ultimo atacante %s)" % [_now(), _name_of(enemy), _name_of(last) if is_instance_valid(last) else "?"])

func _on_decision(_old: int, new_state: int, reason: String, enemy: GroundedEnemy) -> void:
	var s: String = GroundedEnemy.AIState.keys()[new_state]
	if s == "SPACING":
		_stat(_type_of(enemy), "entradas a SPACING")
		return
	if s in ["EVADE", "DEFEND", "FLEE"]:
		var why := reason.split(";")[0].split("(")[0].strip_edges()
		_stat(_type_of(enemy), "%s: %s" % [s.to_lower(), why])
		events.append("%s %s %s (%s)" % [_now(), s, _name_of(enemy), reason])

## Cola de combates: cada uno es {a, b, level, sanity_a, sanity_b} con a/b = texto del selector
## "Tipo" de la arena (veloz, intermedia, fuerte...). Corre uno tras otro hasta que muere alguien
## (o `timeout`), y al terminar la cola escribe `out_path` con el reporte.
var _queue: Array = []
var _fight_index := 0
var _fight_started := 0.0
var _fight_results: Array = []
var _fight_over := true
var out_path := ""
var timeout := 120.0
var max_saved_events := 5000

## `rounds`: lista de rondas; cada ronda es una lista de combates, uno por zona (hasta 9, A-I), que
## corren a la vez: {a, b, level, sanity_a, sanity_b} (duelo) o {loco, cuerdos: [tipos], level} (grupo). La ronda termina cuando en cada zona murio
## alguien (o `timeout`).
var _active: Array = []   # [{zone_id, label, over}]
## Peleas entre niveles distintos (`cuerdo_level` en la pelea): apaga las reglas de nivel mientras corre.
var ignore_levels := false
var _flow := false
const HEARTBEAT_PATH := "user://eco_probe_heartbeat.txt"
const HEARTBEAT_EVERY := 10.0
var _total := 0
var _partial_size := 0
var _fusions: Array = []
var _next_heartbeat := 0.0
var _fps_min := 9999.0
var _gap_max := 0.0
var _heartbeat_frames := 0
var _heartbeat_usec := 0
var _ticks_min := 9999.0

func run_queue(rounds: Array, path: String) -> void:
	_queue = rounds.duplicate()
	_fight_results.clear()
	_fight_data.clear()
	out_path = path
	clear()
	_next_fight()

## Cola sin rondas: apenas termina una zona arranca la proxima pelea ahi, sin esperar a las demas.
## `fights` es una lista de {loco, cuerdos, level}. Limpia solo esa zona, no reinicia la arena.
func run_flow(fights: Array, path: String, max_zones := 0) -> void:
	_queue = fights.duplicate()
	_total = fights.size()
	_fight_results.clear()
	_fight_data.clear()
	out_path = path
	clear()
	Creature.probe_ignore_levels = ignore_levels
	_arena.set(&"_scenario", 10)  # Scenario.ECO_FREE
	_arena.call(&"_respawn")
	if _arena.get(&"_player_active"):
		_arena.call(&"_set_player_active", false)
	_active.clear()
	_flow = true
	_fight_over = true
	var population: Node = _arena.get(&"_population")
	if not population.is_connected(&"creatures_fused", _on_fused):
		population.connect(&"creatures_fused", _on_fused)
	var zones: Array = _arena.get(&"_zones").get_children()
	for i in (zones.size() if max_zones <= 0 else mini(max_zones, zones.size())):
		_flow_next(zones[i])

## Una fusion en plena pelea saca al loco sin matarlo: sin esto se anota como victoria de los cuerdos
## (el fusionado nace con cordura 0.5 y cuenta como cuerdo). Las peleas tocadas no valen: se repiten.
func _on_fused(a: Creature, b: Creature, result: Creature) -> void:
	_fusions.append({zone_a = a.zone_id, zone_b = b.zone_id, level = a.level,
			at = "%v" % result.home.origin, time = snappedf(World.now(), 0.1)})
	events.append("%s FUSION zonas %s+%s N%d en %v" % [_now(), a.zone_id, b.zone_id, a.level, result.home.origin])
	for fight: Dictionary in _active:
		if not fight.over and (fight.zone_id == a.zone_id or fight.zone_id == b.zone_id):
			fight.fused = true

func _flow_next(zone: Area3D) -> void:
	if _queue.is_empty():
		return
	_fight_index += 1
	_spawn_group(zone, _arena.call(&"_zone_center", zone), _queue.pop_front())
	var fight: Dictionary = _active.back()
	fight.zone = zone
	fight.started = World.now()

## Saca de la poblacion lo que quedo en la zona, para que no se meta en la pelea siguiente.
func _clear_zone(zone_id: StringName) -> void:
	var population: Node = _arena.get(&"_population")
	for creature: Creature in population.call(&"all_creatures").duplicate():
		if creature.zone_id != zone_id:
			continue
		if is_instance_valid(creature.body):
			creature.body.queue_free()
		population.get(&"_creatures").erase(creature)

## Latido a disco: lo vigila un proceso de afuera. Si el juego se frena (error en el debugger, crash),
## el archivo deja de cambiar. fps_min y gap_max dicen si la fisica aguanto el ritmo del reloj real.
func _write_heartbeat(status := "CORRIENDO") -> void:
	var file := FileAccess.open(HEARTBEAT_PATH, FileAccess.WRITE)
	if file == null:
		return
	var bodies := get_tree().get_nodes_in_group(&"enemy").size()
	# Ticks de fisica por segundo real: bajo 60 los cuerpos van mas lento que el reloj de World.now().
	var usec := Time.get_ticks_usec()
	var ticks := float(Engine.get_physics_frames() - _heartbeat_frames) / maxf(0.001, (usec - _heartbeat_usec) / 1000000.0)
	_heartbeat_frames = Engine.get_physics_frames()
	_heartbeat_usec = usec
	_ticks_min = minf(_ticks_min, ticks) if _heartbeat_usec > 0 and _fight_data.size() > 0 else _ticks_min
	file.store_string("%s hechas=%d total=%d cola=%d activas=%d cuerpos=%d fusiones=%d ticks=%.1f ticks_min=%.1f fps=%.0f fps_min=%.0f gap_max=%.3f fisica_ms=%.1f proceso_ms=%.1f t=%.0f\n" % [
			status, _fight_data.size(), _total, _queue.size(), _active.size(), bodies, _fusions.size(),
			ticks, _ticks_min, Engine.get_frames_per_second(), _fps_min, _gap_max,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, World.now()])
	file.close()
	_fps_min = 9999.0
	_gap_max = 0.0

func _tick_flow() -> void:
	for fight: Dictionary in _active.duplicate():
		var elapsed := World.now() - float(fight.started)
		if fight.over:
			if World.now() >= float(fight.restart_at):
				_clear_zone(fight.zone_id)
				_active.erase(fight)
				_flow_next(fight.zone)
			continue
		if elapsed < 1.0:
			continue
		var locos := 0
		var cuerdos := 0
		for e in _zone_bodies(fight.zone_id):
			if e.is_dead():
				continue
			if e.creature.madness() >= 0.99:
				locos += 1
			else:
				cuerdos += 1
		var why := ""
		if fight.get("fused", false):
			why = "FUSION a los %.1f s" % elapsed
			_queue.append(fight.spec)
		elif locos == 0 or cuerdos == 0:
			why = "%s a los %.1f s" % ["MUERE EL LOCO" if locos == 0 else "EL LOCO MATA A TODOS", elapsed]
		elif elapsed > timeout:
			why = "TIMEOUT %.0f s sin muerte" % timeout
		if why != "":
			_end_zone(fight, why)
			fight.restart_at = World.now() + 1.0
			if _fight_data.size() - _partial_size >= 6:
				_partial_size = _fight_data.size()
				_write_report(out_path + ".parcial.json")
	if _active.is_empty():
		_flow = false
		Creature.probe_ignore_levels = false
		_write_report()
		_write_heartbeat("TERMINADO")

func _next_fight() -> void:
	if _queue.is_empty():
		_write_report()
		return
	# Parcial tras cada tanda: si el juego se frena a mitad, lo ya corrido no se pierde.
	if _fight_index > 0:
		_write_report(out_path + ".parcial.json")
	var batch: Array = _queue.pop_front()
	_fight_index += 1
	_arena.set(&"_scenario", 10)  # Scenario.ECO_FREE
	_arena.call(&"_respawn")
	if _arena.get(&"_player_active"):
		_arena.call(&"_set_player_active", false)
	_active.clear()
	var zones: Node = _arena.get(&"_zones")
	for i in mini(batch.size(), zones.get_child_count()):
		var f: Dictionary = batch[i]
		var zone: Area3D = zones.get_child(i)
		var center: Vector3 = _arena.call(&"_zone_center", zone)
		if f.has("cuerdos"):
			_spawn_group(zone, center, f)
			continue
		var half := Vector3.RIGHT * float(f.get("distance", 6.0)) * 0.5
		var level := int(f.get("level", 1))
		_arena.call(&"_spawn_creature", zone, level, float(f.sanity_a), center - half, center + half, null, _seed_type(f.a))
		_arena.call(&"_spawn_creature", zone, level, float(f.sanity_b), center + half, center - half, null, _seed_type(f.b))
		var zone_id: StringName = _arena.call(&"_zone_id", zone)
		var label := "Ronda %d zona %s: %s(cordura %.0f%%) vs %s(cordura %.0f%%) N%d" % [_fight_index, zone_id,
				f.a, float(f.sanity_a) * 100.0, f.b, float(f.sanity_b) * 100.0, level]
		_active.append({zone_id = zone_id, label = label, over = false})
		events.append("===== %s =====" % label)
	_fight_started = World.now()
	_fight_over = false

## Un loco solo en el centro contra `cuerdos` (lista de tipos) en circulo a `distance` m, todos mirandolo.
func _spawn_group(zone: Area3D, center: Vector3, f: Dictionary) -> void:
	var level := int(f.get("level", 1))
	var radius := float(f.get("distance", 7.0))
	_arena.call(&"_spawn_creature", zone, level, 0.0, center, center + Vector3.FORWARD, null, _seed_type(f.loco))
	var cuerdos: Array = f.cuerdos
	for i in cuerdos.size():
		var angle := TAU * float(i) / float(cuerdos.size())
		var at := center + Vector3(cos(angle), 0.0, sin(angle)) * radius
		_arena.call(&"_spawn_creature", zone, int(f.get("cuerdo_level", level)), 1.0, at, center, null, _seed_type(cuerdos[i]))
	var zone_id: StringName = _arena.call(&"_zone_id", zone)
	var label := "Ronda %d zona %s: LOCO %s N%d vs %d cuerdos [%s] N%d" % [_fight_index, zone_id, f.loco, level,
			cuerdos.size(), ", ".join(cuerdos), int(f.get("cuerdo_level", level))]
	var armor := {loco = 0.0, cuerdos = []}
	for e in _zone_bodies(zone_id):
		if e.is_dead():
			continue
		if e.creature.madness() >= 0.99:
			armor.loco = e._armor_points
		else:
			armor.cuerdos.append(e._armor_points)
	_active.append({zone_id = zone_id, label = label, over = false, group = true, spec = f, armor = armor})
	events.append("===== %s =====" % label)

func _seed_type(type_name: String) -> Dictionary:
	if type_name.ends_with("+intermedia"):
		# La arena no las ofrece: solo las siembra la sonda.
		for row: FusionSynergy in _arena.get(&"_population").tuning.fusion_synergies:
			if row.stats != null and not row.hybrid and row.result.resource_path.contains(type_name.get_slice("+", 0)):
				return {bodies = [row.result], synergy = row}
	var select: OptionButton = _arena.get(&"_seed_type_select")
	var types: Array = _arena.get(&"_seed_types")
	for i in select.item_count:
		if select.get_item_text(i) == type_name:
			return types[i]
	return {}

## Sin los que estan por liberarse: al limpiar la zona siguen en el grupo hasta fin de frame, y la
## pelea siguiente se anotaba la armadura de los cuerpos viejos.
func _zone_bodies(zone_id: StringName) -> Array:
	var out := []
	for e in get_tree().get_nodes_in_group(&"enemy"):
		if e is GroundedEnemy and not e.is_queued_for_deletion() and not String(e.name).ends_with("_old") \
				and e.creature != null and e.creature.zone_id == zone_id:
			out.append(e)
	return out

func _process(delta: float) -> void:
	if _flow:
		_fps_min = minf(_fps_min, Engine.get_frames_per_second())
		_gap_max = maxf(_gap_max, delta)
		if World.now() >= _next_heartbeat:
			_next_heartbeat = World.now() + HEARTBEAT_EVERY
			_write_heartbeat()
		_tick_flow()
		return
	if _fight_over:
		return
	var elapsed := World.now() - _fight_started
	if elapsed < 1.0:
		return
	var pending := 0
	for fight: Dictionary in _active:
		if fight.over:
			continue
		var alive := 0
		var locos := 0
		var cuerdos := 0
		for e in _zone_bodies(fight.zone_id):
			if not e.is_dead():
				alive += 1
				if e.creature.madness() >= 0.99:
					locos += 1
				else:
					cuerdos += 1
		if fight.get("group", false) and (locos == 0 or cuerdos == 0):
			_end_zone(fight, "%s a los %.1f s" % ["MUERE EL LOCO" if locos == 0 else "EL LOCO MATA A TODOS", elapsed])
		elif not fight.get("group", false) and alive < 2:
			_end_zone(fight, "muerte a los %.1f s" % elapsed)
		elif elapsed > timeout:
			_end_zone(fight, "TIMEOUT %.0f s sin muerte" % timeout)
		else:
			pending += 1
	if pending == 0:
		_fight_over = true
		get_tree().create_timer(1.0).timeout.connect(_next_fight)

func _end_zone(fight: Dictionary, why: String) -> void:
	fight.over = true
	var hp := []
	for e in _zone_bodies(fight.zone_id):
		if e.is_dead():
			continue
		hp.append("%s vida %.0f/%.0f" % [_name_of(e), e.health.current, e.health.max_health])
	_fight_results.append("%s -> %s; quedan: %s" % [fight.label, why, ", ".join(hp)])
	if fight.has("spec"):
		_fight_data.append(_fight_record(fight, why))
	events.append("===== fin zona %s: %s =====" % [fight.zone_id, why])

## Fila de datos de un combate de grupo para la formula: quien gano, cuanto tardo y como quedaron.
var _fight_data: Array = []

func _fight_record(fight: Dictionary, why: String) -> Dictionary:
	var spec: Dictionary = fight.spec
	var loco_hp := 0.0
	var loco_max := 0.0
	var survivors := []
	for e in _zone_bodies(fight.zone_id):
		if e.is_dead():
			continue
		if e.creature.madness() >= 0.99:
			loco_hp = e.health.current
			loco_max = e.health.max_health
		else:
			survivors.append({type = _type_of(e), hp = e.health.current, max = e.health.max_health})
	var outcome := "timeout"
	if why.begins_with("MUERE EL LOCO"):
		outcome = "cuerdos"
	elif why.begins_with("EL LOCO MATA"):
		outcome = "loco"
	elif why.begins_with("FUSION"):
		outcome = "fusion"
	return {loco = spec.loco, cuerdos = spec.cuerdos, level = int(spec.get("level", 1)),
			cuerdo_level = int(spec.get("cuerdo_level", spec.get("level", 1))), outcome = outcome,
			time = snappedf(World.now() - float(fight.get("started", _fight_started)), 0.1), loco_hp = loco_hp,
			loco_max = loco_max, survivors = survivors, armor = fight.armor, damage = fight.get("damage", {})}

func _write_report(path := "") -> void:
	var file := FileAccess.open(path if path != "" else out_path, FileAccess.WRITE)
	if file == null:
		return
	# Los eventos de una corrida larga pesan cientos de MB: solo los ultimos.
	var tail := events.slice(maxi(0, events.size() - max_saved_events))
	file.store_string(JSON.stringify({data = _fight_data, fusions = _fusions, results = _fight_results, stats = stats, events = tail}, "  "))
	file.close()

func report(max_events := 400) -> Dictionary:
	var tail := events.slice(maxi(0, events.size() - max_events))
	return {stats = stats, events = tail, total_events = events.size()}

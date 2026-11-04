class_name AIDebugLabel extends Label3D
## Etiqueta de depuracion sobre un enemigo (ver boveda: Escena Prueba IA): que estado tiene su IA,
## que ve, que intent emitio, si tiene turno de ataque y por que decidio lo que decidio.
##
## Solo LEE al enemigo. El porque (`ai_reason`) y la hoja que corrio (`ai_active_task`) los expone
## la IA por duck typing; mientras no existan, la etiqueta muestra el resto.

## Altura de la etiqueta sobre el origen del enemigo, en metros.
const HEIGHT := 2.6
const STATE_COLORS := {
	GroundedEnemy.AIState.IDLE: Color(0.75, 0.75, 0.75),
	GroundedEnemy.AIState.ROAM: Color(0.75, 0.75, 0.75),
	GroundedEnemy.AIState.ACTIVITY: Color(0.75, 0.75, 0.75),
	GroundedEnemy.AIState.GUARD: Color(0.6, 0.8, 1.0),
	GroundedEnemy.AIState.ALERT: Color(1.0, 0.65, 0.2),
	GroundedEnemy.AIState.CHASE: Color(1.0, 0.65, 0.2),
	GroundedEnemy.AIState.SEARCH: Color(1.0, 0.95, 0.3),
	GroundedEnemy.AIState.ATTACK_MELEE: Color(1.0, 0.3, 0.3),
	GroundedEnemy.AIState.ATTACK_RANGED: Color(1.0, 0.3, 0.3),
	GroundedEnemy.AIState.ATTACK_GROUP: Color(1.0, 0.3, 0.3),
	GroundedEnemy.AIState.EVADE: Color(0.3, 1.0, 1.0),
	GroundedEnemy.AIState.SPACING: Color(0.55, 0.75, 0.75),
	GroundedEnemy.AIState.DEFEND: Color(0.3, 1.0, 1.0),
	GroundedEnemy.AIState.CALL_HELP: Color(0.8, 0.5, 1.0),
	GroundedEnemy.AIState.FLEE: Color(0.8, 0.5, 1.0),
	GroundedEnemy.AIState.HIDE: Color(0.8, 0.5, 1.0),
}

var _enemy: GroundedEnemy
var _title := ""

## `title` es el nombre corto que se muestra (el mismo que usa el log de la arena).
func setup(enemy: GroundedEnemy, title: String) -> void:
	_enemy = enemy
	_title = title
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true
	fixed_size = false
	pixel_size = 0.006
	font_size = 32
	outline_size = 10
	outline_modulate = Color(0, 0, 0, 0.85)
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	position = Vector3(0, HEIGHT, 0)

func get_title() -> String:
	return _title

## Nombre corto de otro nodo: el de su etiqueta si tiene una, si no su nombre de nodo.
static func title_of(node: Node) -> String:
	for child in node.get_children():
		if child is AIDebugLabel:
			return (child as AIDebugLabel).get_title()
	return "Player" if node.is_in_group("player") else String(node.name)

func _process(_delta: float) -> void:
	if not is_instance_valid(_enemy):
		return
	var state := _enemy.ai_state
	modulate = STATE_COLORS.get(state, Color.WHITE)
	text = "\n".join(_lines(state))

func _lines(state: int) -> PackedStringArray:
	var lines := PackedStringArray()
	lines.append("%s · %s" % [_title, String(EnemyBase.Hostility.keys()[_enemy.hostility]).to_lower()])
	var creature_line := _creature_line()
	if not creature_line.is_empty():
		lines.append(creature_line)
	var state_line := String(GroundedEnemy.AIState.keys()[state])
	var task := String(_enemy.get("ai_active_task")) if "ai_active_task" in _enemy else ""
	if not task.is_empty():
		state_line += "  ← " + task
	lines.append(state_line)

	var bb := _enemy.blackboard
	var sight := "ve" if bb.perception_can_see_target else ("recuerda" if bb.perception_target != null else "sin target")
	if bb.perception_is_alerted:
		sight += " · alerta"
	if bb.perception_is_searching:
		sight += " · busca"
	# En el ecosistema el target puede ser otro enemigo: decir a quien.
	if is_instance_valid(bb.perception_target) and not bb.perception_target.is_in_group("player"):
		sight += " · objetivo " + title_of(bb.perception_target)
	var intent := String(EnemyAIBlackboard.IntentKind.keys()[bb.navigation_intent_kind])
	lines.append("%s · intent %s" % [sight, intent])

	# Lectura del target: campos del blackboard que pueden no existir todavia (duck typing). Si el
	# target es otro enemigo se leen los foe_* (los player_* quedan en 0).
	var reads_foe := is_instance_valid(bb.perception_target) \
			and not bb.perception_target.is_in_group("player") and "foe_attack_rate" in bb
	var prefix := "foe_" if reads_foe else "player_"
	if "player_attack_rate" in bb:
		var read := PackedStringArray()
		if bb.get(prefix + "gesture_running"):
			read.append("lo ve atacar")
		if bb.get(prefix + "recovering"):
			read.append("CASTIGO")
		read.append("%.1f atq/s" % float(bb.get(prefix + "attack_rate")))
		read.append("ritmo x%.2f" % float(bb.get("combat_pace_scale")))
		if "combat_next_attack_in" in bb:
			var next_in := float(bb.get("combat_next_attack_in"))
			read.append("listo" if next_in <= 0.0 else "ataca en %.1f s" % next_in)
		lines.append(" · ".join(read))

	var status := PackedStringArray()
	if _enemy.uses_attack_director:
		if AttackDirector.holds_token(_enemy):
			status.append("token")
		elif AttackDirector.is_waiting(_enemy):
			status.append("espera turno")
	if _enemy.has_method(&"is_defending") and _enemy.call(&"is_defending"):
		status.append("GUARDIA")
	if _enemy.is_stunned():
		status.append("stun")
	if _enemy.health != null:
		status.append("vida %d/%d" % [roundi(_enemy.health.current), roundi(_enemy.health.max_health)])
	lines.append(" · ".join(status))

	var reason := String(_enemy.get("ai_reason")) if "ai_reason" in _enemy else ""
	if not reason.is_empty():
		lines.append(reason)
	return lines

## "N2 · cordura 60% · S/E/V 0.3/0.8/0.5 · lider: veloz#3" desde `enemy.creature` (ficha del
## ecosistema, duck typing); "" si no es una criatura. Sin ficha pero con la meta `eco_level` (la
## arena sembro sin EcosystemPopulation) muestra solo nivel y cordura.
func _creature_line() -> String:
	var creature: Object = _enemy.get("creature") as Object if "creature" in _enemy else null
	if creature == null:
		if not _enemy.has_meta(&"eco_level"):
			return ""
		var meta_sanity := float(_enemy.get_meta(&"eco_sanity", 1.0))
		return "N%d · %s (sin poblacion)" % [int(_enemy.get_meta(&"eco_level")),
				"LOCO" if meta_sanity <= 0.0 else "cordura %d%%" % roundi(meta_sanity * 100.0)]
	var insane := creature.has_method(&"is_insane") and bool(creature.call(&"is_insane"))
	var line := "N%d · %s · muertes %d · S/E/V %.1f/%.1f/%.1f" % [int(creature.get("level")),
			"LOCO" if insane else "cordura %d%%" % roundi(float(creature.get("sanity")) * 100.0),
			int(creature.get("deaths")),
			float(creature.get("sympathy")), float(creature.get("energy")), float(creature.get("courage"))]
	# Locura 0-1: da armadura y quita esquive.
	if creature.has_method(&"madness"):
		line += " · locura %d%%" % roundi(float(creature.call(&"madness")) * 100.0)
	var leader: Variant = _enemy.get("ai_leader") if "ai_leader" in _enemy else null
	# Primero si sigue vivo: `is` sobre un lider ya liberado (murio o se fusiono) tira error.
	if is_instance_valid(leader) and leader is Node:
		line += " · lider: " + title_of(leader as Node)
	return line

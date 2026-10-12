@tool
extends McpTestSuite

## Cada test arma su propio director con un tuning propio: el autoload del juego no se toca.
func _director(melee := 1, ranged := 1) -> Node:
	var director: Node = track(load("res://autoload/attack_director.gd").new())
	var tuning := AttackDirectorTuning.new()
	tuning.melee_tokens = melee
	tuning.ranged_tokens = ranged
	tuning.ranged_gap = 0.0
	tuning.quiet_after_target_hit = 0.6
	director.tuning = tuning
	return director

func suite_name() -> String:
	return "attack_director"

func test_melee_pool_limits_attackers_per_target() -> void:
	var director := _director(1)
	var target: Node = track(Node.new())
	var a: Node = track(Node.new())
	var b: Node = track(Node.new())
	assert_true(director.request(a, &"melee", target), "el primero toma el unico token")
	assert_false(director.request(b, &"melee", target), "el segundo espera turno")
	assert_true(director.is_waiting(b), "el que espera queda en la fila (y abre su ring)")
	assert_true(director.request(a, &"melee", target), "repedir teniendolo no gasta otro token")
	director.release(a)
	assert_true(director.request(b, &"melee", target), "al soltarlo, entra el que esperaba")

func test_pools_are_per_kind_and_per_target() -> void:
	var director := _director(1, 1)
	var player: Node = track(Node.new())
	var other_target: Node = track(Node.new())
	var swordsman: Node = track(Node.new())
	var shooter: Node = track(Node.new())
	var brawler: Node = track(Node.new())
	assert_true(director.request(swordsman, &"melee", player))
	assert_true(director.request(shooter, &"ranged", player), "un tirador no compite con el melee")
	assert_true(director.request(brawler, &"melee", other_target), "otro target, otro pool")

## Turno por antiguedad: el que llego despues no se cuela por estar antes en el arbol de escena.
func test_waiting_line_is_served_in_order() -> void:
	var director := _director(1)
	var target: Node = track(Node.new())
	var holder: Node = track(Node.new())
	var first: Node = track(Node.new())
	var second: Node = track(Node.new())
	assert_true(director.request(holder, &"melee", target))
	assert_false(director.request(first, &"melee", target))
	assert_false(director.request(second, &"melee", target))
	director.release(holder)
	# Los dos pidieron casi en el mismo instante: se fija a mano quien llego antes para que el test
	# no dependa de la resolucion del reloj. `second` es el de antes a proposito, contra el orden de
	# pedido, asi el test falla si el director atendiera por orden de llamada.
	var key: String = director.call("_pool_key", &"melee", target)
	director._waiters[key][second.get_instance_id()] = World.now() - 1.0
	assert_false(director.request(first, &"melee", target), "no se cuela delante de la fila")
	assert_true(director.request(second, &"melee", target), "entra el que mas espero")

func test_target_damage_opens_a_quiet_window() -> void:
	var director := _director(2)
	var target: Node = track(Node.new())
	var a: Node = track(Node.new())
	director.call("_on_target_damaged", 10.0, target.get_instance_id())
	assert_false(director.request(a, &"melee", target), "recien golpeado, nadie arranca un ataque nuevo")

func test_disabled_director_grants_everything() -> void:
	var director := _director(1)
	director.tuning.enabled = false
	var target: Node = track(Node.new())
	assert_true(director.request(track(Node.new()), &"melee", target))
	assert_true(director.request(track(Node.new()), &"melee", target))

## El gate y las sueltas viven en GroundedEnemy y se cruzan por llamadas que el parser no vigila:
## si se cae un eslabon, el token no se suelta y el pool queda tapado en silencio.
func test_grounded_enemy_claims_and_releases_tokens() -> void:
	var enemy := FileAccess.get_file_as_string("res://enemies/grounded_enemy.gd")
	assert_contains(enemy, "_claim_attack_token(selected, target)", "gate antes de lanzar el ataque")
	assert_contains(enemy, "_claim_attack_token(approach, target)", "gate antes de entrar a buscarlo")
	assert_contains(enemy, "stun_started.connect(_release_attack_token.unbind(1))")
	assert_contains(enemy, "health.died.connect(_release_attack_token)")
	assert_contains(FileAccess.get_file_as_string("res://project.godot"),
			"AttackDirector=\"*res://autoload/attack_director.gd\"")

@tool
extends McpTestSuite

func suite_name() -> String:
	return "enemy_attack_distance"

func test_base_enemy_has_close_and_lunge_bands() -> void:
	var option := load("res://data/enemies/attacks/melee_lunge_option.tres") \
			as EnemyMeleeAttackOption
	assert_false(option.contains_distance(1.0), "1 m pertenece al combo cercano")
	assert_false(option.contains_distance(2.0), "2 m conserva el hueco de acercamiento")
	assert_true(option.contains_distance(4.0), "el lunge debe cubrir 4 m")
	assert_false(option.contains_distance(8.0), "el lunge no debe arrancar a 8 m")
	var base_scene := FileAccess.get_file_as_string("res://enemies/grounded_enemy.tscn")
	assert_contains(base_scene, "melee_lunge_option.tres")
	assert_contains(base_scene, "attack_options =")

## El enemigo NO espera su ventana pegado al target: la espera en el ring
## (`attack_range * melee_ring_fraction`). Si la banda del lunge cubre ese ring, el lunge pasa a
## ser el unico gesto legal justo donde el enemigo pasa el tiempo, y el combo cercano DEJA DE
## SALIR — no por un error de codigo, sino porque nunca vuelve a estar a distancia de combo.
## Paso exactamente eso con la banda 2.2-5.5 contra un ring de 2.7.
func test_lunge_band_starts_beyond_the_melee_ring() -> void:
	var enemy: GroundedEnemy = track(load("res://enemies/grounded_enemy.gd").new())
	var melee: MeleeAttack = track(load("res://enemies/attacks/melee_attack.gd").new())
	var ring: float = melee.attack_range * enemy.melee_ring_fraction
	var option := load("res://data/enemies/attacks/melee_lunge_option.tres") \
			as EnemyMeleeAttackOption
	assert_gt(option.min_distance, ring,
			"el lunge tapa el ring: el enemigo nunca vuelve a entrar a distancia de combo")

func test_lunge_data_has_telegraph_and_committed_travel() -> void:
	var option := load("res://data/enemies/attacks/melee_lunge_option.tres") \
			as EnemyMeleeAttackOption
	assert_true(option != null)
	assert_gt(option.windup, 0.0)
	assert_gt(option.lunge_max_distance, 0.0)
	assert_gt(option.lunge_duration, 0.0)
	assert_true(option.sequence != null and option.sequence.steps.size() == 1)
	assert_eq(option.sequence.steps[0].choreography, &"lunge")

func test_hybrid_overlaps_lunge_and_projectile_only_at_mid_range() -> void:
	var hybrid_scene := FileAccess.get_file_as_string("res://enemies/hybrid_enemy.tscn")
	assert_contains(hybrid_scene, "min_attack_range = 4.0")
	var option := load("res://data/enemies/attacks/melee_lunge_option.tres") \
			as EnemyMeleeAttackOption
	assert_true(option.contains_distance(4.5), "4.5 m solapa lunge y proyectil")
	assert_false(option.contains_distance(8.0), "a 8 m solo queda el proyectil")

func test_ranged_only_retreats_to_its_firing_ring() -> void:
	var ranged_scene := FileAccess.get_file_as_string("res://enemies/ranged_dead.tscn")
	assert_contains(ranged_scene, "min_attack_range = 4.0")
	assert_contains(ranged_scene, "enabled_kinds = 2", "el prefab debe seguir siendo solo-ranged")
	var enemy_script := FileAccess.get_file_as_string("res://enemies/grounded_enemy.gd")
	assert_contains(enemy_script, "is_melee or _is_ranged_only()")
	assert_contains(enemy_script, "return AIState.ATTACK_RANGED")

## Las tres piezas del lunge se conectan por duck typing (`_owner.has_method`), asi que un eslabon
## faltante NO es error de parseo: el gesto corre sin moverse y pega en el aire, en silencio. Los
## tres asserts son los tres eslabones — el que arranca, el que lo tickea y el que lo ejecuta.
func test_lunge_pipeline_is_wired_end_to_end() -> void:
	var enemy := FileAccess.get_file_as_string("res://enemies/grounded_enemy.gd")
	assert_contains(enemy, "func begin_attack_lunge",
			"MeleeAttack se lo pide al dueno, no a GroundLocomotion")
	assert_contains(enemy, "locomotion.tick_attack_lunge(delta)",
			"sin el tick el lunge arranca y nadie lo mueve")
	assert_contains(FileAccess.get_file_as_string("res://enemies/ground_locomotion.gd"),
			"func begin_attack_lunge")

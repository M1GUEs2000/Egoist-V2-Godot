extends RefCounted
## Ejecutar por MCP game_eval con el juego completo abierto:
## return load("res://tools/check_player_hit_verbs.gd").new().run(get_tree().get_first_node_in_group("player"))
## Vigila el contrato de los verbos que un enemigo le hace al Player (duck typing: si el verbo falta
## o cambia de firma, el enemigo corre en silencio y no pasa nada): barra de escape, launch_up y
## pull_toward. Solo mira estado, no avanza fisica.

func run(player: Player) -> Dictionary:
	var failures: Array[String] = []
	for verb in ["launch_up", "pull_toward", "push"]:
		if not player.has_method(verb):
			failures.append("El Player no tiene el verbo %s." % verb)
	player.escape.reset()
	player.stun.cancel()
	player.pusher.release()

	# Barra de escape: llenarla libera y da i-frames; durante ellos nada entra.
	if player.escape.add_fill(player.tuning.escape_max_fill * 0.5):
		failures.append("La barra se lleno con la mitad del maximo.")
	if not player.escape.add_fill(player.tuning.escape_max_fill):
		failures.append("La barra no se lleno al pasar el maximo.")
	if not player.escape.is_invulnerable() or player.can_receive_hit():
		failures.append("Llena la barra no hay i-frames.")
	player.launch_up(Vector3(3.0, 10.0, 0.0))
	if player.is_stunned():
		failures.append("launch_up entro durante los i-frames del escape.")
	player.escape.reset()

	# launch_up: stunea en el aire con la vertical pedida.
	player.launch_up(Vector3(3.0, 10.0, 0.0))
	if not player.is_stunned():
		failures.append("launch_up no deja stuneado al player.")
	if not is_equal_approx(player.vertical_velocity, 10.0) or not player.is_airborne():
		failures.append("launch_up no lo lleva al aire con la vertical pedida.")
	player.stun.cancel()

	# pull_toward: arranca el tiron GRABBED (solo saltar o dashear lo suelta).
	player.pull_toward(player.global_position + Vector3(8.0, 0.0, 0.0), 30.0)
	if not player.pusher.is_grab_pull():
		failures.append("pull_toward no arranca el tiron.")
	player.pusher.release()
	if player.pusher.is_grab_pull():
		failures.append("El tiron no se suelta con release().")

	player.escape.reset()
	player.stun.cancel()
	player.set_momentum(Vector3.ZERO)
	player.vertical_velocity = 0.0
	return {"passed": failures.is_empty(), "failures": failures}

extends SceneTree
## Check enfocado: el sweet spot NO se queda pegado del gesto anterior.
##
## `WeaponBase.sweet_spot` es un flag de gesto, pero solo lo ESCRIBE `arm_sweet_spot`, que corre unicamente
## al soltar un cargado. O sea que nada lo apaga por su cuenta: un sweet spot acertado se quedaba
## prendido y convertia en potenciados a todos los golpes siguientes —mas push, VFX de golpe caro, y
## cada uno puntuando en el escalon SWEET_SPOT del Meter Boost, el mas alto que hay— hasta que otro
## cargado saliera fuera de la ventana.
##
## Es el peor tipo de bug para este proyecto: no tira un solo error, y al mirarlo jugando parece un
## problema de tuning ("el VFX potenciado sale siempre") en vez de un flag que sobrevivio a su gesto.
##
##   godot --headless --path . --script res://tools/check_sweet_spot_reset.gd
##
## Se verifica sobre el TEXTO de player_combat.gd porque el cableado es el contrato: reproducirlo en
## vivo necesitaria un Player entero con su buffer de input, y lo que se rompe no es el calculo sino
## el punto donde se llama.

const COMBAT := "res://player/player_combat.gd"
const WEAPON := "res://combat/weapons/weapon_base.gd"
## La baseline de todo gesto nuevo: donde se devuelve el tipo de ataque a NORMAL hay que apagar
## tambien el sweet spot. Son la misma decision ("este gesto arranca limpio") y tenerlas separadas es
## exactamente lo que dejo el flag pegado.
const BASELINE := "_attack_kind = AttackKind.NORMAL"
const CLEAR := "clear_sweet_spot()"
## Cuantas lineas despues de la baseline se acepta el reset. Corto a proposito: tienen que leerse
## juntas para que el proximo que agregue un camino de gesto vea las dos.
const WINDOW := 3

var _failures: PackedStringArray = []

func _init() -> void:
	_check_weapon_api()
	_check_every_baseline_clears()

	if _failures.is_empty():
		print("CHECK sweet_spot_reset=OK")
		quit(0)
		return
	for failure in _failures:
		printerr("CHECK sweet_spot_reset=FAIL %s" % failure)
	quit(1)

func _check_weapon_api() -> void:
	var source := FileAccess.get_file_as_string(WEAPON)
	if source.is_empty():
		_failures.append("no se pudo leer %s." % WEAPON)
		return
	if not source.contains("func clear_sweet_spot()"):
		_failures.append("WeaponBase perdio `clear_sweet_spot()`: nada apaga el flag entre gestos.")

## El invariante, y no una lista de funciones: cualquier camino NUEVO que arranque un gesto va a
## resetear el tipo de ataque —eso ya se hace siempre— y ahi va a quedar cubierto solo.
func _check_every_baseline_clears() -> void:
	var source := FileAccess.get_file_as_string(COMBAT)
	if source.is_empty():
		_failures.append("no se pudo leer %s." % COMBAT)
		return
	var lines := source.split("\n")
	var baselines := 0
	for index in lines.size():
		if not lines[index].contains(BASELINE):
			continue
		baselines += 1
		var found := false
		for look_ahead in range(index + 1, mini(index + 1 + WINDOW, lines.size())):
			if lines[look_ahead].contains(CLEAR):
				found = true
				break
		if not found:
			_failures.append("player_combat.gd:%d arranca un gesto (%s) sin apagar el sweet spot del anterior: agregar `weapon.%s` debajo."
					% [index + 1, BASELINE, CLEAR])
	# Si la baseline desaparece o se renombra, este check dejaria de mirar nada y diria OK.
	if baselines == 0:
		_failures.append("no se encontro ningun `%s` en player_combat.gd: si se renombro la baseline, actualizar este check —si no, no queda nada vigilando el reset."
				% BASELINE)


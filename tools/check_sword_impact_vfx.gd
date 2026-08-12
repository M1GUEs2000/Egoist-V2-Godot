extends SceneTree
## Verificacion enfocada del impacto de la Espada: nace de la HOJA, no del centro del enemigo.
##
## Lo que se rompe en silencio aca es la ORIENTACION y el ORIGEN. Si el efecto sale sin encarar la
## tangente del swing se ve de frente y deja de leer como corte; si sale del centro del hurtbox
## aparece flotando dentro del enemigo. Ninguna de las dos cosas falla: se confunden con "hay que
## tunear el shader". Por eso se prueba el cableado, no los numeros.
##
##   & $GODOT --headless --path . --script res://tools/check_sword_impact_vfx.gd

const IMPACT_SCENE := "res://visual/vfx_sword_impact.tscn"
const SWORD_TUNING := "res://data/weapons/sword/sword_tuning.tres"

var _failures: PackedStringArray = []

func _initialize() -> void:
	_run()

## Corrutina por lo mismo que check_sword_trail: add_child dentro de _initialize todavia no dispara
## el _ready, y ademas look_at necesita al nodo dentro del arbol.
func _run() -> void:
	await process_frame
	_check_tuning_wiring()
	_check_wave_wiring()
	_check_contract()
	_check_empowered_look()
	_check_aim()
	_check_enemy_origin()
	if _failures.is_empty():
		print("CHECK sword_impact_vfx=OK")
	else:
		for failure in _failures:
			printerr("CHECK sword_impact_vfx=FAIL %s" % failure)
	quit(0 if _failures.is_empty() else 1)

## Estatico sobre el texto del .tres a proposito: cargar SwordTuning arrastra la onda de corte, que
## es un Projectile y necesita el autoload WorldManager — que no existe corriendo con --script.
func _check_tuning_wiring() -> void:
	var source := FileAccess.get_file_as_string(SWORD_TUNING)
	if source.is_empty():
		_fail("no se pudo leer %s." % SWORD_TUNING)
		return
	if not source.contains(IMPACT_SCENE):
		_fail("sword_tuning.tres no referencia %s: la Espada golpearia sin impacto." % IMPACT_SCENE)
	elif not source.contains("hit_vfx_scene = ExtResource"):
		_fail("sword_tuning.tres tiene el impacto declarado pero no asignado a hit_vfx_scene.")

## La onda de corte del tap X remata con el MISMO tajo que la hoja: es el mismo corte, solo que sale
## volando. Se verifica igual por texto (el .tscn declara un Projectile, que arrastra WorldManager).
const SLASH_WAVE := "res://visual/vfx_sword_slash.tscn"

func _check_wave_wiring() -> void:
	var source := FileAccess.get_file_as_string(SLASH_WAVE)
	if source.is_empty():
		_fail("no se pudo leer %s." % SLASH_WAVE)
		return
	if not source.contains("hit_vfx_scene = ExtResource"):
		_fail("la onda de corte (%s) no tiene hit_vfx_scene: atraviesa enemigos sin dejar marca."
				% SLASH_WAVE)
	elif not source.contains(IMPACT_SCENE):
		_fail("la onda de corte remata con otro efecto y no con %s." % IMPACT_SCENE)

## El contrato de VfxInjector es duck typing: si se cae una de las tres piezas nada avisa, el efecto
## simplemente no arranca o no se libera nunca.
func _check_contract() -> void:
	var packed := load(IMPACT_SCENE) as PackedScene
	if packed == null:
		_fail("no se pudo cargar %s." % IMPACT_SCENE)
		return
	var vfx := packed.instantiate()
	if not ("one_shot" in vfx) or not vfx.has_method("play") or not vfx.has_signal("finished"):
		_fail("el impacto no cumple el contrato VfxInjector (one_shot / play() / finished).")
	if not (vfx is Node3D):
		_fail("el impacto no es Node3D: VfxInjector no puede ubicarlo ni orientarlo.")
	# Las tres capas del efecto; sin la del tajo esto deja de ser un corte.
	for layer: String in ["Slash", "Flash", "Sparks"]:
		if vfx.get_node_or_null(layer) == null:
			_fail("al impacto le falta la capa `%s`." % layer)
	vfx.free()

## El escalon visual del golpe potenciado (RT / cargado / sweet spot) viaja por `apply_look`, que es
## DUCK TYPING: escribe cada color solo si el efecto expone esa propiedad, y si no la expone no dice
## nada. O sea que renombrar `fringe_color` en VfxSwordImpact no rompe nada visible en el codigo — el
## impacto potenciado sale con el filo rojo y la panza en el tomate de siempre, a dos temperaturas, y
## eso se confunde con "hay que tunear el color". Lo mismo si se pierde `brightness`.
##
## Por eso se prueba el resultado y no la existencia: se tinta de verdad y se lee lo que quedo.
func _check_empowered_look() -> void:
	var parent := Node3D.new()
	root.add_child(parent)
	var packed := load(IMPACT_SCENE) as PackedScene
	if packed == null:
		parent.free()
		return
	var core := Color(1.0, 0.42, 0.13)
	var fringe := Color(1.0, 0.11, 0.06)
	VfxInjector.spawn_impact(packed, parent, Vector3.ZERO, 1.0, true, core, fringe, 1.35)
	var vfx := parent.get_child(parent.get_child_count() - 1)
	if vfx == null:
		_fail("spawn_impact no instancio el efecto al tintarlo.")
		parent.free()
		return
	for prop: String in ["tint_color", "fringe_color", "brightness"]:
		if not (prop in vfx):
			_fail("el impacto no expone `%s`: apply_look no puede pintar el golpe potenciado y lo deja igual que un tap." % prop)
	if ("tint_color" in vfx) and not (vfx.get("tint_color") as Color).is_equal_approx(core):
		_fail("apply_look no pinto el NUCLEO del tajo (quedo %s, se pedia %s)."
				% [vfx.get("tint_color"), core])
	# La mitad que se pierde en silencio: sin esto el filo va rojo y la panza queda tomate.
	if ("fringe_color" in vfx) and not (vfx.get("fringe_color") as Color).is_equal_approx(fringe):
		_fail("apply_look no pinto la PANZA del tajo (quedo %s, se pedia %s): el golpe potenciado saldria a dos temperaturas."
				% [vfx.get("fringe_color"), fringe])
	if ("brightness" in vfx) and not is_equal_approx(float(vfx.get("brightness")), 1.35):
		_fail("apply_look no aplico el brillo del golpe potenciado (quedo %s)." % vfx.get("brightness"))
	parent.free()
	_check_empowered_length()

## El golpe potenciado se alarga, NO se agranda. `slash_width` es el eje del LARGO del tajo (la Y del
## nodo escala `across`, y `p.y` es el largo — ver vfx_slash_impact.gdshader), asi que estirar por ahi
## deja el grosor del filo intacto. La alternativa obvia —subir `scale` del efecto— es uniforme:
## engorda el filo junto con el largo y el corte pasa a leerse como una mancha.
##
## Se prueba porque es duck typing otra vez: si `slash_width` se renombra, el estiron simplemente no
## ocurre y el golpe caro sale del mismo largo que un tap, sin que nada falle.
func _check_empowered_length() -> void:
	var parent := Node3D.new()
	root.add_child(parent)
	var packed := load(IMPACT_SCENE) as PackedScene
	if packed == null:
		parent.free()
		return
	var plain := packed.instantiate()
	if not ("slash_width" in plain):
		_fail("el impacto no expone `slash_width`: el golpe potenciado no se puede alargar y sale igual que un tap.")
		plain.free()
		parent.free()
		return
	var base := float(plain.get("slash_width"))
	plain.free()

	VfxInjector.spawn_impact(packed, parent, Vector3.ZERO, 1.0, false, Color.WHITE, Color.WHITE,
			1.0, Vector3.ZERO, 1.0, 2.0)
	var vfx := parent.get_child(parent.get_child_count() - 1) as Node3D
	if vfx == null:
		_fail("spawn_impact no instancio el efecto al alargarlo.")
		parent.free()
		return
	if not is_equal_approx(float(vfx.get("slash_width")), base * 2.0):
		_fail("`length_scale` no alargo el tajo (slash_width quedo %s, se esperaba %s)."
				% [vfx.get("slash_width"), base * 2.0])
	# La otra mitad del contrato: alargar no puede tocar la escala del nodo, que es la que engorda.
	if not vfx.scale.is_equal_approx(Vector3.ONE):
		_fail("`length_scale` toco la escala del nodo (%s): eso engorda el grosor del filo, que es lo que hay que conservar."
				% vfx.scale)
	parent.free()

## El caso que importa es el golpe VERTICAL: ahi la tangente es casi Y y un look_at con up = UP se
## queda sin base. Si eso pasara, el tajo del launcher saldria con la rotacion del frame anterior.
func _check_aim() -> void:
	var parent := Node3D.new()
	root.add_child(parent)
	var packed := load(IMPACT_SCENE) as PackedScene
	if packed == null:
		parent.free()
		return
	var at := Vector3(1.0, 2.0, 3.0)
	for aim: Vector3 in [Vector3.UP, Vector3(0.6, 0.1, -0.8).normalized()]:
		VfxInjector.spawn_impact(packed, parent, at, 1.4, false, Color.WHITE, Color.WHITE, 1.0, aim)
		var vfx := parent.get_child(parent.get_child_count() - 1) as Node3D
		if vfx == null:
			_fail("spawn_impact no instancio el efecto.")
			break
		if not vfx.global_position.is_equal_approx(at):
			_fail("spawn_impact no ubico el efecto en el punto pedido.")
		var forward := -vfx.global_transform.basis.z.normalized()
		if forward.dot(aim) < 0.99:
			_fail("spawn_impact no encaro la tangente %s (su -Z quedo en %s)." % [aim, forward])
		# La escala va despues del look_at justamente porque look_at reconstruye la basis; si se
		# invirtiera el orden el hit_vfx_scale del arma no haria nada.
		if not is_equal_approx(vfx.scale.x, 1.4):
			_fail("spawn_impact perdio la escala al orientar (quedo %s, se pedia 1.4)." % vfx.scale.x)
	parent.free()

## El impacto cuelga del ENEMIGO y su posicion sale de la caja de las MESHES visibles
## (WeaponBase._hit_vfx_bounds), no del hurtbox. Un enemigo cuyo visual deje de ser MeshInstance3D
## —o quede oculto— pierde la caja sin que nada falle: el efecto se cae al centro del hurtbox, que
## en un enemigo alto es la cintura, y eso se confunde con "hay que tunear la posicion".
const ENEMY_SCENE := "res://enemies/grounded_enemy.tscn"

func _check_enemy_origin() -> void:
	var packed := load(ENEMY_SCENE) as PackedScene
	if packed == null:
		_fail("no se pudo cargar %s." % ENEMY_SCENE)
		return
	var enemy := packed.instantiate() as Node3D
	if enemy == null:
		_fail("%s no instancia un Node3D." % ENEMY_SCENE)
		return
	root.add_child(enemy)
	var visible_meshes := 0
	for node: Node in enemy.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh != null and mesh_node.is_visible_in_tree():
			visible_meshes += 1
	if visible_meshes == 0:
		_fail("%s no tiene ninguna MeshInstance3D visible: el impacto no puede leer donde esta el "
				% ENEMY_SCENE + "cuerpo y cae al centro del hurtbox.")
	enemy.free()

func _fail(message: String) -> void:
	_failures.append(message)

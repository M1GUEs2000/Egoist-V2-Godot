extends SceneTree
## Verificacion enfocada de la estela de la Espada (visual/sword_trail.gd).
##
## Lo que se rompe en silencio aca no es un numero de tuning sino el CABLEADO: los dos markers salen
## por NodePath, y un rename o un reparent en sword.tscn los deja sin resolver sin que nada falle —
## la estela simplemente no aparece, y eso se confunde con "hay que tunear el gradiente". Este check
## instancia la espada REAL y comprueba que la tira se genera de verdad.
##
##   & $GODOT --headless --path . --script res://tools/check_sword_trail.gd

const SWORD_SCENE := "res://combat/weapons/sword/sword.tscn"

var _failures: PackedStringArray = []

func _initialize() -> void:
	_run()

## Corrutina y no _initialize directo: add_child dentro de _initialize todavia no dispara el _ready
## del nodo, asi que sin esperar un frame el trail llegaria a las comprobaciones sin su ImmediateMesh
## ni sus markers resueltos, y el check estaria midiendo su propio arranque a medias.
func _run() -> void:
	var trail := _instantiate_trail()
	await process_frame
	if trail != null:
		_check_markers(trail)
		_check_geometry(trail)
		_check_color(trail)
		# La espada se instancio a mano, asi que se libera a mano. Los 2 ObjectDB leaks que igual
		# reporta el motor al salir NO son de aca: el check_attack_data que ya existia los reporta
		# iguales sin instanciar ninguna escena (vienen del helper del plugin MCP).
		trail.get_parent().free()

	# Fuera del if: no necesita la escena instanciada, y si la espada no carga esta es justamente la
	# parte que todavia puede decir algo util.
	_check_routes()

	if _failures.is_empty():
		print("CHECK sword_trail=OK")
	else:
		for failure in _failures:
			printerr("CHECK sword_trail=FAIL %s" % failure)
	quit(0 if _failures.is_empty() else 1)

func _instantiate_trail() -> SwordTrail:
	var packed := load(SWORD_SCENE) as PackedScene
	if packed == null:
		_fail("no se pudo cargar %s" % SWORD_SCENE)
		return null
	var sword := packed.instantiate()
	# El _ready del trail resuelve los markers, asi que la instancia tiene que entrar al arbol.
	root.add_child(sword)
	var trail := sword.get_node_or_null("Trail") as SwordTrail
	if trail == null:
		_fail("sword.tscn no tiene un nodo `Trail` con el script SwordTrail. " \
				+ "WeaponBase lo busca por ese nombre exacto y sin el no hay estela.")
		return null
	if trail.tuning == null:
		_fail("el nodo Trail no tiene SwordTrailTuning asignado.")
		return null
	return trail

## Los NodePath son el punto fragil: resuelven o no resuelven, y no resolver es silencioso.
func _check_markers(trail: SwordTrail) -> void:
	for path: NodePath in [trail.base_marker, trail.tip_marker]:
		if path.is_empty():
			_fail("el Trail tiene un marker sin asignar.")
		elif trail.get_node_or_null(path) as Node3D == null:
			_fail("el marker `%s` no resuelve a un Node3D desde el Trail." % path)

## La prueba real: mover la hoja y ver que salen vertices. Se mueve el Pivot a mano porque en
## headless no hay animacion — lo que se valida es el muestreo, no el clip.
func _check_geometry(trail: SwordTrail) -> void:
	var pivot := trail.get_node_or_null("../Hand/Pivot") as Node3D
	if pivot == null:
		_fail("no se encontro Hand/Pivot para simular el swing.")
		return

	trail.emit()
	# Tres muestras separadas de sobra: por encima de min_sample_distance y por debajo de
	# max_segment_length, o sea el caso normal de un swing.
	for i in 3:
		pivot.position.x += 0.2
		trail._process(0.016)
	var mesh := trail.mesh as ImmediateMesh
	if mesh == null or mesh.get_surface_count() == 0:
		_fail("tras tres muestras el ImmediateMesh sigue vacio: la estela no genera geometria.")

	# Un salto mayor a max_segment_length (el X cargado que atraviesa al enemigo) tiene que CORTAR la
	# estela, no tender una banda recta de varios metros.
	pivot.position.x += trail.tuning.max_segment_length + 1.0
	trail._process(0.016)
	if (trail.mesh as ImmediateMesh).get_surface_count() != 0:
		_fail("un salto mayor a max_segment_length no corto la estela.")

	# Apagada, la cola tiene que morir sola al pasar el lifetime en vez de quedar colgada para siempre.
	trail.stop()
	trail._process(trail.tuning.lifetime + 0.1)
	trail._process(0.016)
	if (trail.mesh as ImmediateMesh).get_surface_count() != 0:
		_fail("la cola no se desvanecio al pasar el lifetime con la estela apagada.")

## El color tiene dos formas de romperse sin que nada falle, y las dos se confunden con "hay que
## tunear": el gradiente vuelto al default de Godot (negro -> blanco, o sea la estela invisible en la
## hoja y encendida en la cola, que es al reves de lo que tiene que ser) y el tinte que no llega al
## shader. Lo segundo apagaria la lectura de "este golpe costo barra".
func _check_color(trail: SwordTrail) -> void:
	var tuning := trail.tuning as SwordTrailTuning
	if tuning == null:
		_fail("el Trail no tiene un SwordTrailTuning: sin meter_tint no hay rojo de barra.")
		return
	if tuning.gradient == null:
		_fail("el tuning no tiene gradiente: la estela no se apaga hacia la cola.")
	else:
		# Se compara la muestra recien salida de la hoja contra la cola: la cabeza tiene que ser la
		# parte encendida. El default de Godot va justo al reves.
		var head := tuning.gradient.sample(0.0)
		var tail := tuning.gradient.sample(1.0)
		if head.a * head.v <= tail.a * tail.v:
			_fail("el gradiente no se apaga hacia la cola (cabeza <= cola): " \
					+ "es el default negro->blanco de Godot, la estela se ve al reves.")

	# El tinte va al shader por set_tint; si el material no lo expone, el rojo de barra no se ve.
	trail.set_meter(true)
	var paid: Variant = _material_tint(trail)
	trail.set_meter(false)
	var free_swing: Variant = _material_tint(trail)
	if paid == null or free_swing == null:
		_fail("el material de la estela no expone el parametro `tint`.")
	elif paid == free_swing:
		_fail("set_meter no cambia el color: un golpe con barra se ve igual que uno gratis.")
	elif free_swing != tuning.tint or paid != tuning.meter_tint:
		_fail("set_meter no usa los colores del tuning (tint / meter_tint).")

func _material_tint(trail: SwordTrail) -> Variant:
	var material := trail._material as ShaderMaterial
	if material == null:
		return null
	return material.get_shader_parameter(&"tint")

## El arco es del GESTO, no del hitbox: la hoja hace el mismo swing salga el dano de la hoja, del
## hitbox vertical del launcher o del hitbox propio del dash cargado. Enganchar la estela a UNA sola
## de esas ventanas es lo que dejo al X cargado, al Y cargado terrestre y al tap atras + Y sin arco
## durante toda su vida — y no fallaba nada, simplemente no se veia.
##
## Por eso el check es ESTATICO sobre el texto: las tres ventanas son corrutinas que dependen de
## input y de una animacion, o sea imposibles de disparar headless, pero la regla que hay que
## sostener es simple y se lee sola — una funcion que abre un hitbox tiene que prender la estela.
const TRAIL_ROUTE_SOURCES := [
	"res://combat/weapons/weapon_base.gd",
	"res://combat/weapons/sword/sword.gd",
]

func _check_routes() -> void:
	for path: String in TRAIL_ROUTE_SOURCES:
		var source := FileAccess.get_file_as_string(path)
		if source.is_empty():
			_fail("no se pudo leer %s para revisar las rutas de la estela." % path)
			continue
		for function: String in _functions_without_trail(source):
			_fail("%s: `%s` abre un hitbox pero no llama emit_trail(): " % [path, function] \
					+ "ese gesto sale sin estela. Ver la nota Trail de la boveda.")

## Nombre de cada funcion que abre un hitbox sin prender la estela. Se corta por `\nfunc ` y no por
## indentacion porque en GDScript el cuerpo de una funcion es todo lo que va hasta la siguiente:
## alcanza para esto y no hace falta parsear nada.
##
## El veredicto se saca del MISMO trozo que se troceo, sin volver a buscar la funcion por nombre: al
## buscarla de nuevo, `run_vertical_window` encontraba primero a `run_vertical_window_from_profile`
## —es prefijo suyo— y revisaba el cuerpo equivocado.
func _functions_without_trail(source: String) -> PackedStringArray:
	var names: PackedStringArray = []
	# CRLF normalizado primero: un archivo con finales mixtos deja funciones sin cortar, y entonces
	# un cuerpo se traga al siguiente y hereda un begin_swing que no es suyo.
	var blocks := source.replace("\r\n", "\n").split("\nfunc ")
	# El primer trozo es lo que va ANTES de la primera func (exports, consts): no es un cuerpo.
	for i in range(1, blocks.size()):
		var block: String = blocks[i]
		if _has_code(block, ".begin_swing(") and not _has_code(block, "emit_trail("):
			names.append(block.get_slice("(", 0))
	return names

## Busca `needle` ignorando los comentarios, y hace falta en los DOS lados de la regla:
##  - La doc de `run_combo_chain` explica como funciona `Hitbox.begin_swing` sin abrir ninguno, y
##    contarla la delataba como un gesto sin estela (falso positivo).
##  - Comentar un `emit_trail()` para apagar la estela seguia contando como que estaba llamado, o
##    sea que el check daba OK con el bug puesto (falso negativo, que es el que importa).
func _has_code(block: String, needle: String) -> bool:
	for line: String in block.split("\n"):
		var code := line.strip_edges()
		if not code.begins_with("#") and code.contains(needle):
			return true
	return false

func _fail(message: String) -> void:
	_failures.append(message)

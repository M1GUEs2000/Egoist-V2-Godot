extends SceneTree
## Check enfocado: el estallido de choque (VfxClash) que usan el parry y el push.
##
## Verifica el contrato que NO falla en voz alta: si una capa se queda sin material, sin textura o
## sin curvas, el efecto igual "funciona" — simplemente sale un cuadrado vacio o una capa muerta, y
## eso solo se nota jugando. Lo mismo con el cableado: un tuning que perdio el `parry_vfx_scene` no
## tira ningun error, sencillamente no dibuja nada al parriar.
##
##   godot --headless --path . --script res://tools/check_clash_vfx.gd
##
## OJO CON EL RUIDO: `--script` no registra autoloads, asi que al leer los .tres Godot puede escupir
## errores de identificadores (WorldManager y compania) al compilar scripts vecinos. Son del entorno,
## no del contrato — el veredicto es la ultima linea (OK / los FAIL).

const CLASH := "res://visual/vfx_clash.tscn"
## El estallido de ACTIVACION del sweet spot: la misma familia (mismo script, mismo shader) pero
## mas grande y con lineas mas finas. Ver la seccion de VfxSweetSpotActivate en la boveda.
const SWEET := "res://visual/vfx_sweetspot_activate.tscn"
## Los dos tunings que declaran el efecto, y los dos campos que tienen que apuntarlo.
const TUNINGS := {
	"espada": "res://data/weapons/sword/sword_tuning.tres",
	"mazo": "res://data/weapons/maze/mace_tuning.tres",
}
const VFX_FIELDS := ["parry_vfx_scene", "push_vfx_scene"]
## Debajo de esto el detalle fino del estallido no llega a ocupar pixeles en pantalla.
const MIN_READABLE_SCALE := 0.9
## El de sweet spot tiene el aro AUN mas fino, asi que su piso es mas alto.
const MIN_READABLE_SCALE_SWEET := 1.0
## Grosor maximo del aro del sweet spot, en METROS (thickness * lado del quad / 2). Es el knob que
## sostiene todo el efecto: el aro tiene que medir lo mismo que el del choque —~0.024 m— sobre un
## quad casi tres veces mas grande. Subir `ring_thickness` "para que se vea" lo convierte otra vez
## en el clash escalado, que es exactamente lo que este efecto existe para no ser.
const MAX_SWEET_RING_METERS := 0.03
## Y al reves: si el quad no es mas grande que el del choque, no hay efecto nuevo — hay un clash con
## el aro adelgazado.
const MIN_SWEET_QUAD := 3.0

var _failures: Array[String] = []

func _init() -> void:
	_check_scene(CLASH)
	_check_scene(SWEET)
	_check_sweet_proportions()
	_check_tunings()

	if _failures.is_empty():
		print("OK: las capas de VfxClash y VfxSweetSpotActivate estan completas, el sweet spot conserva su aro fino sobre un quad grande, y parry+push+sweet spot los declaran en las dos armas con el push naciendo en el contacto.")
		quit(0)
		return
	for failure in _failures:
		push_error(failure)
	quit(1)

## La escena: raiz VfxClash, las capas con su material completo, y sin emisor de motas.
func _check_scene(path: String) -> void:
	var root := _instantiate(path)
	if root == null:
		return

	var who := path.get_file()

	# El contrato de VfxInjector es duck typing: si alguna de las tres piezas se cae, el injector no
	# se queja — deja el efecto colgado hasta el timeout de 2s en vez de liberarlo al terminar.
	for member in ["one_shot", "duration", "tint_color", "brightness"]:
		if not (member in root):
			_failures.append("%s no expone `%s` (lo necesitan VfxInjector/apply_look)" % [who, member])
	if not root.has_method("play"):
		_failures.append("%s no expone play()" % who)
	if not root.has_signal("finished"):
		_failures.append("%s no emite `finished`; VfxInjector no podria liberarlo" % who)

	var layers := 0
	for child: Node in root.get_children():
		if not child.name.begins_with("Layer"):
			continue
		layers += 1
		_check_layer(who, child)
	# No se fija un numero: cuantas capas lleva el estallido es decision de arte y se cambia
	# duplicando un nodo. Lo que si es un error es quedarse sin ninguna — ahi el efecto son solo las
	# motas y nadie se entera hasta jugarlo.
	if layers == 0:
		_failures.append("%s no tiene ninguna capa `Layer*`: el estallido no dibujaria nada" % who)

	# El estallido NO lleva particulas a proposito (ver el encabezado de vfx_clash.gd): el emisor de
	# motas era la unica capa que quedaba en aditivo y contra el gris claro del mundo reventaba a
	# blanco tapando el aro. Si alguien lo repone, tiene que ir en mezcla como el resto.
	if root.get_node_or_null("Sparks") != null:
		_failures.append("%s volvio a tener `Sparks`: se saco porque en aditivo tapaba el aro; si vuelve, que sea en blend_mix" % who)
	root.free()

## Lo que hace al estallido de sweet spot OTRO efecto y no el choque escalado: un quad grande con el
## aro igual de fino EN METROS. Las dos mitades tienen que valer a la vez —un quad grande con el aro
## proporcional es el clash agrandado, y un aro fino sobre el quad chico es el clash adelgazado—, y
## ninguna de las dos falla en voz alta: el efecto sale igual, solo que deja de leerse como algo
## nuevo. Ver la nota de VFX en la boveda.
func _check_sweet_proportions() -> void:
	var root := _instantiate(SWEET)
	if root == null:
		return
	var rings := 0
	for child: Node in root.get_children():
		var mesh := child as MeshInstance3D
		if mesh == null:
			continue
		var mat := mesh.material_override as ShaderMaterial
		var quad := mesh.mesh as QuadMesh
		if mat == null or quad == null or mat.get_shader_parameter("ring_mode") != true:
			continue
		rings += 1
		var thickness := float(mat.get_shader_parameter("ring_thickness"))
		# El radio va de 0 al borde del quad, o sea que 1.0 de `ring_thickness` son medio lado.
		var meters := thickness * quad.size.x * 0.5
		if meters > MAX_SWEET_RING_METERS:
			_failures.append("%s: el aro mide %.4f m de grosor (max %s); asi de gordo vuelve a leerse como el VfxClash escalado"
					% [child.name, meters, MAX_SWEET_RING_METERS])
		if quad.size.x < MIN_SWEET_QUAD:
			_failures.append("%s: su quad es %s (min %s); sin ser mas grande que el del choque no hay estallido nuevo, hay un clash con el aro flaco"
					% [child.name, quad.size.x, MIN_SWEET_QUAD])
	if rings < 2:
		_failures.append("%s tiene %d aro(s): hacen falta DOS frentes escalonados para que lea como onda que se propaga y no como un sello"
				% [SWEET.get_file(), rings])
	root.free()

## Carga e instancia una escena de la familia, o anota el fallo y devuelve null.
func _instantiate(path: String) -> Node:
	var packed := load(path) as PackedScene
	if packed == null:
		_failures.append("no se pudo cargar %s" % path)
		return null
	var root := packed.instantiate()
	if root == null:
		_failures.append("%s no instancia" % path)
		return null
	# Las dos escenas comparten script: el de sweet spot reusa vfx_clash.gd tal cual, igual que
	# VfxArmImpact reusa el del tajo de la Espada.
	if not (root is VfxClash):
		_failures.append("la raiz de %s no es VfxClash (es %s)" % [path, root.get_class()])
		root.free()
		return null
	return root

## Una capa sirve solo si tiene mesh, ShaderMaterial y —dentro de el— textura y las dos curvas.
## Una curva faltante devuelve 0 al muestrear: la capa nace invisible y no avisa.
func _check_layer(who: String, node: Node) -> void:
	var mesh := node as MeshInstance3D
	if mesh == null:
		_failures.append("%s: la capa %s no es MeshInstance3D" % [who, node.name])
		return
	if mesh.mesh == null:
		_failures.append("%s: la capa %s no tiene mesh" % [who, node.name])
	var mat := mesh.material_override as ShaderMaterial
	if mat == null:
		_failures.append("%s: la capa %s no tiene ShaderMaterial en material_override" % [who, node.name])
		return
	# resource_local_to_scene: sin esto todas las instancias del efecto comparten material y el
	# `progress` de un choque pisa el de los otros que esten vivos al mismo tiempo.
	if not mat.resource_local_to_scene:
		_failures.append("%s: el material de %s no es local a la escena: dos choques simultaneos se pisarian el progress" % [who, node.name])
	# Las curvas las necesitan todas: una curva faltante muestrea 0 y la capa nace invisible.
	for param in ["scale_curve", "alpha_curve"]:
		if mat.get_shader_parameter(param) == null:
			_failures.append("%s: la capa %s no tiene `%s`" % [who, node.name, param])
	# La textura solo la necesitan las capas de forma: el aro es SDF procedural y no muestrea nada,
	# asi que exigirsela lo daria por roto estando bien.
	var is_ring: bool = mat.get_shader_parameter("ring_mode") == true
	if not is_ring and mat.get_shader_parameter("layer_tex") == null:
		_failures.append("%s: la capa %s no tiene `layer_tex`" % [who, node.name])

## Las dos armas tienen que declarar el efecto en los dos campos. Un campo vacio = evento sin VFX.
func _check_tunings() -> void:
	for weapon: String in TUNINGS:
		var path: String = TUNINGS[weapon]
		var tuning := load(path) as Resource
		if tuning == null:
			_failures.append("no se pudo cargar el tuning del %s (%s)" % [weapon, path])
			continue
		for field: String in VFX_FIELDS:
			var scene := tuning.get(field) as PackedScene
			if scene == null:
				_failures.append("%s: `%s` esta vacio" % [weapon, field])
			elif scene.resource_path != CLASH:
				_failures.append("%s: `%s` apunta a %s, no a %s"
						% [weapon, field, scene.resource_path, CLASH])
		# El estallido de sweet spot es de otra escena: la ventana acertada no es un choque.
		var sweet := tuning.get("sweet_spot_vfx_scene") as PackedScene
		if sweet == null:
			_failures.append("%s: `sweet_spot_vfx_scene` esta vacio; el sweet spot saldria sin estallido"
					% weapon)
		elif sweet.resource_path != SWEET:
			_failures.append("%s: `sweet_spot_vfx_scene` apunta a %s, no a %s"
					% [weapon, sweet.resource_path, SWEET])
		var sweet_scale := float(tuning.get("sweet_spot_vfx_scale"))
		if sweet_scale < MIN_READABLE_SCALE_SWEET:
			_failures.append("%s: `sweet_spot_vfx_scale` es %s; abajo de %s sus aros —mas finos que los del choque— caen por debajo del pixel"
					% [weapon, sweet_scale, MIN_READABLE_SCALE_SWEET])
		# El push tiene que nacer DONDE EL ARMA AGARRO al enemigo, que es de donde arranca el arco.
		# Con el inset alto se hunde hasta el centro del cuerpo y deja de marcar el punto de partida:
		# se ve como si el estallido acompanara al enemigo en vez de quedarse en la puerta por la que
		# salio. No falla en voz alta — el efecto igual sale, solo que en el lugar equivocado.
		var push_inset := float(tuning.get("push_vfx_inset"))
		if push_inset > 0.35:
			_failures.append("%s: `push_vfx_inset` es %s; tan hundido el estallido nace en el centro del cuerpo y no donde arranco el empujon"
					% [weapon, push_inset])
		# El estallido esta hecho de lineas FINAS (el aro tiene 0.03 de grosor sobre un quad de 1.6).
		# Achicarlo las manda abajo del pixel: el aro y las puntas dejan de dibujarse y lo unico que
		# queda es el centro, o sea una bola sin forma. No es un error que se vea en el codigo — el
		# efecto "funciona", solo que no se puede leer.
		for field: String in ["push_vfx_scale", "parry_vfx_scale"]:
			var scale := float(tuning.get(field))
			if scale < MIN_READABLE_SCALE:
				_failures.append("%s: `%s` es %s; abajo de %s el aro y las puntas caen por debajo del pixel y el efecto se ve como una bola"
						% [weapon, field, scale, MIN_READABLE_SCALE])

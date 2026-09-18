@tool
extends McpTestSuite
## Vigila que el campo de stylized_scene_3 siga sembrado con las cinco plantas anime y que ninguna
## se salga de su rango de altura (ver RANGOS).
##
## Las mallas las genera tools/bake_anime_trees.gd; esto solo comprueba el resultado.

## El alto FINAL que se le pide a cada sembrador, ya con su escala aplicada.
##
## Los cuatro arboles caen en el 8-25 m pedido. El arbusto no: es maleza del suelo y va de 50 cm
## a 1 m, que es un orden de magnitud abajo. Estaba en 8.5 m -- se habia horneado con la misma
## regla que los arboles -- y en el campo se leia como un arbol chico, no como un arbusto.
## Margen al comparar contra RANGOS. El alto sale de un AABB calculado en float, asi que una malla
## horneada a 0.8 m mide 0.7999998 y por 2e-7 marcaria fuera de rango: seria un test que falla por
## la aritmetica y no por la planta.
const TOLERANCIA: float = 0.01

const RANGOS: Dictionary = {
	"ArbolesCopaAncha": Vector2(8.0, 25.0),
	"ArbolesCopasSeparadas": Vector2(8.0, 25.0),
	"ArbolesConifera": Vector2(8.0, 25.0),
	"ArbolesInclinado": Vector2(8.0, 25.0),
	"ArbolesArbusto": Vector2(0.5, 1.0),
}

func suite_name() -> String:
	return "arboles_anime"

## Valida el .tscn TAL COMO ESTA EN DISCO, sin pasar por la pestaña que el editor tiene abierta:
## esa copia en memoria es justamente la que no ve los cambios recien escritos.
func test_la_escena_3_carga_con_los_cinco_sembradores() -> void:
	var packed: PackedScene = ResourceLoader.load(
		"res://world/stylized/stylized_scene_3.tscn", "PackedScene",
		ResourceLoader.CACHE_MODE_REPLACE_DEEP) as PackedScene
	assert_true(packed != null and packed.can_instantiate(), "la escena 3 no carga desde disco")

	var state: SceneState = packed.get_state()
	var encontrados: Dictionary = {}
	for i: int in range(state.get_node_count()):
		encontrados[state.get_node_name(i)] = true

	for nombre: String in ["ArbolesCopaAncha", "ArbolesCopasSeparadas", "ArbolesConifera",
			"ArbolesInclinado", "ArbolesArbusto"]:
		assert_true(encontrados.has(nombre), "falta el sembrador " + nombre)
	assert_false(encontrados.has("Arbustos"), "el sembrador viejo de arbustos sigue ahi")
	assert_false(encontrados.has("Arboles"), "el sembrador viejo de arboles sigue ahi")

	# Instanciar es lo unico que prueba que las mallas y materiales anime resuelven de verdad.
	var root: Node = packed.instantiate()
	var campo: Node = root.get_node("Campo")
	var total: int = 0
	for nombre: String in ["ArbolesCopaAncha", "ArbolesCopasSeparadas", "ArbolesConifera",
			"ArbolesInclinado", "ArbolesArbusto"]:
		var sembrador: PlantasSembrador = campo.get_node(nombre) as PlantasSembrador
		assert_true(sembrador != null, nombre + " no es un PlantasSembrador")
		assert_true(sembrador.meshes.size() == 2 and sembrador.meshes[0] != null
				and sembrador.meshes[1] != null, nombre + ": mallas sin resolver")
		assert_true(sembrador.materials.size() == 2 and sembrador.materials[0] != null
				and sembrador.materials[1] != null, nombre + ": materiales sin resolver")
		# El alto que se ve en el campo es el de la malla POR la escala que le tira el sembrador, no
		# el de la malla sola: subir scale_range se saca del rango igual que rehornear mas grande.
		var alto: float = sembrador.meshes[0].get_aabb().merge(sembrador.meshes[1].get_aabb()).end.y
		var rango: Vector2 = RANGOS[nombre]
		assert_true(alto * sembrador.scale_range.x >= rango.x - TOLERANCIA,
				"%s: el mas chico mide %.2f m y el minimo es %.2f"
				% [nombre, alto * sembrador.scale_range.x, rango.x])
		assert_true(alto * sembrador.scale_range.y <= rango.y + TOLERANCIA,
				"%s: el mas grande mide %.2f m y el maximo es %.2f"
				% [nombre, alto * sembrador.scale_range.y, rango.y])
		total += sembrador.count
	root.free()
	print("SEMBRADORES OK: %d plantas anime en el campo" % total)

## Los LODs se generan al hornear, pero lo que importa es que sobrevivan al .res: una malla que se
## guarda sin su cadena vuelve a dibujar todos los triangulos a cualquier distancia y el arreglo de
## rendimiento desaparece en silencio, sin un solo error.
func test_las_mallas_conservan_su_cadena_de_lods() -> void:
	for stem: String in ["copa_ancha", "copas_separadas", "conifera", "inclinado", "arbusto"]:
		for parte: String in ["trunk", "leaves"]:
			var ruta: String = "res://world/stylized_3/arboles_anime/%s_%s.res" % [stem, parte]
			var mesh: ArrayMesh = ResourceLoader.load(ruta, "ArrayMesh",
				ResourceLoader.CACHE_MODE_REPLACE) as ArrayMesh
			assert_true(mesh != null, "no carga " + ruta)
			var surface: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
			# RenderingServer devuelve los LODs como un Array plano [distancia, indices, ...].
			var lods: Array = surface.get("lods", [])
			assert_true(lods.size() > 0, "%s_%s se guardo sin LODs" % [stem, parte])

## El viento y el viraje de mundo, en los DIEZ materiales (cinco cortezas + cinco follajes).
##
## Lo que de verdad vigila es QUIEN se mueve: las hojas si, el tronco no. Y que `wind_height_ref`
## de las hojas sea el alto real del arbol, porque el shader pesa el desplazamiento contra ese
## numero: si queda muy por encima, el peso nunca llega a 1 y la copa se mueve apenas. Los dos son
## bugs que no tiran ningun error y que solo se ven en movimiento, o sea tarde.
func test_cada_arbol_sopla_con_su_propia_altura() -> void:
	const FORMAS: Array[String] = ["copa_ancha", "copas_separadas", "conifera", "arbusto",
		"inclinado"]
	for stem: String in FORMAS:
		var base: String = "res://world/stylized_3/arboles_anime/" + stem
		var corteza: ShaderMaterial = ResourceLoader.load(base + "_corteza.tres", "ShaderMaterial",
			ResourceLoader.CACHE_MODE_REPLACE) as ShaderMaterial
		var hojas: ShaderMaterial = ResourceLoader.load(base + "_hojas.tres", "ShaderMaterial",
			ResourceLoader.CACHE_MODE_REPLACE) as ShaderMaterial
		assert_true(corteza != null, stem + ": no carga la corteza")
		assert_true(hojas != null, stem + ": no cargan las hojas")
		if corteza == null or hojas == null:
			continue

		assert_true(hojas.get_shader_parameter(&"wind_noise") != null,
				stem + ": las hojas quedaron sin textura de viento y no se mueven")
		assert_gt(hojas.get_shader_parameter(&"wind_strength"), 0.0,
				stem + ": el viento de las hojas quedo apagado")
		# El TRONCO no se mueve, igual que tree_bark en el tutorial. Va como assert y no como
		# comentario porque el horneador le sigue escribiendo los seis uniforms de viento, asi que
		# alcanza con un ratio mal pasado para que el tronco vuelva a mecerse sin que nada avise.
		assert_eq(corteza.get_shader_parameter(&"wind_strength"), 0.0,
				stem + ": el tronco se mueve con el viento y no deberia")
		assert_eq(corteza.get_shader_parameter(&"wind_flutter"), 0.0,
				stem + ": el tronco tiene aleteo de hoja")

		var alto_hojas: float = hojas.get_shader_parameter(&"wind_height_ref")
		# Y esa altura tiene que ser la del arbol, no un numero cualquiera: si quedara muy por
		# encima, el peso nunca llega a 1 y el arbol entero se mueve apenas.
		var malla: ArrayMesh = ResourceLoader.load(base + "_leaves.res", "ArrayMesh",
			ResourceLoader.CACHE_MODE_REPLACE) as ArrayMesh
		assert_true(malla != null, stem + ": no carga el follaje")
		if malla != null:
			var top: float = malla.get_aabb().end.y
			assert_true(absf(alto_hojas - top) < 0.35 * top,
					"%s: wind_height_ref %.1f no se parece al alto real %.1f" % [stem, alto_hojas, top])

		# El viraje: sin un color muerto propio, la copa se queda verde mientras el campo que tiene
		# abajo ya cruzo, y el arbol se lee como un agujero en el mundo nuevo.
		for material: ShaderMaterial in [corteza, hojas]:
			assert_true(material.get_shader_parameter(&"dead_bottom_color") != null,
					stem + ": falta dead_bottom_color")
			assert_true(material.get_shader_parameter(&"dead_top_color") != null,
					stem + ": falta dead_top_color")

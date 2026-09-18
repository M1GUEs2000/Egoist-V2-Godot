@tool
extends McpTestSuite
## Genera las mallas, las recetas y los materiales de los arboles anime del campo de
## stylized_scene_3, y los deja en world/stylized_3/arboles_anime/.
##
## NO se corre solo: extiende McpTestSuite pero vive en tools/, fuera de res://tests/, asi que el
## runner no lo descubre. Para re-hornear (cambio una receta, una altura, un color) se copia a
## res://tests/ y se corre `test_run(suite="bake_anime_trees")`, y despues se saca de ahi.
##
## El rodeo existe porque esto tiene que correr DENTRO del editor: headless crashea con Terrain3D,
## que es como el resto de los generadores de tools/ se corren en otros proyectos.
##
## Es determinista -- cada receta lleva su `seed_value` -- asi que re-hornear con las mismas recetas
## reproduce exactamente las mismas mallas.

const DEST: String = "res://world/stylized_3/arboles_anime/"
const SHADER_PATH: String = "res://world/vegetation/anime_plant.gdshader"

## El shader se relee del DISCO, no con preload.
##
## preload sirve la copia que el editor tiene en cache, y esa copia solo se refresca cuando la
## ventana de Godot recupera el foco. Horneando contra ella, cada `set_shader_parameter` de un
## uniform agregado recien se descarta en silencio -- Godot ignora los parametros que el shader
## que tiene en mano no declara -- y los materiales salen sin la mitad de sus valores, sin un solo
## error. CACHE_MODE_REPLACE lo fuerza a recompilar desde el archivo.
static func _shader() -> Shader:
	return ResourceLoader.load(SHADER_PATH, "Shader", ResourceLoader.CACHE_MODE_REPLACE) as Shader

## Las cinco formas del enum de AnimePlantTuning, cada una a una altura del rango pedido (8-25 m).
##
## LOS COLORES DE HOJA SALEN DEL CESPED, no del showcase: cada forma toma una de las tres zonas de
## `cesped_campo.tres` -- `albedoN_dark` abajo y `albedoN` arriba, que es el mismo degrade que hace
## la brizna de raiz a punta. Un arbol con su propia paleta se leia como pegado encima del campo.
## Si se retocan las zonas del cesped en ControlsCombinado hay que volver a hornear para que sigan
## en juego: estos valores son una COPIA, no una referencia viva.
##
## `leaf_shape` es la palanca de costo mas grande que hay aca: 0 (puntiaguda) son 2 triangulos por
## hoja y 1 (redondeada) son 6. La conifera y el arbusto arrancaron en 1 y eran las dos formas mas
## caras del campo por lejos; a 0 cuestan un tercio y a la distancia de juego no se nota.
const RECIPES: Array[Dictionary] = [
	{
		"stem": "copa_ancha", "form": 0, "height": 22.0, "width": 19.0,
		"crown_count": 12, "crown_flatness": 1.0, "crown_start": 0.56,
		"trunk_width": 0.85, "lean": 0.15, "twist": 0.45,
		"density": 200, "leaf_size": 0.26, "leaf_shape": 0, "normal_blend": 0.63, "seed_value": 41,
		# Zona 1 del cesped.
		"leaf_bottom": Color(0.16831376, 0.43670589, 0.29568633),
		"leaf_top": Color(0.58558065, 0.80027628, 0.75153518),
		"shadow_color": Color(0.47, 0.66, 0.60),
		"highlight_color": Color(0.88, 0.95, 0.80),
		"transmission_color": Color(0.55, 1.1, 0.62),
		"transmission_strength": 1.0,
		"transmission_sharpness": 4.0, "transmission_height_bias": 0.5,
		# Zona MUERTA del cesped que le toca a esta forma, para que la copa cruce el frente
		# junto con el pasto que tiene abajo y no a un violeta propio.
		"dead_leaf_bottom": Color(0.012, 0.33, 0.315),
		"dead_leaf_top": Color(0.023529412, 0.6431373, 0.6117647),
		"dead_transmission_color": Color(0.25, 1.0, 0.92),
		"rango_alto": Vector2(8.0, 25.0),
		"light_threshold": 0.319, "light_softness": 0.344,
	},
	{
		"stem": "copas_separadas", "form": 1, "height": 15.0, "width": 12.5,
		"crown_count": 9, "crown_flatness": 0.7, "crown_start": 0.5,
		"trunk_width": 0.8, "lean": 0.4, "twist": 0.36,
		"density": 300, "leaf_size": 0.22, "leaf_shape": 0, "normal_blend": 0.3, "seed_value": 77,
		# Zona 2 del cesped.
		"leaf_bottom": Color(0.12054906, 0.43443137, 0.47992158),
		"leaf_top": Color(0.51764709, 0.78823531, 0.82745099),
		"shadow_color": Color(0.44, 0.63, 0.68),
		"highlight_color": Color(0.84, 0.97, 0.99),
		"transmission_color": Color(0.48, 1.02, 0.95),
		"transmission_strength": 0.95,
		"transmission_sharpness": 4.5, "transmission_height_bias": 0.5,
		# Zona MUERTA del cesped que le toca a esta forma, para que la copa cruce el frente
		# junto con el pasto que tiene abajo y no a un violeta propio.
		"dead_leaf_bottom": Color(0.055, 0.13, 0.185),
		"dead_leaf_top": Color(0.11372549, 0.25490198, 0.35686275),
		"dead_transmission_color": Color(0.45, 0.62, 1.0),
		"rango_alto": Vector2(8.0, 25.0),
		"light_threshold": 0.42, "light_softness": 0.27,
	},
	{
		"stem": "conifera", "form": 2, "height": 19.0, "width": 8.5,
		"crown_count": 18, "crown_flatness": 0.66, "crown_start": 0.26,
		"trunk_width": 0.9, "lean": 0.05, "twist": 0.12,
		"density": 170, "leaf_size": 0.26, "leaf_shape": 0, "normal_blend": 0.3, "seed_value": 133,
		# Zona 3 del cesped.
		"leaf_bottom": Color(0.10690196, 0.43443139, 0.4389804),
		"leaf_top": Color(0.50000697, 0.76355672, 0.79553592),
		"shadow_color": Color(0.43, 0.63, 0.66),
		"highlight_color": Color(0.80, 0.94, 0.95),
		"transmission_color": Color(0.5, 1.05, 0.82),
		"transmission_strength": 0.7,
		"transmission_sharpness": 6.0, "transmission_height_bias": 0.35,
		# Zona MUERTA del cesped que le toca a esta forma, para que la copa cruce el frente
		# junto con el pasto que tiene abajo y no a un violeta propio.
		"dead_leaf_bottom": Color(0.03, 0.225, 0.25),
		"dead_leaf_top": Color(0.0627451, 0.4392157, 0.4862745),
		"dead_transmission_color": Color(0.3, 0.95, 1.0),
		"rango_alto": Vector2(8.0, 25.0),
		"light_threshold": 0.42, "light_softness": 0.27,
	},
	{
		# Este NO es un arbol: es la maleza del suelo, 50 cm a 1 m ya con la escala del sembrador
		# encima. Por eso queda fuera del rango 8-25 que cumplen los otros cuatro.
		#
		# `width` baja en la MISMA proporcion que `height` (11.0 -> 1.05, igual que 8.5 -> 0.8): el
		# builder normaliza la planta a su bounding y recien despues la estira a estos dos numeros,
		# asi que cambiar uno solo no lo achica, lo deforma.
		#
		# `leaf_size` no se toca porque es RELATIVO a la planta: la hoja se achica sola de 22 cm a
		# 2 cm y la silueta queda igual. `density` si baja, porque 200 hojas eran para una masa de
		# 8 m: en una de 80 cm son mil triangulos escondidos dentro de si mismos.
		"stem": "arbusto", "form": 3, "height": 0.8, "width": 1.05,
		"crown_count": 10, "crown_flatness": 0.8, "crown_start": 0.16,
		"trunk_width": 0.5, "lean": 0.1, "twist": 0.25,
		"density": 90, "leaf_size": 0.22, "leaf_shape": 0, "normal_blend": 0.3, "seed_value": 205,
		# Zona 1 del cesped, como la copa ancha: es la maleza del mismo suelo.
		"leaf_bottom": Color(0.16831376, 0.43670589, 0.29568633),
		"leaf_top": Color(0.58558065, 0.80027628, 0.75153518),
		"shadow_color": Color(0.47, 0.66, 0.60),
		"highlight_color": Color(0.88, 0.95, 0.80),
		"transmission_color": Color(0.55, 1.1, 0.62),
		"transmission_strength": 0.8,
		"transmission_sharpness": 4.0, "transmission_height_bias": 0.3,
		# Zona MUERTA del cesped que le toca a esta forma, para que la copa cruce el frente
		# junto con el pasto que tiene abajo y no a un violeta propio.
		"dead_leaf_bottom": Color(0.012, 0.33, 0.315),
		"dead_leaf_top": Color(0.023529412, 0.6431373, 0.6117647),
		"dead_transmission_color": Color(0.25, 1.0, 0.92),
		"rango_alto": Vector2(0.6, 1.2),
		"light_threshold": 0.42, "light_softness": 0.27,
	},
	{
		"stem": "inclinado", "form": 4, "height": 13.0, "width": 11.0,
		"crown_count": 10, "crown_flatness": 0.85, "crown_start": 0.5,
		"trunk_width": 0.7, "lean": 0.9, "twist": 0.6,
		"density": 240, "leaf_size": 0.24, "leaf_shape": 0, "normal_blend": 0.45, "seed_value": 311,
		# Zona 2 del cesped, con el highlight calido propio: es lo unico que lo distingue de las
		# copas separadas, que salen de la misma zona.
		"leaf_bottom": Color(0.12054906, 0.43443137, 0.47992158),
		"leaf_top": Color(0.51764709, 0.78823531, 0.82745099),
		"shadow_color": Color(0.44, 0.63, 0.68),
		"highlight_color": Color(1.0, 0.96, 0.82),
		"transmission_color": Color(0.95, 0.95, 0.55),
		"transmission_strength": 1.1,
		"transmission_sharpness": 3.5, "transmission_height_bias": 0.55,
		# Zona MUERTA del cesped que le toca a esta forma, para que la copa cruce el frente
		# junto con el pasto que tiene abajo y no a un violeta propio.
		"dead_leaf_bottom": Color(0.055, 0.13, 0.185),
		"dead_leaf_top": Color(0.11372549, 0.25490198, 0.35686275),
		"dead_transmission_color": Color(0.75, 0.6, 1.0),
		"rango_alto": Vector2(8.0, 25.0),
		"light_threshold": 0.319, "light_softness": 0.344,
	},
]

## La corteza de todas las recetas del showcase traia los MISMOS dos colores, y su rampa es fija
## en anime_plant.gd (independiente del follaje). Igual se hornea UNA POR FORMA, por el viento:
## ver el comentario donde se arma.
##
## DESATURADOS al 55% contra su propia luma respecto del showcase: el marron saturado de origen
## competia con el follaje y con la tierra de los claros, que ya es el naranja del campo. Un tronco
## grisaceo deja que el color lo pongan las hojas.
## La corteza del otro mundo. Sale del violeta que ya usan los troncos del GridMap
## (0.085, 0.045, 0.11), aclarado para que conserve el degrade base-punta de la corteza anime.
const DEAD_BARK_BOTTOM: Color = Color(0.13, 0.1, 0.17)
const DEAD_BARK_TOP: Color = Color(0.19, 0.15, 0.24)

## Viento. Los tres primeros son los MISMOS numeros que tree_it_foliage y el cesped del campo:
## el ruido, su escala y su velocidad son lo que hace que todo lo que hay en pantalla sople a la
## vez. Cambiar uno solo aca desincroniza los arboles del pasto que tienen al lado, que es de las
## pocas cosas que el ojo agarra al instante.
const WIND_NOISE: String = "res://world/stylized_2/tutorial/Assets/Textures/noise.tres"
const WIND_SCALE: float = 0.025
const WIND_SPEED: float = 0.075
const WIND_DIRECTION: Vector3 = Vector3(0.965, 0.0, 0.665)
## Cuanto se corre la copa en la rafaga mas fuerte, COMO FRACCION DEL ALTO de la planta.
##
## Arranco siendo un valor absoluto en metros, que es lo razonable mientras todo mide entre 8 y
## 25 m. Dejo de serlo cuando el arbusto bajo a 80 cm: los mismos 0.55 m lo arrancaban de raiz.
## Proporcional, un arbol de 22 m se corre 77 cm y el arbusto 3 cm, y los dos se leen como el
## mismo viento.
const WIND_SWAY_RATIO: float = 0.035
const WIND_HEIGHT_CURVE: float = 1.8
## Cuanto se sacude cada hoja por su cuenta, tambien como fraccion del alto. Es chico a proposito:
## el aleteo no tiene que leerse como movimiento sino como que la copa no es una pieza solida.
const WIND_FLUTTER_RATIO: float = 0.004
## Velocidad del aleteo, dividida por la raiz del alto. Una hoja de arbusto vibra mas rapido que
## una de un arbol de 22 m, y con una sola velocidad para todos el arbusto se ve en camara lenta.
const WIND_FLUTTER_SPEED_REF: float = 6.0

const BARK_BOTTOM: Color = Color(0.449, 0.372, 0.321)
const BARK_TOP: Color = Color(0.549, 0.484, 0.410)

## Angulos del importador de Godot (Normal Merge 60 / Normal Split 25). Se usan los mismos para que
## estas mallas simplifiquen igual que cualquier .obj que entre por el pipeline normal.
const LOD_MERGE_ANGLE: float = 60.0
const LOD_SPLIT_ANGLE: float = 25.0

## Devuelve la malla con su cadena de LODs y cuanto decimo cada nivel.
##
## Las mallas del builder nunca pasan por el importador -- las arma AnimePlantBuilder en memoria --
## asi que nacen sin LOD: un arbol a 180 m dibujaba los mismos triangulos que uno a 5 m. ImporterMesh
## es la via para pedirle a Godot la misma simplificacion que aplica al importar un modelo.
##
## OJO con el follaje: son miles de hojas SUELTAS, islas desconectadas entre si. El simplificador no
## puede adelgazarlas como adelgaza una superficie continua, asi que lo que hace es borrar hojas
## enteras. Eso es aceptable a distancia (el arbol ralea) pero es la razon por la que este horneador
## reporta los indices de cada nivel: si el primer LOD ya se come casi todo, el follaje va a
## parpadear al cruzar el umbral y hay que subir `lod_bias` en el sembrador.
static func _con_lods(source: ArrayMesh) -> Dictionary:
	var importer: ImporterMesh = ImporterMesh.from_mesh(source)
	importer.generate_lods(LOD_MERGE_ANGLE, LOD_SPLIT_ANGLE, [])
	var niveles: Array[int] = []
	for i: int in range(importer.get_surface_lod_count(0)):
		niveles.append(importer.get_surface_lod_indices(0, i).size() / 3)
	return {"mesh": importer.get_mesh(), "niveles": niveles}

## Los seis uniforms de viento de un material, siempre juntos.
##
## Existe como funcion y no como seis lineas copiadas en dos lugares porque el tronco y sus hojas
## TIENEN que recibir exactamente los mismos valores: el shader calcula el desplazamiento con la
## fase del origen de la instancia, asi que con los seis iguales el arbol se mueve como una pieza,
## y con uno solo distinto la copa flota al lado del tronco.
## Los ratios entran por parametro porque LA CORTEZA VA EN CERO: el tronco no se mueve.
##
## Es lo mismo que hace el tutorial, donde tree_leaves tiene viento y tree_bark no tiene ninguno.
## Un tronco de 22 cm de diametro no se dobla de forma visible con una brisa, y cuando se movia se
## leia como si el arbol entero fuera de goma.
static func _soplar(material: ShaderMaterial, noise: Texture2D, height: float,
		sway_ratio: float, flutter_ratio: float) -> void:
	material.set_shader_parameter("wind_noise", noise)
	material.set_shader_parameter("wind_scale", WIND_SCALE)
	material.set_shader_parameter("wind_speed", WIND_SPEED)
	material.set_shader_parameter("wind_strength", height * sway_ratio)
	material.set_shader_parameter("wind_direction", WIND_DIRECTION)
	material.set_shader_parameter("wind_height_ref", height)
	material.set_shader_parameter("wind_height_curve", WIND_HEIGHT_CURVE)
	material.set_shader_parameter("wind_flutter", height * flutter_ratio)
	material.set_shader_parameter("wind_flutter_speed",
			WIND_FLUTTER_SPEED_REF / sqrt(maxf(height, 0.1)))

func suite_name() -> String:
	return "bake_anime_trees"

func test_hornear_arboles_anime() -> void:
	DirAccess.make_dir_recursive_absolute(DEST)
	var report: Dictionary = {}

	var uniformes: Dictionary = {}
	for u: Dictionary in ResourceLoader.load(SHADER_PATH, "Shader",
			ResourceLoader.CACHE_MODE_REPLACE).get_shader_uniform_list():
		uniformes[u["name"]] = true
	for esperado: String in ["transmission_color", "transmission_strength",
			"transmission_sharpness", "transmission_height_bias", "light_dither_pixel_size",
			"dead_bottom_color", "dead_top_color", "dead_transmission_color",
			"wind_noise", "wind_scale", "wind_speed", "wind_strength", "wind_direction",
			"wind_height_ref", "wind_height_curve", "wind_flutter", "wind_flutter_speed"]:
		assert_true(uniformes.has(esperado),
				"el shader recargado no declara '%s': los materiales saldrian sin el" % esperado)

	var shader: Shader = _shader()
	var wind_noise: Texture2D = load(WIND_NOISE) as Texture2D
	assert_true(wind_noise != null, "no carga la textura de viento en " + WIND_NOISE)

	for recipe: Dictionary in RECIPES:
		var stem: String = recipe["stem"]
		var tuning: AnimePlantTuning = AnimePlantTuning.new()
		for key: String in recipe:
			if key != "stem":
				tuning.set(key, recipe[key])
		assert_true(ResourceSaver.save(tuning, DEST + stem + ".tres") == OK,
				"no se pudo guardar la receta de " + stem)

		var built: Dictionary = AnimePlantBuilder.build(tuning)
		var trunk: ArrayMesh = built["trunk"] as ArrayMesh
		var leaves: ArrayMesh = built["leaves"] as ArrayMesh
		assert_true(trunk != null and trunk.get_surface_count() == 1, stem + " sin tronco")
		assert_true(leaves != null and leaves.get_surface_count() == 1, stem + " sin follaje")

		# La altura real de la malla es lo unico que prueba que la planta entra en el rango pedido:
		# el `height` de la receta es una intencion, el AABB es el resultado. El rango va POR RECETA
		# desde que el arbusto dejo de ser un arbol: los cuatro arboles caen entre 8 y 25 m y el
		# arbusto tiene el suyo, un orden de magnitud mas abajo.
		var top: float = trunk.get_aabb().merge(leaves.get_aabb()).end.y
		var rango: Vector2 = recipe["rango_alto"]
		assert_true(top >= rango.x and top <= rango.y,
				"%s mide %.2f m y tiene que caer entre %.2f y %.2f" % [stem, top, rango.x, rango.y])

		var trunk_lod: Dictionary = _con_lods(trunk)
		var leaves_lod: Dictionary = _con_lods(leaves)
		assert_true(not (trunk_lod["niveles"] as Array).is_empty(),
				stem + ": el tronco no genero ningun LOD")
		assert_true(not (leaves_lod["niveles"] as Array).is_empty(),
				stem + ": el follaje no genero ningun LOD")
		assert_true(ResourceSaver.save(trunk_lod["mesh"], DEST + stem + "_trunk.res",
				ResourceSaver.FLAG_COMPRESS) == OK, stem + ": no se guardo el tronco")
		assert_true(ResourceSaver.save(leaves_lod["mesh"], DEST + stem + "_leaves.res",
				ResourceSaver.FLAG_COMPRESS) == OK, stem + ": no se guardaron las hojas")

		var leaf_material: ShaderMaterial = ShaderMaterial.new()
		leaf_material.shader = shader
		leaf_material.set_shader_parameter("bottom_color", recipe["leaf_bottom"])
		leaf_material.set_shader_parameter("top_color", recipe["leaf_top"])
		leaf_material.set_shader_parameter("shadow_color", recipe["shadow_color"])
		leaf_material.set_shader_parameter("highlight_color", recipe["highlight_color"])
		leaf_material.set_shader_parameter("light_threshold", recipe["light_threshold"])
		leaf_material.set_shader_parameter("light_softness", recipe["light_softness"])
		# Solo las HOJAS transmiten: la corteza se queda con el default 0 del shader. Un tronco que
		# deja pasar la luz se ve como un tubo de plastico.
		leaf_material.set_shader_parameter("transmission_color", recipe["transmission_color"])
		leaf_material.set_shader_parameter("transmission_strength", recipe["transmission_strength"])
		leaf_material.set_shader_parameter("transmission_sharpness", recipe["transmission_sharpness"])
		leaf_material.set_shader_parameter("transmission_height_bias", recipe["transmission_height_bias"])
		leaf_material.set_shader_parameter("dead_bottom_color", recipe["dead_leaf_bottom"])
		leaf_material.set_shader_parameter("dead_top_color", recipe["dead_leaf_top"])
		leaf_material.set_shader_parameter("dead_transmission_color", recipe["dead_transmission_color"])
		_soplar(leaf_material, wind_noise, recipe["height"], WIND_SWAY_RATIO, WIND_FLUTTER_RATIO)
		assert_true(ResourceSaver.save(leaf_material, DEST + stem + "_hojas.tres") == OK,
				stem + ": no se guardo el material de hojas")

		# La corteza se hornea POR FORMA y ya no una sola para las cinco. El motivo es el viento:
		# `wind_height_ref` esta en metros de la malla, y un tronco que midiera su peso contra la
		# altura de otro arbol se doblaria distinto que las hojas que sostiene -- la copa se
		# despegaria del tronco. Comparten la referencia o no comparten nada.
		var bark: ShaderMaterial = ShaderMaterial.new()
		bark.shader = shader
		bark.set_shader_parameter("bottom_color", BARK_BOTTOM)
		bark.set_shader_parameter("top_color", BARK_TOP)
		bark.set_shader_parameter("dead_bottom_color", DEAD_BARK_BOTTOM)
		bark.set_shader_parameter("dead_top_color", DEAD_BARK_TOP)
		bark.set_shader_parameter("shadow_color", Color(0.24, 0.42, 0.38).linear_to_srgb())
		bark.set_shader_parameter("highlight_color", Color(1.0, 1.0, 0.86).linear_to_srgb())
		bark.set_shader_parameter("light_threshold", 0.475)
		bark.set_shader_parameter("light_softness", 0.325)
		# La corteza NO transmite y NO se mueve: se queda con los defaults en 0. Un tronco que deja
		# pasar la luz se ve como un tubo de plastico, y uno que se mece, como si fuera de goma.
		_soplar(bark, wind_noise, recipe["height"], 0.0, 0.0)
		assert_true(ResourceSaver.save(bark, DEST + stem + "_corteza.tres") == OK,
				stem + ": no se guardo la corteza")

		var box: AABB = trunk.get_aabb().merge(leaves.get_aabb())
		report[stem] = {
			"alto": top, "ancho_x": box.size.x, "ancho_z": box.size.z,
			"triangulos": int(built["triangles"]), "hojas": int(built["leaf_count"]),
			"lod_tronco": trunk_lod["niveles"], "lod_hojas": leaves_lod["niveles"],
		}

	var file: FileAccess = FileAccess.open(DEST + "alturas.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()

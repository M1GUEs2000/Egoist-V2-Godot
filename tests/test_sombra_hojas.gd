@tool
extends McpTestSuite
## Vigila el CALADO de la sombra del campo: que los dos shaders que lo reciben (el piso y el cesped
## de stylized_scene_3) sigan compilando con el include y sigan declarando sus uniforms.
##
## Existe por un modo de falla concreto y silencioso: Godot DESCARTA sin un solo error los
## `set_shader_parameter` de uniforms que el shader no declara. Si el include se rompe o alguien
## saca el `#include`, el panel sigue empujando los siete parametros, nadie se queja, y la feature
## queda apagada sin que nada lo diga.

const UNIFORMS: Array[String] = ["leaf_shadow_amount", "leaf_shadow_scale",
	"leaf_shadow_threshold", "leaf_shadow_softness", "leaf_shadow_color", "leaf_shadow_tint",
	"leaf_shadow_drift", "leaf_shadow_drift_speed"]

func suite_name() -> String:
	return "sombra_hojas"

## CACHE_MODE_REPLACE a proposito: el editor tiene su propia copia del shader y es justo la que no
## ve lo que se acaba de escribir en disco.
func test_los_shaders_del_campo_declaran_el_calado() -> void:
	# El include va PRIMERO y tambien con REPLACE. Recargar solo el .gdshader no alcanza: el
	# .gdshaderinc es un recurso aparte, y el editor sirve su copia vieja aunque el shader que
	# lo incluye se relea del disco. Sin esta linea el test reporta que falta un uniform que en
	# el archivo esta escrito, que es el mismo enganio que sufre el viewport.
	ResourceLoader.load("res://world/stylized_3/sombra_hojas.gdshaderinc", "ShaderInclude",
		ResourceLoader.CACHE_MODE_REPLACE)
	for ruta: String in ["res://world/stylized_3/campo_ground.gdshader",
			"res://world/stylized_3/cesped_campo.gdshader"]:
		var shader: Shader = ResourceLoader.load(ruta, "Shader",
			ResourceLoader.CACHE_MODE_REPLACE) as Shader
		assert_true(shader != null, "no carga " + ruta)
		if shader == null:
			continue
		var declarados: Dictionary = {}
		for info: Dictionary in shader.get_shader_uniform_list(true):
			declarados[String(info["name"])] = true
		# Un shader que no compila devuelve la lista vacia, asi que esto tambien atrapa un error de
		# sintaxis en el include.
		assert_false(declarados.is_empty(), ruta + " no declara ningun uniform (no compilo?)")
		for nombre: String in UNIFORMS:
			assert_true(declarados.has(nombre), ruta + " no declara " + nombre)

## El piso y el cesped tienen que leer el MISMO ruido, o el hueco de luz del suelo cae en un lado y
## el de las matas en otro, y en vez de sol colandose se ve una mata iluminada sobre tierra oscura.
func test_el_piso_y_el_cesped_calan_con_el_mismo_ruido() -> void:
	var piso: ShaderMaterial = ResourceLoader.load(
		"res://world/stylized_3/campo_ground.tres", "ShaderMaterial",
		ResourceLoader.CACHE_MODE_REPLACE) as ShaderMaterial
	var cesped: ShaderMaterial = ResourceLoader.load(
		"res://world/stylized_3/cesped_campo.tres", "ShaderMaterial",
		ResourceLoader.CACHE_MODE_REPLACE) as ShaderMaterial
	assert_true(piso != null, "no carga campo_ground.tres")
	assert_true(cesped != null, "no carga cesped_campo.tres")
	if piso == null or cesped == null:
		return
	var ruido_piso: Texture2D = piso.get_shader_parameter(&"shade_noise") as Texture2D
	var ruido_cesped: Texture2D = cesped.get_shader_parameter(&"shade_noise") as Texture2D
	assert_true(ruido_piso != null, "el piso no tiene shade_noise asignado")
	assert_true(ruido_cesped != null, "el cesped no tiene shade_noise asignado")
	assert_eq(ruido_piso, ruido_cesped, "el piso y el cesped calan con ruidos distintos")

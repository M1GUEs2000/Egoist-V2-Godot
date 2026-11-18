@tool
class_name StylizedControls extends Node
## Panel unico de tuning del look toon para la Stylized Scene: mueve un solo slider y el valor cae
## en todos los materiales de la escena, en vez de abrirlos uno por uno.
##
## Corre como @tool, asi que los cambios se ven en el viewport del editor sin darle play. Con el
## juego corriendo el mismo panel funciona desde el inspector remoto.
##
## AISLADO A PROPOSITO: solo escribe sobre los materiales que le pasen por `materials`, que en esta
## escena son .tres propios de `world/stylized/`. Nada de lo que se toque aca llega al juego — el
## look de verdad se tunea en sus propios materiales. Los nombres y rangos de los uniforms son los
## de `visual/pixel_art/shaders/pixel_toon_light.gdshaderinc`, que es donde estan documentados.

## Materiales que reciben los valores. Mismo patron que WorldVisual con sus grass_materials.
@export var materials: Array[ShaderMaterial] = []:
	set(value):
		materials = value
		_apply_all()

## Follaje que recibe la misma paleta y distribucion de parches que el cesped.
@export var tree_materials: Array[ShaderMaterial] = []:
	set(value):
		tree_materials = value
		_apply_grass_uniforms()
		_apply_tree_uniforms()

## Arboles RETRO: los del GridMap `arboles_retro`, que usan stylized_tree.gdshader. Van aparte de
## `tree_materials` porque son otro shader -- esos son las copas de los arboles estilizados. De
## estos solo se maneja la sombra de nubes; su look sale de la textura, no de sliders.
@export var retro_tree_materials: Array[ShaderMaterial] = []:
	set(value):
		retro_tree_materials = value
		_apply_clouds_strength()

## Suma a `materials` todos los materiales `world_burn` de la escena (la geometria de un nivel de
## Blender, plataformas, pinchos): el grupo Toon, el rim, el halftone y las nubes de este panel les
## llegan igual. Se juntan solos porque los crea el import o la pieza en runtime, no hay .tres que
## arrastrar. El modelo de luz y la trama de las PUNTUALES del world_burn no salen
## de su `light_model` por material: `light_model` y `light_dither_enabled` de este panel escriben los
## Shader Globals `world_burn_light_model` y `world_burn_light_dither`.
@export var include_world_burn: bool = false:
	set(value):
		include_world_burn = value
		if is_inside_tree():
			_collect_world_burn.call_deferred()

## Ruidos por defecto de los parches de color. Viven como const y no solo como default del export
## para poder volver a ellos cuando la escena guarda un null.
const DEFAULT_PATCH_NOISE2: Texture2D = preload("res://visual/grass_new/textures/albedo2_noise.tres")
const DEFAULT_PATCH_NOISE3: Texture2D = preload("res://visual/grass_new/textures/albedo3_noise.tres")

@export_group("Toon")
## COMO se reparte la luz en toda la escena. Es la perilla de mas arriba del panel: manda sobre
## todo lo que sigue en este grupo.
##
##   Toon  — bandas en el sol y trama en las antorchas. Todo lo de abajo aplica.
##   Motor — el reparto de siempre del motor: N·L por atenuacion, liso. Los escalones y la trama
##           dejan de existir, asi que TODO este grupo deja de hacer efecto (los sliders siguen
##           visibles y guardan su valor, pero no mueven nada hasta volver a Toon).
##
## Lo que NO se apaga con esto, porque no es parte del modelo de luz y cada uno tiene su perilla:
## el rim, la sombra de nubes y el halftone.
##
## Va al piso, a los props Y al cesped de una: son dos shaders distintos con el mismo uniform, y
## dejarlos en modelos distintos hace que el mismo sol pegue distinto sobre superficies que se
## tocan. La juntura piso/cesped es donde mas se nota.
@export_enum("Toon", "Motor") var light_model: int = 0:
	set(value):
		light_model = value
		_apply_light_model()
## Interruptor de la TRAMA de las SOMBRAS del sol: el grano que rompe la frontera entre banda y
## banda. La de las luces puntuales va aparte, en `point_light_dither`.
##
## Apagado NO quita el toon: las bandas siguen ahi, lo que se va es el granulado del borde, que
## pasa a ser un corte limpio. Sirve para mirar la forma de la luz sin el ruido encima, y para
## juzgar si el dither esta tapando un problema de bandas en vez de arreglarlo.
##
## Por dentro no hay un uniform de "apagado": pone en 0 `toon_dither_width`, que es como el shader
## colapsa al corte duro. El valor del slider NO se pierde — vuelve tal cual al reactivarlo.
@export var light_dither_enabled: bool = true:
	set(value):
		light_dither_enabled = value
		_apply_dither()
## Trama de las luces PUNTUALES (luciernagas, antorchas, la luz del player, lamparas). Apagada caen
## lisas, sin grano ni anillos, aunque las sombras del sol sigan tramadas. Prendida usa
## `light_dither_steps`, `light_dither_width` y el patron de abajo.
@export var point_light_dither: bool = false:
	set(value):
		point_light_dither = value
		_apply_dither()
## Cantidad de bandas de luz en la direccional. Menos bandas = mas contraste de poster.
@export_range(2, 8, 1) var toon_steps: int = 8:
	set(value):
		toon_steps = value
		_push(&"toon_steps", value)
## Cuanto se rompe en trama la frontera entre banda y banda de la luz DIRECCIONAL. 0 = borde limpio.
@export_range(0.0, 1.0, 0.05) var toon_dither_width: float = 0.8:
	set(value):
		toon_dither_width = value
		_apply_dither()
## Escalones de la trama en las luces puntuales.
@export_range(2, 16, 1) var light_dither_steps: int = 4:
	set(value):
		light_dither_steps = value
		_push(&"light_dither_steps", value)
## El gemelo de toon_dither_width para las luces PUNTUALES. 1 = la trama cubre el escalon entero
## (como se comportaron siempre); bajarlo la cierra hacia el umbral; 0 = corte duro sin trama.
@export_range(0.0, 1.0, 0.05) var light_dither_width: float = 1.0:
	set(value):
		light_dither_width = value
		_apply_dither()
## Tamaño de celda de la trama, en pixeles del render target.
@export_range(1.0, 4.0, 1.0) var light_dither_pixel_size: float = 1.0:
	set(value):
		light_dither_pixel_size = value
		_push(&"light_dither_pixel_size", value)
		_push_grass(&"light_dither_pixel_size", value)
## Estilo de la trama, compartido por la direccional y las puntuales.
@export_enum("Bayer 4x4", "Bayer 2x2", "Ruido") var light_dither_pattern: int = 1:
	set(value):
		light_dither_pattern = value
		_push(&"light_dither_pattern", value)
		_push_grass(&"light_dither_pattern", value)

@export_group("Rim")
## Filo en la silueta iluminada por luces puntuales. Ojo: el default del shader es 5.0 (600%),
## ilegible en greybox; el juego usa 0.3 y esta escena lo sube a 0.8.
@export_range(0.0, 6.0, 0.1) var rim_light_boost: float = 0.8:
	set(value):
		rim_light_boost = value
		_push(&"rim_light_boost", value)
@export_range(1.0, 8.0, 0.1) var rim_light_power: float = 2.0:
	set(value):
		rim_light_power = value
		_push(&"rim_light_power", value)
## Rim por fresnel: corre para TODA luz, no solo las puntuales.
@export_range(0.0, 6.0, 0.1) var rim_fresnel_boost: float = 0.0:
	set(value):
		rim_fresnel_boost = value
		_push(&"rim_fresnel_boost", value)
@export_range(1.0, 8.0, 0.1) var rim_fresnel_power: float = 3.0:
	set(value):
		rim_fresnel_power = value
		_push(&"rim_fresnel_power", value)
@export_range(0.0, 1.0, 0.05) var rim_fresnel_smoothness: float = 0.2:
	set(value):
		rim_fresnel_smoothness = value
		_push(&"rim_fresnel_smoothness", value)
## 0 = el fresnel se ve igual en luz y en sombra; 1 = se apaga en sombra.
@export_range(0.0, 1.0, 0.05) var rim_fresnel_mask_shadow: float = 1.0:
	set(value):
		rim_fresnel_mask_shadow = value
		_push(&"rim_fresnel_mask_shadow", value)

@export_group("Halftone")
## Potencia del halftone: trama TODA la superficie segun la luz que recibe. 0 = apagado.
@export_range(0.0, 1.0, 0.05) var pattern_blend: float = 0.0:
	set(value):
		pattern_blend = value
		_push(&"pattern_blend", value)
## UV = pegada al modelo. Screen = pegada a la pantalla. Local Screen = anclada al origen del nodo.
@export_enum("UV", "Screen", "Local Screen") var pattern_uv_mode: int = 1:
	set(value):
		pattern_uv_mode = value
		_push(&"pattern_uv_mode", value)
@export_range(1.0, 128.0, 1.0) var pattern_tiling: float = 128.0:
	set(value):
		pattern_tiling = value
		_push(&"pattern_tiling", value)
## Corre el punto medio de la trama: sube el brillo y deja menos superficie tramada.
@export_range(0.0, 1.0, 0.05) var pattern_amount: float = 0.0:
	set(value):
		pattern_amount = value
		_push(&"pattern_amount", value)
## Dureza del punto. Bajo = punto de 1 bit (mas pixel art); alto = punto con degradado.
@export_range(0.0, 1.0, 0.05) var pattern_smoothness: float = 1.0:
	set(value):
		pattern_smoothness = value
		_push(&"pattern_smoothness", value)

@export_group("Colores")
## Los dos materiales toon, por separado. `materials` de arriba recibe los uniforms de LUZ, que son
## comunes a los dos; el albedo en cambio es propio de cada uno, asi que necesita su referencia.
@export var ground_material: ShaderMaterial:
	set(value):
		ground_material = value
		if ground_material != null:
			ground_material.set_shader_parameter(&"albedo_color", ground_color)
@export var props_material: ShaderMaterial:
	set(value):
		props_material = value
		if props_material != null:
			props_material.set_shader_parameter(&"albedo_color", props_color)
## Color del piso de las dos islas.
@export var ground_color: Color = Color(0.5176471, 0.6745098, 0.60784316):
	set(value):
		ground_color = value
		if ground_material != null:
			ground_material.set_shader_parameter(&"albedo_color", value)
## Color de las formas (esfera, caja, cilindro, toro, prisma).
@export var props_color: Color = Color(0.78, 0.74, 0.68):
	set(value):
		props_color = value
		if props_material != null:
			props_material.set_shader_parameter(&"albedo_color", value)

@export_group("Cesped")
## Los tres colores del cesped. El shader elige entre ellos con un ruido por posicion, asi que este
## trio define la paleta por parche; raiz y punta tienen sus controles de contraste.
@export var grass_color_low: Color = Color(0.54803914, 0.9007771, 0.89938134):
	set(value):
		grass_color_low = value
		_apply_grass_palette()
@export var grass_color_mid: Color = Color(0.2764664, 0.6740254, 0.48568738):
	set(value):
		grass_color_mid = value
		_apply_grass_palette()
@export var grass_color_high: Color = Color(0.24478701, 0.4987629, 0.40980965):
	set(value):
		grass_color_high = value
		_apply_grass_palette()
## Fuente GLOBAL de la paleta: el mismo world_visual_tuning.tres que pinta el cesped del Terrain3D,
## que el propio recurso declara como "fuente unica de toda la paleta atmosferica". Con
## grass_use_global_colors prendido, los tres colores de arriba quedan ignorados y mandan los
## living_grass_new_albedo1/2/3 del tuning, asi el sandbox no deriva del resto del juego.
@export var grass_tuning: WorldVisualTuning = preload("res://data/world_visual_tuning.tres"):
	set(value):
		grass_tuning = value
		_apply_grass_palette()
## Apagalo para volver a los tres colores locales de arriba y tunear solo el sandbox.
@export var grass_use_global_colors: bool = true:
	set(value):
		grass_use_global_colors = value
		_apply_grass_palette()
## Ruido que elige que tono de la paleta le toca a cada mata. Default: el albedo2_noise del cesped
## nuevo, para que los manchones caigan donde caen alla.
## Los DOS ruidos de grass_new, con sus semillas distintas: uno por parche de color. Hacen falta
## los dos, porque cada parche se elige contra su propio ruido.
@export var grass_noise_texture: Texture2D = DEFAULT_PATCH_NOISE2:
	set(value):
		grass_noise_texture = value
		_push_grass(&"albedo2_noise", value)
@export var grass_noise_texture3: Texture2D = DEFAULT_PATCH_NOISE3:
	set(value):
		grass_noise_texture3 = value
		_push_grass(&"albedo3_noise", value)
## Cuanto del campo ocupa cada parche. MAS BAJO = parche mas grande, porque es el piso que el ruido
## tiene que cruzar. Si subis los dos cerca de 1.0 vuelve a verse solo el color de fondo.
## MEDIDOS sobre las texturas reales: el ruido va de 0.01 a 0.98 con promedio 0.47. Los umbrales de
## grass_new (0.203 / 0.400) con estas escalas dejaban el color de FONDO en 2.5% del campo.
## Con 0.45 / 0.65 el reparto queda parejo. BAJAR un umbral agranda SU parche.
@export_range(0.0, 1.0, 0.005) var grass_patch2_threshold: float = 0.45:
	set(value):
		grass_patch2_threshold = value
		_push_grass(&"albedo2_threshold", value)
@export_range(0.0, 1.0, 0.005) var grass_patch3_threshold: float = 0.65:
	set(value):
		grass_patch3_threshold = value
		_push_grass(&"albedo3_threshold", value)
## Ancho de cada manchon, en metros. Van separados a proposito: grass_new mezcla parches chicos
## (~1.8 m) con zonas grandes (~23 m), y esa diferencia de escala es lo que rompe la uniformidad.
@export_range(0.5, 200.0, 0.1) var grass_patch2_size: float = 1.76:
	set(value):
		grass_patch2_size = value
		_push_grass(&"albedo2_patch_size", value)
@export_range(0.5, 200.0, 0.1) var grass_patch3_size: float = 23.3:
	set(value):
		grass_patch3_size = value
		_push_grass(&"albedo3_patch_size", value)
## Ancho del manchon de color, en metros: cada cuantos metros se repite el ruido que elige cual de
## los tres colores de arriba le toca a cada mechon. Mas grande = manchones mas anchos y mas
## separados; mas chico = la paleta se mezcla mechon a mechon y el parche se lee parejo.
@export_range(1.0, 200.0, 1.0) var grass_color_patch_size: float = 57.0:
	set(value):
		grass_color_patch_size = value
		_push_grass(&"color_patch_size", value)
## Material del cesped de la isla derecha. Va aparte de `materials` porque NO usa el shader toon:
## usa el shader de los mechones, con su propio modelo de luz.
@export var grass_material: ShaderMaterial:
	set(value):
		grass_material = value
		_apply_grass_material()
## Numero de mechones de geometria, repartidos en sectores para culling.
@export_range(0, 120000, 500) var grass_count: int = 100000:
	set(value):
		grass_count = value
		_apply_grass_geometry()
## Lado del cuadrado sembrado, en metros.
@export_range(1.0, 120.0, 1.0) var grass_area: float = 90.0:
	set(value):
		grass_area = value
		_apply_grass_geometry()
## Tamaño de cada hoja.
@export var grass_blade_size: Vector2 = Vector2(1, 1):
	set(value):
		grass_blade_size = value
		_apply_grass_geometry()
## Cuanto varia el tamaño hoja a hoja. 0 = todas iguales.
@export_range(0.0, 1.0, 0.05) var grass_size_variation: float = 0.8:
	set(value):
		grass_size_variation = value
		_apply_grass_geometry()
## Direccion y fuerza del viento. En 0,0 el cesped queda quieto.
@export var grass_wind: Vector2 = Vector2(0.965, 0.665):
	set(value):
		grass_wind = value
		_push_grass(&"wind_velocity", value)
## Animacion del viento a saltos en vez de a 60fps, como dibujada a mano. Portado de grass_new, que
## es lo que usa el cesped del Terrain3D: es lo que hace que el movimiento se lea como pixel art y
## no como 3D suave. Cada mechon salta en un frame distinto segun su posicion, para que el campo no
## parpadee entero a la vez. NO toca el empuje del jugador, que sigue suave: cuantizarlo se siente
## como lag, no como estilo.
@export var grass_wind_quantised: bool = true:
	set(value):
		grass_wind_quantised = value
		_push_grass(&"wind_quantised", value)
## Cuantos pasos por segundo avanza el viento. 5 es el valor de grass_new. Mas bajo = mas marcado
## el efecto de animacion; arriba de ~20 ya no se distingue de movimiento continuo.
@export_range(1.0, 60.0, 1.0) var grass_wind_framerate: float = 5.0:
	set(value):
		grass_wind_framerate = value
		_push_grass(&"wind_framerate", value)
## Opcional: orientacion cilindrica hacia camara conservando la escala.
## Apagado conserva la orientacion natural de los mechones tridimensionales.
## Cuantas matas se reemplazan por una flor. Es un piso sobre un ruido: MAS BAJO = mas flores.
## En 1.0 no sale ninguna. Rearma el MultiMesh, no es un uniform.
@export_range(0.0, 1.0, 0.01) var grass_flower_threshold: float = 0.72:
	set(value):
		grass_flower_threshold = value
		_apply_grass_flowers()
## Ancho del manchon de flores, en metros. Chico = flores sueltas; grande = ramos.
@export_range(0.5, 60.0, 0.5) var grass_flower_patch_size: float = 6.0:
	set(value):
		grass_flower_patch_size = value
		_apply_grass_flowers()
## Color de los petalos. El TALLO no usa esto: se tine con albedo2, el color del parche 2, para que
## la flor se funda con el cesped que la rodea.
@export var grass_flower_color: Color = Color(0.95, 0.95, 0.92):
	set(value):
		grass_flower_color = value
		_push_grass(&"flower_color", value)
@export var grass_flower_color_dead: Color = Color(0.78, 0.10, 0.16):
	set(value):
		grass_flower_color_dead = value
		_push_grass(&"dead_flower_color", value)
@export var grass_billboard: bool = true:
	set(value):
		grass_billboard = value
		_push_grass(&"billboard", value)
## Corte del alfa del atlas de mechones. Es el knob de la silueta, no del color: bajo, la franja
## semitransparente del borde se dibuja entera y las briznas se leen como reglas; alto de mas, las
## briznas finas desaparecen al alejarse porque el mipmap les promedia el alfa, y vuelve el chispeo.
@export_range(0.0, 1.0, 0.01) var grass_mask_threshold: float = 0.13:
	set(value):
		grass_mask_threshold = value
		_push_grass(&"mask_threshold", value)
## Trama el corte del alfa en vez de decidirlo todo-o-nada ("hashed alpha testing"). Arregla que
## los mechones lejanos se engorden hasta parecer reglas: el mipmap promedia el alfa de las briznas
## con los huecos, ese promedio cruza el umbral, y el texel se dibuja macizo. Con trama, un alfa
## intermedio sale como patron de pixeles y el mechon conserva el calado. 0 = corte duro.
## Usa la MISMA matriz y el mismo tamano de celda que el dither de luz, asi que el grano es uno solo.
@export_range(0.0, 1.0, 0.01) var grass_mask_dither: float = 0.22:
	set(value):
		grass_mask_dither = value
		_push_grass(&"mask_dither_width", value)
## Contraste entre raiz y punta; no altera los colores de los otros materiales.
## Brillo de la punta cuando le pega el sol. Es 1 bit a proposito: o prende o no, y el borde lo
## decide la MISMA trama Bayer que las bandas de luz, asi que el brillo sale pixelado y tramado en
## vez de un degradado suave que romperia el look. 0 lo apaga.
@export_range(0.0, 2.0, 0.01) var grass_tip_glow: float = 0.6:
	set(value):
		grass_tip_glow = value
		_push_grass(&"tip_glow", value)
## Desde que altura de la brizna puede encenderse. 0 = toda, 1 = solo la punta misma.
@export_range(0.0, 1.0, 0.01) var grass_tip_glow_start: float = 0.55:
	set(value):
		grass_tip_glow_start = value
		_push_grass(&"tip_glow_start", value)
## Cuanta luz hace falta para que prenda. Alto = solo las briznas mas de cara al sol.
@export_range(0.0, 1.0, 0.01) var grass_tip_glow_threshold: float = 0.6:
	set(value):
		grass_tip_glow_threshold = value
		_push_grass(&"tip_glow_threshold", value)
@export_range(0.0, 1.0, 0.05) var grass_root_darkness: float = 0.1:
	set(value):
		grass_root_darkness = value
		_push_grass(&"root_darkness", value)
@export_range(0.0, 1.0, 0.05) var grass_tip_brightness: float = 0.2:
	set(value):
		grass_tip_brightness = value
		_push_grass(&"tip_brightness", value)
@export var grass_tip_color: Color = Color(1, 1, 1):
	set(value):
		grass_tip_color = value
		_push_grass(&"tip_color", value)
## Amplitud del viento, separada de direccion/velocidad.
@export_range(0.0, 1.0, 0.01) var grass_wind_strength: float = 0.41:
	set(value):
		grass_wind_strength = value
		_push_grass(&"wind_strength", value)
@export_range(2, 8, 1) var grass_light_steps: int = 4:
	set(value):
		grass_light_steps = value
		_push_grass(&"light_steps", float(value))
## Cuanto del COLOR de cada luz se traslada al cesped. En 0 es el pack original: toda luz suma
## blanco y el cesped se aclara cerca del rim light pero nunca toma su naranja. En 1 se tiñe con el
## color de la luz (y con su energia, asi que sube el brillo). Esta es la perilla del "quiero que
## las luces de color se vean en el pasto".
@export_range(0.0, 1.0, 0.05) var grass_light_color_amount: float = 1.0:
	set(value):
		grass_light_color_amount = value
		_push_grass(&"light_color_amount", value)
## Cuanta luz lateral levanta la hoja. En 0 es lambert puro, igual que el shader original del pack.
## Subilo solo si una luz muy baja no llega a iluminar el cesped: la normal de la hoja esta clavada
## en UP, asi que una fuente casi a ras del piso la deja casi ciega. Sube el brillo general.
@export_range(0.0, 1.0, 0.05) var grass_light_wrap: float = 1.0:
	set(value):
		grass_light_wrap = value
		_push_grass(&"light_wrap", value)
## Fraccion de hojas que salen de un color distinto, para romper la uniformidad del parche.
@export_range(0.0, 1.0, 0.001) var grass_random_variation: float = 0.303:
	set(value):
		grass_random_variation = value
		_push_grass(&"random_variation", value)
## Las sombras propias agregan una pasada por split de la direccional. Apagadas por coste.
@export var grass_cast_shadows: bool = false:
	set(value):
		grass_cast_shadows = value
		if _grass != null:
			_grass.blades_cast_shadows = value
## Cuanto se aparta la brizna al pasar el jugador. En 0 el cesped lo ignora.
@export_range(0.0, 2.0, 0.05) var grass_player_strength: float = 1.0:
	set(value):
		grass_player_strength = value
		_push_grass(&"player_strength", value)
## Radio del circulo que el jugador abre a su alrededor, en metros.
@export_range(0.5, 10.0, 0.1) var grass_player_radius: float = 1.3:
	set(value):
		grass_player_radius = value
		_push_grass(&"player_radius", value)
## Como cae el empuje hacia el borde del radio. 1 = lineal; mas alto concentra el aplastado bajo los
## pies y deja el borde casi quieto.
@export_range(0.5, 6.0, 0.1) var grass_player_falloff: float = 2.3:
	set(value):
		grass_player_falloff = value
		_push_grass(&"player_falloff_power", value)
## Nodo sembrador. Default a la isla con cesped, asi no hay que cablear nada.
@export_node_path("MultiMeshInstance3D") var grass_path: NodePath = ^"../IslandGrass/Grass"

@export_group("Arboles")
## Controles propios del follaje. La PALETA no esta aca: los colores, los ruidos de parche y los
## umbrales le llegan al arbol desde el grupo Cesped, por la lista compartida de _push_grass, para
## que la copa y el pasto no se vayan de tono. Lo de aca es forma, viento y densidad de la copa.
##
## `crown_height` NO tiene slider a proposito: vale 4.2, 5.2 y 3.5 segun el arbol y es lo que le da
## la silueta a cada uno. Un slider global los aplanaria a los tres al mismo valor.
## Cuantas veces se repite la textura de spray dentro de la carta. Subirlo mete mas hojas chicas en
## el mismo cartel; bajarlo agranda el dibujo. La textura se importa con repeat, asi que no recorta.
@export var tree_texture_scale: Vector2 = Vector2(1.0, 1.0):
	set(value):
		tree_texture_scale = value
		_push_tree(&"texture_scale", value)
## Corte del alfa del spray. Mas alto = copa mas rala y con huecos; mas bajo = mancha maciza.
@export_range(0.0, 1.0, 0.01) var tree_alpha_threshold: float = 0.35:
	set(value):
		tree_alpha_threshold = value
		_push_tree(&"alpha_threshold", value)
## Tinte sobre la paleta que le llega del cesped. BLANCO la deja tal cual: sirve para desaturar o
## virar la copa sin romper el match con el pasto, y afecta a los dos mundos por igual.
@export var tree_foliage_color: Color = Color.WHITE:
	set(value):
		tree_foliage_color = value
		_push_tree(&"foliage_colour", value)
## Brillo general de la copa. 1.0 es neutro; el default de la escena es 0.85 para que el follaje
## quede un escalon por debajo del cesped y los arboles no se coman la lectura.
@export_range(0.0, 2.0, 0.01) var tree_color_strength: float = 0.85:
	set(value):
		tree_color_strength = value
		_push_tree(&"color_strength", value)
## Color del filo de fresnel, el que enciende el borde de la copa contra el cielo.
@export var tree_fresnel_color: Color = Color.WHITE:
	set(value):
		tree_fresnel_color = value
		_push_tree(&"fresnel_colour", value)
@export_range(0.0, 1.0, 0.01) var tree_fresnel_strength: float = 0.28:
	set(value):
		tree_fresnel_strength = value
		_push_tree(&"fresnel_strength", value)
## Cuanto se cierra el fresnel hacia el borde. Alto = solo la silueta; bajo = toda la copa se lava.
@export_range(0.1, 5.0, 0.05) var tree_fresnel_power: float = 1.5:
	set(value):
		tree_fresnel_power = value
		_push_tree(&"fresnel_power", value)
## Cuanto se gira la carta hacia la camara. 1 = billboard puro; 0 = la carta se queda como esta en
## la malla. Los valores del medio sirven para que la copa no rote entera cuando orbitas.
@export_range(0.0, 1.0, 0.01) var tree_billboard_strength: float = 1.0:
	set(value):
		tree_billboard_strength = value
		_push_tree(&"billboard_strength", value)
## Escala de la carta en el vertex, sin tocar la malla: agranda o achica cada spray de hojas.
@export var tree_card_scale: Vector2 = Vector2(1.0, 1.0):
	set(value):
		tree_card_scale = value
		_push_tree(&"vertex_offset_scale", value)
## Da vuelta la normal de la copa despues de orientarla hacia el que mira. Cambia de que lado cae la
## luz en el follaje: es un toggle de look, no un arreglo de un bug.
@export var tree_flip_normal: bool = false:
	set(value):
		tree_flip_normal = value
		_push_tree(&"flip_normal", value)
@export var tree_wind_enabled: bool = true:
	set(value):
		tree_wind_enabled = value
		_push_tree(&"use_wind", value)
## Amplitud del vaiven. Es SUYA, no la del cesped: la copa se mueve mucho menos que una brizna, y
## por eso `wind_velocity` del grupo Cesped ya no se le empuja al arbol.
@export_range(0.0, 1.0, 0.01) var tree_wind_strength: float = 0.1:
	set(value):
		tree_wind_strength = value
		_push_tree(&"wind_strength", value)
@export_range(0.1, 5.0, 0.05) var tree_wind_speed: float = 1.0:
	set(value):
		tree_wind_speed = value
		_push_tree(&"wind_speed", value)
## Hacia donde sopla, en 3D: a diferencia del cesped tiene componente Y, asi que la copa puede
## hamacarse tambien hacia arriba y abajo y no solo de costado.
@export var tree_wind_direction: Vector3 = Vector3(0.965, 0.0, 0.665):
	set(value):
		tree_wind_direction = value
		_push_tree(&"wind_direction", value)
## Cuantos sprays de la copa sobreviven. Descarta CARTAS ENTERAS con un random estable por carta, no
## pixeles sueltos: por eso ralear la copa no hierve ni titila al mover la camara. 1.0 = todas.
@export_range(0.0, 1.0, 0.01) var tree_foliage_density: float = 1.0:
	set(value):
		tree_foliage_density = value
		_push_tree(&"foliage_density", value)

@export_group("Luciernagas")
## Enjambre de luciernagas del sandbox. Igual que el cesped, esto no toca el material de nadie: le
## escribe los exports al nodo StylizedFireflies, que se encarga de rearmar sus luces.
##
## CUIDADO al cambiar un default de aca: esta pasada corre en _ready y PISA lo que tenga el nodo en
## la escena. Los numeros de abajo son los que la escena ya tenia guardados, no los del script de
## las luciernagas, justamente para no borrar el tuneo al abrir.
## El tope llega hasta donde llega el del nodo (2000) y no a 64: el campo de la escena 3 siembra 750
## y con el rango viejo el panel no podia siquiera expresar el valor que la escena ya tenia.
@export_range(0, 2000, 1) var fireflies_count: int = 28:
	set(value):
		fireflies_count = value
		if _fireflies != null:
			_fireflies.count = value
## Cuantas llevan una luz de verdad a la vez. Es el numero que cuesta GPU, no `fireflies_count`: el
## pozo de luces se reasigna a las mas cercanas a la camara y el resto son solo su punto emisivo.
@export_range(0, 96, 1) var fireflies_lit_count: int = 40:
	set(value):
		fireflies_lit_count = value
		if _fireflies != null:
			_fireflies.lit_count = value
## Piso del ruido que decide donde se junta el enjambre. MAS ALTO = menos zonas con luciernagas.
@export_range(0.0, 1.0, 0.01) var fireflies_threshold: float = 0.45:
	set(value):
		fireflies_threshold = value
		if _fireflies != null:
			_fireflies.threshold = value
## Ancho del manchon donde se agrupan, en metros.
@export_range(0.5, 60.0, 0.5) var fireflies_patch_size: float = 9.0:
	set(value):
		fireflies_patch_size = value
		if _fireflies != null:
			_fireflies.patch_size = value
## Lado del cuadrado por el que se reparten, en metros. Llega hasta 800 como el del nodo: el campo
## de la escena 3 mide 500 y con el tope viejo (200) el panel no podia cubrirlo.
@export_range(1.0, 800.0, 1.0) var fireflies_area: float = 90.0:
	set(value):
		fireflies_area = value
		if _fireflies != null:
			_fireflies.area = value
@export var fireflies_seed: int = 3:
	set(value):
		fireflies_seed = value
		if _fireflies != null:
			_fireflies.random_seed = value
## Altura a la que vuelan sobre el piso.
@export_range(0.0, 6.0, 0.05) var fireflies_height: float = 1.2:
	set(value):
		fireflies_height = value
		if _fireflies != null:
			_fireflies.height = value
## Radio del paseo de cada una alrededor de su punto.
@export_range(0.0, 8.0, 0.1) var fireflies_wander: float = 8.0:
	set(value):
		fireflies_wander = value
		if _fireflies != null:
			_fireflies.wander_radius = value
@export_range(0.0, 2.0, 0.01) var fireflies_speed: float = 0.15:
	set(value):
		fireflies_speed = value
		if _fireflies != null:
			_fireflies.speed = value
## Cuanto suben y bajan mientras pasean.
@export_range(0.0, 2.0, 0.01) var fireflies_bob: float = 0.32:
	set(value):
		fireflies_bob = value
		if _fireflies != null:
			_fireflies.bob = value
## Fuerza de cada OmniLight3D. Son luces de verdad: subirlo mucho con muchas luciernagas es de lo
## mas caro que hay en la escena.
@export_range(0.0, 16.0, 0.1) var fireflies_light_energy: float = 0.2:
	set(value):
		fireflies_light_energy = value
		if _fireflies != null:
			_fireflies.light_energy = value
@export_range(0.2, 12.0, 0.1) var fireflies_light_range: float = 7.2:
	set(value):
		fireflies_light_range = value
		if _fireflies != null:
			_fireflies.light_range = value
## Tamano del puntito visible, aparte del alcance de la luz.
@export_range(0.005, 0.3, 0.005) var fireflies_dot_size: float = 0.05:
	set(value):
		fireflies_dot_size = value
		if _fireflies != null:
			_fireflies.dot_size = value
@export_range(0.0, 4.0, 0.05) var fireflies_blink_speed: float = 0.3:
	set(value):
		fireflies_blink_speed = value
		if _fireflies != null:
			_fireflies.blink_speed = value
## Cuanto se apagan en el parpadeo. 0 = quedan fijas.
@export_range(0.0, 1.0, 0.05) var fireflies_blink_depth: float = 0.35:
	set(value):
		fireflies_blink_depth = value
		if _fireflies != null:
			_fireflies.blink_depth = value
@export var fireflies_color_living: Color = Color(0.70267856, 0.99999994, 0.54651624):
	set(value):
		fireflies_color_living = value
		if _fireflies != null:
			_fireflies.color_living = value
@export var fireflies_color_dead: Color = Color(1.0, 0.28427836, 0.4890657):
	set(value):
		fireflies_color_dead = value
		if _fireflies != null:
			_fireflies.color_dead = value
## Cuanto viraron al mundo muerto cuando NO siguen el barrido. Con fireflies_follow_burn prendido
## esto no hace nada: ahi manda la onda del WorldScan.
@export_range(0.0, 1.0, 0.01) var fireflies_dead_blend: float = 0.0:
	set(value):
		fireflies_dead_blend = value
		if _fireflies != null:
			_fireflies.dead_blend = value
## Cada luciernaga vira cuando la onda del cambio de mundo la alcanza a ELLA, no todas de golpe.
@export var fireflies_follow_burn: bool = true:
	set(value):
		fireflies_follow_burn = value
		if _fireflies != null:
			_fireflies.follow_world_burn = value
@export_node_path("Node3D") var fireflies_path: NodePath = ^"../IslandGrass/Fireflies"

@export_group("Nubes")
## Sombra de nubes y godrays, portados de lvl1-003. Son UN solo sistema: el nodo CloudShadows
## proyecta una capa de nubes por `global uniform` y, con la misma mascara, sube y baja la energia
## volumetrica del sol -- o sea, los rayos se cortan donde pasa una nube.
##
## Apunta a `world/stylized/stylized_cloud_tuning.tres`, que es una COPIA propia del sandbox. El
## juego de verdad usa `data/cloud_tuning.tres` y no se toca desde aca, igual que con los materiales.
##
## Las nubes son globales del proyecto, no uniforms de material: el nodo las pisa en runtime. Por eso
## los sliders de aca escriben en el .tres y despues fuerzan la reaplicacion.
## Cuanto oscurece la sombra de nube. Un solo slider para piso, props, cesped y arboles retro, para
## que la mancha cruce de una superficie a otra sin costura. 0 = no se ve la nube.
## Los arboles retro la aplican sobre el ALBEDO en vez de dentro de un light(), asi que a igual
## valor se leen un poco mas oscuros: ese shader no define light() a proposito.
@export_range(0.0, 1.0, 0.05) var cloud_shadow_strength: float = 1.0:
	set(value):
		cloud_shadow_strength = value
		_apply_clouds_strength()
## Tamano de las nubes en metros. Mas alto = nubes mas grandes y mas separadas. lvl1-003 usa 299,
## que sobre su terreno gigante esta bien; en esta isla de ~72 m eso deja menos de una cuarta parte
## de una nube en pantalla y se lee como un degradado, no como nubes. 120 da ~una nube por isla.
@export_range(1.0, 400.0, 0.5) var cloud_scale: float = 60.0:
	set(value):
		cloud_scale = value
		_apply_clouds()
## Altura a la que se simula la capa. Cuanto mas alta, mas se corre la sombra cuando el sol esta bajo.
@export_range(1.0, 300.0, 0.01) var cloud_world_y: float = 98.33:
	set(value):
		cloud_world_y = value
		_apply_clouds()
## Velocidad de desplazamiento. Negativo invierte el sentido.
@export_range(-0.2, 0.2, 0.001) var cloud_speed: float = 0.001:
	set(value):
		cloud_speed = value
		_apply_clouds()
## Dureza del borde. 1.0 = degradado suave; alto = recorte duro. El 1.57 de lvl1-003 dejaba los
## bordes tan lavados que la nube no se leia como nube.
@export_range(0.0, 10.0, 0.001) var cloud_contrast: float = 3.0:
	set(value):
		cloud_contrast = value
		_apply_clouds()
## Brillo general del patron: cuanta superficie queda al sol. ES EL CONTROL CRITICO, y el que hacia
## que las nubes no se vieran. MEDIDO sobre esta isla: con el 0.118 que usa lvl1-003 el 40% queda
## clavado en el piso de sombra y el 0% a pleno sol -- la isla entera vive debajo de una nube, asi
## que no se ven sombras pasando sino todo uniformemente mas oscuro. En 0.24 el rango sube de 0.44 a
## 0.63 (min 0.37, max 1.00) y recien ahi hay sol contra el que la sombra contrasta. Arriba de 0.30
## se va al otro extremo: 0% de sombra dura.
@export_range(-1.0, 1.0, 0.001) var cloud_threshold: float = 0.24:
	set(value):
		cloud_threshold = value
		_apply_clouds()
## Direccion XZ del viento de nubes.
@export var cloud_direction: Vector2 = Vector2(0.0, -1.0):
	set(value):
		cloud_direction = value
		_apply_clouds()
## Angulo con el que se separan las dos muestras de ruido. Evita que el patron se repita: las dos
## nunca vuelven a alinearse en un ciclo corto.
@export_range(0.0, 45.0, 0.001) var cloud_diverge_angle: float = 27.546:
	set(value):
		cloud_diverge_angle = value
		_apply_clouds()
## Luz minima bajo una nube. 0 = sombra negra; 1 = sin sombra. MEDIDO: el sol aporta ~43% del brillo
## de esta escena, asi que con el 0.325 de lvl1-003 la sombra mas oscura solo quitaba ~10% del pixel
## -- por debajo de lo que se nota. Es el segundo motivo por el que la nube no se veia.
@export_range(0.0, 1.0, 0.001) var cloud_shadow_min: float = 0.15:
	set(value):
		cloud_shadow_min = value
		_apply_clouds()
@export_subgroup("Godrays")
## Prende la niebla volumetrica del Environment. Los godrays SON esa niebla iluminada por el sol:
## sin ella los rayos no tienen en que dibujarse y los sliders de abajo no hacen nada.
@export var godrays_enabled: bool = true:
	set(value):
		godrays_enabled = value
		_apply_godrays()
## Techo de los rayos: la energia volumetrica del sol cuando NO hay nube tapando. Es lo que el nodo
## CloudShadows toma como 100% y despues baja segun la nube.
@export_range(0.0, 8.0, 0.05) var godray_energy: float = 1.0:
	set(value):
		godray_energy = value
		_apply_godrays()
## Cuanta niebla hay en el aire. Subirlo hace los rayos mas densos pero lava la escena entera.
@export_range(0.0, 0.2, 0.001) var godray_fog_density: float = 0.012:
	set(value):
		godray_fog_density = value
		_apply_godrays()
## Cuanto se concentra la luz hacia adelante. Alto = rayos marcados solo mirando hacia el sol.
@export_range(-0.9, 0.9, 0.01) var godray_anisotropy: float = 0.6:
	set(value):
		godray_anisotropy = value
		_apply_godrays()
## Hasta que distancia se calcula la niebla, en metros. Mas lejos cuesta mas.
@export_range(1.0, 200.0, 1.0) var godray_length: float = 32.0:
	set(value):
		godray_length = value
		_apply_godrays()
@export var godray_fog_color: Color = Color(0.5197607, 0.6888187, 0.72289366):
	set(value):
		godray_fog_color = value
		_apply_godrays()
## Cuanto corta una nube los rayos. Con volumen, lee la mascara del suelo en cada punto de la niebla.
## Las escenas sin volumen conservan la atenuacion global segun la posicion del jugador.
@export_range(0.0, 1.0, 0.05) var godray_cloud_cut: float = 1.0:
	set(value):
		godray_cloud_cut = value
		_apply_clouds()
		_apply_godrays()
## FogVolume opcional que aplica el corte de nubes en coordenadas de mundo.
@export var godray_cloud_volume: FogVolume
@export_node_path("Node") var cloud_shadows_path: NodePath = ^"../CloudShadows"

@export_group("Niebla de distancia")
## Solo editor: apaga las dos nieblas (la de distancia y la volumetrica de los godrays) en el
## viewport del editor para ver el nivel limpio mientras se arma. El juego la ignora: al arrancar,
## _ready vuelve a aplicar la niebla desde los knobs de abajo. Default false: si una escena abierta
## guarda este export como null (exports nuevos en un @tool), queda como antes, con niebla.
@export var editor_hide_fog: bool = false:
	set(value):
		editor_hide_fog = value
		_apply_distance_fog()
		_apply_godrays()
## Niebla de PROFUNDIDAD: lo lejano se va tapando con el color del aire. NO es la niebla volumetrica
## de los godrays y no la toca -- en Godot son dos sistemas separados. Esta no tiene grilla 3D ni
## cartas: es una mezcla por pixel dentro del mismo pase que ya se dibuja, asi que sale casi gratis.
@export var distance_fog_enabled: bool = false:
	set(value):
		distance_fog_enabled = value
		_apply_distance_fog()
## A cuantos metros de la CAMARA arranca la niebla. En 0 empieza pegada al jugador, asi que el
## propio personaje ya se tine un poco; subirlo lo deja limpio a el y empieza mas atras.
@export_range(0.0, 200.0, 0.5) var fog_near: float = 0.0:
	set(value):
		fog_near = value
		_apply_distance_fog()
## A cuantos metros la niebla llega a su maximo. De aca en adelante no tapa mas.
@export_range(1.0, 400.0, 1.0) var fog_far: float = 30.0:
	set(value):
		fog_far = value
		_apply_distance_fog()
## Cuanto tapa la niebla en su punto mas denso. 0.9 = a `fog_far` solo pasa el 10% de lo que hay
## detras. En 1.0 el fondo desaparece del todo.
@export_range(0.0, 1.0, 0.01) var fog_amount: float = 0.9:
	set(value):
		fog_amount = value
		_apply_distance_fog()
## Forma de la caida entre `fog_near` y `fog_far`. 1 = lineal. Menos de 1 mete niebla temprano;
## mas de 1 la retrasa y la concentra al final, que es lo que suele leerse como "bruma".
@export_range(0.1, 4.0, 0.05) var fog_curve: float = 1.0:
	set(value):
		fog_curve = value
		_apply_distance_fog()
## Cuanto se come la niebla al CIELO. En 1 el horizonte se funde con la bruma y no se ve el corte
## donde termina el piso; en 0 el cielo queda nitido y la niebla se nota como un velo flotando.
@export_range(0.0, 1.0, 0.01) var fog_sky_affect: float = 1.0:
	set(value):
		fog_sky_affect = value
		_apply_distance_fog()
## Cuanto toma la niebla el color del CIELO que hay detras de cada objeto, en vez de
## `godray_fog_color`. En 1, con `fog_amount` en 1, lo lejano se funde con el cielo y desaparece sin
## tenir el cielo: se puede dejar `fog_sky_affect` bajo y el cielo sigue viendose entero, con su
## degradado y sus nubes. En 0 la niebla es del color plano de siempre.
@export_range(0.0, 1.0, 0.01) var fog_aerial_perspective: float = 0.0:
	set(value):
		fog_aerial_perspective = value
		_apply_distance_fog()

@export_group("Pixelado")
## Apagado, el mundo se dibuja a resolución completa. OJO: el toon está calibrado CONTRA la
## resolución baja, así que sin pixelado el grano del dither casi desaparece.
@export var pixelation_enabled: bool = true:
	set(value):
		pixelation_enabled = value
		if _pixel_art != null:
			_pixel_art.enabled = value
## Cuántos píxeles de pantalla ocupa cada píxel del render. Más alto = pixelado más gordo.
@export_range(1.0, 4.0, 0.5) var pixel_scale: float = 1.5:
	set(value):
		pixel_scale = value
		if _pixel_art != null:
			_pixel_art.pixel_scale = value
## Ruta al viewport que hace el pixelado. Es NodePath y no una referencia tipada a proposito: asi
## el default de abajo ya apunta al nodo correcto y no hay que arrastrar nada en el inspector.
@export_node_path("SubViewport") var pixel_art_path: NodePath = ^"../PixelArtViewport"

@export_group("Luces")
## Apagan la luz sin borrarla, para leer que aporta cada una al look.
@export var sun_enabled: bool = true:
	set(value):
		sun_enabled = value
		if sun != null:
			sun.visible = value
@export var fill_enabled: bool = true:
	set(value):
		fill_enabled = value
		if fill_light != null:
			fill_light.visible = value
@export var rim_enabled: bool = true:
	set(value):
		rim_enabled = value
		if rim_light != null:
			rim_light.visible = value
## Fuerza del sol. Ojo: con `grass_light_color_amount` en 1 la energia de la luz entra al cesped,
## asi que subir el sol lo amarillea y lo brilla. Es la palanca directa si el pasto quedo prendido.
##
## Con un WorldVisual en la escena este knob queda inerte: el sol pasa a ser suyo, con un color y una
## energia por mundo que salen de su tuning. Ver `_world_visual_owns_light()`.
@export_range(0.0, 4.0, 0.05) var sun_energy: float = 0.3:
	set(value):
		sun_energy = value
		if sun != null and not _world_visual_owns_light():
			sun.light_energy = value
## Color del sol. Arranca calido (1, 1, 0.79); enfrialo si no queres que amarillee el cesped.
## Igual que `sun_energy`: si hay WorldVisual, manda el tuning de el y esto no hace nada.
@export var sun_color: Color = Color(0.97926337, 0.98754364, 0.8709547):
	set(value):
		sun_color = value
		if sun != null and not _world_visual_owns_light():
			sun.light_color = value
@export var sun: DirectionalLight3D
@export var fill_light: OmniLight3D
@export var rim_light: OmniLight3D

@export_group("Cielo")
## Apagado vuelve al cielo procedural gris que trae la escena, que es el fondo neutro para juzgar el
## toon sin que el panorama tiña nada.
@export var sky_enabled: bool = true:
	set(value):
		sky_enabled = value
		_apply_sky()
## Cual de los 10 panoramas de AllSky Free se usa. Son equirectangulares, o sea una sola textura que
## envuelve la esfera entera; no hay cubemaps que cargar.
##
## INERTE si el WorldVisual de la escena declara su propio `living_sky_panorama`: ahi el cielo se
## elige en el tuning (`world/stylized_3/campo_world_visual_tuning.tres`, grupo *Panorama del
## cielo*), que acepta cualquier textura y no solo estas 10.
@export_enum(
		"Dia Cielo Azul",
		"Nublado",
		"Atardecer Frio",
		"Atardecer Azul Epico",
		"Rosa Glorioso",
		"Crepusculo Profundo",
		"Noche Fria",
		"Noche Cartoon",
		"Luna Llena",
		"Otro Planeta") var sky_preset: int = 0:
	set(value):
		sky_preset = value
		_apply_sky()
## El panorama del mundo MUERTO. El cielo no puede virar por barrido como el cesped -- se dibuja al
## infinito y no tiene posicion contra la que medir el frente -- asi que los dos panoramas se cruzan
## por tiempo, con el mismo `world_blend` que publica WorldVisual. Sin WorldVisual en la escena el
## global queda en 0 y se ve siempre el panorama vivo.
##
## INERTE por el mismo motivo que `sky_preset` cuando el WorldVisual declara los suyos.
@export_enum(
		"Dia Cielo Azul",
		"Nublado",
		"Atardecer Frio",
		"Atardecer Azul Epico",
		"Rosa Glorioso",
		"Crepusculo Profundo",
		"Noche Fria",
		"Noche Cartoon",
		"Luna Llena",
		"Otro Planeta") var sky_preset_dead: int = 7:
	set(value):
		sky_preset_dead = value
		_apply_sky()
## Brillo del panorama. Tambien manda cuanta luz ambiente aporta: el Environment toma el ambiente del
## cielo (ambient_light_source = Sky), asi que subirlo aclara TODA la escena, no solo el fondo.
@export_range(0.0, 4.0, 0.05) var sky_energy: float = 1.0:
	set(value):
		sky_energy = value
		_apply_sky()
## Gira el cielo en Y, en grados. Sirve para alinear el sol pintado en el panorama con el Sun real.
@export_range(0.0, 360.0, 1.0) var sky_rotation: float = 99.0:
	set(value):
		sky_rotation = value
		_apply_sky()
## Cuanta luz ambiente aporta el cielo. Bajarlo oscurece las sombras y sube el contraste del toon.
@export_range(0.0, 2.0, 0.05) var ambient_energy: float = 1.0:
	set(value):
		ambient_energy = value
		_apply_sky()
## Nodo del ambiente. NodePath por el mismo motivo que el resto: el default ya apunta bien.
@export_node_path("WorldEnvironment") var environment_path: NodePath = ^"../WorldEnvironment"

## Los 10 panoramas del pack, en el mismo orden que el enum `sky_preset`. Se cargan con load() y no
## con preload() porque solo hace falta el que esta elegido: precargar los 10 mete ~200 MB de
## texturas en memoria para mirar uno.
const SKY_PANORAMAS: Array[String] = [
	"res://assets/textures/AllSkyFree_Godot/AllSkyFree/AllSkyFree_Skyboxes/Sky_Day_BlueSky_Equirect.png",
	"res://assets/textures/AllSkyFree_Godot/AllSkyFree/AllSkyFree_Skyboxes/AllSky_Overcast4_Low.png",
	"res://assets/textures/AllSkyFree_Godot/AllSkyFree/AllSkyFree_Skyboxes/Cold Sunset Equirect.png",
	"res://assets/textures/AllSkyFree_Godot/AllSkyFree/AllSkyFree_Skyboxes/Epic_BlueSunset_EquiRect_flat.png",
	"res://assets/textures/AllSkyFree_Godot/AllSkyFree/AllSkyFree_Skyboxes/Epic_GloriousPink_EquiRect.png",
	"res://assets/textures/AllSkyFree_Godot/AllSkyFree/AllSkyFree_Skyboxes/Deep Dusk Equirect.png",
	"res://assets/textures/AllSkyFree_Godot/AllSkyFree/AllSkyFree_Skyboxes/Cold Night Equirect.png",
	"res://assets/textures/AllSkyFree_Godot/AllSkyFree/AllSkyFree_Skyboxes/Cartoon Base NightSky Equirect.png",
	"res://assets/textures/AllSkyFree_Godot/AllSkyFree/AllSkyFree_Skyboxes/AllSky_Night_MoonBurst Equirect.png",
	"res://assets/textures/AllSkyFree_Godot/AllSkyFree/AllSkyFree_Skyboxes/AllSky_Space_AnotherPlanet Equirect.png",
]

## El cielo de dos panoramas. Se precarga porque es un shader chico y se usa siempre que el cielo
## este prendido; las TEXTURAS en cambio van con load(), que es lo caro.
const CAMPO_SKY_SHADER: Shader = preload("res://world/stylized_3/campo_sky.gdshader")

var _pixel_art: PixelArtViewport
var _burn_materials: Array[ShaderMaterial] = []
var _grass: StylizedGrass
var _fireflies: StylizedFireflies
var _cloud_shadows: CloudShadows
var _environment: WorldEnvironment
## El ProceduralSkyMaterial gris que trae la escena guardada. Se guarda al arrancar para poder volver
## a el con `sky_enabled` apagado, sin tener que reconstruirlo a mano.
var _procedural_sky_material: Material

## Tecla que dispara el cambio de mundo en el sandbox, igual que en world/test_scene.gd. La onda
## nace en el jugador (WorldManager.switch_world sin origen la busca en el grupo "player"), asi que
## el barrido se ve salir de abajo de sus pies y correr por el cesped. El visual de la onda lo pone
## el nodo WorldScan de la escena: sin el, los globals burn_* quedan en reposo y el cesped se pinta
## de golpe con la paleta del mundo, sin filo ni barrido.
const WORLD_SWITCH_KEY := KEY_T

func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == WORLD_SWITCH_KEY:
		WorldManager.switch_world()

## El panel es opcional pieza por pieza: una escena puede no tener cesped, o no tener luciernagas, y
## el path que quedo apuntando a la nada es LEGITIMO. Lo que no es legitimo es que no se note: sin
## este aviso, un path viejo heredado de otra escena deja los knobs de esa seccion inertes y el
## unico sintoma es que mover el slider no hace nada. Paso exactamente eso con las luciernagas de la
## escena 3, que seguian con el `../IslandGrass/Fireflies` del sandbox original.
func _get_configuration_warnings() -> PackedStringArray:
	var warnings: PackedStringArray = PackedStringArray()
	for entry: Array in [
		[pixel_art_path, "pixel_art_path", "el SubViewport de pixel art"],
		[grass_path, "grass_path", "el sembrador de cesped"],
		[fireflies_path, "fireflies_path", "las luciernagas"],
		[cloud_shadows_path, "cloud_shadows_path", "las sombras de nubes"],
	]:
		var path: NodePath = entry[0]
		if not path.is_empty() and get_node_or_null(path) == null:
			warnings.append("%s apunta a '%s', que no existe: los knobs de %s no controlan nada."
					% [entry[1], path, entry[2]])
	return warnings

func _ready() -> void:
	_pixel_art = get_node_or_null(pixel_art_path) as PixelArtViewport
	_grass = get_node_or_null(grass_path) as StylizedGrass
	_fireflies = get_node_or_null(fireflies_path) as StylizedFireflies
	_cloud_shadows = get_node_or_null(cloud_shadows_path) as CloudShadows
	# Los setters corren durante la carga de la escena, cuando `materials` todavia puede estar vacio
	# y las luces sin resolver. Esta pasada deja todo consistente una vez que el arbol existe.
	_apply_all()
	# Diferido: las plataformas visten su world_burn en su propio _ready, que puede correr despues.
	_collect_world_burn.call_deferred()
	if sun != null:
		sun.visible = sun_enabled
		# El encendido del sol sigue siendo del panel; su color y su fuerza no, si hay WorldVisual.
		if not _world_visual_owns_light():
			sun.light_energy = sun_energy
			sun.light_color = sun_color
	if fill_light != null:
		fill_light.visible = fill_enabled
	if rim_light != null:
		rim_light.visible = rim_enabled
	# El panel manda sobre lo que tenga puesto el nodo: es el unico lugar donde se tunea la escena.
	# Corre antes que el _ready del viewport, asi que este solo deja los valores y el viewport los
	# aplica cuando le toca armar su render target.
	if _pixel_art != null:
		_pixel_art.enabled = pixelation_enabled
		_pixel_art.pixel_scale = pixel_scale
	if _grass != null:
		_grass.blades_cast_shadows = grass_cast_shadows
		_grass.blade_material = grass_material
		_apply_grass_geometry()
		_apply_grass_flowers()
	_apply_grass_uniforms()
	_apply_tree_uniforms()
	_apply_fireflies()
	if ground_material != null:
		ground_material.set_shader_parameter(&"albedo_color", ground_color)
	if props_material != null:
		props_material.set_shader_parameter(&"albedo_color", props_color)
	_environment = get_node_or_null(environment_path) as WorldEnvironment
	# Se guarda el material procedural TAL COMO quedo guardado en la escena, antes de pisarlo con el
	# panorama: es lo que vuelve cuando se apaga `sky_enabled`.
	if _environment != null and _environment.environment != null \
			and _environment.environment.sky != null:
		_procedural_sky_material = _environment.environment.sky.sky_material
	_apply_sky()
	# Van DESPUES de _apply_sky porque recien ahi `_environment` esta resuelto: antes, el Environment
	# todavia es null y la niebla de los godrays no se aplicaria a nada.
	_apply_godrays()
	_apply_distance_fog()
	_apply_clouds()

## Arma el cielo del Environment de la escena. No toca ningun recurso del pack: el
## PanoramaSkyMaterial se crea en memoria y solo apunta a la textura elegida, asi que los .tres de
## AllSky quedan intactos y una reimportacion no pisa nada.
func _apply_sky() -> void:
	if _environment == null:
		return
	var environment := _environment.environment
	if environment == null or environment.sky == null:
		return
	var texture: Texture2D = _load_panorama(sky_preset) if sky_enabled else null
	if texture != null:
		# Un ShaderMaterial con los DOS panoramas en vez de un PanoramaSkyMaterial: ese ultimo tiene
		# una sola textura, asi que con el el cielo solo podria cambiar de golpe al virar el mundo.
		var sky_shader := environment.sky.sky_material as ShaderMaterial
		# Se reusa el material si ya es el nuestro: crear uno nuevo por cada movimiento de slider
		# obliga a recompilar el cielo entero y el tuneo en vivo se vuelve un tironeo.
		if sky_shader == null or sky_shader.shader != CAMPO_SKY_SHADER:
			sky_shader = ShaderMaterial.new()
			sky_shader.shader = CAMPO_SKY_SHADER
			environment.sky.sky_material = sky_shader
		# Los DOS panoramas se ceden enteros cuando el WorldVisual de la escena declara los suyos:
		# el es el que reescribe la paleta en cada viraje, asi que si los dos escriben gana el, y
		# estos dos enums parecerian andar en el editor para despues perder contra el primer cambio
		# de mundo. Mismo gate que ya usan los knobs de color y de sol. Con el tuning vacio el cielo
		# sigue siendo de este panel, que es como venia.
		if not WorldVisual.owns_sky_in(self):
			sky_shader.set_shader_parameter(&"panorama_living", texture)
			# El muerto cae al vivo si no se pudo cargar: con la textura vacia el cielo se iria a
			# NEGRO justo al virar, que se lee como un bug y no como un mundo.
			var dead_texture: Texture2D = _load_panorama(sky_preset_dead)
			sky_shader.set_shader_parameter(&"panorama_dead", dead_texture if dead_texture != null else texture)
		sky_shader.set_shader_parameter(&"energy", sky_energy)
	elif _procedural_sky_material != null:
		environment.sky.sky_material = _procedural_sky_material
	environment.sky_rotation = Vector3(0.0, deg_to_rad(sky_rotation), 0.0)
	environment.ambient_light_energy = ambient_energy

## True si la escena tiene un WorldVisual, o sea si el color del sol, el del ambiente y el de la
## niebla ya tienen dueño.
##
## Existe para que no haya DOS nodos escribiendo las mismas tres propiedades. No es un empate: el
## panel escribe solo cuando se mueve un slider, y WorldVisual reescribe en cada frame del viraje
## desde su paleta por mundo. Sin este gate el panel parecia funcionar en el editor y despues perdia
## contra el primer cambio de mundo, que es la peor forma de fallar — parece que el knob anda.
##
## Se busca entre los HERMANOS porque ahi es donde WorldVisual espera vivir (en la raiz de la
## escena, al lado del WorldEnvironment y del Sol), el mismo criterio que usa el para encontrarlos.
func _world_visual_owns_light() -> bool:
	var parent := get_parent()
	if parent == null:
		return false
	for sibling: Node in parent.get_children():
		if sibling is WorldVisual:
			return true
	return false

## Carga uno de los panoramas del pack por indice del enum.
func _load_panorama(preset: int) -> Texture2D:
	var path := SKY_PANORAMAS[clampi(preset, 0, SKY_PANORAMAS.size() - 1)]
	var texture := load(path) as Texture2D
	if texture == null:
		# Sin textura el panorama sale NEGRO, que es peor que no haber tocado nada: mejor dejar el
		# procedural y avisar. Pasa si el pack quedo sin reimportar (los .import que trae son de
		# Godot 3 y apuntan a .stex, un formato que 4.x ya no lee).
		push_warning("StylizedControls: no se pudo cargar el panorama %s" % path)
	return texture

## El cesped no comparte el `_push` del toon: su material usa otro shader, con otros uniforms.
func _push_grass(param: StringName, value: Variant) -> void:
	if grass_material != null:
		grass_material.set_shader_parameter(param, value)
	# Comparte paleta/parches; forma y amplitud del arbol son propias.
	if param in [&"albedo1", &"albedo2", &"albedo3", &"dead_albedo1", &"dead_albedo2", &"dead_albedo3",
			&"albedo2_noise", &"albedo3_noise", &"albedo2_threshold", &"albedo3_threshold",
			&"albedo2_patch_size", &"albedo3_patch_size", &"random_variation"]:
		for tree_material: ShaderMaterial in tree_materials:
			if tree_material != null:
				tree_material.set_shader_parameter(param, value)

## Hook de distribucion para ControlsV2 y el Resource de TerrainGrass.
func _apply_grass_geometry() -> void:
	if _grass != null:
		_grass.count = grass_count
		_grass.area = grass_area
		_grass.blade_size = grass_blade_size
		_grass.size_variation = grass_size_variation

func _apply_grass_material() -> void:
	if _grass != null:
		_grass.blade_material = grass_material
	_apply_grass_uniforms()

func _apply_grass_flowers() -> void:
	if _grass != null:
		_grass.flower_threshold = grass_flower_threshold
		_grass.flower_patch_size = grass_flower_patch_size

## Rearma la paleta del cesped como GradientTexture2D. Los offsets son los del palette_01.tres del
## pack; lo unico que cambia son los tres colores.
func _apply_grass_palette() -> void:
	# Ya no se arma un GradientTexture2D: el shader elige entre tres colores PLANOS por umbral,
	# igual que grass_new. Con degradado el ruido casi nunca llegaba a los extremos y en pantalla
	# mandaba siempre el color del medio; con umbrales los tres ocupan su parche y se ven.
	var low: Color = grass_color_low
	var mid: Color = grass_color_mid
	var high: Color = grass_color_high
	var dead_low := Color(0.023529412, 0.6431373, 0.6117647)
	var dead_mid := Color(0.11372549, 0.25490198, 0.35686275)
	var dead_high := Color(0.0627451, 0.4392157, 0.4862745)
	if grass_use_global_colors and grass_tuning != null:
		low = grass_tuning.living_grass_new_albedo1
		mid = grass_tuning.living_grass_new_albedo2
		high = grass_tuning.living_grass_new_albedo3
		# El mundo muerto sale del MISMO tuning: si no, el barrido viraria a colores inventados
		# que no matchean con el piso ni con el cesped del Terrain3D.
		dead_low = grass_tuning.dead_grass_new_albedo1
		dead_mid = grass_tuning.dead_grass_new_albedo2
		dead_high = grass_tuning.dead_grass_new_albedo3
	_push_grass(&"albedo1", low)
	_push_grass(&"albedo2", mid)
	_push_grass(&"albedo3", high)
	_push_grass(&"dead_albedo1", dead_low)
	_push_grass(&"dead_albedo2", dead_mid)
	_push_grass(&"dead_albedo3", dead_high)

func _apply_grass_uniforms() -> void:
	_apply_grass_palette()
	# El cesped llega tarde: su material se asigna despues de que corrio _apply_all(), asi que sin
	# esta linea se queda con el modelo de luz por default mientras el piso ya cambio.
	_apply_light_model()
	_push_grass(&"wind_velocity", grass_wind)
	_push_grass(&"wind_quantised", grass_wind_quantised)
	_push_grass(&"wind_framerate", grass_wind_framerate)
	_push_grass(&"billboard", grass_billboard)
	_push_grass(&"mask_threshold", grass_mask_threshold)
	_push_grass(&"mask_dither_width", grass_mask_dither)
	_push_grass(&"color_patch_size", grass_color_patch_size)
	# Fallback obligatorio: si el export viene en null el sampler queda vacio, texture() devuelve
	# negro, ese ruido da 0 y EL PARCHE DESAPARECE SIN AVISAR -- el campo se ve de un solo color y
	# nada en los logs lo delata. Paso exactamente eso: la escena tenia grass_noise_texture3 = null
	# porque el export se agrego con la escena ya abierta y el editor serializo el null.
	_push_grass(&"albedo2_noise", grass_noise_texture if grass_noise_texture != null else DEFAULT_PATCH_NOISE2)
	_push_grass(&"albedo3_noise", grass_noise_texture3 if grass_noise_texture3 != null else DEFAULT_PATCH_NOISE3)
	_push_grass(&"albedo2_threshold", grass_patch2_threshold)
	_push_grass(&"albedo3_threshold", grass_patch3_threshold)
	_push_grass(&"albedo2_patch_size", grass_patch2_size)
	_push_grass(&"albedo3_patch_size", grass_patch3_size)
	_push_grass(&"flower_color", grass_flower_color)
	_push_grass(&"dead_flower_color", grass_flower_color_dead)
	_push_grass(&"tip_glow", grass_tip_glow)
	_push_grass(&"tip_glow_start", grass_tip_glow_start)
	_push_grass(&"tip_glow_threshold", grass_tip_glow_threshold)
	# La trama del cesped comparte los sliders del grupo Toon, asi que se re-empuja aca: este es el
	# unico lugar que corre DESPUES de que grass_material quedo asignado. Pasa por _apply_dither
	# para que el interruptor tambien lo alcance.
	_apply_dither()
	_push_grass(&"light_dither_pixel_size", light_dither_pixel_size)
	_push_grass(&"light_dither_pattern", light_dither_pattern)
	_push_grass(&"root_darkness", grass_root_darkness)
	_push_grass(&"tip_brightness", grass_tip_brightness)
	# Aca tambien, por lo mismo que toon_dither_width: este es el unico lugar que corre DESPUES de
	# que grass_material quedo asignado.
	_push_grass(&"cloud_shadow_strength", cloud_shadow_strength)
	_push_grass(&"tip_color", grass_tip_color)
	_push_grass(&"wind_strength", grass_wind_strength)
	_push_grass(&"light_steps", float(grass_light_steps))
	_push_grass(&"random_variation", grass_random_variation)
	_push_grass(&"light_wrap", grass_light_wrap)
	_push_grass(&"light_color_amount", grass_light_color_amount)
	_push_grass(&"player_strength", grass_player_strength)
	_push_grass(&"player_radius", grass_player_radius)
	_push_grass(&"player_falloff_power", grass_player_falloff)

## Escribe los knobs en el .tres PROPIO del sandbox y fuerza la reaplicacion. Hace falta forzarla
## porque CloudTuning tiene @export pelados, sin emit_changed(): cambiarle un valor a mano NO dispara
## la senal `changed` que CloudShadows escucha, asi que sin esta llamada el slider no hace nada.
## La sombra de nube tiene que llegar a CUATRO shaders distintos: el toon del piso y los props, el
## del cesped y el de los arboles retro. Cada uno declara su propio `cloud_shadow_strength`, asi que
## un solo _push no alcanza.
func _apply_clouds_strength() -> void:
	_push(&"cloud_shadow_strength", cloud_shadow_strength)
	_push_grass(&"cloud_shadow_strength", cloud_shadow_strength)
	for retro_material: ShaderMaterial in retro_tree_materials:
		if retro_material != null:
			retro_material.set_shader_parameter(&"cloud_shadow_strength", cloud_shadow_strength)

func _apply_clouds() -> void:
	if _cloud_shadows == null or _cloud_shadows.tuning == null:
		return
	var tuning: CloudTuning = _cloud_shadows.tuning
	tuning.scale = cloud_scale
	tuning.world_y = cloud_world_y
	tuning.speed = cloud_speed
	tuning.contrast = cloud_contrast
	tuning.threshold = cloud_threshold
	tuning.direction = cloud_direction
	tuning.diverge_angle = cloud_diverge_angle
	tuning.shadow_min = cloud_shadow_min
	var has_cloud_volume := godray_cloud_volume != null and godray_cloud_volume.material is ShaderMaterial
	tuning.godray_shadow_strength = 0.0 if has_cloud_volume else godray_cloud_cut
	_cloud_shadows._apply_tuning()

## Niebla de profundidad del Environment. Nada que ver con la volumetrica de los godrays: esta no
## crea volumen, solo mezcla cada pixel hacia el color del aire segun lo lejos que este. Por eso no
## cuesta casi nada y respeta la profundidad real (un arbol cerca no se tine como el horizonte).
##
## El COLOR sale de `godray_fog_color`, que escribe el mismo `fog_light_color`. Es a proposito: una
## sola atmosfera para la escena. Si se le diera color propio, mover el slider de los godrays se lo
## pisaria en silencio.
func _apply_distance_fog() -> void:
	if _environment == null or _environment.environment == null:
		return
	var environment: Environment = _environment.environment
	environment.fog_enabled = distance_fog_enabled and not _editor_fog_hidden()
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_depth_begin = fog_near
	environment.fog_depth_end = maxf(fog_far, fog_near + 0.1)
	environment.fog_depth_curve = fog_curve
	# En modo profundidad `fog_density` es el TECHO: cuanto tapa una vez llegado a `fog_depth_end`.
	environment.fog_density = fog_amount
	environment.fog_sky_affect = fog_sky_affect
	environment.fog_aerial_perspective = fog_aerial_perspective

## `editor_hide_fog` vale solo dentro del editor: en el juego siempre manda la niebla de los knobs.
func _editor_fog_hidden() -> bool:
	return editor_hide_fog and Engine.is_editor_hint()

## Niebla volumetrica del Environment mas el techo de energia del sol. Los godrays no son un efecto
## aparte: son esa niebla atravesada por la luz, recortada por la sombra de las nubes.
func _apply_godrays() -> void:
	if _environment == null or _environment.environment == null:
		return
	var environment: Environment = _environment.environment
	environment.volumetric_fog_enabled = godrays_enabled and not _editor_fog_hidden()
	var cloud_material: ShaderMaterial
	if godray_cloud_volume != null:
		cloud_material = godray_cloud_volume.material as ShaderMaterial
	var use_cloud_volume := cloud_material != null and godray_cloud_cut > 0.0 \
			and environment.volumetric_fog_enabled and godray_fog_density > 0.0
	if godray_cloud_volume != null:
		godray_cloud_volume.visible = use_cloud_volume
	if use_cloud_volume:
		cloud_material.set_shader_parameter(&"fog_density", godray_fog_density)
		cloud_material.set_shader_parameter(&"fog_albedo", environment.volumetric_fog_albedo)
		cloud_material.set_shader_parameter(&"cloud_cut", godray_cloud_cut)
	environment.volumetric_fog_density = 0.0 if use_cloud_volume else godray_fog_density
	environment.volumetric_fog_anisotropy = godray_anisotropy
	environment.volumetric_fog_length = godray_length
	# El COLOR de la niebla lo cede el panel cuando hay un WorldVisual: ese nodo lo reescribe cada
	# frame del viraje desde su tuning, asi que un color puesto aca sobreviviria hasta el primer
	# cambio de mundo y despues se perderia sin explicacion. La FORMA de la niebla (densidad,
	# anisotropia, largo) sigue siendo del panel — WorldVisual no la toca.
	if not _world_visual_owns_light():
		environment.fog_light_color = godray_fog_color
	if sun != null:
		sun.light_volumetric_fog_energy = godray_energy
		# CloudShadows cachea este techo en su _ready y despues solo lo escala. Si no se le avisa,
		# mover el slider no cambia nada: se queda con el valor que leyo al arrancar.
		if _cloud_shadows != null:
			_cloud_shadows.rebase_godrays()

## Las luciernagas no son un material sino un nodo: el panel le escribe los exports y el nodo rearma
## sus luces solo. Corre una vez en _ready porque los setters de arriba se disparan durante la carga
## de la escena, cuando `_fireflies` todavia es null.
func _apply_fireflies() -> void:
	if _fireflies == null:
		return
	_fireflies.count = fireflies_count
	_fireflies.lit_count = fireflies_lit_count
	_fireflies.threshold = fireflies_threshold
	_fireflies.patch_size = fireflies_patch_size
	_fireflies.area = fireflies_area
	_fireflies.random_seed = fireflies_seed
	_fireflies.height = fireflies_height
	_fireflies.wander_radius = fireflies_wander
	_fireflies.speed = fireflies_speed
	_fireflies.bob = fireflies_bob
	_fireflies.light_energy = fireflies_light_energy
	_fireflies.light_range = fireflies_light_range
	_fireflies.dot_size = fireflies_dot_size
	_fireflies.blink_speed = fireflies_blink_speed
	_fireflies.blink_depth = fireflies_blink_depth
	_fireflies.color_living = fireflies_color_living
	_fireflies.color_dead = fireflies_color_dead
	_fireflies.dead_blend = fireflies_dead_blend
	_fireflies.follow_world_burn = fireflies_follow_burn

## El follaje tiene su propio shader: comparte la paleta con el cesped (eso lo hace _push_grass) pero
## la forma, el viento y la densidad de la copa son suyos y van por aca.
func _push_tree(param: StringName, value: Variant) -> void:
	for tree_material: ShaderMaterial in tree_materials:
		if tree_material != null:
			tree_material.set_shader_parameter(param, value)

func _apply_tree_uniforms() -> void:
	_push_tree(&"texture_scale", tree_texture_scale)
	_push_tree(&"alpha_threshold", tree_alpha_threshold)
	_push_tree(&"foliage_colour", tree_foliage_color)
	_push_tree(&"color_strength", tree_color_strength)
	_push_tree(&"fresnel_colour", tree_fresnel_color)
	_push_tree(&"fresnel_strength", tree_fresnel_strength)
	_push_tree(&"fresnel_power", tree_fresnel_power)
	_push_tree(&"billboard_strength", tree_billboard_strength)
	_push_tree(&"vertex_offset_scale", tree_card_scale)
	_push_tree(&"flip_normal", tree_flip_normal)
	_push_tree(&"use_wind", tree_wind_enabled)
	_push_tree(&"wind_strength", tree_wind_strength)
	_push_tree(&"wind_speed", tree_wind_speed)
	_push_tree(&"wind_direction", tree_wind_direction)
	_push_tree(&"foliage_density", tree_foliage_density)

func _push(param: StringName, value: Variant) -> void:
	for material in materials + _burn_materials:
		if material != null:
			material.set_shader_parameter(param, value)

const WORLD_BURN_SHADER := "res://visual/world_burn.gdshader"

func _collect_world_burn() -> void:
	_burn_materials.clear()
	var root := owner if owner != null else get_tree().current_scene
	if include_world_burn and root != null:
		for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			for surface in mesh.get_surface_override_material_count():
				var material := mesh.get_surface_override_material(surface) as ShaderMaterial
				if material != null and material.shader != null 						and material.shader.resource_path == WORLD_BURN_SHADER 						and not material in _burn_materials:
					_burn_materials.append(material)
	_apply_all()

## Empuja los dos anchos de trama de una, filtrados por el interruptor. Van juntos a proposito: son
## el mismo efecto en dos ramas del shader (direccional y puntual), y apagar una sola deja la mitad
## de la escena tramada y la otra mitad no, que se lee como un bug.
##
## El cesped tiene su propio shader pero trama con los MISMOS valores: un solo grano en la escena.
## Sin eso, subir el dither dejaba el piso tramado y el cesped con bandas limpias.
## El piso/props y el cesped tienen cada uno su `light_model`, con los mismos dos valores. Se
## empujan juntos siempre: ver el comentario del export.
func _apply_light_model() -> void:
	_push(&"light_model", light_model)
	_push_grass(&"light_model", light_model)
	# El world_burn no lee su `light_model`: lee este global (ver world_burn.gdshader).
	if include_world_burn:
		_set_global(&"world_burn_light_model", RenderingServer.GLOBAL_VAR_TYPE_INT, light_model)

func _apply_dither() -> void:
	var toon_width: float = toon_dither_width if light_dither_enabled else 0.0
	_push(&"toon_dither_width", toon_width)
	_push_grass(&"toon_dither_width", toon_width)
	_push(&"light_dither_width", light_dither_width)
	_push(&"point_light_dither", point_light_dither)
	# El world_burn lee la trama de las puntuales de un global (ver world_burn.gdshader).
	if include_world_burn:
		_set_global(&"world_burn_light_dither", RenderingServer.GLOBAL_VAR_TYPE_BOOL, point_light_dither)

## Un Shader Global recien agregado a project.godot no existe en el RenderingServer del editor hasta
## reiniciarlo: sin registrarlo aca, el set falla y el panel no mueve nada en el viewport. En el
## juego ya viene registrado desde project.godot (y `get_list` es solo de editor).
func _set_global(param: StringName, type: RenderingServer.GlobalShaderParameterType, value: Variant) -> void:
	if Engine.is_editor_hint() and not param in RenderingServer.global_shader_parameter_get_list():
		RenderingServer.global_shader_parameter_add(param, type, value)
	else:
		RenderingServer.global_shader_parameter_set(param, value)

func _apply_all() -> void:
	_apply_light_model()
	_push(&"toon_steps", toon_steps)
	_apply_dither()
	_push(&"light_dither_steps", light_dither_steps)
	_push(&"light_dither_pixel_size", light_dither_pixel_size)
	_push(&"light_dither_pattern", light_dither_pattern)
	_push(&"rim_light_boost", rim_light_boost)
	_push(&"rim_light_power", rim_light_power)
	_push(&"rim_fresnel_boost", rim_fresnel_boost)
	_push(&"rim_fresnel_power", rim_fresnel_power)
	_push(&"rim_fresnel_smoothness", rim_fresnel_smoothness)
	_push(&"rim_fresnel_mask_shadow", rim_fresnel_mask_shadow)
	_push(&"pattern_blend", pattern_blend)
	_push(&"pattern_uv_mode", pattern_uv_mode)
	_push(&"pattern_tiling", pattern_tiling)
	_push(&"pattern_amount", pattern_amount)
	_push(&"pattern_smoothness", pattern_smoothness)
	# El setter de este corre durante la carga, cuando las listas de materiales todavia estan vacias:
	# sin esta linea la sombra de nube nunca llegaba a nadie y el slider parecia no hacer nada.
	_apply_clouds_strength()

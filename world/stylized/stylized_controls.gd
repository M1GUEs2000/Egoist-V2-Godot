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

## Ruidos por defecto de los parches de color. Viven como const y no solo como default del export
## para poder volver a ellos cuando la escena guarda un null.
const DEFAULT_PATCH_NOISE2: Texture2D = preload("res://visual/grass_new/textures/albedo2_noise.tres")
const DEFAULT_PATCH_NOISE3: Texture2D = preload("res://visual/grass_new/textures/albedo3_noise.tres")

@export_group("Toon")
## Cantidad de bandas de luz en la direccional. Menos bandas = mas contraste de poster.
@export_range(2, 8, 1) var toon_steps: int = 8:
	set(value):
		toon_steps = value
		_push(&"toon_steps", value)
## Cuanto se rompe en trama la frontera entre banda y banda de la luz DIRECCIONAL. 0 = borde limpio.
@export_range(0.0, 1.0, 0.05) var toon_dither_width: float = 0.8:
	set(value):
		toon_dither_width = value
		_push(&"toon_dither_width", value)
		# El cesped tiene su propio shader pero tramA con los MISMOS valores: un solo grano en la
		# escena. Sin esto, subir el dither dejaba el piso tramado y el cesped con bandas limpias.
		_push_grass(&"toon_dither_width", value)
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
		_push(&"light_dither_width", value)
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
		if _grass != null:
			_grass.count = value
## Lado del cuadrado sembrado, en metros.
@export_range(1.0, 120.0, 1.0) var grass_area: float = 90.0:
	set(value):
		grass_area = value
		if _grass != null:
			_grass.area = value
## Tamaño de cada hoja.
@export var grass_blade_size: Vector2 = Vector2(1, 1):
	set(value):
		grass_blade_size = value
		if _grass != null:
			_grass.blade_size = value
## Cuanto varia el tamaño hoja a hoja. 0 = todas iguales.
@export_range(0.0, 1.0, 0.05) var grass_size_variation: float = 0.8:
	set(value):
		grass_size_variation = value
		if _grass != null:
			_grass.size_variation = value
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
		if _grass != null:
			_grass.flower_threshold = value
## Ancho del manchon de flores, en metros. Chico = flores sueltas; grande = ramos.
@export_range(0.5, 60.0, 0.5) var grass_flower_patch_size: float = 6.0:
	set(value):
		grass_flower_patch_size = value
		if _grass != null:
			_grass.flower_patch_size = value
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
@export_range(0.0, 4.0, 0.05) var sun_energy: float = 0.3:
	set(value):
		sun_energy = value
		if sun != null:
			sun.light_energy = value
## Color del sol. Arranca calido (1, 1, 0.79); enfrialo si no queres que amarillee el cesped.
@export var sun_color: Color = Color(0.97926337, 0.98754364, 0.8709547):
	set(value):
		sun_color = value
		if sun != null:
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

var _pixel_art: PixelArtViewport
var _grass: StylizedGrass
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

func _ready() -> void:
	_pixel_art = get_node_or_null(pixel_art_path) as PixelArtViewport
	_grass = get_node_or_null(grass_path) as StylizedGrass
	# Los setters corren durante la carga de la escena, cuando `materials` todavia puede estar vacio
	# y las luces sin resolver. Esta pasada deja todo consistente una vez que el arbol existe.
	_apply_all()
	if sun != null:
		sun.visible = sun_enabled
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
		_grass.count = grass_count
		_grass.area = grass_area
		_grass.blade_size = grass_blade_size
		_grass.size_variation = grass_size_variation
		_grass.flower_threshold = grass_flower_threshold
		_grass.flower_patch_size = grass_flower_patch_size
	_apply_grass_uniforms()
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

## Arma el cielo del Environment de la escena. No toca ningun recurso del pack: el
## PanoramaSkyMaterial se crea en memoria y solo apunta a la textura elegida, asi que los .tres de
## AllSky quedan intactos y una reimportacion no pisa nada.
func _apply_sky() -> void:
	if _environment == null:
		return
	var environment := _environment.environment
	if environment == null or environment.sky == null:
		return
	var texture: Texture2D = null
	if sky_enabled:
		var path := SKY_PANORAMAS[clampi(sky_preset, 0, SKY_PANORAMAS.size() - 1)]
		texture = load(path) as Texture2D
		if texture == null:
			# Sin textura el panorama sale NEGRO, que es peor que no haber tocado nada: mejor dejar el
			# procedural y avisar. Pasa si el pack quedo sin reimportar (los .import que trae son de
			# Godot 3 y apuntan a .stex, un formato que 4.x ya no lee).
			push_warning("StylizedControls: no se pudo cargar el panorama %s" % path)
	if texture != null:
		var panorama := environment.sky.sky_material as PanoramaSkyMaterial
		# Se reusa el material si ya es un panorama: crear uno nuevo por cada movimiento de slider
		# obliga a recompilar el cielo entero y el tuneo en vivo se vuelve un tironeo.
		if panorama == null:
			panorama = PanoramaSkyMaterial.new()
			environment.sky.sky_material = panorama
		if panorama.panorama != texture:
			panorama.panorama = texture
		panorama.energy_multiplier = sky_energy
	elif _procedural_sky_material != null:
		environment.sky.sky_material = _procedural_sky_material
	environment.sky_rotation = Vector3(0.0, deg_to_rad(sky_rotation), 0.0)
	environment.ambient_light_energy = ambient_energy

## El cesped no comparte el `_push` del toon: su material usa otro shader, con otros uniforms.
func _push_grass(name: StringName, value: Variant) -> void:
	if grass_material != null:
		grass_material.set_shader_parameter(name, value)
	# Comparte paleta/parches; forma y amplitud del arbol son propias.
	if name in [&"albedo1", &"albedo2", &"albedo3", &"dead_albedo1", &"dead_albedo2", &"dead_albedo3",
			&"albedo2_noise", &"albedo3_noise", &"albedo2_threshold", &"albedo3_threshold",
			&"albedo2_patch_size", &"albedo3_patch_size", &"random_variation", &"wind_velocity"]:
		for tree_material: ShaderMaterial in tree_materials:
			if tree_material != null:
				tree_material.set_shader_parameter(name, value)

func _apply_grass_material() -> void:
	if _grass != null:
		_grass.blade_material = grass_material
	_apply_grass_uniforms()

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
	# unico lugar que corre DESPUES de que grass_material quedo asignado.
	_push_grass(&"toon_dither_width", toon_dither_width)
	_push_grass(&"light_dither_pixel_size", light_dither_pixel_size)
	_push_grass(&"light_dither_pattern", light_dither_pattern)
	_push_grass(&"root_darkness", grass_root_darkness)
	_push_grass(&"tip_brightness", grass_tip_brightness)
	_push_grass(&"tip_color", grass_tip_color)
	_push_grass(&"wind_strength", grass_wind_strength)
	_push_grass(&"light_steps", float(grass_light_steps))
	_push_grass(&"random_variation", grass_random_variation)
	_push_grass(&"light_wrap", grass_light_wrap)
	_push_grass(&"light_color_amount", grass_light_color_amount)
	_push_grass(&"player_strength", grass_player_strength)
	_push_grass(&"player_radius", grass_player_radius)
	_push_grass(&"player_falloff_power", grass_player_falloff)

func _push(name: StringName, value: Variant) -> void:
	for material in materials:
		if material != null:
			material.set_shader_parameter(name, value)

func _apply_all() -> void:
	_push(&"toon_steps", toon_steps)
	_push(&"toon_dither_width", toon_dither_width)
	_push(&"light_dither_steps", light_dither_steps)
	_push(&"light_dither_width", light_dither_width)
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

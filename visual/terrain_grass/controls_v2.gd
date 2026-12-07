@tool
class_name ControlsV2 extends StylizedControls
## Todos los paneles anteriores, con el cesped conectado a TerrainGrass y su suelo.
## Heredar conserva las opciones de cielo, arboles, luces, niebla, pixelado y world_burn.

@export_group("Cielo - Movimiento")
## Velocidad horizontal de la PNG respecto a Cloud Speed. 0 fija, 1 misma velocidad UV,
## 0.7 mueve al 70 %. Los panoramas vivo y muerto comparten movimiento durante el viraje.
@export_range(0.0, 2.0, 0.01) var sky_motion_multiplier: float = 0.7:
	set(value):
		sky_motion_multiplier = value
		_apply_sky()

@export_group("Contornos")
## Material del postproceso PixelArtOutlinePost de esta escena.
@export var outline_material: ShaderMaterial:
	set(value):
		outline_material = value
		_apply_outline()

## Multiplica el color del borde: menos de 1 oscurece, 1 conserva, mas de 1 aclara.
@export_range(0.0, 3.0, 0.01) var outline_brightness: float = 1.3:
	set(value):
		outline_brightness = value
		_apply_outline()

## Intensidad del contorno: 0 lo apaga, 1 aplica todo el brillo elegido.
@export_range(0.0, 1.0, 0.01) var outline_strength: float = 0.85:
	set(value):
		outline_strength = value
		_apply_outline()

## Diferencia de profundidad entre pixeles que inicia un borde. Bajar detecta separaciones
## mas pequenas y siluetas lejanas; subir elimina bordes debiles. No se mide en metros.
@export_range(0.0001, 0.1, 0.0001) var outline_depth_threshold: float = 0.004:
	set(value):
		outline_depth_threshold = value
		_apply_outline()

## Cambio de orientacion entre pixeles que inicia un borde. Bajar revela curvas suaves
## (cilindros); subir conserva aristas fuertes (cajas). Muy bajo puede marcar demasiado detalle.
@export_range(0.0001, 1.0, 0.0001) var outline_normal_threshold: float = 0.22:
	set(value):
		outline_normal_threshold = value
		_apply_outline()

@export_group("Retro Custom Effect", "retro_")
## Activa el postproceso de color a pantalla completa.
@export var retro_enabled: bool = false:
	set(value):
		retro_enabled = value
		_apply_retro_effect()

## Mezcla entre la imagen original (0) y el filtro completo (1).
@export_range(0.0, 1.0, 0.01) var retro_strength: float = 1.0:
	set(value):
		retro_strength = value
		_apply_retro_effect()

## Amplitud del tramado Bayer. 0 deja solo la cuantizacion de color.
@export_range(0.0, 0.5, 0.005) var retro_dither_spread: float = 0.1:
	set(value):
		retro_dither_spread = value
		_apply_retro_effect()

## Resolucion por canal RGB. Menos pasos producen bandas mas marcadas.
@export_range(2, 64, 1) var retro_color_resolution: int = 8:
	set(value):
		retro_color_resolution = value
		_apply_retro_effect()

@export_group("Lluvia", "rain_")
## Activa la lluvia 3D con particulas GPU (tecnica Watt Interactive) alrededor de la camara.
@export var rain_enabled: bool = false:
	set(value):
		rain_enabled = value
		_apply_rain()

## Cantidad de gotas activas simultaneamente en el volumen de lluvia.
@export_range(50, 8000, 50) var rain_amount: int = 1000:
	set(value):
		rain_amount = maxi(value, 1)
		_apply_rain()

## Volumen (ancho, alto, profundidad en metros) donde nacen las gotas alrededor de la camara.
@export var rain_area_size: Vector3 = Vector3(30.0, 4.0, 30.0):
	set(value):
		rain_area_size = value
		_apply_rain()

## Altura en metros sobre la camara desde la que caen las gotas.
@export_range(1.0, 60.0, 0.5) var rain_height_offset: float = 16.0:
	set(value):
		rain_height_offset = value
		_apply_rain()

## Rapidez de caida de las gotas (m/s, velocidad terminal sin gravedad extra).
@export_range(2.0, 60.0, 0.5) var rain_fall_speed: float = 22.0:
	set(value):
		rain_fall_speed = value
		_apply_rain()

## Inclinacion horizontal XZ de la lluvia por viento (0,0 = vertical pura).
@export var rain_wind_tilt: Vector2 = Vector2.ZERO:
	set(value):
		rain_wind_tilt = value
		_apply_rain()

## Ancho maximo de cada gota en metros (RibbonTrailMesh con curva de gota).
@export_range(0.005, 0.3, 0.005) var rain_drop_width: float = 0.06:
	set(value):
		rain_drop_width = value
		_apply_rain()

## Duracion de la estela de cada gota en segundos (define el largo visual del trazo).
@export_range(0.01, 0.6, 0.01) var rain_trail_lifetime: float = 0.1:
	set(value):
		rain_trail_lifetime = value
		_apply_rain()

## Color y opacidad de las gotas de lluvia.
@export var rain_color: Color = Color(0.82, 0.88, 0.94, 0.65):
	set(value):
		rain_color = value
		_apply_rain()

## Activa colision GPU por heightfield para que la lluvia choque con techos y terreno.
@export var rain_collision_enabled: bool = true:
	set(value):
		rain_collision_enabled = value
		_apply_rain()

@export_group("Lineas de Viento", "wind_lines_")
## Activa las rafagas/lineas de viento 3D estilizadas (tecnica Nolkaloid) alrededor de la camara.
@export var wind_lines_enabled: bool = false:
	set(value):
		wind_lines_enabled = value
		_apply_wind_lines()

## Si esta prendido, toma la direccion horizontal del viento del cesped del panel.
@export var wind_lines_sync_grass_wind: bool = true:
	set(value):
		wind_lines_sync_grass_wind = value
		_apply_wind_lines()
		_apply_falling_leaves()

## Cantidad de lineas de viento activas simultaneamente en el volumen.
@export_range(1, 200, 1) var wind_lines_amount: int = 28:
	set(value):
		wind_lines_amount = maxi(value, 1)
		_apply_wind_lines()

## Volumen (ancho, alto, profundidad en metros) donde nacen las rafagas alrededor de la camara.
@export var wind_lines_area_size: Vector3 = Vector3(36.0, 10.0, 36.0):
	set(value):
		wind_lines_area_size = value
		_apply_wind_lines()

## Altura media en metros respecto a la camara donde fluyen las lineas de viento.
@export_range(-5.0, 40.0, 0.5) var wind_lines_height_offset: float = 3.5:
	set(value):
		wind_lines_height_offset = value
		_apply_wind_lines()

## Direccion horizontal XZ manual de las rafagas (usada cuando Sync Grass Wind esta apagado).
@export var wind_lines_direction: Vector2 = Vector2(1.0, 0.25):
	set(value):
		wind_lines_direction = value
		_apply_wind_lines()
		_apply_falling_leaves()

## Velocidad base de avance de las lineas de viento (m/s).
@export_range(1.0, 50.0, 0.5) var wind_lines_speed: float = 14.0:
	set(value):
		wind_lines_speed = value
		_apply_wind_lines()

## Amplitud de la ondulacion transversal de cada linea de viento.
@export_range(0.0, 4.0, 0.05) var wind_lines_wave_amplitude: float = 0.65:
	set(value):
		wind_lines_wave_amplitude = value
		_apply_wind_lines()

## Frecuencia de la ondulacion a lo largo de la vida de cada linea.
@export_range(0.0, 6.0, 0.05) var wind_lines_wave_frequency: float = 1.6:
	set(value):
		wind_lines_wave_frequency = value
		_apply_wind_lines()

## Intensidad del rizo/espiral estilizado en el tramo medio de la rafaga.
@export_range(0.0, 2.0, 0.05) var wind_lines_curl_strength: float = 0.35:
	set(value):
		wind_lines_curl_strength = value
		_apply_wind_lines()

## Ancho de la cinta de viento en metros (RibbonTrailMesh).
@export_range(0.02, 1.0, 0.01) var wind_lines_width: float = 0.14:
	set(value):
		wind_lines_width = value
		_apply_wind_lines()

## Duracion de la estela de cada rafaga en segundos (largo de la linea).
@export_range(0.1, 3.0, 0.05) var wind_lines_trail_lifetime: float = 0.65:
	set(value):
		wind_lines_trail_lifetime = value
		_apply_wind_lines()

## Color y opacidad base de las lineas de viento.
@export var wind_lines_color: Color = Color(0.92, 0.96, 1.0, 0.55):
	set(value):
		wind_lines_color = value
		_apply_wind_lines()

@export_group("Hojas Cayendo", "leaves_")
## Activa las hojas cayendo 3D con particulas GPU (tecnica tutorial + modos de arboles/viento).
@export var leaves_enabled: bool = false:
	set(value):
		leaves_enabled = value
		_apply_falling_leaves()

## Origen de las hojas: solo desde las copas de los arboles, arrastradas por el viento, o ambos.
@export_enum("Solo Arboles", "En el Viento", "Arboles y Viento") var leaves_mode: int = 0:
	set(value):
		leaves_mode = value
		_apply_falling_leaves()

## Sincroniza los 3 colores de hojas cayendo con el material de los arboles (M_Arbol_Hojas_Musgo).
@export var leaves_sync_tree_colors: bool = true:
	set(value):
		leaves_sync_tree_colors = value
		_apply_falling_leaves()

## Color manual de las hojas (solo se usa cuando Sync Tree Colors esta apagado).
@export var leaves_color: Color = Color.WHITE:
	set(value):
		leaves_color = value
		_apply_falling_leaves()

## Textura PNG de hoja (por defecto el atlas 4x2 de hojas individuales; acepta cualquier PNG).
@export var leaves_texture: Texture2D = preload("res://assets/textures/hojas/hojas_verde_atlas_128.png"):
	set(value):
		leaves_texture = value
		_apply_falling_leaves()

## Grilla (columnas, filas) de la textura: (4, 2) para atlas del proyecto, (1, 1) para PNG suelta.
@export var leaves_atlas_grid: Vector2i = Vector2i(4, 2):
	set(value):
		leaves_atlas_grid = Vector2i(maxi(value.x, 1), maxi(value.y, 1))
		_apply_falling_leaves()

## Malla 3D opcional por hoja (vacio = hoja procedural con curvatura ajustable).
@export var leaves_custom_mesh: Mesh = null:
	set(value):
		leaves_custom_mesh = value
		_apply_falling_leaves()

@export_subgroup("Hoja y Luz", "leaves_")
## Tamano medio de cada hoja en metros.
@export_range(0.05, 2.0, 0.01, "suffix:m") var leaves_size: float = 0.35:
	set(value):
		leaves_size = value
		_apply_falling_leaves()

## Curvatura 3D de la hoja procedural (0 = Quad plano del tutorial, 0.22 = hoja curvada).
@export_range(0.0, 0.6, 0.01) var leaves_curvature: float = 0.22:
	set(value):
		leaves_curvature = value
		_apply_falling_leaves()

## Color del backlight translucido para que la cara en sombra de la hoja no quede negra.
@export var leaves_backlight_color: Color = Color(0.85, 0.95, 0.72, 1.0):
	set(value):
		leaves_backlight_color = value
		_apply_falling_leaves()

## Intensidad de translucidez trasera (backlight).
@export_range(0.0, 2.5, 0.05) var leaves_backlight_strength: float = 0.75:
	set(value):
		leaves_backlight_strength = value
		_apply_falling_leaves()

## Amplitud del aleteo/cabeceo 3D de cada hoja al caer (0 = solo rotacion en eje Y).
@export_range(0.0, 1.5, 0.05) var leaves_flutter: float = 0.45:
	set(value):
		leaves_flutter = value
		_apply_falling_leaves()

@export_subgroup("Solo Arboles", "leaves_tree_")
## Cantidad de hojas cayendo simultaneamente desde las copas de los arboles cercanos.
@export_range(1, 2000, 5) var leaves_tree_amount: int = 80:
	set(value):
		leaves_tree_amount = maxi(value, 1)
		_apply_falling_leaves()

## Radio horizontal alrededor de la camara (m) dentro del cual los arboles sueltan hojas.
@export_range(10.0, 150.0, 1.0, "suffix:m") var leaves_tree_radius: float = 55.0:
	set(value):
		leaves_tree_radius = value
		_apply_falling_leaves()

## Empuje horizontal del viento sobre las hojas que caen de los arboles (0 = caida pura).
@export_range(0.0, 10.0, 0.1) var leaves_tree_wind_push: float = 1.5:
	set(value):
		leaves_tree_wind_push = value
		_apply_falling_leaves()

@warning_ignore("unused_private_class_variable")
@export_tool_button("Refrescar copas de arboles") var _leaves_tree_refresh_button: Callable:
	get:
		return _leaves_refresh_trees

@export_subgroup("En el Viento", "leaves_wind_")
## Cantidad de hojas arrastradas simultaneamente por el viento alrededor de la camara.
@export_range(1, 2000, 5) var leaves_wind_amount: int = 60:
	set(value):
		leaves_wind_amount = maxi(value, 1)
		_apply_falling_leaves()

## Volumen (ancho, alto, profundidad en metros) donde nacen las hojas en el viento.
@export var leaves_wind_area_size: Vector3 = Vector3(36.0, 12.0, 36.0):
	set(value):
		leaves_wind_area_size = value
		_apply_falling_leaves()

## Altura media en metros respecto a la camara para las hojas arrastradas por el viento.
@export_range(-5.0, 40.0, 0.5, "suffix:m") var leaves_wind_height_offset: float = 5.0:
	set(value):
		leaves_wind_height_offset = value
		_apply_falling_leaves()

## Si esta prendido, hereda la direccion del viento de las lineas de viento / cesped del panel.
@export var leaves_wind_sync_direction: bool = true:
	set(value):
		leaves_wind_sync_direction = value
		_apply_falling_leaves()

## Direccion horizontal XZ manual de las hojas en el viento (si Sync Direction esta apagado).
@export var leaves_wind_direction: Vector2 = Vector2(1.0, 0.25):
	set(value):
		leaves_wind_direction = value
		_apply_falling_leaves()

## Velocidad de arrastre horizontal de las hojas en el viento (m/s).
@export_range(0.5, 40.0, 0.5, "suffix:m/s") var leaves_wind_speed: float = 10.0:
	set(value):
		leaves_wind_speed = value
		_apply_falling_leaves()

@export_subgroup("Fisica", "leaves_")
## Tiempo de vida de cada hoja en segundos (tutorial: 10 s).
@export_range(1.0, 25.0, 0.5, "suffix:s") var leaves_lifetime: float = 10.0:
	set(value):
		leaves_lifetime = value
		_apply_falling_leaves()

## Gravedad vertical de las hojas en m/s^2 (tutorial: -7, mas livianas que un cuerpo rigido).
@export_range(-20.0, 0.0, 0.1) var leaves_gravity: float = -7.0:
	set(value):
		leaves_gravity = value
		_apply_falling_leaves()

## Velocidad inicial minima al soltarse la hoja (tutorial: 5).
@export_range(0.0, 30.0, 0.5) var leaves_initial_velocity_min: float = 5.0:
	set(value):
		leaves_initial_velocity_min = value
		_apply_falling_leaves()

## Velocidad inicial maxima al soltarse la hoja (tutorial: 10).
@export_range(0.0, 30.0, 0.5) var leaves_initial_velocity_max: float = 10.0:
	set(value):
		leaves_initial_velocity_max = value
		_apply_falling_leaves()

## Velocidad angular maxima de giro en grados/s (tutorial: 120, con Rotate Y activo).
@export_range(0.0, 360.0, 5.0) var leaves_angular_velocity: float = 120.0:
	set(value):
		leaves_angular_velocity = value
		_apply_falling_leaves()

## Resistencia minima al aire / damping (tutorial: 5).
@export_range(0.0, 20.0, 0.1) var leaves_damping_min: float = 5.0:
	set(value):
		leaves_damping_min = value
		_apply_falling_leaves()

## Resistencia maxima al aire / damping (tutorial: 7).
@export_range(0.0, 20.0, 0.1) var leaves_damping_max: float = 7.0:
	set(value):
		leaves_damping_max = value
		_apply_falling_leaves()

## Aceleracion lineal maxima (tutorial: 6, evita que queden suspendidas quietas).
@export_range(0.0, 20.0, 0.1) var leaves_linear_accel: float = 6.0:
	set(value):
		leaves_linear_accel = value
		_apply_falling_leaves()

## Activa la turbulencia de viento (tutorial: activada).
@export var leaves_turbulence_enabled: bool = true:
	set(value):
		leaves_turbulence_enabled = value
		_apply_falling_leaves()

## Fuerza del ruido de turbulencia (tutorial: 20).
@export_range(0.0, 50.0, 0.5) var leaves_turbulence_strength: float = 20.0:
	set(value):
		leaves_turbulence_strength = value
		_apply_falling_leaves()

## Escala espacial del ruido de turbulencia (tutorial: 9).
@export_range(0.5, 30.0, 0.5) var leaves_turbulence_scale: float = 9.0:
	set(value):
		leaves_turbulence_scale = value
		_apply_falling_leaves()

## Activa colision GPU contra terreno y techos para que las hojas apoyen en el suelo.
@export var leaves_collision_enabled: bool = false:
	set(value):
		leaves_collision_enabled = value
		_apply_falling_leaves()

@export_group("Cesped GPU - Cobertura y LOD")
## Solo editor: desmarcado, el cesped no se dibuja ni se rearma al esculpir el Terrain3D (mas
## fluido). En el juego sale siempre. Lo reenvia a CespedGPU.editor_preview.
@export var grass_editor_preview: bool = true:
	set(value):
		grass_editor_preview = value
		_apply_grass_editor_preview()

## Aplica al cesped y suelo las sombras de nubes del panel. Apagado conserva el look actual.
@export var grass_clouds_enabled: bool = false:
	set(value):
		grass_clouds_enabled = value
		_push_grass(&"cloud_shadow_strength", cloud_shadow_strength)

## Mismo Resource de Terreno/CespedGPU: densidad, alcance, pendiente, LOD y anti-canto.
## Count/Area/Blade Size del panel anterior tambien actualizan este recurso.
@export var grass_gpu_settings: TerrainGrassTuning:
	set(value):
		if grass_gpu_settings != null and grass_gpu_settings.changed.is_connected(_on_gpu_settings_changed):
			grass_gpu_settings.changed.disconnect(_on_gpu_settings_changed)
		grass_gpu_settings = value
		if grass_gpu_settings != null:
			grass_gpu_settings.changed.connect(_on_gpu_settings_changed)
		if _panel_ready:
			_on_gpu_settings_changed()

# Arboles con hojas (visual/arboles_hojas/). Estos sliders NO guardan nada en la escena: leen y
# escriben directo los materiales y tunings de abajo, que siguen siendo la fuente de verdad (el
# ArbolBosque y la SombraFalsaArboles usan los mismos .tres por preload). Reemplazan al grupo
# "Arboles" heredado, que era de los arboles estilizados viejos y aca queda oculto.
@export_group("Arboles", "arbol_")
@export_subgroup("Hojas", "arbol_")
## Multiplica el color del atlas de hojas (color 1).
@export var arbol_hojas_tint: Color:
	get:
		return _arbol_param(_arbol_hojas, &"tint", Color.WHITE)
	set(v):
		_arbol_set_param(_arbol_hojas, &"tint", v)
## Brillo del primer color de hojas (valores > 1 aclaran mas alla de la textura base).
@export_range(0.0, 4.0, 0.05) var arbol_hojas_tint_brillo: float:
	get:
		return _arbol_param(_arbol_hojas, &"tint_brightness", 1.0)
	set(v):
		_arbol_set_param(_arbol_hojas, &"tint_brightness", v)
## Segundo color aleatorio de hojas por arbol.
@export var arbol_hojas_tint_2: Color:
	get:
		return _arbol_param(_arbol_hojas, &"tint_2", Color(0.95, 0.82, 0.45, 1.0))
	set(v):
		_arbol_set_param(_arbol_hojas, &"tint_2", v)
## Brillo del segundo color de hojas.
@export_range(0.0, 4.0, 0.05) var arbol_hojas_tint_2_brillo: float:
	get:
		return _arbol_param(_arbol_hojas, &"tint_2_brightness", 1.0)
	set(v):
		_arbol_set_param(_arbol_hojas, &"tint_2_brightness", v)
## Tercer color aleatorio de hojas por arbol.
@export var arbol_hojas_tint_3: Color:
	get:
		return _arbol_param(_arbol_hojas, &"tint_3", Color(0.55, 0.85, 0.58, 1.0))
	set(v):
		_arbol_set_param(_arbol_hojas, &"tint_3", v)
## Brillo del tercer color de hojas.
@export_range(0.0, 4.0, 0.05) var arbol_hojas_tint_3_brillo: float:
	get:
		return _arbol_param(_arbol_hojas, &"tint_3_brightness", 1.0)
	set(v):
		_arbol_set_param(_arbol_hojas, &"tint_3_brightness", v)
## 0 = tinte multiplicativo sobre el atlas original; 1 = recolorea desde luminancia aclarada.
@export_range(0.0, 1.0, 0.05) var arbol_hojas_recolor: float:
	get:
		return _arbol_param(_arbol_hojas, &"tint_recolor", 1.0)
	set(v):
		_arbol_set_param(_arbol_hojas, &"tint_recolor", v)
## Si cada arbol elige al azar entre los 3 colores (apagado = todos usan el color 1).
@export var arbol_hojas_colores_aleatorios: bool:
	get:
		return _arbol_param(_arbol_hojas, &"use_random_tints", true)
	set(v):
		_arbol_set_param(_arbol_hojas, &"use_random_tints", v)
## Medio lado de cada hoja en metros.
@export_range(0.1, 3.0, 0.01, "suffix:m") var arbol_hojas_tamano: float:
	get:
		return _arbol_param(_arbol_hojas, &"leaf_half_size", 0.6)
	set(v):
		_arbol_set_param(_arbol_hojas, &"leaf_half_size", v)
## Escalones de luz de la copa (1 = plano).
@export_range(1.0, 10.0, 1.0) var arbol_hojas_escalones_luz: float:
	get:
		return _arbol_param(_arbol_hojas, &"light_steps", 5.0)
	set(v):
		_arbol_set_param(_arbol_hojas, &"light_steps", v)
## Cuanto cabecea cada hoja con el viento.
@export_range(0.0, 2.0, 0.01) var arbol_hojas_flexion: float:
	get:
		return _arbol_param(_arbol_hojas, &"leaf_bend_amount", 0.7)
	set(v):
		_arbol_set_param(_arbol_hojas, &"leaf_bend_amount", v)
@export_range(0.0, 2.0, 0.01) var arbol_hojas_viento_fuerza: float:
	get:
		return _arbol_param(_arbol_hojas, &"wind_strength", 0.4)
	set(v):
		_arbol_set_param(_arbol_hojas, &"wind_strength", v)
@export_range(0.0, 1.0, 0.005) var arbol_hojas_viento_velocidad: float:
	get:
		return _arbol_param(_arbol_hojas, &"wind_speed", 0.075)
	set(v):
		_arbol_set_param(_arbol_hojas, &"wind_speed", v)

@export_subgroup("Tronco", "arbol_")
@export var arbol_tronco_tint: Color:
	get:
		return _arbol_param(_arbol_tronco, &"tint", Color.WHITE)
	set(v):
		_arbol_set_param(_arbol_tronco, &"tint", v)
@export_range(1.0, 10.0, 1.0) var arbol_tronco_escalones_luz: float:
	get:
		return _arbol_param(_arbol_tronco, &"light_steps", 4.0)
	set(v):
		_arbol_set_param(_arbol_tronco, &"light_steps", v)
## Metros que se corre la punta hacia el sol. Se aplica a hojas y tronco juntos (si no, la copa se
## despega de las ramas).
@export_range(0.0, 5.0, 0.05, "suffix:m") var arbol_inclinacion_sol: float:
	get:
		return _arbol_param(_arbol_hojas, &"lean_amount", 1.8)
	set(v):
		_arbol_set_param(_arbol_hojas, &"lean_amount", v)
		_arbol_set_param(_arbol_tronco, &"lean_amount", v)

@export_subgroup("LOD de hojas", "arbol_")
## Hasta esta distancia se ven todas las hojas.
@export_range(0.0, 200.0, 0.5, "suffix:m") var arbol_lod_inicio: float:
	get:
		return _arbol_param(_arbol_hojas, &"lod_start", 15.0)
	set(v):
		_arbol_set_param(_arbol_hojas, &"lod_start", v)
## Distancias de los tres cortes de raleo.
@export var arbol_lod_distancias: Vector3:
	get:
		return _arbol_param(_arbol_hojas, &"lod_distances", Vector3(28.0, 48.0, 90.0))
	set(v):
		_arbol_set_param(_arbol_hojas, &"lod_distances", v)
## Fraccion de hojas que queda en cada corte (0..1).
@export var arbol_lod_conservar: Vector3:
	get:
		return _arbol_param(_arbol_hojas, &"lod_keep", Vector3(0.5, 0.25, 0.12))
	set(v):
		_arbol_set_param(_arbol_hojas, &"lod_keep", v)
## Que tan gradual se va cada hoja (mas alto = se disuelve a lo largo de mas metros).
@export_range(0.0, 1.0, 0.005) var arbol_lod_suavidad: float:
	get:
		return _arbol_param(_arbol_hojas, &"lod_softness", 0.04)
	set(v):
		_arbol_set_param(_arbol_hojas, &"lod_softness", v)
## Hasta cuanto crecen las hojas que quedan para tapar el hueco.
@export_range(1.0, 4.0, 0.01) var arbol_lod_ancho_max: float:
	get:
		return _arbol_param(_arbol_hojas, &"max_width", 1.8)
	set(v):
		_arbol_set_param(_arbol_hojas, &"max_width", v)
## Encendido: la hoja que se va se disuelve en trama (como el cesped). Apagado: se encoge.
@export var arbol_lod_dither: bool:
	get:
		return _arbol_param(_arbol_hojas, &"lod_dither", true)
	set(v):
		_arbol_set_param(_arbol_hojas, &"lod_dither", v)
@export_range(1.0, 8.0, 1.0) var arbol_lod_dither_pixel: float:
	get:
		return _arbol_param(_arbol_hojas, &"dither_pixel_size", 1.0)
	set(v):
		_arbol_set_param(_arbol_hojas, &"dither_pixel_size", v)

@export_subgroup("Sombras", "arbol_")
## Si el bosque proyecta sombra real.
@export var arbol_sombra_real: bool:
	get:
		return _arbol_bosque.cast_shadows
	set(v):
		_arbol_bosque.cast_shadows = v
		_arbol_guardar(_arbol_bosque)
## Donde termina la sombra real (y queda entera la falsa).
@export_range(0.0, 200.0, 1.0, "suffix:m") var arbol_sombra_distancia: float:
	get:
		return _arbol_bosque.shadow_distance
	set(v):
		_arbol_bosque.shadow_distance = v
		_arbol_guardar(_arbol_bosque)
## Metros del cruce: la real se disuelve en trama mientras la falsa aparece.
@export_range(0.0, 60.0, 0.5, "suffix:m") var arbol_sombra_transicion: float:
	get:
		return _arbol_sombra.transicion
	set(v):
		_arbol_sombra.transicion = v
		_arbol_guardar(_arbol_sombra)
## Oscuridad de la sombra falsa (0 = apagada; tambien apaga el fundido de la real).
@export_range(0.0, 1.0, 0.01) var arbol_sombra_falsa_fuerza: float:
	get:
		return _arbol_sombra.fuerza
	set(v):
		_arbol_sombra.fuerza = v
		_arbol_guardar(_arbol_sombra)
## Tamano de la mancha falsa respecto de la copa.
@export_range(0.2, 2.0, 0.01) var arbol_sombra_falsa_radio: float:
	get:
		return _arbol_sombra.escala_radio
	set(v):
		_arbol_sombra.escala_radio = v
		_arbol_guardar(_arbol_sombra)
## Parte de la mancha falsa que queda llena; el resto se difumina al borde.
@export_range(0.0, 1.0, 0.01) var arbol_sombra_falsa_nucleo: float:
	get:
		return _arbol_sombra.nucleo
	set(v):
		_arbol_sombra.nucleo = v
		_arbol_guardar(_arbol_sombra)

@export_subgroup("Plantado", "arbol_")
## Cantidad objetivo de arboles a plantar dentro del radio (si no caben por separacion, planta los que entren).
@export_range(0, 1500, 1) var arbol_plantado_cantidad: int:
	get:
		var p := _arbol_plantador()
		return p.cantidad if p != null else 300
	set(v):
		var p := _arbol_plantador()
		if p != null:
			p.cantidad = v
## Radio del area circular donde se plantan los arboles (m).
@export_range(10.0, 500.0, 1.0, "suffix:m") var arbol_plantado_radio: float:
	get:
		var p := _arbol_plantador()
		return p.radio if p != null else 150.0
	set(v):
		var p := _arbol_plantador()
		if p != null:
			p.radio = v
## Distancia minima entre troncos plantados (m). Bajarlo permite meter mas arboles en el mismo area.
@export_range(1.0, 40.0, 0.5, "suffix:m") var arbol_plantado_separacion: float:
	get:
		var p := _arbol_plantador()
		return p.separacion_min if p != null else 9.0
	set(v):
		var p := _arbol_plantador()
		if p != null:
			p.separacion_min = v
## Semilla del reparto aleatorio de arboles.
@export var arbol_plantado_semilla: int:
	get:
		var p := _arbol_plantador()
		return p.semilla if p != null else 1
	set(v):
		var p := _arbol_plantador()
		if p != null:
			p.semilla = v
@warning_ignore("unused_private_class_variable")
## Getter y no inicializador: al recargar el script con la escena abierta, el editor no vuelve a
## correr los inicializadores y el boton queda en Nil ("Nil, but Callable was expected").
@export_tool_button("Plantar arboles") var _arbol_plantar_button: Callable:
	get:
		return _arbol_replantar
@warning_ignore("unused_private_class_variable")
@export_tool_button("Borrar plantados") var _arbol_borrar_button: Callable:
	get:
		return _arbol_borrar_plantados

var _arbol_hojas: ShaderMaterial = preload("res://assets/models/arboles_hojas/M_Arbol_Hojas_Musgo.tres")
var _arbol_tronco: ShaderMaterial = preload("res://assets/models/arboles_hojas/M_Arbol_Corteza_Musgo.tres")
var _arbol_bosque: ArbolBosqueTuning = preload("res://data/arbol_bosque_tuning.tres")
var _arbol_sombra: SombraFalsaArbolesTuning = preload("res://data/sombra_falsa_arboles_tuning.tres")
## Props del grupo "Arboles" heredado (arboles estilizados viejos): se ocultan en este panel.
const ARBOLES_VIEJOS: Array[StringName] = [
	&"tree_materials", &"tree_texture_scale", &"tree_alpha_threshold", &"tree_foliage_color",
	&"tree_color_strength", &"tree_fresnel_color", &"tree_fresnel_strength", &"tree_fresnel_power",
	&"tree_billboard_strength", &"tree_card_scale", &"tree_flip_normal", &"tree_wind_enabled",
	&"tree_wind_strength", &"tree_wind_speed", &"tree_wind_direction", &"tree_foliage_density",
]

const RETRO_EFFECT_SCENE: PackedScene = preload("res://visual/pixel_art/retro_custom_effect.tscn")
const RAIN_VFX_SCENE: PackedScene = preload("res://visual/weather/rain_vfx.tscn")
const WIND_LINES_VFX_SCENE: PackedScene = preload("res://visual/weather/wind_lines_vfx.tscn")
const FALLING_LEAVES_VFX_SCENE: PackedScene = preload("res://visual/weather/falling_leaves_vfx.tscn")

var _panel_ready: bool = false
var _geometry_guard: bool = false
var _ground_sync_pending: bool = false
var _retro_effect: CanvasLayer
var _retro_material: ShaderMaterial
var _rain_vfx: RainVfx
var _wind_lines_vfx: WindLinesVfx
var _falling_leaves_vfx: FallingLeavesVfx
var _grass_wind_velocity: Vector2 = Vector2(1.0, 0.25)

func _ready() -> void:
	_panel_ready = true
	super()
	_apply_outline()
	_retro_effect = RETRO_EFFECT_SCENE.instantiate() as CanvasLayer
	var retro_pass: ColorRect = _retro_effect.get_node(^"ColorPass") as ColorRect
	_retro_material = retro_pass.material as ShaderMaterial
	add_child(_retro_effect)
	_apply_retro_effect()
	_rain_vfx = RAIN_VFX_SCENE.instantiate() as RainVfx
	add_child(_rain_vfx)
	_apply_rain()
	_wind_lines_vfx = WIND_LINES_VFX_SCENE.instantiate() as WindLinesVfx
	add_child(_wind_lines_vfx)
	_apply_wind_lines()
	_falling_leaves_vfx = FALLING_LEAVES_VFX_SCENE.instantiate() as FallingLeavesVfx
	add_child(_falling_leaves_vfx)
	_apply_falling_leaves()
	if _grass is TerrainGrass and grass_gpu_settings != null:
		(_grass as TerrainGrass).procedural_tuning = grass_gpu_settings
	_apply_grass_editor_preview()
	_schedule_ground_sync()

func _apply_grass_editor_preview() -> void:
	if _panel_ready and _grass is ProceduralGrass:
		(_grass as ProceduralGrass).editor_preview = grass_editor_preview

func _exit_tree() -> void:
	if grass_gpu_settings != null and grass_gpu_settings.changed.is_connected(_on_gpu_settings_changed):
		grass_gpu_settings.changed.disconnect(_on_gpu_settings_changed)

func _validate_property(property: Dictionary) -> void:
	var prop_name: String = property.name
	if prop_name.begins_with("arbol_"):
		# Proxy de los .tres de arboles: visible en el panel, sin copia en la escena.
		property.usage &= ~PROPERTY_USAGE_STORAGE
		return
	if StringName(prop_name) in ARBOLES_VIEJOS:
		# Se conserva lo guardado (la clase base lo sigue usando en otras escenas) pero no se muestra.
		property.usage = PROPERTY_USAGE_STORAGE
		return
	if prop_name == "Arboles" and (property.usage & PROPERTY_USAGE_GROUP) and property.hint_string == "":
		# Cabecera del grupo viejo (el nuevo trae prefijo "arbol_").
		property.usage = PROPERTY_USAGE_NONE
		return
	if property.name == "grass_count":
		property.hint_string = "0,2000000,500"
	elif property.name == "grass_area":
		property.hint_string = "40,328,16"
	elif property.name == "grass_path":
		property.hint_string = "Node3D"

func _arbol_param(mat: ShaderMaterial, param: StringName, fallback: Variant) -> Variant:
	var v: Variant = mat.get_shader_parameter(param)
	return fallback if v == null else v

func _arbol_set_param(mat: ShaderMaterial, param: StringName, value: Variant) -> void:
	mat.set_shader_parameter(param, value)
	_arbol_guardar(mat)
	if mat == _arbol_hojas and leaves_sync_tree_colors:
		_apply_falling_leaves()

var _arbol_por_guardar: Array[Resource] = []

## En el editor, el .tres se escribe a disco (una vez por frame aunque se arrastre el slider): un
## set desde script no marca el recurso como editado y el Ctrl+S de la escena no lo guardaria.
func _arbol_guardar(res: Resource) -> void:
	if not Engine.is_editor_hint() or not is_inside_tree():
		return
	if res in _arbol_por_guardar:
		return
	_arbol_por_guardar.append(res)
	if _arbol_por_guardar.size() == 1:
		_arbol_guardar_pendientes.call_deferred()

func _arbol_guardar_pendientes() -> void:
	for res: Resource in _arbol_por_guardar:
		ResourceSaver.save(res)
	_arbol_por_guardar.clear()

func _apply_outline() -> void:
	if outline_material == null:
		return
	outline_material.set_shader_parameter(&"outline_darkening", outline_brightness)
	outline_material.set_shader_parameter(&"outline_strength", outline_strength)
	outline_material.set_shader_parameter(&"depth_threshold", outline_depth_threshold)
	outline_material.set_shader_parameter(&"normal_threshold", outline_normal_threshold)

func _apply_retro_effect() -> void:
	if _retro_material == null:
		return
	_retro_material.set_shader_parameter(&"strength", retro_strength)
	_retro_material.set_shader_parameter(&"dither_spread", retro_dither_spread)
	_retro_material.set_shader_parameter(&"color_resolution", retro_color_resolution)
	_retro_effect.visible = retro_enabled and retro_strength > 0.0

func _apply_rain() -> void:
	if _rain_vfx == null:
		return
	_rain_vfx.apply_settings(
		rain_enabled,
		rain_amount,
		rain_area_size,
		rain_height_offset,
		rain_fall_speed,
		rain_wind_tilt,
		rain_drop_width,
		rain_trail_lifetime,
		rain_color,
		rain_collision_enabled
	)

func _apply_wind_lines() -> void:
	if _wind_lines_vfx == null:
		return
	var dir: Vector2 = _grass_wind_velocity if wind_lines_sync_grass_wind and _grass_wind_velocity.length_squared() > 0.0001 else wind_lines_direction
	_wind_lines_vfx.apply_settings(
		wind_lines_enabled,
		wind_lines_amount,
		wind_lines_area_size,
		wind_lines_height_offset,
		dir,
		wind_lines_speed,
		wind_lines_wave_amplitude,
		wind_lines_wave_frequency,
		wind_lines_curl_strength,
		wind_lines_width,
		wind_lines_trail_lifetime,
		wind_lines_color
	)

func _apply_falling_leaves() -> void:
	if _falling_leaves_vfx == null:
		return
	var synced_dir: Vector2 = _grass_wind_velocity if wind_lines_sync_grass_wind and _grass_wind_velocity.length_squared() > 0.0001 else wind_lines_direction
	var effective_dir: Vector2 = synced_dir if leaves_wind_sync_direction else leaves_wind_direction
	_falling_leaves_vfx.apply_settings({
		&"enabled": leaves_enabled,
		&"mode": leaves_mode,
		&"sync_tree_colors": leaves_sync_tree_colors,
		&"color": leaves_color,
		&"texture": leaves_texture,
		&"atlas_grid": leaves_atlas_grid,
		&"custom_mesh": leaves_custom_mesh,
		&"size": leaves_size,
		&"curvature": leaves_curvature,
		&"backlight_color": leaves_backlight_color,
		&"backlight_strength": leaves_backlight_strength,
		&"flutter": leaves_flutter,
		&"tree_amount": leaves_tree_amount,
		&"tree_radius": leaves_tree_radius,
		&"tree_wind_push": leaves_tree_wind_push,
		&"wind_amount": leaves_wind_amount,
		&"wind_area_size": leaves_wind_area_size,
		&"wind_height_offset": leaves_wind_height_offset,
		&"wind_direction": effective_dir,
		&"wind_speed": leaves_wind_speed,
		&"lifetime": leaves_lifetime,
		&"gravity": leaves_gravity,
		&"initial_velocity_min": leaves_initial_velocity_min,
		&"initial_velocity_max": leaves_initial_velocity_max,
		&"angular_velocity": leaves_angular_velocity,
		&"damping_min": leaves_damping_min,
		&"damping_max": leaves_damping_max,
		&"linear_accel": leaves_linear_accel,
		&"turbulence_enabled": leaves_turbulence_enabled,
		&"turbulence_strength": leaves_turbulence_strength,
		&"turbulence_scale": leaves_turbulence_scale,
		&"collision_enabled": leaves_collision_enabled,
		&"tree_tint_1": _arbol_param(_arbol_hojas, &"tint", Color.WHITE),
		&"tree_tint_1_brightness": _arbol_param(_arbol_hojas, &"tint_brightness", 1.0),
		&"tree_tint_2": _arbol_param(_arbol_hojas, &"tint_2", Color(0.95, 0.82, 0.45, 1.0)),
		&"tree_tint_2_brightness": _arbol_param(_arbol_hojas, &"tint_2_brightness", 1.0),
		&"tree_tint_3": _arbol_param(_arbol_hojas, &"tint_3", Color(0.55, 0.85, 0.58, 1.0)),
		&"tree_tint_3_brightness": _arbol_param(_arbol_hojas, &"tint_3_brightness", 1.0),
		&"tree_use_random_tints": _arbol_param(_arbol_hojas, &"use_random_tints", true),
		&"tree_tint_recolor": _arbol_param(_arbol_hojas, &"tint_recolor", 1.0),
	})

func _leaves_refresh_trees() -> void:
	if _falling_leaves_vfx != null:
		_falling_leaves_vfx.refresh_trees()

func _apply_sky() -> void:
	super()
	if _environment == null or _environment.environment == null or _environment.environment.sky == null:
		return
	var material: ShaderMaterial = _environment.environment.sky.sky_material as ShaderMaterial
	if material != null and material.shader == CAMPO_SKY_SHADER:
		material.set_shader_parameter(&"sky_motion_multiplier", sky_motion_multiplier)

func _apply_grass_geometry() -> void:
	if not _panel_ready or _geometry_guard or _grass == null or grass_gpu_settings == null:
		return
	_geometry_guard = true
	var radius: float = clampf((grass_area - 8.0) * 0.5, 16.0, 160.0)
	var side: float = ceilf(radius / 8.0) * 16.0 + 8.0
	grass_gpu_settings.coverage_radius = radius
	grass_gpu_settings.density = maxf(0.0, float(grass_count) / (side * side))
	grass_gpu_settings.tuft_size = grass_blade_size
	_grass.size_variation = grass_size_variation
	_geometry_guard = false

func _on_gpu_settings_changed() -> void:
	if not _panel_ready or _geometry_guard or grass_gpu_settings == null:
		return
	_geometry_guard = true
	var side: float = ceilf(grass_gpu_settings.coverage_radius / 8.0) * 16.0 + 8.0
	grass_area = side
	grass_count = roundi(side * side * grass_gpu_settings.density)
	grass_blade_size = grass_gpu_settings.tuft_size
	var terrain_grass: TerrainGrass = _grass as TerrainGrass
	if terrain_grass != null and terrain_grass.procedural_tuning != grass_gpu_settings:
		terrain_grass.procedural_tuning = grass_gpu_settings
	_geometry_guard = false
	notify_property_list_changed()

func _push_grass(param: StringName, value: Variant) -> void:
	# El padre mantiene el enlace de paleta con los arboles. Los aliases apuntan a uniforms reales.
	super(param, value)
	if grass_material == null:
		return
	match param:
		&"wind_velocity":
			var wind: Vector2 = value
			_grass_wind_velocity = wind
			grass_material.set_shader_parameter(&"wind_direction", Vector3(wind.x, 0.0, wind.y))
			if wind_lines_sync_grass_wind:
				_apply_wind_lines()
			if leaves_wind_sync_direction:
				_apply_falling_leaves()
		&"mask_threshold":
			grass_material.set_shader_parameter(&"alpha_threshold", value)
		&"light_dither_pixel_size":
			grass_material.set_shader_parameter(&"dither_pixel_size", value)
		&"light_dither_pattern":
			grass_material.set_shader_parameter(&"dither_pattern", value)
		&"cloud_shadow_strength":
			grass_material.set_shader_parameter(param, value if grass_clouds_enabled else 0.0)
		&"color_patch_size", &"albedo2_patch_size", &"albedo3_patch_size":
			var scale: float = maxf(grass_color_patch_size, 1.0) / 57.0
			grass_material.set_shader_parameter(&"albedo2_patch_size", grass_patch2_size * scale)
			grass_material.set_shader_parameter(&"albedo3_patch_size", grass_patch3_size * scale)
	_schedule_ground_sync()

func _apply_grass_uniforms() -> void:
	super()
	_apply_grass_flowers()

func _apply_dither() -> void:
	super()
	_push_grass(&"point_light_dither", point_light_dither)
	_push_grass(&"light_dither_width", light_dither_width)

func _apply_grass_flowers() -> void:
	if grass_material != null:
		grass_material.set_shader_parameter(&"flower_threshold", grass_flower_threshold)
		grass_material.set_shader_parameter(&"flower_patch_size", grass_flower_patch_size)

func _schedule_ground_sync() -> void:
	if not _panel_ready or not is_inside_tree() or _ground_sync_pending:
		return
	_ground_sync_pending = true
	_sync_ground.call_deferred()

func _sync_ground() -> void:
	_ground_sync_pending = false
	if _grass is TerrainGrass:
		(_grass as TerrainGrass).refresh_ground_palette()

func _arbol_plantador() -> PlantadorArboles:
	if not is_inside_tree():
		return null
	var direct := get_node_or_null(NodePath("../../Terreno/PlantadorArboles")) as PlantadorArboles
	if direct != null:
		return direct
	var root: Node = get_tree().edited_scene_root if Engine.is_editor_hint() else get_tree().current_scene
	if root == null:
		return null
	return _buscar_plantador(root)

static func _buscar_plantador(node: Node) -> PlantadorArboles:
	if node is PlantadorArboles:
		return node as PlantadorArboles
	for child: Node in node.get_children():
		var found := _buscar_plantador(child)
		if found != null:
			return found
	return null

func _arbol_replantar() -> void:
	var p := _arbol_plantador()
	if p == null:
		push_warning("ControlsV2: no se encontro PlantadorArboles en la escena")
		return
	p.plantar()
	_arbol_rehornear_sombras(p)
	_leaves_refresh_trees()

func _arbol_borrar_plantados() -> void:
	var p := _arbol_plantador()
	if p == null:
		return
	p.borrar()
	if p.destino != null and p.destino.has_method("rebuild"):
		p.destino.call("rebuild")
	_arbol_rehornear_sombras(p)
	_leaves_refresh_trees()

func _arbol_rehornear_sombras(plantador: PlantadorArboles) -> void:
	if plantador == null or plantador.get_parent() == null:
		return
	for sib: Node in plantador.get_parent().get_children():
		if sib.has_method("hornear"):
			sib.call("hornear")
			return

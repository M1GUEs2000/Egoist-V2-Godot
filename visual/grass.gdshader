shader_type spatial;
// Cesped de ejemplo (H1, greybox): quads billboard en MultiMesh con viento en espacio de mundo
// (dos muestras de ruido divergentes, ver wind_noise()), falsa perspectiva y reaccion a la
// posicion del jugador. Tecnica inspirada en el paquete BinbunGrass (assets/BinbunGrass/), pero
// reescrita para:
//   - Compartir la MISMA iluminacion que el resto del greybox (bandas + dithering Bayer de
//     pixel_toon_light.gdshaderinc) en vez de un toon propio — la razon es la misma que dejo
//     escrita world_burn.gdshader: dos modelos de luz en el mismo frame no matchean.
//   - No depender de texturas de ruido en disco: usa el ruido de valor procedural que ya trae el
//     include compartido (regla de la boveda: placeholder procedural hasta H3).
//   - Cortar la silueta con el mismo Bayer 4x4 que ya usan las luces puntuales del pixel_toon,
//     asi el grano del dithering es UNO SOLO para toda la escena. Al discardear en vez de blend
//     alpha real, tambien evita el problema clasico de orden de dibujado entre briznas
//     superpuestas.
//
// Contrato de color: living_grass_primary/secondary y dead_grass_primary/secondary NO se tunean
// aca a mano — salen de data/world_visual_tuning.tres (WorldVisualTuning) y los empuja
// visual/world_visual.gd (_push_palettes), igual que la paleta de cielo y mar.
//
// A DIFERENCIA de cielo y mar (que viran por TIEMPO con el global world_blend, ver
// visual/world_visual.gd: no tienen una posicion contra la que medir un frente), el cesped SI
// tiene posicion real, igual que el GridMap y las piezas de Structures — asi que vira por
// POSICION, leyendo los mismos globals que visual/world_burn.gdshader (burn_origin/radius/world,
// ver su comentario de cabecera para el contrato completo). El frente de la onda pasa por el
// cesped exactamente igual que por el piso: sin esto, un parche lejos del origen del switch
// cambiaba de color en el mismo instante que uno pegado al trigger, desincronizado del barrido
// que se ve en el suelo. Reusa pixel_toon_value_noise (misma funcion que burn_noise en
// world_burn.gdshader) para la erosion del filo, asi el patron de "lenguetas" calza sin costura
// entre el piso y el cesped que lo cubre.
//
// player_position lo empuja visual/grass_patch.gd desde la posicion real del jugador (grupo
// "player"). Sin un GrassPatch en la escena queda en su default lejano y el cesped no reacciona
// a nadie.
render_mode cull_disabled, specular_disabled;

#include "res://visual/pixel_art/shaders/pixel_toon_light.gdshaderinc"

group_uniforms Shape;
uniform sampler2D shape_atlas : hint_default_black;
// Briznas por lado del atlas (2 = grilla 2x2 = 4 variantes). El paquete BinbunGrass trae 4.
uniform int atlas_grid : hint_range(1, 4, 1) = 2;
uniform float alpha_dither_pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;
// La textura del paquete es un degradado gris SUAVE (nucleo blanco -> negro), no una silueta
// binaria. Sin afilarlo antes del dither, TODO ese degradado cae dentro de la zona de Bayer y se
// ve punteado de punta a punta. shape_threshold elige donde cae el borde de la brizna dentro de
// ese degradado; shape_softness es el ANCHO de la franja que queda con dither (bajarlo angosta
// la franja punteada a un borde fino; en 0 el corte queda practicamente duro, sin grano).
uniform float shape_threshold : hint_range(0.0, 1.0, 0.01) = 0.3;
uniform float shape_softness : hint_range(0.0, 0.5, 0.005) = 0.06;

group_uniforms Colors;
// Los 4 de abajo los pisa visual/world_visual.gd con data/world_visual_tuning.tres; los defaults
// solo importan si este material se usa suelto, sin WorldVisual en la escena.
uniform vec4 living_grass_primary : source_color = vec4(0.5176471, 0.7882353, 0.827451, 1.0);
uniform vec4 living_grass_secondary : source_color = vec4(0.3372549, 0.61960787, 0.44313726, 1.0);
uniform vec4 dead_grass_primary : source_color = vec4(0.023529412, 0.6431373, 0.6117647, 1.0);
uniform vec4 dead_grass_secondary : source_color = vec4(0.11372549, 0.25490198, 0.35686275, 1.0);
// Tamano de los parches de color en metros de mundo (inverso, mismo criterio que
// cloud_shadow_tiling en pixel_toon_light): mas bajo = parches mas grandes.
uniform float patch_noise_scale : hint_range(0.01, 0.5, 0.01) = 0.08;
// Probabilidad de que una brizna suelta salte a un tono mas claro dentro de su parche, rompe la
// repeticion (ver "random_variation" en el video de referencia).
uniform float sparkle_chance : hint_range(0.0, 0.2, 0.005) = 0.02;

group_uniforms Burn;
// Mismo contrato que visual/world_burn.gdshader: los setea WorldScan una vez por frame. En
// reposo burn_radius vale 1e9 (default en project.godot > shader_globals), o sea todo el cesped
// cae "adentro" y se pinta directo con la paleta de burn_world, sin filo ni barrido.
global uniform vec3 burn_origin;
global uniform float burn_radius;
global uniform int burn_world;
global uniform vec4 burn_color;
// Ancho del filo encendido, en metros. Mismo criterio que burn_edge en world_burn.gdshader; mas
// angosto que el del piso porque una brizna es un objeto chico y un filo ancho se ve como una
// nube de color en vez de un frente.
uniform float burn_edge : hint_range(0.05, 4.0, 0.05) = 0.8;
// Cuanto muerde el ruido al frente, en metros. Mismo criterio que burn_erosion.
uniform float burn_erosion : hint_range(0.0, 4.0, 0.1) = 1.2;
uniform float burn_erosion_scale : hint_range(0.01, 1.0, 0.01) = 0.14;
// Brillo del filo sobre el cesped cuando el frente lo cruza.
uniform float burn_heat : hint_range(0.0, 12.0, 0.1) = 4.0;

group_uniforms Wind;
uniform vec2 wind_direction = vec2(1.0, 0.4);
uniform float wind_speed : hint_range(0.0, 2.0, 0.01) = 0.35;
uniform float wind_scale : hint_range(0.01, 0.5, 0.005) = 0.06;
// Angulo entre las dos muestras de ruido que arman el viento (ver wind_noise()): mas alto tarda
// mas en notarse el patron repetido.
uniform float wind_divergence_deg : hint_range(0.0, 60.0, 1.0) = 20.0;
uniform float wind_strength : hint_range(0.0, 2.0, 0.05) = 0.55;
// Piso del viento: en 0 hay instantes sin ninguna brisa (se ve muerto); subir mantiene siempre
// algo de movimiento.
uniform float wind_brightness : hint_range(0.0, 1.0, 0.01) = 0.1;
uniform float fake_perspective_strength : hint_range(0.0, 1.0, 0.01) = 0.35;

group_uniforms PlayerDisplacement;
// Muy lejos por defecto: sin GrassPatch empujando la posicion real, esto no reacciona a nadie.
uniform vec3 player_position = vec3(100000.0);
uniform float player_radius : hint_range(0.5, 10.0, 0.1) = 2.5;
uniform float player_falloff_power : hint_range(0.5, 6.0, 0.1) = 2.0;
uniform float player_strength : hint_range(0.0, 2.0, 0.05) = 1.0;

varying flat int v_id;
varying float v_perspective_scale;

// Numero grande e irracional (dos vueltas de circulo) para que la segunda muestra de wind_noise()
// no vuelva a alinearse con la primera en un ciclo corto. Mismo truco que describe el video.
const float GRASS_DIVERGE_SCALE = 6.2831853;

vec2 grass_rotate(vec2 v, float rad) {
	float c = cos(rad);
	float s = sin(rad);
	return vec2(v.x * c - v.y * s, v.x * s + v.y * c);
}

float grass_random(int index, int seed) {
	return fract(sin(float(index * 97 + seed) * 12.9898) * 43758.5453);
}

vec2 atlas_uv(vec2 uv, int index, int grid) {
	int tiles = grid * grid;
	int i = index % max(tiles, 1);
	float x = float(i % grid);
	float y = float(i / grid);
	vec2 tile_size = 1.0 / vec2(float(grid));
	return uv * tile_size + vec2(x, y) * tile_size;
}

// Dos muestras de ruido de valor divergiendo del viento principal por wind_divergence_deg, cada
// una a su propia escala/velocidad. Multiplicarlas (en vez de promediarlas) es lo que le da el
// caracter de rafaga: casi siempre cerca de 0 salvo cuando las dos coinciden arriba.
float wind_noise(vec3 world_pos) {
	vec2 dir = normalize(wind_direction);
	float div = radians(wind_divergence_deg);
	vec2 dir_a = grass_rotate(dir, div);
	vec2 dir_b = grass_rotate(dir, -div);
	float n_a = pixel_toon_value_noise(world_pos.xz * wind_scale + dir_a * TIME * wind_speed);
	float n_b = pixel_toon_value_noise(
			world_pos.xz * wind_scale * GRASS_DIVERGE_SCALE
			+ dir_b * TIME * wind_speed * GRASS_DIVERGE_SCALE);
	return clamp(n_a * n_b + wind_brightness, 0.0, 1.0);
}

void vertex() {
	// El billboard de mas abajo reemplaza la rotacion y escala visual del MODEL_MATRIX. Leemos la
	// escala antes de hacerlo, para que funcione tanto con GrassPatch como con Terrain3D, que
	// entrega las variaciones por instancia mediante su transform.
	float blade_width = length(MODEL_MATRIX[0].xyz);
	float blade_height = length(MODEL_MATRIX[1].xyz);
	VERTEX.x *= blade_width;
	VERTEX.y *= blade_height;

	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world = world_pos;
	v_node_position = pixel_toon_node_position(NODE_POSITION_VIEW, PROJECTION_MATRIX);
	v_id = INSTANCE_ID;

	// 0 en la base de la brizna, 1 en la punta: el viento y el push del jugador solo mueven la
	// punta, la base queda clavada al piso.
	float height_t = (1.0 - UV.y) * (1.0 - UV.y);

	float w = wind_noise(world_pos);
	vec2 wind_dir = normalize(wind_direction);
	vec3 wind_offset = vec3(wind_dir.x, 0.0, wind_dir.y) * w * height_t * wind_strength;

	vec2 to_blade = world_pos.xz - player_position.xz;
	float player_dist = length(to_blade);
	float player_mask = pow(
			clamp(1.0 - player_dist / max(player_radius, 0.001), 0.0, 1.0), player_falloff_power);
	vec2 away = player_dist > 0.001 ? to_blade / player_dist : vec2(0.0, 1.0);
	vec3 player_offset = vec3(away.x, 0.0, away.y) * player_mask * height_t * player_strength;

	vec3 total_offset = wind_offset + player_offset;

	// Billboard SOLO en el eje Y (cilindrico), no esferico como el resto de los VFX. Con la
	// camara isometrica fija del proyecto (pitch 30, ortogonal — ver CameraRig), un billboard
	// completo inclina TODAS las briznas el mismo angulo de pitch hacia camara: en vez de pasto
	// se ve una sola masa puntiaguda "peinada" hacia un lado. Manteniendo el up en Y mundo, la
	// brizna queda parada y solo gira en yaw para encarar la camara, como pasto real.
	vec3 billboard_forward = normalize(vec3(MAIN_CAM_INV_VIEW_MATRIX[2].x, 0.0, MAIN_CAM_INV_VIEW_MATRIX[2].z) + vec3(0.0001, 0.0, 0.0));
	vec3 billboard_up = vec3(0.0, 1.0, 0.0);
	vec3 billboard_right = normalize(cross(billboard_up, billboard_forward));
	mat4 billboard_matrix = mat4(
			vec4(billboard_right, 0.0),
			vec4(billboard_up, 0.0),
			vec4(billboard_forward, 0.0),
			MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * billboard_matrix;
	VERTEX += (VIEW_MATRIX * vec4(total_offset, 0.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);

	// Falsa perspectiva (ver VFX doc del video de referencia): solo cuando la camara mira casi de
	// frente a la direccion del viento — de canto la brizna ya gira sola y estirar el UV se nota
	// como un error, no como profundidad.
	vec3 camera_forward = -MAIN_CAM_INV_VIEW_MATRIX[2].xyz;
	float alignment = abs(dot(wind_dir, normalize(camera_forward.xz + vec2(0.0001))));
	v_perspective_scale = 1.0 + (w * 2.0 - 1.0) * height_t * alignment * fake_perspective_strength;
}

void fragment() {
	vec2 uv = UV;
	float half_x = (uv.x - 0.5) * v_perspective_scale;
	uv.x = clamp(half_x + 0.5, 0.0, 1.0);

	float shape = texture(shape_atlas, atlas_uv(uv, v_id, atlas_grid)).r;
	// Afila el degradado gris de la textura ANTES de ditherear: sin esto el Bayer se aplica sobre
	// toda la rampa (nucleo incluido) y se ve punteado de punta a punta. Con esto solo queda
	// grano en una franja fina alrededor del borde real de la brizna.
	float sharpened_shape = smoothstep(
			shape_threshold - shape_softness, shape_threshold + shape_softness, shape);
	float threshold = pixel_toon_bayer(FRAGCOORD.xy, alpha_dither_pixel_size);
	if (sharpened_shape < threshold) {
		discard;
	}

	float patch_t = pixel_toon_value_noise(v_world.xz * patch_noise_scale);
	if (grass_random(v_id, 3) < sparkle_chance) {
		patch_t = clamp(patch_t + 0.4, 0.0, 1.0);
	}
	vec3 living = mix(living_grass_primary.rgb, living_grass_secondary.rgb, patch_t);
	vec3 dead = mix(dead_grass_primary.rgb, dead_grass_secondary.rgb, patch_t);

	// Barrido por posicion, igual que world_burn.gdshader: adentro del frente (signed_edge < 0)
	// ya paso la onda, se pinta con la paleta de burn_world (el mundo destino); afuera todavia se
	// pinta con la del mundo viejo (el opuesto, porque solo hay dos mundos). sweep_t suaviza la
	// transicion en una franja de burn_edge metros a cada lado del filo.
	float eroded = distance(v_world, burn_origin)
			+ (pixel_toon_value_noise(v_world.xz * burn_erosion_scale) - 0.5) * burn_erosion;
	float signed_edge = eroded - burn_radius;
	float target_blend = float(burn_world);
	float source_blend = 1.0 - target_blend;
	float sweep_t = smoothstep(-burn_edge, burn_edge, -signed_edge);
	float local_world_blend = mix(source_blend, target_blend, sweep_t);

	ALBEDO = mix(living, dead, local_world_blend);
	ROUGHNESS = 1.0;

	// Filo encendido cuando el frente cruza esta brizna, mismo look que el piso: nucleo de calor
	// que se apaga sola a burn_edge metros del filo real. En reposo abs(signed_edge) es enorme y
	// esto queda en 0.
	float edge_glow = 1.0 - smoothstep(0.0, burn_edge, abs(signed_edge));
	EMISSION += burn_color.rgb * edge_glow * burn_heat;
}

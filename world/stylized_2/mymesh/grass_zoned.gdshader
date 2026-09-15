shader_type spatial;
render_mode cull_back;

// Mismo barrido de mundo que el resto de la escena: dead_* es la paleta del MUNDO MUERTO,
// no un tono de sombra. En reposo world_blend = 0 y la paleta viva se ve entera.
global uniform float world_blend;

uniform float wind_scale = 0.025;
uniform float wind_speed = 0.075;
uniform float wind_strength = 0.4;
uniform vec3 wind_direction = vec3(0.0, 0.0, 1.0);
uniform sampler2D wind_noise : filter_linear_mipmap;

// Paleta por zonas, calcada de la del cesped real (stylized_grass.gdshader):
// cada zona tiene su color vivo y su propio oscuro, en vez de un solo grass_color.
uniform vec4 albedo1 : source_color = vec4(0.52156866, 0.7529412, 0.6313726, 1.0);
uniform vec4 albedo2 : source_color = vec4(0.5176471, 0.7882353, 0.827451, 1.0);
uniform vec4 albedo3 : source_color = vec4(0.47058824, 0.7529412, 0.75686276, 1.0);
uniform vec4 dead_albedo1 : source_color = vec4(0.023529412, 0.6431373, 0.6117647, 1.0);
uniform vec4 dead_albedo2 : source_color = vec4(0.11372549, 0.25490198, 0.35686275, 1.0);
uniform vec4 dead_albedo3 : source_color = vec4(0.0627451, 0.4392157, 0.4862745, 1.0);
uniform sampler2D albedo2_noise : repeat_enable, filter_linear;
uniform sampler2D albedo3_noise : repeat_enable, filter_linear;
uniform float albedo2_patch_size : hint_range(0.5, 200.0, 0.1) = 76.0;
uniform float albedo3_patch_size : hint_range(0.5, 200.0, 0.1) = 64.7;
uniform float albedo2_threshold : hint_range(0.0, 1.0, 0.005) = 0.53;
uniform float albedo3_threshold : hint_range(0.0, 1.0, 0.005) = 0.59;
// La mata rara: que fraccion de las matas salta directo al parche de mas arriba (albedo3).
// Es el knob que siembra celeste donde el ruido de zona no cruza ningun umbral -- sin esto,
// una zona entera del mapa se queda en albedo1 y el cesped se lee de un solo verde.
uniform float random_variation : hint_range(0.0, 1.0, 0.001) = 0.31;
// A 0 la base NO se oscurece: el color de la zona sale plano y el unico agregado es el brillo
// de la punta. Subirlo vuelve a meter raiz oscura (el cesped real la usa; este no).
uniform float root_darkness : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tip_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float tip_brightness : hint_range(0.0, 1.0) = 0.3;
// Desde que ALTURA de la brizna empieza el brillo de punta. Arrancaba en 0.0, o sea el blanco
// se repartia por la carta ENTERA y lavaba el celeste a crema -- se leia como un cesped amarillo.
// Con 0.64 (el tip_glow_start del cesped real) solo se enciende el tercio de arriba y la base
// queda en el color plano de la zona, el MISMO que pinta ground_zoned.gdshader debajo.
uniform float tip_start : hint_range(0.0, 0.99, 0.01) = 0.64;

uniform sampler2D grass_alpha : source_color;
uniform float grass_bend_amount = 1.0;
uniform float sway_back : hint_range(0.0, 1.0, 0.01) = 1.0;
uniform float light_steps = 3.0;
// A 0 la luz directa (Sun/Fill/Rim) solo aporta brillo, sin tenir de su color; a 1 mancha con LIGHT_COLOR
// entero. Mismo mecanismo que light_color_amount en stylized_grass.gdshader.
uniform float light_color_amount : hint_range(0.0, 1.0, 0.05) = 1.0;
// Wrap + cuantizado en bandas, igual que stylized_grass.gdshader: sin esto la carta se va a negro
// de canto (Lambertiano liso) y el mismo albedo se LEE distinto porque no hay banda plana de toon.
uniform float light_wrap : hint_range(0.0, 1.0) = 0.5;
// Mismo uniform que ground_zoned.gdshader. Estaba clavado en 0.0, o sea espejo: la carta
// reflejaba el cielo calido y el albedo se lavaba a crema aunque el color fuera celeste.
uniform float outline_mask = 1.0;

varying vec3 node_pos_view;
// Origen de la MATA (no del vertice): el color de zona se decide una vez por instancia, igual
// que tuft_origin en stylized_grass.gdshader. Por vertice la misma carta salia en dos colores.
varying flat vec3 tuft_origin;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec4 CalculateWind(vec4 uv, float speed, vec3 rotate_direction, float uv_scale, float mip_level){

	// Scrolling Wind Noise
	vec3 noise_texture = textureLod(wind_noise, (uv.xz * uv_scale) - (speed * wind_direction.xz), mip_level).rgb;
	noise_texture = noise_texture * (1. + sway_back) - sway_back;

	// Vertex Displacement
	vec4 displace = vec4((noise_texture * rotate_direction) , 0.0);
	return displace;
}

void vertex() {
	// Varyings
	node_pos_view = NODE_POSITION_VIEW;

	// Wind Animation
	vec4 world_pos = MODEL_MATRIX * vec4(VERTEX, 1.0);
	tuft_origin = MODEL_MATRIX[3].xyz;
	float speed = TIME * wind_speed;
	float displace_ammount = wind_strength * grass_bend_amount;

	vec4 direction = normalize(VIEW_MATRIX * vec4(wind_direction, 0.0)); //rotate the billboard in the direction of the wind

	vec4 displace = CalculateWind(world_pos, speed, direction.xyz, wind_scale, 2.0);
	float uv_mask = 1. - UV.y;
	displace *= displace_ammount * uv_mask;

	// Billboard
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			vec4(normalize(cross(vec3(0.0, 1.0, 0.0), MAIN_CAM_INV_VIEW_MATRIX[2].xyz)), 0.0),
			vec4(0.0, 1.0, 0.0, 0.0),
			vec4(normalize(cross(MAIN_CAM_INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0),
			MODEL_MATRIX[3]);

	// Billboard Keep Scale: Enabled
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);

	VERTEX += displace.rgb;
}

void fragment() {
	// Zona por MATA: misma logica que el cesped real (albedo2/3_noise + threshold sobre tuft_origin).
	float n2 = texture(albedo2_noise, tuft_origin.xz / max(albedo2_patch_size, 0.01)).r;
	float n3 = texture(albedo3_noise, tuft_origin.xz / max(albedo3_patch_size, 0.01)).r;
	vec3 live = albedo1.rgb;
	vec3 dead = dead_albedo1.rgb;
	if (n2 > albedo2_threshold) { live = albedo2.rgb; dead = dead_albedo2.rgb; }
	if (n3 > albedo3_threshold) { live = albedo3.rgb; dead = dead_albedo3.rgb; }
	// La mata rara salta al parche de mas arriba, para que no quede escondida.
	if (hash(tuft_origin.xz) < random_variation) { live = albedo3.rgb; dead = dead_albedo3.rgb; }

	// La paleta muerta entra SOLO con el barrido de mundo. Antes se mezclaba un 20% fijo de
	// dead_* como "sombra por mata" y eso ensuciaba el celeste hacia verde-teal en todo el campo.
	vec3 palette = mix(live, dead, clamp(world_blend, 0.0, 1.0));

	// Oscuro en la raiz, punta clara: el mismo degradado vertical de stylized_grass.gdshader.
	float height = 1.0 - UV.y;
	vec3 tip = mix(palette, tip_color.rgb, tip_brightness);
	ALBEDO = mix(palette * (1.0 - root_darkness), tip, smoothstep(tip_start, 1.0, height));
	ALPHA = texture(grass_alpha, UV).r;
	ALPHA_SCISSOR_THRESHOLD = 0.75;

	SPECULAR = 0.0;
	ROUGHNESS = outline_mask; // roughness is being used as a mask for the outline
	LIGHT_VERTEX = node_pos_view; // shade the entire mesh based on the object position(pivot) instead of the pixel position
}

void light(){
	// Mismo modelo Toon que stylized_grass.gdshader: wrap + cuantizado en light_steps bandas.
	float ndotl = max(dot(normalize(NORMAL), normalize(LIGHT)), 0.0);
	float wrapped = mix(ndotl, ndotl * 0.5 + 0.5, light_wrap);
	float scaled = wrapped * light_steps;
	float base = floor(scaled);
	float within = scaled - base;
	float crossed = step(0.5, within);
	float stepped = clamp((base + crossed) / light_steps, 0.0, 1.0);

	vec3 tint = mix(vec3(1.0), LIGHT_COLOR, light_color_amount);
	DIFFUSE_LIGHT += tint * stepped * ATTENUATION;
}

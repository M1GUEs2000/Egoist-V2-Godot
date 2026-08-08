shader_type spatial;
// Geometría de mundo que se revela / se consume al paso del frente del world switch.
//
// El revelado es POR PIXEL, no por objeto: cada fragmento compara su propia posición global
// contra el radio del frente. Por eso una pared larga (o un GridMap entero) se barre de punta a
// punta sola, sin que nadie lleve la cuenta por nodo — que es justo lo que WorldMembership no
// puede hacer, porque voltea el objeto completo de golpe.
//
// Contrato de los globals (los setea WorldScan una vez por frame, ver visual/world_scan.gd):
//   burn_origin  — dónde nació la onda, en espacio global.
//   burn_radius  — radio actual del frente, en metros. En reposo vale 1e9: todo queda "adentro"
//                  y cada pieza se dibuja según su afiliación, sin filo ni barrido.
//   burn_world   — mundo actual (0 = LIVING, 1 = DEAD), para saber quién se revela y quién se va.
//   burn_color   — color del mundo DESTINO; es el color con el que se quema el contorno.
//
// Lo único que aporta cada material es `affiliation`: 0 vivo, 1 muerto, 2 ambos (default, así
// una pieza sin configurar nunca desaparece).
//
// La parte de toon lighting es el shader del pack de assets (stylized.gdshader), copiado acá sin
// cambios para que la geometría siga viéndose igual. Todo lo nuevo está en el bloque BURN.

group_uniforms Shader.Albedo;
uniform vec4 albedo_color : source_color  = vec4(1.0);
uniform sampler2D albedo_texture;
uniform float albedo_affect : hint_range(0.0, 1.0, 0.05) = 0.0;
/* Las mallas del pack de Kenney no traen UVs pensadas para esta grilla: una textura sale
   estirada si se samplea por UV. Triplanar la proyecta desde los tres ejes en espacio de mundo,
   igual que hace World.prototype_material() para las piezas sueltas — así un tile del GridMap y
   una pared de rebote se ven con el mismo tamaño de trama. Sin efecto si use_flat_color = true. */
uniform bool albedo_triplanar = true;
uniform float albedo_triplanar_scale = 0.5;
/* V3 del greybox de Structures/GridMap: ALBEDO = albedo_color plano, sin samplear
   albedo_texture. El camino de textura (V2, arriba) se deja intacto para cuando este en false. */
uniform bool use_flat_color = false;

group_uniforms Shader.Light;
uniform bool use_stepped = true;
uniform float steps = 3.0;
uniform float step_smoothness : hint_range(0.0, 1.0, 0.05) = 0.3;
uniform vec4 shadow_tint : source_color;
uniform float shadow_tint_amount : hint_range(0.0, 1.0, 0.1) = 0.4;

group_uniforms Shader.Specular;
uniform float specular : hint_range(0.0, 1.0, 0.05) = 0.0;

group_uniforms Shader.Normal;
uniform float normal_strength : hint_range(0.0, 1.0, 0.05) = 0.0;
uniform sampler2D normal_texture;

group_uniforms Shader.Rim;
uniform bool use_rim = true;
uniform vec4 rim_color : source_color = vec4(1.0);
uniform float rim_amount = 2.0;
uniform float rim_smoothness = 0.2;
uniform float rim_mask_shadow : hint_range(0.0, 1.0, 0.05) = 1.0;
uniform float rim_blend : hint_range(0.0, 1.0, 0.05) = 1.0;

group_uniforms Shader.Pattern;
uniform bool use_pattern = true;
uniform sampler2D pattern_texture;
uniform int pattern_uv_mode : hint_enum("UV", "Screen", "Local Screen") = 2;
uniform float pattern_tiling = 32.0;
uniform float pattern_amount : hint_range(0.0, 1.0, 0.05) = 0.5;
uniform float pattern_smoothness : hint_range(0.0, 1.0, 0.05) = 0.5;
uniform float pattern_blend : hint_range(0.0, 1.0, 0.05) = 0.2;

// ---------------------------------------------------------------- BURN (nuevo)
group_uniforms Shader.Burn;
global uniform vec3 burn_origin;
global uniform float burn_radius;
global uniform int burn_world;
global uniform vec4 burn_color;

// 0 = vivo, 1 = muerto, 2 = ambos. En 2 la pieza ignora el switch y nunca se descarta.
uniform int affiliation : hint_range(0, 2) = 2;
/* Ancho del filo encendido, en metros. Es lo que se lee como "el fuego está pasando por acá
   ahora mismo": subir lo hace más lento y difuso, bajar lo vuelve un corte filoso. */
uniform float burn_edge : hint_range(0.05, 6.0, 0.05) = 1.4;
/* Cuánto muerde el ruido al frente, en metros. En 0 el borde es un círculo perfecto (se lee
   artificial); subir lo rompe en lengüetas de fuego. */
uniform float burn_erosion : hint_range(0.0, 8.0, 0.1) = 2.6;
/* Tamaño de esas lengüetas: más bajo = manchas grandes, más alto = borde picado y nervioso. */
uniform float burn_erosion_scale : hint_range(0.01, 1.0, 0.01) = 0.14;
/* Brillo del filo. Alto a propósito: el WorldEnvironment tiene glow y esto tiene que florecer. */
uniform float burn_heat : hint_range(0.0, 12.0, 0.1) = 5.0;

varying vec3 v_world;
varying vec3 v_world_normal;
varying vec4 node_position;

// Proyecta la textura desde los tres ejes y mezcla según hacia dónde mira la cara. Evita depender
// de las UVs de la malla, que en el pack de prototipado no sirven.
vec4 triplanar_sample(sampler2D tex, vec3 world_pos, vec3 world_normal, float scale) {
	vec3 blend = abs(world_normal);
	blend /= max(blend.x + blend.y + blend.z, 0.0001);
	return texture(tex, world_pos.zy * scale) * blend.x
			+ texture(tex, world_pos.xz * scale) * blend.y
			+ texture(tex, world_pos.xy * scale) * blend.z;
}

// Ruido de valor procedural: evita una textura en disco (regla de la bóveda, placeholder
// procedural hasta H3). Se samplea en el plano XZ global, así el patrón es continuo entre piezas
// distintas y el frente no muestra las costuras entre objetos.
float burn_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float burn_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(burn_hash(i), burn_hash(i + vec2(1.0, 0.0)), f.x),
			mix(burn_hash(i + vec2(0.0, 1.0)), burn_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
// ---------------------------------------------------------------- fin BURN

float fresnel(float amount, vec3 normal, vec3 view)
{
	return pow((1.0 - clamp(dot(normalize(normal), normalize(view)), 0.0, 1.0 )), amount);
}

vec2 pattern_uv(vec2 uv, vec2 screen_uv){
	vec2 p_uv = uv;
	if(pattern_uv_mode == 1) { p_uv = screen_uv; }
	if(pattern_uv_mode == 2) { p_uv = (screen_uv * 2.0 - 1.0) * node_position.w - node_position.xy; }
	return p_uv;
}

float shape_value(float value, vec2 uv, vec2 screen_size){
	float aspect = screen_size.y / screen_size.x;
	vec2 pattern_uv = uv * pattern_tiling * vec2(1.0, aspect);
	float shadow_pattern = texture(pattern_texture, pattern_uv).r;
	shadow_pattern = clamp(smoothstep(shadow_pattern - pattern_smoothness, shadow_pattern + pattern_smoothness, value + pattern_amount), 0.0, value + pattern_amount);
	return shadow_pattern;
}

void vertex() {
	node_position = (PROJECTION_MATRIX * vec4(NODE_POSITION_VIEW, 1.0));
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// --- BURN: decide si este pixel existe todavía, antes de gastar en sombreado ---
	// `inside` = el frente ya pasó por acá, o sea que este punto ya es del mundo nuevo.
	// Una pieza se dibuja donde su mundo manda: la del mundo destino adentro del frente, la del
	// mundo viejo afuera. En el borde las dos se cruzan y ahí es donde se ve el fuego.
	float eroded = distance(v_world, burn_origin)
			+ (burn_noise(v_world.xz * burn_erosion_scale) - 0.5) * burn_erosion;
	float signed_edge = eroded - burn_radius;
	if (affiliation != 2 && (signed_edge < 0.0) != (affiliation == burn_world)) {
		discard;
	}

	vec4 albedo = use_flat_color
			? albedo_color
			: (albedo_triplanar
					? triplanar_sample(albedo_texture, v_world, v_world_normal, albedo_triplanar_scale)
					: texture(albedo_texture, UV)) * albedo_color;
	vec4 normal_map = texture(normal_texture, UV);

	ALBEDO = albedo.rgb;

	NORMAL_MAP = mix(vec3(0.5,0.5,1.0), normal_map.rgb, normal_strength);

	SPECULAR = specular;

	// El filo: banda encendida a ambos lados del frente, con un núcleo casi blanco. Las piezas de
	// afiliación 2 no se queman (nunca cambian), así que tampoco encienden borde.
	if (affiliation != 2) {
		float edge = 1.0 - smoothstep(0.0, burn_edge, abs(signed_edge));
		float core = 1.0 - smoothstep(0.0, burn_edge * 0.35, abs(signed_edge));
		EMISSION += mix(burn_color.rgb, vec3(1.0), core * 0.6) * edge * burn_heat;
	}
}

void light () {
	float ndotl = clamp(dot(NORMAL,LIGHT),0.0,1.0) * ATTENUATION;

	float light = ndotl;

	if(use_stepped){
		float light_mult = light * steps;
		float step_base = floor(light_mult);
		float light_factor = light_mult - step_base;

		light_factor = smoothstep(0.5 - step_smoothness, 0.5 + step_smoothness, light_factor);
		light = (step_base + light_factor) / steps;
	}

	if(use_pattern){
		vec2 p_uv = pattern_uv(UV, SCREEN_UV);

		light = mix(light, shape_value(light, p_uv, VIEWPORT_SIZE), pattern_blend);
	}

	vec3 diffuse = vec3(pow(light, 1.0)) * (LIGHT_COLOR / PI);
	diffuse = (shadow_tint.rgb * (1.0 - (light)) * shadow_tint_amount) + diffuse * light;

	if(use_rim){
		float rim_value = fresnel(rim_amount, NORMAL, VIEW);
		rim_value = smoothstep(0.5 - (rim_smoothness / 2.0), 0.5 + (rim_smoothness / 2.0), rim_value);
		rim_value = mix(rim_value, rim_value * light, rim_mask_shadow);

		diffuse += rim_color.rgb * rim_value * rim_blend;
	}

	DIFFUSE_LIGHT += mix(diffuse, ALBEDO * diffuse, albedo_affect);
	SPECULAR_LIGHT += vec3(pow(light, 50.0)) * specular;
}

shader_type spatial;

// Agua de puerto: oscura, turbia, casi opaca. Lo unico que brilla es la LUZ que le cae:
// cada luz (sol, OmniLight3D, SpotLight3D) deja un camino de chispas partidas por olas chicas.
// Sin reflejo (ni planar ni de pantalla), a proposito; espuma solo en la orilla, no en mar
// abierto. Ver obsidian/Arte/Agua.md.
//
// Capas:
//   Oleaje  -> vertice: dos senos perpendiculares MULTIPLICADOS (va y viene, "llamada y
//              respuesta"). Necesita subdivision en el PlaneMesh (water_harbor.tscn la trae).
//   Cuerpo  -> color de agua turbia, mas claro donde el fondo esta cerca (diferencia de
//              profundidad) y un poco de brillo propio para que se lea de noche.
//   Chispas -> light(): umbral DURO sobre el half-vector contra la normal de las olas chicas.
//              El umbral (y no un pow suave) es lo que hace pixeles sueltos en vez de una mancha.
//
// Por que transparente (depth_draw_never) y no opaca: una opaca escribe sus normales en el
// buffer que lee el contorno del pixel art (pixel_outline_post) y cada ola chica dibujaria una
// linea. Transparente se dibuja despues del contorno, como el resto de transparencias.
//
// Las olas chicas NO van a NORMAL: viajan a light() por un varying. Asi la normal "oficial"
// (ambiente, niebla) queda la del oleaje y solo las chispas ven el picado fino.
render_mode blend_mix, depth_draw_never, cull_back;

group_uniforms Color;
// Provisorios, sacados de la referencia del puerto. Viven en el material, no en
// WorldVisualTuning: esta agua todavia no esta en ninguna escena con WorldVisual.
uniform vec4 deep_color : source_color = vec4(0.035, 0.15, 0.13, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.07, 0.25, 0.21, 1.0);
uniform vec4 deep_color_dead : source_color = vec4(0.05, 0.09, 0.10, 1.0);
uniform vec4 shallow_color_dead : source_color = vec4(0.09, 0.14, 0.15, 1.0);
// Brillo propio del agua (emision = color * esto). Sin el, de noche el agua es negro puro.
uniform float body_glow : hint_range(0.0, 2.0) = 0.35;
// 0 = mundo vivo, 1 = mundo muerto (project.godot > shader_globals).
global uniform float world_blend;

group_uniforms Turbidez;
// Metros de agua hasta el color profundo y la opacidad maxima.
uniform float depth_fade : hint_range(0.1, 20.0) = 3.0;
uniform float alpha_shore : hint_range(0.0, 1.0) = 0.6;
uniform float alpha_deep : hint_range(0.0, 1.0) = 0.94;

group_uniforms Oleaje;
uniform float swell_height : hint_range(0.0, 2.0) = 0.15;
// Ondas por metro (radianes): 0.25 = una ola cada ~25 m. La ola tiene que medir al menos
// ~8 veces la distancia entre vertices del plano YA ESCALADO; si no, los vertices la muestrean
// salteada y salen picos que suben de mas (y crestas/espuma en triangulos que "flotan").
// En nivel_6 (plano 60 m x47.9, 428 subdiv) hay un vertice cada ~6.7 m: swell_scale <= ~0.11.
// El tutorial de gameidea.org usa 0.08.
uniform float swell_scale : hint_range(0.01, 2.0) = 0.25;
uniform float swell_speed : hint_range(0.0, 4.0) = 0.8;
uniform vec2 swell_dir = vec2(1.0, 0.3);

group_uniforms OlasChicas;
// Normal map de las olas chicas (NoiseTexture2D seamless as_normal_map en el material).
uniform sampler2D ripple_normal : hint_normal, filter_linear_mipmap, repeat_enable;
// Metros de mundo que mide un tile del normal map.
uniform float ripple_tile : hint_range(0.5, 40.0) = 6.0;
uniform float ripple_speed : hint_range(0.0, 2.0) = 0.25;
// Cuanto inclinan las olas chicas la normal: mas = chispas mas desparramadas.
uniform float ripple_strength : hint_range(0.0, 3.0) = 0.8;

group_uniforms Chispas;
// Umbral sobre dot(normal, half-vector). Mas cerca de 1 = menos chispas y mas finas.
uniform float glint_cutoff : hint_range(0.9, 1.0, 0.0005) = 0.996;
uniform float glint_strength : hint_range(0.0, 20.0) = 4.0;
// Cuanto ilumina la luz al cuerpo del agua (difuso). Bajo: el agua es oscura.
uniform float diffuse_amount : hint_range(0.0, 1.0) = 0.12;

group_uniforms Crestas;
// Lo que hace que las olas SE VEAN: la parte alta de cada ola se pinta mas clara, en bandas
// planas (igual que el agua toon). Sin esto el plano sube y baja pero se ve quieto.
uniform vec4 crest_color : source_color = vec4(0.12, 0.36, 0.30, 1.0);
uniform vec4 crest_color_dead : source_color = vec4(0.14, 0.2, 0.21, 1.0);
// Bandas de altura. 2 = solo cresta si/no.
uniform int crest_steps : hint_range(2, 8) = 3;
uniform float crest_strength : hint_range(0.0, 1.0) = 0.8;

group_uniforms Espuma;
// Espuma del tutorial de gameidea.org ("Creating a stylized 3D water shader"): donde el agua es
// poco profunda (toca algo) o en la cresta de la ola, un voronoi fbm animado y deformado por ruido,
// cortado por umbral, con un borde oscuro desplazado y burbujas. Brilla sola (emision).
uniform vec4 foam_color : source_color = vec4(0.7, 0.86, 0.8, 1.0);
// Borde oscuro que sale corrido debajo de la espuma (foam_edge_offset).
uniform vec4 foam_edge_color : source_color = vec4(0.0, 0.0, 0.05, 1.0);
uniform float foam_glow : hint_range(0.0, 6.0) = 1.0;
// Escala del albedo de la espuma (foam_color * esto). Solo la parte iluminada; el brillo
// propio va por foam_glow.
uniform float foam_albedo : hint_range(0.0, 4.0) = 1.0;
// Metros de agua (diferencia de profundidad) hasta donde llega la espuma de contacto.
uniform float foam_depth : hint_range(0.0, 5.0) = 0.8;
// Celdas de voronoi por metro: mas alto = espuma mas picada.
uniform float foam_noise_scale : hint_range(0.1, 10.0) = 2.0;
uniform float foam_noise_speed : hint_range(0.0, 4.0) = 1.0;
// Umbral: mas alto = menos espuma.
uniform float foam_cutoff : hint_range(0.0, 1.0) = 0.7;
// Altura de ola (0..1) a partir de la cual la cresta hace espuma. 1 = nunca.
uniform float foam_crest_threshold : hint_range(0.0, 1.0) = 0.85;
uniform float foam_crest_amount : hint_range(0.0, 4.0) = 2.0;
uniform vec2 foam_edge_offset = vec2(0.02, 0.02);
// Burbujas: huecos de voronoi dentro de la espuma.
uniform float voronoi_scale : hint_range(1.0, 30.0) = 9.0;
uniform float voronoi_strength : hint_range(0.0, 1.0) = 0.8;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

varying vec3 world_pos;
// Altura de la ola en este punto, -1..1. La usan las crestas.
varying float wave_h;
// Normal de las olas chicas en view space. Se escribe en fragment() y se lee en light().
varying vec3 ripple_n;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec2 hash22(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// Distancia AL CUADRADO al punto de voronoi mas cercano. Los puntos se mueven en el tiempo.
float voronoi(vec2 uv, float t) {
	vec2 i = floor(uv);
	vec2 f = fract(uv);
	float md = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = 0.5 + 0.5 * sin(t + 6.2831 * hash22(i + g));
			vec2 r = g + o - f;
			md = min(md, dot(r, r));
		}
	}
	return md;
}

// Tres octavas de (1 - voronoi)^2, rotando y escalando la uv. Es la forma de la espuma.
float fbm_voronoi(vec2 uv, float t) {
	const mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		float c = 1.0 - voronoi(uv, t);
		v += a * c * c;
		uv = rot * uv * 2.0 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

float quantize(float v, int steps) {
	float s = float(steps);
	return floor(clamp(v, 0.0, 0.9999) * s) / max(s - 1.0, 1.0);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 d = normalize(swell_dir);
	vec2 dp = vec2(-d.y, d.x);
	float t = TIME * swell_speed;
	float h = sin(dot(wp.xz, d) * swell_scale + t) * sin(dot(wp.xz, dp) * swell_scale + t * 0.8);
	VERTEX.y += h * swell_height;
	wp.y += h * swell_height;
	world_pos = wp;
	wave_h = h;
}

void fragment() {
	// --- Olas chicas: dos taps del mismo normal map, a escalas y rumbos distintos ---
	float t = TIME * ripple_speed;
	vec2 uv = world_pos.xz / ripple_tile;
	vec2 n1 = texture(ripple_normal, uv + vec2(t, t * 0.4)).rg * 2.0 - 1.0;
	vec2 n2 = texture(ripple_normal, uv * 1.37 + vec2(-t * 0.7, t)).rg * 2.0 - 1.0;
	vec2 n = (n1 + n2) * ripple_strength;
	ripple_n = normalize((VIEW_MATRIX * vec4(n.x, 1.0, n.y, 0.0)).xyz);

	// --- Turbidez: metros de agua entre la superficie y el fondo ---
	float raw = texture(depth_tex, SCREEN_UV).x;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float water_depth = max(VERTEX.z - view.z / view.w, 0.0);
	float k = smoothstep(0.0, depth_fade, water_depth);

	float blend = clamp(world_blend, 0.0, 1.0);
	vec3 deep = mix(deep_color.rgb, deep_color_dead.rgb, blend);
	vec3 shallow = mix(shallow_color.rgb, shallow_color_dead.rgb, blend);
	vec3 col = mix(shallow, deep, k);

	// --- Crestas: la parte alta de la ola, en bandas planas ---
	vec3 crest = mix(crest_color.rgb, crest_color_dead.rgb, blend);
	col = mix(col, crest, quantize(wave_h * 0.5 + 0.5, crest_steps) * crest_strength);

	// --- Espuma (tutorial gameidea.org) ---
	// Donde: poco profundo (contacto) + cresta de la ola.
	float depth_foam = 1.0 - smoothstep(0.0, max(foam_depth, 0.001), water_depth);
	float crest_foam = smoothstep(foam_crest_threshold, 1.0, wave_h * 0.5 + 0.5) * foam_crest_amount;
	float foam_level = clamp(depth_foam + crest_foam, 0.0, 1.0);
	// Deformacion del dominio con ruido, para que la espuma fluya y no sea un patron fijo.
	float fs = TIME * foam_noise_speed;
	vec2 flow_uv = world_pos.xz * 0.5 + fs * 0.05;
	vec2 warp = (vec2(value_noise(flow_uv), value_noise(flow_uv + vec2(5.2, 1.3))) - 0.5);
	// Aparicion: la espuma de mar abierto entra y sale; la de contacto esta siempre.
	float emergence = smoothstep(0.0, 1.0, value_noise(world_pos.xz * 0.5 + vec2(fs * 0.2, -fs * 0.13)));
	emergence = mix(emergence, 1.0, foam_level);
	// Forma: voronoi fbm, y la misma corrida foam_edge_offset para el borde oscuro.
	vec2 fuv = world_pos.xz * foam_noise_scale + warp;
	float shape = fbm_voronoi(fuv, fs) * emergence;
	float shadow_shape = fbm_voronoi((world_pos.xz + foam_edge_offset) * foam_noise_scale + warp, fs) * emergence;
	float foam = smoothstep(foam_cutoff + 0.5, foam_cutoff + 0.6, shape + foam_level);
	float foam_edge = clamp(smoothstep(foam_cutoff + 0.5, foam_cutoff + 0.6, shadow_shape + foam_level) - foam, 0.0, 1.0);
	// Burbujas: huecos dentro de la espuma.
	float vor = smoothstep(0.2, 0.8, 1.0 - sqrt(voronoi(world_pos.xz * voronoi_scale + warp, fs)));
	foam *= 1.0 - clamp((1.0 - vor) * voronoi_strength, 0.0, 1.0);

	col = mix(col, foam_edge_color.rgb, foam_edge);
	ALBEDO = mix(col, foam_color.rgb * foam_albedo, foam);
	EMISSION = mix(col * body_glow, foam_color.rgb * foam_glow, foam);
	ALPHA = mix(mix(alpha_shore, alpha_deep, k), 1.0, max(foam, foam_edge));
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(dot(NORMAL, LIGHT), 0.0) * diffuse_amount;
	// Chispa: corte duro, sin pow. Un pixel brilla entero o no brilla.
	float glint = step(glint_cutoff, max(dot(ripple_n, normalize(VIEW + LIGHT)), 0.0));
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * (glint * glint_strength);
}

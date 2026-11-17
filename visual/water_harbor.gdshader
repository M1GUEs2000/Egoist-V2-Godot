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
// Ondas por metro (radianes): 0.25 = una ola cada ~25 m.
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

group_uniforms Anillos;
// Espuma ALREDEDOR de lo que corta el agua (rocas, muelles, pilotes, el Player): una banda
// pegada al objeto y anillos que se alejan, todo relleno como la toon. La distancia es
// HORIZONTAL, en metros, y sale del mapa que arma WaterContactMap (captura desde arriba) y de la
// posicion del Player. Brilla sola (emision).
uniform vec4 foam_color : source_color = vec4(0.7, 0.86, 0.8, 1.0);
uniform float foam_glow : hint_range(0.0, 6.0) = 1.0;
// Metros de la banda pegada al objeto.
uniform float foam_band : hint_range(0.0, 2.0) = 0.25;
// Metros, desde el borde de la banda, hasta donde llegan los anillos. foam_band + esto tiene que
// entrar en max_distance de data/water_contact_tuning.tres o se cortan en seco.
uniform float ring_distance : hint_range(0.0, 8.0) = 1.8;
// Metros entre un anillo y el siguiente.
uniform float ring_spacing : hint_range(0.05, 4.0) = 0.6;
// Grosor del anillo como fraccion de ring_spacing. Se afina solo hacia afuera.
uniform float ring_width : hint_range(0.02, 1.0) = 0.35;
// Anillos por segundo que salen hacia afuera.
uniform float ring_speed : hint_range(0.0, 4.0) = 0.4;
// Metros que el ruido corre el borde de banda y anillos (los hace irregulares, como la toon).
uniform float shore_noise : hint_range(0.0, 1.0) = 0.2;
// Tamano de las mordidas: manchas de ruido por metro. Mas alto = borde mas picado.
uniform float shore_noise_scale : hint_range(0.05, 4.0) = 0.8;
uniform float shore_noise_speed : hint_range(0.0, 2.0) = 0.15;

group_uniforms Contacto;
// Los escribe WaterContactMap en juego; no se tunean a mano. Sin ese nodo: sin anillos.
// R = distancia horizontal / contact_max_dist hasta lo que corta el agua (1 = nada cerca).
uniform sampler2D contact_map : hint_default_white, filter_linear, repeat_disable;
// Esquina de X/Z minimos del area capturada, en metros de mundo.
uniform vec2 contact_origin = vec2(0.0);
// Lado del area capturada en metros. 0 = todavia no hay captura.
uniform float contact_size = 0.0;
uniform float contact_max_dist = 2.5;
// Posicion XZ del Player. player_radius < 0 = el Player no esta en el agua.
uniform vec2 player_pos = vec2(0.0);
uniform float player_radius = -1.0;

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

// Igual que en water_toon: el desorden del borde de la orilla.
float fbm2(vec2 p) {
	return 0.85 * value_noise(p) + 0.15 * value_noise(p * 2.0 + vec2(37.1, 11.7));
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

	// --- Anillos: distancia HORIZONTAL a lo que corta el agua ---
	// Del mapa de WaterContactMap; fuera del area capturada cuenta como "nada cerca".
	vec2 cuv = (world_pos.xz - contact_origin) / max(contact_size, 0.0001);
	float inside = step(0.0, cuv.x) * step(cuv.x, 1.0) * step(0.0, cuv.y) * step(cuv.y, 1.0)
			* step(0.001, contact_size);
	float d = mix(contact_max_dist, texture(contact_map, cuv).r * contact_max_dist, inside);
	// Del Player: un circulo alrededor de su posicion, solo si esta en el agua.
	float dp = max(length(world_pos.xz - player_pos) - player_radius, 0.0);
	d = mix(d, min(d, dp), step(0.0, player_radius));
	// El ruido corre el borde: banda y anillos irregulares, no circulos de compas.
	d = max(d + (fbm2(world_pos.xz * shore_noise_scale - TIME * shore_noise_speed) - 0.5) * 2.0 * shore_noise, 0.0);

	float band = 1.0 - step(foam_band, d);
	float rd = d - foam_band;
	float fade = 1.0 - clamp(rd / max(ring_distance, 0.001), 0.0, 1.0);
	float phase = fract(rd / ring_spacing - TIME * ring_speed);
	float ring = step(phase, ring_width * fade) * step(0.0, rd) * step(0.0001, fade);
	float foam = max(band, ring);

	ALBEDO = mix(col, foam_color.rgb, foam);
	EMISSION = mix(col * body_glow, foam_color.rgb * foam_glow, foam);
	ALPHA = mix(mix(alpha_shore, alpha_deep, k), 1.0, foam);
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(dot(NORMAL, LIGHT), 0.0) * diffuse_amount;
	// Chispa: corte duro, sin pow. Un pixel brilla entero o no brilla.
	float glint = step(glint_cutoff, max(dot(ripple_n, normalize(VIEW + LIGHT)), 0.0));
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * (glint * glint_strength);
}

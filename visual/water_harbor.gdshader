shader_type spatial;

// Agua de puerto: oscura, turbia, casi opaca. Lo unico que brilla es la LUZ que le cae:
// cada luz (sol, OmniLight3D, SpotLight3D) deja un camino de chispas partidas por olas chicas.
// Sin reflejo (ni planar ni de pantalla) y sin espuma, a proposito. Ver obsidian/Arte/Agua.md.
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

group_uniforms Anillos;
// Anillos que salen de todo lo que toca el agua (rocas, muelles, el Player), hechos de chispas
// sueltas como los destellos, no de espuma rellena. Brillan solos (emision): no necesitan luz.
uniform vec4 ring_color : source_color = vec4(0.75, 0.92, 0.86, 1.0);
uniform float ring_glow : hint_range(0.0, 6.0) = 1.5;
// Metros de agua desde el contacto hasta donde llegan los anillos. 0 los apaga.
uniform float ring_distance : hint_range(0.0, 6.0) = 1.5;
// Metros entre un anillo y el siguiente.
uniform float ring_spacing : hint_range(0.05, 2.0) = 0.35;
// Grosor del anillo, como fraccion de ring_spacing.
uniform float ring_width : hint_range(0.02, 0.6) = 0.2;
// Anillos por segundo que salen hacia afuera.
uniform float ring_speed : hint_range(0.0, 4.0) = 0.6;
// Cuanto se rompe el anillo en chispas: 0 = anillo entero, 1 = casi nada. Afuera se rompe mas.
uniform float ring_break : hint_range(0.0, 1.0) = 0.35;
// Celdas de chispa por metro: el tamano del "pixel" que prende o apaga.
uniform float ring_grain : hint_range(1.0, 32.0) = 8.0;
// Veces por segundo que las chispas cambian de lugar (parpadeo).
uniform float ring_flicker : hint_range(0.0, 20.0) = 4.0;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

varying vec3 world_pos;
// Normal de las olas chicas en view space. Se escribe en fragment() y se lee en light().
varying vec3 ripple_n;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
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

	// --- Anillos de contacto: bandas por metros de agua que viajan hacia afuera ---
	// near = 1 en el contacto, 0 en ring_distance (negativo mas alla: ahi no hay anillo).
	float near = 1.0 - water_depth / max(ring_distance, 0.001);
	float phase = fract(water_depth / ring_spacing - TIME * ring_speed);
	float ring = step(phase, ring_width) * step(0.0, near);
	// Romper en chispas: una celda de ring_grain prende o apaga, y cambia ring_flicker veces
	// por segundo. Cerca del contacto el anillo esta casi entero; hacia afuera se deshace.
	float grain = hash21(floor(world_pos.xz * ring_grain) + floor(TIME * ring_flicker) * 7.31);
	ring *= step(ring_break + (1.0 - near) * (1.0 - ring_break), grain);

	ALBEDO = mix(col, ring_color.rgb, ring);
	EMISSION = col * body_glow + ring_color.rgb * (ring * ring_glow);
	ALPHA = max(mix(alpha_shore, alpha_deep, k), ring);
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(dot(NORMAL, LIGHT), 0.0) * diffuse_amount;
	// Chispa: corte duro, sin pow. Un pixel brilla entero o no brilla.
	float glint = step(glint_cutoff, max(dot(ripple_n, normalize(VIEW + LIGHT)), 0.0));
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * (glint * glint_strength);
}

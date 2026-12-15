shader_type spatial;
// Trail evaporativo en segmentos con dither Bayer 4x4 (BodyEvapTrail).
// Portado de TrailDashVerde_Shader + GN_EvapSepararArriba (slash_vfx_anatomy.blend):
//   - Nace como cinta continua de 5 paradas (#BEFF31 -> #81FF26 -> #49FF30 -> #1DCF7C -> #00A89F)
//     sin costuras entre carriles/ladrillos.
//   - Al evaporarse (COLOR.g: 0 -> 1), cada ladrillo suaviza sus bordes locales (UV2) a una brizna
//     ovalada, se enfria hacia teal y se deshace progresivamente en trama Bayer 4x4.
//   - Va en pass transparente (`ALPHA` + `depth_draw_never`) para no generar contornos negros de
//     `PixelArtOutlinePost` alrededor de los puntos dithered, manteniendo el depth test real.
//
// Contrato de atributos (lo arma visual/body_evap_trail.gd):
//   UV      = (u_ribbon 0..1 desde cabeza a cola, v_ribbon 0..1 a lo ancho completo de la cinta)
//   UV2     = (seg_lu 0..1, seg_lv 0..1) coordenadas locales del ladrillo individual
//   COLOR.r = semilla aleatoria del segmento/cinta (0..1)
//   COLOR.g = evap_life (0 = unido en la estela, 1 = evaporado arriba)
//   COLOR.b = dist_norm (0 = junto al cuerpo, 1 = cola lejana)
//   COLOR.a = multiplicador de alpha del tramo
render_mode blend_mix, unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;

group_uniforms Paleta;
// 5 paradas de mas caliente (1.00) a mas frio al evaporarse (0.00).
// Defaults: paleta verde electrico -> teal aprobada en TrailDashVerde.
// Reusable para sweetspot o cargados creando otro ShaderMaterial con otros 5 colores.
uniform vec4 color_stop_4 : source_color = vec4(0.7451, 1.0, 0.1922, 1.0); // 1.00 #BEFF31
uniform vec4 color_stop_3 : source_color = vec4(0.5059, 1.0, 0.1490, 1.0); // 0.80 #81FF26
uniform vec4 color_stop_2 : source_color = vec4(0.2863, 1.0, 0.1882, 1.0); // 0.56 #49FF30
uniform vec4 color_stop_1 : source_color = vec4(0.1137, 0.8118, 0.4863, 1.0); // 0.28 #1DCF7C
uniform vec4 color_stop_0 : source_color = vec4(0.0, 0.6588, 0.6235, 1.0);    // 0.00 #00A89F
// Glow calibrado para no lavarse a blanco (cintas: 1.05 / 1.65; hebras: 1.25 / 2.05).
uniform float base_glow : hint_range(0.1, 4.0, 0.05) = 1.05;
uniform float head_glow_boost : hint_range(0.0, 5.0, 0.05) = 1.65;
uniform float head_glow_power : hint_range(0.2, 5.0, 0.05) = 1.5;
// Tinte runtime opcional por instancia. Blanco = manda la paleta.
instance uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

group_uniforms Mascara;
uniform float opacity : hint_range(0.0, 1.0, 0.01) = 0.92;
uniform float edge_power : hint_range(0.2, 4.0, 0.05) = 0.9;
uniform float head_fade : hint_range(0.001, 0.4, 0.005) = 0.04;
uniform float tail_fade_start : hint_range(0.05, 0.98, 0.01) = 0.88;

group_uniforms Flujo;
uniform vec2 flow_scale = vec2(6.5, 1.6);
uniform float flow_speed : hint_range(0.0, 12.0, 0.1) = 2.6;
uniform float noise_min : hint_range(0.0, 1.5, 0.01) = 0.58;
uniform float noise_max : hint_range(0.5, 2.0, 0.01) = 1.24;

group_uniforms Evaporacion;
// Fin del fundido a mascara ovalada local por segmento (Blender: 0..0.18).
uniform float seg_soften_end : hint_range(0.02, 0.6, 0.01) = 0.18;
// Curva de perdida de alpha al evaporarse `pow(1 - evap_life, evap_alpha_power)` (Blender: 1.35).
uniform float evap_alpha_power : hint_range(0.3, 4.0, 0.05) = 1.35;
// Peso de la erosion interna por ruido al separarse los segmentos (0 = solo decaimiento uniforme).
uniform float evap_erosion : hint_range(0.0, 1.0, 0.01) = 0.65;

group_uniforms Trama;
uniform bool dither_enabled = true;
uniform float dither_pixel_size : hint_range(1.0, 6.0, 1.0) = 2.0;
uniform float dither_strength : hint_range(0.0, 1.0, 0.01) = 1.0;

float evap_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float evap_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(evap_hash(i), evap_hash(i + vec2(1.0, 0.0)), f.x);
	float b = mix(evap_hash(i + vec2(0.0, 1.0)), evap_hash(i + vec2(1.0, 1.0)), f.x);
	return mix(a, b, f.y);
}

// Copia literal de pixel_toon_bayer().
float evap_bayer(vec2 fragcoord) {
	vec2 cell = floor(fragcoord / max(dither_pixel_size, 1.0));
	float x = mod(cell.x, 4.0);
	float y = mod(cell.y, 4.0);
	float threshold;
	if (y < 1.0) {
		threshold = x < 1.0 ? 0.0 : (x < 2.0 ? 8.0 : (x < 3.0 ? 2.0 : 10.0));
	} else if (y < 2.0) {
		threshold = x < 1.0 ? 12.0 : (x < 2.0 ? 4.0 : (x < 3.0 ? 14.0 : 6.0));
	} else if (y < 3.0) {
		threshold = x < 1.0 ? 3.0 : (x < 2.0 ? 11.0 : (x < 3.0 ? 1.0 : 9.0));
	} else {
		threshold = x < 1.0 ? 15.0 : (x < 2.0 ? 7.0 : (x < 3.0 ? 13.0 : 5.0));
	}
	return (threshold + 0.5) / 16.0;
}

vec3 sample_palette(float heat) {
	if (heat >= 0.80) {
		return mix(color_stop_3.rgb, color_stop_4.rgb, (heat - 0.80) / 0.20);
	}
	if (heat >= 0.56) {
		return mix(color_stop_2.rgb, color_stop_3.rgb, (heat - 0.56) / 0.24);
	}
	if (heat >= 0.28) {
		return mix(color_stop_1.rgb, color_stop_2.rgb, (heat - 0.28) / 0.28);
	}
	return mix(color_stop_0.rgb, color_stop_1.rgb, clamp(heat / 0.28, 0.0, 1.0));
}

void fragment() {
	float u = clamp(UV.x, 0.0, 1.0);
	float seed = COLOR.r * 17.3;
	float evap_life = clamp(COLOR.g, 0.0, 1.0);
	float dist_norm = clamp(COLOR.b, 0.0, 1.0);

	float across = abs(UV.y * 2.0 - 1.0);
	float radial = pow(smoothstep(1.0, 0.0, across), edge_power);
	float head = smoothstep(0.0, max(head_fade, 0.001), u);
	float tail = smoothstep(1.0, clamp(tail_fade_start, 0.0, 0.99), u);

	vec2 flow_uv = vec2(u * flow_scale.x - TIME * flow_speed + seed, UV.y * flow_scale.y + seed * 0.37);
	float n1 = evap_noise(flow_uv);
	float n2 = evap_noise(flow_uv * 2.13 + vec2(4.1, 2.3));
	float flow_n = n1 * 0.65 + n2 * 0.35;
	float flow_mod = mix(noise_min, noise_max, flow_n);

	// Bordes locales del segmento: 1.0 unido (0 costuras), ovalo organico al separarse.
	float sep = smoothstep(0.0, max(seg_soften_end, 0.01), evap_life);
	vec2 local_d = UV2 * 2.0 - 1.0;
	float oval = smoothstep(1.0, 0.2, length(local_d));
	float local_mask = mix(1.0, oval, sep);

	// Evaporacion progresiva en dither Bayer 4x4.
	float evap_fade = pow(clamp(1.0 - evap_life, 0.0, 1.0), evap_alpha_power);
	float erode_n = evap_noise(UV2 * 3.4 + vec2(seed * 2.3, TIME * 1.4));
	float evap_erode = mix(1.0, smoothstep(evap_life * 0.85, evap_life * 0.85 + 0.35, erode_n), evap_life * evap_erosion);

	float final_alpha = clamp(
		radial * head * tail * flow_mod * local_mask * evap_fade * evap_erode * COLOR.a * opacity,
		0.0,
		1.0
	);
	if (dither_enabled && dither_strength > 0.0) {
		float bayer = evap_bayer(FRAGCOORD.xy);
		float dithered = final_alpha < bayer ? 0.0 : 1.0;
		final_alpha = mix(final_alpha, dithered, dither_strength);
	}
	if (final_alpha <= 0.002) {
		discard;
	}

	float u_grad = clamp(evap_life * 0.88 + dist_norm * 0.45, 0.0, 1.0);
	vec3 col = sample_palette(1.0 - u_grad);

	float head_factor = pow(clamp(1.0 - dist_norm, 0.0, 1.0), head_glow_power) * clamp(1.0 - evap_life, 0.0, 1.0);
	float glow = (base_glow + head_glow_boost * head_factor) * mix(0.88, 1.15, flow_n);

	ALBEDO = col * glow * tint_color.rgb;
	ALPHA = final_alpha;
}

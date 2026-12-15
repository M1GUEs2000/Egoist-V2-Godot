shader_type spatial;
// Blur del barrido de la hoja de la Espada (SwordSwingFx). Mismo principio que body_wind_trail:
// screen texture + desenfoque gaussiano + trama Bayer, y ACLARA lo que se ve atras para que brille.
// Port de TE_Viento_* (Espadas_Cristal.blend): Transparent + Refraction, color = mascara x 2.2.
//
// Contrato (lo arma visual/sword_swing_fx.gd en espacio de mundo):
//   UV.x    = x del swing (tiempo desde que arranco, en unidades de `time_unit`).
//   UV.y    = a lo ancho de la cinta (0 = borde interno, 1 = borde externo).
//   COLOR.a = fundido de la punta inicial del swing (0 -> 1).
render_mode blend_mix, unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;

// x actual del swing (lo pone el script cada frame).
uniform float progress = 0.0;
// age = (progress - x) / life.
uniform float life : hint_range(0.05, 2.0, 0.01) = 0.5;
uniform float brightness : hint_range(0.0, 6.0, 0.05) = 2.2;
uniform float refract_strength : hint_range(0.0, 0.03, 0.0005) = 0.006;
uniform float blur_radius : hint_range(0.0, 0.03, 0.0005) = 0.0075;
uniform float blur_lod : hint_range(0.0, 5.0, 0.05) = 1.8;
uniform float opacity : hint_range(0.0, 1.0, 0.01) = 0.92;
uniform float edge_power : hint_range(0.5, 5.0, 0.05) = 2.2;
uniform float dither_pixel_size : hint_range(1.0, 6.0, 1.0) = 3.0;
// 1 = trama Bayer pura (puntos duros); 0 = sin trama, alpha suave.
uniform float dither_strength : hint_range(0.0, 1.0, 0.01) = 1.0;

float blur_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float blur_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(blur_hash(i), blur_hash(i + vec2(1.0, 0.0)), f.x);
	float b = mix(blur_hash(i + vec2(0.0, 1.0)), blur_hash(i + vec2(1.0, 1.0)), f.x);
	return mix(a, b, f.y);
}

// Copia literal de wind_bayer() (body_wind_trail.gdshader).
float blur_bayer(vec2 fragcoord) {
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

void fragment() {
	float age = (progress - UV.x) / max(life, 0.001);
	if (age <= 0.0 || age >= 1.0) {
		discard;
	}
	// Nace entre age 0 y 0.2, se desvanece entre 0.16 y 1.
	float born = smoothstep(0.0, 0.2, age);
	float fade = 1.0 - smoothstep(0.16, 1.0, age);
	float across = abs(UV.y * 2.0 - 1.0);
	float radial = pow(clamp(1.0 - across, 0.0, 1.0), edge_power);
	vec2 flow_uv = vec2(UV.x * 9.0 - TIME * 2.0, UV.y * 1.6);
	float flow_n = blur_noise(flow_uv) * 0.65 + blur_noise(flow_uv * 2.07 + vec2(3.7, 1.9)) * 0.35;
	float mask = clamp(radial * born * fade * mix(0.65, 1.2, flow_n) * COLOR.a, 0.0, 1.0);

	float alpha = mask * opacity;
	float dithered = alpha < blur_bayer(FRAGCOORD.xy) ? 0.0 : 1.0;
	alpha = mix(alpha, dithered, dither_strength);
	if (alpha <= 0.002) {
		discard;
	}

	vec2 refract_offset = (vec2(flow_n, blur_noise(flow_uv + vec2(9.1, 4.3))) - 0.5) * 2.0
			* refract_strength * mask;
	vec2 uv_min = vec2(0.001);
	vec2 uv_max = vec2(0.999);
	vec2 uv_base = clamp(SCREEN_UV + refract_offset, uv_min, uv_max);
	float blur_weight = smoothstep(0.0, 0.45, mask);
	vec2 tex_size = vec2(textureSize(screen_tex, 0));
	float aspect = tex_size.y / max(tex_size.x, 1.0);
	vec2 step_uv = vec2(blur_radius * aspect, blur_radius) * blur_weight;
	float lod = blur_lod * blur_weight;

	// Kernel gaussiano 3x3 + mipmap, igual que body_wind_trail.
	vec3 bg = textureLod(screen_tex, uv_base, lod).rgb * 0.25;
	bg += textureLod(screen_tex, clamp(uv_base + vec2(step_uv.x, 0.0), uv_min, uv_max), lod).rgb * 0.125;
	bg += textureLod(screen_tex, clamp(uv_base + vec2(-step_uv.x, 0.0), uv_min, uv_max), lod).rgb * 0.125;
	bg += textureLod(screen_tex, clamp(uv_base + vec2(0.0, step_uv.y), uv_min, uv_max), lod).rgb * 0.125;
	bg += textureLod(screen_tex, clamp(uv_base + vec2(0.0, -step_uv.y), uv_min, uv_max), lod).rgb * 0.125;
	bg += textureLod(screen_tex, clamp(uv_base + step_uv, uv_min, uv_max), lod).rgb * 0.0625;
	bg += textureLod(screen_tex, clamp(uv_base - step_uv, uv_min, uv_max), lod).rgb * 0.0625;
	bg += textureLod(screen_tex, clamp(uv_base + vec2(step_uv.x, -step_uv.y), uv_min, uv_max), lod).rgb * 0.0625;
	bg += textureLod(screen_tex, clamp(uv_base + vec2(-step_uv.x, step_uv.y), uv_min, uv_max), lod).rgb * 0.0625;

	// Sin tinte: transparente puro que aclara el fondo en proporcion a la mascara.
	ALBEDO = bg * (1.0 + brightness * mask);
	ALPHA = alpha;
}

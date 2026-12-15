shader_type spatial;
// Dithering Bayer 4x4 en verde brillante sobre todo el modelo del personaje durante el dash
// (BodyEvapTrail). Se aplica como material_override temporal mientras dither_amount > 0 y vuelve a
// null al rearmarse el personaje. Corre en pass transparente (ALPHA + depth_draw_never) para que
// PixelArtOutlinePost no dibuje contornos negros alrededor de cada punto de la trama.
render_mode cull_disabled, blend_mix, depth_draw_never, fog_disabled;

group_uniforms Base;
uniform bool has_albedo_texture = false;
uniform sampler2D albedo_texture : source_color, filter_nearest;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy : hint_range(0.0, 10.0, 0.05) = 0.0;

group_uniforms Dither;
// Intensidad del efecto: 0 = personaje solido normal, 1 = todo el personaje en dither verde brillante.
uniform float dither_amount : hint_range(0.0, 1.0, 0.01) = 0.0;
// Color del verde mas brillante (#BEFF31 por default, configurable por perfil).
uniform vec4 dither_color : source_color = vec4(0.7451, 1.0, 0.1922, 1.0);
// Intensidad emisiva del verde brillante.
uniform float dither_energy : hint_range(0.0, 8.0, 0.05) = 1.65;
// Cobertura de puntos Bayer cuando dither_amount = 1 (0 = desaparece del todo, 0.45 = silueta dithered).
uniform float dither_coverage : hint_range(0.0, 1.0, 0.01) = 0.45;
// Ruido 3D animado para que la trama vibre organicamente sobre el cuerpo.
uniform float dither_noise : hint_range(0.0, 0.5, 0.01) = 0.18;
uniform float dither_noise_scale : hint_range(0.5, 16.0, 0.1) = 4.5;
// Tamano del bloque de trama Bayer 4x4 (2.0 = mismo grano que el trail del dash).
uniform float dither_pixel_size : hint_range(1.0, 6.0, 1.0) = 2.0;

varying vec3 v_world;

float dither_hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453123);
}

float dither_noise_3d(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(dither_hash(i), dither_hash(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(dither_hash(i + vec3(0.0, 1.0, 0.0)), dither_hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y);
	float b = mix(mix(dither_hash(i + vec3(0.0, 0.0, 1.0)), dither_hash(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(dither_hash(i + vec3(0.0, 1.0, 1.0)), dither_hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y);
	return mix(a, b, f.z);
}

// Copia literal de pixel_toon_bayer().
float dither_bayer(vec2 fragcoord) {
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

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base_col = albedo_color.rgb;
	if (has_albedo_texture) {
		base_col *= texture(albedo_texture, UV).rgb;
	}

	float amt = clamp(dither_amount, 0.0, 1.0);
	float n = (dither_noise_3d(v_world * dither_noise_scale + vec3(0.0, TIME * 3.0, 0.0)) - 0.5) * 2.0;
	float target_cover = clamp(dither_coverage + n * dither_noise, 0.0, 1.0);
	float cover = mix(1.0, target_cover, amt) * albedo_color.a;
	if (cover < 0.999 && cover < dither_bayer(FRAGCOORD.xy)) {
		discard;
	}

	ALBEDO = mix(base_col, dither_color.rgb, amt);
	EMISSION = emission_color.rgb * emission_energy * (1.0 - amt)
			+ dither_color.rgb * dither_energy * amt;
	ALPHA = 1.0;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

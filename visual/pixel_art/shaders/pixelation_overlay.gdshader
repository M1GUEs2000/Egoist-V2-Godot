// Overlay fullscreen experimental basado en el tutorial compartido.
// Se monta como QuadMesh hijo de la Camera3D del PixelArtViewport.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled;

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform sampler2D normal_roughness_texture : hint_normal_roughness_texture, filter_nearest;
uniform float pixel_size : hint_range(0.5, 2.0, 0.1) = 0.5;
uniform float color_levels : hint_range(2.0, 100.0, 1.0) = 16.0;
// X se aplica antes de posterizar; Y, despues de ajustar cada nivel.
uniform vec2 gamma = vec2(0.9, 1.1);
uniform float depth_threshold : hint_range(0.0001, 0.1, 0.0001) = 0.004;
uniform float normal_threshold : hint_range(0.01, 1.0, 0.01) = 0.22;
uniform float outline_strength : hint_range(0.0, 1.0, 0.01) = 0.85;
uniform float outline_darkening : hint_range(0.0, 1.0, 0.01) = 0.38;

// Combinador experimental: cada efecto se puede activar y ajustar por separado.
uniform bool kuwahara_enabled = false;
uniform float kuwahara_strength : hint_range(0.0, 1.0, 0.01) = 1.0;
uniform int kuwahara_radius : hint_range(1, 3, 1) = 1;
uniform bool chromatic_aberration_enabled = false;
uniform float chromatic_aberration_strength : hint_range(0.0, 1.0, 0.01) = 1.0;
uniform float chromatic_aberration_amount : hint_range(0.0, 0.03, 0.001) = 0.006;
uniform vec4 chromatic_red_tint : source_color = vec4(1.0, 0.0, 0.0, 1.0);
uniform vec4 chromatic_green_tint : source_color = vec4(0.0, 1.0, 0.0, 1.0);
uniform vec4 chromatic_blue_tint : source_color = vec4(0.0, 0.0, 1.0, 1.0);
uniform bool scanlines_enabled = false;
uniform float scanlines_strength : hint_range(0.0, 1.0, 0.01) = 0.15;

void vertex() {
	// Escribe el quad en clip space: siempre llena la pantalla, sin depender de la camara.
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float depth_difference(vec2 center_uv, vec2 offset) {
	return abs(texture(depth_texture, center_uv).r - texture(depth_texture, center_uv + offset).r);
}

float normal_difference(vec3 center_normal, vec2 neighbor_uv) {
	vec3 neighbor_normal = texture(normal_roughness_texture, neighbor_uv).rgb * 2.0 - 1.0;
	return 1.0 - clamp(dot(center_normal, normalize(neighbor_normal)), -1.0, 1.0);
}

vec4 kuwahara_region(vec2 uv, vec2 texel, int x_direction, int y_direction) {
	vec3 sum = vec3(0.0);
	float luminance_sum = 0.0;
	float luminance_squared_sum = 0.0;
	float count = 0.0;
	for (int y = 0; y <= 3; y++) {
		for (int x = 0; x <= 3; x++) {
			if (x <= kuwahara_radius && y <= kuwahara_radius) {
				vec3 sample_color = texture(screen_texture, uv + vec2(float(x * x_direction), float(y * y_direction)) * texel).rgb;
				float luminance = dot(sample_color, vec3(0.3, 0.59, 0.11));
				sum += sample_color;
				luminance_sum += luminance;
				luminance_squared_sum += luminance * luminance;
				count += 1.0;
			}
		}
	}
	vec3 mean = sum / count;
	float luminance_mean = luminance_sum / count;
	float variance = luminance_squared_sum / count - luminance_mean * luminance_mean;
	return vec4(mean, variance);
}

vec3 kuwahara_filter(vec2 uv, vec2 texel) {
	vec4 best = kuwahara_region(uv, texel, -1, -1);
	vec4 candidate = kuwahara_region(uv, texel, 1, 1);
	if (candidate.a < best.a) { best = candidate; }
	candidate = kuwahara_region(uv, texel, -1, 1);
	if (candidate.a < best.a) { best = candidate; }
	candidate = kuwahara_region(uv, texel, 1, -1);
	if (candidate.a < best.a) { best = candidate; }
	return best.rgb;
}

void fragment() {
	vec2 texture_size = vec2(textureSize(screen_texture, 0));
	// Dos pixeles de render por paso evita divisiones fraccionales que generan lineas largas.
	vec2 pixel_count = max(texture_size / (pixel_size * 2.0), vec2(1.0));
	vec2 pixelated_uv = floor(SCREEN_UV * pixel_count) / pixel_count;
	vec3 color = texture(screen_texture, pixelated_uv).rgb;

	// Posterizacion del tutorial: cuantiza el brillo a su nivel mas cercano y conserva el matiz
	// original mediante una proporcion. El guard evita dividir por cero en negro puro.
	color = pow(max(color, vec3(0.0)), vec3(gamma.x));
	float grayscale = max(color.r, max(color.g, color.b));
	float lower = floor(grayscale * color_levels) / color_levels;
	float higher = ceil(grayscale * color_levels) / color_levels;
	float lower_difference = abs(lower - grayscale);
	float higher_difference = abs(higher - grayscale);
	float level = lower_difference < higher_difference ? lower : higher;
	float adjustment = grayscale > 0.0 ? level / grayscale : 0.0;
	color *= adjustment;
	color = pow(max(color, vec3(0.0)), vec3(gamma.y));

	// Este pase queda despues del outline original; por eso vuelve a calcular el borde sobre la
	// imagen pixelada antes de escribir, en vez de taparlo con una copia limpia de la pantalla.
	vec2 texel = vec2(1.0) / texture_size;
	vec3 center_normal = normalize(texture(normal_roughness_texture, pixelated_uv).rgb * 2.0 - 1.0);
	float depth_edge = max(
		depth_difference(pixelated_uv, vec2(texel.x, 0.0)),
		depth_difference(pixelated_uv, vec2(0.0, texel.y))
	);
	float normal_edge = max(
		normal_difference(center_normal, pixelated_uv + vec2(texel.x, 0.0)),
		normal_difference(center_normal, pixelated_uv + vec2(0.0, texel.y))
	);
	float edge = max(
		smoothstep(depth_threshold, depth_threshold * 2.0, depth_edge),
		smoothstep(normal_threshold, normal_threshold * 2.0, normal_edge)
	) * outline_strength;

	vec3 final_color = color;
	if (kuwahara_enabled) {
		final_color = mix(final_color, kuwahara_filter(pixelated_uv, texel), kuwahara_strength);
	}
	if (chromatic_aberration_enabled) {
		vec2 direction = pixelated_uv - vec2(0.5);
		vec3 red_sample = texture(screen_texture, pixelated_uv + direction * chromatic_aberration_amount).rgb;
		vec3 green_sample = texture(screen_texture, pixelated_uv + direction * (chromatic_aberration_amount * 0.66)).rgb;
		vec3 blue_sample = texture(screen_texture, pixelated_uv - direction * chromatic_aberration_amount).rgb;
		vec3 aberrated = red_sample * chromatic_red_tint.rgb;
		aberrated += green_sample * chromatic_green_tint.rgb;
		aberrated += blue_sample * chromatic_blue_tint.rgb;
		final_color = mix(final_color, aberrated, chromatic_aberration_strength);
	}
	if (scanlines_enabled) {
		float scanline = sin(FRAGCOORD.y * 3.14159265) * 0.5 + 0.5;
		final_color *= 1.0 - scanline * scanlines_strength;
	}
	// Siempre despues de los filtros: ninguno puede tapar las outlines.
	ALBEDO = mix(final_color, final_color * outline_darkening, edge);
	ALPHA = 1.0;
}

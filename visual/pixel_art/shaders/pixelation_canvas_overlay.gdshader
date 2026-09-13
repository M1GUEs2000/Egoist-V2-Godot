// Postproceso final del PixelArtViewport. Se aplica al TextureRect ya compuesto,
// por lo que conserva WorldBurn y todos los VFX que renderiza el SubViewport.
shader_type canvas_item;

uniform float pixel_size : hint_range(0.5, 2.0, 0.1) = 0.5;
uniform float color_levels : hint_range(2.0, 100.0, 1.0) = 16.0;
uniform vec2 gamma = vec2(0.9, 1.1);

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

void fragment() {
	vec2 texture_size = vec2(textureSize(TEXTURE, 0));
	vec2 pixel_count = max(texture_size / (pixel_size * 2.0), vec2(1.0));
	vec2 pixelated_uv = floor(UV * pixel_count) / pixel_count;
	vec4 source = texture(TEXTURE, pixelated_uv);
	vec3 color = source.rgb;

	color = pow(max(color, vec3(0.0)), vec3(gamma.x));
	float grayscale = max(color.r, max(color.g, color.b));
	float lower = floor(grayscale * color_levels) / color_levels;
	float higher = ceil(grayscale * color_levels) / color_levels;
	float level = abs(lower - grayscale) < abs(higher - grayscale) ? lower : higher;
	float adjustment = grayscale > 0.0 ? level / grayscale : 0.0;
	color = pow(max(color * adjustment, vec3(0.0)), vec3(gamma.y));

	vec2 texel = vec2(1.0) / texture_size;
	vec3 final_color = color;
	if (kuwahara_enabled) {
		vec3 sums[4] = vec3[](vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0));
		vec2 luminance_sums[4] = vec2[](vec2(0.0), vec2(0.0), vec2(0.0), vec2(0.0));
		float counts[4] = float[](0.0, 0.0, 0.0, 0.0);
		for (int y = -3; y <= 3; y++) {
			for (int x = -3; x <= 3; x++) {
				if (abs(x) <= kuwahara_radius && abs(y) <= kuwahara_radius) {
					vec3 sample_color = texture(TEXTURE, pixelated_uv + vec2(float(x), float(y)) * texel).rgb;
					float luminance = dot(sample_color, vec3(0.3, 0.59, 0.11));
					if (x <= 0 && y <= 0) { sums[0] += sample_color; luminance_sums[0] += vec2(luminance, luminance * luminance); counts[0] += 1.0; }
					if (x >= 0 && y >= 0) { sums[1] += sample_color; luminance_sums[1] += vec2(luminance, luminance * luminance); counts[1] += 1.0; }
					if (x <= 0 && y >= 0) { sums[2] += sample_color; luminance_sums[2] += vec2(luminance, luminance * luminance); counts[2] += 1.0; }
					if (x >= 0 && y <= 0) { sums[3] += sample_color; luminance_sums[3] += vec2(luminance, luminance * luminance); counts[3] += 1.0; }
				}
			}
		}
		vec3 filtered = sums[0] / counts[0];
		float mean = luminance_sums[0].x / counts[0];
		float best_variance = luminance_sums[0].y / counts[0] - mean * mean;
		for (int region = 1; region < 4; region++) {
			mean = luminance_sums[region].x / counts[region];
			float variance = luminance_sums[region].y / counts[region] - mean * mean;
			if (variance < best_variance) { best_variance = variance; filtered = sums[region] / counts[region]; }
		}
		final_color = mix(final_color, filtered, kuwahara_strength);
	}
	if (chromatic_aberration_enabled) {
		vec2 direction = pixelated_uv - vec2(0.5);
		vec3 aberrated = texture(TEXTURE, pixelated_uv + direction * chromatic_aberration_amount).rgb * chromatic_red_tint.rgb;
		aberrated += texture(TEXTURE, pixelated_uv + direction * (chromatic_aberration_amount * 0.66)).rgb * chromatic_green_tint.rgb;
		aberrated += texture(TEXTURE, pixelated_uv - direction * chromatic_aberration_amount).rgb * chromatic_blue_tint.rgb;
		final_color = mix(final_color, aberrated, chromatic_aberration_strength);
	}
	if (scanlines_enabled) {
		float scanline = sin(UV.y * texture_size.y * 3.14159265) * 0.5 + 0.5;
		final_color *= 1.0 - scanline * scanlines_strength;
	}

	COLOR = vec4(final_color, source.a);
}

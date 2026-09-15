shader_type spatial;
render_mode specular_disabled;

// Misma paleta y el mismo par de ruidos/umbrales que grass_zoned.gdshader, para que el piso
// caiga en la MISMA zona que el cesped que tiene encima en ese punto del mundo.
uniform vec4 albedo1 : source_color = vec4(0.52156866, 0.7529412, 0.6313726, 1.0);
uniform vec4 albedo2 : source_color = vec4(0.5176471, 0.7882353, 0.827451, 1.0);
uniform vec4 albedo3 : source_color = vec4(0.47058824, 0.7529412, 0.75686276, 1.0);
uniform sampler2D albedo2_noise : repeat_enable, filter_linear;
uniform sampler2D albedo3_noise : repeat_enable, filter_linear;
uniform float albedo2_patch_size : hint_range(0.5, 200.0, 0.1) = 76.0;
uniform float albedo3_patch_size : hint_range(0.5, 200.0, 0.1) = 64.7;
uniform float albedo2_threshold : hint_range(0.0, 1.0, 0.005) = 0.53;
uniform float albedo3_threshold : hint_range(0.0, 1.0, 0.005) = 0.59;

uniform float outline_mask = 1.0;
// Mismo control que grass_zoned.gdshader: a 0 la luz directa no tine el piso con su color.
uniform float light_color_amount : hint_range(0.0, 1.0, 0.05) = 1.0;
uniform float light_wrap : hint_range(0.0, 1.0) = 0.5;
uniform float light_steps : hint_range(2.0, 8.0, 1.0) = 3.0;

varying vec4 world_pos;

void vertex() {
	world_pos = MODEL_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	float n2 = texture(albedo2_noise, world_pos.xz / max(albedo2_patch_size, 0.01)).r;
	float n3 = texture(albedo3_noise, world_pos.xz / max(albedo3_patch_size, 0.01)).r;
	vec3 zone_color = albedo1.rgb;
	if (n2 > albedo2_threshold) { zone_color = albedo2.rgb; }
	if (n3 > albedo3_threshold) { zone_color = albedo3.rgb; }

	ALBEDO = zone_color;
	SPECULAR = 0.0;
	ROUGHNESS = outline_mask;
}

void light() {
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

// Geometria cesped_referencia: UV.v importada raiz=1, punta=0 (glTF invierte V). Pixelado en PixelArtViewport.
shader_type spatial;
render_mode cull_disabled, world_vertex_coords;

group_uniforms Colors;
uniform sampler2D noise_texture : repeat_enable, filter_linear;
uniform sampler2D color_gradient : source_color, repeat_disable, filter_linear;
uniform float random_variation : hint_range(0.0, 1.0, 0.001) = 0.015;
uniform float root_darkness : hint_range(0.0, 1.0) = 0.60;
uniform vec4 tip_color : source_color = vec4(0.90, 0.94, 0.55, 1.0);
uniform float tip_brightness : hint_range(0.0, 1.0) = 0.35;
group_uniforms Shape;
// Billboard cilindrico opcional: conserva escala y verticalidad, no inclina el mechon.
uniform bool billboard = false;
group_uniforms Wind;
uniform sampler2D wind_texture : repeat_enable, filter_linear;
uniform vec2 wind_velocity = vec2(1.0, 0.6);
uniform float wind_strength : hint_range(0.0, 1.0) = 0.18;
group_uniforms PlayerDisplacement;
uniform vec3 player_position = vec3(100000.0);
uniform float player_radius : hint_range(0.5, 10.0) = 1.4;
uniform float player_falloff_power : hint_range(0.5, 6.0) = 2.0;
uniform float player_strength : hint_range(0.0, 2.0) = 0.65;
group_uniforms Light;
uniform float light_color_amount : hint_range(0.0, 1.0) = 1.0;
uniform float light_wrap : hint_range(0.0, 1.0) = 0.5;
uniform float light_steps : hint_range(2.0, 8.0, 1.0) = 4.0;
varying flat vec3 tuft_origin;
varying float leaf_tone;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	tuft_origin = MODEL_MATRIX[3].xyz;
	float height = clamp(1.0 - UV.y, 0.0, 1.0);
	float bend = height * height;
	leaf_tone = clamp(COLOR.g / max(0.095 + 0.51 * height, 0.095), 0.8, 1.2);
	if (billboard) {
		vec3 local = (inverse(MODEL_MATRIX) * vec4(VERTEX, 1.0)).xyz;
		vec3 right = normalize(vec3(MAIN_CAM_INV_VIEW_MATRIX[0].x, 0.0, MAIN_CAM_INV_VIEW_MATRIX[0].z));
		vec3 back = cross(right, vec3(0.0, 1.0, 0.0));
		VERTEX = tuft_origin + right * local.x * length(MODEL_MATRIX[0].xyz)
			+ vec3(0.0, local.y * length(MODEL_MATRIX[1].xyz), 0.0)
			+ back * local.z * length(MODEL_MATRIX[2].xyz);
	}
	vec3 original = VERTEX;
	float gust = texture(wind_texture, tuft_origin.xz * 0.09 - TIME * wind_velocity * 0.025).r;
	float ripple = sin(dot(original.xz, vec2(2.1, 1.3)) + TIME * 2.6);
	vec2 sway = wind_velocity * wind_strength * (0.25 + gust * 0.65 + ripple * 0.10);
	vec2 delta = original.xz - player_position.xz;
	float distance_to_player = length(delta);
	vec2 away = delta / max(distance_to_player, 0.001);
	// No empujar cuando el jugador pasa por encima o debajo del parche.
	float vertical_mask = 1.0 - smoothstep(0.6, 1.8, abs(player_position.y - tuft_origin.y));
	float influence = pow(clamp(1.0 - distance_to_player / max(player_radius, 0.01), 0.0, 1.0), player_falloff_power) * vertical_mask;
	vec2 displacement = sway + away * influence * player_strength;
	// Contrato con el margen del culler en StylizedGrass.
	displacement *= min(1.0, 2.5 / max(length(displacement), 0.001));
	VERTEX.xz += displacement * bend;
	VERTEX.y -= min(length(displacement) * 0.20, max(original.y - tuft_origin.y, 0.0) * 0.65) * bend;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float patch = texture(noise_texture, tuft_origin.xz * 0.10).r;
	if (hash(tuft_origin.xz) < random_variation) patch = clamp(patch + 0.35, 0.0, 1.0);
	vec3 palette = texture(color_gradient, vec2(patch, 0.0)).rgb;
	float height = clamp(1.0 - UV.y, 0.0, 1.0);
	vec3 tip = mix(palette, tip_color.rgb, tip_brightness);
	ALBEDO = mix(palette * (1.0 - root_darkness), tip, smoothstep(0.0, 1.0, height)) * leaf_tone;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float ndotl = max(dot(normalize(NORMAL), normalize(LIGHT)), 0.0);
	float wrapped = mix(ndotl, ndotl * 0.5 + 0.5, light_wrap);
	float stepped = floor(wrapped * light_steps + 0.5) / light_steps;
	vec3 tint = mix(vec3(1.0), LIGHT_COLOR, light_color_amount);
	DIFFUSE_LIGHT += tint * stepped * ATTENUATION;
}

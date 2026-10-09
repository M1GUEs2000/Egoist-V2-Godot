shader_type spatial;
// Calor del trail de las manos (HandHeatTrail): el aire tiembla detras de la mano. Portada del
// material Trail_Calor de tools/art_sources/slash_vfx_anatomy.blend (escena TrailAire). En Blender
// era un pase aparte (view layer CalorPass) con el ruido como vector de distorsion; aca la cinta lee
// la pantalla y la desplaza con ese ruido, enmascarada por el mismo TrailMask que la estela.
//
// Contrato UV: el de visual/hand_heat_trail_estela.gdshader (UV.x = edad, UV.y = a lo ancho).
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;

group_uniforms Forma;
uniform float max_alpha : hint_range(0.0, 4.0, 0.05) = 1.0;
uniform float fade_power : hint_range(0.1, 4.0, 0.05) = 1.2;
uniform float core : hint_range(0.05, 4.0, 0.05) = 0.6;
uniform float breakup : hint_range(0.0, 1.0, 0.01) = 0.3;

group_uniforms Distorsion;
// Desplazamiento maximo, en fraccion de pantalla. Es la fuerza del temblor.
uniform float strength : hint_range(0.0, 0.08, 0.001) = 0.012;
// Escala del ruido en mundo (Blender: 7) y velocidad del hervor.
uniform float noise_scale : hint_range(0.1, 30.0, 0.1) = 7.0;
uniform float noise_speed : hint_range(0.0, 10.0, 0.1) = 3.0;
// Tinte del aire caliente: alpha = cuanto se nota. 0 = distorsion pura.
uniform vec4 heat_tint : source_color = vec4(1.0, 0.85, 0.6, 0.0);
// Tinte runtime (HandHeatTrail.set_tint); multiplica heat_tint.
instance uniform vec4 tint_color : source_color = vec4(1.0);

group_uniforms Trama;
uniform float dither_pixel_size : hint_range(1.0, 6.0, 1.0) = 3.0;

varying vec3 v_world;

float heat_hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float heat_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(heat_hash(i), heat_hash(i + vec3(1, 0, 0)), f.x),
			mix(heat_hash(i + vec3(0, 1, 0)), heat_hash(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(heat_hash(i + vec3(0, 0, 1)), heat_hash(i + vec3(1, 0, 1)), f.x),
			mix(heat_hash(i + vec3(0, 1, 1)), heat_hash(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

// Copia literal de pixel_toon_bayer().
float heat_bayer(vec2 fragcoord) {
	vec2 cell = floor(fragcoord / dither_pixel_size);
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
	float age = clamp(UV.x, 0.0, 1.0);
	float fade = pow(clamp(1.0 - age, 0.0, 1.0), fade_power);
	float across = abs(UV.y * 2.0 - 1.0);
	float profile = pow(clamp(1.0 - across / ((1.0 - age) * 0.7 + 0.3), 0.0, 1.0), core);
	vec3 p = v_world * noise_scale + vec3(0.0, 0.0, TIME * noise_speed);
	float nx = heat_noise(p);
	float ny = heat_noise(p + vec3(17.3, 5.1, 9.7));
	float erode = clamp(1.0 - (1.0 - nx) * breakup * age, 0.0, 1.0);
	float mask = min(fade * profile * erode * max_alpha, 1.0);
	if (mask < heat_bayer(FRAGCOORD.xy)) {
		discard;
	}
	vec2 offset = (vec2(nx, ny) - 0.5) * 2.0 * strength * mask;
	vec3 behind = texture(screen_tex, SCREEN_UV + offset).rgb;
	vec3 tint = heat_tint.rgb * tint_color.rgb;
	ALBEDO = mix(behind, behind * tint * 1.5, heat_tint.a * mask);
	ALPHA = 1.0;
}

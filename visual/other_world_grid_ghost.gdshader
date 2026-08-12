shader_type spatial;
// Representación no sólida de las celdas que pertenecen al otro mundo.
// La GridMap de gameplay puede quitar sus celdas para retirar colisión; una GridMap visual gemela
// conserva las meshes y este shader decide por pixel cuál es el mundo opuesto a cada lado del scan.
render_mode blend_add, cull_disabled, unshaded, shadows_disabled, depth_draw_never;

global uniform vec3 burn_origin;
global uniform float burn_radius;
global uniform int burn_world;

uniform int affiliation : hint_range(0, 1) = 0;
uniform vec3 ghost_color : source_color = vec3(0.35, 0.05, 0.8);
uniform float fill_alpha : hint_range(0.0, 1.0) = 0.1;
uniform float fill_energy : hint_range(0.0, 8.0) = 0.75;
uniform float rim_alpha : hint_range(0.0, 1.0) = 0.9;
uniform float rim_energy : hint_range(0.0, 12.0) = 3.2;
uniform float rim_power : hint_range(0.5, 8.0) = 2.6;
uniform float smoke_amount : hint_range(0.0, 1.0) = 0.6;
uniform float smoke_scale : hint_range(0.02, 2.0) = 0.24;
uniform float smoke_speed : hint_range(0.0, 2.0) = 0.22;
// Contrato del efecto original: midpoint + height * sin(TIME * TAU / width).
// Por debajo de cero no existe presencia; por encima, todo respira con su progreso 0..1.
uniform float pulse_curve_width : hint_range(0.01, 60.0) = 2.2;
uniform float pulse_curve_height : hint_range(0.01, 20.0) = 1.0;
uniform float pulse_curve_midpoint : hint_range(-20.0, 20.0) = 0.2;
uniform float burn_erosion : hint_range(0.0, 8.0) = 2.6;
uniform float burn_erosion_scale : hint_range(0.01, 1.0) = 0.14;

varying vec3 v_world;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Dentro del frente ya manda burn_world; afuera todavía manda el mundo anterior.
	float eroded_distance = distance(v_world, burn_origin)
			+ (value_noise(v_world.xz * burn_erosion_scale) - 0.5) * burn_erosion;
	bool inside = eroded_distance < burn_radius;
	int local_world = inside ? burn_world : 1 - burn_world;
	if (affiliation == local_world) {
		discard;
	}
	float pulse_value = pulse_curve_midpoint
			+ pulse_curve_height * sin(TIME * TAU / max(pulse_curve_width, 0.01));
	float pulse_progress = 0.0;
	if (pulse_value > 0.0) {
		pulse_progress = clamp((pulse_value - (pulse_curve_midpoint - pulse_curve_height))
				/ max(pulse_curve_height * 2.0, 0.0001), 0.0, 1.0);
	}

	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), rim_power);

	// Dos paneos baratos en planos distintos rompen el relleno en velos ascendentes continuos.
	float smoke_a = value_noise(v_world.xy * smoke_scale + vec2(0.0, -TIME * smoke_speed));
	float smoke_b = value_noise(v_world.zy * smoke_scale * 1.73
			+ vec2(4.1, -TIME * smoke_speed * 0.67));
	float smoke = smoothstep(0.22, 0.82, mix(smoke_a, smoke_b, 0.5));
	float fill = mix(1.0, smoke, smoke_amount);

	// El relleno es estable; solo el contorno se enciende y apaga con la senoide.
	ALBEDO = ghost_color * (fill * fill_energy + rim * rim_energy * pulse_progress);
	ALPHA = clamp(fill * fill_alpha + rim * rim_alpha * pulse_progress, 0.0, 1.0);
	if (ALPHA <= 0.0001) {
		discard;
	}
}

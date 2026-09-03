shader_type spatial;
// Lock-on de ledge sobre un unico quad billboard. UV contiene todo el dibujo procedural:
// un halo ancho (base) y un aro fino pulsante (highlight), sin texturas ni samplers.
render_mode blend_mix, cull_disabled, unshaded, shadows_disabled, depth_draw_never;

uniform vec4 color : source_color = vec4(1.0, 0.02, 0.42, 1.0);
uniform float ring_radius : hint_range(0.1, 0.48) = 0.34;
uniform float ring_thickness : hint_range(0.005, 0.2) = 0.045;
uniform float glow_width : hint_range(0.01, 0.3) = 0.12;
uniform float brightness : hint_range(0.0, 8.0) = 2.4;
uniform float pulse_speed : hint_range(0.0, 12.0) = 4.0;

void vertex() {
	mat4 mv = VIEW_MATRIX * MODEL_MATRIX;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = mat4(
		vec4(sx, 0.0, 0.0, 0.0),
		vec4(0.0, sy, 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0),
		mv[3]);
}

void fragment() {
	float distance_to_center = length(UV - vec2(0.5));
	float pulse = 0.82 + 0.18 * sin(TIME * pulse_speed);
	float ring_distance = abs(distance_to_center - ring_radius);
	float core = 1.0 - smoothstep(ring_thickness * 0.45, ring_thickness, ring_distance);
	float halo = 1.0 - smoothstep(ring_thickness, ring_thickness + glow_width, ring_distance);
	float alpha = max(core, halo * 0.28) * color.a;
	ALBEDO = color.rgb * mix(0.8, brightness * pulse, core);
	ALPHA = alpha;
}

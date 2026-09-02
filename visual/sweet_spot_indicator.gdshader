shader_type spatial;
// Dos instancias de este shader forman el indicador de carga: el aro interior fija el objetivo y
// el exterior se contrae hasta tocarlo. No usa texturas ni particulas; toda la silueta es un SDF.
render_mode blend_mix, cull_disabled, unshaded, shadows_disabled, depth_draw_never, depth_test_disabled;

uniform float radius : hint_range(0.0, 1.0) = 0.5;
uniform float ring_thickness : hint_range(0.005, 0.15) = 0.018;
uniform vec4 ring_color : source_color = vec4(1.0, 0.02, 0.1, 1.0);
uniform float brightness : hint_range(0.0, 8.0) = 2.2;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform float pulse_strength : hint_range(0.0, 1.0) = 0.0;
uniform float pulse_speed : hint_range(0.0, 30.0) = 12.0;

void vertex() {
	// Billboard que conserva la escala del nodo para que el reloj se lea igual durante cualquier clip.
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
	float from_center = length((UV - vec2(0.5)) * 2.0);
	float ring = 1.0 - smoothstep(0.0, ring_thickness, abs(from_center - radius));
	float pulse = 1.0 + sin(TIME * pulse_speed) * pulse_strength;
	ALBEDO = ring_color.rgb * brightness * pulse;
	ALPHA = ring * ring_color.a * opacity;
}

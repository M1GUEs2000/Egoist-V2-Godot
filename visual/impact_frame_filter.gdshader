// Impact frame (ver ImpactFrameFilter). La pantalla pasa a dos tintas puras —umbral de luminancia, sin
// grises— y encima van lineas de velocidad radiales que nacen en el punto del impacto (el Player). Las
// lineas se pintan en la tinta contraria a lo que tapan, asi se leen sobre blanco y sobre negro.
// Cada frame cambia `seed` (otras lineas) e `inverted` (blanco<->negro): el contraste entre frames.
shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;
// Origen del impacto en UV de pantalla.
uniform vec2 center = vec2(0.5);
// Luminancia desde la que un pixel es papel; debajo, tinta.
uniform float threshold : hint_range(0.0, 1.0, 0.01) = 0.35;
// Fraccion de las ranuras angulares que llevan linea. 0 = sin lineas.
uniform float lines : hint_range(0.0, 1.0, 0.01) = 0.35;
// Ranuras angulares alrededor del centro: mas = lineas mas finas y apretadas.
uniform float line_count = 96.0;
// Hueco limpio alrededor del impacto, en altos de pantalla: ahi no entra ninguna linea.
uniform float clear_radius = 0.12;
uniform bool inverted = false;
uniform float seed = 0.0;
uniform vec4 ink : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 paper : source_color = vec4(1.0, 1.0, 1.0, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec3 base = texture(screen_texture, SCREEN_UV).rgb;
	float value = step(threshold, dot(base, vec3(0.299, 0.587, 0.114)));
	vec2 aspect = vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	vec2 offset = (SCREEN_UV - center) * aspect;
	float dist = length(offset);
	float slot_pos = (atan(offset.y, offset.x) / TAU + 0.5) * line_count;
	float slot = floor(slot_pos);
	// Cada ranura decide si lleva linea, donde arranca y que tan gruesa llega al borde.
	float has_line = step(1.0 - lines, hash(vec2(slot, seed)));
	float start = clear_radius + hash(vec2(slot, seed + 7.0)) * 0.35;
	float half_width = 0.12 + 0.33 * hash(vec2(slot, seed + 3.0));
	// Afinada en la punta: nace en un hilo y engorda hacia afuera.
	float taper = clamp((dist - start) / 0.3, 0.0, 1.0);
	float in_line = has_line * step(start, dist) * step(abs(fract(slot_pos) - 0.5), half_width * taper);
	value = abs(value - in_line);
	if (inverted) {
		value = 1.0 - value;
	}
	COLOR = mix(ink, paper, value);
}

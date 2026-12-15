shader_type spatial;
// Rayas del swing de la Espada (SwordSwingFx): trazos de tinta del color de la hoja con centro
// negro que siguen el arco. Port de TE_Rayas_* (Espadas_Cristal.blend). Un solo efecto: el color
// de la hoja entra por `blade_color`.
//
// Contrato (lo arma visual/sword_swing_fx.gd en espacio de mundo):
//   UV.x   = x del swing (tiempo desde que arranco, en unidades de `time_unit`).
//   UV.y   = a lo ancho del trazo (0..1).
//   UV2.x  = u local del trazo (0 = donde nace, 1 = donde termina).
//   UV2.y  = ancho del centro negro del trazo (|2y-1| < core es negro).
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform float progress = 0.0;
uniform float life : hint_range(0.05, 2.0, 0.01) = 0.32;
uniform float break_amount : hint_range(0.0, 1.0, 0.01) = 0.55;
uniform vec4 blade_color : source_color = vec4(0.745, 1.0, 0.192, 1.0);
uniform float energy : hint_range(0.0, 6.0, 0.05) = 1.0;

float streak_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float streak_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(streak_hash(i), streak_hash(i + vec2(1.0, 0.0)), f.x);
	float b = mix(streak_hash(i + vec2(0.0, 1.0)), streak_hash(i + vec2(1.0, 1.0)), f.x);
	return mix(a, b, f.y);
}

void fragment() {
	float age = (progress - UV.x) / max(life, 0.001);
	// La cola se rompe como tinta: cada punto se apaga antes o despues segun el ruido.
	float limit = 1.0 - break_amount * streak_noise(vec2(UV2.x * 7.0, UV.y * 1.5));
	if (age <= 0.0 || age >= limit) {
		discard;
	}
	bool core = abs(UV.y * 2.0 - 1.0) < UV2.y;
	ALBEDO = core ? vec3(0.0) : blade_color.rgb * energy;
}

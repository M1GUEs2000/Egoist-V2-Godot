shader_type spatial;
// Escamas del dash de humo (DashSmoke/Flakes): cuadraditos que se desprenden del corte del cuerpo.
// El color y la cobertura los pone el ParticleProcessMaterial: COLOR.rgb = verde o ceniza (rampa
// inicial con dos tramos), COLOR.a = cuanto le queda (rampa sobre la vida). Al bajar el alpha el
// dither se come la escama en vez de volverla traslucida, igual que el resto del efecto.
render_mode unshaded, cull_disabled, shadows_disabled;

// Multiplica el color. >1 entra en el bloom (las verdes); la ceniza oscura casi no cambia.
uniform float brightness : hint_range(0.0, 4.0, 0.01) = 1.8;
uniform float dither_pixel_size : hint_range(1.0, 6.0, 1.0) = 3.0;

// Copia literal de pixel_toon_bayer().
float flake_bayer(vec2 fragcoord) {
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
	// Billboard: la escama siempre de frente, conservando su escala y su giro de partícula.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1],
			INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	if (COLOR.a < flake_bayer(FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = COLOR.rgb * brightness;
}

shader_type spatial;
// Estela del trail de calor de las manos (HandHeatTrail). Portada del material Trail_Estela de
// tools/art_sources/slash_vfx_anatomy.blend (escena TrailAire): grupo TrailMask + Dither.
//
// Contrato UV (lo arma HandHeatTrail en mundo, de frente a la camara):
//   UV.x = EDAD de la muestra. 0 = recien salida de la mano, 1 = a punto de morir.
//   UV.y = A LO ANCHO de la cinta, 0..1.
//
// En Blender la edad salia de (Progress - UV.x) / Length sobre una malla horneada; aca la cinta se
// arma en runtime y la edad ya viene en UV.x. Opaca con discard + dither Bayer, como el resto de los
// VFX portados. Recibe sombras del sol via light() (mismo patron que smoke_dither.gdshader).
render_mode cull_disabled, ambient_light_disabled, specular_disabled;

group_uniforms Forma;
// Densidad maxima antes del corte. >1 llena el centro.
uniform float max_alpha : hint_range(0.0, 4.0, 0.05) = 1.4;
// Cuanto se apaga hacia la cola.
uniform float fade_power : hint_range(0.1, 4.0, 0.05) = 1.2;
// Curva del perfil a lo ancho. Bajo = cinta llena; alto = solo el centro.
uniform float core : hint_range(0.05, 4.0, 0.05) = 0.35;
// Cuanto rompe el ruido la cola.
uniform float breakup : hint_range(0.0, 1.0, 0.01) = 0.6;

group_uniforms Ruido;
// Escala del ruido en mundo, y su estiramiento por eje.
uniform float noise_scale : hint_range(0.1, 40.0, 0.1) = 6.0;
uniform float noise_speed : hint_range(0.0, 10.0, 0.1) = 3.0;

group_uniforms Color;
// Color base. El trail cambia por golpe (RT, cargado): eso lo pinta `tint_color` por instancia.
uniform vec4 color : source_color = vec4(1.0);
// Multiplica el color. >1 entra en el bloom.
uniform float brightness : hint_range(0.0, 6.0, 0.01) = 1.3;
// Tinte runtime (HandHeatTrail.set_tint). Blanco = manda `color`.
instance uniform vec4 tint_color : source_color = vec4(1.0);

group_uniforms Trama;
uniform float dither_pixel_size : hint_range(1.0, 6.0, 1.0) = 3.0;

group_uniforms Sombra;
// Color de la estela EN SOMBRA, como fraccion de su color al sol. Blanco = la sombra no la afecta.
// Es tambien el piso: sin sol en la escena queda en este tono, nunca en negro.
uniform vec4 shadow_tint : source_color = vec4(0.45, 0.42, 0.5, 1.0);
// Ancho de la franja tramada en el borde de la sombra. 0 = corte duro.
uniform float shadow_dither_width : hint_range(0.0, 1.0, 0.01) = 0.5;
// Cuanto suman las luces puntuales (antorchas) a la estela. 0 = las ignora.
uniform float point_light_strength : hint_range(0.0, 2.0, 0.01) = 0.0;

varying vec3 v_world;

float trail_hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float trail_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(trail_hash(i), trail_hash(i + vec3(1, 0, 0)), f.x),
			mix(trail_hash(i + vec3(0, 1, 0)), trail_hash(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(trail_hash(i + vec3(0, 0, 1)), trail_hash(i + vec3(1, 0, 1)), f.x),
			mix(trail_hash(i + vec3(0, 1, 1)), trail_hash(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

// Copia literal de pixel_toon_bayer().
float trail_bayer(vec2 fragcoord) {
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
	// TrailMask: fundido por edad, perfil que se afina hacia la cola, ruido que rompe la cola.
	float fade = pow(clamp(1.0 - age, 0.0, 1.0), fade_power);
	float across = abs(UV.y * 2.0 - 1.0);
	float profile = pow(clamp(1.0 - across / ((1.0 - age) * 0.7 + 0.3), 0.0, 1.0), core);
	float n = trail_noise(v_world * noise_scale + vec3(0.0, 0.0, TIME * noise_speed)) * 0.67
			+ trail_noise(v_world * noise_scale * 2.0 + vec3(TIME * noise_speed)) * 0.33;
	float erode = clamp(1.0 - (1.0 - n) * breakup * age, 0.0, 1.0);
	float alpha = fade * profile * erode * max_alpha;
	if (alpha < trail_bayer(FRAGCOORD.xy)) {
		discard;
	}
	vec3 base = color.rgb * tint_color.rgb * brightness;
	// En sombra queda base * shadow_tint (EMISSION); light() suma el resto hasta base al sol.
	ALBEDO = base;
	EMISSION = base * shadow_tint.rgb;
}

// Luz propia: del sol solo se lee la SOMBRA (ATTENUATION), no el angulo ni la intensidad, para que
// la estela al sol quede exactamente con su color y la sombra la lleve a shadow_tint.
void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float lit = ATTENUATION;
		if (shadow_dither_width > 0.0) {
			float ramp = clamp((lit - (0.5 - shadow_dither_width * 0.5)) / shadow_dither_width, 0.0, 1.0);
			lit = step(trail_bayer(FRAGCOORD.xy), ramp);
		} else {
			lit = step(0.5, lit);
		}
		DIFFUSE_LIGHT += (vec3(1.0) - shadow_tint.rgb) * lit;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * point_light_strength;
	}
}

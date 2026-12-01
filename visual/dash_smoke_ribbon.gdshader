shader_type spatial;
// Cinta del dash de humo (DashSmoke): estelas verdes finas y humo gris-negro. Portada del material
// DH_Humo / DH_HumoNegro de tools/art_sources/slash_vfx_anatomy.blend (escena DashHumo).
//
// Contrato UV (lo arma DashSmoke en mundo, de frente a la camara):
//   UV.x = EDAD de la muestra. 0 = recien salida del cuerpo, 1 = a punto de morir.
//   UV.y = A LO ANCHO de la cinta, 0..1.
//
// Va OPACA con discard + dither Bayer, no en mezcla: asi el depth ordena solo las estelas contra el
// humo y una misma estela queda por encima del humo en un tramo y por debajo en otro. Con alpha
// real habria que ordenar las cintas a mano y el cruce se perderia. Recibe sombras del sol via
// light() (mismo patron que smoke_dither.gdshader).
render_mode cull_disabled, ambient_light_disabled, specular_disabled;

group_uniforms Forma;
// Densidad maxima. >1 llena mas el centro antes de que el ruido lo rompa.
uniform float max_alpha : hint_range(0.0, 4.0, 0.05) = 1.8;
// Ancho visible al nacer (fraccion de la cinta).
uniform float base_width : hint_range(0.0, 1.0, 0.01) = 0.1;
// Cuanto se abre con la edad. El humo se infla; la estela casi no.
uniform float width_growth : hint_range(0.0, 2.0, 0.01) = 0.3;
// Fundido al nacer, en edad: evita el corte seco pegado al cuerpo.
uniform float head_soft : hint_range(0.0, 0.3, 0.005) = 0.04;
// Cuanto se apaga hacia la cola.
uniform float fade_power : hint_range(0.1, 4.0, 0.05) = 1.3;

group_uniforms Ruido;
// Escala del ruido en mundo.
uniform float noise_scale : hint_range(0.1, 10.0, 0.05) = 2.4;
// Estiramiento por eje: X bajo = vetas largas (estela); parejo = bultos (humo).
uniform vec3 noise_stretch = vec3(0.25, 1.5, 5.0);
// Umbral del ruido: entre lo y hi la cinta se rompe en jirones.
uniform float noise_lo : hint_range(0.0, 1.0, 0.01) = 0.42;
uniform float noise_hi : hint_range(0.0, 1.0, 0.01) = 0.58;
// Cuanto sube el umbral con la edad: la cola se deshace antes que la cabeza.
uniform float dissipate : hint_range(0.0, 2.0, 0.01) = 0.5;
// Velocidad del hervor.
uniform float boil_speed : hint_range(0.0, 5.0, 0.05) = 1.8;

group_uniforms Color;
// Rampa por edad: cabeza -> medio -> cola. El verde de traversal es #C1FE1A.
uniform vec4 head_color : source_color = vec4(0.93, 1.0, 0.63, 1.0);
uniform vec4 mid_color : source_color = vec4(0.757, 0.996, 0.102, 1.0);
uniform vec4 tail_color : source_color = vec4(0.38, 0.66, 0.0, 1.0);
// Donde cae el color del medio (0..1 de la edad).
uniform float mid_position : hint_range(0.01, 0.99, 0.01) = 0.2;
// Multiplica la rampa. >1 entra en el bloom (glow_hdr_threshold = 1).
uniform float brightness : hint_range(0.0, 4.0, 0.01) = 1.5;
// La rampa sale del COLOR de vertice en vez de los tres colores de arriba. Lo prende el dash de los
// golpes pagados: DashSmoke pinta cada muestra con el gradiente de las siluetas de combate. Apagado
// por default, asi que los materiales verdes se ven igual que siempre.
uniform bool use_vertex_color = false;
// Con use_vertex_color: cuanto se aclara hacia blanco la cabeza y el medio, y cuanto se oscurece la
// cola. Imitan la rampa verde (cabeza palida, medio puro, cola a la mitad).
uniform float head_whiten : hint_range(0.0, 1.0, 0.01) = 0.6;
uniform float mid_whiten : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform float tail_shade : hint_range(0.0, 1.5, 0.01) = 0.5;

group_uniforms Trama;
uniform float dither_pixel_size : hint_range(1.0, 6.0, 1.0) = 3.0;

group_uniforms Sombra;
// Color de la cinta EN SOMBRA, como fraccion de su color al sol. Blanco = la sombra no la afecta.
// Es tambien el piso: sin sol en la escena queda en este tono, nunca en negro.
uniform vec4 shadow_tint : source_color = vec4(0.45, 0.42, 0.5, 1.0);
// Ancho de la franja tramada en el borde de la sombra. 0 = corte duro.
uniform float shadow_dither_width : hint_range(0.0, 1.0, 0.01) = 0.5;
// Cuanto suman las luces puntuales (antorchas) a la cinta. 0 = las ignora.
uniform float point_light_strength : hint_range(0.0, 2.0, 0.01) = 0.0;

varying vec3 v_world;

float smoke_hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float smoke_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(smoke_hash(i), smoke_hash(i + vec3(1, 0, 0)), f.x),
			mix(smoke_hash(i + vec3(0, 1, 0)), smoke_hash(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(smoke_hash(i + vec3(0, 0, 1)), smoke_hash(i + vec3(1, 0, 1)), f.x),
			mix(smoke_hash(i + vec3(0, 1, 1)), smoke_hash(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

// FBM de 4 octavas con caida 0.62, como el Detail/Roughness del Noise de Blender.
float smoke_fbm(vec3 p) {
	float sum = 0.0;
	float amp = 0.5;
	float norm = 0.0;
	for (int o = 0; o < 4; o++) {
		sum += smoke_noise(p) * amp;
		norm += amp;
		p *= 2.0;
		amp *= 0.62;
	}
	return sum / norm;
}

// Copia literal de pixel_toon_bayer(): el humo trama con el mismo grano que el mundo.
float smoke_bayer(vec2 fragcoord) {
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
	float across = abs(UV.y * 2.0 - 1.0);
	float width = min(pow(age, 0.6) * width_growth + base_width, 1.0);
	float profile = 1.0 - smoothstep(width * 0.35, width, across);
	float fade = pow(1.0 - age, fade_power);
	float head = smoothstep(0.0, max(head_soft, 0.0001), age);
	float n = smoke_fbm(v_world * noise_stretch * noise_scale + vec3(0.0, 0.0, TIME * boil_speed));
	float erode = age * (0.15 + dissipate);
	float breakup = smoothstep(noise_lo + erode, noise_hi + erode, n);
	float alpha = clamp(fade * profile * breakup * head * max_alpha, 0.0, 1.0);
	if (alpha < smoke_bayer(FRAGCOORD.xy)) {
		discard;
	}
	vec3 head_c = head_color.rgb;
	vec3 mid_c = mid_color.rgb;
	vec3 tail_c = tail_color.rgb;
	if (use_vertex_color) {
		head_c = mix(COLOR.rgb, vec3(1.0), head_whiten);
		mid_c = mix(COLOR.rgb, vec3(1.0), mid_whiten);
		tail_c = COLOR.rgb * tail_shade;
	}
	vec3 col = age < mid_position
			? mix(head_c, mid_c, age / mid_position)
			: mix(mid_c, tail_c, (age - mid_position) / (1.0 - mid_position));
	vec3 base = col * brightness;
	// En sombra queda base * shadow_tint (EMISSION); light() suma el resto hasta base al sol.
	ALBEDO = base;
	EMISSION = base * shadow_tint.rgb;
}

// Luz propia: del sol solo se lee la SOMBRA (ATTENUATION), no el angulo ni la intensidad, para que
// la cinta al sol quede exactamente con su color y la sombra la lleve a shadow_tint.
void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float lit = ATTENUATION;
		if (shadow_dither_width > 0.0) {
			float ramp = clamp((lit - (0.5 - shadow_dither_width * 0.5)) / shadow_dither_width, 0.0, 1.0);
			lit = step(smoke_bayer(FRAGCOORD.xy), ramp);
		} else {
			lit = step(0.5, lit);
		}
		DIFFUSE_LIGHT += (vec3(1.0) - shadow_tint.rgb) * lit;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * point_light_strength;
	}
}

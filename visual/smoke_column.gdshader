shader_type spatial;
// Columna de humo tramado SIN particulas: una MultiMesh de quads fijos que este shader anima con
// TIME. Cada puff calcula su propia fase de vida, su altura, su deriva y su tamaño en vertex(); no
// hay simulacion ni process material. El fragment es el mismo de smoke_dither.gdshader (cards
// opacas con discard contra el Bayer 4x4 del cesped).
//
// Contrato de INSTANCE_CUSTOM (lo arma SmokeColumn al construir la MultiMesh):
//   r = desfase de vida 0..1. Reparto aureo: cualquier PREFIJO de instancias queda parejo en el
//       tiempo, asi el LOD puede recortar visible_instance_count sin dejar huecos en la columna.
//   g = angulo de salida lateral 0..1.
//   b = variacion de tamaño y de alcance lateral 0..1.
//
// Los knobs POR COLUMNA (largo, colores, tamaños, deriva) son `instance uniform`: cada SmokeColumn
// los empuja con set_instance_shader_parameter, asi varias columnas comparten ESTE material sin
// duplicarlo. Los de FORMA y TRAMA son uniforms normales del material compartido.
//
// skip_vertex_transform: vertex() escribe VERTEX ya en espacio de vista (billboard armado a mano).
// Recibe sombras: la luz la resuelve light() (ver abajo). ambient_light_disabled porque el color al
// sol ya es el aprobado; el ambiente lo subiria segun el nivel.
render_mode cull_disabled, ambient_light_disabled, specular_disabled, skip_vertex_transform;

// --- Por columna (los escribe SmokeColumn) ---
// Metros que sube un puff durante toda su vida.
instance uniform float column_height = 9.0;
// Segundos que vive un puff, de la base a disolverse arriba.
instance uniform float lifetime = 5.0;
// Lado del puff al nacer y al llegar a la mitad de la vida (metros).
instance uniform float size_start = 1.0;
instance uniform float size_end = 3.0;
// Cuanto se abre la columna hacia los costados a lo largo de la vida (metros).
instance uniform float spread = 0.9;
// Viento: desplazamiento TOTAL acumulado al final de la vida (metros, espacio del nodo).
instance uniform vec3 drift = vec3(1.1, 0.0, 0.0);
// Gradiente de tres paradas sobre la vida: inicio → mitad → final.
instance uniform vec4 color_start : source_color = vec4(1.0, 0.62, 0.5, 1.0);
instance uniform vec4 color_mid : source_color = vec4(0.82, 0.6, 0.58, 1.0);
instance uniform vec4 color_end : source_color = vec4(0.52, 0.5, 0.53, 1.0);
// Donde cae la parada del medio dentro de la vida (0..1).
instance uniform float color_mid_point = 0.35;

group_uniforms Movimiento;
// Curva de subida: 1 = velocidad constante; >1 = arranca rapido y frena arriba (como damping).
uniform float rise_ease : hint_range(1.0, 3.0, 0.05) = 1.3;
// Bamboleo lateral en metros y su frecuencia (vueltas por segundo).
uniform float wobble : hint_range(0.0, 1.0, 0.01) = 0.25;
uniform float wobble_speed : hint_range(0.0, 2.0, 0.01) = 0.35;

group_uniforms Cobertura;
// Fraccion de vida en la que el puff aparece (dither de 0 a lleno).
uniform float fade_in : hint_range(0.0, 0.5, 0.01) = 0.08;
// Desde que fraccion de vida empieza a comerse el dither hasta desaparecer en 1.
uniform float fade_out_start : hint_range(0.0, 1.0, 0.01) = 0.25;
// Cuanto se come el dither el TECHO del puff antes que su panza. 0 = parejo (de los bordes hacia
// adentro); alto = el puff se deshace de arriba hacia abajo.
uniform float top_erosion : hint_range(0.0, 4.0, 0.05) = 1.5;

group_uniforms Forma;
// Radio del bulto dentro del quad (1 = toca el borde).
uniform float blob_radius : hint_range(0.2, 1.0, 0.01) = 0.72;
// Cuanto deforma el ruido el contorno. 0 = circulo perfecto; alto = bulto de coliflor.
uniform float edge_noise : hint_range(0.0, 1.0, 0.01) = 0.45;
// Frecuencia del ruido del contorno. Mas alto = lobulos mas chicos y mas numerosos.
uniform float noise_scale : hint_range(0.5, 8.0, 0.1) = 2.6;
// Cuanto viaja el ruido sobre la vida del puff: el contorno hierve mientras sube.
uniform float noise_travel : hint_range(0.0, 4.0, 0.05) = 1.2;
// Ancho del degrade interior del bulto: la franja del borde que el dither trama. 0 = borde duro.
uniform float edge_softness : hint_range(0.0, 1.0, 0.01) = 0.55;

group_uniforms Trama;
// Tamaño de cada celda del Bayer en pixeles de pantalla. 1 = el mismo grano que el cesped.
uniform float dither_pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;
// Multiplicador de cobertura. Sube = humo mas denso; baja = se trama entero.
uniform float density : hint_range(0.0, 3.0, 0.01) = 1.6;

group_uniforms Color;
// Multiplica el gradiente. >1 entra en el bloom (glow_hdr_threshold = 1).
uniform float brightness : hint_range(0.0, 4.0, 0.01) = 1.0;
// Luz desde ABAJO: el fuego alumbra la panza de cada puff. 1 = sin efecto.
uniform float underlight : hint_range(1.0, 3.0, 0.01) = 1.35;
// Oscurece la cara de arriba del puff para que los bultos se separen entre si. 1 = sin efecto.
uniform float top_shade : hint_range(0.0, 1.0, 0.01) = 0.78;

group_uniforms Sombra;
// Color del humo EN SOMBRA, como fraccion de su color al sol. Blanco = la sombra no lo afecta.
// Es tambien el piso: sin sol en la escena el humo queda en este tono, nunca en negro.
uniform vec4 shadow_tint : source_color = vec4(0.45, 0.42, 0.5, 1.0);
// Ancho de la franja tramada en el borde de la sombra. 0 = corte duro.
uniform float shadow_dither_width : hint_range(0.0, 1.0, 0.01) = 0.5;
// Cuanto suman las luces puntuales (antorchas) al humo. 0 = las ignora.
uniform float point_light_strength : hint_range(0.0, 2.0, 0.01) = 0.0;

varying flat float v_seed;
varying flat float v_life;
varying flat vec3 v_color;

float smoke_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float smoke_value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(smoke_hash(i), smoke_hash(i + vec2(1.0, 0.0)), f.x),
			mix(smoke_hash(i + vec2(0.0, 1.0)), smoke_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Bayer 4x4: 0 8 2 10 / 12 4 14 6 / 3 11 1 9 / 15 7 13 5, normalizada a (v + 0.5) / 16. Copia
// literal de pixel_toon_bayer() para que el humo trame con la MISMA matriz que el cesped y el piso.
float smoke_bayer(vec2 fragcoord, float pixel_size) {
	vec2 cell = floor(fragcoord / pixel_size);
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

vec3 smoke_gradient(float t) {
	float m = clamp(color_mid_point, 0.001, 0.999);
	if (t < m) {
		return mix(color_start.rgb, color_mid.rgb, t / m);
	}
	return mix(color_mid.rgb, color_end.rgb, (t - m) / (1.0 - m));
}

void vertex() {
	float phase = INSTANCE_CUSTOM.r;
	float side = INSTANCE_CUSTOM.g * 6.2831;
	float vary = INSTANCE_CUSTOM.b;

	// Vida propia de este puff: el reloj global corrido por su desfase.
	float t = fract(TIME / max(lifetime, 0.05) + phase);

	float rise = 1.0 - pow(1.0 - t, rise_ease);
	vec3 offset = vec3(0.0, rise * column_height, 0.0);
	offset.xz += vec2(cos(side), sin(side)) * spread * t * mix(0.4, 1.0, vary);
	offset += drift * t;
	offset.x += sin(TIME * wobble_speed * 6.2831 + phase * 6.2831) * wobble * t;
	offset.z += cos(TIME * wobble_speed * 5.1 + side) * wobble * t;

	float size = mix(size_start, size_end, smoothstep(0.0, 0.5, t)) * mix(0.8, 1.25, vary);
	float node_scale = length(MODEL_MATRIX[0].xyz);

	// Billboard esferico: el centro del puff a vista, y la esquina del quad en el plano de pantalla.
	vec4 view_center = VIEW_MATRIX * (MODEL_MATRIX * vec4(offset, 1.0));
	VERTEX = view_center.xyz + vec3(VERTEX.xy * size * node_scale, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);

	v_seed = smoke_hash(vec2(phase * 97.0, vary * 13.0));
	v_life = t;
	v_color = smoke_gradient(t);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;

	float a = v_seed * 6.2831;
	vec2 q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p;
	vec2 np = q * noise_scale + vec2(v_seed * 31.7, v_seed * 11.3 - v_life * noise_travel);
	float n = smoke_value_noise(np) * 0.65 + smoke_value_noise(np * 2.1 + 5.2) * 0.35;
	float r = length(p) + (n - 0.5) * edge_noise;

	float inner = blob_radius * (1.0 - edge_softness);
	float cover = 1.0 - smoothstep(inner, blob_radius, r);
	// Cobertura sobre la vida: aparece en fade_in y el dither se la come desde fade_out_start.
	// La salida va de ARRIBA hacia abajo: con top_erosion > 0 el techo del puff (height 1) se
	// termina de comer antes que la base (height 0). En fade_out = 1 no queda nada en ninguna altura.
	float fade_in_cover = smoothstep(0.0, max(fade_in, 0.001), v_life);
	float fade_out = smoothstep(fade_out_start, 1.0, v_life);
	float height = 1.0 - UV.y;
	float eaten = clamp(fade_out * (1.0 + top_erosion) - (1.0 - height) * top_erosion, 0.0, 1.0);
	cover *= fade_in_cover * (1.0 - eaten) * density;

	if (cover < smoke_bayer(FRAGCOORD.xy, dither_pixel_size)) {
		discard;
	}

	float shade = mix(top_shade, underlight, smoothstep(-0.6, 0.8, p.y));
	vec3 base = v_color * brightness * shade;
	// En sombra queda base * shadow_tint (EMISSION); light() suma el resto hasta base al sol.
	ALBEDO = base;
	EMISSION = base * shadow_tint.rgb;
}

// Luz propia: del sol solo se lee la SOMBRA (ATTENUATION), no el angulo ni la intensidad, para que
// el humo al sol quede exactamente con su color y la sombra lo lleve a shadow_tint. La base en
// sombra sale por EMISSION y aca solo se suma la diferencia hasta el color pleno (ver fragment).
void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float lit = ATTENUATION;
		if (shadow_dither_width > 0.0) {
			float ramp = clamp((lit - (0.5 - shadow_dither_width * 0.5)) / shadow_dither_width, 0.0, 1.0);
			lit = step(smoke_bayer(FRAGCOORD.xy, dither_pixel_size), ramp);
		} else {
			lit = step(0.5, lit);
		}
		DIFFUSE_LIGHT += (vec3(1.0) - shadow_tint.rgb) * lit;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * point_light_strength;
	}
}

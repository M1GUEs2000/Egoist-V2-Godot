shader_type spatial;
// Sangre del golpe (VfxBloodSpray): abanicos de strands que salen del enemigo hacia afuera, gotas que
// nacen de las puntas y manchas en el piso. Port de los materiales Sangre_Abanico / Sangre_AbanicoFino /
// Sangre_Gota / Sangre_Mancha de tools/art_sources/slash_vfx_anatomy.blend (escena SangreSlash).
//
// El abanico es la Slash Card al reves: la cabeza no barre a lo largo de un arco sino del centro hacia
// afuera, y la cola se la come la erosion desde adentro. Sale UNIDO y se abre en strands, cada uno con
// su largo propio (el final queda desparejo).
//
// Contrato UV del abanico (lo arma VfxBloodSpray):
//   UV.x = radial: 0 = junto al enemigo, 1 = el borde de afuera.
//   UV.y = a traves del abanico, 0..1 de un costado al otro.
//
// Opaco con discard + Bayer, en mezcla (ver [[VFX]] "Aditivo o mezcla"): la sangre es OSCURA, no se
// puede sumar. Bandas de color duras como el ramp constante de Blender.
render_mode blend_mix, unshaded, cull_disabled, shadows_disabled;

// 0 = abanico de strands, 1 = gota, 2 = mancha en el piso.
uniform int shape : hint_range(0, 2) = 0;

group_uniforms Abanico;
// Largo de la cola detras de la cabeza (fraccion del radio).
uniform float tail_length : hint_range(0.05, 2.0, 0.01) = 0.75;
uniform float head_taper : hint_range(0.001, 1.0, 0.001) = 0.08;
// Cuanto se afinan los costados del abanico.
uniform float side_taper : hint_range(0.0, 2.0, 0.01) = 1.1;
uniform float edge : hint_range(0.005, 1.0, 0.005) = 0.2;
uniform float noise_amount : hint_range(0.0, 2.0, 0.01) = 0.9;
uniform float noise_stretch : hint_range(1.0, 60.0, 0.5) = 30.0;
uniform float head_boost : hint_range(0.0, 1.0, 0.01) = 0.7;

group_uniforms Strands;
// Cantidad de strands a lo ancho.
uniform float strands = 12.0;
// Largo de cada strand: base + hash * variacion (fraccion del radio).
uniform float strand_len_base : hint_range(0.0, 1.0, 0.01) = 0.55;
uniform float strand_len_var : hint_range(0.0, 1.0, 0.01) = 0.45;
// Tramo radial en que se separan: antes de .x es un chorro unido, despues de .y ya son strands.
uniform vec2 strand_split = vec2(0.3, 0.85);
// Ancho de cada strand al final (fraccion de su carril): base + hash * variacion.
uniform float strand_width_base : hint_range(0.0, 1.0, 0.01) = 0.45;
uniform float strand_width_var : hint_range(0.0, 1.0, 0.01) = 0.4;
uniform float strand_soft : hint_range(0.01, 1.0, 0.01) = 0.2;

group_uniforms Color;
// Ramp constante de Blender: oscuro -> rojo. Valores lineales, como el nodo de Blender.
uniform vec3 color_0 = vec3(0.015, 0.0, 0.002);
uniform vec3 color_1 = vec3(0.09, 0.0, 0.006);
uniform vec3 color_2 = vec3(0.22, 0.004, 0.012);
uniform vec3 color_3 = vec3(0.42, 0.02, 0.03);
uniform vec3 ramp_stops = vec3(0.22, 0.48, 0.74);

group_uniforms Trama;
uniform float dither_pixel_size : hint_range(1.0, 6.0, 1.0) = 3.0;

// Por instancia (VfxBloodSpray).
instance uniform float progress = -0.02;
instance uniform float erode = 0.0;
instance uniform float fade = 1.0;

varying vec3 v_local;

// Copia literal de pixel_toon_bayer().
float bayer(vec2 fragcoord) {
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

// El MISMO hash que usa VfxBloodSpray para saber donde termina cada strand (y soltar ahi la gota).
float strand_hash(float w) {
	return fract(sin(w * 12.9898) * 43758.5453);
}

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x),
			mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x),
			mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

// Noise de Blender (Detail 3): cuatro octavas, caida 0.5.
float fbm(vec3 p, int octaves) {
	float sum = 0.0;
	float amp = 0.5;
	float norm = 0.0;
	for (int o = 0; o < octaves; o++) {
		sum += noise3(p) * amp;
		norm += amp;
		p *= 2.0;
		amp *= 0.5;
	}
	return sum / norm;
}

vec3 ramp(float g) {
	if (g >= ramp_stops.z) {
		return color_3;
	}
	if (g >= ramp_stops.y) {
		return color_2;
	}
	if (g >= ramp_stops.x) {
		return color_1;
	}
	return color_0;
}

void vertex() {
	v_local = VERTEX;
}

void fragment() {
	float mask;
	float bright;
	if (shape == 0) {
		float s = UV.x;
		float a = UV.y;
		float p = progress;
		float across = 1.0 - abs(a * 2.0 - 1.0);
		float age = (s - p + tail_length) / tail_length;
		float head = (p - s) / head_taper;
		float body = min(age, head) - (1.0 - across) * side_taper;
		body += (fbm(vec3(s * 2.5 - p * 2.0, a * noise_stretch, 0.0), 4) - 0.5) * noise_amount;
		mask = clamp((body - erode) / edge, 0.0, 1.0);
		// Corte seco delante de la cabeza: la sangre no existe donde todavia no llego.
		mask *= clamp((p - s) * 60.0 + 0.5, 0.0, 1.0);
		// Strands: unidos al inicio, se separan hacia afuera y cada uno termina a su largo.
		float lane_f = a * strands;
		float k = floor(lane_f);
		float len_k = strand_len_base + strand_hash(k) * strand_len_var;
		float dist = abs(fract(lane_f) * 2.0 - 1.0);
		float split = smoothstep(strand_split.x, strand_split.y, s);
		float w_end = strand_width_base + strand_hash(k + 13.17) * strand_width_var;
		float w = mix(1.3, w_end, split) * clamp((len_k - s) / 0.18, 0.0, 1.0);
		mask *= clamp((w - dist) / strand_soft, 0.0, 1.0);
		bright = (1.0 - head_boost) + clamp(age, 0.0, 1.0) * head_boost;
		bright *= 0.55 + across * 0.45;
	} else if (shape == 1) {
		// Gota: esfera con bandas por facing (Layer Weight de Blender, blend 0.5).
		float facing = 1.0 - abs(dot(normalize(NORMAL), VIEW));
		bright = (1.0 - facing * 0.85) * 0.9;
		mask = fade;
	} else {
		// Mancha: el centro pesa mas; `fade` baja el umbral y el ruido la come desde los bordes.
		float r = length(UV - 0.5) * 2.0;
		float n = fbm(v_local * 6.0, 2);
		float cover = n * 0.6 + (1.0 - r) * 0.5;
		mask = clamp((cover - (1.0 - fade)) / 0.12, 0.0, 1.0);
		bright = 0.2 + r * r * r * 0.45;
	}
	if (mask <= bayer(FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = ramp(bright);
}

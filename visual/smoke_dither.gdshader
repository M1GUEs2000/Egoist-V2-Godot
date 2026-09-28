shader_type spatial;
// Humo en columna tramado: cada particula es una card billboard con un bulto procedural, y la
// transparencia NO es alpha real sino dither Bayer 4x4 en pantalla (screen-door).
//
// Por que dither y no blend_mix: la card es OPACA con discard, asi que los puffs no necesitan
// ordenarse entre si y el humo trama con el mismo grano que el cesped y el piso (misma matriz que
// pixel_toon_bayer). Donde hay "menos humo" hay menos pixeles dibujados, no pixeles mas claros.
//
// Contrato de COLOR (lo escribe el ParticleProcessMaterial del emisor):
//   COLOR.rgb = color_ramp sobre la vida: caliente abajo (lo ilumina el fuego), gris arriba.
//   COLOR.a   = alpha_curve sobre la vida: cuanta cobertura le queda al puff. Al bajar, el dither
//               se come el bulto desde el borde hacia adentro hasta que desaparece.
// INSTANCE_CUSTOM.y = fase de vida 0..1 (la escribe ParticleProcessMaterial). Mueve el ruido.
render_mode unshaded, cull_disabled, shadows_disabled;

group_uniforms Forma;
// Radio del bulto dentro del quad (1 = toca el borde). Por debajo de 1 queda margen para que el
// ruido lo deforme sin recortarse con filo recto contra el borde de la card.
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
uniform float density : hint_range(0.0, 2.0, 0.01) = 1.0;

group_uniforms Color;
// Multiplica el color_ramp del emisor. >1 entra en el bloom (glow_hdr_threshold = 1).
uniform float brightness : hint_range(0.0, 4.0, 0.01) = 1.0;
// Luz desde ABAJO: el fuego alumbra la panza de cada puff. 1 = sin efecto.
uniform float underlight : hint_range(1.0, 3.0, 0.01) = 1.35;
// Oscurece la cara de arriba del puff para que los bultos se separen entre si. 1 = sin efecto.
uniform float top_shade : hint_range(0.0, 1.0, 0.01) = 0.78;

// Semilla por particula: gira el ruido para que no haya dos puffs iguales.
varying flat float v_seed;
// Fase de vida. INSTANCE_CUSTOM solo existe en vertex(), por eso viaja por varying.
varying flat float v_life;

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

void vertex() {
	// Billboard esferico conservando la escala que aplica ParticleProcessMaterial (scale_curve).
	// Esferico y no cilindrico como el cesped: el humo es una masa sin "arriba" propio.
	mat4 mv = VIEW_MATRIX * MODEL_MATRIX;
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = mat4(
		vec4(s, 0.0, 0.0, 0.0),
		vec4(0.0, s, 0.0, 0.0),
		vec4(0.0, 0.0, s, 0.0),
		mv[3]);
	v_seed = smoke_hash(vec2(float(INSTANCE_ID), 7.31));
	v_life = INSTANCE_CUSTOM.y;
}

void fragment() {
	float life = v_life;
	vec2 p = UV * 2.0 - 1.0;

	// Contorno: el radio se deforma por ruido muestreado en coordenadas polares-ish, girado por
	// la semilla y desplazado por la vida para que hierva mientras sube.
	float a = v_seed * 6.2831;
	vec2 q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p;
	vec2 np = q * noise_scale + vec2(v_seed * 31.7, v_seed * 11.3 - life * noise_travel);
	float n = smoke_value_noise(np) * 0.65 + smoke_value_noise(np * 2.1 + 5.2) * 0.35;
	float r = length(p) + (n - 0.5) * edge_noise;

	// Cobertura 1 en el nucleo, 0 fuera del bulto, con el degrade que despues trama el dither.
	float inner = blob_radius * (1.0 - edge_softness);
	float cover = 1.0 - smoothstep(inner, blob_radius, r);
	cover *= COLOR.a * density;

	if (cover < smoke_bayer(FRAGCOORD.xy, dither_pixel_size)) {
		discard;
	}

	// Sombreado falso por altura DENTRO del puff: panza iluminada por el fuego, techo en sombra.
	// UV.y crece hacia abajo en la card.
	float shade = mix(top_shade, underlight, smoothstep(-0.6, 0.8, p.y));
	ALBEDO = COLOR.rgb * brightness * shade;
}

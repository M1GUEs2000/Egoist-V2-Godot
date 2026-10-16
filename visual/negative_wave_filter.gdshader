// Onda de negativo (ver NegativeWaveFilter). Invierte la pantalla dentro de un anillo fino centrado en
// el Player, entre `inner` y `outer`, que viaja hacia afuera. Los radios van en altos de pantalla.
// El borde no es un circulo: ruido fractal le muerde el radio como el frente de fuego que quema un
// papel —ondas grandes por angulo y mordidas chicas por posicion—.
shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;
// Centro de la onda en UV de pantalla.
uniform vec2 center = vec2(0.5);
uniform float outer = 0.0;
uniform float inner = 0.0;
// Ancho del borde suave, en las mismas unidades que los radios.
uniform float softness : hint_range(0.0, 0.2, 0.001) = 0.006;
// Cuanto se desvia el frente del circulo, en altos de pantalla.
uniform float burn_amount : hint_range(0.0, 0.3, 0.001) = 0.06;
// Tamaño de las mordidas chicas: mas alto = borde mas picado.
uniform float burn_detail : hint_range(1.0, 60.0, 0.5) = 18.0;
// Lo cambia cada onda, asi ninguna quema igual.
uniform float seed = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float value = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		value += amp * noise(p);
		p *= 2.03;
		amp *= 0.5;
	}
	return value;
}

void fragment() {
	vec3 base = texture(screen_texture, SCREEN_UV).rgb;
	vec2 aspect = vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	vec2 offset = (SCREEN_UV - center) * aspect;
	float dist = length(offset);
	// Ondas grandes: ruido sobre la direccion (circulo unitario, sin costura en el angulo).
	vec2 dir = dist > 0.0001 ? offset / dist : vec2(1.0, 0.0);
	float lobes = fbm(dir * 2.5 + vec2(seed, seed * 1.7));
	// Mordidas chicas: ruido sobre la posicion, asi el frente se rompe distinto mientras avanza.
	float bites = fbm(offset * burn_detail + vec2(seed * 3.1, -seed));
	dist += (lobes * 0.65 + bites * 0.35 - 0.5) * 2.0 * burn_amount;
	float inside_outer = 1.0 - smoothstep(outer - softness, outer, dist);
	float outside_inner = smoothstep(inner - softness, inner, dist);
	float mask = inside_outer * outside_inner;
	COLOR = vec4(mix(base, vec3(1.0) - base, mask), 1.0);
}

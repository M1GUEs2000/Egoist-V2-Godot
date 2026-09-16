// El frente del cambio de mundo, solo. Nada de paletas ni de parches: eso es cosa de quien incluya
// esto.
//
// Vive aparte de tree_world.gdshaderinc porque ahora lo usan DOS shaders que no comparten nada mas:
// la corteza, que sí quiere la paleta de tres parches, y el follaje, que es un color plano por
// material. Meterle a las hojas el include entero les llenaba el inspector de albedo1/2/3 y de dos
// texturas de ruido que no usan para nada.
//
// La funcion tiene que ser LA MISMA para todos, no una copia parecida: `burn_value_noise` es lo que
// dibuja las lenguetas del borde, y dos shaders con ruidos distintos se cortan en el mismo lugar con
// formas distintas, o sea una costura visible justo donde pasa la onda.

global uniform vec3 burn_origin;
global uniform float burn_radius;
global uniform int burn_world;
global uniform vec4 burn_color;

// Ancho del degradado del frente, en metros. Chico = corte duro; grande = el mundo se desvanece.
uniform float burn_edge : hint_range(0.05, 4.0, 0.05) = 0.8;
// Cuanto deforma el ruido al frente. 0 = circulo perfecto; alto = lenguetas.
uniform float burn_erosion : hint_range(0.0, 4.0, 0.1) = 1.2;
uniform float burn_erosion_scale : hint_range(0.01, 1.0, 0.01) = 0.14;
// Fuerza del EMISSION en la linea del frente, mientras pasa.
uniform float burn_heat : hint_range(0.0, 12.0, 0.1) = 4.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Value noise del frente de burn. Tiene que dar EL MISMO valor que el de grass_new y el del piso:
// si no matchea, las "lenguetas" del borde no calzan y se ve una costura en el barrido.
float burn_value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// 0 = mundo vivo, 1 = muerto, para ESTE punto del mundo. `signed_edge` sale negativo adentro del
// frente y positivo afuera: sirve para pintar la linea caliente con un smoothstep sobre su abs().
float world_sweep_blend(vec3 world_pos, out float signed_edge) {
	float eroded = distance(world_pos, burn_origin)
			+ (burn_value_noise(world_pos.xz * burn_erosion_scale) - 0.5) * burn_erosion;
	signed_edge = eroded - burn_radius;
	float target_blend = float(burn_world);
	float source_blend = 1.0 - target_blend;
	return mix(source_blend, target_blend, smoothstep(-burn_edge, burn_edge, -signed_edge));
}

// Filo de fuego del world switch para el terreno de Terrain3D.
//
// Hace UNA cosa: pinta la banda encendida donde el frente del barrido esta pasando ahora mismo.
// El terreno NO cambia de textura ni de colision — eso es otra cosa y todavia no existe.
//
// Lee los MISMOS globals que publica WorldScan (visual/world_scan.gd) y que consume
// visual/world_burn.gdshader para las paredes y el GridMap, asi que el filo del terreno sale con
// el mismo frente y en el mismo instante que el del resto de la geometria. No hay un segundo
// reloj que pueda desfasarse.
//
// Vive aparte del shader del terreno a proposito: el shader de Terrain3D lo genera el addon y al
// pisarlo con un override queda congelado. Con esto, el override solo necesita DOS lineas, asi que
// rehacerlo tras actualizar el addon es volver a pegar dos lineas y nada mas.

// ---- Globals del barrido: los escribe WorldScan, no se setean por material ----
global uniform vec3 burn_origin;
global uniform float burn_radius;
global uniform int burn_world;   // 0 = LIVING, 1 = DEAD (el mundo ACTUAL, o sea el destino)
global uniform vec4 burn_color;  // color del mundo DESTINO

/* Los dos slots del asset dock que forman el par del switch: el terreno muestra el `living`
   donde el frente todavia no llego y el `dead` donde ya paso (o al revez, segun a que mundo se
   este yendo). En -1 el swap esta APAGADO y el terreno se dibuja como se pinto — es el default,
   asi que el shader no cambia nada hasta que se configure a proposito.
   Cualquier otro id del dock no se toca: es NEUTRO, se ve igual en los dos mundos. */
uniform int burn_id_living : hint_range(-1, 31) = 1;
uniform int burn_id_dead : hint_range(-1, 31) = 0;

/* Ancho del filo encendido, en metros. Mismo criterio que el burn_edge de world_burn.gdshader:
   subir lo hace lento y difuso, bajar lo vuelve un corte filoso. */
uniform float burn_edge : hint_range(0.05, 6.0, 0.05) = 1.4;
/* Cuanto muerde el ruido al frente, en metros. En 0 el borde es un circulo perfecto y se lee
   artificial; subir lo rompe en lenguetas de fuego. */
uniform float burn_erosion : hint_range(0.0, 8.0, 0.1) = 2.6;
/* Tamano de esas lenguetas: mas bajo = manchas grandes, mas alto = borde picado y nervioso. */
uniform float burn_erosion_scale : hint_range(0.01, 1.0, 0.01) = 0.14;
/* Brillo del filo. Alto a proposito: el WorldEnvironment tiene glow y esto tiene que florecer. */
uniform float burn_heat : hint_range(0.0, 12.0, 0.1) = 5.0;

/* Ruido de valor procedural, el MISMO que world_burn.gdshader — misma funcion, mismas constantes,
   sampleado igual en el plano XZ global. Es lo que hace que el borde de fuego del terreno y el de
   una pared encima se rompan con las mismas lenguetas en vez de leerse como dos ondas distintas.
   Si se toca uno hay que tocar el otro. */
float tburn_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float tburn_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(tburn_hash(i), tburn_hash(i + vec2(1.0, 0.0)), f.x),
			mix(tburn_hash(i + vec2(0.0, 1.0)), tburn_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

/* Distancia firmada al frente del fuego, en metros, con la erosion ya aplicada.
   Negativo = el frente ya paso por aca (este punto es del mundo NUEVO).
   Positivo = todavia no llego (sigue siendo del mundo VIEJO).
   El filo y el cambio de textura miden con ESTA funcion, no cada uno con su copia: si el swap
   usara otra cuenta, la textura cambiaria de lado unos metros antes o despues que el fuego y se
   veria el suelo virando fuera del filo. */
float terrain_burn_signed(vec3 world_pos) {
	float eroded = distance(world_pos, burn_origin)
			+ (tburn_noise(world_pos.xz * burn_erosion_scale) - 0.5) * burn_erosion;
	return eroded - burn_radius;
}

/* El filo: banda encendida a los dos lados del frente, con un nucleo casi blanco.
   Devuelve lo que hay que SUMAR a EMISSION.
   En reposo burn_radius vale 1e9, asi que el frente queda infinitamente lejos, la banda no cae en
   ningun punto del mapa y esto devuelve negro. Sumarlo siempre no cuesta nada. */
vec3 terrain_burn_edge(vec3 world_pos) {
	float signed_edge = terrain_burn_signed(world_pos);
	float edge = 1.0 - smoothstep(0.0, burn_edge, abs(signed_edge));
	float core = 1.0 - smoothstep(0.0, burn_edge * 0.35, abs(signed_edge));
	return mix(burn_color.rgb, vec3(1.0), core * 0.6) * edge * burn_heat;
}

/* El cambio de textura. Devuelve el id que hay que samplear de verdad en este punto.
   NO toca el control map: lo pintado sigue pintado, solo cambia a que textura resuelve el id.
   Un id que no sea del par se devuelve intacto (neutro), y con el par sin configurar (-1) esto no
   hace nada — el default es no cambiar nada. */
int terrain_burn_swap(int id, vec3 world_pos) {
	if (burn_id_living < 0 || burn_id_dead < 0) {
		return id;  // swap apagado
	}
	if (id != burn_id_living && id != burn_id_dead) {
		return id;  // neutro: esta textura no participa del switch
	}
	// Adentro del frente ya manda el mundo nuevo (burn_world); afuera sigue el viejo.
	bool inside = terrain_burn_signed(world_pos) < 0.0;
	int shown_world = inside ? burn_world : 1 - burn_world;  // 0 = LIVING, 1 = DEAD
	return shown_world == 0 ? burn_id_living : burn_id_dead;
}

// Modelo de luz del look 3D pixel art. Es UNO SOLO y lo comparten los dos shaders que lo
// necesitan: `pixel_art/shaders/pixel_toon.gdshader` (piezas normales) y `world_burn.gdshader`
// (geometria que se quema al paso del world switch).
//
// Por que vive acá y no duplicado: hasta que existió el segundo consumidor, `world_burn` cargaba
// una copia del toon del pack de assets (stylized.gdshader) "para que la geometria siga viendose
// igual". El resultado era un greybox con dos modelos de luz distintos en el mismo frame — el piso
// del GridMap y las piezas de Structures no matcheaban ni ditheraban igual. Regla de 2: recien con
// el segundo caso real se extrae.
//
// Contrato: quien lo incluya aporta su `fragment()` (ALBEDO y lo que necesite). Este archivo
// aporta `light()` y sus uniforms, y no toca albedo, transparencia ni geometria.

uniform int toon_steps : hint_range(2, 8, 1) = 4;
uniform int light_dither_steps : hint_range(2, 16, 1) = 8;
// Tamaño de celda del Bayer 4x4, compartido por la direccional (bandas) y las puntuales (radio
// suave): mismo grano de pixel-art para las dos, sin un segundo uniform hasta que haga falta
// que difieran de verdad (regla de 2).
uniform float light_dither_pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;
// Extra relativo a la luz que ya recibe el fragmento: 5.0 equivale a 600%.
uniform float rim_light_boost : hint_range(0.0, 6.0, 0.1) = 5.0;
uniform float rim_light_power : hint_range(1.0, 8.0, 0.1) = 2.0;
// Rim por fresnel (NORMAL/VIEW), corre para TODA luz -- a diferencia del rim de arriba, que solo
// vive en puntuales enmascarado por silueta+atenuacion. Boost en 0 por default: no mueve el look
// ya tuneado hasta que se suba a mano en test_scene.
uniform float rim_fresnel_boost : hint_range(0.0, 6.0, 0.1) = 0.0;
uniform float rim_fresnel_power : hint_range(1.0, 8.0, 0.1) = 3.0;
uniform float rim_fresnel_smoothness : hint_range(0.0, 1.0, 0.05) = 0.2;
// 0 = el fresnel se ve igual este el fragmento a la luz o en sombra; 1 = se apaga en sombra.
uniform float rim_fresnel_mask_shadow : hint_range(0.0, 1.0, 0.05) = 1.0;

// Sombra de nubes: mancha que viaja por el piso en espacio XZ global, tapando parcialmente la
// direccional, sincronizada a ojo con las nubes de visual/sky/world_sky.gdshader (mismo viento,
// misma escala de manchas grandes). Ruido de valor procedural, no textura -- mismo criterio que
// world_burn.gdshader (regla de la boveda: sin textura en disco para placeholders hasta H3).
// Default en 0: no mueve el look ya tuneado hasta que se suba a mano donde se quiera el efecto.
uniform float cloud_shadow_strength : hint_range(0.0, 1.0, 0.05) = 0.0;
// Cuanto de la superficie tapan las nubes. Mas alto = manchas mas grandes y mas juntas.
uniform float cloud_shadow_density : hint_range(0.0, 1.0, 0.05) = 0.55;
// Tamaño de mancha en METROS DE MUNDO (inverso): 0.02 = una mancha cada ~50m.
uniform vec2 cloud_shadow_tiling = vec2(0.02, 0.02);
uniform vec2 cloud_shadow_wind = vec2(0.4, 0.25);

varying vec3 v_world;

// Llamar desde el vertex() de quien incluya este archivo:
// `v_world = pixel_toon_world(VERTEX, MODEL_MATRIX);`
// Godot no deja escribir un varying ni leer un built-in de stage (MODEL_MATRIX) adentro de una
// funcion: el varying se asigna en vertex() y MODEL_MATRIX viaja como parametro.
vec3 pixel_toon_world(vec3 model_vertex, mat4 model_matrix) {
	return (model_matrix * vec4(model_vertex, 1.0)).xyz;
}

float pixel_toon_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float pixel_toon_value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(pixel_toon_hash(i), pixel_toon_hash(i + vec2(1.0, 0.0)), f.x),
			mix(pixel_toon_hash(i + vec2(0.0, 1.0)), pixel_toon_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// 1.0 = sol libre, (1.0 - cloud_shadow_strength) = tapado del todo por una nube.
float pixel_toon_cloud_shadow(vec3 world_pos) {
	vec2 uv = world_pos.xz * cloud_shadow_tiling + cloud_shadow_wind * TIME * 0.1;
	float h = pixel_toon_value_noise(uv);
	h = clamp((h - (1.0 - cloud_shadow_density)) / max(cloud_shadow_density, 0.0001), 0.0, 1.0);
	return mix(1.0, 1.0 - cloud_shadow_strength, h);
}

// Umbral Bayer 4x4 para la posicion en pantalla de este fragmento. Escrito como cadena de
// ternarios porque GDShader no tiene arrays constantes: la matriz es 0 8 2 10 / 12 4 14 6 /
// 3 11 1 9 / 15 7 13 5, normalizada a (v + 0.5) / 16.
float pixel_toon_bayer(vec2 fragcoord, float pixel_size) {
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

void light() {
	vec3 normal = normalize(NORMAL);
	float direct_light = max(dot(normal, normalize(LIGHT)), 0.0) * ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		// Antes de cuantizar en bandas: la sombra de nube resta luz cruda, no un escalon entero,
		// asi que el piso puede terminar en una banda mas oscura donde pasa una nube.
		direct_light *= pixel_toon_cloud_shadow(v_world);
		float bands = float(toon_steps);
		direct_light = floor(direct_light * (bands - 1.0) + 0.5) / max(bands - 1.0, 1.0);
	} else {
		// Bayer 4x4 al tamaño de pixel REAL del SubViewport. Mantiene el radio de la luz suave
		// y le da a su brillo una trama fina de pixel en vez de bandas duras.
		float threshold = pixel_toon_bayer(FRAGCOORD.xy, light_dither_pixel_size);
		float levels = float(light_dither_steps);
		float quantized = floor(direct_light * levels);
		float remainder = fract(direct_light * levels);
		direct_light = (quantized + step(threshold, remainder)) / levels;
	}
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * direct_light;

	// Rim interno para luces puntuales: solo aparece en la silueta que recibe luz real. Toma el
	// color de esa luz y respeta su radio y oclusion.
	if (!LIGHT_IS_DIRECTIONAL) {
		float silhouette = pow(1.0 - max(dot(normal, normalize(VIEW)), 0.0), rim_light_power);
		// En una silueta N·L suele ser cero aunque la luz alcance al objeto. Usar ATTENUATION
		// conserva el radio y las sombras reales de la luz, pero deja que el filo se vea en el
		// borde, que es precisamente donde debe vivir.
		float illuminated = smoothstep(0.0, 0.15, ATTENUATION);
		DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ATTENUATION * silhouette * illuminated * rim_light_boost;
	}
}

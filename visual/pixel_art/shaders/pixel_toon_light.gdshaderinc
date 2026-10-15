#include "res://visual/pixel_art/shaders/clouds.gdshaderinc"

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

// COMO se reparte la luz. Es lo primero que mira light(), y lo unico que separa un look del otro.
//
//   Toon  — bandas en la direccional y trama en las puntuales. Todo lo de abajo aplica.
//   Motor — N·L por atenuacion, liso, sin cuantizar y sin trama: el reparto de siempre del motor.
//           Todos los uniforms de bandas y trama (toon_steps, light_dither_*, toon_dither_width)
//           dejan de hacer nada. El rim, la sombra de nubes y el halftone siguen corriendo: no son
//           parte del modelo de luz y cada uno tiene su propia perilla en 0 para apagarse.
//
// Por que Motor no es simplemente borrar light(): el brillo. El modelo propio del motor divide por
// PI y este no, asi que una escena tuneada con este include se iria a un tercio de luz de golpe y
// habria que reajustar cada DirectionalLight3D y cada antorcha del proyecto. Esta rama reparte la
// luz igual que el motor pero conserva la escala de brillo que ya esta tuneada.
//
// Default en Toon a proposito: este archivo lo comparten los niveles del juego, y cambiarles el
// modelo de luz no es algo que deba pasar de refilon al tunear el sandbox.
//
// Quien incluya este archivo puede leer el modelo de OTRO lado definiendo
// PIXEL_TOON_LIGHT_MODEL_SOURCE antes del #include. world_burn lo saca del global de proyecto
// `world_burn_light_model`: la geometria de nivel la viste el import, y un uniform por material
// queda horneado en el .scn importado con el valor que tuviera el editor en ese momento.
#ifndef PIXEL_TOON_LIGHT_MODEL_SOURCE
#define PIXEL_TOON_LIGHT_MODEL_SOURCE light_model
#endif
// Trama de las luces PUNTUALES en la rama Toon. Apagada, la puntual cae lisa (sin grano ni anillos)
// y la trama queda solo en las sombras del sol. world_burn no lee este uniform sino el global
// `world_burn_light_dither` (mismo motivo que light_model).
uniform bool point_light_dither = true;
#ifndef PIXEL_TOON_POINT_DITHER_SOURCE
#define PIXEL_TOON_POINT_DITHER_SOURCE point_light_dither
#endif
// Corte por PIEZA de toda la trama de luz (sol y puntuales), encima de lo anterior. Por defecto no
// corta nada; world_burn lo cablea a su `dither_enabled` para que una malla (un piso) quede lisa
// mientras las de al lado siguen tramadas.
#ifndef PIXEL_TOON_DITHER_ALLOWED
#define PIXEL_TOON_DITHER_ALLOWED true
#endif
uniform int light_model : hint_enum("Toon", "Motor") = 0;

uniform int toon_steps : hint_range(2, 8, 1) = 4;
uniform int light_dither_steps : hint_range(2, 16, 1) = 8;
// Tamaño de celda de la trama, compartido por la direccional (bandas) y las puntuales (radio
// suave): mismo grano de pixel-art para las dos, sin un segundo uniform hasta que haga falta
// que difieran de verdad (regla de 2).
uniform float light_dither_pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;
// ESTILO de la trama, tambien compartido por las dos ramas. Bayer 4x4 es la trama ordenada fina
// del pixel art clasico; 2x2 es la misma idea con el cuadruple de grano (se lee como damero);
// Ruido rompe la regularidad y da un grano sucio, sin patron reconocible.
uniform int light_dither_pattern : hint_enum("Bayer 4x4", "Bayer 2x2", "Ruido") = 0;
// Sin overrides en el proyecto, queda en 0: las sombras direccionales conservan bandas limpias.
uniform float toon_dither_width : hint_range(0.0, 1.0, 0.05) = 0.0;
// El gemelo de toon_dither_width para las luces PUNTUALES, con la misma semantica: ancho de la
// ventana, medido en escalones de light_dither_steps, dentro de la cual la trama decide el pixel.
// 1.0 = la trama cubre el escalon entero, que es como se comportaban las puntuales desde siempre —
// por eso ese es el default y agregarlo no mueve el look de ninguna escena. Bajarlo cierra la
// trama hacia el umbral y las puntuales van quedando en escalones limpios; 0 = corte duro, sin
// trama, igual que toon_dither_width en 0 para la direccional.
uniform float light_dither_width : hint_range(0.0, 1.0, 0.05) = 1.0;
// POTENCIA del dither en la luz DIRECCIONAL, medido en anchos de banda toon. 0 = borde limpio
// entre bandas (el comportamiento historico); 1 = la trama ocupa la banda entera y el degradado
// se disuelve por completo en pixeles. La transicion se centra en el umbral de la banda, asi que
// subirlo engorda la franja tramada hacia los dos lados sin mover donde cae el escalon.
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

// ------------------------------------------------------------------ HALFTONE (Pattern)
// Port del bloque Pattern de UltimateToonSource/shader/stylized.gdshader, con su matematica
// intacta. Es una filosofia DISTINTA del dither de arriba y los dos conviven a proposito:
//
//   toon_dither_width  rompe SOLO la frontera entre bandas. Superficie plana = color plano.
//   pattern_blend      trama TODA la superficie segun cuanta luz recibe, haya o no gradiente.
//                      Es la logica de un grabado: no se pinta gris, se pintan mas o menos puntos.
//
// Arranca en 0 (apagado) para no mover el look ya tuneado. Subirlo lleva el juego hacia un look
// de comic/manga; el dither de transicion sigue funcionando debajo.
//
// OJO con lo que NO arregla: el halftone hace que el LADO OSCURO se vea tramado, pero el filo
// entre luz y sombra proyectada sigue siendo duro. Eso solo lo abre la penumbra del sol
// (light_angular_distance / shadow_blur en el DirectionalLight3D).
uniform bool pattern_use_texture = false;
uniform sampler2D pattern_texture : filter_nearest, repeat_enable;
// UV: la trama viaja pegada al modelo (se deforma con sus UVs). Screen: pegada a la pantalla,
// pixeles perfectos, pero la superficie "nada" por debajo al mover la camara. Local Screen: en
// pantalla pero anclada al origen del nodo, asi que acompaña al objeto sin deformarse.
// OJO en GridMaps: sus tiles se combinan por octante, asi que "el origen del nodo" es el centro
// del octante y no el del tile. Local Screen ahi salta de a bloques — usar Screen.
uniform int pattern_uv_mode : hint_enum("UV", "Screen", "Local Screen") = 1;
// Repeticiones de la trama. Corregido por aspect ratio para que los puntos salgan cuadrados.
uniform float pattern_tiling = 32.0;
// Corre el punto medio de la trama: sube el brillo general y deja menos superficie tramada.
uniform float pattern_amount : hint_range(0.0, 1.0, 0.05) = 0.5;
// Dureza del punto. Bajo = punto duro de 1 bit (mas pixel art); alto = punto con degradado.
uniform float pattern_smoothness : hint_range(0.0, 1.0, 0.05) = 0.5;
// POTENCIA del halftone: cuanto se mezcla contra la luz sin tramar. 0 = apagado.
uniform float pattern_blend : hint_range(0.0, 1.0, 0.05) = 0.0;

// Espacio de pantalla del origen del nodo, para pattern_uv_mode = Local Screen. Lo escribe el
// vertex() de quien incluya este archivo, igual que v_world.
varying vec4 v_node_position;

// Sombra de nubes global compartida con el resto de la escena. La forma, el movimiento y la
// proyeccion desde el sol salen de clouds.gdshaderinc y de data/cloud_tuning.tres.
// Default en 0: no mueve el look ya tuneado hasta que se suba a mano donde se quiera el efecto.
uniform float cloud_shadow_strength : hint_range(0.0, 1.0, 0.05) = 0.0;

varying vec3 v_world;

// Llamar desde el vertex() de quien incluya este archivo:
// `v_world = pixel_toon_world(VERTEX, MODEL_MATRIX);`
// Godot no deja escribir un varying ni leer un built-in de stage (MODEL_MATRIX) adentro de una
// funcion: el varying se asigna en vertex() y MODEL_MATRIX viaja como parametro.
vec3 pixel_toon_world(vec3 model_vertex, mat4 model_matrix) {
	return (model_matrix * vec4(model_vertex, 1.0)).xyz;
}

// Compañera de la de arriba, para el halftone en modo Local Screen. Llamar desde vertex():
// `v_node_position = pixel_toon_node_position(NODE_POSITION_VIEW, PROJECTION_MATRIX);`
// Solo la usa pattern_uv_mode = 2; en los otros dos modos el varying viaja sin leerse.
vec4 pixel_toon_node_position(vec3 node_position_view, mat4 projection_matrix) {
	return projection_matrix * vec4(node_position_view, 1.0);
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

// 1.0 = sol libre; cloud_shadow_strength mezcla entre luz intacta y la sombra global.
float pixel_toon_cloud_shadow(vec3 world_pos) {
	float cloud = get_cloud_noise(world_pos);
	return mix(1.0, cloud, cloud_shadow_strength);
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

// Umbral segun el estilo elegido en light_dither_pattern. pixel_toon_bayer() sigue existiendo
// aparte y sin tocar porque el recorte de oclusion de camara la llama directo: ese corte no es
// una decision estetica de la luz y no tiene que moverse cuando se tunea la trama.
float pixel_toon_dither_threshold(vec2 fragcoord, float pixel_size) {
	vec2 cell = floor(fragcoord / pixel_size);
	if (light_dither_pattern == 1) {
		// Bayer 2x2: matriz 0 2 / 3 1, normalizada a (v + 0.5) / 4.
		float x = mod(cell.x, 2.0);
		float y = mod(cell.y, 2.0);
		float threshold = y < 1.0 ? (x < 1.0 ? 0.0 : 2.0) : (x < 1.0 ? 3.0 : 1.0);
		return (threshold + 0.5) / 4.0;
	}
	if (light_dither_pattern == 2) {
		// Ruido blanco estable por pixel: sin patron, grano sucio. No usa TIME a proposito — una
		// trama que hierve frame a frame arruina la lectura de pixel art.
		return pixel_toon_hash(cell);
	}
	return pixel_toon_bayer(fragcoord, pixel_size);
}

// pattern_uv() del original, sin cambios salvo el nombre del varying.
vec2 pixel_toon_pattern_uv(vec2 uv, vec2 screen_uv) {
	vec2 p_uv = uv;
	if (pattern_uv_mode == 1) { p_uv = screen_uv; }
	if (pattern_uv_mode == 2) { p_uv = (screen_uv * 2.0 - 1.0) * v_node_position.w - v_node_position.xy; }
	return p_uv;
}

// La trama en si. Con pattern_use_texture apagado sale del mismo generador procedural que el
// dither (light_dither_pattern manda), asi que el halftone funciona sin ningun asset — la regla
// de la boveda es placeholder procedural hasta H3. Con la textura encendida es el sampleo literal
// del original, para cuando exista arte de trama de verdad.
float pixel_toon_pattern_source(vec2 tiled_uv) {
	if (pattern_use_texture) {
		return texture(pattern_texture, tiled_uv).r;
	}
	// El generador procedural razona en celdas de pixel, no en UV: se lleva la UV tramada a
	// "coordenada de celda" multiplicando por 4 (el lado del Bayer) para que un tile de la trama
	// equivalga a una matriz entera del patron.
	return pixel_toon_dither_threshold(tiled_uv * 4.0, 1.0);
}

// shape_value() del original. La clave de por que esto trama superficies planas: el umbral no es
// fijo, sale de la trama y cambia en cada pixel, asi que un valor de luz uniforme igual queda
// partido en pixeles prendidos y apagados.
float pixel_toon_shape_value(float value, vec2 uv, vec2 screen_size) {
	float aspect = screen_size.y / screen_size.x;
	vec2 tiled_uv = uv * pattern_tiling * vec2(1.0, aspect);
	float shadow_pattern = pixel_toon_pattern_source(tiled_uv);
	shadow_pattern = clamp(smoothstep(shadow_pattern - pattern_smoothness,
			shadow_pattern + pattern_smoothness, value + pattern_amount), 0.0, value + pattern_amount);
	return shadow_pattern;
}

void light() {
	vec3 normal = normalize(NORMAL);
	float direct_light = max(dot(normal, normalize(LIGHT)), 0.0) * ATTENUATION;
	if (PIXEL_TOON_LIGHT_MODEL_SOURCE == 1) {
		// Motor: no se toca nada. direct_light ya es N·L por ATTENUATION, o sea el angulo por la
		// caida de distancia por la sombra, que es exactamente lo que reparte el motor. La sombra
		// de nubes sigue siendo la excepcion y se multiplica igual que en la rama toon.
		//
		// Aca esta la diferencia de verdad con la rama toon, y no es solo "sin bandas": alla
		// ATTENUATION entra ANTES de cuantizar, asi que el escalonado cae tambien sobre el radio de
		// la luz y sobre el filo de su sombra — una antorcha se lee como anillos concentricos en
		// vez de una luz que se apaga. Aca la atenuacion se queda lisa.
		if (LIGHT_IS_DIRECTIONAL) {
			direct_light *= pixel_toon_cloud_shadow(v_world);
		}
	} else if (LIGHT_IS_DIRECTIONAL) {
		// Bandas toon, con la frontera entre banda y banda rota en trama. El dither NO se aplica a
		// todo el rango como en las puntuales: con toon_steps = 4 hay solo 3 escalones, y tramar el
		// rango entero deja una franja de ruido de un tercio de N·L que ya no se lee como sombra.
		// Por eso la trama vive en una ventana de ancho toon_dither_width centrada en el umbral;
		// afuera de esa ventana la banda es plana. Con width en 0 esto colapsa exactamente al
		// floor(x + 0.5) que habia antes.
		float steps = max(float(toon_steps) - 1.0, 1.0);
		float scaled = direct_light * steps;
		float base = floor(scaled);
		float within = scaled - base;  // posicion dentro de la banda, [0, 1)
		float crossed;
		if (toon_dither_width > 0.0 && PIXEL_TOON_DITHER_ALLOWED) {
			// Remapea la ventana [0.5 - w/2, 0.5 + w/2] a [0, 1] y ahi compara contra la trama:
			// cerca del umbral la decision es 50/50 y el patron se ve entero; en los bordes de la
			// ventana ya gana siempre el mismo lado y la trama se cierra sola.
			float ramp = clamp((within - (0.5 - toon_dither_width * 0.5)) / toon_dither_width, 0.0, 1.0);
			crossed = step(pixel_toon_dither_threshold(FRAGCOORD.xy, light_dither_pixel_size), ramp);
		} else {
			crossed = step(0.5, within);
		}
		// El clamp cubre el borde de arriba: con el patron de Ruido el umbral puede valer 0, y
		// step(0.0, 0.0) da 1 — un fragmento a plena luz (within = 0 sobre la ultima banda) se
		// iria a 4/3 y quemaria pixeles sueltos.
		direct_light = clamp((base + crossed) / steps, 0.0, 1.0);
		// DESPUES de cuantizar, no antes. Restando luz cruda la nube solo se veia donde N·L caia
		// justo sobre un umbral de banda: con el sol a 45° el piso (N·L 0.707) bajaba a 0.537 con
		// la nube encima y no cruzaba el escalon de 0.5, asi que la sombra no existia sobre el
		// GridMap horizontal mientras que en las paredes (N·L 0.5, sentadas en el umbral) saltaba
		// entera. Multiplicar la banda ya elegida la hace visible en cualquier superficie sin
		// depender del angulo del sol. Es lo mismo que hace terrain_burn_override sobre ALBEDO.
		direct_light *= pixel_toon_cloud_shadow(v_world);
	} else if (PIXEL_TOON_POINT_DITHER_SOURCE && PIXEL_TOON_DITHER_ALLOWED) {
		// Trama al tamaño de pixel REAL del SubViewport. Mantiene el radio de la luz suave y le da
		// a su brillo un grano de pixel en vez de bandas duras. Acá el dither sí cubre todo el
		// rango: light_dither_steps son 8 escalones, lo bastante finos para que no se lea sucio.
		float threshold = pixel_toon_dither_threshold(FRAGCOORD.xy, light_dither_pixel_size);
		float levels = float(light_dither_steps);
		float quantized = floor(direct_light * levels);
		float remainder = fract(direct_light * levels);
		// Misma ventana que la rama direccional, pero sobre el escalon de la puntual. Con width en 1
		// el remapeo es la identidad y esto colapsa al step(threshold, remainder) historico.
		float crossed;
		if (light_dither_width > 0.0) {
			float ramp = clamp((remainder - (0.5 - light_dither_width * 0.5)) / light_dither_width,
					0.0, 1.0);
			crossed = step(threshold, ramp);
		} else {
			crossed = step(0.5, remainder);
		}
		direct_light = (quantized + crossed) / levels;
	}

	// Halftone, DESPUES de las bandas y de la nube — mismo orden que el original, que corre su
	// bloque Pattern despues de use_stepped. Se aplica a las dos ramas sin distinguir, igual que
	// alla: el original no separa direccional de puntual. Que quede despues de la nube es
	// deliberado: asi la sombra de nube tambien entra a la trama en vez de ser lo unico suave
	// del frame.
	//
	// SCREEN_UV se deriva de FRAGCOORD en vez de usarse directo: en el SubViewport de pixel art
	// esto da el pixel exacto del render target, y evita depender de si el built-in esta expuesto
	// en light() en esta version de Godot.
	if (pattern_blend > 0.0) {
		vec2 screen_uv = FRAGCOORD.xy / VIEWPORT_SIZE;
		vec2 p_uv = pixel_toon_pattern_uv(UV, screen_uv);
		direct_light = mix(direct_light,
				pixel_toon_shape_value(direct_light, p_uv, VIEWPORT_SIZE), pattern_blend);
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

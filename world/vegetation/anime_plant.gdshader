shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled;

// Agujero de oclusion de camara: una planta que se mete entre la camara y el jugador se recorta,
// igual que el greybox, los GridMap y los arboles del otro sandbox (ver camera_occlusion_fade.gd).
// El recorte es POR PIXEL y se maneja con globals, asi que funciona igual en un MultiMesh sembrado
// que en una planta suelta: el shader no necesita saber de que nodo viene la geometria.
//
// Es inocuo donde no hay un CameraOcclusionFade en la escena: sin nadie que escriba los globals,
// `occlusion_strength` queda en 0 y `camera_occlusion_cut` devuelve false en el primer if.
#include "res://visual/camera_occlusion.gdshaderinc"

// El frente del cambio de mundo. Es el MISMO include que usan la corteza y el follaje de los
// arboles del otro sandbox, y el cesped via zonas.gdshaderinc: una copia parecida con otro ruido
// cortaria con otra forma y se veria una costura justo donde pasa la onda, que es lo unico que el
// ojo mira mientras barre.
#include "res://world/stylized/trees/world_sweep.gdshaderinc"

uniform vec4 bottom_color : source_color = vec4(0.3, 0.6, 0.2, 1.0);
uniform vec4 top_color : source_color = vec4(0.65, 0.85, 0.36, 1.0);
uniform vec4 shadow_color : source_color = vec4(0.47, 0.68, 0.60, 1.0);
uniform vec4 highlight_color : source_color = vec4(1.0, 1.0, 0.936, 1.0);
uniform float light_threshold = 0.42;
uniform float light_softness = 0.27;
// Tamano de la celda del dither del borde del agujero, en pixeles del render target. Mismo nombre
// y mismo default que en pixel_toon_light.gdshaderinc para que el borde trame igual que el resto.
uniform float light_dither_pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;

group_uniforms MundoMuerto;
// El mismo par bottom/top, del otro lado del viraje. Arrancan en la paleta muerta que ya usan los
// arboles del GridMap (follaje 0.28,0.20,0.42 y corteza 0.085,0.045,0.11) para que un arbol anime
// y uno viejo caigan en el mismo mundo en vez de en dos violetas distintos.
uniform vec4 dead_bottom_color : source_color = vec4(0.19, 0.13, 0.3, 1.0);
uniform vec4 dead_top_color : source_color = vec4(0.31, 0.23, 0.46, 1.0);
// La luz que atraviesa la hoja, alla. Sin esto una copa muerta violeta se enciende verde a
// contraluz y se lee como si ese arbol no hubiera cruzado con el resto.
uniform vec4 dead_transmission_color : source_color = vec4(0.62, 0.42, 0.9, 1.0);

group_uniforms Viento;
// El MISMO modelo que tree_it_foliage y el cesped: un ruido que viaja por el mundo, no un seno
// por vertice. Asi todo lo que hay en pantalla sopla junto en vez de cada planta a su ritmo.
//
// Apagado por default (wind_strength = 0), igual que la translucencia: este shader tambien lo
// usan el showcase y cualquier AnimePlant suelta, y un uniform nuevo no tiene por que moverlas.
uniform sampler2D wind_noise : filter_linear_mipmap;
uniform float wind_scale = 0.025;
uniform float wind_speed = 0.075;
uniform float wind_strength : hint_range(0.0, 3.0, 0.01) = 0.0;
uniform vec3 wind_direction = vec3(0.965, 0.0, 0.665);
// Altura, EN METROS DE LA MALLA, a la que el viento llega a su maximo: la altura de esta planta.
// Va por material porque un arbol de 22 m y un arbusto de 2 m no pueden compartir referencia.
uniform float wind_height_ref : hint_range(0.5, 40.0, 0.1) = 12.0;
// Curva del peso por altura. 1 = el tronco se dobla parejo desde el suelo; mas alto deja la base
// rigida y concentra el movimiento en la copa, que es como se dobla un arbol de verdad.
uniform float wind_height_curve : hint_range(0.5, 4.0, 0.1) = 1.8;
// Cuanto se sacude cada hoja POR SU CUENTA, encima de la mecida de la copa, en metros.
//
// Es lo que separa un arbol con viento de un arbol que se desliza: la rafaga mueve la copa
// entera, pero lo que el ojo lee como "viento" es que las hojas no se muevan todas igual. El
// arbol del tutorial lo consigue deformando cada carta segun su UV; esta malla no tiene cartas,
// asi que la fase sale de COLOR.g, que el builder deja constante por hoja.
//
// Va en 0 para la corteza: el tronco es una superficie continua y su COLOR.g es casi constante,
// asi que un aleteo ahi no serian hojas sueltas sino el tronco entero vibrando.
uniform float wind_flutter : hint_range(0.0, 0.5, 0.001) = 0.0;
uniform float wind_flutter_speed : hint_range(0.1, 12.0, 0.1) = 3.4;

group_uniforms Translucencia;
// La luz que ATRAVIESA la hoja cuando el sol queda detras de ella. Sin esto una copa a contraluz es
// una masa oscura, porque el termino difuso de abajo tira a cero todo lo que no mira a la luz; una
// hoja real es fina y ahi es justo cuando mas se enciende.
//
// Va APAGADO por default (`transmission_strength = 0`) a proposito: este shader tambien lo usan el
// showcase y cualquier AnimePlant suelta, y un uniform nuevo no tiene por que cambiarles el look.
// Lo prenden los materiales que quieren el efecto.
uniform vec4 transmission_color : source_color = vec4(0.55, 1.0, 0.6, 1.0);
uniform float transmission_strength : hint_range(0.0, 3.0, 0.01) = 0.0;
// Que tan cerrado es el cono de contraluz. ALTO = solo se enciende mirando casi contra el sol y el
// efecto se lee como un destello; BAJO = media copa transmite y se vuelve un brillo general.
uniform float transmission_sharpness : hint_range(1.0, 16.0, 0.1) = 4.0;
// Cuanto pesa la altura de la hoja. En 1 solo transmiten las puntas (el interior de la copa esta
// tapado por las hojas de afuera, no le llegaria luz de verdad); en 0 transmite la copa entera.
uniform float transmission_height_bias : hint_range(0.0, 1.0, 0.01) = 0.5;

varying vec3 v_world;
// El color de transmision YA VIRADO. Se calcula en fragment (ahi esta el blend) y se lee en
// light(), que es donde se suma: guardar el mix es mas barato que volver a medir el frente.
varying vec3 v_transmission;
// La altura normalizada de la hoja viaja como varying porque `COLOR` no existe en light().
varying float v_leaf_height;

// Bayer 4x4 propio, igual que en stylized_tree.gdshader: el borde del agujero se deshilacha con el
// mismo grano que la luz pixel art. Va copiado y no incluido porque el include de luz trae ademas
// un modelo de iluminacion entero, y este shader tiene el suyo.
float anime_plant_bayer(vec2 fragcoord, float pixel_size) {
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
	// El agujero se mide en MUNDO, asi que con MultiMesh hace falta el MODEL_MATRIX de la instancia:
	// sin esto las mil plantas del sembrador se recortarian todas por la posicion del nodo padre.
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_leaf_height = COLOR.r;

	if (wind_strength > 0.0) {
		// La fase se lee en el VERTICE, igual que tree_leaves del tutorial y que tree_it_foliage.
		// Leerla en el origen de la instancia -- que es lo que hacia antes, para tener la garantia
		// de que tronco y copa no se despegaran nunca -- le saca al arbol toda la variacion interna:
		// cada vertice recibe el mismo desplazamiento y el arbol se traslada de costado como un
		// bloque en vez de mecerse. Y la garantia no hacia falta: a wind_scale 0.025 la onda del
		// ruido mide unos 40 m, asi que dos vertices del mismo arbol caen casi en la misma fase.
		vec2 phase = v_world.xz * wind_scale - TIME * wind_speed * wind_direction.xz;
		float gust = (textureLod(wind_noise, phase, 1.0).r * 2.0 - 1.0) * wind_strength;
		vec3 offset = wind_direction * gust;

		// El aleteo de cada hoja, desfasado por COLOR.g. Sin esto la copa se mece entera y en bloque,
		// que a distancia pasa pero de cerca se ve como una escultura empujada, no como follaje.
		if (wind_flutter > 0.0) {
			float leaf_phase = COLOR.g * 128.0;
			offset.y += sin(TIME * wind_flutter_speed + leaf_phase) * wind_flutter;
			offset.x += cos(TIME * wind_flutter_speed * 0.77 + leaf_phase) * wind_flutter * 0.6;
		}

		// Peso por altura LOCAL y no por COLOR.r: cada superficie normaliza su rojo contra su propio
		// alto, asi que la hoja mas baja de la copa marca 0 mientras el tronco a esa misma altura ya
		// marca 0.7. Medido en metros de la malla, los dos coinciden -- por eso cada forma hornea su
		// propia corteza, con el mismo wind_height_ref que sus hojas.
		//
		// El piso de 0.25 es para el aleteo: una hoja de la parte baja de la copa tambien tiembla, y
		// con el peso crudo quedaria clavada mientras la de arriba se sacude.
		float height_weight = pow(clamp(VERTEX.y / wind_height_ref, 0.0, 1.0), wind_height_curve);
		VERTEX += offset * mix(0.25, 1.0, height_weight);
	}
}

void fragment() {
	// Antes que nada: si esta planta tapa al jugador, este pixel no existe.
	if (camera_occlusion_cut(v_world, CAMERA_POSITION_WORLD,
			anime_plant_bayer(FRAGCOORD.xy, light_dither_pixel_size))) {
		discard;
	}
	// R: altura normalizada. G: variacion por hoja, dividida por 2 para no saturar COLOR.
	// El viraje se aplica a los DOS extremos por separado y no al color ya resuelto: mezclar el
	// degrade contra un violeta plano aplana tambien el degrade, y la copa pierde su volumen justo
	// mientras cruza el frente, que es cuando mas se la mira.
	float edge;
	float blend = world_sweep_blend(v_world, edge);
	vec3 base = mix(bottom_color.rgb, dead_bottom_color.rgb, blend);
	vec3 tip = mix(top_color.rgb, dead_top_color.rgb, blend);
	ALBEDO = mix(base, tip, COLOR.r) * COLOR.g * 2.0;
	v_transmission = mix(transmission_color.rgb, dead_transmission_color.rgb, blend);
	// La misma linea caliente que la corteza y el follaje viejos, sumada a la sombra propia de este
	// shader: el arbol anime pasa por el frente como una pieza mas del mundo, no como una excepcion.
	EMISSION = ALBEDO * shadow_color.rgb
		+ burn_color.rgb * (1.0 - smoothstep(0.0, burn_edge, abs(edge))) * burn_heat;
	ROUGHNESS = 1.0;
}

void light() {
	vec3 normal = normalize(NORMAL);
	float intensity = max(dot(normal, LIGHT), 0.0);
	float brightness = dot(LIGHT_COLOR / PI, vec3(0.2126, 0.7152, 0.0722));
	float ramp = smoothstep(max(0.0, light_threshold - light_softness),
		min(1.0, light_threshold + light_softness), intensity * brightness * ATTENUATION);
	// Base en sombra una sola vez, luces combinadas sin multiplicar sombras por numero de luces.
	DIFFUSE_LIGHT += (highlight_color.rgb - shadow_color.rgb) * ramp;

	// Translucencia: la MISMA cuenta que arriba pero contra la normal invertida, o sea cuanta luz
	// viene desde atras de la hoja. El termino difuso la descarta con su max(..., 0.0); aca se
	// recupera y se devuelve como color propio.
	//
	// Con cull_disabled Godot ya da vuelta NORMAL en las caras traseras, asi que esto siempre mide
	// contra la cara que se esta viendo: la hoja se enciende cuando el sol esta del otro lado.
	if (transmission_strength > 0.0) {
		float back = max(dot(-normal, LIGHT), 0.0);
		float through = pow(back, transmission_sharpness) * brightness * ATTENUATION;
		float reach = mix(1.0, v_leaf_height, transmission_height_bias);
		DIFFUSE_LIGHT += v_transmission * through * transmission_strength * reach;
	}
}

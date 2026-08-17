// Agujero de oclusion de camara: recorta POR PIXEL el tubo que va de la camara al jugador, en vez
// de desvanecer el objeto entero. Lo maneja `visual/camera_occlusion_fade.gd`, que escribe los
// globals de abajo; este archivo solo decide, fragmento por fragmento, si cae adentro del tubo.
//
// Por que por pixel y no por material: el fade viejo duplicaba el material del MeshInstance3D
// ocluyente. Eso (a) apagaba la pared COMPLETA aunque tapara una esquina, y (b) no existia para un
// GridMap — su malla es interna, no tiene MeshInstance3D hijos, asi que el nivel armado con tiles
// nunca se desvanecio. Un recorte en el shader no necesita saber de que nodo viene la geometria:
// funciona igual en GridMap, en piezas de Structures y en cualquier malla que incluya este archivo.
//
// Contrato: quien lo incluya llama `camera_occlusion_cut(...)` al principio de su `fragment()` y
// descarta si devuelve true. Necesita la posicion global del fragmento (`v_world`) y un umbral de
// dither — se le pasa de afuera para no depender del include de luz ni duplicar su Bayer.

global uniform vec3 occlusion_camera;
global uniform vec3 occlusion_target;
// Radio del tubo en metros, medido a la altura del jugador.
global uniform float occlusion_radius;
// Fraccion del radio que se va en el borde tramado (0 = corte duro, 1 = degrade completo).
global uniform float occlusion_softness;
// Metros antes del jugador en los que el tubo se cierra en punta.
global uniform float occlusion_taper;
// 0 = apagado. El .gd lo sube y lo baja para que el agujero abra y cierre en vez de aparecer seco.
global uniform float occlusion_strength;

// true = este fragmento tapa al jugador y no se dibuja.
// `render_camera` es CAMERA_POSITION_WORLD del shader que llama.
bool camera_occlusion_cut(vec3 world_pos, vec3 render_camera, float dither_threshold) {
	if (occlusion_strength <= 0.0) {
		return false;
	}
	// En la pasada de sombra la "camara" es la luz. Recortar ahi abre un agujero en la sombra de la
	// pared y el sol pinta un parche de luz en el piso; la geometria se recorta solo para el ojo.
	if (distance(render_camera, occlusion_camera) > 1.0) {
		return false;
	}
	vec3 axis = occlusion_target - occlusion_camera;
	float span = length(axis);
	if (span < 0.01) {
		return false;
	}
	vec3 dir = axis / span;
	float along = dot(world_pos - occlusion_camera, dir);
	// Solo el tramo entre la camara y el jugador: lo que esta detras de el no lo tapa.
	if (along <= 0.0 || along >= span) {
		return false;
	}
	// El tubo se cierra en punta sobre el jugador. Sin esto el piso donde esta parado cae adentro
	// del cono (el eje pasa a un metro de altura) y se agujerea el suelo bajo sus pies.
	float radius = occlusion_radius * smoothstep(0.0, max(occlusion_taper, 0.01), span - along);
	if (radius <= 0.001) {
		return false;
	}
	float perp = length(world_pos - occlusion_camera - dir * along);
	float mask = 1.0 - smoothstep(radius * (1.0 - occlusion_softness), radius, perp);
	return mask * occlusion_strength > dither_threshold;
}

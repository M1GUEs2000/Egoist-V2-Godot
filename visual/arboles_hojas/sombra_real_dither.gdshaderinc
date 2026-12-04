// Fundido de la sombra REAL de los arboles con dither, cruzado con la sombra falsa
// (sombra_falsa_arboles.gdshaderinc). En la pasada de sombra, el arbol deja de escribir pixeles del
// shadow map con una trama Bayer 8x8 a medida que la camara principal se aleja de su origen; el PCF
// del motor suaviza la trama y la sombra se aclara de a poco en vez de apagarse entera cuando
// ArbolBosque corta el cast_shadow del sector (shadow_distance). Usa la misma ventana que la falsa
// (tree_shadow_fade): mientras una se va, la otra entra. Sin SombraFalsaArboles en la escena
// (tree_shadow_strength 0) no hace nada: la sombra real queda entera.

global uniform float tree_shadow_strength;
global uniform vec2 tree_shadow_fade;

// En vertex(): 1 = sombra real entera, 0 = ya no castea. tree_dist = origen del arbol a la camara principal.
float tree_real_shadow_keep(float tree_dist) {
	if (tree_shadow_strength <= 0.0) {
		return 1.0;
	}
	return 1.0 - smoothstep(tree_shadow_fade.x, tree_shadow_fade.y, tree_dist);
}

// En vertex(): true si se esta dibujando el shadow map (la vista no es la de la camara principal).
bool tree_is_shadow_pass(mat4 inv_view, mat4 main_cam_inv_view) {
	return distance(inv_view[3].xyz, main_cam_inv_view[3].xyz) > 0.01;
}

float tree_bayer2(vec2 c) {
	float x = mod(c.x, 2.0);
	float y = mod(c.y, 2.0);
	return y < 1.0 ? (x < 1.0 ? 0.0 : 2.0) : (x < 1.0 ? 3.0 : 1.0);
}

// Umbral Bayer 8x8 en (0, 1).
float tree_bayer8(vec2 c) {
	float t = tree_bayer2(c) * 16.0 + tree_bayer2(floor(c / 2.0)) * 4.0 + tree_bayer2(floor(c / 4.0));
	return (t + 0.5) / 64.0;
}

// En fragment(): true si el pixel del shadow map se descarta. seed corre la trama por arbol.
bool tree_shadow_dither_discard(float keep, vec2 fragcoord, float seed) {
	if (keep >= 0.999) {
		return false;
	}
	vec2 cell = floor(fragcoord) + floor(fract(seed) * 64.0) * vec2(3.0, 5.0);
	return keep <= tree_bayer8(cell);
}

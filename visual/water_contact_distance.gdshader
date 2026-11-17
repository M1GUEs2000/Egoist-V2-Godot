shader_type canvas_item;

// Segunda pasada de WaterContactMap: convierte la mascara de "que corta el agua" (alpha de la
// captura cenital) en distancia horizontal, en texels, hasta lo mas cercano que la corta.
// Sale normalizada: R = distancia / search_texels, 1 = "nada a la vista".
//
// Busqueda por fuerza bruta en un cuadrado de (2*search+1)^2 taps. Solo corre cuando el agua
// recaptura (el Player se alejo recenter_distance), no por frame.

uniform sampler2D coverage : filter_nearest;
uniform int search_texels = 10;

void fragment() {
	vec2 px = 1.0 / vec2(textureSize(coverage, 0));
	float search = float(search_texels);
	float best = search;
	for (int y = -search_texels; y <= search_texels; y++) {
		for (int x = -search_texels; x <= search_texels; x++) {
			vec2 o = vec2(float(x), float(y));
			float hit = step(0.5, texture(coverage, UV + o * px).a);
			best = mix(best, min(best, length(o)), hit);
		}
	}
	COLOR = vec4(best / search, 0.0, 0.0, 1.0);
}

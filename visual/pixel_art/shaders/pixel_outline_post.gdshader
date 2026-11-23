// Compositor de pantalla para contornos 3D pixel art. El depth detecta siluetas y el cambio de
// normal detecta aristas internas. La imagen se muestrea en bloques para poder probar píxeles
// grandes sin tocar todavía el SubViewport ni la cámara.
//
// Requiere Forward+: `hint_normal_roughness_texture` no existe en el renderer Compatibility.
// Aplicar en un QuadMesh fullscreen hijo de Camera3D; este vertex() lo escribe directamente en
// clip space, por eso la posición del nodo no altera la cámara ni la perspectiva.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled;

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform sampler2D normal_roughness_texture : hint_normal_roughness_texture, filter_nearest;

uniform float pixel_block_size : hint_range(1.0, 8.0, 1.0) = 2.0;
uniform float depth_threshold : hint_range(0.0001, 0.1, 0.0001) = 0.004;
uniform float normal_threshold : hint_range(0.0001, 1.0, 0.0001) = 0.22;
uniform float outline_strength : hint_range(0.0, 1.0, 0.01) = 0.85;
// Multiplicador del color local: < 1 oscurece, 1 conserva, > 1 aclara el contorno.
uniform float outline_darkening : hint_range(0.0, 3.0, 0.01) = 0.38;
// Color de la linea POR MODELO: cada modelo elige un indice (0..31) con su instance uniform
// `outline_color` (outline_color.gdshaderinc) y aca se le da color. El ALFA de cada entrada dice
// cuanto manda ese color sobre el multiplicador de arriba: alfa 0 = la linea de siempre
// (color local * outline_darkening), alfa 1 = color fijo, se lee igual sobre cualquier textura.
// La entrada 0 es la de todo lo que no se toco.
uniform vec4 outline_palette[32] : source_color;
// Desvanecido por distancia, para que el contorno se apague junto con la niebla y no quede una
// linea oscura flotando sobre lo que ya se fundio con el aire. Misma forma que la niebla de
// profundidad de Godot: arranca en `fade_begin`, llega a 0 en `fade_end` y `fade_curve` es su
// exponente. Los escribe `pixel_outline_post.gd` copiando el Environment; fade_end <= fade_begin
// lo apaga (contorno a toda distancia).
uniform float fade_begin = 0.0;
uniform float fade_end = 0.0;
uniform float fade_curve = 1.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

vec2 snapped_uv(vec2 uv) {
	vec2 viewport_size = vec2(textureSize(screen_texture, 0));
	vec2 block_count = max(viewport_size / pixel_block_size, vec2(1.0));
	return (floor(uv * block_count) + 0.5) / block_count;
}

float depth_difference(vec2 center_uv, vec2 offset) {
	return abs(texture(depth_texture, center_uv).r - texture(depth_texture, center_uv + offset).r);
}

// Distancia a la camara del pixel, en metros (la misma que usa la niebla de profundidad).
float view_distance(vec2 uv, mat4 inv_projection) {
	float depth = texture(depth_texture, uv).r;
	vec4 view = inv_projection * vec4(uv * 2.0 - 1.0, depth, 1.0);
	return length(view.xyz / view.w);
}

// Indice de paleta que escribio el modelo en su roughness. Invertido: roughness 1.0 = indice 0 (ver
// outline_color.gdshaderinc). En Godot 4.7 el canal guarda la roughness TAL CUAL (8 bits): la doc
// vieja habla de un escalado 127/255 con pliegue para objetos dinamicos, y aplicarlo aca da indices
// espejados (el 1 se lee 29). Medido en juego, 2026-11-23.
int palette_index(vec2 uv) {
	float roughness = texture(normal_roughness_texture, uv).a;
	return clamp(int(round((1.0 - roughness) * 31.0)), 0, 31);
}

// De los tres pixeles que se comparan, el mas cercano a la camara es el dueño de la linea (depth
// invertido: mas grande = mas cerca). Asi la silueta toma el color del modelo de adelante y no el del
// fondo.
vec2 nearest_uv(vec2 uv, vec2 texel) {
	vec2 best = uv;
	float best_depth = texture(depth_texture, uv).r;
	vec2 right = uv + vec2(texel.x, 0.0);
	vec2 down = uv + vec2(0.0, texel.y);
	float right_depth = texture(depth_texture, right).r;
	float down_depth = texture(depth_texture, down).r;
	if (right_depth > best_depth) {
		best = right;
		best_depth = right_depth;
	}
	if (down_depth > best_depth) {
		best = down;
	}
	return best;
}

float normal_difference(vec3 center_normal, vec2 neighbor_uv) {
	vec3 neighbor_normal = texture(normal_roughness_texture, neighbor_uv).rgb * 2.0 - 1.0;
	return 1.0 - clamp(dot(center_normal, normalize(neighbor_normal)), -1.0, 1.0);
}

void fragment() {
	vec2 uv = snapped_uv(SCREEN_UV);
	vec2 texel = pixel_block_size / vec2(textureSize(screen_texture, 0));
	vec3 scene_color = texture(screen_texture, uv).rgb;
	vec3 center_normal = normalize(texture(normal_roughness_texture, uv).rgb * 2.0 - 1.0);

	// Solo se compara hacia derecha y abajo: una arista ocupa un pÃ­xel del
	// SubViewport, en lugar de marcar ambos lados y duplicar su grosor.
	float depth_edge = max(
		depth_difference(uv, vec2(texel.x, 0.0)),
		depth_difference(uv, vec2(0.0, texel.y))
	);
	float normal_edge = max(
		normal_difference(center_normal, uv + vec2(texel.x, 0.0)),
		normal_difference(center_normal, uv + vec2(0.0, texel.y))
	);
	float edge = max(
		smoothstep(depth_threshold, depth_threshold * 2.0, depth_edge),
		smoothstep(normal_threshold, normal_threshold * 2.0, normal_edge)
	) * outline_strength;

	if (fade_end > fade_begin) {
		// La silueta cae sobre el pixel del fondo: se mide contra el MAS CERCANO de los tres para que
		// el borde de un objeto cercano no se apague por el cielo que tiene detras.
		float distance_to_camera = min(view_distance(uv, INV_PROJECTION_MATRIX), min(
				view_distance(uv + vec2(texel.x, 0.0), INV_PROJECTION_MATRIX),
				view_distance(uv + vec2(0.0, texel.y), INV_PROJECTION_MATRIX)));
		float fade = clamp((distance_to_camera - fade_begin) / (fade_end - fade_begin), 0.0, 1.0);
		edge *= 1.0 - pow(fade, fade_curve);
	}

	// El borde conserva el matiz local; el multiplicador permite oscurecerlo o aclararlo.
	vec3 line_color = scene_color * outline_darkening;
	if (edge > 0.0) {
		vec4 palette = outline_palette[palette_index(nearest_uv(uv, texel))];
		line_color = mix(line_color, palette.rgb, palette.a);
	}
	ALBEDO = mix(scene_color, line_color, edge);
	ALPHA = 1.0;
}

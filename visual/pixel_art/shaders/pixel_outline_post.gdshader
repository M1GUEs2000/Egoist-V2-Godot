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
uniform float normal_threshold : hint_range(0.01, 1.0, 0.01) = 0.22;
uniform float outline_strength : hint_range(0.0, 1.0, 0.01) = 0.85;
uniform float outline_darkening : hint_range(0.0, 1.0, 0.01) = 0.38;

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

	// El borde conserva el matiz local (hierba verde, muro violeta, etc.) en
	// lugar de aplicar un negro plano a toda la escena.
	ALBEDO = mix(scene_color, scene_color * outline_darkening, edge);
	ALPHA = 1.0;
}

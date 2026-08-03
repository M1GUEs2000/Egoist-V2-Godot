// Capa aditiva para el modelo del jugador. Se usa como material_overlay:
// el material importado y la animacion quedan intactos debajo de esta capa.
// El componente PlayerLightRim entrega el color y la intensidad de la luz
// local mas cercana. Asi el borde depende de distancia real, no de la luz
// ambiente ni de toda la superficie del jugador.
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, fog_disabled;

uniform vec4 rim_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float rim_intensity : hint_range(0.0, 1.0, 0.01) = 0.0;
// Solo el ultimo tramo del fresnel: una linea interior fina, no un brillo
// que cubra la silueta completa.
uniform float rim_edge_start : hint_range(0.5, 0.99, 0.01) = 0.90;
uniform float rim_edge_end : hint_range(0.51, 1.0, 0.01) = 0.98;

void fragment() {
	float fresnel = 1.0 - max(dot(normalize(NORMAL), normalize(VIEW)), 0.0);
	float outline_rim = smoothstep(rim_edge_start, rim_edge_end, fresnel);
	EMISSION = rim_color.rgb * rim_intensity * outline_rim;
}

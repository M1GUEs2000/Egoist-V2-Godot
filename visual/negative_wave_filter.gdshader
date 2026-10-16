// Onda de negativo (ver NegativeWaveFilter). Invierte la pantalla dentro de un anillo centrado en el
// Player: `outer` se abre desde el Player hasta tapar la pantalla y despues `inner` abre el agujero
// que la destapa en el mismo orden. Los radios van en unidades de alto de pantalla.
shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;
// Centro de la onda en UV de pantalla.
uniform vec2 center = vec2(0.5);
uniform float outer = 0.0;
uniform float inner = 0.0;
// Ancho del borde suave, en las mismas unidades que los radios.
uniform float softness : hint_range(0.0, 0.2, 0.001) = 0.02;

void fragment() {
	vec3 base = texture(screen_texture, SCREEN_UV).rgb;
	vec2 aspect = vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	float dist = length((SCREEN_UV - center) * aspect);
	float inside_outer = 1.0 - smoothstep(outer - softness, outer, dist);
	float outside_inner = smoothstep(inner - softness, inner, dist);
	float mask = inside_outer * outside_inner;
	COLOR = vec4(mix(base, vec3(1.0) - base, mask), 1.0);
}

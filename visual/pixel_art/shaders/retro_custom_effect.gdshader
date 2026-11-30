shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform float strength : hint_range(0.0, 1.0, 0.01) = 1.0;
uniform float dither_spread : hint_range(0.0, 0.5, 0.005) = 0.1;
uniform int color_resolution : hint_range(2, 64, 1) = 8;

// Bayer 4x4. FRAGCOORD fija el patron a pixeles de pantalla.
const float BAYER[16] = float[16](
	1.0, 9.0, 3.0, 11.0,
	13.0, 5.0, 15.0, 7.0,
	4.0, 12.0, 2.0, 10.0,
	16.0, 8.0, 14.0, 6.0
);

void fragment() {
	vec4 source = textureLod(screen_texture, SCREEN_UV, 0.0);
	ivec2 cell = ivec2(FRAGCOORD.xy) % 4;
	float offset = (0.5 - BAYER[cell.x * 4 + cell.y] / 17.0) * dither_spread;
	float steps = float(max(color_resolution, 2));
	vec3 retro = floor((source.rgb + offset) * steps + 0.5) / steps;
	COLOR = vec4(mix(source.rgb, max(retro, vec3(0.0)), strength), source.a);
}

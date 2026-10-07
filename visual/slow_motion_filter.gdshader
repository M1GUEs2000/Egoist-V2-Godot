// Aberracion cromatica de la camara lenta (ver SlowMotionFilter). Es la misma formula que el bloque
// chromatic_aberration de pixelation_canvas_overlay, pero sola: sin pixelado ni cuantizado, porque se
// monta ENCIMA del mundo ya compuesto y no tiene que volver a procesarlo.
shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;
// 0 = apagado, 1 = camara lenta a fondo. La escribe SlowMotionFilter siguiendo la escala del mundo.
uniform float intensity : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform float aberration_amount : hint_range(0.0, 0.05, 0.001) = 0.012;
uniform vec4 red_tint : source_color = vec4(1.0, 0.0, 0.0, 1.0);
uniform vec4 green_tint : source_color = vec4(0.0, 1.0, 0.0, 1.0);
uniform vec4 blue_tint : source_color = vec4(0.0, 0.0, 1.0, 1.0);

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 base = texture(screen_texture, uv).rgb;
	// Radial desde el centro: el borde de la pantalla se abre mas que el medio, donde esta el Player.
	vec2 direction = uv - vec2(0.5);
	float amount = aberration_amount * intensity;
	vec3 aberrated = texture(screen_texture, uv + direction * amount).rgb * red_tint.rgb;
	aberrated += texture(screen_texture, uv + direction * (amount * 0.66)).rgb * green_tint.rgb;
	aberrated += texture(screen_texture, uv - direction * amount).rgb * blue_tint.rgb;
	COLOR = vec4(mix(base, aberrated, intensity), 1.0);
}

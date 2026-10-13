shader_type spatial;
// Piel translucida del Brazo, copia de M_Brazo_Piel_Translucida (Tipejo llucho pruebas2.blend):
// la textura se tiñe hacia `glow_tint` segun el brillo interno horneado por vertice (glow_interno,
// llega en COLOR.r) y ese mismo brillo da la emision. Deja ver los huesos de adentro.
render_mode blend_mix, cull_disabled, depth_draw_opaque;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap;
uniform sampler2D orm_texture : hint_default_white, filter_linear_mipmap;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap;
uniform vec4 glow_tint : source_color = vec4(1.0, 0.291, 0.5785, 1.0);
uniform float glow_tint_gain = 0.35;
uniform vec4 emission_color : source_color = vec4(1.0, 0.1517, 0.8267, 1.0);
uniform float emission_gain = 0.12;
uniform float alpha : hint_range(0.0, 1.0) = 0.789;

void fragment() {
	float glow = COLOR.r;
	vec3 tex = texture(albedo_texture, UV).rgb;
	ALBEDO = mix(tex, glow_tint.rgb, glow * glow_tint_gain);
	vec3 orm = texture(orm_texture, UV).rgb;
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	EMISSION = emission_color.rgb * glow * emission_gain;
	ALPHA = alpha;
}

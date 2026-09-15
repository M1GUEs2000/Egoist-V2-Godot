// Combinacion v1 -- piso.
// El ground_shader del TutorialForest con su `ground_color` unico reemplazado por las MISMAS zonas
// que el cesped: incluye zonas.gdshaderinc, asi que un parche celeste de cesped tiene debajo piso
// celeste sin que haya que sincronizar nada a mano.
shader_type spatial;
render_mode specular_disabled;

#include "res://world/stylized_2/combinacion_v1/zonas.gdshaderinc"

uniform float outline_mask = 1.0;

varying vec4 world_pos;

void vertex() {
	world_pos = MODEL_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	ALBEDO = zone_albedo(world_pos.xz);
	SPECULAR = 0.0;
	ROUGHNESS = outline_mask;
}

void light() {
	float light = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += light * (LIGHT_COLOR / PI) * ATTENUATION;
}

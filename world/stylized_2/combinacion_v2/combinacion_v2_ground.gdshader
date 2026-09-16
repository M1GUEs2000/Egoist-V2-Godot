// Combinacion v2 -- piso.
// El ground_shader del TutorialForest con las MISMAS zonas que el cesped: incluye
// zonas.gdshaderinc, asi que un parche celeste de cesped tiene debajo piso celeste. El piso no usa
// los colores de punta (no tiene puntas), pero si los mismos ruidos, umbrales y manchon.
//
// El viraje de mundo tampoco esta aca: entra por zonas.gdshaderinc, que devuelve el color ya
// mezclado. OJO al tocar ese include: Godot NO recompila un .gdshader cuando cambia un .gdshaderinc,
// asi que un cambio ahi no se ve hasta que este archivo se vuelva a guardar.
shader_type spatial;
render_mode specular_disabled;

#include "res://world/stylized_2/combinacion_v2/zonas.gdshaderinc"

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

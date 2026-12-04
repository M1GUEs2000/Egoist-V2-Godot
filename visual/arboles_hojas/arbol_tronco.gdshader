// Tronco, ramas y raices de los arboles de tools/hojear_arboles.py. Corteza de 256 px sin filtrar y
// luz en escalones. Se inclina hacia el sol igual que las hojas (COLOR.r = peso de flexion; las
// raices traen 0 y quedan pegadas al suelo).
shader_type spatial;
// skip_vertex_transform: la inclinacion se suma en espacio de vista (sin inverse(MODEL_MATRIX) por vertice).
render_mode specular_disabled, skip_vertex_transform;

global uniform vec3 light_direction;
#include "res://visual/arboles_hojas/sombra_real_dither.gdshaderinc"
#include "res://visual/camera_occlusion.gdshaderinc"

uniform sampler2D bark : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float light_steps = 4.0;
// Tiene que coincidir con el de las hojas o la copa se despega de las ramas.
uniform float lean_amount = 1.8;

// Solo en la pasada de sombra: cuanto queda de la sombra real (1 en la pasada normal).
varying float shadow_keep;
varying float shadow_seed;
varying vec3 v_world;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	shadow_keep = tree_is_shadow_pass(INV_VIEW_MATRIX, MAIN_CAM_INV_VIEW_MATRIX)
			? tree_real_shadow_keep(length(origin - MAIN_CAM_INV_VIEW_MATRIX[3].xyz)) : 1.0;
	shadow_seed = dot(origin.xz, vec2(0.1371, 0.2713));
	vec3 lean_world = vec3(light_direction.x, 0.0, light_direction.z) * lean_amount * COLOR.r;
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz + (VIEW_MATRIX * vec4(lean_world, 0.0)).xyz;
	v_world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	if (tree_shadow_dither_discard(shadow_keep, FRAGCOORD.xy, shadow_seed)) {
		discard;
	}
	if (camera_occlusion_cut(v_world, CAMERA_POSITION_WORLD, tree_bayer8(floor(FRAGCOORD.xy)))) {
		discard;
	}
	ALBEDO = texture(bark, UV).rgb * tint.rgb;
	ROUGHNESS = 1.0;
}

void light() {
	float light = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	light = ceil(light * light_steps) / light_steps;
	DIFFUSE_LIGHT += light * (LIGHT_COLOR / PI) * ATTENUATION;
}

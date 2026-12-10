shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "res://world/stylized_2/combinacion_v2/zonas.gdshaderinc"
#include "res://visual/camera_occlusion.gdshaderinc"
// La misma luz que el cesped de nivel_6: escalones/wrap de ControlsV2, sombra de nubes y sombra
// falsa de los arboles. SplatSurface copia sus uniforms desde el material del cesped.
#include "res://visual/terrain_grass/controls_light.gdshaderinc"

uniform sampler2D leaf_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_scissor : hint_range(0.05, 0.95, 0.01) = 0.45;

uniform bool has_texture_2 = false;
uniform sampler2D leaf_texture_2 : source_color, filter_linear_mipmap, repeat_disable;
uniform float alpha_scissor_2 : hint_range(0.05, 0.95, 0.01) = 0.45;

uniform float mip_alpha_sharpen : hint_range(0.0, 1.0, 0.01) = 0.25;
uniform float light_dither_pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;

group_uniforms Viento;
uniform sampler2D wind_noise : filter_linear_mipmap;
uniform float wind_scale = 0.025;
uniform float wind_speed = 0.075;
uniform float wind_strength : hint_range(0.0, 2.0, 0.01) = 0.35;
// Mismo nombre que en el cesped: SplatSurface lo copia, asi las rafagas corren para el mismo lado.
// El default (1,0,1) reproduce el recorrido diagonal de antes.
uniform vec3 wind_direction = vec3(1.0, 0.0, 1.0);
uniform float wind_flutter : hint_range(0.0, 0.5, 0.001) = 0.06;
uniform float wind_flutter_speed : hint_range(0.1, 12.0, 0.1) = 3.2;

group_uniforms Lejania;
// Mismos nombres y misma logica que procedural_grass.gdshader (modo placed_tufts); SplatSurface
// copia lod_distances/lod_transition/fade_end/sector_fade del material del cesped.
// Cada ramillete se achica hasta desaparecer en fade_end, asi el corte del sector (detras de
// fade_end) no se ve como un pop.
uniform float fade_end = 70.0;
uniform float sector_fade = 30.0;
uniform vec2 lod_distances = vec2(28.0, 48.0);
uniform float lod_transition = 8.0;
// Por sector (lo pone SplatSurface): cuantos ramilletes quedan pasado cada anillo de LOD. Los
// ramilletes vienen barajados por sector, asi los IDs altos se van parejos por toda la pared.
// Con el default (0,0) todo ramillete se va en lod_distances.x: SplatSurface siempre lo setea.
instance uniform vec2 placed_lod_counts = vec2(0.0);
// Radio local del ramillete (3 cartas de ~0,6 m en abanico) para el rechazo por frustum.
const float WALL_LEAF_CLUSTER_RADIUS = 0.8;

group_uniforms Iluminacion;
uniform float sun_strength : hint_range(0.0, 3.0, 0.05) = 1.0;
uniform float normal_up_bias : hint_range(0.0, 1.0, 0.05) = 0.85;
uniform float leaf_brightness : hint_range(0.5, 3.0, 0.05) = 1.0;
uniform bool use_texture_color = false;

varying vec3 v_world;
varying float v_leaf_height;
varying flat float v_tex_choice;

float wall_leaves_bayer(vec2 fragcoord, float pixel_size) {
	vec2 cell = floor(fragcoord / pixel_size);
	float x = mod(cell.x, 4.0);
	float y = mod(cell.y, 4.0);
	float threshold;
	if (y < 1.0) {
		threshold = x < 1.0 ? 0.0 : (x < 2.0 ? 8.0 : (x < 3.0 ? 2.0 : 10.0));
	} else if (y < 2.0) {
		threshold = x < 1.0 ? 12.0 : (x < 2.0 ? 4.0 : (x < 3.0 ? 14.0 : 6.0));
	} else if (y < 3.0) {
		threshold = x < 1.0 ? 3.0 : (x < 2.0 ? 11.0 : (x < 3.0 ? 1.0 : 9.0));
	} else {
		threshold = x < 1.0 ? 15.0 : (x < 2.0 ? 7.0 : (x < 3.0 ? 13.0 : 5.0));
	}
	return (threshold + 0.5) / 16.0;
}

void vertex() {
	vec3 leaf_root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 root_view = (VIEW_MATRIX * vec4(leaf_root, 1.0)).xyz;
	float leaf_distance = length(root_view);

	// Igual que el cesped: los IDs altos se desvanecen ANTES de que la CPU baje
	// visible_instance_count del sector; los que quedan no cambian de lugar ni de fase.
	float survival = 1.0;
	if (float(INSTANCE_ID) >= placed_lod_counts.x) {
		survival *= 1.0 - smoothstep(lod_distances.x - lod_transition, lod_distances.x, leaf_distance);
	} else if (float(INSTANCE_ID) >= placed_lod_counts.y) {
		survival *= 1.0 - smoothstep(lod_distances.y - lod_transition, lod_distances.y, leaf_distance);
	}
	float end_distance = max(fade_end, 0.1);
	survival *= 1.0 - smoothstep(max(0.0, end_distance - max(sector_fade, 0.1)), end_distance, leaf_distance);

	// Rechazo conservador por ramillete ANTES del viento (el motor solo descarta el sector entero).
	float radius = WALL_LEAF_CLUSTER_RADIUS * length(MODEL_MATRIX[0].xyz)
		+ abs(wind_strength) * 0.12 + wind_flutter;
	vec4 clip_root = PROJECTION_MATRIX * vec4(root_view, 1.0);
	bool alive = survival > 0.001 && root_view.z < radius
		&& abs(clip_root.x) < clip_root.w + radius * abs(PROJECTION_MATRIX[0][0])
		&& abs(clip_root.y) < clip_root.w + radius * abs(PROJECTION_MATRIX[1][1]);
	VERTEX *= survival;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_leaf_height = 1.0 - UV.y;
	v_tex_choice = INSTANCE_CUSTOM.r;

	if (alive && wind_strength > 0.0) {
		vec2 phase = v_world.xz * wind_scale - TIME * wind_speed * wind_direction.xz;
		float gust = (textureLod(wind_noise, phase, 1.0).r * 2.0 - 1.0) * wind_strength;
		float leaf_phase = COLOR.g * 128.0;

		// Movimiento en el plano del muro (X e Y local)
		vec3 offset = vec3(0.0);
		offset.x = gust * 0.12 + cos(TIME * wind_flutter_speed * 0.77 + leaf_phase) * wind_flutter;
		offset.y = sin(TIME * wind_flutter_speed + leaf_phase) * wind_flutter * 0.7;
		// Hacia afuera del muro (+Z), nunca hacia adentro:
		offset.z = abs(sin(TIME * wind_flutter_speed * 0.5 + leaf_phase)) * wind_flutter * 0.35;

		float tip_weight = mix(0.1, 1.0, 1.0 - UV.y);
		VERTEX += offset * tip_weight;

		// Garantiza que la coordenada Z (hacia afuera del muro) nunca sea negativa
		VERTEX.z = max(VERTEX.z, 0.005);
	}
	// Muertos fuera del clip (como el cesped); vivos con la proyeccion normal.
	POSITION = alive ? PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)) : vec4(2.0, 2.0, 2.0, 1.0);
}

void fragment() {
	if (camera_occlusion_cut(v_world, CAMERA_POSITION_WORLD,
			wall_leaves_bayer(FRAGCOORD.xy, light_dither_pixel_size))) {
		discard;
	}

	vec4 tex;
	float active_scissor = alpha_scissor;
	bool use_tex_2 = has_texture_2 && (v_tex_choice > 0.5);
	if (use_tex_2) {
		tex = texture(leaf_texture_2, UV);
		active_scissor = alpha_scissor_2;
	} else {
		tex = texture(leaf_texture, UV);
		active_scissor = alpha_scissor;
	}

	// Si tex.a < 0.999 es PNG transparente; si no, es mascara en canal R (formato Tree It)
	float mask = (tex.a < 0.999) ? tex.a : tex.r;

	// Compensacion de mipmap para que las ramas no se adelgacen a distancia
	vec2 texels = use_tex_2 ? vec2(textureSize(leaf_texture_2, 0)) : vec2(textureSize(leaf_texture, 0));
	vec2 du = dFdx(UV) * texels;
	vec2 dv = dFdy(UV) * texels;
	float mip = 0.5 * log2(max(dot(du, du), dot(dv, dv)));
	mask *= 1.0 + max(mip, 0.0) * mip_alpha_sharpen;

	if (mask < active_scissor) {
		discard;
	}

	// El albedo viene directamente del sistema de zonas y manchones del cesped
	vec3 base;
	vec3 tip;
	zone_shaded(v_world.xz + vec2(v_world.y), base, tip);
	// Degradé suave de base a punta (limitado a 50% de tip igual que cesped_campo.gdshader)
	float tip_ramp = smoothstep(0.4, 1.0, 1.0 - UV.y);
	vec3 grass_color = mix(base, tip, tip_ramp * 0.5) * leaf_brightness;

	// Si use_texture_color es true y la textura no es monocroma, multiplicamos; si no, usamos el albedo del cesped directo
	bool is_mask = abs(tex.r - tex.g) < 0.05 && abs(tex.g - tex.b) < 0.05;
	ALBEDO = (use_texture_color && !is_mask) ? (tex.rgb * grass_color) : grass_color;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;

	// Inclinar la normal hacia arriba (hacia el sol y el cielo) para que las hojas reciban el sol al mismo nivel que el pasto
	vec3 world_up_view = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	NORMAL = normalize(mix(NORMAL, world_up_view, normal_up_bias));

	// Borde quemado del frente del mundo muerto
	float edge;
	world_sweep_blend(v_world, edge);
	EMISSION = burn_color.rgb * (1.0 - smoothstep(0.0, burn_edge, abs(edge))) * burn_heat;
}

void light() {
	// Misma luz que procedural_grass.gdshader, por sun_strength.
	float ndotl = controls_light_amount(dot(NORMAL, LIGHT), v_world, LIGHT_IS_DIRECTIONAL, FRAGCOORD.xy);
	vec3 color = mix(vec3(dot(LIGHT_COLOR, vec3(0.2126, 0.7152, 0.0722))), LIGHT_COLOR, light_color_amount);
	DIFFUSE_LIGHT += ndotl * (color / PI) * controls_attenuation(ATTENUATION, v_world, LIGHT_IS_DIRECTIONAL, INV_VIEW_MATRIX) * sun_strength;
}

// Material base para el look 3D pixel art. No fija una paleta ni modifica cámara, resolución,
// transparencia o geometría.
//
// La iluminación (bandas en la direccional, dithering Bayer en las puntuales y rim por luz) vive
// en `pixel_toon_light.gdshaderinc`, compartida con `world_burn.gdshader`. Acá queda solo el
// albedo.
//
// Uso: duplicar el material de un mesh y llevar sus colores/texturas a un ShaderMaterial que use
// este shader. Desde código, `World.prototype_material_v3()` ya lo arma con los valores buenos.
//
// OJO al tocar el include: Godot NO recompila este shader cuando cambia un .gdshaderinc. El
// uniform nuevo simplemente no existe y set_shader_parameter lo tira al vacio sin avisar, asi que
// parece que el codigo no funciona cuando en realidad ni se compilo. Hay que guardar ESTE archivo
// con un cambio real (o reiniciar el editor) para que vuelva a leer sus includes.
shader_type spatial;
render_mode cull_back, specular_disabled;

#include "res://visual/pixel_art/shaders/pixel_toon_light.gdshaderinc"
#include "res://visual/camera_occlusion.gdshaderinc"
#include "res://visual/pixel_art/shaders/outline_color.gdshaderinc"

uniform vec4 albedo_color : source_color = vec4(0.72, 0.72, 0.72, 1.0);
uniform sampler2D albedo_texture : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec4 emission_color : source_color = vec4(1.0);
uniform float emission_energy : hint_range(0.0, 4.0, 0.01) = 0.0;

// Puntas del poncho (SK_Egoista_Llucho_Poncho_mesh.res): el vertex color de la malla trae COLOR.r =
// cuanto se deshace la punta (0 arriba, 1 en el borde) y COLOR.g = mascara de los huesos
// poncho_back_*. Con `tip_dither` en 0 (el default) este bloque no corre y COLOR no se lee, asi que
// las mallas sin vertex color no cambian.
//   tip_dither         0 apagado. 1 = la punta se trama con Bayer hasta desaparecer en el borde.
//   tip_shine          0 apagado. Energia del brillo de borde sobre la mascara (COLOR.g).
//   tip_shine_edge     que tan rasante tiene que ser la cara para brillar (1 - N.V mayor a esto).
uniform float tip_dither : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform float tip_shine : hint_range(0.0, 4.0, 0.01) = 0.0;
uniform float tip_shine_edge : hint_range(0.0, 1.0, 0.01) = 0.6;
uniform vec4 tip_shine_color : source_color = vec4(0.88, 0.77, 0.95, 1.0);

// Corte del dash de humo (DashSmoke, visual/dash_smoke.gd): media figura del jugador se deshace en
// humo y la otra sobrevive. Son `instance uniform` que SOLO escribe el Player en sus propias mallas:
// todo lo demas que usa este shader se queda con los defaults, que lo dejan apagado.
//   level  >= 1.5 apagado. 0 = se pierde la mitad (la que queda atras y abajo de `axis`).
//   origin centro del corte en mundo (el torso del jugador).
//   axis   frente_del_dash * peso_atras + ARRIBA * peso_abajo. El lado negativo es el que se va.
//   shape  x = ruido del borde, y = ancho del filo encendido, z = energia del filo, w = escala del ruido.
instance uniform float dash_cut_level = 9.0;
instance uniform vec3 dash_cut_origin = vec3(0.0);
instance uniform vec3 dash_cut_axis = vec3(0.0);
instance uniform vec4 dash_cut_color : source_color = vec4(0.757, 0.996, 0.102, 1.0);
instance uniform vec4 dash_cut_shape = vec4(0.35, 0.07, 5.0, 5.0);
instance uniform float dash_cut_dither = 3.0;

float dash_cut_hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float dash_cut_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(dash_cut_hash(i), dash_cut_hash(i + vec3(1, 0, 0)), f.x),
			mix(dash_cut_hash(i + vec3(0, 1, 0)), dash_cut_hash(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(dash_cut_hash(i + vec3(0, 0, 1)), dash_cut_hash(i + vec3(1, 0, 1)), f.x),
			mix(dash_cut_hash(i + vec3(0, 1, 1)), dash_cut_hash(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

void vertex() {
	v_world = pixel_toon_world(VERTEX, MODEL_MATRIX);
	v_node_position = pixel_toon_node_position(NODE_POSITION_VIEW, PROJECTION_MATRIX);
}

void fragment() {
	// Antes que nada: si esta pieza tapa al jugador, este pixel no existe (ver camera_occlusion).
	if (camera_occlusion_cut(v_world, CAMERA_POSITION_WORLD,
			pixel_toon_bayer(FRAGCOORD.xy, light_dither_pixel_size))) {
		discard;
	}

	// Dash de humo: la mitad de atras se trama hasta desaparecer y el borde arde en verde.
	float dash_edge = 0.0;
	if (dash_cut_level < 1.5) {
		float n = dash_cut_noise(v_world * dash_cut_shape.w + vec3(0.0, TIME * 2.0, 0.0)) - 0.5;
		float vis = dash_cut_level + dot(v_world - dash_cut_origin, dash_cut_axis) - n * dash_cut_shape.x;
		if (smoothstep(-0.08, 0.08, vis) < pixel_toon_bayer(FRAGCOORD.xy, dash_cut_dither)) {
			discard;
		}
		dash_edge = clamp(1.0 - abs(vis) / max(dash_cut_shape.y, 0.001), 0.0, 1.0) * dash_cut_shape.z;
	}

	// Puntas del poncho: la trama decide que pixeles sobreviven segun cuanto se deshace la punta.
	if (tip_dither > 0.0 && (1.0 - COLOR.r * tip_dither) <= pixel_toon_bayer(FRAGCOORD.xy, light_dither_pixel_size)) {
		discard;
	}
	float tip_rim = 0.0;
	if (tip_shine > 0.0) {
		tip_rim = step(tip_shine_edge, 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0)) * COLOR.g * tip_shine;
	}

	ALBEDO = albedo_color.rgb * texture(albedo_texture, UV).rgb;
	EMISSION = emission_color.rgb * emission_energy + dash_cut_color.rgb * dash_edge + tip_shine_color.rgb * tip_rim;
	ROUGHNESS = outline_color_roughness();
	if (outline_color > 0) {
		SPECULAR = 0.0;
	}
}

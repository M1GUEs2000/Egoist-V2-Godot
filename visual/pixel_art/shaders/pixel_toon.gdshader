// Material base para el look 3D pixel art. No fija una paleta ni modifica cámara, resolución,
// transparencia o geometría.
//
// La iluminación (bandas en la direccional, dithering Bayer en las puntuales y rim por luz) vive
// en `pixel_toon_light.gdshaderinc`, compartida con `world_burn.gdshader`. Acá queda solo el
// albedo.
//
// Uso: duplicar el material de un mesh y llevar sus colores/texturas a un ShaderMaterial que use
// este shader. Desde código, `World.prototype_material_v3()` ya lo arma con los valores buenos.
shader_type spatial;
render_mode cull_back, specular_disabled;

#include "res://visual/pixel_art/shaders/pixel_toon_light.gdshaderinc"
#include "res://visual/camera_occlusion.gdshaderinc"

uniform vec4 albedo_color : source_color = vec4(0.72, 0.72, 0.72, 1.0);
uniform sampler2D albedo_texture : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec4 emission_color : source_color = vec4(1.0);
uniform float emission_energy : hint_range(0.0, 4.0, 0.01) = 0.0;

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

	ALBEDO = albedo_color.rgb * texture(albedo_texture, UV).rgb;
	EMISSION = emission_color.rgb * emission_energy;
	ROUGHNESS = 1.0;
}

// Follaje del sandbox. Es el StandardMaterial3D que ya tenian los arboles, reescrito como shader
// por UNA sola razon: poder incluir `camera_occlusion.gdshaderinc` y que el arbol se agujeree
// cuando se mete entre la camara y el jugador. Un StandardMaterial3D no puede hacerlo — el recorte
// es por pixel y necesita codigo de fragmento (ver la nota de visual/camera_occlusion_fade.gd).
//
// A PROPOSITO no define `light()` ni incluye pixel_toon_light.gdshaderinc: sin eso Godot usa su
// iluminacion normal, que es exactamente lo que hacia el StandardMaterial3D. El look de los
// arboles queda IDENTICO; lo unico que se suma es el agujero. Pasarlos al toon pixelado es otra
// decision y va aparte.
//
// Los tres modos replican el material viejo tal cual:
//   cull_disabled        <- cull_mode = 2
//   alpha scissor 0.5    <- transparency = 2 + alpha_scissor_threshold = 0.5
//   filter_nearest       <- texture_filter = 0
shader_type spatial;
render_mode cull_disabled;

#include "res://visual/camera_occlusion.gdshaderinc"
#include "res://visual/pixel_art/shaders/clouds.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_nearest, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float alpha_scissor : hint_range(0.0, 1.0, 0.01) = 0.5;
// Tamano de la celda del dither del borde del agujero, en pixeles del render target. Mismo nombre
// y mismo default que en pixel_toon_light.gdshaderinc para que el borde trame igual que el resto.
uniform float light_dither_pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;
// Sombra de nubes. Aca se multiplica sobre el ALBEDO y no dentro de un light() como hace el piso,
// porque este shader A PROPOSITO no define light() -- usa la iluminacion normal de Godot para que
// los arboles se vean igual que con el StandardMaterial3D que tenian. Sobre el albedo la nube
// tambien oscurece el ambiente, no solo el sol, asi que a igual valor se lee un poco mas fuerte
// que en el piso; es el precio de no tocarles el modelo de luz.
uniform float cloud_shadow_strength : hint_range(0.0, 1.0, 0.05) = 0.0;

varying vec3 v_world;

// Copia literal de pixel_toon_bayer(). Se duplica en vez de incluir pixel_toon_light.gdshaderinc
// porque ese archivo trae su propio `light()` toon, y meterlo aca cambiaria como se ven los
// arboles. La matriz es 0 8 2 10 / 12 4 14 6 / 3 11 1 9 / 15 7 13 5, normalizada a (v + 0.5) / 16.
float tree_bayer(vec2 fragcoord, float pixel_size) {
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
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Primero el agujero: si este pixel tapa al jugador no existe, y no hay por que texturarlo.
	if (camera_occlusion_cut(v_world, CAMERA_POSITION_WORLD,
			tree_bayer(FRAGCOORD.xy, light_dither_pixel_size))) {
		discard;
	}
	vec4 tex = texture(albedo_texture, UV);
	// Alpha scissor: el recorte del follaje. Sin esto las hojas salen como cuadrados opacos.
	if (tex.a < alpha_scissor) {
		discard;
	}
	// Guarda por uniform: sin ella los dos fetches de textura de get_cloud_noise() se pagan en cada
	// fragmento aunque la nube este en 0. La condicion es igual para todos, asi que no diverge.
	float cloud = 1.0;
	if (cloud_shadow_strength > 0.0) {
		cloud = mix(1.0, get_cloud_noise(v_world), cloud_shadow_strength);
	}
	ALBEDO = tex.rgb * albedo_color.rgb * cloud;
	ROUGHNESS = 1.0;
	SPECULAR = 0.5;
}

shader_type fog;

#include "res://visual/pixel_art/shaders/clouds.gdshaderinc"

uniform float fog_density : hint_range(0.0, 0.2, 0.001) = 0.012;
uniform vec4 fog_albedo : source_color = vec4(1.0);
uniform float cloud_cut : hint_range(0.0, 1.0, 0.05) = 1.0;

void fog() {
	float cloud_light = 1.0;
	if (light_direction.y > 0.001 && WORLD_POSITION.y < cloud_world_y) {
		cloud_light = get_cloud_noise(WORLD_POSITION);
	}
	DENSITY = fog_density;
	// Conserva la densidad del aire y reduce la luz dispersada bajo las nubes.
	ALBEDO = fog_albedo.rgb * mix(1.0, cloud_light, cloud_cut);
}

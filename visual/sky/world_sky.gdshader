shader_type sky;

// Cielo procedural (nubes + sol + estrellas) adaptado de una referencia externa que blendeaba
// dia/noche/atardecer con LIGHT0_DIRECTION. Este proyecto no tiene ciclo horario: el eje de
// blend es VIVO/MUERTO, igual que visual/water_toon.gdshader. El shader mezcla solo leyendo el
// global `world_blend` (lo publica visual/world_visual.gd) — no necesita pasar por GDScript.
//
// La camara es isometrica y mira HACIA ABAJO (pitch 30 hacia el suelo): del domo del cielo solo
// se ve, casi siempre, el hemisferio inferior (`*_ground_*`). El hemisferio superior (`*_sky_*`,
// nubes, sol) recien aparece en la franja de arriba de pantalla si el FOV asoma por encima del
// horizonte. Las nubes usan una interseccion de plano que solo tiene sentido mirando hacia
// arriba (EYEDIR.y > 0); por eso quedan gateadas ahi, igual que en la referencia original. Las
// estrellas SI se ven siempre (no dependen de esa interseccion), asi que curan el mundo muerto
// tambien en la mitad de abajo, que es la que de verdad se lee en juego.

// La PALETA (los pares living_*/dead_* de cielo y nubes, mas star_color) no se edita ni aca ni en
// world_sky_material.tres: la escribe visual/world_visual.gd al abrir la escena, sacandola de
// data/world_visual_tuning.tres — fuente unica de toda la atmosfera del proyecto, compartida con
// el mar. Los valores declarados abajo son solo el fallback para escenas sin nodo WorldVisual.
// El material conserva lo que NO es paleta: tiling, viento, densidad y forma de las nubes, y el
// disco del sol (que no vira con el mundo, ver abajo).

group_uniforms Cielo;
uniform vec4 living_sky_top : source_color = vec4(0.6901961, 0.8862745, 0.6627451, 1.0);
uniform vec4 living_sky_horizon : source_color = vec4(0.49019608, 0.7254902, 0.6392157, 1.0);
uniform vec4 living_ground_horizon : source_color = vec4(0.36232445, 0.6742426, 0.6688794, 1.0);
uniform vec4 living_ground_bottom : source_color = vec4(0.18042406, 0.32317886, 0.34568167, 1.0);
uniform float horizon_exponent : hint_range(0.1, 8.0, 0.1) = 2.0;

group_uniforms CieloMundoMuerto;
// La MISMA paleta de arriba, pero del otro lado. Ver visual/water_toon.gdshader: mismo patron,
// mismo global, misma razon (que cielo y agua viren juntos y parejo con el world switch).
uniform vec4 dead_sky_top : source_color = vec4(0.7294118, 0.06666667, 0.42745098, 1.0);
uniform vec4 dead_sky_horizon : source_color = vec4(0.38431373, 0.17254902, 0.3882353, 1.0);
uniform vec4 dead_ground_horizon : source_color = vec4(0.43604323, 0.15938717, 0.28782684, 1.0);
uniform vec4 dead_ground_bottom : source_color = vec4(0.085299306, 0.015680945, 0.017286422, 1.0);
// 0 = mundo vivo, 1 = mundo muerto. Global del proyecto (project.godot > shader_globals): sin
// WorldVisual en la escena queda en 0 y el cielo se dibuja siempre con la paleta viva.
global uniform float world_blend;

group_uniforms Nubes;
uniform sampler2D cloud_tex_01 : hint_default_black, filter_linear, repeat_enable;
uniform sampler2D cloud_tex_02 : hint_default_black, filter_linear, repeat_enable;
uniform vec4 cloud_color_living : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 cloud_color_dead : source_color = vec4(0.35, 0.18, 0.42, 1.0);
uniform vec2 cloud_tiling = vec2(1.0);
uniform vec2 wind_speed = vec2(0.5);
uniform float cloud_density : hint_range(0.0, 5.0, 0.1) = 0.7;
uniform float cloud_depth = 2.0;
uniform float cloud_shape_exponent = 2.0;
uniform float cloud_occlude_exponent = 1.0;

group_uniforms Estrellas;
uniform sampler2D night_noise_01 : hint_default_black, filter_linear, repeat_enable;
uniform sampler2D night_noise_02 : hint_default_black, filter_linear, repeat_enable;
uniform vec4 star_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

group_uniforms Sol;
uniform float sun_scale = 0.05;
uniform float sun_strength = 15.0;
uniform vec4 sun_color : source_color = vec4(1.0, 0.9, 0.0, 1.0);

float get_cloud_height(sampler2D tex, vec2 uv) {
	float height = texture(tex, uv).r;
	height = clamp((height - (1.0 - cloud_density)) / max(cloud_density, 0.0001), 0.0, 1.0);
	return pow(height, cloud_shape_exponent);
}

void sky() {
	float blend = clamp(world_blend, 0.0, 1.0);

	vec3 sky_top = mix(living_sky_top.rgb, dead_sky_top.rgb, blend);
	vec3 sky_horizon = mix(living_sky_horizon.rgb, dead_sky_horizon.rgb, blend);
	vec3 ground_horizon = mix(living_ground_horizon.rgb, dead_ground_horizon.rgb, blend);
	vec3 ground_bottom = mix(living_ground_bottom.rgb, dead_ground_bottom.rgb, blend);
	vec3 cloud_color = mix(cloud_color_living.rgb, cloud_color_dead.rgb, blend);

	// --- Nubes: interseccion contra un plano arriba de la camara, dos capas con parallax ---
	// (tecnica de la referencia, sin cambios). Solo existe mirando hacia arriba.
	float cloud_value = 0.0;
	if (EYEDIR.y > 0.0) {
		float t = 1.0 / EYEDIR.y;
		vec3 wind = vec3(wind_speed.x, 0.0, wind_speed.y) * TIME * 0.1;
		vec3 tiling = vec3(cloud_tiling.x, 1.0, cloud_tiling.y) * 0.2;
		vec3 cloud_pos1 = EYEDIR * t * tiling + wind;
		vec3 cloud_pos2 = EYEDIR * t * tiling + wind * 0.5;

		float height1 = get_cloud_height(cloud_tex_01, cloud_pos1.xz);
		float height2 = get_cloud_height(cloud_tex_02, cloud_pos2.xz);
		cloud_pos1 += EYEDIR * height1 * cloud_depth * 0.1;
		cloud_pos2 += EYEDIR * height2 * cloud_depth * 0.1;
		height1 = get_cloud_height(cloud_tex_01, cloud_pos1.xz);
		height2 = get_cloud_height(cloud_tex_02, cloud_pos2.xz);
		cloud_value = min(height1, height1 * height2);
		cloud_value *= smoothstep(0.0, 0.2, EYEDIR.y);
	}

	// --- Sol: disco + glow contra LIGHT0_DIRECTION, ocluido por las nubes ---
	float sun_distance = clamp(1.0 - distance(EYEDIR, LIGHT0_DIRECTION) - pow(cloud_value, cloud_occlude_exponent), 0.0, 1.0);
	float sun_disc = clamp(smoothstep(1.0 - sun_scale, 1.0, sun_distance), 0.0, 1.0);
	float sun_glow = clamp(pow(sun_distance, 4.0) * 0.07, 0.0, 1.0);
	vec3 sun = mix(vec3(0.0), sun_color.rgb * sun_strength, max(sun_disc, sun_glow));

	// --- Estrellas: no dependen de mirar hacia arriba, asi que se ven en la mitad de pantalla
	// que la camara si muestra. Escalan con `blend`: cero en el mundo vivo, llenas en el muerto.
	float stars = smoothstep(0.9, 0.95, texture(night_noise_01, EYEDIR.xz).r);
	float night_tint = texture(night_noise_02, EYEDIR.xz).r;
	stars = clamp(stars - cloud_value * 2.0, 0.0, 1.0) * blend + night_tint * 0.01 * blend;

	// --- Composicion: hemisferio superior (sky_top/horizon), inferior (ground_horizon/bottom) ---
	vec3 sky_col;
	if (EYEDIR.y >= 0.0) {
		sky_col = mix(sky_horizon, sky_top, pow(EYEDIR.y, horizon_exponent));
	} else {
		sky_col = mix(ground_horizon, ground_bottom, pow(-EYEDIR.y, horizon_exponent));
	}

	sky_col = mix(sky_col, cloud_color, pow(cloud_value, 0.8));
	sky_col += star_color.rgb * stars;
	if (EYEDIR.y > 0.0) {
		sky_col += sun * clamp(pow(EYEDIR.y + 1.0, 16.0), 0.0, 1.0);
	}

	COLOR = sky_col;
}

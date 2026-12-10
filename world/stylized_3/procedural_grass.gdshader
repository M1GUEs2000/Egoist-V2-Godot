// Mechones del campo original: misma textura y billboard, colocacion por ID en GPU y LOD real.
shader_type spatial;
render_mode cull_disabled, skip_vertex_transform;

#include "res://world/stylized_2/combinacion_v2/zonas.gdshaderinc"
#include "res://visual/terrain_grass/terrain_surface.gdshaderinc"
#include "res://visual/terrain_grass/controls_light.gdshaderinc"

group_uniforms Shape;
// La silueta original del usuario; no se sustituye por hojas geometricas individuales.
uniform sampler2D grass_alpha : source_color, repeat_disable;
uniform float alpha_threshold : hint_range(0.05, 0.95, 0.01) = 0.35;
uniform float alpha_uv_scale : hint_range(0.25, 3.0, 0.01) = 1.74;
uniform vec2 alpha_uv_offset = vec2(0.0, -0.03);
uniform float grass_bend_amount = 1.0;
uniform float mask_dither_width = 0.0;
uniform bool billboard = true;
uniform float root_darkness = 0.0;
uniform vec4 tip_color : source_color = vec4(1.0);
uniform float random_variation = 0.0;
uniform sampler2D flower_mask : source_color, filter_nearest_mipmap, repeat_disable;
uniform float flower_threshold = 1.0;
uniform float flower_patch_size = 6.0;
uniform vec4 flower_color : source_color = vec4(0.95, 0.95, 0.92, 1.0);
uniform vec4 dead_flower_color : source_color = vec4(0.78, 0.10, 0.16, 1.0);

group_uniforms Wind;
uniform float wind_scale = 0.025;
uniform float wind_speed = 0.075;
uniform float wind_strength = 0.4;
uniform vec3 wind_direction = vec3(0.0, 0.0, 1.0);
uniform sampler2D wind_noise : filter_linear_mipmap;
uniform bool wind_quantised = false;
uniform float wind_framerate = 12.0;

group_uniforms PlayerDisplacement;
// El sembrador actualiza la posicion una vez por frame para todo el campo.
uniform vec3 player_position = vec3(100000.0);
// Radio del circulo que abre el jugador, en metros.
uniform float player_radius : hint_range(0.5, 10.0) = 1.4;
// Que tan rapido cae el empuje hacia el borde del circulo. Alto = solo se mueve lo que pisa.
uniform float player_falloff_power : hint_range(0.5, 6.0) = 2.0;
// Cuantos metros se aparta la punta de la mata en el centro del circulo. 0 apaga el empuje.
uniform float player_strength : hint_range(0.0, 2.0) = 0.65;

group_uniforms PuntasPintado;
uniform float tip_start : hint_range(0.0, 0.99, 0.01) = 0.64;
uniform float tip_brightness : hint_range(0.0, 1.0, 0.01) = 0.3;
uniform float tip_curve : hint_range(0.25, 4.0, 0.05) = 1.0;

group_uniforms PuntasBrillo;
uniform float tip_glow : hint_range(0.0, 2.0, 0.01) = 0.0;
uniform float tip_glow_start : hint_range(0.0, 0.99, 0.01) = 0.0;
uniform float tip_glow_threshold : hint_range(0.0, 1.0, 0.01) = 0.6;
//   0 - Bayer 8x8 (64 niveles, el default)  1 - Bayer 4x4  2 - Bayer 2x2  3 - Ruido estable
uniform int dither_pattern : hint_range(0, 3) = 0;
uniform float dither_pixel_size : hint_range(1.0, 8.0, 1.0) = 1.0;

group_uniforms Lejania;
// Compatibilidad con el panel del campo: ahora son probabilidades por hoja, no alfa por pixel.
// En escena 3 valen 1; la reduccion de trabajo real la hacen los tres buffers LOD.
uniform float near_visibility : hint_range(0.0, 1.0, 0.01) = 1.0;
uniform float far_visibility : hint_range(0.0, 1.0, 0.01) = 1.0;
uniform float fade_start = 18.0;
uniform float fade_end = 70.0;

group_uniforms Light;
uniform float outline_mask = 1.0;

varying flat vec3 blade_base;
varying flat vec3 blade_tip;
varying float blade_height;
varying flat vec3 tuft_world;
varying flat float is_flower;

float tip_ramp(float height, float start, float curve) {
	float t = smoothstep(start, 1.0, height);
	return pow(clamp(t, 0.0, 1.0), max(curve, 0.01));
}

float v2_bayer2(vec2 cell) {
	float x = mod(cell.x, 2.0);
	float y = mod(cell.y, 2.0);
	float threshold = y < 1.0 ? (x < 1.0 ? 0.0 : 2.0) : (x < 1.0 ? 3.0 : 1.0);
	return (threshold + 0.5) / 4.0;
}

float v2_bayer4(vec2 cell) {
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

float v2_bayer8(vec2 cell) {
	float inner = v2_bayer4(cell) * 16.0 - 0.5;
	float outer = v2_bayer2(floor(cell / 4.0)) * 4.0 - 0.5;
	return (inner * 4.0 + outer + 0.5) / 64.0;
}

float v2_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float v2_dither(vec2 fragcoord, float pixel_size) {
	vec2 cell = floor(fragcoord / max(pixel_size, 1.0));
	if (dither_pattern == 1) { return v2_bayer4(cell); }
	if (dither_pattern == 2) { return v2_bayer2(cell); }
	if (dither_pattern == 3) { return v2_hash(cell); }
	return v2_bayer8(cell);
}

group_uniforms GeneracionGPU;
// Por sector; ninguna posicion/rotacion/altura individual viene de la CPU.
instance uniform vec3 sector_origin = vec3(0.0);
instance uniform vec3 mask_tile = vec3(0.0, 0.0, 1.0);
// 1 = la raiz es el origen de cada instancia del MultiMesh (SplatSurface la siembra sobre una malla
// cualquiera, no sobre Terrain3D). Tamaño, giro, viento, paleta y LOD siguen saliendo de aca.
instance uniform float placed_tufts = 0.0;
// lod_counts propio del sector colocado: cada sector tiene su cantidad de mechones.
instance uniform vec2 placed_lod_counts = vec2(0.0);
uniform sampler2D field_mask : filter_nearest, repeat_disable;
uniform int field_seed = 1;
uniform vec2 blade_dimensions = vec2(0.9, 0.9);
uniform float blade_variation = 0.25;
uniform float blade_lean = 0.0;
uniform float edge_width = 0.45;
uniform float max_width = 2.5;
uniform float distant_width = 1.3;
uniform vec2 lod_distances = vec2(28.0, 48.0);
uniform vec2 lod_counts = vec2(267.0, 133.0);
uniform float lod_transition = 8.0;
uniform float sector_fade = 30.0;
uniform float bob_strength = 0.04;
uniform float bob_speed = 2.0;
uniform float gust_power = 1.7;

uint blade_hash(uint n) {
    n = (n ^ (n >> 16u)) * 2146121005u;
    n = (n ^ (n >> 15u)) * 2221713035u;
    return n ^ (n >> 16u);
}
float blade_random(uint n) {
    return float(blade_hash(n) & 16777215u) / 16777216.0;
}

// El color depende del ORIGEN: se calcula en vertex, no por cada pixel cubierto.
void blade_colors(vec2 origin, out vec3 base, out vec3 tip) {
    float n2 = textureLod(albedo2_noise, origin / max(albedo2_patch_size, 0.01), 0.0).r;
    float n3 = textureLod(albedo3_noise, origin / max(albedo3_patch_size, 0.01), 0.0).r;
    vec3 dark = albedo1_dark.rgb;
    vec3 dead_base = dead_albedo1.rgb;
    vec3 dead_dark = dead_albedo1_dark.rgb;
    vec3 dead_tip = dead_albedo1_tip.rgb;
    base = albedo1.rgb;
    tip = albedo1_tip.rgb;
    if (n2 > albedo2_threshold) {
        base = albedo2.rgb; dark = albedo2_dark.rgb; tip = albedo2_tip.rgb;
        dead_base = dead_albedo2.rgb; dead_dark = dead_albedo2_dark.rgb; dead_tip = dead_albedo2_tip.rgb;
    }
    if (n3 > albedo3_threshold) {
        base = albedo3.rgb; dark = albedo3_dark.rgb; tip = albedo3_tip.rgb;
        dead_base = dead_albedo3.rgb; dead_dark = dead_albedo3_dark.rgb; dead_tip = dead_albedo3_tip.rgb;
    }
    float blend = zone_world_blend(origin);
    base = mix(base, dead_base, blend);
    dark = mix(dark, dead_dark, blend);
    tip = mix(tip, dead_tip, blend);
    float shade = textureLod(shade_noise, origin * shade_scale, 0.0).r;
    shade = ceil(mix(shade_floor, 1.0, clamp(shade, 0.0, 1.0)) * shade_steps) / max(shade_steps, 1.0);
    base = mix(base, mix(dark, base, shade), shade_amount);
}

void vertex() {
    vec3 source_vertex = VERTEX;
    uvec2 cell = uvec2(ivec2(round(sector_origin.xz / 8.0)));
    uint key = blade_hash(cell.x ^ blade_hash(cell.y) ^ uint(field_seed)) + uint(INSTANCE_ID) * 747796405u;
    vec2 offset = vec2(blade_random(key), blade_random(key + 1u));
    bool placed = placed_tufts > 0.5;
    vec3 root = sector_origin + vec3(offset.x * 8.0 - 4.0, 0.0, offset.y * 8.0 - 4.0);
    vec2 id_lod_counts = lod_counts;
    float terrain_allowed = 1.0;
    vec2 coverage = vec2(1.0);
    if (placed) {
        root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
        id_lod_counts = placed_lod_counts;
    } else {
        if (terrain_enabled) {
            vec2 surface = grass_terrain_surface(root.xz);
            root.y = surface.x;
            terrain_allowed = surface.y;
        }
        coverage = textureLod(field_mask, (mask_tile.xy + offset) / max(mask_tile.z, 1.0), 0.0).rg;
    }
    float t = terrain_enabled ? source_vertex.y : 1.0 - UV.y;
    blade_height = t;
    tuft_world = root;
    is_flower = 0.0;
    vec3 root_view = (VIEW_MATRIX * vec4(root, 1.0)).xyz;
    float tuft_distance = length(root_view);

    // Desaparecen los IDs altos ANTES de cambiar el buffer de LOD. Los IDs que quedan
    // conservan posicion, altura y fase: no se rebaraja el campo en cada anillo.
    float survival = 1.0;
    if (float(INSTANCE_ID) >= id_lod_counts.x) {
        survival *= 1.0 - smoothstep(lod_distances.x - lod_transition, lod_distances.x, tuft_distance);
    } else if (float(INSTANCE_ID) >= id_lod_counts.y) {
        survival *= 1.0 - smoothstep(lod_distances.y - lod_transition, lod_distances.y, tuft_distance);
    }
    float end_distance = max(fade_end, 0.1);
    survival *= 1.0 - smoothstep(max(0.0, end_distance - max(sector_fade, 0.1)), end_distance, tuft_distance);
    float visible_density = mix(near_visibility, far_visibility, clamp((tuft_distance - fade_start) / max(fade_end - fade_start, 0.001), 0.0, 1.0));
    survival *= step(blade_random(key + 6u), visible_density);
    bool alive = blade_random(key + 2u) < coverage.r && survival > 0.001 && terrain_allowed > 0.5;

    // Frustum grueso por sector en el motor; rechazo conservador por hoja aqui ANTES
    // de viento y paleta. No es compactacion compute: los vertices enviados aun se ejecutan.
    float radius = blade_dimensions.y * (1.0 + blade_variation) * (1.0 + blade_lean)
        + abs(wind_strength) + abs(player_strength) + bob_strength
        + blade_dimensions.x * max_width * distant_width * (1.0 + blade_variation);
    vec4 clip_root = PROJECTION_MATRIX * vec4(root_view, 1.0);
    alive = alive && root_view.z < radius
        && abs(clip_root.x) < clip_root.w + radius * abs(PROJECTION_MATRIX[0][0])
        && abs(clip_root.y) < clip_root.w + radius * abs(PROJECTION_MATRIX[1][1]);
    blade_base = vec3(0.0);
    blade_tip = vec3(0.0);
    VERTEX = root_view;
    if (alive) {
        float variation = mix(1.0 - blade_variation, 1.0 + blade_variation, blade_random(key + 3u));
        float height = max(blade_dimensions.y, 0.01) * variation * coverage.g * survival;
        float angle = blade_random(key + 4u) * 6.28318530718;
        // El billboard cilindrico conserva exactamente el lenguaje visual de las tarjetas.
        vec3 camera_back = MAIN_CAM_INV_VIEW_MATRIX[2].xyz;
        vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), camera_back));
        if (!billboard) {
            side = vec3(cos(angle), 0.0, sin(angle));
        }
        vec3 forward = vec3(-sin(angle), 0.0, cos(angle));
        vec2 wind_dir = wind_direction.xz / max(length(wind_direction.xz), 0.001);
        float clock = TIME;
        if (wind_quantised) {
            float rate = max(wind_framerate, 1.0);
            clock = floor(TIME * rate + blade_random(key + 9u)) / rate;
        }
        vec2 wind_uv = root.xz * wind_scale - clock * wind_speed * wind_dir;
        float gust = pow(clamp(textureLod(wind_noise, wind_uv, 2.0).r, 0.0, 1.0), gust_power);
        float phase = blade_random(key + 5u) * 6.28318530718;
        float bob = sin(clock * bob_speed + phase) * bob_strength;
        vec3 bend = forward * (height * blade_lean);
        bend += vec3(wind_dir.x, 0.0, wind_dir.y) * (gust * wind_strength * grass_bend_amount + bob) * survival;
        vec2 away = root.xz - player_position.xz;
        float distance_to_player = length(away);
        float influence = pow(clamp(1.0 - distance_to_player / max(player_radius, 0.01), 0.0, 1.0), player_falloff_power);
        influence *= 1.0 - smoothstep(0.6, 1.8, abs(player_position.y - root.y));
        bend += vec3(away.x, 0.0, away.y) / max(distance_to_player, 0.001) * player_strength * influence * survival;

        // Anti-canto tras doblarse: solo recupera ancho si la superficie de la tarjeta
        // queda rasante. Vista normal = ancho original, sin reemplazar la silueta pintada.
        vec3 tangent = vec3(0.0, height, 0.0) + 2.0 * bend * t;
        vec3 surface_normal = normalize(cross(side, tangent) + vec3(0.000001));
        vec3 to_camera = normalize(MAIN_CAM_INV_VIEW_MATRIX[3].xyz - root);
        float facing = abs(dot(surface_normal, to_camera));
        float widen = clamp(edge_width / max(facing, 0.001), 1.0, max_width);
        // El mechon tridimensional ya cubre varios angulos: conservar sus proporciones.
        if (terrain_enabled) {
            widen = 1.0;
        }
        float distant = smoothstep(lod_distances.x, lod_distances.y, tuft_distance);
        float width = blade_dimensions.x * variation * widen * mix(1.0, distant_width, distant) * survival;
        vec3 world = root + vec3(0.0, height * t, 0.0) + bend * t * t;
        world.y -= min(length(bend) * 0.25, height * 0.45) * t * t;
        // Ancho constante: el atlas original recorta las hojas, NO un triangulo procedural.
        if (terrain_enabled) {
            // Geometria de Blender, centrada en la raiz y normalizada a un metro de alto.
            // Girar todo el mechon mantiene las tres tarjetas y sus dobleces relativos.
            vec3 depth = cross(side, vec3(0.0, 1.0, 0.0));
            world += (side * source_vertex.x + depth * source_vertex.z) * width;
        } else {
            world += side * (UV.x - 0.5) * width;
        }
        VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
        blade_colors(root.xz, blade_base, blade_tip);
        if (blade_random(key + 10u) < random_variation) {
            blade_base *= mix(0.85, 1.15, blade_random(key + 11u));
        }
        if (flower_threshold < 1.0) {
            is_flower = step(flower_threshold, textureLod(albedo2_noise, root.xz / max(flower_patch_size, 0.1), 0.0).r);
        }
    }
    POSITION = alive ? PROJECTION_MATRIX * vec4(VERTEX, 1.0) : vec4(2.0, 2.0, 2.0, 1.0);
}

void fragment() {
    // Mismo atlas, UV, umbral y acabado de cesped_campo.gdshader. Alpha scissor,
    // sin alpha blend ni FADE_SELF: las tarjetas se ordenan por profundidad.
    vec2 alpha_uv = (UV - 0.5) / max(alpha_uv_scale, 0.01) + 0.5 + alpha_uv_offset;
    ALPHA = texture(grass_alpha, alpha_uv).r;
    if (is_flower > 0.5) {
        ALPHA = texture(flower_mask, vec2(UV.x, (3.0 + UV.y) / 4.0)).a;
    }
    ALPHA_SCISSOR_THRESHOLD = clamp(alpha_threshold + (v2_dither(FRAGCOORD.xy, dither_pixel_size) - 0.5) * mask_dither_width, 0.01, 0.99);
    ALBEDO = mix(blade_base, blade_tip * tip_color.rgb, tip_brightness * tip_ramp(blade_height, tip_start, tip_curve));
    ALBEDO *= mix(1.0 - root_darkness, 1.0, blade_height);
    if (is_flower > 0.5) {
        ALBEDO = mix(flower_color.rgb, dead_flower_color.rgb, zone_world_blend(tuft_world.xz));
    }
    NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
    SPECULAR = 0.0;
    ROUGHNESS = outline_mask;
    // LIGHT_VERTEX conserva VERTEX (superficie visible). La raiz puede estar bajo el
    // terreno: usarla aqui hace que el suelo proyecte sombra falsa sobre todo el mechon.
}

void light(){
	float ndotl = controls_light_amount(dot(NORMAL, LIGHT), tuft_world, LIGHT_IS_DIRECTIONAL, FRAGCOORD.xy);
	vec3 color = mix(vec3(dot(LIGHT_COLOR, vec3(0.2126, 0.7152, 0.0722))), LIGHT_COLOR, light_color_amount);
	DIFFUSE_LIGHT += ndotl * (color / PI) * controls_attenuation(ATTENUATION, tuft_world, LIGHT_IS_DIRECTIONAL, INV_VIEW_MATRIX);

	if (tip_glow > 0.0) {
		float tip_mask = tip_ramp(blade_height, tip_glow_start, tip_curve);
		float lit = clamp((ndotl - tip_glow_threshold) / max(1.0 - tip_glow_threshold, 0.001), 0.0, 1.0);
		float spark = step(v2_dither(FRAGCOORD.xy, dither_pixel_size), lit * tip_mask);
		// ATTENUATION crudo y NO el calado, a proposito. `spark` se recorta con un dither en
		// FRAGCOORD, o sea un patron pegado a la PANTALLA; multiplicado por la sombra real se apaga
		// entero ahi y no se ve nunca. Alimentado con la atenuacion calada, el destello se enciende
		// dentro de las sombras y arrastra el patron con el: una trama de cuadraditos fija en
		// pantalla que se mueve con la camara en vez de quedarse en el suelo.
		DIFFUSE_LIGHT += (LIGHT_COLOR / PI) * spark * tip_glow * ATTENUATION;
	}
}

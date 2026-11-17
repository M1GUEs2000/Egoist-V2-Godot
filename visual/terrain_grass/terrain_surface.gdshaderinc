// Lectura de mapas de Terrain3D: mismo formato que extras/particle_example y minimum.gdshader.
// Las regiones ausentes y los holes se rechazan ANTES de acceder a sus capas de texturas.
group_uniforms TerrainSurface;
uniform bool terrain_enabled = false;
uniform float terrain_vertex_spacing = 1.0;
uniform int terrain_region_size = 256;
uniform int terrain_region_map[1024];
uniform highp sampler2DArray terrain_height_maps : repeat_disable;
uniform highp sampler2DArray terrain_control_maps : repeat_disable;
uniform float terrain_slope_cos = 0.422618;
uniform float terrain_root_offset = -0.025;
// Texturas pintadas en Terrain3D: el slot 0 es el cesped; cualquier otra textura lo saca.
// Peso de pintura (0 = solo slot 0, 1 = solo otra textura) a partir del cual no nace cesped.
uniform float terrain_paint_threshold : hint_range(0.0, 1.0, 0.01) = 0.35;

// Cuanto de este texel del control map es una textura que no es el cesped (slot 0).
// Formato Terrain3D: base id bits 27-31, overlay id 22-26, blend 14-21.
float grass_paint_weight(uint control) {
    uint base_id = (control >> 27u) & 31u;
    uint overlay_id = (control >> 22u) & 31u;
    float blend = float((control >> 14u) & 255u) / 255.0;
    return (base_id != 0u ? 1.0 - blend : 0.0) + (overlay_id != 0u ? blend : 0.0);
}

ivec3 grass_terrain_coord(ivec2 vertex) {
    ivec2 region = ivec2(floor(vec2(vertex) / float(terrain_region_size)));
    ivec2 map_position = region + ivec2(16);
    if (any(lessThan(map_position, ivec2(0))) || any(greaterThanEqual(map_position, ivec2(32)))) {
        return ivec3(0, 0, -1);
    }
    int layer = terrain_region_map[map_position.y * 32 + map_position.x] - 1;
    ivec2 pixel = vertex - region * terrain_region_size;
    return ivec3(pixel, layer);
}

// x = altura mundial, y = permitido. Interpolacion bilineal y pendiente desde el mismo heightmap.
vec2 grass_terrain_surface(vec2 world_xz) {
    vec2 uv = world_xz / max(terrain_vertex_spacing, 0.001);
    ivec2 vertex = ivec2(floor(uv));
    vec2 weight = fract(uv);
    ivec3 p00 = grass_terrain_coord(vertex);
    ivec3 p10 = grass_terrain_coord(vertex + ivec2(1, 0));
    ivec3 p01 = grass_terrain_coord(vertex + ivec2(0, 1));
    ivec3 p11 = grass_terrain_coord(vertex + ivec2(1, 1));
    if (min(min(p00.z, p10.z), min(p01.z, p11.z)) < 0) {
        return vec2(0.0);
    }
    uint c00 = floatBitsToUint(texelFetch(terrain_control_maps, p00, 0).r);
    uint c10 = floatBitsToUint(texelFetch(terrain_control_maps, p10, 0).r);
    uint c01 = floatBitsToUint(texelFetch(terrain_control_maps, p01, 0).r);
    uint c11 = floatBitsToUint(texelFetch(terrain_control_maps, p11, 0).r);
    if (((c00 | c10 | c01 | c11) & 4u) != 0u) {
        return vec2(0.0);
    }
    // Pintura interpolada como la altura: el borde del cesped sigue el trazo, no la grilla.
    float paint = mix(mix(grass_paint_weight(c00), grass_paint_weight(c10), weight.x),
        mix(grass_paint_weight(c01), grass_paint_weight(c11), weight.x), weight.y);
    if (paint > terrain_paint_threshold) {
        return vec2(0.0);
    }
    float h00 = texelFetch(terrain_height_maps, p00, 0).r;
    float h10 = texelFetch(terrain_height_maps, p10, 0).r;
    float h01 = texelFetch(terrain_height_maps, p01, 0).r;
    float h11 = texelFetch(terrain_height_maps, p11, 0).r;
    float height = mix(mix(h00, h10, weight.x), mix(h01, h11, weight.x), weight.y);
    vec2 gradient = vec2(mix(h10 - h00, h11 - h01, weight.y), mix(h01 - h00, h11 - h10, weight.x))
        / max(terrain_vertex_spacing, 0.001);
    float normal_y = inversesqrt(1.0 + dot(gradient, gradient));
    return vec2(height + terrain_root_offset, step(terrain_slope_cos, normal_y));
}

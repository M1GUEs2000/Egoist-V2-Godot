// Copyright © 2023-2026 Cory Petkovsek, Roope Palmroos, and Contributors.
// This shader is the minimum needed to allow the terrain to function, without any texturing.

shader_type spatial;
render_mode blend_mix,depth_draw_opaque,cull_back,diffuse_burley,specular_schlick_ggx,skip_vertex_transform;

// Defined Constants
#define SKIP_PASS 0
#define VERTEX_PASS 1
#define FRAGMENT_PASS 2

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
    #define fma(a, b, c) ((a) * (b) + (c))
    #define dFdxCoarse(a) dFdx(a)
    #define dFdyCoarse(a) dFdy(a)
#endif

// Private uniforms
// Commented uniforms aren't needed for this shader, but are available for your own needs.
uniform vec3 _camera_pos = vec3(0.f);
uniform float _mesh_size = 48.f;
uniform uint _background_mode = 1u; // NONE = 0, FLAT = 1, NOISE = 2
uniform uint _mouse_layer = 0x80000000u; // Layer 32
uniform float _vertex_spacing = 1.0;
uniform float _vertex_density = 1.0; // = 1/_vertex_spacing
uniform float _region_size = 1024.0;
uniform float _region_texel_size = 0.0009765625; // = 1/1024
uniform int _region_map_size = 32;
uniform int _region_map[1024];
//uniform vec2 _region_locations[1024];
uniform float _texture_uv_scale_array[32];
//uniform float _texture_detile_array[32];
uniform vec4 _texture_color_array[32];
uniform highp sampler2DArray _height_maps : repeat_disable;
uniform highp sampler2DArray _control_maps : repeat_disable;
//uniform highp sampler2DArray _color_maps : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// Texturas de la lista de Terrain3D. Slot 0 = cesped (se ve el suelo de zonas); 1+ = se ven tal cual.
uniform highp sampler2DArray _texture_array_albedo : source_color, filter_nearest_mipmap, repeat_enable;
//uniform highp sampler2DArray _texture_array_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

// Colores y distribucion compartidos con el cesped: misma posicion mundial y mismo barrido.
#include "res://world/stylized_2/combinacion_v2/zonas.gdshaderinc"
#include "res://visual/terrain_grass/controls_light.gdshaderinc"

// Public Uniforms
uniform bool flat_terrain_normals = false;

// Roca en paredes: donde la pendiente real del heightmap pasa de cierto angulo, el suelo deja el
// color de zonas y muestra la textura de roca proyectada desde el mundo (sin estirarse en lo vertical).
// La franja se mide en normal.y como en Superficies Splat: 1 = piso plano, 0 = pared vertical.
group_uniforms Roca;
/** Textura de roca. Sin asignar = blanco (solo se ve el tinte). */
uniform sampler2D rock_texture : source_color, filter_nearest_mipmap, repeat_enable, hint_default_white;
/** Normal map de la roca (OpenGL). Sin asignar = plano. */
uniform sampler2D rock_normal_texture : hint_normal, filter_nearest_mipmap, repeat_enable;
/** Fuerza del relieve del normal map de la roca. */
uniform float rock_normal_strength : hint_range(0.0, 3.0, 0.05) = 1.0;
/** Metros que ocupa una repeticion de la textura. */
uniform float rock_tile_meters : hint_range(0.25, 32.0, 0.05) = 4.0;
/** normal.y por debajo de la cual ya es roca entera (0.88 ~ 28 grados). */
uniform float rock_slope_start : hint_range(0.0, 1.0, 0.01) = 0.88;
/** normal.y por encima de la cual ya es piso entero (0.96 ~ 16 grados). Entre ambos se mezcla. */
uniform float rock_slope_end : hint_range(0.0, 1.0, 0.01) = 0.96;
/** 0 = borde suave entre piso y roca; 1 = corte seco (mas pixel art). */
uniform float rock_edge_hardness : hint_range(0.0, 1.0, 0.01) = 0.6;
/** Dureza de la mezcla entre las tres proyecciones (mas alto = menos costura borrosa). */
uniform float rock_triplanar_sharpness : hint_range(1.0, 16.0, 0.5) = 6.0;
/** Tinte de la roca en el mundo vivo. */
uniform vec4 rock_tint : source_color = vec4(1.0);
/** Tinte de la roca en el mundo muerto (entra con el mismo barrido que las zonas). */
uniform vec4 rock_dead_tint : source_color = vec4(0.75, 0.65, 0.85, 1.0);
/** Cuanto usa la roca su normal real para la luz (0 = luz plana +Y como el cesped, 1 = la pared se sombrea). */
uniform float rock_real_normal : hint_range(0.0, 1.0, 0.01) = 1.0;

// Texturas pintadas con Terrain3D. El slot 0 de la lista es el cesped: ahi se ve el suelo de
// zonas y nace cesped. Cualquier otro slot se ve en el suelo y el cesped no nace (el umbral de
// eso es terrain_paint_threshold, en el material del cesped).
group_uniforms Pintura;
/** 0 = borde suave entre cesped y textura pintada; 1 = corte seco (mas pixel art). */
uniform float paint_edge_hardness : hint_range(0.0, 1.0, 0.01) = 0.7;
/** Peso de pintura donde cae el corte. Igualarlo a terrain_paint_threshold del cesped. */
uniform float paint_edge_center : hint_range(0.05, 0.95, 0.01) = 0.35;
/** Tinte de las texturas pintadas en el mundo muerto (entra con el barrido de zonas). */
uniform vec4 paint_dead_tint : source_color = vec4(0.75, 0.65, 0.85, 1.0);
group_uniforms;

// Varyings & Types
// Some are required for editor functions
varying float v_vertex_xz_dist;
varying vec3 v_vertex;
varying vec3 v_world_normal;

////////////////////////
// Vertex
////////////////////////

// Takes in world space XZ (UV) coordinates & search depth (only applicable for background mode none)
// Returns ivec3 with:
// XY: (0 to _region_size - 1) coordinates within a region
// Z: layer index used for texturearrays, -1 if not in a region
ivec3 get_index_coord(const vec2 uv, const int search) {
	vec2 r_uv = round(uv);
	vec2 o_uv = mod(r_uv,_region_size);
	ivec2 pos;
	int bounds, layer_index = -1;
	for (int i = -1; i < clamp(search, SKIP_PASS, FRAGMENT_PASS); i++) {
		if ((layer_index == -1 && _background_mode == 0u ) || i < 0) {
			r_uv -= i == -1 ? vec2(0.0) : vec2(float(o_uv.x <= o_uv.y), float(o_uv.y <= o_uv.x));
			pos = ivec2(floor((r_uv) * _region_texel_size)) + (_region_map_size / 2);
			bounds = int(uint(pos.x | pos.y) < uint(_region_map_size));
			layer_index = (_region_map[ pos.y * _region_map_size + pos.x ] * bounds - 1);
		}
	}
	return ivec3(ivec2(mod(r_uv,_region_size)), layer_index);
}

void vertex() {
	// Get vertex of flat plane in world coordinates and set world UV
	v_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	// Camera distance to vertex on flat plane
	v_vertex_xz_dist = length(v_vertex.xz - _camera_pos.xz);

	// Geomorph vertex, set end and start for linear height interpolate
	float scale = MODEL_MATRIX[0][0];
	float vertex_lerp = smoothstep(0.55, 0.95, (v_vertex_xz_dist / scale - _mesh_size - 4.0) / (_mesh_size - 2.0));
	vec2 v_fract = fract(VERTEX.xz * 0.5) * 2.0;
	// For LOD0 morph from a regular grid to an alternating grid to align with LOD1+
	vec2 shift = (scale < _vertex_spacing + 1e-6) ? // LOD0 or not
		// Shift from regular to symetric
		mix(v_fract, vec2(v_fract.x, -v_fract.y),
			round(fract(round(mod(v_vertex.z * _vertex_density, 4.0)) *
			round(mod(v_vertex.x * _vertex_density, 4.0)) * 0.25))
			) :
		// Symetric shift
		v_fract * round((fract(v_vertex.xz * 0.25 / scale) - 0.5) * 4.0);
	vec2 start_pos = v_vertex.xz * _vertex_density;
	vec2 end_pos = (v_vertex.xz - shift * scale) * _vertex_density;
	v_vertex.xz -= shift * scale * vertex_lerp;

	// UV coordinates in world space. Values are 0 to _region_size within regions
	UV = v_vertex.xz * _vertex_density;

	// UV coordinates in region space + texel offset. Values are 0 to 1 within regions
	UV2 = fma(UV, vec2(_region_texel_size), vec2(0.5 * _region_texel_size));

	// Discard vertices for Holes. 1 lookup
	ivec3 v_region = get_index_coord(start_pos, VERTEX_PASS);
	uint control = floatBitsToUint(texelFetch(_control_maps, v_region, 0)).r;
	bool hole = bool(control >>2u & 0x1u);

	// Show holes to all cameras except mouse camera (on exactly 1 layer)
	if ( !(CAMERA_VISIBLE_LAYERS == _mouse_layer) &&
			(hole || (_background_mode == 0u && v_region.z < 0))) {
		v_vertex.x = 0. / 0.;
	} else {
		// Interpolate Geomorph Start & End, set height. 2 Lookups.
		ivec3 uv_a = get_index_coord(start_pos, VERTEX_PASS);
		ivec3 uv_b = get_index_coord(end_pos, VERTEX_PASS);
		float h = mix(texelFetch(_height_maps, uv_a, 0).r, texelFetch(_height_maps, uv_b, 0).r, vertex_lerp);
		v_vertex.y = h;
	}

	// Normal real desde el heightmap (diferencias centrales). Solo decide la roca y su luz.
	v_world_normal = vec3(0.0, 1.0, 0.0);
	ivec3 n_c = get_index_coord(start_pos, VERTEX_PASS);
	if (n_c.z >= 0) {
		float h_c = texelFetch(_height_maps, n_c, 0).r;
		ivec3 n_l = get_index_coord(start_pos - vec2(1.0, 0.0), VERTEX_PASS);
		ivec3 n_r = get_index_coord(start_pos + vec2(1.0, 0.0), VERTEX_PASS);
		ivec3 n_d = get_index_coord(start_pos - vec2(0.0, 1.0), VERTEX_PASS);
		ivec3 n_u = get_index_coord(start_pos + vec2(0.0, 1.0), VERTEX_PASS);
		float h_l = n_l.z >= 0 ? texelFetch(_height_maps, n_l, 0).r : h_c;
		float h_r = n_r.z >= 0 ? texelFetch(_height_maps, n_r, 0).r : h_c;
		float h_d = n_d.z >= 0 ? texelFetch(_height_maps, n_d, 0).r : h_c;
		float h_u = n_u.z >= 0 ? texelFetch(_height_maps, n_u, 0).r : h_c;
		v_world_normal = normalize(vec3(h_l - h_r, 2.0 * _vertex_spacing, h_d - h_u));
	}

	// Convert model space to view space w/ skip_vertex_transform render mode
	VERTEX = (VIEW_MATRIX * vec4(v_vertex, 1.0)).xyz;
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	BINORMAL = normalize((MODELVIEW_MATRIX * vec4(BINORMAL, 0.0)).xyz);
	TANGENT = normalize((MODELVIEW_MATRIX * vec4(TANGENT, 0.0)).xyz);
}

////////////////////////
// Fragment
////////////////////////

vec3 rock_albedo(vec3 world_pos, vec3 n) {
    vec3 w = pow(abs(n), vec3(rock_triplanar_sharpness));
    w /= max(w.x + w.y + w.z, 0.0001);
    vec3 p = world_pos / max(rock_tile_meters, 0.001);
    // X y Z: U a lo largo de la pared, V = altura, para que la roca quede derecha.
    vec3 c = texture(rock_texture, vec2(p.z, -p.y)).rgb * w.x
        + texture(rock_texture, p.xz).rgb * w.y
        + texture(rock_texture, vec2(p.x, -p.y)).rgb * w.z;
    vec4 tint = mix(rock_tint, rock_dead_tint, zone_world_blend(world_pos.xz));
    return c * tint.rgb;
}

vec3 rock_normal(vec3 world_pos, vec3 n) {
    vec3 w = pow(abs(n), vec3(rock_triplanar_sharpness));
    w /= max(w.x + w.y + w.z, 0.0001);
    vec3 p = world_pos / max(rock_tile_meters, 0.001);
    vec3 tx = texture(rock_normal_texture, vec2(p.z, -p.y)).rgb * 2.0 - 1.0;
    vec3 ty = texture(rock_normal_texture, p.xz).rgb * 2.0 - 1.0;
    vec3 tz = texture(rock_normal_texture, vec2(p.x, -p.y)).rgb * 2.0 - 1.0;
    tx.xy *= rock_normal_strength;
    ty.xy *= rock_normal_strength;
    tz.xy *= rock_normal_strength;
    vec3 nx = vec3(abs(tx.z) * n.x, n.y + tx.y, n.z + tx.x);
    vec3 ny = vec3(n.x + ty.x, abs(ty.z) * n.y, n.z - ty.y);
    vec3 nz = vec3(n.x + tz.x, n.y + tz.y, abs(tz.z) * n.z);
    return normalize(nx * w.x + ny * w.y + nz * w.z);
}

vec3 paint_texture(uint id) {
    int i = int(id);
    vec2 tuv = v_vertex.xz * _vertex_density * _texture_uv_scale_array[i];
    return texture(_texture_array_albedo, vec3(tuv, float(i))).rgb * _texture_color_array[i].rgb;
}

// Un texel del control map: x = peso de pintura (no-cesped), yzw = su color ya pesado.
vec4 paint_texel(vec2 vertex) {
    ivec3 coord = get_index_coord(vertex, FRAGMENT_PASS);
    uint control = coord.z >= 0 ? floatBitsToUint(texelFetch(_control_maps, coord, 0).r) : 0u;
    uint base_id = (control >> 27u) & 31u;
    uint overlay_id = (control >> 22u) & 31u;
    float blend = float((control >> 14u) & 255u) / 255.0;
    float wb = base_id != 0u ? 1.0 - blend : 0.0;
    float wo = overlay_id != 0u ? blend : 0.0;
    // Sin rama: siempre las dos lecturas, para no romper las derivadas del mip.
    vec3 color = paint_texture(base_id) * wb + paint_texture(overlay_id) * wo;
    return vec4(wb + wo, color);
}

void fragment() {
    // NO BORRAR aunque parezca sin uso: el plugin de Terrain3D inyecta codigo de editor que lee `uv`.
    vec2 uv = UV;
    vec3 n = normalize(v_world_normal);
    float rock = 1.0 - smoothstep(rock_slope_start, max(rock_slope_end, rock_slope_start + 0.001), n.y);
    // Dureza: comprime la franja de mezcla hacia un corte en 0.5.
    float half_band = mix(0.5, 0.001, rock_edge_hardness);
    rock = smoothstep(0.5 - half_band, 0.5 + half_band, rock);

    vec3 ground = zone_albedo(v_vertex.xz);

    // Pintura: cuatro texels vecinos interpolados, igual que el cesped decide donde nacer.
    vec2 vtx = v_vertex.xz * _vertex_density;
    vec2 cell = floor(vtx);
    vec2 f = vtx - cell;
    vec4 paint = mix(mix(paint_texel(cell), paint_texel(cell + vec2(1.0, 0.0)), f.x),
        mix(paint_texel(cell + vec2(0.0, 1.0)), paint_texel(cell + vec2(1.0, 1.0)), f.x), f.y);
    vec3 painted = paint.yzw / max(paint.x, 0.0001);
    painted *= mix(vec3(1.0), paint_dead_tint.rgb, zone_world_blend(v_vertex.xz));
    float paint_band = mix(0.5, 0.001, paint_edge_hardness);
    float paint_k = smoothstep(paint_edge_center - paint_band, paint_edge_center + paint_band, paint.x);
    ground = mix(ground, painted, paint_k);
    // Sin rama: texture() dentro de un if por pixel rompe las derivadas del mip en el borde.
    ALBEDO = mix(ground, rock_albedo(v_vertex, n), rock);
    // El cesped usa +Y para unificar el look de las tarjetas: el piso comparte esa luz.
    // La roca suma el relieve de su normal map triplanar sobre su normal base (real o +Y).
    vec3 rock_detail = rock_normal(v_vertex, n) - n;
    vec3 rock_shaded_n = normalize(mix(vec3(0.0, 1.0, 0.0), n, rock_real_normal) + rock_detail);
    vec3 light_normal = normalize(mix(vec3(0.0, 1.0, 0.0), rock_shaded_n, rock));
    NORMAL = normalize((VIEW_MATRIX * vec4(light_normal, 0.0)).xyz);
    SPECULAR = 0.0;
    ROUGHNESS = 1.0;
}

void light() {
    float ndotl = controls_light_amount(dot(NORMAL, LIGHT), v_vertex, LIGHT_IS_DIRECTIONAL, FRAGCOORD.xy);
    vec3 color = mix(vec3(dot(LIGHT_COLOR, vec3(0.2126, 0.7152, 0.0722))), LIGHT_COLOR, light_color_amount);
    DIFFUSE_LIGHT += ndotl * (color / PI) * controls_attenuation(ATTENUATION, v_vertex, LIGHT_IS_DIRECTIONAL, INV_VIEW_MATRIX);
}

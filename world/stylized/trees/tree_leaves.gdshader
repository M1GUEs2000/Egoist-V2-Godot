shader_type spatial;
render_mode cull_disabled, unshaded;
#include "res://visual/camera_occlusion.gdshaderinc"
group_uniforms Texture;
uniform sampler2D foliage_texture : filter_linear_mipmap, repeat_enable;
uniform vec2 texture_scale = vec2(1.0);
uniform float alpha_threshold : hint_range(0.0, 1.0) = 0.35;
group_uniforms Color;
// Tint multiplies the grass palette in BOTH worlds; white preserves its colors.
uniform vec3 foliage_colour : source_color = vec3(1.0);
uniform float color_strength : hint_range(0.0, 2.0) = 0.85;
group_uniforms Fresnel;
uniform vec3 fresnel_colour : source_color = vec3(1.0);
uniform float fresnel_strength : hint_range(0.0, 1.0) = 0.28;
uniform float fresnel_power : hint_range(0.1, 5.0) = 1.5;
group_uniforms Billboard;
uniform float billboard_strength : hint_range(0.0, 1.0) = 1.0;
uniform vec2 vertex_offset_scale = vec2(1.0);
uniform bool flip_normal = false;
group_uniforms Wind;
uniform bool use_wind = true;
uniform float wind_strength : hint_range(0.0, 1.0) = 0.10;
uniform float wind_speed : hint_range(0.1, 5.0) = 1.0;
uniform vec3 wind_direction = vec3(0.965, 0.0, 0.665);
group_uniforms Canopy;
uniform float crown_height = 4.2;
// Removes complete sprays, with a stable per-card random value (no flicker).
uniform float foliage_density : hint_range(0.0, 1.0) = 1.0;
group_uniforms GrassPalette;
#include "tree_world.gdshaderinc"
group_uniforms;
varying vec3 v_world;
varying flat vec3 tree_origin;
varying float canopy_tone;
varying flat float spray_random;

void vertex() {
    // UV2 stores card dimensions; the original card lies in local XY.
    vec2 offset = vec2(UV.x - 0.5, 0.5 - UV.y) * UV2;
    vec3 center = VERTEX - vec3(offset, 0.0);
    offset *= vertex_offset_scale;
    vec3 world_center = (MODEL_MATRIX * vec4(center, 1.0)).xyz;
    vec3 right = MAIN_CAM_INV_VIEW_MATRIX[0].xyz * length(MODEL_MATRIX[0].xyz);
    vec3 up = MAIN_CAM_INV_VIEW_MATRIX[1].xyz * length(MODEL_MATRIX[1].xyz);
    float angle = (hash(center.xz + center.yy) - 0.5) * 2.8;
    vec2 rotated = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * offset;
    vec3 facing = world_center + right * rotated.x + up * rotated.y;
    vec3 original = (MODEL_MATRIX * vec4(center + vec3(offset, 0.0), 1.0)).xyz;
    vec3 world_vertex = mix(original, facing, billboard_strength);
    if (use_wind) {
        float phase = dot(world_center.xz, vec2(1.7, 0.9));
        float sway = sin(TIME * wind_speed + phase) + 0.35*sin(TIME*2.3+phase*1.8);
        world_vertex += wind_direction * sway * wind_strength * (0.35 + 0.65*(1.0-UV.y));
    }
    VERTEX = (inverse(MODEL_MATRIX) * vec4(world_vertex, 1.0)).xyz;
    NORMAL = normalize(center - vec3(0.0, crown_height, 0.0) + vec3(0.001, 0.2, 0.0));
    canopy_tone = (0.48 + 0.40 * clamp((center.y - crown_height + 2.0)/3.5, 0.0, 1.0))
        * (0.75 + 0.35 * hash(center.xy + center.zz));
    v_world = world_vertex;
    tree_origin = MODEL_MATRIX[3].xyz;
    spray_random = hash(center.xy + center.zz);
}

void fragment() {
    if (foliage_density <= 0.0 || spray_random >= foliage_density) discard;
    float coverage = texture(foliage_texture, UV * texture_scale).g;
    if (coverage < alpha_threshold) discard;
    if (camera_occlusion_cut(v_world, CAMERA_POSITION_WORLD, 0.5)) discard;
    float edge;
    float blend = world_sweep_blend(v_world, edge);
    vec3 palette = tree_palette(tree_origin, blend) * foliage_colour;
    // Orient the canopy normal toward the viewer before the optional inversion.
    NORMAL = faceforward(normalize(NORMAL), -normalize(VIEW), normalize(NORMAL));
    if (flip_normal) NORMAL = -NORMAL;
    float fresnel = pow(clamp(1.0 - dot(NORMAL, normalize(VIEW)), 0.0, 1.0), fresnel_power);
    vec3 highlight = mix(palette, vec3(1.0), 0.35) * fresnel_colour;
    ALBEDO = mix(palette * canopy_tone, highlight, fresnel*fresnel_strength) * color_strength
        * (0.65 + 0.35 * coverage);
    EMISSION = burn_color.rgb * (1.0-smoothstep(0.0, burn_edge, abs(edge))) * burn_heat;
    // Cutout stays in the opaque pass, avoiding sorting between overlapping leaf cards.
}

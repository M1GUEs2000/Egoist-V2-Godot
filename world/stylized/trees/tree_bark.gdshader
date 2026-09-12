shader_type spatial;
#include "res://visual/camera_occlusion.gdshaderinc"
#include "tree_world.gdshaderinc"
uniform vec4 bark_color : source_color = vec4(0.12, 0.075, 0.045, 1.0);
uniform vec4 dead_bark_color : source_color = vec4(0.085, 0.045, 0.11, 1.0);
varying vec3 v_world;
void vertex() { v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
    if (camera_occlusion_cut(v_world, CAMERA_POSITION_WORLD, 0.5)) discard;
    float edge;
    float blend = world_sweep_blend(v_world, edge);
    ALBEDO = mix(bark_color.rgb, dead_bark_color.rgb, blend);
    ROUGHNESS = 0.8;
    METALLIC = 0.0;
    EMISSION = burn_color.rgb * (1.0-smoothstep(0.0, burn_edge, abs(edge))) * burn_heat;
}

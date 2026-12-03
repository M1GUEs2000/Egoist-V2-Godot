// Luz compartida por el suelo y el cesped cuando los controla ControlsV2.
#include "res://visual/pixel_art/shaders/clouds.gdshaderinc"
#include "res://visual/arboles_hojas/sombra_falsa_arboles.gdshaderinc"
group_uniforms ControlsLighting;
uniform int light_model : hint_range(0, 1) = 1;
uniform float light_steps : hint_range(2.0, 8.0) = 4.0;
uniform float light_wrap : hint_range(0.0, 1.0) = 0.0;
uniform float light_color_amount : hint_range(0.0, 1.0) = 1.0;
uniform float cloud_shadow_strength : hint_range(0.0, 1.0) = 0.0;
uniform float toon_dither_width = 0.0;
uniform float light_dither_width = 0.0;
uniform bool point_light_dither = false;

// ATTENUATION con la sombra falsa de los arboles. min() y no producto: donde ya hay sombra real
// (cerca, o un sector lejano que todavia proyecta) no oscurece el doble.
float controls_attenuation(float attenuation, vec3 world_pos, bool directional, mat4 inv_view) {
    if (!directional) {
        return attenuation;
    }
    return min(attenuation, tree_fake_shadow(world_pos, inv_view[3].xyz));
}

float controls_light_amount(float ndotl, vec3 position, bool directional, vec2 pixel) {
    float amount = clamp((ndotl + light_wrap) / max(1.0 + light_wrap, 0.001), 0.0, 1.0);
    if (directional && cloud_shadow_strength > 0.0) {
        amount *= mix(1.0, get_cloud_noise(position), cloud_shadow_strength);
    }
    if (light_model == 0) {
        float jitter = fract(sin(dot(floor(pixel), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
        float width = directional ? toon_dither_width : (point_light_dither ? light_dither_width : 0.0);
        amount = clamp(floor(amount * light_steps + 0.5 + jitter * width) / max(light_steps, 1.0), 0.0, 1.0);
    }
    return amount;
}

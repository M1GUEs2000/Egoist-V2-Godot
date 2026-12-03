// Sombra falsa de los arboles: una mancha por copa pintada en un mapa visto desde arriba
// (lo hornea SombraFalsaArboles, visual/arboles_hojas/sombra_falsa_arboles.gd) y proyectada al
// suelo segun el sol, igual que la sombra de nubes. Cubre lejos, donde ArbolBosque ya apago las
// sombras reales (shadow_distance); cerca se desvanece y queda la sombra real.
//
// Requiere clouds.gdshaderinc incluido ANTES (usa su global `light_direction`). Las globales de
// aca tienen que estar en project.godot > [shader_globals].

global uniform sampler2D tree_shadow_map;   // R = cobertura de copa 0..1
global uniform vec4 tree_shadow_rect;       // xy = origen XZ del mapa (m), zw = tamano XZ (m)
global uniform float tree_shadow_height;    // altura media de la copa sobre la raiz del arbol (m)
global uniform float tree_shadow_strength;  // 0 = apagada
global uniform vec2 tree_shadow_fade;       // distancia a camara: x = empieza, y = entera

// Multiplicador de luz (1 = sin sombra) en world_pos.
float tree_fake_shadow(vec3 world_pos, vec3 cam_pos) {
    if (tree_shadow_strength <= 0.0) {
        return 1.0;
    }
    float fade = smoothstep(tree_shadow_fade.x, tree_shadow_fade.y, distance(world_pos, cam_pos));
    if (fade <= 0.0) {
        return 1.0;
    }
    // Mismo truco que get_cloud_noise(): subir hacia el sol hasta la altura de la copa.
    float ly = light_direction.y;
    ly = (ly < 0.0 ? -1.0 : 1.0) * max(abs(ly), 0.05);
    vec2 p = world_pos.xz + light_direction.xz * (tree_shadow_height / ly);
    vec2 uv = (p - tree_shadow_rect.xy) / max(tree_shadow_rect.zw, vec2(0.001));
    if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
        return 1.0;
    }
    float cover = textureLod(tree_shadow_map, uv, 0.0).r;
    return 1.0 - cover * tree_shadow_strength * fade;
}

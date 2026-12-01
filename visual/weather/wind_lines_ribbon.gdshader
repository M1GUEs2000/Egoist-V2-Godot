shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

// Shader espacial estilizado para cintas de viento 3D.
// Nota: En Godot 4.7 Forward+, la escena wind_lines_vfx.tscn usa por defecto
// StandardMaterial3D con use_particle_trails = true (100% infalible con el
// skinning/billboard interno de RibbonTrailMesh + GPUParticles3D). Este shader
// se mantiene listo y compilable para variantes de cinta/malla custom.

uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float head_fade : hint_range(0.01, 0.49, 0.01) = 0.15;
uniform float tail_fade : hint_range(0.01, 0.49, 0.01) = 0.25;
uniform float edge_softness : hint_range(0.01, 0.5, 0.01) = 0.2;

void fragment() {
	float along_fade = smoothstep(0.0, head_fade, UV.y) * (1.0 - smoothstep(1.0 - tail_fade, 1.0, UV.y));
	float across_fade = smoothstep(0.0, edge_softness, UV.x) * (1.0 - smoothstep(1.0 - edge_softness, 1.0, UV.x));
	vec4 col = COLOR * tint_color;
	ALBEDO = col.rgb;
	ALPHA = col.a * along_fade * across_fade;
}

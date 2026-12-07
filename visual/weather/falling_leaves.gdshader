shader_type spatial;
// Hojas cayendo 3D (GPUParticles3D): doble cara (cull_disabled), backlight translucido
// para que el reverso no quede negro, soporte de atlas (4x2 del proyecto o 1x1 para PNG
// suelta), recoloreo sincronizable con M_Arbol_Hojas_Musgo y aleteo 3D sutil.
render_mode cull_disabled;

uniform sampler2D leaf_texture : source_color, filter_nearest, repeat_disable;
uniform ivec2 atlas_grid = ivec2(4, 2);
uniform float alpha_scissor : hint_range(0.0, 1.0, 0.01) = 0.5;
uniform float tint_recolor : hint_range(0.0, 1.0, 0.05) = 1.0;
uniform vec4 backlight_color : source_color = vec4(0.85, 0.95, 0.72, 1.0);
uniform float backlight_strength : hint_range(0.0, 3.0, 0.05) = 0.75;
uniform bool sync_backlight_tint = true;
uniform float flutter_amount : hint_range(0.0, 1.5, 0.05) = 0.45;
uniform float flutter_speed : hint_range(0.0, 8.0, 0.1) = 2.6;

varying vec2 v_uv;

void vertex() {
	float cols = float(max(atlas_grid.x, 1));
	float rows = float(max(atlas_grid.y, 1));
	float total = cols * rows;
	// INSTANCE_CUSTOM.z viene del ParticleProcessMaterial (anim_offset 0..1) por particula.
	float seed = clamp(INSTANCE_CUSTOM.z, 0.0, 0.9999);
	float cell = floor(seed * total);
	float col = mod(cell, cols);
	float row = floor(cell / cols);
	v_uv = (UV + vec2(col, row)) / vec2(cols, rows);

	if (flutter_amount > 0.001) {
		float phase = seed * 6.2831853 * 7.0;
		float t = TIME * flutter_speed + phase;
		float rx = sin(t) * flutter_amount;
		float rz = cos(t * 0.73 + phase * 0.5) * flutter_amount * 0.75;
		float cx = cos(rx);
		float sx = sin(rx);
		float cz = cos(rz);
		float sz = sin(rz);

		vec3 p = VERTEX;
		vec3 n = NORMAL;
		p = vec3(p.x, p.y * cx - p.z * sx, p.y * sx + p.z * cx);
		n = vec3(n.x, n.y * cx - n.z * sx, n.y * sx + n.z * cx);

		VERTEX = vec3(p.x * cz - p.y * sz, p.x * sz + p.y * cz, p.z);
		NORMAL = normalize(vec3(n.x * cz - n.y * sz, n.x * sz + n.y * cz, n.z));
	}
}

void fragment() {
	vec4 tex = texture(leaf_texture, v_uv);
	float luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	float luma_norm = clamp((luma - 0.02) / 0.25, 0.0, 1.0);
	vec3 recolor_base = vec3(mix(0.55, 1.0, luma_norm));
	vec3 base_rgb = mix(tex.rgb, recolor_base, tint_recolor);

	ALBEDO = base_rgb * COLOR.rgb;
	ALPHA = tex.a * COLOR.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	// Roughness 1.0 cae en el indice 0 de la paleta de contornos de pixel_outline_post.
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;

	vec3 bl_tint = sync_backlight_tint ? (backlight_color.rgb * COLOR.rgb) : backlight_color.rgb;
	BACKLIGHT = bl_tint * backlight_strength;
}

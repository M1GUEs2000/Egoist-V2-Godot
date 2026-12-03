// Tronco, ramas y raices de los arboles de tools/hojear_arboles.py. Corteza de 256 px sin filtrar y
// luz en escalones. Se inclina hacia el sol igual que las hojas (COLOR.r = peso de flexion; las
// raices traen 0 y quedan pegadas al suelo).
shader_type spatial;
// skip_vertex_transform: la inclinacion se suma en espacio de vista (sin inverse(MODEL_MATRIX) por vertice).
render_mode specular_disabled, skip_vertex_transform;

global uniform vec3 light_direction;

uniform sampler2D bark : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float light_steps = 4.0;
// Tiene que coincidir con el de las hojas o la copa se despega de las ramas.
uniform float lean_amount = 1.8;
// Indice de paleta del postproceso pixel_outline_post (0 = defecto, 1..31 = color fijo).
uniform int outline_color : hint_range(0, 31) = 0;

void vertex() {
	vec3 lean_world = vec3(light_direction.x, 0.0, light_direction.z) * lean_amount * COLOR.r;
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz + (VIEW_MATRIX * vec4(lean_world, 0.0)).xyz;
	NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	ALBEDO = texture(bark, UV).rgb * tint.rgb;
	ROUGHNESS = 1.0 - float(outline_color) / 31.0;
	if (outline_color > 0) { SPECULAR = 0.0; }
}

void light() {
	float light = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	light = ceil(light * light_steps) / light_steps;
	DIFFUSE_LIGHT += light * (LIGHT_COLOR / PI) * ATTENUATION;
}

// Hojas de los arboles de tools/hojear_arboles.py (tecnica del tutorial de Eduardo Schildt, MIT).
// Cada tarjeta es un quad chico; aca se agranda y se gira hacia la camara (billboard) usando su UV
// 0..1. La textura sale de un atlas de ramitas via UV2 ("UVAtlas" en Blender). LIGHT_VERTEX usa la
// posicion SIN billboard y las normales vienen de "bola": la luz ve la copa como una masa.
// COLOR.r = peso de flexion (0 base -> 1 punta), COLOR.g = azar por tarjeta.
shader_type spatial;
render_mode specular_disabled, cull_disabled;

// Direccion HACIA el sol; la empuja cloud_shadows.gd. Horizontal = cuanto se inclina el arbol.
global uniform vec3 light_direction;

uniform sampler2D leaf_atlas : source_color, filter_nearest, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
// Medio lado de la hoja en metros (en pantalla la hoja mide el doble).
uniform float leaf_half_size = 1.1;
uniform float light_steps = 5.0;
// Metros que se corre la punta del arbol hacia el sol con el sol bien horizontal.
uniform float lean_amount = 1.8;

uniform float wind_scale = 0.025;
uniform float wind_speed = 0.075;
uniform float wind_strength = 0.4;
uniform vec3 wind_direction = vec3(0.0, 0.0, 1.0);
uniform sampler2D wind_noise : filter_linear_mipmap;
uniform float leaf_bend_amount = 0.7;

varying vec3 view_pos;

void vertex() {
	vec3 lean_world = vec3(light_direction.x, 0.0, light_direction.z) * lean_amount * COLOR.r;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(lean_world, 0.0)).xyz;
	view_pos = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;

	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float speed = TIME * wind_speed;
	float n = textureLod(wind_noise, world_pos.xz * wind_scale - speed * wind_direction.xz + COLOR.g, 1.0).r;
	n = (n * 2.0 - 1.0) * wind_strength * leaf_bend_amount;

	// UV.y viene invertida por glTF: (UV.x, 1 - UV.y) es el UV de Blender, v = arriba de la ramita.
	vec2 corner = vec2(UV.x, 1.0 - UV.y) * 2.0 - 1.0;
	vec2 offset = corner * leaf_half_size;
	offset += n * vec2(corner.y, -corner.x);  // la hoja cabecea con el viento
	vec3 offset_world = mat3(INV_VIEW_MATRIX) * vec3(offset, 0.0);
	VERTEX += mat3(inverse(MODEL_MATRIX)) * offset_world;
}

void fragment() {
	vec4 leaf = texture(leaf_atlas, UV2);
	ALBEDO = leaf.rgb * tint.rgb;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 1.0;
	LIGHT_VERTEX = view_pos;
}

void light() {
	float light = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	light = ceil(light * light_steps) / light_steps;
	DIFFUSE_LIGHT += light * (LIGHT_COLOR / PI) * ATTENUATION;

	float rim = 1.0 - dot(NORMAL, VIEW);
	rim *= light;
	rim = round(rim * light_steps) / light_steps;
	rim = rim * rim;
	DIFFUSE_LIGHT += rim * ATTENUATION * LIGHT_COLOR / PI;
}

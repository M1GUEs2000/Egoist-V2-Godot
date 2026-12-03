// Hojas de los arboles de tools/hojear_arboles.py (tecnica del tutorial de Eduardo Schildt, MIT).
// Cada tarjeta es un quad chico; aca se agranda y se gira hacia la camara (billboard) usando su UV
// 0..1. La textura sale de un atlas de ramitas via UV2 ("UVAtlas" en Blender). LIGHT_VERTEX usa la
// posicion SIN billboard y las normales vienen de "bola": la luz ve la copa como una masa.
// COLOR.r = peso de flexion (0 base -> 1 punta), COLOR.g = azar por tarjeta.
shader_type spatial;
// skip_vertex_transform: el billboard se arma directo en espacio de vista (sin inverse(MODEL_MATRIX)).
render_mode specular_disabled, cull_disabled, skip_vertex_transform;

// Direccion HACIA el sol; la empuja cloud_shadows.gd. Horizontal = cuanto se inclina el arbol.
global uniform vec3 light_direction;

uniform sampler2D leaf_atlas : source_color, filter_nearest, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
// Medio lado de la hoja en metros (en pantalla la hoja mide el doble).
uniform float leaf_half_size = 0.6;
uniform float light_steps = 5.0;
// Metros que se corre la punta del arbol hacia el sol con el sol bien horizontal.
uniform float lean_amount = 1.8;

uniform float wind_scale = 0.025;
uniform float wind_speed = 0.075;
uniform float wind_strength = 0.4;
uniform vec3 wind_direction = vec3(0.0, 0.0, 1.0);
uniform sampler2D wind_noise : filter_linear_mipmap;
uniform float leaf_bend_amount = 0.7;

// LOD de cantidad, como el cesped: la distancia (del origen del arbol) es a la camara PRINCIPAL (tambien en las
// pasadas de sombra, asi la sombra pierde las mismas hojas). Cada tarjeta tiene un rango fijo
// (hash de COLOR.g): las de rango >= lod_keep.x se van al llegar a lod_distances.x, las de rango
// >= lod_keep.y a lod_distances.y. Se encogen en los lod_transition metros previos y las que
// quedan se ensanchan hasta distant_width para no dejar la copa rala.
uniform vec2 lod_distances = vec2(28.0, 48.0);
uniform vec2 lod_keep = vec2(0.5, 0.25);
uniform float lod_transition = 8.0;
uniform float distant_width = 1.3;
// Fin de dibujo de las hojas: se encogen hasta desaparecer entre fade_end - fade_length y fade_end.
// 0 = sin fin. Debe ir de la mano con visibility_range_end del arbol.
uniform float fade_end = 120.0;
uniform float fade_length = 15.0;

varying vec3 view_pos;

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Distancia al ORIGEN del arbol, no al vertice: los 4 vertices de una tarjeta tienen que decidir
	// igual. Por vertice, en el borde del descarte unos se iban a 1e6 y otros no, y salian triangulos
	// estirados como lineas hacia la camara.
	float dist = length(MODEL_MATRIX[3].xyz - MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	float rank = fract(COLOR.g * 7919.37 + 0.123);
	float survival = 1.0;
	if (rank >= lod_keep.x) {
		survival = 1.0 - smoothstep(lod_distances.x - lod_transition, lod_distances.x, dist);
	} else if (rank >= lod_keep.y) {
		survival = 1.0 - smoothstep(lod_distances.y - lod_transition, lod_distances.y, dist);
	}
	if (fade_end > 0.0) {
		survival *= 1.0 - smoothstep(max(0.0, fade_end - fade_length), fade_end, dist);
	}

	vec3 lean_world = vec3(light_direction.x, 0.0, light_direction.z) * lean_amount * COLOR.r;
	view_pos = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz + (VIEW_MATRIX * vec4(lean_world, 0.0)).xyz;
	NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);

	if (survival < 0.001) {
		// Tarjeta descartada: los 4 vertices al mismo punto = triangulos degenerados, sin pixeles.
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		float speed = TIME * wind_speed;
		float n = textureLod(wind_noise, world_pos.xz * wind_scale - speed * wind_direction.xz + COLOR.g, 1.0).r;
		n = (n * 2.0 - 1.0) * wind_strength * leaf_bend_amount;

		// UV.y crece hacia la base de la ramita del atlas: invertirla deja las hojas cabeza abajo.
		vec2 corner = vec2(UV.x, UV.y) * 2.0 - 1.0;
		float size = leaf_half_size * survival * mix(1.0, distant_width, smoothstep(lod_distances.x, lod_distances.y, dist));
		vec2 offset = corner * size;
		offset += n * survival * vec2(corner.y, -corner.x);  // la hoja cabecea con el viento
		VERTEX = view_pos + vec3(offset, 0.0);
	}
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

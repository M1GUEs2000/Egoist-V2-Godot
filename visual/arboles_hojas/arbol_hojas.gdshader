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
#include "res://visual/arboles_hojas/sombra_real_dither.gdshaderinc"
#include "res://visual/camera_occlusion.gdshaderinc"

uniform sampler2D leaf_atlas : source_color, filter_nearest, repeat_disable;
// Tres tintes de copa: cada arbol elige uno al azar (deterministico segun su posicion mundial).
uniform vec4 tint : source_color = vec4(1.0);
uniform float tint_brightness : hint_range(0.0, 4.0, 0.05) = 1.0;
uniform vec4 tint_2 : source_color = vec4(0.95, 0.82, 0.45, 1.0);
uniform float tint_2_brightness : hint_range(0.0, 4.0, 0.05) = 1.0;
uniform vec4 tint_3 : source_color = vec4(0.55, 0.85, 0.58, 1.0);
uniform float tint_3_brightness : hint_range(0.0, 4.0, 0.05) = 1.0;
uniform bool use_random_tints = true;
// 0 = tinte multiplicativo sobre el color original del atlas; 1 = recolorea desde la luminancia
// aclarada para lograr hojas claras y fieles al color del tinte.
uniform float tint_recolor : hint_range(0.0, 1.0, 0.05) = 1.0;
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

// LOD de cantidad CONTINUO, como el dither del cesped. La distancia es del origen del arbol a la
// camara PRINCIPAL (tambien en las pasadas de sombra, asi la sombra pierde las mismas hojas).
// La densidad baja en tramos rectos: 1 hasta lod_start, lod_keep.x en lod_distances.x, .y en .y,
// .z en .z y queda fija despues: el arbol NUNCA desaparece. Cada tarjeta tiene un rango fijo
// (hash de COLOR.g) y se encoge cuando la densidad baja de su rango (en lod_softness de rango):
// como cada hoja tiene su propio corte, la copa se ralea de a poco, sin escalones.
// Las que quedan se agrandan para cubrir lo mismo (1/sqrt(densidad)), con tope max_width.
uniform float lod_start = 15.0;
uniform vec3 lod_distances = vec3(28.0, 48.0, 90.0);
uniform vec3 lod_keep = vec3(0.5, 0.25, 0.12);
uniform float lod_softness = 0.04;
uniform float max_width = 1.8;
// Fin de dibujo opcional: se encogen hasta desaparecer entre fade_end - fade_length y fade_end.
// 0 = sin fin (por defecto: los arboles no hacen pop).
uniform float fade_end = 0.0;
uniform float fade_length = 15.0;
// Como se va una hoja en su franja de lod_softness: con dither (trama Bayer 8x8 en pantalla, como el
// cesped) la tarjeta mantiene su tamano y se disuelve de a pixeles; sin dither se encoge (lo viejo).
uniform bool lod_dither = true;
// 1 = solo en el editor (la prende ArbolBosque en `_ready`): todas las copas a la densidad minima
// (lod_keep.z) para que el editor no se arrastre. En juego vale 0 (default de project.godot).
global uniform float arboles_lod_editor;
uniform float dither_pixel_size : hint_range(1.0, 8.0, 1.0) = 1.0;

varying vec3 view_pos;
varying vec3 v_world;
varying flat vec3 tree_tint;
varying float card_survival;
varying float card_rank;
// Solo en la pasada de sombra: cuanto queda de la sombra real (1 en la pasada normal).
varying float shadow_keep;
varying float shadow_seed;

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Distancia al ORIGEN del arbol, no al vertice: los 4 vertices de una tarjeta tienen que decidir
	// igual. Por vertice, en el borde del descarte unos se iban a 1e6 y otros no, y salian triangulos
	// estirados como lineas hacia la camara.
	float dist = length(MODEL_MATRIX[3].xyz - MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	float rank = fract(COLOR.g * 7919.37 + 0.123);
	float density = 1.0;
	if (dist < lod_distances.x) {
		density = mix(1.0, lod_keep.x, clamp((dist - lod_start) / max(lod_distances.x - lod_start, 0.001), 0.0, 1.0));
	} else if (dist < lod_distances.y) {
		density = mix(lod_keep.x, lod_keep.y, (dist - lod_distances.x) / max(lod_distances.y - lod_distances.x, 0.001));
	} else if (dist < lod_distances.z) {
		density = mix(lod_keep.y, lod_keep.z, (dist - lod_distances.y) / max(lod_distances.z - lod_distances.y, 0.001));
	} else {
		density = lod_keep.z;
	}
	if (arboles_lod_editor > 0.5) {
		density = lod_keep.z;
	}
	// rank < density: vive. Se encoge en la franja de lod_softness justo antes de irse.
	// (el 1 + softness hace que con densidad 1 todas esten enteras).
	float soft = max(lod_softness, 0.0001);
	float survival = clamp((density * (1.0 + soft) - rank) / soft, 0.0, 1.0);
	if (fade_end > 0.0) {
		survival *= 1.0 - smoothstep(max(0.0, fade_end - fade_length), fade_end, dist);
	}
	card_survival = survival;
	card_rank = rank;
	shadow_keep = tree_is_shadow_pass(INV_VIEW_MATRIX, MAIN_CAM_INV_VIEW_MATRIX) ? tree_real_shadow_keep(dist) : 1.0;
	shadow_seed = dot(MODEL_MATRIX[3].xz, vec2(0.1371, 0.2713));
	// Color deterministico por arbol a partir de su posicion en el mundo (funciona igual en MultiMesh).
	vec3 tree_origin = MODEL_MATRIX[3].xyz;
	float color_pick = fract(sin(dot(tree_origin.xz, vec2(12.9898, 78.233)) + tree_origin.y * 37.719) * 43758.5453);
	if (!use_random_tints || color_pick < 0.333333) {
		tree_tint = tint.rgb * tint_brightness;
	} else if (color_pick < 0.666667) {
		tree_tint = tint_2.rgb * tint_2_brightness;
	} else {
		tree_tint = tint_3.rgb * tint_3_brightness;
	}
	// Con dither la hoja no se encoge: el tamano solo depende de la densidad (crece de a poco).
	float shrink = lod_dither ? 1.0 : survival;

	vec3 lean_world = vec3(light_direction.x, 0.0, light_direction.z) * lean_amount * COLOR.r;
	view_pos = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz + (VIEW_MATRIX * vec4(lean_world, 0.0)).xyz;
	NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);

	if (survival < 0.001) {
		// Tarjeta descartada: los 4 vertices al mismo punto = triangulos degenerados, sin pixeles.
		VERTEX = vec3(0.0, 0.0, 1.0e6);
		v_world = vec3(0.0);
	} else {
		float speed = TIME * wind_speed;
		float n = textureLod(wind_noise, world_pos.xz * wind_scale - speed * wind_direction.xz + COLOR.g, 1.0).r;
		n = (n * 2.0 - 1.0) * wind_strength * leaf_bend_amount;

		// UV.y crece hacia la base de la ramita del atlas: invertirla deja las hojas cabeza abajo.
		vec2 corner = vec2(UV.x, UV.y) * 2.0 - 1.0;
		float width = min(inversesqrt(max(density, 0.01)), max_width);
		float size = leaf_half_size * shrink * width;
		vec2 offset = corner * size;
		offset += n * shrink * vec2(corner.y, -corner.x);  // la hoja cabecea con el viento
		VERTEX = view_pos + vec3(offset, 0.0);
		v_world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	}
}

float bayer2(vec2 c) {
	float x = mod(c.x, 2.0);
	float y = mod(c.y, 2.0);
	return y < 1.0 ? (x < 1.0 ? 0.0 : 2.0) : (x < 1.0 ? 3.0 : 1.0);
}

// Umbral Bayer 8x8 en (0, 1): 64 niveles, mismo patron que el cesped.
float bayer8(vec2 c) {
	float t = bayer2(c) * 16.0 + bayer2(floor(c / 2.0)) * 4.0 + bayer2(floor(c / 4.0));
	return (t + 0.5) / 64.0;
}

void fragment() {
	if (tree_shadow_dither_discard(shadow_keep, FRAGCOORD.xy, shadow_seed)) {
		discard;
	}
	if (lod_dither && card_survival < 0.999) {
		// Corrimiento por tarjeta: dos hojas superpuestas a medio irse no se agujerean en los
		// mismos pixeles (si no, se ve la trama fija en vez de un raleo).
		vec2 cell = floor(FRAGCOORD.xy / max(dither_pixel_size, 1.0)) + floor(card_rank * 64.0) * vec2(3.0, 5.0);
		if (card_survival <= bayer8(cell)) {
			discard;
		}
	}
	if (camera_occlusion_cut(v_world, CAMERA_POSITION_WORLD, bayer8(floor(FRAGCOORD.xy / max(dither_pixel_size, 1.0))))) {
		discard;
	}
	vec4 leaf = texture(leaf_atlas, UV2);
	float luma = dot(leaf.rgb, vec3(0.299, 0.587, 0.114));
	// Normaliza el rango real del atlas (oscuro en lineal: ~0.06..0.13) a 0.55..1.0 para que
	// tintes claros/frios (ej. celeste) salgan fieles conservando el detalle interno de la hoja.
	float luma_norm = clamp((luma - 0.03) / 0.12, 0.0, 1.0);
	vec3 recolor_base = vec3(mix(0.55, 1.0, luma_norm));
	vec3 base_color = mix(leaf.rgb, recolor_base, tint_recolor);
	ALBEDO = base_color * tree_tint;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 1.0;
	LIGHT_VERTEX = view_pos;
	// cull_disabled: Godot da vuelta NORMAL en las caras traseras, y el billboard (corner con UV.y
	// sin swap) deja TODAS las tarjetas de espaldas a la camara -> la bola quedaba invertida (copa
	// oscura arriba, clara abajo). La normal de bola no depende del lado: se des-invierte siempre.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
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

shader_type spatial;
render_mode specular_disabled, cull_back;

#include "res://world/stylized/trees/world_sweep.gdshaderinc"

// Follaje de Tree It (hojas y flores): cartas con geometria real, no colapsadas al
// pivote como las del tutorial. Por eso el centro de cada carta se reconstruye
// desde la UV y el frente tangente que genero el import, y recien ahi se encara a
// la camara.
//
// cull_back y no cull_disabled: con billboard_strength = 1.0 la carta queda SIEMPRE
// encarada, asi que su dorso es exactamente coplanar con su frente. Dibujarlo es
// pagar el doble de fragment por el mismo pixel (mas riesgo de z-fighting entre las
// dos caras). Si en algun momento se baja billboard_strength y aparecen huecos, el
// arreglo es volver a cull_disabled, no tocar el winding.

uniform vec4 color : source_color;
// El mismo color, en el mundo muerto. El follaje no usa la paleta de tres parches de la corteza: una
// carta de hoja es demasiado chica para que un manchon de 20 m se lea adentro de ella, asi que el
// viraje es un color plano contra otro. Lo que SI comparte con la corteza es el frente
// (world_sweep_blend), que es lo que hace que el tronco y su copa se den vuelta en el mismo momento.
uniform vec4 dead_color : source_color = vec4(0.28, 0.20, 0.42, 1.0);
uniform sampler2D alpha;
// Mascara (hoja: silueta en el canal rojo, alpha constante) o textura de color con
// alpha propio (flor: amarillo sobre fondo transparente). Son los dos formatos que
// exporta Tree IT y se recortan por canales distintos.
uniform bool texture_is_mask = true;
uniform float light_steps = 5.0;

uniform float billboard_strength : hint_range(0.0, 1.0) = 1.0;
// Ancho/alto de la carta en metros. MEDIDO sobre cada OBJ. Si no coincide con el de
// la malla, el centro reconstruido se corre y las hojas se despegan de su rama al
// orbitar. Arbol: 0.59. Arbusto: hojas 0.456, flores 0.075.
uniform vec2 card_size = vec2(0.59, 0.59);

// Altura, en metros, a la que el viento llega a su maximo. Es la altura de la
// planta: un arbol de 11 m y un arbusto de 1.4 m no pueden compartir referencia.
uniform float wind_height_ref = 6.0;
uniform float wind_scale = 0.025;
uniform float wind_speed = 0.075;
uniform float wind_strength = 0.4;
uniform vec3 wind_direction = vec3(0.965, 0.0, 0.665);
uniform sampler2D wind_noise : filter_linear_mipmap;

// Cuanto se re-afila el alfa a medida que sube el mip. Al alejarse, el mipmap PROMEDIA
// la mascara: los bordes de la hoja bajan de 0.5 y el recorte los tira, asi que la carta
// adelgaza y termina desapareciendo sola. Eso es la mitad de la sensacion de que el
// follaje "se deshace" a distancia, aparte del LOD. Compensarlo subiendo el alfa en
// proporcion al nivel de mip mantiene la silueta del mismo grosor de lejos que de cerca.
// 0 = comportamiento viejo.
uniform float mip_alpha_sharpen : hint_range(0.0, 1.0) = 0.25;

// La posicion de mundo del fragmento, para medirla contra el frente del cambio de mundo. Se toma
// del centro reconstruido y NO del vertice ya encarado a la camara: si no, girar la camara movia la
// carta respecto del frente y una hoja podia virar y desvirar sola al orbitar.
varying vec3 v_world;

void vertex() {
	vec2 corner = (UV - 0.5) * card_size;
	vec3 card_center = VERTEX - (TANGENT * corner.x + BINORMAL * corner.y);

	mat3 to_local = mat3(inverse(MODEL_MATRIX));
	vec3 cam_right = normalize(to_local * INV_VIEW_MATRIX[0].xyz);
	vec3 cam_up = normalize(to_local * INV_VIEW_MATRIX[1].xyz);
	vec3 facing = card_center + cam_right * corner.x + cam_up * corner.y;

	v_world = (MODEL_MATRIX * vec4(card_center, 1.0)).xyz;

	VERTEX = mix(VERTEX, facing, billboard_strength);

	vec4 world_pos = MODEL_MATRIX * vec4(VERTEX, 1.0);
	float speed = TIME * wind_speed;
	float noise_texture = textureLod(wind_noise, (world_pos.xz * wind_scale) - (speed * wind_direction.xz), 1.0).r;
	noise_texture = (noise_texture * 2.0 - 1.0) * wind_strength;

	// Peso por altura local: la base de la planta casi no se mueve, la copa si.
	float height_weight = clamp(VERTEX.y / wind_height_ref, 0.0, 1.0);
	VERTEX += wind_direction * noise_texture * height_weight;
}

void fragment() {
	vec4 tex = texture(alpha, UV);
	float edge;
	float blend = world_sweep_blend(v_world, edge);
	vec3 tint = mix(color.rgb, dead_color.rgb, blend);
	ALBEDO = texture_is_mask ? tint : tex.rgb * tint;
	ALPHA = texture_is_mask ? tex.r : tex.a;

	// Nivel de mip estimado a mano: Godot no expone textureQueryLod, pero la derivada de
	// la UV por pixel dice lo mismo. log2 del paso en texels = el mip que va a muestrear.
	vec2 texels = vec2(textureSize(alpha, 0));
	vec2 du = dFdx(UV) * texels;
	vec2 dv = dFdy(UV) * texels;
	float mip = 0.5 * log2(max(dot(du, du), dot(dv, dv)));
	ALPHA *= 1.0 + max(mip, 0.0) * mip_alpha_sharpen;

	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.0;
	SPECULAR = 0.0;
	// La misma linea caliente que la corteza, para que la copa y el tronco pasen por el frente como
	// una sola pieza en vez de virar por separado.
	EMISSION = burn_color.rgb * (1.0 - smoothstep(0.0, burn_edge, abs(edge))) * burn_heat;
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

// Copia del grass.gdshader de BinbunGrass para la Stylized Scene, con SOLO el light() arreglado.
// Vive acá y no en assets/ para que el pack quede intacto: es un asset vendorizado y una
// reimportación lo pisaría.
//
// Que estaba roto en el original (las tres lineas eran `ndotl = dot(LIGHT, NORMAL) * ATTENUATION;
// DIFFUSE_LIGHT += ndotl;`) y por que daba DOS sintomas distintos:
//
//   1. MANCHA NEGRA. El producto punto no estaba clampeado. NORMAL esta forzada a (0,1,0) en
//      vertex(), asi que una luz puntual a la altura del piso — el glow del player — queda por
//      debajo del plano de la hoja y el dot sale NEGATIVO. Sumar un negativo a DIFFUSE_LIGHT
//      RESTA luz: de ahi el manchon oscuro pegado al jugador, justo donde mas luz deberia haber.
//
//   2. EL CESPED NO SE DEJA ILUMINAR. Con la normal clavada en UP, una luz a ras del suelo cae
//      perpendicular a la hoja: dot ~ 0, o sea cero luz por mas cerca que este. Y ademas el
//      original ignora LIGHT_COLOR, asi que aunque iluminara saldria blanco y nunca del color de
//      la luz.
//
// El arreglo clampea, mezcla LIGHT_COLOR y ALBEDO como hace el toon del proyecto, y suma un wrap
// tuneable para que la hoja reciba algo desde cualquier direccion en vez de depender de una normal
// que no representa su forma real.
shader_type spatial;
render_mode blend_mix, depth_prepass_alpha;

uniform bool billboard = false;

uniform sampler2D shape_texture;
uniform sampler2D shape_atlas;
uniform bool use_atlas = false;

group_uniforms Colors;
uniform sampler2D noise_texture;
uniform sampler2D color_gradient;
uniform float random_variation : hint_range(0.0, 1.0, 0.001) = 0.002;

group_uniforms Wind;
uniform sampler2D wind_texture;
uniform vec2 wind_velocity;

group_uniforms PlayerDisplacement;
// Port del grupo homonimo de visual/grass.gdshader — el cesped del juego ya aparta las briznas
// asi, y esto es la misma matematica para que el sandbox se sienta igual. La posicion la empuja
// world/stylized/stylized_grass.gd cada frame desde el nodo del grupo "player".
// Muy lejos por default: sin nadie empujando la posicion real, no reacciona a nadie.
uniform vec3 player_position = vec3(100000.0);
uniform float player_radius : hint_range(0.5, 10.0, 0.1) = 2.5;
uniform float player_falloff_power : hint_range(0.5, 6.0, 0.1) = 2.0;
uniform float player_strength : hint_range(0.0, 2.0, 0.05) = 1.0;

group_uniforms Transparency;
uniform float alpha_cut_start : hint_range(0.0, 1.0, 0.05) = 0.1;
uniform float alpha_cut_end : hint_range(0.0, 1.0, 0.05) = 0.9;
uniform int alpha_mode : hint_enum("Smooth", "Dithered", "Cut") = 0;

group_uniforms Light;
// Cuanto del COLOR de cada luz se traslada al cesped.
// 0 = el comportamiento exacto del pack: toda luz suma blanco, asi que el cesped se aclara cerca
//     del rim light pero jamas toma su naranja.
// 1 = el cesped se tiñe con el color de la luz que lo alumbra (y con su energia, asi que tambien
//     cambia el brillo).
// Es la perilla para "quiero que las luces de color se vean en el pasto" sin tocar nada mas.
uniform float light_color_amount : hint_range(0.0, 1.0, 0.05) = 1.0;
// 0 = lambert puro, el comportamiento del original. 1 = la hoja recibe luz desde cualquier
// direccion. Default 0 para no tocar el look que ya estaba bien; subirlo solo si una luz muy baja
// no llega a iluminar el cesped.
uniform float light_wrap : hint_range(0.0, 1.0, 0.05) = 0.0;

varying flat int id;
varying vec3 world_pos;

#include "res://assets/models/grass/BinbunGrass/src/shader/util/dither.gdshaderinc"

vec2 atlas_uv(vec2 uv, int index, int size){
	int tile_count = size * size;
	int i = index % tile_count;
	float x = float(i % size);
	float y = float(i / size);
	vec2 tile_size = 1.0 / vec2(float(size));
	return uv* tile_size + (vec2(x, y) * tile_size);
}

float randomf(int index, int seed){
	float value = sin(float(index + seed)) * 0.5 + 0.5;
	return value;
}

float wind_noise(){
	float value = texture(wind_texture, (world_pos.xz*0.03) - (vec2(TIME * 0.01) * wind_velocity)).r;
	return value;
}

vec3 wind(vec2 uv){
	float wind_noise = wind_noise();
	float wind_affect = pow(1.0 - uv.y, 2.0);
	vec3 value = vec3(
		wind_noise * (wind_velocity.x),
		0.0,
		wind_noise * (wind_velocity.y)) * 0.25;
	value *= wind_affect;
	return value;
}

// Aparta la brizna del jugador. Mismo factor de altura que wind() — pow(1.0 - uv.y, 2.0), que es 0
// en la base y 1 en la punta — asi la hoja se dobla en vez de deslizarse entera por el piso.
vec3 player_push(vec2 uv){
	vec2 to_blade = world_pos.xz - player_position.xz;
	float dist = length(to_blade);
	float mask = pow(clamp(1.0 - dist / max(player_radius, 0.001), 0.0, 1.0), player_falloff_power);
	// Con el jugador exactamente encima del origen de la brizna la direccion es indefinida; un
	// fallback fijo evita el NaN de dividir por cero.
	vec2 away = dist > 0.001 ? to_blade / dist : vec2(0.0, 1.0);
	return vec3(away.x, 0.0, away.y) * mask * pow(1.0 - uv.y, 2.0) * player_strength;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	id = INSTANCE_ID;

	if(billboard){
		mat4 billboard_matrix = mat4(
				MAIN_CAM_INV_VIEW_MATRIX[0],
				MAIN_CAM_INV_VIEW_MATRIX[1],
				MAIN_CAM_INV_VIEW_MATRIX[2],
				MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = VIEW_MATRIX * billboard_matrix;

		VERTEX += (VIEW_MATRIX * vec4(wind(UV) + player_push(UV), 0.0)).xyz;
	} else {
		VERTEX += wind(UV) + player_push(UV);
	}
	NORMAL = vec3(0.0,1.0,0.0);
}

void fragment() {
	float shape_value = texture(shape_texture, UV).r;
	if(use_atlas){
		vec2 atlas_uv = atlas_uv(UV, id, 2);
		shape_value = texture(shape_atlas, atlas_uv).r;
	}

	float noise_value = texture(noise_texture, world_pos.xz * 0.1).r;
	if(randomf(id,1) < random_variation) noise_value += 0.4;
	vec4 color = texture(color_gradient, vec2(noise_value, 0.0));

	ALBEDO = color.rgb;

	float alpha = shape_value;
	if(alpha_mode == 0){
		ALPHA = alpha;
	} else {
		alpha = clamp((shape_value - alpha_cut_start) / (alpha_cut_end - alpha_cut_start), 0.0, 1.0);
		if(alpha_mode == 1){
			alpha = step(bayer4(FRAGCOORD.xy) + 0.01, alpha);
		}
		if(alpha < 0.1) discard;
	}

}

void light(){
	// max() en vez del dot crudo: sin esto una luz por debajo del plano de la hoja da negativo y
	// RESTA luz en vez de sumarla. Era la mancha negra alrededor del jugador.
	float ndotl = max(dot(normalize(NORMAL), normalize(LIGHT)), 0.0);
	// Wrap opcional, en 0 por default = lambert puro, o sea el comportamiento del original. Solo
	// hace falta si se quiere que la hoja levante luz de una fuente casi a ras del piso, donde su
	// normal (siempre UP) la deja casi ciega.
	float wrapped = mix(ndotl, ndotl * 0.5 + 0.5, light_wrap);
	// Con light_color_amount en 0 esto es vec3(1.0) y la linea colapsa EXACTAMENTE al original
	// (`DIFFUSE_LIGHT += ndotl * ATTENUATION`, luz blanca). Subirlo trae el color de la luz.
	// NO se multiplica por ALBEDO a proposito: hacerlo cambia el verde y el brillo que ya estaban
	// bien, y lo unico que faltaba era que las luces de color se notaran.
	vec3 tint = mix(vec3(1.0), LIGHT_COLOR, light_color_amount);
	DIFFUSE_LIGHT += tint * wrapped * ATTENUATION;
}

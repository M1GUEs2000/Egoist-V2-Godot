// Combinacion v1 -- cesped.
// FORMA del cesped del TutorialForest (world/stylized_2/tutorial/Shaders/grass_billboard.gdshader):
// su billboard cilindrico, su viento, su corte por alpha scissor y su modelo de luz, sin tocar.
// COLOR del cesped de IslandGrass: zonas por umbral, en zonas.gdshaderinc.
//
// Lo unico que se le saco al tutorial es su `grass_color` unico (un solo color para todo el campo)
// y la variacion por ruido que lo multiplicaba: esa variacion oscurecia el cesped por manchones
// que el piso no puede reproducir, y el pedido es que el piso debajo quede del MISMO color.
shader_type spatial;
render_mode cull_back;

#include "res://world/stylized_2/combinacion_v1/zonas.gdshaderinc"

group_uniforms Shape;
// Silueta de la mata. Solo se usa el canal ROJO, como alpha.
// repeat_disable a proposito: con alpha_uv_scale > 1 el UV se sale de 0..1, y clampeando el borde
// (que es negro en todas estas texturas) lo de afuera queda recortado en vez de repetir la mata.
uniform sampler2D grass_alpha : source_color, repeat_disable;
// Cuanto blanco tiene que tener el pixel para sobrevivir al corte.
// Este es el numero que hace que una textura se vea MAS CHICA que otra del mismo tamano: una
// silueta de blanco puro y borde duro (grass_round) no pierde nada a 0.75, pero una con las
// puntas en gris degradado (grass_4, grass_tall) pierde justamente las puntas y queda apelmazada.
// Bajarlo recupera brizna; subirlo afila la silueta.
uniform float alpha_threshold : hint_range(0.05, 0.95, 0.01) = 0.75;
// Zoom sobre la silueta DENTRO de la carta, para el otro motivo de que una mata se vea chica: que
// la textura la tenga dibujada con margen alrededor. 1.0 = la textura tal cual; mas alto acerca.
uniform float alpha_uv_scale : hint_range(0.25, 3.0, 0.01) = 1.0;
// Corrimiento fino despues del zoom. Sirve sobre todo para bajar la mata y que su base apoye en el
// piso en vez de quedar flotando cuando la textura tiene margen abajo.
uniform vec2 alpha_uv_offset = vec2(0.0, 0.0);
uniform float grass_bend_amount = 1.0;

group_uniforms Wind;
uniform float wind_scale = 0.025;
uniform float wind_speed = 0.075;
uniform float wind_strength = 0.4;
uniform vec3 wind_direction = vec3(0.0, 0.0, 1.0);
uniform sampler2D wind_noise : filter_linear_mipmap;
uniform float sway_back : hint_range(0.0, 1.0, 0.01) = 1.0;

group_uniforms Light;
// El tutorial lo tenia clavado en 0.0, o sea la carta quedaba especular como un espejo y reflejaba
// el cielo encima del albedo. Aca es un uniform y arranca en 1.0, el mismo valor que el piso.
uniform float outline_mask = 1.0;

varying vec3 node_pos_view;
// Origen de la MATA, no del vertice: la zona se decide una vez por instancia, asi la mata entera
// sale de un solo color en vez de partirse en dos donde la cruza el borde de un parche.
varying flat vec3 tuft_origin;

vec4 CalculateWind(vec4 uv, float speed, vec3 rotate_direction, float uv_scale, float mip_level){

	// Scrolling Wind Noise
	vec3 noise_texture = textureLod(wind_noise, (uv.xz * uv_scale) - (speed * wind_direction.xz), mip_level).rgb;
	noise_texture = noise_texture * (1. + sway_back) - sway_back;

	// Vertex Displacement
	vec4 displace = vec4((noise_texture * rotate_direction) , 0.0);
	return displace;
}

void vertex() {
	// Varyings
	node_pos_view = NODE_POSITION_VIEW;
	tuft_origin = MODEL_MATRIX[3].xyz;

	// Wind Animation
	vec4 world_pos = MODEL_MATRIX * vec4(VERTEX, 1.0);
	float speed = TIME * wind_speed;
	float displace_ammount = wind_strength * grass_bend_amount;

	vec4 direction = normalize(VIEW_MATRIX * vec4(wind_direction, 0.0)); //rotate the billboard in the direction of the wind

	vec4 displace = CalculateWind(world_pos, speed, direction.xyz, wind_scale, 2.0);
	float uv_mask = 1. - UV.y;
	displace *= displace_ammount * uv_mask;

	// Billboard
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			vec4(normalize(cross(vec3(0.0, 1.0, 0.0), MAIN_CAM_INV_VIEW_MATRIX[2].xyz)), 0.0),
			vec4(0.0, 1.0, 0.0, 0.0),
			vec4(normalize(cross(MAIN_CAM_INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0),
			MODEL_MATRIX[3]);

	// Billboard Keep Scale: Enabled
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);

	VERTEX += displace.rgb;
}

void fragment() {
	ALBEDO = zone_albedo(tuft_origin.xz);
	vec2 alpha_uv = (UV - 0.5) / max(alpha_uv_scale, 0.01) + 0.5 + alpha_uv_offset;
	ALPHA = texture(grass_alpha, alpha_uv).r;
	ALPHA_SCISSOR_THRESHOLD = alpha_threshold;

	SPECULAR = 0.0;
	ROUGHNESS = outline_mask; // roughness is being used as a mask for the outline
	LIGHT_VERTEX = node_pos_view; // shade the entire mesh based on the object position(pivot) instead of the pixel position
}

void light(){
	//Diffuse lighting -- tal cual el tutorial.
	float light = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += light * (LIGHT_COLOR / PI) * ATTENUATION;
}

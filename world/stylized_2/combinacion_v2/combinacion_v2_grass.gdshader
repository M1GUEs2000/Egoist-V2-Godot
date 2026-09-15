// Combinacion v2 -- cesped.
// Misma FORMA que v1 (el billboard, el viento y el alpha scissor del grass_billboard del
// TutorialForest), mas el BRILLO DE PUNTA TRAMADO del cesped de IslandGrass
// (world/stylized/stylized_grass.gdshader) y un color de punta por zona.
shader_type spatial;
render_mode cull_back;

#include "res://world/stylized_2/combinacion_v2/zonas.gdshaderinc"

group_uniforms Shape;
uniform sampler2D grass_alpha : source_color, repeat_disable;
// Cuanto blanco tiene que tener el pixel para sobrevivir al corte. Una silueta de blanco puro
// (grass_round) no pierde nada a 0.75; una con las puntas en gris (grass_4, grass_tall) pierde
// justo las puntas y queda apelmazada. Bajarlo recupera brizna.
uniform float alpha_threshold : hint_range(0.05, 0.95, 0.01) = 0.75;
// Zoom sobre la silueta DENTRO de la carta, para cuando la textura la trae dibujada con margen.
uniform float alpha_uv_scale : hint_range(0.25, 3.0, 0.01) = 1.0;
uniform vec2 alpha_uv_offset = vec2(0.0, 0.0);
uniform float grass_bend_amount = 1.0;

group_uniforms Wind;
uniform float wind_scale = 0.025;
uniform float wind_speed = 0.075;
uniform float wind_strength = 0.4;
uniform vec3 wind_direction = vec3(0.0, 0.0, 1.0);
uniform sampler2D wind_noise : filter_linear_mipmap;
uniform float sway_back : hint_range(0.0, 1.0, 0.01) = 1.0;

group_uniforms PuntasPintado;
// Desde que altura de la brizna empieza a entrar el color de punta de la zona. 0 lo reparte por la
// carta entera y lava el color; 0.64 es el valor con el que el cesped real deja la base limpia.
uniform float tip_start : hint_range(0.0, 0.99, 0.01) = 0.64;
// Cuanto entra ese color de punta. 0 = la punta queda del color de la zona.
uniform float tip_brightness : hint_range(0.0, 1.0, 0.01) = 0.3;
// Forma de la rampa vertical, de la base (0) a la punta (1). 1.0 = lineal; mas alto empuja el
// efecto hacia la punta sin cortar; mas bajo lo reparte hacia abajo. La usan el pintado Y el
// brillo, para que los dos suban con el mismo gradiente y ninguno se lea como un corte.
uniform float tip_curve : hint_range(0.25, 4.0, 0.05) = 1.0;

group_uniforms PuntasBrillo;
// Brillo de punta cuando le pega la luz. Es 1 BIT a proposito: o prende o no, y el borde lo decide
// una matriz de Bayer, asi que el brillo sale pixelado y tramado en vez de como un degradado suave
// que romperia el look. Copiado de stylized_grass.gdshader. 0 lo apaga.
uniform float tip_glow : hint_range(0.0, 2.0, 0.01) = 0.0;
// Desde que altura arranca la rampa del brillo. En 0 el gradiente sale de la BASE misma y sube
// hasta 100% en la punta, que es lo que evita que el brillo se lea como un corte a media brizna.
uniform float tip_glow_start : hint_range(0.0, 0.99, 0.01) = 0.0;
// Cuanta luz hace falta para que prenda. Alto = solo las briznas mas de cara a la luz.
uniform float tip_glow_threshold : hint_range(0.0, 1.0, 0.01) = 0.6;
// --- Trama PROPIA del brillo ---
// No comparte nada con el dithering de las luces de la escena: su propia matriz, su propio tamano
// de pixel y su propio patron. Mover el dither de la escena no toca esto, y viceversa.
//   0 - Bayer 8x8 (64 niveles: el gradiente mas suave, el default)
//   1 - Bayer 4x4 (16 niveles: el grano del cesped de IslandGrass)
//   2 - Bayer 2x2 (4 niveles: grano grueso, muy marcado)
//   3 - Ruido estable por pixel (sin patron reconocible; no usa TIME, no hierve)
uniform int dither_pattern : hint_range(0, 3) = 0;
// Tamano del pixel de la trama. 1 = un pixel de pantalla por celda; subirlo engorda el grano.
uniform float dither_pixel_size : hint_range(1.0, 8.0, 1.0) = 1.0;

group_uniforms Light;
// Mismo uniform que el piso. Con 0.0 la carta queda especular y refleja el cielo sobre el albedo.
uniform float outline_mask = 1.0;

varying vec3 node_pos_view;
// Origen de la MATA: la zona se decide una vez por instancia, asi la mata entera sale de un solo
// color en vez de partirse donde la cruza el borde de un parche.
varying flat vec3 tuft_origin;
// Altura dentro de la brizna, 0 en la raiz y 1 en la punta. La usan el pintado y el brillo.
varying float blade_height;

// Rampa vertical compartida por el pintado y el brillo. De 0 en `start` a 1 en la punta, moldeada
// por tip_curve. Es UNA sola funcion a proposito: cuando el brillo y el pintado usaban rampas
// distintas, el brillo prendia de golpe donde el pintado todavia venia subiendo y se veia el corte.
float tip_ramp(float height, float start, float curve) {
	float t = smoothstep(start, 1.0, height);
	return pow(clamp(t, 0.0, 1.0), max(curve, 0.01));
}

// Bayer 2x2: 0 2 / 3 1, normalizada a (v + 0.5) / 4.
float v2_bayer2(vec2 cell) {
	float x = mod(cell.x, 2.0);
	float y = mod(cell.y, 2.0);
	float threshold = y < 1.0 ? (x < 1.0 ? 0.0 : 2.0) : (x < 1.0 ? 3.0 : 1.0);
	return (threshold + 0.5) / 4.0;
}

// Bayer 4x4: 0 8 2 10 / 12 4 14 6 / 3 11 1 9 / 15 7 13 5. Misma matriz que grass_bayer() de
// stylized_grass.gdshader, para poder igualar el grano del cesped real cuando se elige este patron.
float v2_bayer4(vec2 cell) {
	float x = mod(cell.x, 4.0);
	float y = mod(cell.y, 4.0);
	float threshold;
	if (y < 1.0) {
		threshold = x < 1.0 ? 0.0 : (x < 2.0 ? 8.0 : (x < 3.0 ? 2.0 : 10.0));
	} else if (y < 2.0) {
		threshold = x < 1.0 ? 12.0 : (x < 2.0 ? 4.0 : (x < 3.0 ? 14.0 : 6.0));
	} else if (y < 3.0) {
		threshold = x < 1.0 ? 3.0 : (x < 2.0 ? 11.0 : (x < 3.0 ? 1.0 : 9.0));
	} else {
		threshold = x < 1.0 ? 15.0 : (x < 2.0 ? 7.0 : (x < 3.0 ? 13.0 : 5.0));
	}
	return (threshold + 0.5) / 16.0;
}

// Bayer 8x8 por la relacion recursiva B(2n) = 4*B(n) + B(2), o sea 64 niveles en vez de 16. Es el
// default del brillo: con 16 niveles el gradiente sobre una brizna de pocos pixeles se escalona
// visiblemente y se lee como un corte; con 64 la disolucion sube pareja.
float v2_bayer8(vec2 cell) {
	float inner = v2_bayer4(cell) * 16.0 - 0.5;
	float outer = v2_bayer2(floor(cell / 4.0)) * 4.0 - 0.5;
	return (inner * 4.0 + outer + 0.5) / 64.0;
}

float v2_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// La trama del brillo. Propia del cesped: no lee ningun uniform del dithering de las luces.
float v2_dither(vec2 fragcoord, float pixel_size) {
	vec2 cell = floor(fragcoord / max(pixel_size, 1.0));
	if (dither_pattern == 1) { return v2_bayer4(cell); }
	if (dither_pattern == 2) { return v2_bayer2(cell); }
	// Ruido blanco estable por pixel. Sin TIME: una trama que hierve arruina el pixel art.
	if (dither_pattern == 3) { return v2_hash(cell); }
	return v2_bayer8(cell);
}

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
	blade_height = 1.0 - UV.y;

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
	// Base y punta de la zona en UNA sola pasada. Pedirlas por separado muestreaba los dos ruidos
	// de zona dos veces por fragmento; asi se leen una sola vez.
	// La base es exactamente lo que pinta el piso debajo: misma zona, mismo manchon.
	vec3 base;
	vec3 tip;
	zone_shaded(tuft_origin.xz, base, tip);
	// Y la punta va hacia el color de punta de ESA zona, con la rampa que comparte con el brillo.
	ALBEDO = mix(base, tip, tip_brightness * tip_ramp(blade_height, tip_start, tip_curve));

	vec2 alpha_uv = (UV - 0.5) / max(alpha_uv_scale, 0.01) + 0.5 + alpha_uv_offset;
	ALPHA = texture(grass_alpha, alpha_uv).r;
	ALPHA_SCISSOR_THRESHOLD = alpha_threshold;

	SPECULAR = 0.0;
	ROUGHNESS = outline_mask; // roughness is being used as a mask for the outline
	LIGHT_VERTEX = node_pos_view; // shade the entire mesh based on the object position(pivot) instead of the pixel position
}

void light(){
	//Diffuse lighting -- tal cual el tutorial.
	float ndotl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += ndotl * (LIGHT_COLOR / PI) * ATTENUATION;

	// Brillo de punta, 1 bit y tramado. Mismo armado que stylized_grass.gdshader: una mascara de
	// altura por la cantidad de luz que recibe, comparada contra la matriz de Bayer. El if no es
	// cosmetico: con tip_glow en 0 se saltea la cuenta entera, y la condicion es un uniform (igual
	// para todos los fragmentos), asi que la GPU la resuelve sin divergencia.
	if (tip_glow > 0.0) {
		// MISMA rampa que el pintado: 0 en la base, 1 en la punta, moldeada por tip_curve. Lo que
		// se tramaba antes era una mascara que arrancaba a media brizna, y por eso el brillo
		// aparecia de golpe en vez de disolverse hacia abajo.
		float tip_mask = tip_ramp(blade_height, tip_glow_start, tip_curve);
		float lit = clamp((ndotl - tip_glow_threshold) / max(1.0 - tip_glow_threshold, 0.001), 0.0, 1.0);
		float spark = step(v2_dither(FRAGCOORD.xy, dither_pixel_size), lit * tip_mask);
		DIFFUSE_LIGHT += (LIGHT_COLOR / PI) * spark * tip_glow * ATTENUATION;
	}
}

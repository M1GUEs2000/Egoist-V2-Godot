// Combinacion v2 sembrado por SECTORES (StylizedGrass), con caida de opacidad por distancia.
// Es el shader de `combinacion_v2/combinacion_v2_grass.gdshader` con DOS cambios, los dos por culpa
// de como esta hecha la carta que arma StylizedGrass._build_card():
//
//  1. `cull_disabled` en vez de `cull_back`. Esa carta recorre sus vertices al reves que la del
//     tutorial (indices [0,1,2, 0,2,3] contra [0,1,2, 0,3,1]), asi que su cara frontal apunta al
//     lado opuesto y `cull_back` tiraba justo la cara que mira a la camara: el campo se veia VACIO
//     aunque las matas estuvieran sembradas.
//  2. La NORMAL se pisa con el ARRIBA del mundo. Esa carta declara su normal en (0,0,-1), o sea
//     apuntando al lado contrario de su cara frontal, y por eso la mata se veia oscura aunque
//     estuviera de frente a la camara. El shader propio de StylizedGrass hace exactamente lo mismo.
//     De paso la luz queda pareja en toda la carta, que es el look toon.
shader_type spatial;
render_mode cull_disabled;

#include "res://world/stylized_2/combinacion_v2/zonas.gdshaderinc"
// Sombra calada: los huecos de luz que la copa deja pasar, y su paseo en ocho. Godot NO recompila este archivo
// cuando cambia el .gdshaderinc, asi que un ajuste alla no se ve hasta volver a guardar aca.
#include "res://world/stylized_3/sombra_hojas.gdshaderinc"

group_uniforms Shape;
uniform sampler2D grass_alpha : source_color, repeat_disable;
uniform float alpha_threshold : hint_range(0.05, 0.95, 0.01) = 0.75;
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

group_uniforms PlayerDisplacement;
// El mismo contrato que `stylized_grass.gdshader`: StylizedGrass empuja `player_position` al material
// una vez por frame, y el material decide que hace con eso. Este shader no lo declaraba, asi que el
// sembrador venia escribiendo un uniform que no existia y el campo de la escena 3 era el unico
// cesped del proyecto que el jugador atravesaba sin doblar una brizna.
uniform vec3 player_position = vec3(100000.0);
// Radio del circulo que abre el jugador, en metros.
uniform float player_radius : hint_range(0.5, 10.0) = 1.4;
// Que tan rapido cae el empuje hacia el borde del circulo. Alto = solo se mueve lo que pisa.
uniform float player_falloff_power : hint_range(0.5, 6.0) = 2.0;
// Cuantos metros se aparta la punta de la mata en el centro del circulo. 0 apaga el empuje.
uniform float player_strength : hint_range(0.0, 2.0) = 0.65;

group_uniforms PuntasPintado;
uniform float tip_start : hint_range(0.0, 0.99, 0.01) = 0.64;
uniform float tip_brightness : hint_range(0.0, 1.0, 0.01) = 0.3;
uniform float tip_curve : hint_range(0.25, 4.0, 0.05) = 1.0;

group_uniforms PuntasBrillo;
uniform float tip_glow : hint_range(0.0, 2.0, 0.01) = 0.0;
uniform float tip_glow_start : hint_range(0.0, 0.99, 0.01) = 0.0;
uniform float tip_glow_threshold : hint_range(0.0, 1.0, 0.01) = 0.6;
//   0 - Bayer 8x8 (64 niveles, el default)  1 - Bayer 4x4  2 - Bayer 2x2  3 - Ruido estable
uniform int dither_pattern : hint_range(0, 3) = 0;
uniform float dither_pixel_size : hint_range(1.0, 8.0, 1.0) = 1.0;

group_uniforms Lejania;
// La caida de opacidad con la distancia. NO es niebla: no tine de gris ni hace volumen, solo deja
// pasar menos cesped a medida que se aleja. El recorte es TRAMADO con la misma matriz de Bayer del
// resto del shader, asi que no hay transparencia real: cada pixel se dibuja o no. Eso evita los
// problemas de orden que trae el alpha de verdad con decenas de miles de cartas, y de paso es lo
// que hace que un sector nuevo no APAREZCA de golpe: entra ya desvanecido.
// Cuanto se ve el cesped pegado a la camara. 1.0 = entero.
uniform float near_visibility : hint_range(0.0, 1.0, 0.01) = 0.9;
// Cuanto se ve el mas lejano.
uniform float far_visibility : hint_range(0.0, 1.0, 0.01) = 0.3;
// Metros desde la camara donde ARRANCA la caida.
uniform float fade_start = 18.0;
// Metros donde llega al minimo. Conviene igualarlo a la distancia de corte de los sectores: asi el
// cesped ya esta en su minimo cuando el sector desaparece, y no se ve el salto.
uniform float fade_end = 70.0;

group_uniforms Light;
uniform float outline_mask = 1.0;

varying vec3 node_pos_view;
// Origen de la MATA: la zona se decide una vez por instancia, asi la mata entera sale de un solo
// color en vez de partirse donde la cruza el borde de un parche.
varying flat vec3 tuft_origin;
varying float blade_height;
// Distancia de la MATA a la camara, en metros. Por mata y no por pixel: asi el mechon entero se
// desvanece junto en vez de partirse por la mitad.
varying float tuft_distance;

float tip_ramp(float height, float start, float curve) {
	float t = smoothstep(start, 1.0, height);
	return pow(clamp(t, 0.0, 1.0), max(curve, 0.01));
}

float v2_bayer2(vec2 cell) {
	float x = mod(cell.x, 2.0);
	float y = mod(cell.y, 2.0);
	float threshold = y < 1.0 ? (x < 1.0 ? 0.0 : 2.0) : (x < 1.0 ? 3.0 : 1.0);
	return (threshold + 0.5) / 4.0;
}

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

float v2_bayer8(vec2 cell) {
	float inner = v2_bayer4(cell) * 16.0 - 0.5;
	float outer = v2_bayer2(floor(cell / 4.0)) * 4.0 - 0.5;
	return (inner * 4.0 + outer + 0.5) / 64.0;
}

float v2_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float v2_dither(vec2 fragcoord, float pixel_size) {
	vec2 cell = floor(fragcoord / max(pixel_size, 1.0));
	if (dither_pattern == 1) { return v2_bayer4(cell); }
	if (dither_pattern == 2) { return v2_bayer2(cell); }
	if (dither_pattern == 3) { return v2_hash(cell); }
	return v2_bayer8(cell);
}

vec4 CalculateWind(vec4 uv, float speed, vec3 rotate_direction, float uv_scale, float mip_level){
	vec3 noise_texture = textureLod(wind_noise, (uv.xz * uv_scale) - (speed * wind_direction.xz), mip_level).rgb;
	noise_texture = noise_texture * (1. + sway_back) - sway_back;
	vec4 displace = vec4((noise_texture * rotate_direction) , 0.0);
	return displace;
}

void vertex() {
	node_pos_view = NODE_POSITION_VIEW;
	tuft_origin = MODEL_MATRIX[3].xyz;
	blade_height = 1.0 - UV.y;
	tuft_distance = length((VIEW_MATRIX * vec4(tuft_origin, 1.0)).xyz);

	vec4 world_pos = MODEL_MATRIX * vec4(VERTEX, 1.0);
	float speed = TIME * wind_speed;
	float displace_ammount = wind_strength * grass_bend_amount;

	vec4 direction = normalize(VIEW_MATRIX * vec4(wind_direction, 0.0));

	vec4 displace = CalculateWind(world_pos, speed, direction.xyz, wind_scale, 2.0);
	float uv_mask = 1. - UV.y;
	displace *= displace_ammount * uv_mask;

	// Los ejes del billboard salen a una variable porque el empuje del jugador los necesita: se
	// calcula en MUNDO (es una direccion del mundo: lejos del jugador) pero se suma a VERTEX, que
	// despues de este bloque vive en el espacio de la CARTA. Sin proyectarlo contra estos ejes el
	// cesped se apartaria hacia donde mira la camara y no hacia donde no esta el jugador.
	vec3 bb_right = normalize(cross(vec3(0.0, 1.0, 0.0), MAIN_CAM_INV_VIEW_MATRIX[2].xyz));
	vec3 bb_back = normalize(cross(MAIN_CAM_INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0)));
	vec3 bb_scale = max(vec3(
			length(MODEL_MATRIX[0].xyz),
			length(MODEL_MATRIX[1].xyz),
			length(MODEL_MATRIX[2].xyz)), vec3(0.001));

	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			vec4(bb_right, 0.0),
			vec4(0.0, 1.0, 0.0, 0.0),
			vec4(bb_back, 0.0),
			MODEL_MATRIX[3]);

	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(bb_scale.x, 0.0, 0.0, 0.0),
			vec4(0.0, bb_scale.y, 0.0, 0.0),
			vec4(0.0, 0.0, bb_scale.z, 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);

	VERTEX += displace.rgb;

	// Empuje del jugador. Se mide desde el ORIGEN de la mata y no desde el vertice, para que el
	// mechon entero se aparte junto en vez de deformarse por dentro, igual que la zona de color.
	// La mascara vertical evita que el jugador peine el cesped desde un piso de arriba o de abajo.
	vec2 to_tuft = tuft_origin.xz - player_position.xz;
	float distance_to_player = length(to_tuft);
	vec2 away = to_tuft / max(distance_to_player, 0.001);
	float vertical_mask = 1.0 - smoothstep(0.6, 1.8, abs(player_position.y - tuft_origin.y));
	float influence = pow(clamp(1.0 - distance_to_player / max(player_radius, 0.01), 0.0, 1.0),
			player_falloff_power) * vertical_mask;
	vec3 push = vec3(away.x, 0.0, away.y) * (influence * player_strength);
	// Solo la punta se dobla: la base esta plantada. uv_mask ya es 1 en la punta y 0 en el piso.
	float bend = uv_mask * uv_mask;
	VERTEX.x += dot(push, bb_right) / bb_scale.x * bend;
	VERTEX.z += dot(push, bb_back) / bb_scale.z * bend;
	// Lo que se va de costado se agacha: una brizna que se aparta sin bajar parece estirarse.
	VERTEX.y -= min(length(push) * 0.20 / bb_scale.y, VERTEX.y * 0.65) * bend;
}

void fragment() {
	vec3 base;
	vec3 tip;
	zone_shaded(tuft_origin.xz, base, tip);
	ALBEDO = mix(base, tip, tip_brightness * tip_ramp(blade_height, tip_start, tip_curve));

	vec2 alpha_uv = (UV - 0.5) / max(alpha_uv_scale, 0.01) + 0.5 + alpha_uv_offset;
	ALPHA = texture(grass_alpha, alpha_uv).r;

	// Caida de opacidad por distancia. El +37.0 descorrelaciona esta trama de la del brillo de
	// punta: con las dos leyendo la misma celda de Bayer, los pixeles que se caian eran justo los
	// que se encendian y aparecia un patron.
	float fade_t = clamp((tuft_distance - fade_start) / max(fade_end - fade_start, 0.001), 0.0, 1.0);
	float visibility = mix(near_visibility, far_visibility, fade_t);
	ALPHA *= step(v2_dither(FRAGCOORD.xy + vec2(37.0, 11.0), dither_pixel_size), visibility);

	ALPHA_SCISSOR_THRESHOLD = alpha_threshold;

	// La normal de la carta de StylizedGrass apunta al reves de su cara frontal, asi que tal cual
	// viene la mata queda oscura mire donde mire. Se pisa con el ARRIBA del mundo (en espacio de
	// vista, que es donde vive NORMAL en fragment): la carta entera recibe la misma luz que el piso,
	// sin cara oscura y sin importar de que lado se la mire.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);

	SPECULAR = 0.0;
	ROUGHNESS = outline_mask;
	LIGHT_VERTEX = node_pos_view;
}

void light(){
	// El mismo calado que el piso, y leido en `tuft_origin` -- el origen de la MATA, no el pixel --
	// para que cada brizna caiga entera adentro o afuera del hueco. Por fragmento una misma mata
	// quedaria mitad al sol y mitad en sombra, y eso se lee como ruido, no como luz colandose.
	// Solo la DIRECCIONAL. El calado significa "la copa tapa el sol", y para una luz omni
	// ATTENUATION no es sombra sino caida por distancia: lejos de una luciernaga vale casi 0, el
	// calado lo lee como sombra cerrada y le abre huecos de luz a medio campo. Peor, en Forward+
	// las omni se asignan por TILES de pantalla, asi que eso pasaba solo en los tiles que tocaban
	// la luciernaga: cuadrados pegados a la pantalla que se movian con la camara.
	//
	// El mismo if cubre el relleno, que ademas se sumaba una vez POR LUZ.
	float atten = ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		atten = leaf_shadow_attenuation(shade_noise, ATTENUATION, tuft_origin.xz);
	}
	float ndotl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += ndotl * (LIGHT_COLOR / PI) * atten;
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += leaf_shadow_fill(atten);
	}

	if (tip_glow > 0.0) {
		float tip_mask = tip_ramp(blade_height, tip_glow_start, tip_curve);
		float lit = clamp((ndotl - tip_glow_threshold) / max(1.0 - tip_glow_threshold, 0.001), 0.0, 1.0);
		float spark = step(v2_dither(FRAGCOORD.xy, dither_pixel_size), lit * tip_mask);
		// ATTENUATION crudo y NO el calado, a proposito. `spark` se recorta con un dither en
		// FRAGCOORD, o sea un patron pegado a la PANTALLA; multiplicado por la sombra real se apaga
		// entero ahi y no se ve nunca. Alimentado con la atenuacion calada, el destello se enciende
		// dentro de las sombras y arrastra el patron con el: una trama de cuadraditos fija en
		// pantalla que se mueve con la camara en vez de quedarse en el suelo.
		DIFFUSE_LIGHT += (LIGHT_COLOR / PI) * spark * tip_glow * ATTENUATION;
	}
}

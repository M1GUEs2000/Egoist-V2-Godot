// Cartas billboard del cesped estilizado. UV recorre una celda NORMALIZADA (0..1) y de ahi sale
// tanto la altura local de la brizna como -- corrida por INSTANCE_CUSTOM -- la fila del atlas.
// La paleta ya NO es un degradado: son tres colores planos elegidos por UMBRAL contra dos
// ruidos, igual que visual/grass_new/grass_new.gdshader, para que los tres se vean de verdad. Con
// un degradado el ruido casi nunca llegaba a los extremos y en pantalla mandaba siempre el del
// medio; con umbrales cada color ocupa su parche y ninguno queda escondido.
shader_type spatial;
render_mode cull_disabled, world_vertex_coords;

// Sombra de nubes global, la misma que el piso y los props. Declara `global uniform`, asi que va
// ANTES del primer group_uniforms: las globales no pertenecen a ningun grupo del inspector.
#include "res://visual/pixel_art/shaders/clouds.gdshaderinc"

group_uniforms Colors;
// Color de FONDO: el que se ve donde no cae ningun parche.
uniform vec4 albedo1 : source_color = vec4(0.52156866, 0.7529412, 0.6313726, 1.0);
// Primer parche. Pisa al fondo donde su ruido cruza el umbral.
uniform vec4 albedo2 : source_color = vec4(0.5176471, 0.7882353, 0.827451, 1.0);
// Segundo parche. Pisa a los dos anteriores donde se solapan, igual que en grass_new.
uniform vec4 albedo3 : source_color = vec4(0.47058824, 0.7529412, 0.75686276, 1.0);
uniform sampler2D albedo2_noise : repeat_enable, filter_linear;
uniform sampler2D albedo3_noise : repeat_enable, filter_linear;
// Cada cuantos METROS se repite cada ruido: el ancho del manchon. Van SEPARADOS porque grass_new
// los usa a escalas muy distintas (0.567 y 0.043, o sea ~1.8 m y ~23 m): parches chicos mezclados
// con zonas grandes es lo que hace que el campo no se lea uniforme.
uniform float albedo2_patch_size : hint_range(0.5, 200.0, 0.1) = 1.76;
uniform float albedo3_patch_size : hint_range(0.5, 200.0, 0.1) = 23.3;
// Piso que el ruido tiene que cruzar para que el parche aparezca. MAS BAJO = parche mas grande.
// MEDIDOS sobre estas texturas, no copiados: el ruido va de 0.01 a 0.98 con promedio 0.47, y con
// estas escalas los umbrales de grass_new (0.203 / 0.400) dejaban el color de FONDO en 2.5% del
// campo. Con 0.45 / 0.65 el reparto queda parejo. Bajar un umbral agranda SU parche.
uniform float albedo2_threshold : hint_range(0.0, 1.0, 0.005) = 0.45;
uniform float albedo3_threshold : hint_range(0.0, 1.0, 0.005) = 0.65;
uniform float random_variation : hint_range(0.0, 1.0, 0.001) = 0.015;
uniform float root_darkness : hint_range(0.0, 1.0) = 0.60;
uniform vec4 tip_color : source_color = vec4(0.90, 0.94, 0.55, 1.0);
uniform float tip_brightness : hint_range(0.0, 1.0) = 0.35;
group_uniforms Shape;
uniform bool billboard = false;
// Silueta horneada desde cesped_referencia, atlas de 3 celdas (tall, medium, short) a 320 px/m.
// Solo se usan el ALPHA, que recorta la carta, y el verde, que recupera el tono por brizna.
uniform sampler2D blade_mask : source_color, filter_nearest_mipmap, repeat_disable;
uniform bool use_blade_mask = false;
uniform float mask_threshold : hint_range(0.0, 1.0, 0.01) = 0.4;
// Trama el CORTE del alfa en vez de decidirlo todo-o-nada ("hashed alpha testing"). Arregla el
// engordado a distancia: el mipmap promedia el alfa de las briznas con los huecos, ese promedio
// cruza el umbral y el texel se dibuja macizo. 0 = corte duro.
uniform float mask_dither_width : hint_range(0.0, 1.0, 0.01) = 0.0;
group_uniforms Shape.flower;
// La flor vive en la ULTIMA fila del atlas (4 celdas: tall, medium, short, flor). Cual fila le toca
// a cada mata llega por INSTANCE_CUSTOM, no horneada en la UV: asi las cuatro variantes comparten
// UNA malla y el sector entero sale en un draw call en vez de uno por variante.
uniform vec4 flower_color : source_color = vec4(0.95, 0.95, 0.92, 1.0);
uniform vec4 dead_flower_color : source_color = vec4(0.78, 0.10, 0.16, 1.0);
group_uniforms Wind;
uniform sampler2D wind_texture : repeat_enable, filter_linear;
uniform vec2 wind_velocity = vec2(1.0, 0.6);
uniform float wind_strength : hint_range(0.0, 1.0) = 0.18;
// Animacion a saltos, portada de grass_new. Solo afecta al VIENTO: el empuje del jugador queda
// afuera a proposito, porque cuantizarlo se siente como lag y no como estilo.
uniform bool wind_quantised = false;
uniform float wind_framerate : hint_range(1.0, 60.0, 1.0) = 5.0;
group_uniforms PlayerDisplacement;
uniform vec3 player_position = vec3(100000.0);
uniform float player_radius : hint_range(0.5, 10.0) = 1.4;
uniform float player_falloff_power : hint_range(0.5, 6.0) = 2.0;
uniform float player_strength : hint_range(0.0, 2.0) = 0.65;
group_uniforms Light;
// Gemelo del light_model de pixel_toon_light.gdshaderinc, con la misma semantica: Toon cuantiza en
// bandas y trama, Motor reparte liso. Va aparte y no por el include porque este shader trae su
// propio modelo de luz (envolvente, sin albedo, con brillo de punta) y nunca uso el compartido.
// Los dos tienen que moverse JUNTOS: con el piso en Motor y el cesped en Toon, el mismo sol pega
// distinto sobre dos superficies que se tocan y la juntura canta.
uniform int light_model : hint_enum("Toon", "Motor") = 0;
uniform float light_color_amount : hint_range(0.0, 1.0) = 1.0;
uniform float light_wrap : hint_range(0.0, 1.0) = 0.5;
uniform float light_steps : hint_range(2.0, 8.0, 1.0) = 4.0;
// Trama de la luz: MISMOS nombres y MISMOS valores que pixel_toon_light.gdshaderinc usa en el piso
// y los props, empujados por los mismos sliders. Un solo grano en la escena.
uniform float toon_dither_width : hint_range(0.0, 1.0, 0.05) = 0.0;
uniform float light_dither_pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;
uniform int light_dither_pattern : hint_enum("Bayer 4x4", "Bayer 2x2", "Ruido") = 0;
// Cuanto oscurece la nube al cesped. Mismo nombre y mismo default que en el piso y los props, y lo
// empuja el mismo slider del panel, para que la mancha de nube cruce del suelo al pasto sin costura.
uniform float cloud_shadow_strength : hint_range(0.0, 1.0, 0.05) = 0.0;
group_uniforms Light.tip_glow;
// Brillo de punta cuando le pega el sol. Es 1 bit a proposito: o prende o no, y el borde lo decide
// la MISMA trama que el resto, asi que el brillo sale pixelado y tramado en vez de un degradado
// suave que rompiria el look. 0 lo apaga.
uniform float tip_glow : hint_range(0.0, 2.0, 0.01) = 0.0;
// Desde que altura de la brizna puede encenderse. 0 = toda la brizna, 1 = solo la punta misma.
uniform float tip_glow_start : hint_range(0.0, 1.0, 0.01) = 0.55;
// Cuanta luz hace falta para que prenda. Alto = solo las briznas mas de cara al sol.
uniform float tip_glow_threshold : hint_range(0.0, 1.0, 0.01) = 0.6;
group_uniforms WorldBurn;
// Mismo contrato que world_burn.gdshader y grass_new: los setea WorldScan una vez por frame.
// En reposo burn_radius vale 1e9, o sea toda la carta cae adentro del frente y se pinta directo
// con la paleta de burn_world, sin filo ni barrido.
global uniform vec3 burn_origin;
global uniform float burn_radius;
global uniform int burn_world;
global uniform vec4 burn_color;
uniform vec4 dead_albedo1 : source_color = vec4(0.023529412, 0.6431373, 0.6117647, 1.0);
uniform vec4 dead_albedo2 : source_color = vec4(0.11372549, 0.25490198, 0.35686275, 1.0);
uniform vec4 dead_albedo3 : source_color = vec4(0.0627451, 0.4392157, 0.4862745, 1.0);
uniform vec4 dead_tip_color : source_color = vec4(0.35, 0.42, 0.55, 1.0);
uniform float burn_edge : hint_range(0.05, 4.0, 0.05) = 0.8;
uniform float burn_erosion : hint_range(0.0, 4.0, 0.1) = 1.2;
uniform float burn_erosion_scale : hint_range(0.01, 1.0, 0.01) = 0.14;
uniform float burn_heat : hint_range(0.0, 12.0, 0.1) = 4.0;
varying flat vec3 tuft_origin;
varying float leaf_tone;
varying float blade_height;
// Posicion global por fragmento. El barrido vira por POSICION, no por tiempo: el frente tiene que
// poder cruzar una carta por el medio, no voltearla entera de golpe.
varying vec3 v_world;
// UV ya corrida a la celda del atlas que le toca a esta instancia.
varying vec2 v_atlas_uv;
// flat porque es constante por instancia: interpolarla no tendria sentido y costaria precision.
varying flat float v_is_flower;

// Cuantas filas tiene el atlas y cual es la de la flor (la ultima).
const float ATLAS_ROWS = 4.0;
const float FLOWER_ROW = 3.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Value noise del frente de burn. Tiene que dar EL MISMO valor que el de grass_new y el del piso:
// si no matchea, las "lenguetas" del borde no calzan y se ve una costura en el barrido.
float burn_value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Bayer 4x4: 0 8 2 10 / 12 4 14 6 / 3 11 1 9 / 15 7 13 5, normalizada a (v + 0.5) / 16. Copia
// literal de pixel_toon_bayer() para que el cesped y el piso tramen con la MISMA matriz.
float grass_bayer(vec2 fragcoord, float pixel_size) {
	vec2 cell = floor(fragcoord / pixel_size);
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

float grass_dither_threshold(vec2 fragcoord, float pixel_size) {
	vec2 cell = floor(fragcoord / pixel_size);
	if (light_dither_pattern == 1) {
		float x = mod(cell.x, 2.0);
		float y = mod(cell.y, 2.0);
		float threshold = y < 1.0 ? (x < 1.0 ? 0.0 : 2.0) : (x < 1.0 ? 3.0 : 1.0);
		return (threshold + 0.5) / 4.0;
	}
	if (light_dither_pattern == 2) {
		// Ruido blanco estable por pixel. Sin TIME: una trama que hierve arruina el pixel art.
		return hash(cell);
	}
	return grass_bayer(fragcoord, pixel_size);
}

// Cuanto de este fragmento ya viro al mundo destino. Adentro del frente ya paso la onda; afuera
// sigue con la paleta del mundo opuesto. Devuelve tambien el filo con signo para el nucleo caliente.
float world_sweep_blend(vec3 world_pos, out float signed_edge) {
	float eroded = distance(world_pos, burn_origin)
			+ (burn_value_noise(world_pos.xz * burn_erosion_scale) - 0.5) * burn_erosion;
	signed_edge = eroded - burn_radius;
	float target_blend = float(burn_world);
	float source_blend = 1.0 - target_blend;
	return mix(source_blend, target_blend, smoothstep(-burn_edge, burn_edge, -signed_edge));
}

void vertex() {
	tuft_origin = MODEL_MATRIX[3].xyz;
	// La fila viaja dividida por 255 para sobrevivir a un buffer de custom data de 8 bits; round()
	// la recupera exacta en los dos casos. Sin cartas no hay atlas ni custom data que leer.
	if (use_blade_mask) {
		float row = floor(INSTANCE_CUSTOM.r * 255.0 + 0.5);
		v_atlas_uv = vec2(UV.x, (row + UV.y) / ATLAS_ROWS);
		v_is_flower = step(FLOWER_ROW - 0.5, row);
	} else {
		v_atlas_uv = UV;
		v_is_flower = 0.0;
	}
	float height = clamp(1.0 - UV.y, 0.0, 1.0);
	blade_height = height;
	float bend = height * height;
	leaf_tone = clamp(COLOR.g / max(0.095 + 0.51 * height, 0.095), 0.8, 1.2);
	if (billboard) {
		vec3 local = (inverse(MODEL_MATRIX) * vec4(VERTEX, 1.0)).xyz;
		vec3 right = normalize(vec3(MAIN_CAM_INV_VIEW_MATRIX[0].x, 0.0, MAIN_CAM_INV_VIEW_MATRIX[0].z));
		vec3 back = cross(right, vec3(0.0, 1.0, 0.0));
		VERTEX = tuft_origin + right * local.x * length(MODEL_MATRIX[0].xyz)
			+ vec3(0.0, local.y * length(MODEL_MATRIX[1].xyz), 0.0)
			+ back * local.z * length(MODEL_MATRIX[2].xyz);
	}
	vec3 original = VERTEX;
	// Reloj del viento. Apagado es TIME pelado; prendido avanza en escalones de 1/wind_framerate
	// con una fase propia por mechon, para que no salten todos en el mismo frame.
	float anim_time = TIME;
	if (wind_quantised) {
		float frametime = 1.0 / max(wind_framerate, 1.0);
		float phase = mod(hash(tuft_origin.xz) * 10.0, frametime);
		anim_time = round((TIME + phase) * wind_framerate) / wind_framerate;
	}
	float gust = texture(wind_texture, tuft_origin.xz * 0.09 - anim_time * wind_velocity * 0.025).r;
	float ripple = sin(dot(original.xz, vec2(2.1, 1.3)) + anim_time * 2.6);
	vec2 sway = wind_velocity * wind_strength * (0.25 + gust * 0.65 + ripple * 0.10);
	vec2 delta = original.xz - player_position.xz;
	float distance_to_player = length(delta);
	vec2 away = delta / max(distance_to_player, 0.001);
	float vertical_mask = 1.0 - smoothstep(0.6, 1.8, abs(player_position.y - tuft_origin.y));
	float influence = pow(clamp(1.0 - distance_to_player / max(player_radius, 0.01), 0.0, 1.0), player_falloff_power) * vertical_mask;
	// El empuje del jugador se suma sin pasar por el reloj cuantizado: sigue a 60fps.
	vec2 displacement = sway + away * influence * player_strength;
	displacement *= min(1.0, 2.5 / max(length(displacement), 0.001));
	VERTEX.xz += displacement * bend;
	VERTEX.y -= min(length(displacement) * 0.20, max(original.y - tuft_origin.y, 0.0) * 0.65) * bend;
	v_world = VERTEX;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float height = blade_height;
	float tone = leaf_tone;
	vec4 mask = vec4(1.0);
	if (use_blade_mask) {
		mask = texture(blade_mask, v_atlas_uv);
		if (mask_dither_width > 0.0) {
			// Ventana [t - w/2, t + w/2] remapeada a [0,1] y comparada contra la trama: justo en el
			// umbral la decision es 50/50 y el patron se ve entero; en los bordes ya gana un lado.
			float ramp = clamp((mask.a - (mask_threshold - mask_dither_width * 0.5))
					/ mask_dither_width, 0.0, 1.0);
			if (ramp < grass_dither_threshold(FRAGCOORD.xy, light_dither_pixel_size)) discard;
		} else {
			if (mask.a < mask_threshold) discard;
		}
		tone = clamp(mask.g / max(0.095 + 0.51 * height, 0.095), 0.8, 1.2);
	}

	// Barrido de mundo: una sola cuenta que despues mezcla TODOS los colores.
	float signed_edge;
	float world_blend_local = world_sweep_blend(v_world, signed_edge);

	// Paleta por UMBRAL, no por degradado. El orden es el de grass_new: fondo, parche 1, parche 2,
	// y el ultimo que cruza su umbral gana donde se solapan.
	float n2 = texture(albedo2_noise, tuft_origin.xz / max(albedo2_patch_size, 0.01)).r;
	float n3 = texture(albedo3_noise, tuft_origin.xz / max(albedo3_patch_size, 0.01)).r;
	vec3 live = albedo1.rgb;
	vec3 dead = dead_albedo1.rgb;
	if (n2 > albedo2_threshold) { live = albedo2.rgb; dead = dead_albedo2.rgb; }
	if (n3 > albedo3_threshold) { live = albedo3.rgb; dead = dead_albedo3.rgb; }
	// La mata rara de random_variation salta al parche de mas arriba, para que no quede escondida.
	if (hash(tuft_origin.xz) < random_variation) { live = albedo3.rgb; dead = dead_albedo3.rgb; }
	vec3 palette = mix(live, dead, world_blend_local);
	if (use_blade_mask && v_is_flower > 0.5) {
		// El tallo se horneo en NEGRO PURO justamente para poder separarlo aca: ningun pixel de
		// petalo se acerca a negro, asi que el step no tiene zona gris. El tallo se pinta con
		// albedo2 -- el color del parche 2 -- para que se funda con el cesped que lo rodea en vez
		// de ser una linea verde ajena a la paleta.
		float stem = step(mask.r + mask.g + mask.b, 0.18);
		vec3 petal = mask.rgb * mix(flower_color.rgb, dead_flower_color.rgb, world_blend_local);
		vec3 stem_rgb = mix(albedo2.rgb, dead_albedo2.rgb, world_blend_local);
		ALBEDO = mix(petal, stem_rgb, stem);
	} else {
		vec3 tip = mix(palette, mix(tip_color.rgb, dead_tip_color.rgb, world_blend_local), tip_brightness);
		ALBEDO = mix(palette * (1.0 - root_darkness), tip, smoothstep(0.0, 1.0, height)) * tone;
	}

	// Filo encendido cuando el frente cruza esta carta, mismo look que el piso. En reposo
	// abs(signed_edge) es enorme (burn_radius = 1e9) y esto queda en 0.
	float edge_glow = 1.0 - smoothstep(0.0, burn_edge, abs(signed_edge));
	EMISSION += burn_color.rgb * edge_glow * burn_heat;

	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float ndotl = max(dot(normalize(NORMAL), normalize(LIGHT)), 0.0);
	float wrapped = mix(ndotl, ndotl * 0.5 + 0.5, light_wrap);
	// Misma cuantizacion de siempre, abierta en base + cruce para poder meter la trama en el medio.
	// Con toon_dither_width en 0 colapsa a floor(wrapped * light_steps + 0.5), la linea original.
	// En Motor no se cuantiza nada: `wrapped` pasa derecho. El wrap (light_wrap) sobrevive a
	// proposito — no es cuantizacion sino como recibe la luz una hoja fina, y sin el el cesped se
	// pone negro de costado en cualquiera de los dos modelos.
	float stepped;
	if (light_model == 1) {
		stepped = wrapped;
	} else {
		float scaled = wrapped * light_steps;
		float base = floor(scaled);
		float within = scaled - base;
		float crossed;
		if (toon_dither_width > 0.0) {
			float ramp = clamp((within - (0.5 - toon_dither_width * 0.5)) / toon_dither_width, 0.0, 1.0);
			crossed = step(grass_dither_threshold(FRAGCOORD.xy, light_dither_pixel_size), ramp);
		} else {
			crossed = step(0.5, within);
		}
		// El clamp cubre el borde de arriba: con el patron de Ruido el umbral puede valer 0, y
		// step(0.0, 0.0) da 1, asi que un fragmento a plena luz se pasaria de 1.0 y quemaria pixeles.
		stepped = clamp((base + crossed) / light_steps, 0.0, 1.0);
	}
	// Sombra de nubes, SOLO para el sol: las luciernagas son OmniLight3D y ninguna nube las tapa.
	// Se multiplica DESPUES de cuantizar y no antes. Restando luz cruda, la nube solo aparece donde
	// N.L cae justo sobre el umbral de una banda -- sobre el cesped, que tiene la normal forzada a
	// (0,1,0), eso significa que no se veria nunca. Es la misma razon que pixel_toon_light deja
	// escrita para el piso.
	// El if no es cosmetico: get_cloud_noise() son DOS fetches de textura mas su matematica, y sin
	// esta guarda se pagaban en cada fragmento aunque la nube estuviera apagada. La condicion es un
	// uniform, o sea igual para todos los fragmentos, asi que la GPU la resuelve sin divergencia.
	float cloud = 1.0;
	if (LIGHT_IS_DIRECTIONAL && cloud_shadow_strength > 0.0) {
		cloud = mix(1.0, get_cloud_noise(v_world), cloud_shadow_strength);
	}
	stepped *= cloud;
	vec3 tint = mix(vec3(1.0), LIGHT_COLOR, light_color_amount);
	DIFFUSE_LIGHT += tint * stepped * ATTENUATION;

	// Brillo de punta. Es 1 bit y el borde lo decide la MISMA trama que las bandas, asi que el
	// brillo entra pixelado y tramado en vez de como un degradado suave que romperia el look.
	if (tip_glow > 0.0) {
		float tip_mask = smoothstep(tip_glow_start, 1.0, blade_height);
		float lit = clamp((wrapped - tip_glow_threshold) / max(1.0 - tip_glow_threshold, 0.001), 0.0, 1.0);
		// En Motor el brillo tambien deja de ser 1 bit: sin esto la escena queda lisa salvo las
		// puntas del cesped, que seguirian tramadas y se leerian como suciedad sobre el pasto.
		float spark = light_model == 1
				? lit * tip_mask
				: step(grass_dither_threshold(FRAGCOORD.xy, light_dither_pixel_size), lit * tip_mask);
		DIFFUSE_LIGHT += tint * spark * tip_glow * ATTENUATION * cloud;
	}
}

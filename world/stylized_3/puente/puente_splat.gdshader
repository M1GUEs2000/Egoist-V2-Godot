// Superficie pintada por splatmap (el puente de stylized_scene_3).
//
// El splatmap se pinta en Blender sobre la UV del modelo y dice QUE capa va en cada punto:
//   negro -> vacio (concreto)    azul -> piedra    verde -> cesped    rojo -> libre, por definir
// Los canales se leen como PESOS: un pixel mitad azul mitad verde mezcla piedra y cesped.
//
// Encima del splatmap, la ORIENTACION de la cara elige la VERSION de la capa: una capa puede tener
// una variante de pared (hoy solo la piedra: baldosas en el piso, ladrillo en la pared). Lo que mira
// hacia abajo (techo) cuenta como pared mientras no haya variante de techo.
//
// Las texturas de cada capa NO se eligen aca: las empuja SplatSurface (splat_surface.gd), que es
// el nodo que declara que significa cada color. Este shader solo sabe mezclar.
//
// El verde no es una textura: es el MISMO color de piso que el campo (zone_albedo de
// zonas.gdshaderinc), con sus zonas, manchones y viraje de mundo. Los uniforms de zonas los copia
// SplatSurface desde campo_ground.tres cada frame, asi el cesped del puente cae exactamente en el
// color del piso del campo aunque el panel lo este tuneando en vivo.
//
// OJO: Godot NO recompila este archivo cuando cambia un .gdshaderinc que incluye, y un cambio a este
// mismo archivo hecho desde afuera no se ve hasta que la ventana de Godot recupera el foco.
shader_type spatial;
render_mode specular_disabled;

#include "res://world/stylized_2/combinacion_v2/zonas.gdshaderinc"
#include "res://visual/camera_occlusion.gdshaderinc"
// La misma luz que el suelo y el cesped de nivel_6 (terrain_ground.gdshader): escalones/wrap de
// ControlsV2, sombra de nubes y sombra falsa de los arboles. SplatSurface copia sus uniforms desde
// el material del cesped, asi el splat se oscurece junto con el pasto.
#include "res://visual/terrain_grass/controls_light.gdshaderinc"

uniform float outline_mask = 1.0;
uniform float light_dither_pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;

float puente_bayer(vec2 fragcoord, float pixel_size) {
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

group_uniforms Splat;
uniform sampler2D splat_map : filter_linear, repeat_disable, hint_default_black;
// Cuanto se endurece el borde entre capas. 1 = el degrade tal cual se pinto; alto = corte seco,
// gana la capa con mas peso; menor a 1 = transicion mas suave y difusa.
uniform float blend_sharpness : hint_range(0.1, 16.0, 0.05) = 1.0;
// Metros que recorre UNA unidad de UV del modelo. La UV del puente tiene densidad pareja (smart UV),
// asi que con este numero el tamano de cada textura se puede dar en metros reales.
uniform float uv_meters : hint_range(1.0, 1000.0, 0.1) = 184.0;
uniform float normal_strength : hint_range(0.0, 6.0, 0.05) = 1.0;
// Cuanto oscurece el AO de cada capa. Es lo que da volumen con esta luz: el ambiente de la escena es
// un color plano que ignora la normal, asi que el normal map solo se lee donde pega el sol. El AO va
// directo al color y se ve igual a la sombra.
uniform float ao_strength : hint_range(0.0, 2.0, 0.05) = 1.0;

group_uniforms Orientacion;
// Franja de la transicion piso -> pared, medida en la Y de la normal del mundo (1 = mira arriba,
// 0 = vertical). Por encima de wall_end es piso puro; por debajo de wall_start, pared pura. La franja
// evita una linea marcada en la curva que une el piso con la pared.
uniform float wall_start : hint_range(-1.0, 1.0, 0.01) = 0.55;
uniform float wall_end : hint_range(-1.0, 1.0, 0.01) = 0.75;

group_uniforms Vacio;
uniform sampler2D void_albedo : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D void_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D void_ao : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec4 void_tint : source_color = vec4(1.0);
uniform float void_tile_meters : hint_range(0.1, 50.0, 0.1) = 4.0;

group_uniforms Piedra;
uniform sampler2D blue_albedo : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D blue_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D blue_ao : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec4 blue_tint : source_color = vec4(1.0);
uniform float blue_tile_meters : hint_range(0.1, 50.0, 0.1) = 3.0;

group_uniforms PiedraPared;
// Apagado = la piedra usa la misma textura en paredes que en el piso.
uniform bool blue_has_wall = false;
uniform sampler2D blue_wall_albedo : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D blue_wall_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D blue_wall_ao : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec4 blue_wall_tint : source_color = vec4(1.0);
uniform float blue_wall_tile_meters : hint_range(0.1, 50.0, 0.1) = 2.0;

group_uniforms Rojo;
uniform sampler2D red_albedo : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D red_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D red_ao : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec4 red_tint : source_color = vec4(1.0);
uniform float red_tile_meters : hint_range(0.1, 50.0, 0.1) = 4.0;

varying vec4 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = MODEL_MATRIX * vec4(VERTEX, 1.0);
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Donde se muestrean las zonas del cesped. En el piso es el XZ del mundo, igual que las matas, asi
// el color de abajo cae en la misma zona que la mata de arriba. En una PARED el XZ no cambia con la
// altura y la zona se estiraba en rayas verticales: ahi se le suma la altura, en proporcion a cuan
// empinada es la cara.
vec2 zone_coords(vec3 n) {
	float steep = 1.0 - abs(n.y);
	return world_pos.xz + vec2(world_pos.y) * steep;
}

vec2 layer_uv(vec2 uv, float tile_meters) {
	return uv * uv_meters / max(tile_meters, 0.01);
}

// Desempaqueta un normal map (convencion OpenGL, la de Godot). Se reconstruye Z a partir de XY
// porque Godot comprime los normal maps a dos canales: el azul que llega no es confiable.
vec3 unpack_normal(vec3 color) {
	vec2 xy = (color.xy * 2.0 - 1.0) * normal_strength;
	return vec3(xy, sqrt(max(0.0, 1.0 - dot(xy, xy))));
}

// Inclina `n` con un normal map dados los ejes de la imagen en el mundo: `right` es hacia donde
// crece la U, `up` hacia donde sube la imagen. Se ortogonalizan contra `n` para que las caras curvas
// (la union piso-pared) no se deformen.
vec3 perturb(vec3 n, vec3 right, vec3 up, vec3 tangent_normal) {
	vec3 t = normalize(right - n * dot(right, n));
	vec3 b = normalize(up - n * dot(up, n));
	return normalize(t * tangent_normal.x + b * tangent_normal.y + n * tangent_normal.z);
}

void fragment() {
	if (camera_occlusion_cut(world_pos.xyz, CAMERA_POSITION_WORLD,
			puente_bayer(FRAGCOORD.xy, light_dither_pixel_size))) {
		discard;
	}

	vec3 n_world = normalize(world_normal);
	vec3 splat = texture(splat_map, UV).rgb;
	// Orden de los pesos: x = vacio, y = rojo, z = verde, w = azul.
	vec4 weights = vec4(clamp(1.0 - (splat.r + splat.g + splat.b), 0.0, 1.0), splat.r, splat.g, splat.b);
	weights = pow(weights, vec4(blend_sharpness));
	weights /= max(weights.x + weights.y + weights.z + weights.w, 0.0001);

	// Cuanto de esta cara es pared. Lo que mira abajo (techo) cae del lado de pared.
	float wall = 1.0 - smoothstep(wall_start, wall_end, n_world.y);
	float blue_wall_weight = blue_has_wall ? weights.w * wall : 0.0;
	float blue_floor_weight = weights.w - blue_wall_weight;

	vec2 void_uv = layer_uv(UV, void_tile_meters);
	vec2 red_uv = layer_uv(UV, red_tile_meters);
	vec2 blue_uv = layer_uv(UV, blue_tile_meters);

	// --- Capas por UV: vacio, rojo, verde y la piedra del piso ---
	vec3 albedo = texture(void_albedo, void_uv).rgb * void_tint.rgb * weights.x;
	albedo += texture(red_albedo, red_uv).rgb * red_tint.rgb * weights.y;
	albedo += zone_albedo(zone_coords(n_world)) * weights.z;
	albedo += texture(blue_albedo, blue_uv).rgb * blue_tint.rgb * blue_floor_weight;

	float ao = texture(void_ao, void_uv).r * weights.x;
	ao += texture(red_ao, red_uv).r * weights.y;
	ao += weights.z; // el cesped no tiene AO propio
	ao += texture(blue_ao, blue_uv).r * blue_floor_weight;

	// Los normal maps por UV se mezclan en color y se desempaquetan una vez. El cesped y la parte de
	// pared cuentan como normal plana aca: la pared trae su propia normal abajo.
	vec3 flat_color = vec3(0.5, 0.5, 1.0);
	vec3 uv_normal_color = texture(void_normal, void_uv).rgb * weights.x;
	uv_normal_color += texture(red_normal, red_uv).rgb * weights.y;
	uv_normal_color += flat_color * (weights.z + blue_wall_weight);
	uv_normal_color += texture(blue_normal, blue_uv).rgb * blue_floor_weight;
	vec3 tn = unpack_normal(uv_normal_color);
	vec3 n_view = normalize(TANGENT * tn.x + BINORMAL * tn.y + NORMAL * tn.z);

	// --- Piedra de pared: proyectada desde el mundo, no por UV ---
	// La UV del puente es un smart UV que rota las islas: por UV los ladrillos saldrian acostados en
	// alguna pared. Proyectando desde el mundo la U corre a lo largo de la pared y la V es la altura,
	// asi el ladrillo siempre queda derecho. Se mezclan las dos proyecciones verticales (la que mira
	// a X y la que mira a Z) por cuanto mira la cara a cada eje: sin costura en las curvas.
	if (blue_wall_weight > 0.0) {
		vec2 axis = abs(n_world.xz);
		axis /= max(axis.x + axis.y, 0.0001);
		float tile = max(blue_wall_tile_meters, 0.01);
		vec2 uv_x = vec2(world_pos.z, -world_pos.y) / tile;
		vec2 uv_z = vec2(world_pos.x, -world_pos.y) / tile;
		vec3 wall_albedo = texture(blue_wall_albedo, uv_x).rgb * axis.x + texture(blue_wall_albedo, uv_z).rgb * axis.y;
		float wall_ao = texture(blue_wall_ao, uv_x).r * axis.x + texture(blue_wall_ao, uv_z).r * axis.y;
		vec3 wall_n_x = perturb(n_world, vec3(0.0, 0.0, 1.0), vec3(0.0, 1.0, 0.0), unpack_normal(texture(blue_wall_normal, uv_x).rgb));
		vec3 wall_n_z = perturb(n_world, vec3(1.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), unpack_normal(texture(blue_wall_normal, uv_z).rgb));
		vec3 wall_n_view = normalize((VIEW_MATRIX * vec4(normalize(wall_n_x * axis.x + wall_n_z * axis.y), 0.0)).xyz);

		albedo += wall_albedo * blue_wall_tint.rgb * blue_wall_weight;
		ao += wall_ao * blue_wall_weight;
		n_view = normalize(mix(n_view, wall_n_view, blue_wall_weight));
	}

	// Por encima de 1 exagera: 1 - (1 - ao) * fuerza.
	albedo *= clamp(1.0 - (1.0 - ao) * ao_strength, 0.0, 1.0);

	ALBEDO = albedo;
	NORMAL = n_view;
	SPECULAR = 0.0;
	ROUGHNESS = outline_mask;
}

// La misma luz que campo_ground.gdshader, para que el cesped del puente y el piso del campo se
// lean como la misma superficie.
void light() {
	float ndotl = controls_light_amount(dot(NORMAL, LIGHT), world_pos.xyz, LIGHT_IS_DIRECTIONAL, FRAGCOORD.xy);
	vec3 color = mix(vec3(dot(LIGHT_COLOR, vec3(0.2126, 0.7152, 0.0722))), LIGHT_COLOR, light_color_amount);
	DIFFUSE_LIGHT += ndotl * (color / PI) * controls_attenuation(ATTENUATION, world_pos.xyz, LIGHT_IS_DIRECTIONAL, INV_VIEW_MATRIX);
}

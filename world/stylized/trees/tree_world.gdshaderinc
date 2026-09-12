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

float world_sweep_blend(vec3 world_pos, out float signed_edge) {
	float eroded = distance(world_pos, burn_origin)
			+ (burn_value_noise(world_pos.xz * burn_erosion_scale) - 0.5) * burn_erosion;
	signed_edge = eroded - burn_radius;
	float target_blend = float(burn_world);
	float source_blend = 1.0 - target_blend;
	return mix(source_blend, target_blend, smoothstep(-burn_edge, burn_edge, -signed_edge));
}


vec3 tree_palette(vec3 origin, float blend) {
    float n2 = texture(albedo2_noise, origin.xz / max(albedo2_patch_size, 0.01)).r;
    float n3 = texture(albedo3_noise, origin.xz / max(albedo3_patch_size, 0.01)).r;
    vec3 living = albedo1.rgb;
    vec3 dead = dead_albedo1.rgb;
    if (n2 > albedo2_threshold) { living = albedo2.rgb; dead = dead_albedo2.rgb; }
    if (n3 > albedo3_threshold) { living = albedo3.rgb; dead = dead_albedo3.rgb; }
    if (hash(origin.xz) < random_variation) { living = albedo3.rgb; dead = dead_albedo3.rgb; }
    return mix(living, dead, blend);
}

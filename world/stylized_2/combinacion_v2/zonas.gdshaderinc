// Zonas de color de Combinacion v2. Igual que v1 (tres colores planos por umbral contra dos
// ruidos) pero cada zona ahora lleva TRES colores en vez de dos: el normal, su oscuro y el de la
// PUNTA. Asi se puede aclarar u oscurecer las puntas por area, no con un solo color global.
//
// LO INCLUYEN EL CESPED Y EL PISO. Es la unica forma de garantizar que el suelo debajo de una mata
// caiga en la misma zona que la mata. El piso ignora el color de punta (no tiene puntas), pero lee
// los mismos umbrales y ruidos.
//
// v2 sigue siendo SOLO mundo vivo: no hay dead_albedo* ni world_blend.

group_uniforms Zonas;
uniform vec4 albedo1 : source_color = vec4(0.52156866, 0.7529412, 0.6313726, 1.0);
uniform vec4 albedo2 : source_color = vec4(0.5176471, 0.7882353, 0.827451, 1.0);
uniform vec4 albedo3 : source_color = vec4(0.47058824, 0.7529412, 0.75686276, 1.0);
uniform sampler2D albedo2_noise : repeat_enable, filter_linear;
uniform sampler2D albedo3_noise : repeat_enable, filter_linear;
uniform float albedo2_patch_size : hint_range(0.5, 200.0, 0.1) = 76.0;
uniform float albedo3_patch_size : hint_range(0.5, 200.0, 0.1) = 64.7;
uniform float albedo2_threshold : hint_range(0.0, 1.0, 0.005) = 0.53;
uniform float albedo3_threshold : hint_range(0.0, 1.0, 0.005) = 0.59;

group_uniforms Oscuros;
// El oscuro PROPIO de cada zona: su color con mas saturacion y menos valor, para que el manchon
// siga siendo celeste/verde y no gris.
uniform vec4 albedo1_dark : source_color = vec4(0.16831375, 0.4367059, 0.29568632, 1.0);
uniform vec4 albedo2_dark : source_color = vec4(0.12054906, 0.43443137, 0.47992158, 1.0);
uniform vec4 albedo3_dark : source_color = vec4(0.10690196, 0.43443139, 0.4389804, 1.0);
uniform sampler2D shade_noise : repeat_enable, filter_linear;
uniform float shade_scale : hint_range(0.001, 0.5, 0.001) = 0.04;
uniform float shade_steps : hint_range(2.0, 8.0, 1.0) = 4.0;
// Hasta donde puede bajar el manchon. ALTO = variacion sutil que se lee como volumen; BAJO = matas
// enteras del color oscuro, que se leen como una sombra tirada encima.
uniform float shade_floor : hint_range(0.0, 1.0, 0.01) = 0.7;
uniform float shade_amount : hint_range(0.0, 1.0, 0.05) = 1.0;

group_uniforms Puntas;
// El color de PUNTA de cada zona. Poner uno mas claro que su albedo aclara las puntas de esa area;
// uno mas oscuro las apaga. Es por zona justamente para poder tener un area con puntas encendidas
// y otra con puntas apagadas sin tocar el resto.
uniform vec4 albedo1_tip : source_color = vec4(0.88, 0.95, 0.80, 1.0);
uniform vec4 albedo2_tip : source_color = vec4(0.84, 0.96, 0.98, 1.0);
uniform vec4 albedo3_tip : source_color = vec4(0.80, 0.94, 0.95, 1.0);

// Devuelve los tres colores de la zona que le toca a ese punto del mundo. El cesped le pasa el
// origen de la mata; el piso, el punto del fragmento.
void zone_colors(vec2 world_xz, out vec3 base, out vec3 dark, out vec3 tip) {
	float n2 = texture(albedo2_noise, world_xz / max(albedo2_patch_size, 0.01)).r;
	float n3 = texture(albedo3_noise, world_xz / max(albedo3_patch_size, 0.01)).r;
	base = albedo1.rgb;
	dark = albedo1_dark.rgb;
	tip = albedo1_tip.rgb;
	if (n2 > albedo2_threshold) { base = albedo2.rgb; dark = albedo2_dark.rgb; tip = albedo2_tip.rgb; }
	if (n3 > albedo3_threshold) { base = albedo3.rgb; dark = albedo3_dark.rgb; tip = albedo3_tip.rgb; }
}

// Todo lo que el CESPED necesita de la zona, en UNA sola pasada: el color de la base ya con el
// manchon aplicado, y el color de punta de esa misma zona.
//
// Existe como funcion propia por un motivo de costo, no de prolijidad: el fragment del cesped
// necesita las dos cosas, y pidiendolas por separado (zone_albedo + zone_colors) los dos ruidos de
// zona se muestreaban DOS VECES por fragmento -- 5 muestras donde alcanzan 3. Con una sola llamada
// aca adentro se comparte el trabajo.
void zone_shaded(vec2 world_xz, out vec3 shaded, out vec3 tip) {
	vec3 base;
	vec3 dark;
	zone_colors(world_xz, base, dark, tip);
	float shade = texture(shade_noise, world_xz * shade_scale).r;
	// Remapear ANTES de cuantizar, igual que grass_billboard.gdshader: asi las bandas se reparten
	// dentro del rango util en vez de gastarse en oscuros que no queremos ver.
	shade = mix(shade_floor, 1.0, clamp(shade, 0.0, 1.0));
	shade = ceil(shade * shade_steps) / shade_steps;
	shaded = mix(base, mix(dark, base, shade), shade_amount);
}

// La version para el PISO, que no tiene puntas y solo quiere el color de la zona con su manchon.
vec3 zone_albedo(vec2 world_xz) {
	vec3 shaded;
	vec3 tip;
	zone_shaded(world_xz, shaded, tip);
	return shaded;
}

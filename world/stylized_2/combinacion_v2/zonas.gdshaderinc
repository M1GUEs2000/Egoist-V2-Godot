// Zonas de color de Combinacion v2. Igual que v1 (tres colores planos por umbral contra dos
// ruidos) pero cada zona ahora lleva TRES colores en vez de dos: el normal, su oscuro y el de la
// PUNTA. Asi se puede aclarar u oscurecer las puntas por area, no con un solo color global.
//
// LO INCLUYEN EL CESPED Y EL PISO. Es la unica forma de garantizar que el suelo debajo de una mata
// caiga en la misma zona que la mata. El piso ignora el color de punta (no tiene puntas), pero lee
// los mismos umbrales y ruidos.
//
// Cada zona lleva ADEMAS su trio del mundo muerto, y el viraje entra por el mismo frente esferico
// que usan los arboles (world_sweep.gdshaderinc, no una copia): si el pasto y el tronco que tiene al
// lado midieran el frente con ruidos distintos, la onda los cruzaria con formas distintas y se veria
// una costura justo en el borde, que es lo unico que el ojo mira mientras pasa el barrido.
#include "res://world/stylized/trees/world_sweep.gdshaderinc"

// El frente se mide SIEMPRE a la altura del origen del burn, no a la del fragmento: el pasto y el
// piso tienen que virar como una sola superficie, y una mata de 90 cm que se diera vuelta antes que
// la tierra que tiene debajo se leeria como que flota.
float zone_world_blend(vec2 world_xz) {
	float edge;
	return world_sweep_blend(vec3(world_xz.x, burn_origin.y, world_xz.y), edge);
}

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

group_uniforms MundoMuerto;
// El mismo juego de nueve colores, del otro lado del viraje. Van COMPLETOS y no como un tinte global
// sobre los vivos: el mundo muerto no es el vivo desaturado, tiene sus propias zonas, y un solo
// multiplicador dejaria los tres manchones a la misma distancia relativa que en el vivo, o sea el
// mismo campo pintado de otro color en vez de otro campo.
// Los tres base arrancan en los valores de grass_new, que es la paleta muerta que ya usa el resto
// del proyecto: asi el campo cae en el mismo mundo que los arboles y el greybox.
uniform vec4 dead_albedo1 : source_color = vec4(0.023529412, 0.6431373, 0.6117647, 1.0);
uniform vec4 dead_albedo2 : source_color = vec4(0.11372549, 0.25490198, 0.35686275, 1.0);
uniform vec4 dead_albedo3 : source_color = vec4(0.0627451, 0.4392157, 0.4862745, 1.0);
uniform vec4 dead_albedo1_dark : source_color = vec4(0.012, 0.33, 0.315, 1.0);
uniform vec4 dead_albedo2_dark : source_color = vec4(0.055, 0.13, 0.185, 1.0);
uniform vec4 dead_albedo3_dark : source_color = vec4(0.03, 0.225, 0.25, 1.0);
uniform vec4 dead_albedo1_tip : source_color = vec4(0.45, 0.72, 0.70, 1.0);
uniform vec4 dead_albedo2_tip : source_color = vec4(0.35, 0.42, 0.55, 1.0);
uniform vec4 dead_albedo3_tip : source_color = vec4(0.40, 0.62, 0.66, 1.0);

// Devuelve los tres colores de la zona que le toca a ese punto del mundo, ya virados al mundo que
// corresponda. El cesped le pasa el origen de la mata; el piso, el punto del fragmento.
//
// La zona se elige UNA vez y despues se mezcla vivo contra muerto DENTRO de esa zona. Al reves --
// elegir zona por mundo y mezclar -- los umbrales de los dos mundos podrian caer en zonas distintas
// y a mitad del viraje aparecerian colores que no estan en ninguna de las dos paletas.
void zone_colors(vec2 world_xz, out vec3 base, out vec3 dark, out vec3 tip) {
	float n2 = texture(albedo2_noise, world_xz / max(albedo2_patch_size, 0.01)).r;
	float n3 = texture(albedo3_noise, world_xz / max(albedo3_patch_size, 0.01)).r;
	base = albedo1.rgb;
	dark = albedo1_dark.rgb;
	tip = albedo1_tip.rgb;
	vec3 dead_base = dead_albedo1.rgb;
	vec3 dead_dark = dead_albedo1_dark.rgb;
	vec3 dead_tip = dead_albedo1_tip.rgb;
	if (n2 > albedo2_threshold) {
		base = albedo2.rgb; dark = albedo2_dark.rgb; tip = albedo2_tip.rgb;
		dead_base = dead_albedo2.rgb; dead_dark = dead_albedo2_dark.rgb; dead_tip = dead_albedo2_tip.rgb;
	}
	if (n3 > albedo3_threshold) {
		base = albedo3.rgb; dark = albedo3_dark.rgb; tip = albedo3_tip.rgb;
		dead_base = dead_albedo3.rgb; dead_dark = dead_albedo3_dark.rgb; dead_tip = dead_albedo3_tip.rgb;
	}
	float blend = zone_world_blend(world_xz);
	base = mix(base, dead_base, blend);
	dark = mix(dark, dead_dark, blend);
	tip = mix(tip, dead_tip, blend);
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

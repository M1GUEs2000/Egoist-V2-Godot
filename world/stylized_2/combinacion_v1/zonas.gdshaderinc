// Zonas de color de Combinacion v1: la paleta del cesped de IslandGrass
// (world/stylized/stylized_grass.gdshader) reducida a lo minimo -- tres colores planos elegidos
// por UMBRAL contra dos ruidos, sin degradados.
//
// LO INCLUYEN EL CESPED Y EL PISO, a proposito. Es la unica forma de garantizar que el suelo que
// esta debajo de una mata caiga en la MISMA zona que la mata: si cada shader declarara su propia
// copia de los uniforms, alcanza con que un .tres quede con un umbral distinto para que el parche
// de cesped y el parche de piso se corran uno respecto del otro.
//
// v1 es SOLO mundo vivo: no hay dead_albedo* ni world_blend todavia.

group_uniforms Zonas;
// Color de FONDO: el que se ve donde no cae ningun parche.
uniform vec4 albedo1 : source_color = vec4(0.52156866, 0.7529412, 0.6313726, 1.0);
// Primer parche. Pisa al fondo donde su ruido cruza el umbral.
uniform vec4 albedo2 : source_color = vec4(0.5176471, 0.7882353, 0.827451, 1.0);
// Segundo parche. Pisa a los dos anteriores donde se solapan.
uniform vec4 albedo3 : source_color = vec4(0.47058824, 0.7529412, 0.75686276, 1.0);
uniform sampler2D albedo2_noise : repeat_enable, filter_linear;
uniform sampler2D albedo3_noise : repeat_enable, filter_linear;
// Cada cuantos METROS se repite cada ruido: el ancho del manchon.
uniform float albedo2_patch_size : hint_range(0.5, 200.0, 0.1) = 76.0;
uniform float albedo3_patch_size : hint_range(0.5, 200.0, 0.1) = 64.7;
// Piso que el ruido tiene que cruzar para que el parche aparezca. MAS BAJO = parche mas grande.
uniform float albedo2_threshold : hint_range(0.0, 1.0, 0.005) = 0.53;
uniform float albedo3_threshold : hint_range(0.0, 1.0, 0.005) = 0.59;

group_uniforms Oscuros;
// El OSCURO PROPIO de cada zona: es lo que da la lectura de "hay algo ahi" en el cesped del
// tutorial. No es el color claro multiplicado por un numero -- eso solo lo apaga hacia negro y
// desatura. Cada uno es su color con MAS saturacion y MENOS valor, asi el manchon oscuro sigue
// siendo celeste/verde y no gris.
uniform vec4 albedo1_dark : source_color = vec4(0.16831375, 0.4367059, 0.29568632, 1.0);
uniform vec4 albedo2_dark : source_color = vec4(0.12054906, 0.43443137, 0.47992158, 1.0);
uniform vec4 albedo3_dark : source_color = vec4(0.10690196, 0.43443139, 0.4389804, 1.0);
// El ruido que decide donde cae el manchon oscuro. Es el mismo mecanismo que la "Color Variation"
// de grass_billboard.gdshader: se muestrea en coordenadas de MUNDO y se cuantiza en bandas, para
// que el borde entre claro y oscuro sea duro y se lea como una mancha, no como un degradado.
uniform sampler2D shade_noise : repeat_enable, filter_linear;
uniform float shade_scale : hint_range(0.001, 0.5, 0.001) = 0.04;
uniform float shade_steps : hint_range(2.0, 8.0, 1.0) = 4.0;
// HASTA DONDE puede bajar el manchon. Es el knob que separa "profundidad" de "mancha negra":
// el ruido crudo llega a 0 y pinta matas enteras del color oscuro, que se leen como una sombra
// tirada encima. grass_billboard.gdshader nunca baja de ~0.71 ((n + 2.5) / 3.5) y por eso su
// variacion se lee como volumen. 1.0 apaga el manchon; 0.0 deja pasar el oscuro entero.
uniform float shade_floor : hint_range(0.0, 1.0, 0.01) = 0.7;
// Cuanto entra el oscuro. A 0 la zona sale plana (asi arranca el piso, como el piso del tutorial);
// a 1 el manchon se ve entero. El cesped arranca en 1.
uniform float shade_amount : hint_range(0.0, 1.0, 0.05) = 1.0;

// Toma coordenadas de MUNDO (XZ). El cesped le pasa el origen de la mata y el piso el punto del
// fragmento: como la mata esta parada sobre ese punto, los dos leen el mismo valor de ruido.
vec3 zone_albedo(vec2 world_xz) {
	float n2 = texture(albedo2_noise, world_xz / max(albedo2_patch_size, 0.01)).r;
	float n3 = texture(albedo3_noise, world_xz / max(albedo3_patch_size, 0.01)).r;
	vec3 zone = albedo1.rgb;
	vec3 zone_dark = albedo1_dark.rgb;
	if (n2 > albedo2_threshold) { zone = albedo2.rgb; zone_dark = albedo2_dark.rgb; }
	if (n3 > albedo3_threshold) { zone = albedo3.rgb; zone_dark = albedo3_dark.rgb; }

	float shade = texture(shade_noise, world_xz * shade_scale).r;
	// Remapear ANTES de cuantizar, igual que el tutorial: asi las bandas se reparten dentro del
	// rango util en vez de gastarse en oscuros que no queremos ver.
	shade = mix(shade_floor, 1.0, clamp(shade, 0.0, 1.0));
	shade = ceil(shade * shade_steps) / shade_steps;
	// shade = 1 -> color claro; shade bajo -> el oscuro de ESA zona.
	return mix(zone, mix(zone_dark, zone, shade), shade_amount);
}

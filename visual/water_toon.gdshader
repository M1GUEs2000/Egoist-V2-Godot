shader_type spatial;

// Agua estilizada (Wind Waker) para el look pixel/toon del proyecto.
//
// La ESPUMA es un port del shader 2D de godotshaders.com "Wind Waker style water"
// (ver waterlayer/circ abajo). El resto -- olas de vertice, rampa de azules, orilla
// por profundidad y alpha -- es propio y esta tuneado; no tocarlo al iterar la espuma.
//
// Capas:
//   Base      -> el azul del agua, con la altura de ola CUANTIZADA en bandas planas.
//   Highlight -> la banda de cresta, apenas mas clara: no compite con el blanco.
//   Support   -> las vetas de espuma (el port).
//   Impact    -> anillo de espuma en la orilla, por diferencia de profundidad.
//
// `depth_draw_never` NO es opcional: con depth write el agua entra en el prepass y
// termina leyendo SU PROPIA profundidad, o sea water_depth ~ 0 en todas partes. El
// sintoma es agua lavada y sin orilla, con el alpha clavado en `alpha_shore`.
//
// unshaded: el escalonado de luz NO sale de la direccional, sale de `color_steps`.
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

group_uniforms Olas;
uniform float wave_speed : hint_range(0.0, 3.0) = 0.6;
uniform float wave_scale : hint_range(0.02, 2.0) = 0.35;
// Desplazamiento vertical del vertice, en metros. Necesita subdivision en el PlaneMesh.
uniform float wave_height : hint_range(0.0, 3.0) = 0.25;
uniform vec2 wave_dir_a = vec2(1.0, 0.35);
uniform vec2 wave_dir_b = vec2(-0.4, 1.0);

group_uniforms Color;
/* OJO: estos ocho colores NO se editan aca ni en water_toon_material.tres. Los escribe
   visual/world_visual.gd al abrir la escena, sacandolos de data/world_visual_tuning.tres, que es
   la fuente unica de toda la paleta atmosferica del proyecto (cielo, nubes, mar, luz). Los
   valores de abajo son solo el fallback para cuando la escena no tiene un nodo WorldVisual.

   El material del agua conserva lo que NO es paleta: olas, tamano y velocidad de espuma, orilla,
   transparencia. Eso si se tunea ahi. */
// El azul es casi UN SOLO TONO a proposito: el contraste lo pone el blanco.
uniform vec4 deep_color : source_color = vec4(0.28627452, 0.60784316, 0.7607843, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.3647059, 0.6666667, 0.78431374, 1.0);
uniform vec4 crest_color : source_color = vec4(0.4862745, 0.7647059, 0.81960785, 1.0);
uniform vec4 foam_color : source_color = vec4(0.8666667, 0.8745098, 0.8627451, 1.0);
uniform int color_steps : hint_range(2, 8) = 3;

group_uniforms ColorMundoMuerto;
/* La MISMA paleta de arriba, pero del otro lado. `world_blend` (0 = vivo, 1 = muerto) mezcla las
   dos capa por capa: lo publica visual/world_visual.gd y durante el world switch viaja de una
   punta a la otra en lo que tarda la onda en llegar a su alcance maximo, asi que el mar vira
   progresivamente y termina junto con la geometria que barre el frente.

   El mar NO se barre por posicion como el resto del greybox (world_burn.gdshader): es un plano
   enorme y unico, y un frente esferico cruzandolo dejaria media pantalla de agua de cada color
   con un corte duro en el medio. Vira parejo, que ademas es lo que hace el cielo.

   Se mezclan los COLORES y no el resultado final: mezclar dos veces el shader entero costaria el
   doble de espuma y de orilla para el mismo pixel, y ademas la espuma de las dos paletas se
   cruzaria consigo misma en el medio de la transicion. */
uniform vec4 deep_color_dead : source_color = vec4(0.019607844, 0.60784316, 0.60784316, 1.0);
uniform vec4 shallow_color_dead : source_color = vec4(0.03137255, 0.6862745, 0.61960787, 1.0);
uniform vec4 crest_color_dead : source_color = vec4(0.05882353, 0.8117647, 0.6431373, 1.0);
uniform vec4 foam_color_dead : source_color = vec4(0.654902, 0.654902, 0.654902, 1.0);
// 0 = mundo vivo, 1 = mundo muerto. Global del proyecto (project.godot > shader_globals): sin
// WorldVisual en la escena queda en 0 y el agua se dibuja siempre con la paleta viva.
global uniform float world_blend;

group_uniforms Espuma;
// Cuantos METROS de mundo mide un tile de espuma. Es el unico knob de tamano.
// El patron tiene 75 circulos por tile SIEMPRE: subirlo no agrega espuma, la agranda
// (te acerca al patron), bajarlo la achica hasta volverla motas.
uniform float foam_tile : hint_range(2.0, 200.0) = 40.0;
// Velocidad de la distorsion que arrastra el patron. Es el `distortion_speed` original.
uniform float foam_speed : hint_range(0.0, 6.0) = 1.5;

group_uniforms Orilla;
uniform float shore_distance : hint_range(0.0, 12.0) = 2.2;
uniform float shore_width : hint_range(0.0, 1.0) = 0.55;
uniform float shore_noise : hint_range(0.0, 1.0) = 0.35;

group_uniforms Transparencia;
uniform float alpha_shore : hint_range(0.0, 1.0) = 0.35;
uniform float alpha_deep : hint_range(0.0, 1.0) = 0.95;
uniform float depth_fade : hint_range(0.5, 40.0) = 8.0;

// En Godot 4.7 el built-in DEPTH_TEXTURE ya no existe: va como sampler con hint.
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

const float TWOPI = 6.283185307;
const float SIXPI = 18.84955592;

varying float wave_h;
varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Solo la usa el desorden del borde de la orilla.
float fbm2(vec2 p) {
	return 0.85 * value_noise(p) + 0.15 * value_noise(p * 2.0 + vec2(37.1, 11.7));
}

float wave_field(vec2 p, float t) {
	vec2 a = normalize(wave_dir_a);
	vec2 b = normalize(wave_dir_b);
	float w = sin(dot(p, a) * wave_scale + t);
	w += 0.6 * sin(dot(p, b) * wave_scale * 1.7 - t * 1.3);
	w += 0.35 * sin(dot(p, normalize(a + b)) * wave_scale * 3.1 + t * 0.7);
	return w / 1.95;
}

float quantize(float v, int steps) {
	float s = float(steps);
	return floor(clamp(v, 0.0, 0.9999) * s) / max(s - 1.0, 1.0);
}

// Un circulo de borde DURO. Devuelve -1.0 adentro y 0.0 afuera.
// El min(c, 1.0 - c) mide la distancia envolviendo el tile, asi el patron cierra
// contra si mismo en los bordes y no se ve la costura del mod().
float circ(vec2 pos, vec2 c, float s) {
	c = abs(pos - c);
	c = min(c, 1.0 - c);
	return smoothstep(0.0, 0.002, sqrt(s) - sqrt(dot(c, c))) * -1.0;
}

// EL corazon del look, y lo que yo habia entendido al reves.
// Arranca en 1.0 y le RESTA 75 circulos de posicion y radio fijos; con el max() final
// queda una mascara binaria: 0 donde hay circulo, 1 en los huecos. La espuma se pinta
// donde vale 1, o sea que la espuma es el ESPACIO NEGATIVO entre circulos superpuestos.
// Por eso las bandas blancas se conectan solas y tienen borde de arcos: son los
// intersticios de un empaquetado. Ni un umbral sobre ruido (manchas) ni una curva de
// nivel (anillos) producen esa forma.
float waterlayer(vec2 uv) {
	uv = mod(uv, 1.0);
	float ret = 1.0;
	ret += circ(uv, vec2(0.37378, 0.277169), 0.0268181);
	ret += circ(uv, vec2(0.0317477, 0.540372), 0.0193742);
	ret += circ(uv, vec2(0.430044, 0.882218), 0.0232337);
	ret += circ(uv, vec2(0.641033, 0.695106), 0.0117864);
	ret += circ(uv, vec2(0.0146398, 0.0791346), 0.0299458);
	ret += circ(uv, vec2(0.43871, 0.394445), 0.0289087);
	ret += circ(uv, vec2(0.909446, 0.878141), 0.028466);
	ret += circ(uv, vec2(0.310149, 0.686637), 0.0128496);
	ret += circ(uv, vec2(0.928617, 0.195986), 0.0152041);
	ret += circ(uv, vec2(0.0438506, 0.868153), 0.0268601);
	ret += circ(uv, vec2(0.308619, 0.194937), 0.00806102);
	ret += circ(uv, vec2(0.349922, 0.449714), 0.00928667);
	ret += circ(uv, vec2(0.0449556, 0.953415), 0.023126);
	ret += circ(uv, vec2(0.117761, 0.503309), 0.0151272);
	ret += circ(uv, vec2(0.563517, 0.244991), 0.0292322);
	ret += circ(uv, vec2(0.566936, 0.954457), 0.00981141);
	ret += circ(uv, vec2(0.0489944, 0.200931), 0.0178746);
	ret += circ(uv, vec2(0.569297, 0.624893), 0.0132408);
	ret += circ(uv, vec2(0.298347, 0.710972), 0.0114426);
	ret += circ(uv, vec2(0.878141, 0.771279), 0.00322719);
	ret += circ(uv, vec2(0.150995, 0.376221), 0.00216157);
	ret += circ(uv, vec2(0.119673, 0.541984), 0.0124621);
	ret += circ(uv, vec2(0.629598, 0.295629), 0.0198736);
	ret += circ(uv, vec2(0.334357, 0.266278), 0.0187145);
	ret += circ(uv, vec2(0.918044, 0.968163), 0.0182928);
	ret += circ(uv, vec2(0.965445, 0.505026), 0.006348);
	ret += circ(uv, vec2(0.514847, 0.865444), 0.00623523);
	ret += circ(uv, vec2(0.710575, 0.0415131), 0.00322689);
	ret += circ(uv, vec2(0.71403, 0.576945), 0.0215641);
	ret += circ(uv, vec2(0.748873, 0.413325), 0.0110795);
	ret += circ(uv, vec2(0.0623365, 0.896713), 0.0236203);
	ret += circ(uv, vec2(0.980482, 0.473849), 0.00573439);
	ret += circ(uv, vec2(0.647463, 0.654349), 0.0188713);
	ret += circ(uv, vec2(0.651406, 0.981297), 0.00710875);
	ret += circ(uv, vec2(0.428928, 0.382426), 0.0298806);
	ret += circ(uv, vec2(0.811545, 0.62568), 0.00265539);
	ret += circ(uv, vec2(0.400787, 0.74162), 0.00486609);
	ret += circ(uv, vec2(0.331283, 0.418536), 0.00598028);
	ret += circ(uv, vec2(0.894762, 0.0657997), 0.00760375);
	ret += circ(uv, vec2(0.525104, 0.572233), 0.0141796);
	ret += circ(uv, vec2(0.431526, 0.911372), 0.0213234);
	ret += circ(uv, vec2(0.658212, 0.910553), 0.000741023);
	ret += circ(uv, vec2(0.514523, 0.243263), 0.0270685);
	ret += circ(uv, vec2(0.0249494, 0.252872), 0.00876653);
	ret += circ(uv, vec2(0.502214, 0.47269), 0.0234534);
	ret += circ(uv, vec2(0.693271, 0.431469), 0.0246533);
	ret += circ(uv, vec2(0.415, 0.884418), 0.0271696);
	ret += circ(uv, vec2(0.149073, 0.41204), 0.00497198);
	ret += circ(uv, vec2(0.533816, 0.897634), 0.00650833);
	ret += circ(uv, vec2(0.0409132, 0.83406), 0.0191398);
	ret += circ(uv, vec2(0.638585, 0.646019), 0.0206129);
	ret += circ(uv, vec2(0.660342, 0.966541), 0.0053511);
	ret += circ(uv, vec2(0.513783, 0.142233), 0.00471653);
	ret += circ(uv, vec2(0.124305, 0.644263), 0.00116724);
	ret += circ(uv, vec2(0.99871, 0.583864), 0.0107329);
	ret += circ(uv, vec2(0.894879, 0.233289), 0.00667092);
	ret += circ(uv, vec2(0.246286, 0.682766), 0.00411623);
	ret += circ(uv, vec2(0.0761895, 0.16327), 0.0145935);
	ret += circ(uv, vec2(0.949386, 0.802936), 0.0100873);
	ret += circ(uv, vec2(0.480122, 0.196554), 0.0110185);
	ret += circ(uv, vec2(0.896854, 0.803707), 0.013969);
	ret += circ(uv, vec2(0.292865, 0.762973), 0.00566413);
	ret += circ(uv, vec2(0.0995585, 0.117457), 0.00869407);
	ret += circ(uv, vec2(0.377713, 0.00335442), 0.0063147);
	ret += circ(uv, vec2(0.506365, 0.531118), 0.0144016);
	ret += circ(uv, vec2(0.408806, 0.894771), 0.0243923);
	ret += circ(uv, vec2(0.143579, 0.85138), 0.00418529);
	ret += circ(uv, vec2(0.0902811, 0.181775), 0.0108896);
	ret += circ(uv, vec2(0.780695, 0.394644), 0.00475475);
	ret += circ(uv, vec2(0.298036, 0.625531), 0.00325285);
	ret += circ(uv, vec2(0.218423, 0.714537), 0.00157212);
	ret += circ(uv, vec2(0.658836, 0.159556), 0.00225897);
	ret += circ(uv, vec2(0.987324, 0.146545), 0.0288391);
	ret += circ(uv, vec2(0.222646, 0.251694), 0.00092276);
	ret += circ(uv, vec2(0.159826, 0.528063), 0.00605293);
	return max(ret, 0.0);
}

// La distorsion del original: dos ondas cruzadas que arrastran el patron.
// ponytail: el original tiene ademas un parallax por `cdir`, pero lo llama con
// cdir = (0,1,0), o sea a = 0.025*cdir.xz/cdir.y = 0 y las dos lineas no hacen nada.
// Codigo muerto en el original; no se porta.
vec2 foam_distortion(vec2 uv, float t) {
	float d1 = mod(uv.x + uv.y, TWOPI);
	float d2 = mod((uv.x + uv.y + 0.25) * 1.3, SIXPI);
	d1 = t * 0.07 + d1;
	d2 = t * 0.5 + d2;
	return vec2(sin(d1) * 0.15 + sin(d2) * 0.05, cos(d1) * 0.15 + cos(d2) * 0.05);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wave_h = wave_field(wp.xz, TIME * wave_speed);
	VERTEX.y += wave_h * wave_height;
	wp.y += wave_h * wave_height;
	world_pos = wp;
}

void fragment() {
	// --- Profundidad de la escena detras del agua (orilla + fade) ---
	float raw_depth = texture(depth_tex, SCREEN_UV).x;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view.xyz /= view.w;
	float water_depth = max(VERTEX.z - view.z, 0.0);

	// --- Paleta del mundo: vivo, muerto, o el punto exacto del viraje en el que estamos ---
	float blend = clamp(world_blend, 0.0, 1.0);
	vec3 deep = mix(deep_color.rgb, deep_color_dead.rgb, blend);
	vec3 shallow = mix(shallow_color.rgb, shallow_color_dead.rgb, blend);
	vec3 crest = mix(crest_color.rgb, crest_color_dead.rgb, blend);
	vec3 foam_tint = mix(foam_color.rgb, foam_color_dead.rgb, blend);

	// --- Base + Highlight: la rampa cuantizada del azul ---
	float h = wave_h * 0.5 + 0.5;
	float band = quantize(h, color_steps);
	vec3 col = mix(deep, shallow, clamp(band * 2.0, 0.0, 1.0));
	col = mix(col, crest, clamp(band * 2.0 - 1.0, 0.0, 1.0));

	// --- Support: la espuma ---
	// El patron se muestrea en METROS DE MUNDO, no en UV del plano: asi el tamano no
	// cambia si se agranda el mesh, y dos planos de agua distintos calzan entre si.
	float t = TIME * foam_speed;
	vec2 uv = world_pos.xz / max(foam_tile, 0.001);
	vec2 dist = foam_distortion(uv, t);
	// Coordenada espejada respecto de la capa base, igual que el original.
	float foam = waterlayer(vec2(1.0) - uv - dist.yx);

	// --- Impact: anillo de espuma en la orilla ---
	float shore = 1.0 - smoothstep(0.0, max(shore_distance, 0.001), water_depth);
	float shore_wobble = (fbm2(world_pos.xz * 0.09 - t * 0.1) - 0.5) * shore_noise;
	// ponytail: borde fijo. La orilla SI es un area rellena (el agua baja tocando el
	// fondo), no un patron de tile; su dureza no comparte knob con la espuma.
	float shore_foam = smoothstep(-0.02, 0.02, shore + shore_wobble - (1.0 - shore_width));

	float foam_mask = clamp(foam + shore_foam, 0.0, 1.0);
	col = mix(col, foam_tint, foam_mask);

	// --- Alpha: translucida en la orilla, solida en lo hondo ---
	float a = mix(alpha_shore, alpha_deep, smoothstep(0.0, depth_fade, water_depth));
	a = mix(a, 1.0, foam_mask);

	ALBEDO = col;
	ALPHA = a;
}

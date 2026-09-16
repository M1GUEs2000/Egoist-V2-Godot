// Combinacion v3 -- cesped de MALLA 3D.
// Es el mismo cesped que Combinacion v2 (zonas por parche, manchon oscuro, color de punta por zona
// y brillo de punta tramado del cesped de IslandGrass) pero sobre la mata real de
// `assets/models/cesped_referencia/grass_medium.glb` en vez de la carta con alpha del tutorial.
//
// Lo UNICO que cambia respecto de v2 es la FORMA:
//   - no hay billboard: la mata es geometria, girarla hacia la camara la aplastaria;
//   - no hay alpha scissor ni textura de silueta: la brizna ya es geometria opaca;
//   - cull_disabled, porque las hojas del modelo son de una sola cara (two-sided en el original).
// Todo lo demas -- zonas, manchon, puntas, trama, viento, `light()` -- es el mismo codigo que v2.
shader_type spatial;
// `world_vertex_coords`: en vertex() el VERTEX ya viene en espacio de MUNDO. Es lo que permite
// empujar la mata con el viento en una direccion del mundo sin invertir matrices por vertice --
// v2 no lo necesitaba porque su billboard ya dejaba el vertice en espacio de vista.
render_mode cull_disabled, world_vertex_coords;

#include "res://world/stylized_2/combinacion_v2/zonas.gdshaderinc"

group_uniforms Shape;
// Cuanto se dobla la mata con el viento. Es el mismo knob que v2; sobre geometria conviene mas
// bajo que sobre la carta, porque aca se dobla cada hoja y no una silueta plana.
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
// hoja entera y lava el color de la base.
uniform float tip_start : hint_range(0.0, 0.99, 0.01) = 0.64;
// Cuanto entra ese color de punta. 0 = la punta queda del color de la zona.
uniform float tip_brightness : hint_range(0.0, 1.0, 0.01) = 0.3;
// Forma de la rampa vertical, de la base (0) a la punta (1). La usan el pintado Y el brillo, para
// que los dos suban con el mismo gradiente y ninguno se lea como un corte.
uniform float tip_curve : hint_range(0.25, 4.0, 0.05) = 1.0;

group_uniforms PuntasBrillo;
// Brillo de punta cuando le pega la luz. Es 1 BIT a proposito: o prende o no, y el borde lo decide
// una matriz de Bayer, asi que sale pixelado y tramado en vez de un degradado suave. 0 lo apaga.
uniform float tip_glow : hint_range(0.0, 2.0, 0.01) = 0.0;
// Desde que altura arranca la rampa del brillo. En 0 el gradiente sale de la BASE y sube hasta 100%
// en la punta, que es lo que evita que el brillo se lea como un corte a media brizna.
uniform float tip_glow_start : hint_range(0.0, 0.99, 0.01) = 0.0;
// Cuanta luz hace falta para que prenda. Alto = solo las matas mas de cara a la luz.
uniform float tip_glow_threshold : hint_range(0.0, 1.0, 0.01) = 0.6;
// --- Trama PROPIA del brillo ---
//   0 - Bayer 8x8 (64 niveles: el gradiente mas suave, el default)
//   1 - Bayer 4x4 (16 niveles: el grano del cesped de IslandGrass)
//   2 - Bayer 2x2 (4 niveles: grano grueso, muy marcado)
//   3 - Ruido estable por pixel (sin patron reconocible; no usa TIME, no hierve)
uniform int dither_pattern : hint_range(0, 3) = 0;
// Tamano del pixel de la trama. 1 = un pixel de pantalla por celda; subirlo engorda el grano.
uniform float dither_pixel_size : hint_range(1.0, 8.0, 1.0) = 1.0;

group_uniforms Light;
// Mismo uniform que el piso. Con 0.0 la mata queda especular y refleja el cielo sobre el albedo.
uniform float outline_mask = 1.0;
// Cuanto del sombreado sale del PIVOTE de la mata en vez de la posicion real del pixel. En 1.0 es
// el comportamiento de v2 (la carta entera se sombrea como un solo plano, que es lo que aplana el
// look); en 0.0 cada hoja recibe su propia luz y la mata se lee como volumen. Existe solo aca:
// sobre una carta plana el knob no tendria sentido.
uniform float pivot_shading : hint_range(0.0, 1.0, 0.01) = 1.0;
// EL knob que decide si la mata sale de un solo color o llena de sombras oscuras.
// El billboard de v2 tenia UNA normal que siempre miraba a la camara, asi que toda la carta recibia
// la misma luz. Aca cada hoja tiene su propia normal y las que quedan de espaldas al sol se apagan:
// eso es lo que se lee como suciedad oscura y ruido dentro de la mata.
// En 1.0 la normal se reemplaza por el ARRIBA del mundo -- la mata entera se ilumina como el piso
// que tiene debajo, plana y de un solo color, que es el look de v2. En 0.0 se usan las normales
// reales del modelo y vuelven las sombras por hoja.
uniform float normal_flatten : hint_range(0.0, 1.0, 0.01) = 1.0;

varying vec3 node_pos_view;
// Origen de la MATA: la zona se decide una vez por instancia, asi la mata entera sale de un solo
// color en vez de partirse donde la cruza el borde de un parche.
varying flat vec3 tuft_origin;
// Altura dentro de la brizna, 0 en la raiz y 1 en la punta. La usan el pintado y el brillo.
// El GLB llega de Blender con la V invertida por glTF (raiz 1, punta 0), asi que la cuenta es la
// MISMA que en la carta de v2.
varying float blade_height;

// Rampa vertical compartida por el pintado y el brillo. De 0 en `start` a 1 en la punta, moldeada
// por tip_curve.
float tip_ramp(float height, float start, float curve) {
	float t = smoothstep(start, 1.0, height);
	return pow(clamp(t, 0.0, 1.0), max(curve, 0.01));
}

// Bayer 2x2: 0 2 / 3 1, normalizada a (v + 0.5) / 4.
float v3_bayer2(vec2 cell) {
	float x = mod(cell.x, 2.0);
	float y = mod(cell.y, 2.0);
	float threshold = y < 1.0 ? (x < 1.0 ? 0.0 : 2.0) : (x < 1.0 ? 3.0 : 1.0);
	return (threshold + 0.5) / 4.0;
}

// Bayer 4x4: la misma matriz que grass_bayer() de stylized_grass.gdshader, para poder igualar el
// grano del cesped real cuando se elige este patron.
float v3_bayer4(vec2 cell) {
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

// Bayer 8x8 por la relacion recursiva B(2n) = 4*B(n) + B(2): 64 niveles en vez de 16.
float v3_bayer8(vec2 cell) {
	float inner = v3_bayer4(cell) * 16.0 - 0.5;
	float outer = v3_bayer2(floor(cell / 4.0)) * 4.0 - 0.5;
	return (inner * 4.0 + outer + 0.5) / 64.0;
}

float v3_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// La trama del brillo. Propia del cesped: no lee ningun uniform del dithering de las luces.
float v3_dither(vec2 fragcoord, float pixel_size) {
	vec2 cell = floor(fragcoord / max(pixel_size, 1.0));
	if (dither_pattern == 1) { return v3_bayer4(cell); }
	if (dither_pattern == 2) { return v3_bayer2(cell); }
	// Ruido blanco estable por pixel. Sin TIME: una trama que hierve arruina el pixel art.
	if (dither_pattern == 3) { return v3_hash(cell); }
	return v3_bayer8(cell);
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

	// Wind Animation -- el mismo ruido, la misma velocidad y la misma mascara vertical que v2: se
	// muestrea en MUNDO, asi que matas vecinas se mueven juntas y la raiz queda quieta. La unica
	// diferencia es la direccion: v2 empujaba en espacio de vista (su billboard ya vivia ahi),
	// aca se empuja derecho en `wind_direction` del mundo.
	vec4 world_pos = vec4(VERTEX, 1.0);
	float speed = TIME * wind_speed;
	float displace_ammount = wind_strength * grass_bend_amount;

	vec4 displace = CalculateWind(world_pos, speed, normalize(wind_direction), wind_scale, 2.0);
	VERTEX += displace.xyz * displace_ammount * blade_height;
}

void fragment() {
	// Base y punta de la zona en UNA sola pasada, igual que v2.
	// La base es exactamente lo que pinta el piso debajo: misma zona, mismo manchon.
	vec3 base;
	vec3 tip;
	zone_shaded(tuft_origin.xz, base, tip);
	ALBEDO = mix(base, tip, tip_brightness * tip_ramp(blade_height, tip_start, tip_curve));

	// Hojas de una sola cara vistas desde atras: sin esto la mitad de la mata queda negra.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	// Y con normal_flatten en 1.0 ni siquiera importa de que lado se mire: la normal pasa a ser el
	// arriba del mundo (en espacio de vista, que es donde vive NORMAL en fragment), asi que toda la
	// mata recibe la misma luz que el piso y sale de un color plano, como el billboard de v2.
	vec3 world_up_view = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	NORMAL = normalize(mix(NORMAL, world_up_view, normal_flatten));

	SPECULAR = 0.0;
	ROUGHNESS = outline_mask; // roughness is being used as a mask for the outline
	// Igual que v2, pero dosificable: sombrear por el pivote aplana la mata entera como la carta;
	// bajarlo devuelve el volumen propio de la geometria.
	LIGHT_VERTEX = mix(VERTEX, node_pos_view, pivot_shading);
}

void light(){
	//Diffuse lighting -- tal cual el tutorial.
	float ndotl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += ndotl * (LIGHT_COLOR / PI) * ATTENUATION;

	// Brillo de punta, 1 bit y tramado. Mismo armado que v2 y que stylized_grass.gdshader: una
	// mascara de altura por la cantidad de luz que recibe, comparada contra la matriz de Bayer.
	if (tip_glow > 0.0) {
		float tip_mask = tip_ramp(blade_height, tip_glow_start, tip_curve);
		float lit = clamp((ndotl - tip_glow_threshold) / max(1.0 - tip_glow_threshold, 0.001), 0.0, 1.0);
		float spark = step(v3_dither(FRAGCOORD.xy, dither_pixel_size), lit * tip_mask);
		DIFFUSE_LIGHT += (LIGHT_COLOR / PI) * spark * tip_glow * ATTENUATION;
	}
}

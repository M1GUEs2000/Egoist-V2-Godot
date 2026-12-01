shader_type spatial;
// Explosion (ExplosionAzul): destello celeste -> bola que se quema de adentro hacia afuera (centro
// negro, borde celeste) + escombros que salen a los lados. La GEOMETRIA y el TIMING (escalas, vuelo
// de escombros y chispas) vienen del glb (assets/vfx/ExplosionAzul.glb, escena ExplosionAzul de
// tools/art_sources/slash_vfx_anatomy.blend). La FORMA de cada capa, su COLOR y la TRAMA viven aca.
//
// Una sola shader para todas las capas: `shape` elige la forma. Cada capa es un .tres propio
// (visual/vfx_explosion_*.tres), mapeado por nombre de material en el .import del glb.
//
// Va en MEZCLA y opaca con `discard` (como el Humo Dither), no en aditivo: el centro NEGRO no se
// puede pintar sumando luz, y asi la silueta sobrevive contra el mundo gris claro. El glow no se
// pierde: un color > 1 sigue disparando el bloom (glow_hdr_threshold 1.0). Ver [[VFX]].
//
// Contrato UV (el UV "Local" de Blender, 0..1 en cada quad):
//   rayo / chispa  UV.x = a lo largo (0 = base gorda, 1 = punta), UV.y = a lo ancho.
//   destello       estrella de 4 puntas + brillo, centrada en el quad.
//   anillo         UV.x = a lo largo de cada mitad, UV.y = a lo ancho de la banda.
//   bola/escombro  mallas 3D: no usan UV, leen NORMAL/VIEW.
//
// Lo que cambia en el tiempo o por golpe es `instance uniform` (lo escribe VfxExplosion).
render_mode blend_mix, unshaded, cull_disabled, shadows_disabled;

// 0 = rayo/chispa, 1 = destello, 2 = anillo, 3 = bola, 4 = escombro.
uniform int shape : hint_range(0, 4) = 0;

group_uniforms Forma;
// Rayo: cuanto afila hacia la punta (alto = aguja).
uniform float spike_taper : hint_range(0.1, 3.0, 0.05) = 0.7;
// Rayo: dureza del canto (alto = hilo con nucleo, bajo = barra plana).
uniform float spike_sharp : hint_range(0.5, 6.0, 0.05) = 1.5;
// Destello: grosor de las puntas de la estrella.
uniform float star_thickness : hint_range(0.01, 0.5, 0.005) = 0.1;
// Destello: radio del brillo central (alto = mas chico).
uniform float star_glow_falloff : hint_range(0.5, 6.0, 0.05) = 1.6;
// Anillo: dureza del perfil de la banda.
uniform float ring_sharp : hint_range(0.5, 6.0, 0.05) = 2.0;
// Bola: exponente del borde (alto = borde celeste mas fino, mas negro adentro).
uniform float rim_power : hint_range(0.3, 6.0, 0.05) = 1.6;
// Bola: radio del NUCLEO negro, en fraccion de blast_radius (medido en el plano de pantalla).
uniform float core_radius : hint_range(0.0, 1.0, 0.01) = 0.35;
// Bola: cuanto brilla la periferia del racimo, aparte del borde de cada bulto.
uniform float outer_glow : hint_range(0.0, 1.5, 0.01) = 0.75;
// Bola y escombros: cantidad de BANDAS duras del sombreado (lenguaje del smoke_stylized). El salto
// entre una banda y la siguiente se trama con el Bayer: full dither, nada de degrade suave.
uniform float bands : hint_range(2.0, 8.0, 1.0) = 4.0;
// Sombreado propio por sol (como smoke_stylized): cuanto oscurece la cara contraria a la luz.
uniform float sun_shade : hint_range(0.0, 1.0, 0.01) = 0.3;
// De donde viene la luz, en mundo. El mismo default que smoke_stylized_material.
uniform vec3 sun_direction = vec3(0.5, 0.707, 0.5);

group_uniforms Color;
// Posiciones de la rampa: azul profundo, fringe, tint, blanco. El core_color es 0.
uniform vec4 ramp_stops = vec4(0.3, 0.55, 0.78, 0.97);
// Cuanto se oscurece el fringe en la parada de azul profundo.
uniform float deep_dim : hint_range(0.0, 1.0, 0.01) = 0.25;
// Energia de la capa. >1 entra en el bloom.
uniform float strength : hint_range(0.0, 10.0, 0.05) = 2.2;
// Energia minima: que lo oscuro no se vuelva negro puro plano (0 = si).
uniform float base_energy : hint_range(0.0, 1.0, 0.01) = 0.05;

group_uniforms Disolucion;
// Escala del ruido que se come la bola al disolverse (en metros locales).
uniform float noise_scale : hint_range(0.5, 20.0, 0.1) = 6.0;
// Ancho del borde del comido: bajo = corte seco, alto = borde tramado ancho.
uniform float dissolve_soft : hint_range(0.02, 1.0, 0.01) = 0.25;
// Cuanto se come primero el borde de cada bulto (0 = solo el ruido).
uniform float dissolve_rim_bias : hint_range(0.0, 1.0, 0.01) = 0.35;
// Bola: ancho del borde que se TRAMA hacia afuera (fraccion del rim). 0 = silueta dura; alto = el
// bulto se deshace en dither desde mas adentro. Es lo que difumina los lados sin alpha real.
uniform float edge_dither : hint_range(0.0, 1.0, 0.01) = 0.55;

group_uniforms Trama;
// Cobertura del dither en las capas planas: sube = mas pixeles encendidos en los bordes.
uniform float dither_gain : hint_range(0.0, 4.0, 0.05) = 1.4;
// Tamano de la celda Bayer en pixeles de pantalla.
uniform float dither_pixel_size : hint_range(1.0, 6.0, 1.0) = 3.0;

// Por instancia (VfxExplosion).
// Temperatura de la capa plana / escombro: 1 = casi blanco, 0 = frio.
instance uniform float heat = 1.0;
// Cobertura de la capa: 1 = entera, 0 = se la comio el dither.
instance uniform float fade = 1.0;
// Bola: 0 = toda blanco-celeste (el destello), 1 = quemada (nucleo negro, borde celeste).
instance uniform float burn = 0.0;
// Bola: 0 = entera, 1 = comida por el ruido.
instance uniform float dissolve = 0.0;
// Centro del estallido (mundo) y su radio en metros: de aca sale el nucleo negro.
instance uniform vec3 blast_center = vec3(0.0);
instance uniform float blast_radius = 0.75;
// Colores (apply_look): tint = nucleo caliente, fringe = borde azul, core = el centro quemado.
instance uniform vec4 tint_color : source_color = vec4(0.35, 0.95, 1.0, 1.0);
instance uniform vec4 fringe_color : source_color = vec4(0.05, 0.4, 1.0, 1.0);
instance uniform vec4 core_color : source_color = vec4(0.0, 0.008, 0.035, 1.0);
instance uniform float brightness = 1.0;

varying vec3 v_local;

// Bayer 4x4: copia literal de pixel_toon_bayer() (misma matriz que el mundo y el resto de VFX).
float bayer(vec2 fragcoord) {
	vec2 cell = floor(fragcoord / dither_pixel_size);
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

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x),
			mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x),
			mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float shape_spike(vec2 uv) {
	float across = abs(uv.y * 2.0 - 1.0);
	float w = pow(max(1.0 - uv.x, 0.0), spike_taper);
	float lens = clamp(1.0 - across / max(w, 0.0001), 0.0, 1.0);
	return pow(lens, spike_sharp) * (1.0 - 0.35 * uv.x);
}

float shape_flash(vec2 uv) {
	float a = abs(uv.x * 2.0 - 1.0);
	float b = abs(uv.y * 2.0 - 1.0);
	float arm1 = pow(clamp(1.0 - b / max((1.0 - a) * star_thickness, 0.0001), 0.0, 1.0), 1.5);
	float arm2 = pow(clamp(1.0 - a / max((1.0 - b) * star_thickness, 0.0001), 0.0, 1.0), 1.5);
	float glow = pow(clamp(1.0 - star_glow_falloff * length(vec2(a, b)), 0.0, 1.0), 2.0);
	return min(max(max(arm1, arm2), glow), 1.0);
}

float shape_ring(vec2 uv) {
	return pow(clamp(1.0 - abs(uv.y * 2.0 - 1.0), 0.0, 1.0), ring_sharp);
}

// 0 = core_color, sube por azul profundo -> fringe -> tint -> blanco.
vec3 ramp(float g) {
	vec3 deep = fringe_color.rgb * deep_dim;
	vec3 c = mix(core_color.rgb, deep, smoothstep(0.0, ramp_stops.x, g));
	c = mix(c, fringe_color.rgb, smoothstep(ramp_stops.x, ramp_stops.y, g));
	c = mix(c, tint_color.rgb, smoothstep(ramp_stops.y, ramp_stops.z, g));
	return mix(c, vec3(1.0), smoothstep(ramp_stops.z, ramp_stops.w, g));
}

void vertex() {
	v_local = VERTEX;
}

void fragment() {
	float g;
	float cover;
	if (shape <= 2) {
		float f = shape == 0 ? shape_spike(UV) : (shape == 1 ? shape_flash(UV) : shape_ring(UV));
		// El calor sube la forma hacia el blanco; al enfriarse queda el celeste/azul.
		g = clamp(f * mix(0.75, 1.25, heat), 0.0, 1.0);
		cover = clamp(f * dither_gain, 0.0, 1.0) * fade;
	} else {
		float rim = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
		vec3 n_world = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		float lit = dot(n_world, normalize(sun_direction)) * 0.5 + 0.5;
		if (shape == 3) {
			// Nucleo negro: distancia al centro del estallido MEDIDA EN PANTALLA (view XY), asi el
			// frente del bulto central queda oscuro aunque este tan lejos del centro como su borde.
			vec3 center_view = (VIEW_MATRIX * vec4(blast_center, 1.0)).xyz;
			float d = length(VERTEX.xy - center_view.xy) / max(blast_radius, 0.0001);
			float outer = smoothstep(core_radius, 1.0, d) * outer_glow;
			float f = clamp(max(pow(rim, rim_power), outer), 0.0, 1.0);
			f = clamp(f * mix(1.0 - sun_shade, 1.0, lit), 0.0, 1.0);
			g = mix(1.0, f, burn);
			float n = value_noise(v_local * noise_scale);
			float n_eff = mix(n, n * (1.0 - rim), dissolve_rim_bias);
			float t = dissolve * 1.3 - 0.3;
			cover = clamp((n_eff - t) / dissolve_soft, 0.0, 1.0) * fade;
			cover *= clamp((1.0 - rim) / max(edge_dither, 0.0001), 0.0, 1.0);
		} else {
			// Escombro: caliente sale blanco-celeste; frio queda oscuro con canto azul.
			g = mix((0.3 + 0.4 * rim) * mix(1.0 - sun_shade, 1.0, lit), 0.95, heat);
			cover = fade;
		}
		// Bandas tramadas: el resto entre dos bandas decide cuantos pixeles suben a la siguiente.
		float level = g * (bands - 1.0);
		g = (floor(level) + step(bayer(FRAGCOORD.xy), fract(level))) / (bands - 1.0);
	}
	if (cover < bayer(FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = ramp(g) * strength * (g + base_energy) * brightness;
}

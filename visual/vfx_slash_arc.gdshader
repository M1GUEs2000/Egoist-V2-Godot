shader_type spatial;
// Una capa del arco de slash (VfxSlashArc): Base, Highlight, Wind o Specks. Portada del grupo
// SlashMask + Dither de tools/art_sources/slash_vfx_anatomy.blend (escena Scene, coleccion
// SlashBasico). Las cuatro capas comparten este shader; lo que las separa son sus uniforms.
//
// Contrato UV (lo trae el glb):
//   UV.x  = a lo LARGO del arco. 0 = donde arranca el corte, 1 = donde termina.
//   UV.y  = a lo ANCHO. 0 = borde interno, 1 = borde externo.
//   UV2   = cuadrado local de cada pieza (las motas lo usan para salir redondas con `circle`).
//
// El tiempo lo mueve VfxSlashArc por instancia: `progress` barre la cabeza por el arco (-0.02 -> 1)
// y `erode` come la cola despues (0 -> 1.3). Cada capa los desfasa con sus offsets, igual que los
// drivers de Blender. En Blender era aditivo; aca va en blend_mix con alpha entero tras el dither
// (misma conclusion que VfxClash y SlashCard: contra el gris claro del mundo el aditivo satura a
// blanco). Las capas son coplanares: las ordena el render_priority de cada material.
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

group_uniforms Forma;
// Largo de la cola detras de la cabeza, en fraccion del arco.
uniform float length_ : hint_range(0.05, 2.0, 0.01) = 0.95;
// Cuanto se afina hacia el borde interno.
uniform float taper : hint_range(0.0, 2.0, 0.01) = 1.0;
// Ancho del filo de la erosion: chico = corte seco.
uniform float edge : hint_range(0.005, 1.0, 0.005) = 0.25;
// Suavizado contra el borde interno y externo (alto = borde duro).
uniform float inner_soft : hint_range(0.0, 1000.0, 0.5) = 2.0;
uniform float outer_soft : hint_range(0.0, 1000.0, 0.5) = 6.0;
// 1 = cada pieza sale redonda (motas), 0 = sin mascara circular.
uniform float circle : hint_range(0.0, 1.0, 0.01) = 0.0;
// Afinado de la punta de la cabeza.
uniform float head_taper : hint_range(0.001, 1.0, 0.001) = 0.1;
// Cuanto mas brilla la cabeza que la cola.
uniform float head_boost : hint_range(0.0, 1.0, 0.01) = 0.4;

group_uniforms Ruido;
uniform float noise_amount : hint_range(0.0, 2.0, 0.01) = 0.35;
// Estiramiento a lo ancho: alto = vetas finas a lo largo del arco.
uniform float noise_stretch : hint_range(0.1, 40.0, 0.1) = 6.0;

group_uniforms Tiempo;
// Desfase de esta capa respecto del barrido y de la erosion de la carta.
uniform float progress_offset : hint_range(-0.5, 0.5, 0.005) = 0.0;
uniform float erode_offset : hint_range(-0.5, 0.5, 0.005) = 0.0;

group_uniforms Color;
uniform vec4 color : source_color = vec4(1.0);
// Fuerza de emision de la capa (Blender: Strength). >1 entra en el bloom.
uniform float strength : hint_range(0.0, 10.0, 0.01) = 1.0;

group_uniforms Trama;
uniform float dither_pixel_size : hint_range(1.0, 6.0, 1.0) = 3.0;

// Los pone VfxSlashArc. tint_color/brightness son el contrato de VfxInjector.apply_look.
instance uniform float progress = -0.02;
instance uniform float erode = 0.0;
instance uniform vec4 tint_color : source_color = vec4(1.0);
instance uniform float brightness = 1.0;
// VfxSlashArc.dither_pixel_size: pisa el de la capa para toda la carta. 0 = el del material.
instance uniform float dither_override = 0.0;
// VfxSlashArc.mask_alpha: 0 = alpha plano (solo dither), 1 = el alpha sigue a la mascara, como el
// Transparent BSDF de Blender: bordes y cola se desvanecen en vez de cortar.
instance uniform float mask_alpha = 0.0;

float slash_hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float slash_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(slash_hash(i), slash_hash(i + vec3(1, 0, 0)), f.x),
			mix(slash_hash(i + vec3(0, 1, 0)), slash_hash(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(slash_hash(i + vec3(0, 0, 1)), slash_hash(i + vec3(1, 0, 1)), f.x),
			mix(slash_hash(i + vec3(0, 1, 1)), slash_hash(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

// Noise de Blender con Detail 3: cuatro octavas, caida 0.5.
float slash_fbm(vec3 p) {
	float sum = 0.0;
	float amp = 0.5;
	float norm = 0.0;
	for (int o = 0; o < 4; o++) {
		sum += slash_noise(p) * amp;
		norm += amp;
		p *= 2.0;
		amp *= 0.5;
	}
	return sum / norm;
}

// Copia literal de pixel_toon_bayer().
float slash_bayer(vec2 fragcoord) {
	float pixel = dither_override > 0.0 ? dither_override : dither_pixel_size;
	vec2 cell = floor(fragcoord / pixel);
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

void fragment() {
	float p = progress + progress_offset;
	float e = erode + erode_offset;
	float s = UV.x;
	float t = UV.y;
	// Edad: 1 en la cabeza, 0 al final de la cola. La punta se afina con head_taper.
	float age = (s - p + length_) / length_;
	float head = (p - s) / head_taper;
	float body = min(age, head) - (1.0 - t) * taper;
	float n = slash_fbm(vec3(s * 2.5 - p * 2.0, t * noise_stretch, 0.0));
	body += (n - 0.5) * noise_amount;
	float mask = clamp((body - e) / edge, 0.0, 1.0);
	// Corte seco delante de la cabeza: el arco no existe donde la hoja todavia no paso.
	mask *= clamp((p - s) * 60.0 + 0.5, 0.0, 1.0);
	mask *= clamp(t * inner_soft, 0.0, 1.0) * clamp((1.0 - t) * outer_soft, 0.0, 1.0);
	vec2 local = (UV2 - 0.5) * 2.0;
	mask *= clamp((1.0 - length(local)) * 4.0, 0.0, 1.0) * circle + (1.0 - circle);
	if (mask <= slash_bayer(FRAGCOORD.xy)) {
		discard;
	}
	float bright = (1.0 - head_boost) + clamp(age, 0.0, 1.0) * head_boost;
	ALBEDO = color.rgb * tint_color.rgb * bright * strength * brightness;
	// El alpha del tinte es la opacidad de la carta entera (VfxSlashArc.opacity): 1 = opaca, como
	// la del Player; el enemigo la baja para que su corte se lea como amenaza y no tape el combate.
	ALPHA = tint_color.a * mix(1.0, mask, mask_alpha);
}

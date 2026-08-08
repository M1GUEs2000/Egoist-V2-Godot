// Material base para el look 3D pixel art. Cuantiza la luz directa en bandas editables Y
// puntilla el borde entre bandas con un dithering Bayer 4x4, para TODAS las luces (direccional
// incluida) — sin esto el sol da un escalon liso en vez del halftone punteado del resto del
// greybox pixel art.
// no fija una paleta ni modifica cámara, resolución, transparencia o geometría.
//
// Uso: duplicar el material de un mesh y llevar sus colores/texturas a un ShaderMaterial que use
// este shader. `toon_steps` controla el número de bandas de la luz direccional; `light_dither_steps`
// el de las luces puntuales (VFX, particulas, emisivos) — dos knobs separados porque el sol suele
// necesitar menos bandas que un punto de luz cercano.
shader_type spatial;
render_mode cull_back, specular_disabled;

uniform vec4 albedo_color : source_color = vec4(0.72, 0.72, 0.72, 1.0);
uniform sampler2D albedo_texture : source_color, filter_nearest_mipmap, repeat_enable;
uniform int toon_steps : hint_range(2, 8, 1) = 4;
uniform int light_dither_steps : hint_range(2, 16, 1) = 8;
uniform float light_dither_pixel_size : hint_range(1.0, 4.0, 1.0) = 1.0;
// Extra relativo a la luz que ya recibe el fragmento: 5.0 equivale a 600%.
uniform float rim_light_boost : hint_range(0.0, 6.0, 0.1) = 5.0;
uniform float rim_light_power : hint_range(1.0, 8.0, 0.1) = 2.0;

void fragment() {
	ALBEDO = albedo_color.rgb * texture(albedo_texture, UV).rgb;
	ROUGHNESS = 1.0;
}

// Bayer 4x4 al tamaño de pixel real del SubViewport pixel-art: cuantiza `value` en `levels`
// bandas, pero el borde entre bandas no es un escalon duro — una trama fija decide que pixeles
// caen a cada lado, y eso es lo que se lee como el punteado/halftone del look pixel art.
float dithered_bands(float value, float levels, float pixel_size, vec2 frag_coord) {
	vec2 cell = floor(frag_coord / pixel_size);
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
	threshold = (threshold + 0.5) / 16.0;
	float quantized = floor(value * levels);
	float remainder = fract(value * levels);
	return (quantized + step(threshold, remainder)) / levels;
}

void light() {
	vec3 normal = normalize(NORMAL);
	float direct_light = max(dot(normal, normalize(LIGHT)), 0.0) * ATTENUATION;
	float levels = LIGHT_IS_DIRECTIONAL ? float(toon_steps) : float(light_dither_steps);
	direct_light = dithered_bands(direct_light, levels, light_dither_pixel_size, FRAGCOORD.xy);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * direct_light;

	// Rim interno para luces puntuales: solo aparece en la silueta que recibe
	// luz real. Toma el color de esa luz y respeta su radio y oclusiÃ³n.
	if (!LIGHT_IS_DIRECTIONAL) {
		float silhouette = pow(1.0 - max(dot(normal, normalize(VIEW)), 0.0), rim_light_power);
		// En una silueta NÂ·L suele ser cero aunque la luz alcance el objeto. Usar
		// ATTENUATION conserva el radio y las sombras reales de la luz, pero deja
		// que el filo se vea en el borde que es precisamente donde debe vivir.
		float illuminated = smoothstep(0.0, 0.15, ATTENUATION);
		vec3 light_colored_rim = ALBEDO * LIGHT_COLOR * ATTENUATION * silhouette * illuminated * rim_light_boost;
		DIFFUSE_LIGHT += light_colored_rim;
	}
}

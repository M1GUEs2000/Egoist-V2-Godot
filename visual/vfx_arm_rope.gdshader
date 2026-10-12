shader_type spatial;
// Cuerda del Brazo: una linea brillante en el centro y una trenza de tres hebras rojas que la
// envuelve como un contorno fino, tramada con dither hacia las dos puntas. Port del look autorado en
// Blender (tools/art_sources/arm_tether_rope.blend, materiales M_CuerdaBrazo_Nucleo / M_CuerdaBrazo_Hebra).
//
// Pinta la MISMA cinta que vfx_tether.gdshader (VfxTether la genera; VfxTether.configure_arm cambia
// a este shader solo en la cinta del Brazo, los bloques de traversal siguen con el suyo). Contrato UV:
//   UV.x = A LO LARGO, 0 = el muñon, 1 = la punta.
//   UV.y = A LO ANCHO, 0 y 1 los bordes de la tira, 0.5 el eje.
// Los nombres `tint` / `fringe_tint` / `brightness` / `intensity` son los de vfx_tether para que
// VfxTether.set_colors y update_tether funcionen igual con los dos shaders.
//
// La trenza es una ilusion sobre la cinta plana (que ya encara a la camara): tres hebras que
// ondulan alrededor de la linea desfasadas un tercio de vuelta. Eso es lo que se ve de una trenza 3D
// mirada de costado, sin pagar geometria.
//
// blend_add como vfx_tether: el negro es transparente y la cuerda suma luz para el bloom.
render_mode blend_add, cull_disabled, unshaded, shadows_disabled, depth_draw_never;

group_uniforms Linea;
// Medio grosor de la linea central, en fraccion del medio ancho de la tira.
uniform float core_half : hint_range(0.01, 0.5, 0.005) = 0.07;
// Suavidad del borde de la linea.
uniform float core_softness : hint_range(0.0, 0.2, 0.005) = 0.03;
// Energia de la linea. Alta = saturada y en el bloom.
uniform float core_energy : hint_range(0.0, 12.0, 0.1) = 3.0;

group_uniforms Trenza;
// Cuanto se aleja cada hebra del eje, en fraccion del medio ancho de la tira. Chico = la trenza
// abraza la linea como un contorno.
uniform float braid_radius : hint_range(0.0, 1.0, 0.005) = 0.09;
// Medio grosor de cada hebra, en fraccion del medio ancho.
uniform float strand_half : hint_range(0.005, 0.6, 0.005) = 0.05;
// Vueltas de la trenza por metro. En Blender, 22 vueltas en 4 m.
uniform float twists_per_meter : hint_range(0.5, 20.0, 0.1) = 5.5;
// Energia de la trenza.
uniform float braid_energy : hint_range(0.0, 8.0, 0.1) = 1.2;
// Largo de la cuerda en metros, lo escribe VfxTether cada frame: las vueltas son por metro, no por
// cuerda, asi la trenza no se estira ni se aprieta al cambiar el largo.
uniform float rope_length = 4.0;

group_uniforms Dither;
// Parte del largo (desde cada punta) en la que crece el dither. 0.3 = el ultimo 30 % de cada lado.
uniform float dither_reach : hint_range(0.0, 0.5, 0.01) = 0.3;
// Cuanto de la trenza QUEDA en las puntas: 0.2 = 80 % de dither. 1 = sin dither.
uniform float end_density : hint_range(0.0, 1.0, 0.01) = 0.2;
// Tamano de la celda Bayer en pixeles de pantalla (el mismo grano que los impactos).
uniform float dither_pixel_size : hint_range(1.0, 6.0, 1.0) = 3.0;

group_uniforms Color;
// Linea central (VfxTether.set_colors: emission).
uniform vec4 tint : source_color = vec4(1.0, 0.0, 0.45, 1.0);
// Trenza (VfxTether.set_colors: color).
uniform vec4 fringe_tint : source_color = vec4(1.0, 0.02, 0.06, 1.0);
uniform float brightness : hint_range(0.0, 8.0) = 1.0;
// 0 apaga la cuerda entera (contrato de VfxTether).
uniform float intensity : hint_range(0.0, 1.0) = 1.0;

// Bayer 4x4, copia literal de vfx_hit_linea.gdshader: la cuerda trama con el mismo grano.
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

float band(float distance_to_center, float half_width, float softness) {
	return 1.0 - smoothstep(half_width - softness, half_width, distance_to_center);
}

void fragment() {
	float along = UV.x;
	float across = UV.y * 2.0 - 1.0;

	float core = band(abs(across), core_half, core_softness);

	// Tres hebras desfasadas 120°: cada una cruza de un lado al otro de la linea.
	float phase = along * rope_length * twists_per_meter * TAU;
	float braid = 0.0;
	for (int k = 0; k < 3; k++) {
		float center = braid_radius * sin(phase + float(k) * TAU / 3.0);
		braid = max(braid, band(abs(across - center), strand_half, strand_half * 0.35));
	}

	// Dither de la trenza: densidad 1 en el medio, `end_density` en las puntas.
	float from_end = min(along, 1.0 - along);
	float density = mix(end_density, 1.0, smoothstep(0.0, max(dither_reach, 0.0001), from_end));
	float braid_mask = braid * step(bayer(FRAGCOORD.xy), density);

	// La linea va por encima de la trenza: donde estan las dos, manda la linea.
	vec3 braid_col = fringe_tint.rgb * braid_energy * braid_mask * (1.0 - core);
	vec3 core_col = tint.rgb * core_energy * core;
	ALBEDO = (braid_col + core_col) * brightness;
	ALPHA = max(core, braid_mask) * intensity;
}

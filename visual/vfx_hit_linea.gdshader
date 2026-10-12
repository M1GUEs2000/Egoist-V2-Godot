shader_type spatial;
// Impacto "linea" (HitLinea): la linea roja diagonal + destellos + chispas radiales. Portado de los
// materiales de tools/art_sources/slash_vfx_anatomy.blend (coleccion HitLinea). La GEOMETRIA y el
// TIMING (escala de la linea, vuelo de las chispas) vienen del glb (assets/vfx/HitLinea.glb) y se
// re-exportan desde Blender; la FORMA de cada capa y su COLOR viven aca, en Godot.
//
// Una sola shader para las tres capas: `shape` elige la forma. Cada capa es un .tres propio
// (visual/vfx_hit_linea_*.tres), mapeado por nombre de material en el .import del glb, asi un
// re-export de Blender no pisa nada de lo tuneado aca.
//
// Contrato UV (el UV "Local" de Blender, 0..1 en cada quad):
//   linea    UV.x = a lo largo, UV.y = a lo ancho.
//   chispa   UV.x = a lo largo (1 = punta caliente), UV.y = a lo ancho.
//   destello estrella de 4 puntas centrada en el quad.
//
// Lo que cambia por golpe es `instance uniform` (lo escribe VfxHitLinea por cada MeshInstance3D):
// dos impactos a la vez —uno normal y uno RT— no se pisan el color aunque compartan material.
//
// Color: rampa de calor negro -> brasa -> fringe_color -> tint_color -> casi blanco. `heat` (0..1,
// curva por capa en VfxHitLinea) empuja el nucleo hacia el blanco; al enfriarse queda el borde rojo.
//
// Nace DENTRO del enemigo golpeado: sin depth test, igual que vfx_slash_impact (ver [[VFX]]).
render_mode blend_add, unshaded, cull_disabled, shadows_disabled, depth_draw_never, depth_test_disabled;

// 0 = linea, 1 = chispa, 2 = destello.
uniform int shape : hint_range(0, 2) = 0;

group_uniforms Forma;
// Linea: que tan afilado es el nucleo (alto = hilo fino en el centro).
uniform float core_sharp : hint_range(0.5, 10.0, 0.1) = 3.5;
// Linea: que tan afilado es el halo alrededor del nucleo.
uniform float glow_sharp : hint_range(0.5, 10.0, 0.1) = 2.0;
// Linea: cuanto halo suma sobre el nucleo.
uniform float glow_amount : hint_range(0.0, 2.0, 0.01) = 0.55;
// Linea: dureza del borde rojo (alto = canto nitido, sin difuminar).
uniform float edge_hard : hint_range(1.0, 40.0, 0.5) = 12.0;
// Linea: nivel de calor del borde (cae en la zona roja de la rampa).
uniform float edge_level : hint_range(0.0, 1.0, 0.01) = 0.33;
// Linea: exponente del lente (alto = cuerpo mas parejo y puntas mas bruscas).
uniform float lens_power : hint_range(1.0, 8.0, 0.1) = 3.0;
// Destello: grosor de las puntas de la estrella.
uniform float star_thickness : hint_range(0.01, 0.5, 0.005) = 0.12;
// Destello: radio del brillo central (alto = mas chico).
uniform float star_glow_falloff : hint_range(0.5, 6.0, 0.05) = 2.2;

group_uniforms Color;
// Posiciones de la rampa: brasa, fringe, tint, casi blanco. El negro es 0 y el blanco 1.
uniform vec4 ramp_stops = vec4(0.28, 0.51, 0.7, 0.85);
// Cuanto se oscurece el fringe en la parada de brasa.
uniform float ember_dim : hint_range(0.0, 1.0, 0.01) = 0.35;
// Cuanto se acerca el tint al blanco en la parada "casi blanco".
uniform float hot_mix : hint_range(0.0, 1.0, 0.01) = 0.55;
// Energia de la capa. >1 entra en el bloom.
uniform float strength : hint_range(0.0, 10.0, 0.05) = 2.5;
// Energia minima sobre la forma (que el borde no se apague del todo).
uniform float base_energy : hint_range(0.0, 1.0, 0.01) = 0.15;

group_uniforms Disolucion;
// Chispa: tramo de UV.x donde la forma se BORRA hacia la punta ancha (1 -> 0 entre x e y). Fuera
// de 0..1 (el default) no borra nada: es lo de las lenguas del Brazo (VfxBrazoBurst), cuya cabeza
// ancha se lee mal y tiene que desvanecerse.
uniform vec2 tip_fade = vec2(2.0, 3.0);
// Largo del borde suave del `fade` por instancia, en UV.x.
uniform float fade_soft : hint_range(0.01, 1.0, 0.01) = 0.3;

group_uniforms Trama;
// Cobertura del dither: sube = mas pixeles encendidos en los bordes.
uniform float dither_gain : hint_range(0.0, 4.0, 0.05) = 1.3;
// Tamano de la celda Bayer en pixeles de pantalla.
uniform float dither_pixel_size : hint_range(1.0, 6.0, 1.0) = 3.0;

// Por instancia (VfxHitLinea): calor de la capa, colores del golpe (apply_look) y brillo.
instance uniform float heat = 1.0;
instance uniform vec4 tint_color : source_color = vec4(1.0, 0.767, 0.312, 1.0);
instance uniform vec4 fringe_color : source_color = vec4(1.0, 0.381, 0.0, 1.0);
instance uniform float brightness = 1.0;
// Borrado desde la BASE de la chispa (UV.x): lo visible empieza en `fade`. El default deja todo.
instance uniform float fade = -10.0;

// Bayer 4x4: 0 8 2 10 / 12 4 14 6 / 3 11 1 9 / 15 7 13 5, normalizada a (v + 0.5) / 16. Copia
// literal de pixel_toon_bayer() (cadena de ternarios, sin array constante): el impacto trama con el
// mismo grano que el mundo.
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

float shape_line(vec2 uv) {
	float x = abs(uv.x * 2.0 - 1.0);
	float y = abs(uv.y * 2.0 - 1.0);
	float lens = 1.0 - y / max(1.0 - pow(x, lens_power), 0.0001);
	float core = pow(max(lens, 0.0), core_sharp) * heat + pow(max(lens, 0.0), glow_sharp) * glow_amount;
	core *= 1.0 - x * 0.15;
	float edge = clamp(lens * edge_hard, 0.0, 1.0) * edge_level;
	return min(max(core, edge), 1.0);
}

float shape_spark(vec2 uv) {
	float x = abs(uv.y * 2.0 - 1.0);
	float w = (1.0 - pow(uv.x, 6.0)) * sqrt(uv.x);
	float lens = clamp(1.0 - x / max(w, 0.0001), 0.0, 1.0);
	return min(lens * lens * (uv.x * heat + 0.25) + lens * 0.35, 1.0);
}

float shape_flash(vec2 uv) {
	float a = abs(uv.x * 2.0 - 1.0);
	float b = abs(uv.y * 2.0 - 1.0);
	float arm1 = pow(clamp(1.0 - b / max((1.0 - a) * star_thickness, 0.0001), 0.0, 1.0), 1.5);
	float arm2 = pow(clamp(1.0 - a / max((1.0 - b) * star_thickness, 0.0001), 0.0, 1.0), 1.5);
	float glow = pow(clamp(1.0 - star_glow_falloff * length(vec2(a, b)), 0.0, 1.0), 2.0);
	return min(max(max(arm1, arm2), glow) * (heat * 0.6 + 0.5), 1.0);
}

vec3 heat_ramp(float f) {
	vec3 fringe = fringe_color.rgb;
	vec3 tint = tint_color.rgb;
	vec3 hot = mix(tint, vec3(1.0), hot_mix);
	vec3 c = mix(vec3(0.0), fringe * ember_dim, smoothstep(0.0, ramp_stops.x, f));
	c = mix(c, fringe, smoothstep(ramp_stops.x, ramp_stops.y, f));
	c = mix(c, tint, smoothstep(ramp_stops.y, ramp_stops.z, f));
	c = mix(c, hot, smoothstep(ramp_stops.z, ramp_stops.w, f));
	return mix(c, vec3(1.0), smoothstep(ramp_stops.w, 1.0, f));
}

void fragment() {
	float f;
	if (shape == 0) {
		f = shape_line(UV);
	} else if (shape == 1) {
		f = shape_spark(UV);
	} else {
		f = shape_flash(UV);
	}
	// Disolucion de la chispa: desde la base (`fade`) y hacia la punta ancha (`tip_fade`). Con los
	// defaults vale 1 y no cambia nada.
	float keep = 1.0;
	if (shape == 1) {
		keep = clamp((UV.x - fade) / fade_soft, 0.0, 1.0)
				* (1.0 - clamp((UV.x - tip_fade.x) / max(tip_fade.y - tip_fade.x, 0.0001), 0.0, 1.0));
	}
	// Screen-door: la forma decide cuantos pixeles se encienden, no cuan transparentes son.
	float mask = step(bayer(FRAGCOORD.xy), clamp(f * dither_gain, 0.0, 1.0) * keep);
	ALBEDO = heat_ramp(f) * strength * (f + base_energy) * brightness * keep;
	ALPHA = mask;
}

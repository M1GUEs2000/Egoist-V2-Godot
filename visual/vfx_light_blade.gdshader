shader_type spatial;
// Hoja de luz (EspadaLuz): tubo fino que nace del origen hasta `len_now` + speed lines alrededor.
// Port de los materiales Luz_Hoja / Luz_Lineas de tools/art_sources/slash_vfx_anatomy.blend
// (escena EspadaLuz). Procedural a proposito: el LARGO es un parametro del nodo (VfxLightBlade), y
// todo detalle (afilado de la punta, parpadeo, largo de las speed lines) se mide en METROS, asi
// una hoja de 1 m y una de 6 m tienen el mismo grano. Nada se estira.
//
// Malla: CylinderMesh de altura 1 centrada (eje Y). El vertex la acuesta sobre el -Z del nodo con
// la base en el origen y la estira a `len_now` metros. El nodo NO se escala por eje.
//
// Va opaca con discard + Bayer (mismo grano que el mundo y el resto de VFX), en mezcla: ver
// [[VFX]] "Aditivo o mezcla". El glow sale de colores > 1 contra el bloom.
render_mode blend_mix, unshaded, cull_disabled, shadows_disabled;

// 0 = hoja, 1 = speed lines.
uniform int shape : hint_range(0, 1) = 0;

group_uniforms Hoja;
// Metros en que se afila la punta. Fijo: no depende del largo.
uniform float tip_length : hint_range(0.01, 2.0, 0.01) = 0.3;
// Metros en que se cierra la base.
uniform float base_length : hint_range(0.0, 0.5, 0.005) = 0.05;
// Grosor del nucleo blanco, en fraccion del radio.
uniform float core_width : hint_range(0.05, 1.0, 0.01) = 0.4;
// Metros desde la base que brillan mas (la empunadura caliente).
uniform float hot_base : hint_range(0.0, 1.0, 0.01) = 0.25;
// Escala del parpadeo a lo largo (ciclos por metro) y su velocidad.
uniform float flicker_scale : hint_range(0.0, 20.0, 0.1) = 5.0;
uniform float flicker_speed : hint_range(0.0, 60.0, 0.5) = 24.0;

group_uniforms Lineas;
// Carriles alrededor del eje.
uniform float lanes : hint_range(3.0, 32.0, 1.0) = 12.0;
// Grosor de cada raya dentro de su carril.
uniform float line_width : hint_range(0.02, 1.0, 0.01) = 0.22;
// Periodo de las rayas en metros (minimo + variacion por carril).
uniform vec2 line_period = vec2(1.0, 0.9);
// Fraccion del periodo que ocupa la raya (minimo + variacion). Alto = rayas mas largas.
uniform vec2 line_dash = vec2(0.5, 0.25);
// Velocidad en m/s hacia la punta (minimo + variacion).
uniform vec2 line_speed = vec2(6.0, 6.0);
// Solo a los costados de la silueta: desde que fraccion del radio aparecen (la cara que mira a
// camara tapaba la hoja).
uniform float side_start : hint_range(0.0, 1.0, 0.01) = 0.45;

group_uniforms Color;
uniform vec4 ramp_stops = vec4(0.25, 0.5, 0.78, 1.0);
uniform float deep_dim : hint_range(0.0, 1.0, 0.01) = 0.12;
uniform float strength : hint_range(0.0, 10.0, 0.05) = 2.4;
// Bandas duras del sombreado; el salto entre bandas se trama con el Bayer.
uniform float bands : hint_range(2.0, 8.0, 1.0) = 4.0;

group_uniforms Trama;
uniform float dither_pixel_size : hint_range(1.0, 6.0, 1.0) = 3.0;

// Por instancia (VfxLightBlade).
instance uniform float len_now = 3.0;
instance uniform float fade = 1.0;
instance uniform vec4 tint_color : source_color = vec4(0.35, 0.95, 1.0, 1.0);
instance uniform vec4 fringe_color : source_color = vec4(0.05, 0.4, 1.0, 1.0);
instance uniform vec4 core_color : source_color = vec4(0.0, 0.008, 0.035, 1.0);
instance uniform float brightness = 1.0;

varying float v_along;
varying float v_angle;
varying vec3 v_axis_view;

// Bayer 4x4: copia literal de pixel_toon_bayer().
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

float hash1(float n) {
	return fract(sin(n * 127.1 + 311.7) * 43758.5453);
}

float noise1(float x) {
	float i = floor(x);
	float f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(hash1(i), hash1(i + 1.0), f);
}

vec3 ramp(float g) {
	vec3 deep = fringe_color.rgb * deep_dim;
	vec3 c = mix(core_color.rgb, deep, smoothstep(0.0, ramp_stops.x, g));
	c = mix(c, fringe_color.rgb, smoothstep(ramp_stops.x, ramp_stops.y, g));
	c = mix(c, tint_color.rgb, smoothstep(ramp_stops.y, ramp_stops.z, g));
	return mix(c, vec3(1.0), smoothstep(ramp_stops.z, ramp_stops.w, g));
}

void vertex() {
	// Eje Y de la malla (-0.5..0.5) -> -Z del nodo (0..len_now).
	v_along = (VERTEX.y + 0.5) * len_now;
	v_angle = atan(VERTEX.z, VERTEX.x) / TAU + 0.5;
	VERTEX = vec3(VERTEX.x, VERTEX.z, -v_along);
	NORMAL = vec3(NORMAL.x, NORMAL.z, -NORMAL.y);
	v_axis_view = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, -1.0, 0.0)).xyz);
}

void fragment() {
	// Mide el perfil en la sección circular, sin la componente de vista paralela a la hoja.
	// Mirarla en diagonal ya no hace que todo el cuerpo se trate como un borde transparente.
	vec3 radial_view = VIEW - v_axis_view * dot(VIEW, v_axis_view);
	float radial_length = length(radial_view);
	float nv = radial_length > 0.0001
		? abs(dot(normalize(NORMAL), radial_view / radial_length))
		: 1.0;
	float across = sqrt(max(1.0 - nv * nv, 0.0));
	float x = v_along;
	float f;
	float cover;
	if (shape == 0) {
		float taper = pow(clamp((len_now - x) / tip_length, 0.0, 1.0), 0.6);
		float base = pow(clamp(x / max(base_length, 0.0001), 0.0, 1.0), 0.5);
		float q = across / max(taper * base, 0.0001);
		float core = clamp(1.0 - q / core_width, 0.0, 1.0);
		float halo = pow(clamp(1.0 - q, 0.0, 1.0), 1.5);
		halo *= 0.55 + 0.8 * noise1(x * flicker_scale - TIME * flicker_speed);
		float hot = clamp(1.0 - x / max(hot_base, 0.0001), 0.0, 1.0) * 0.35 * halo;
		f = clamp(max(core, halo * 0.7) + hot, 0.0, 1.0);
		cover = clamp(max(core, halo * 2.1), 0.0, 1.0) * fade;
	} else {
		float lane = floor(v_angle * lanes);
		float lv = fract(v_angle * lanes);
		float line = clamp(1.0 - abs(lv * 2.0 - 1.0) / line_width, 0.0, 1.0);
		float r1 = hash1(lane);
		float r2 = hash1(lane + 17.3);
		float r3 = hash1(lane + 41.7);
		float period = line_period.x + r1 * line_period.y;
		float speed = line_speed.x + r2 * line_speed.y;
		float dash = line_dash.x + r3 * line_dash.y;
		float phase = fract((x - speed * TIME) / period + r1 * 7.0);
		float inten = phase < dash ? pow(phase / dash, 1.5) : 0.0;
		float sides = clamp((across - side_start) / 0.2, 0.0, 1.0);
		float inside = clamp((len_now - x) / 0.4, 0.0, 1.0) * clamp(x / 0.2, 0.0, 1.0);
		cover = clamp(line * inten * sides * inside * fade * 1.6, 0.0, 1.0);
		f = clamp(0.45 + inten * 0.5, 0.0, 1.0);
	}
	if (cover < bayer(FRAGCOORD.xy)) {
		discard;
	}
	float level = f * (bands - 1.0);
	float g = (floor(level) + step(bayer(FRAGCOORD.xy), fract(level))) / (bands - 1.0);
	ALBEDO = ramp(g) * strength * (g + 0.05) * brightness;
}

shader_type spatial;
// Trails de viento transparente luminoso del cuerpo del Player (BodyWindTrail).
// Portado del node group TrailVientoLuz (escena TrailAire de slash_vfx_anatomy.blend) y calibrado
// a la referencia optica: 100 % transparente, sin pintar blanco opaco; aclara el fondo detras de la
// cinta con desenfoque gaussiano suave y leve refraccion de aire.
//
// Contrato UV / Vertex Color (lo arma visual/body_wind_trail.gd en espacio de mundo):
//   UV.x    = posicion normalizada a lo largo de la cinta (0 = cuerpo/cabeza, 1 = punta/cola).
//   UV.y    = a lo ancho de la cinta (0..1).
//   COLOR.r = semilla por cinta (0..1) para desfasar el ruido de flujo entre las 6 estelas.
//   COLOR.g = intensidad del burst de evento (0 = trail normal por velocidad; 1 -> 0 = evento con gradiente de brillo).
//   COLOR.a = envolvente de ciclo multiplicada por la intensidad global.
render_mode blend_mix, unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;

group_uniforms Optica;
// Cuanto aclara el fondo desenfocado detras de la cinta: bg_blur * (1.0 + brightness_boost).
uniform float brightness_boost : hint_range(0.0, 2.5, 0.01) = 0.55;
// Aclarado aditivo sutil para que tambien aclare zonas en sombra sin volverse blanco opaco.
uniform float brightness_lift : hint_range(0.0, 0.4, 0.005) = 0.035;
// Brillo multiplicativo EXTRA al inicio del trail (UV.x = 0) durante eventos (COLOR.g > 0), que se pierde hacia la punta.
uniform float head_brightness_boost : hint_range(0.0, 5.0, 0.05) = 2.2;
// Aclarado aditivo EXTRA al inicio del trail (UV.x = 0) durante eventos (COLOR.g > 0), que decae hacia la cola.
uniform float head_brightness_lift : hint_range(0.0, 1.5, 0.01) = 0.18;
// Curva `pow(1 - UV.x, head_brightness_power)` con la que el evento pierde su brillo extra.
uniform float head_brightness_power : hint_range(0.2, 5.0, 0.05) = 1.5;
// Radio del desenfoque gaussiano 9-tap en fraccion de altura de pantalla.
uniform float blur_radius : hint_range(0.0, 0.03, 0.0005) = 0.0075;
// Nivel de mipmap adicional sobre screen_tex (refuerza la difuminacion gaussiana).
uniform float blur_lod : hint_range(0.0, 5.0, 0.05) = 1.8;
// Desplazamiento optico sutil del fondo (IOR ~ 1.001 en Blender).
uniform float refract_strength : hint_range(0.0, 0.02, 0.0005) = 0.0025;
// Peso maximo de mezcla de la cinta sobre el fondo.
uniform float opacity : hint_range(0.0, 1.0, 0.01) = 0.92;
// Tinte opcional del aclarado. Blanco puro = respeta el color real del fondo.
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
// Tinte runtime por instancia (HandHeatTrail.set_tint). Blanco = manda `tint`.
instance uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

group_uniforms Mascara;
// Perfil transversal gaussiano suave (Blender: pow(smoothstep(1, 0, abs(UV.y*2-1)), 2.2)).
uniform float edge_power : hint_range(0.5, 5.0, 0.05) = 2.2;
// Suavizado en la cabeza (arranque sobre el cuerpo) para evitar un borde recto al nacer.
uniform float head_fade : hint_range(0.001, 0.4, 0.005) = 0.08;
// Punto a lo largo de UV.x desde donde la cola empieza a desvanecerse hacia la punta.
uniform float tail_fade_start : hint_range(0.05, 0.95, 0.01) = 0.25;

group_uniforms Flujo;
// Escala del ruido estirado a lo largo de la cinta (Blender: UV.x * 6.5, UV.y * 1.6).
uniform vec2 flow_scale = vec2(6.5, 1.6);
// Velocidad de arrastre del ruido a lo largo del flujo.
uniform float flow_speed : hint_range(0.0, 12.0, 0.1) = 2.6;
// Rango del modulador de ruido de flujo (Blender: [0.65, 1.2]).
uniform float noise_min : hint_range(0.0, 1.5, 0.01) = 0.65;
uniform float noise_max : hint_range(0.5, 2.0, 0.01) = 1.2;

group_uniforms Trama;
// Dithering Bayer 4x4 sobre la misma mascara/blur/aclarado del trail.
uniform bool dither_enabled = true;
// Tamano del bloque de trama en pixeles del render target (3.0 = estandar VFX del proyecto).
uniform float dither_pixel_size : hint_range(1.0, 6.0, 1.0) = 3.0;
// 1.0 = recorte Bayer puro; valores intermedios mezclan alpha suave con trama.
uniform float dither_strength : hint_range(0.0, 1.0, 0.01) = 1.0;

float wind_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float wind_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(wind_hash(i), wind_hash(i + vec2(1.0, 0.0)), f.x);
	float b = mix(wind_hash(i + vec2(0.0, 1.0)), wind_hash(i + vec2(1.0, 1.0)), f.x);
	return mix(a, b, f.y);
}

// Copia literal de pixel_toon_bayer() / heat_bayer().
float wind_bayer(vec2 fragcoord) {
	vec2 cell = floor(fragcoord / max(dither_pixel_size, 1.0));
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
	float u = clamp(UV.x, 0.0, 1.0);
	float across = abs(UV.y * 2.0 - 1.0);
	float radial = pow(smoothstep(1.0, 0.0, across), edge_power);
	float head = smoothstep(0.0, max(head_fade, 0.001), u);
	float tail = smoothstep(1.0, clamp(tail_fade_start, 0.0, 0.99), u);

	float seed = COLOR.r * 17.3;
	vec2 flow_uv = vec2(u * flow_scale.x - TIME * flow_speed + seed, UV.y * flow_scale.y + seed * 0.37);
	float n1 = wind_noise(flow_uv);
	float n2 = wind_noise(flow_uv * 2.07 + vec2(3.7, 1.9));
	float flow_n = n1 * 0.65 + n2 * 0.35;
	float flow_mod = mix(noise_min, noise_max, flow_n);

	float mask = clamp(radial * head * tail * flow_mod * COLOR.a, 0.0, 1.0);
	float final_alpha = clamp(mask * opacity, 0.0, 1.0);
	if (dither_enabled && dither_strength > 0.0) {
		float bayer = wind_bayer(FRAGCOORD.xy);
		float dithered = final_alpha < bayer ? 0.0 : 1.0;
		final_alpha = mix(final_alpha, dithered, dither_strength);
	}
	if (final_alpha <= 0.002) {
		discard;
	}

	float n_refract = wind_noise(flow_uv + vec2(9.1, 4.3));
	vec2 refract_offset = (vec2(flow_n, n_refract) - 0.5) * 2.0 * refract_strength * mask;
	vec2 uv_min = vec2(0.001);
	vec2 uv_max = vec2(0.999);
	vec2 uv_base = clamp(SCREEN_UV + refract_offset, uv_min, uv_max);

	float blur_weight = smoothstep(0.0, 0.45, mask);
	vec2 tex_size = vec2(textureSize(screen_tex, 0));
	float aspect = tex_size.y / max(tex_size.x, 1.0);
	vec2 step_uv = vec2(blur_radius * aspect, blur_radius) * blur_weight;
	float lod = blur_lod * blur_weight;

	// Kernel gaussiano 3x3 (pesos 4/16 centro, 2/16 cardinales, 1/16 diagonales) + mipmap LOD.
	vec3 bg_blur = textureLod(screen_tex, uv_base, lod).rgb * 0.25;
	bg_blur += textureLod(screen_tex, clamp(uv_base + vec2(step_uv.x, 0.0), uv_min, uv_max), lod).rgb * 0.125;
	bg_blur += textureLod(screen_tex, clamp(uv_base + vec2(-step_uv.x, 0.0), uv_min, uv_max), lod).rgb * 0.125;
	bg_blur += textureLod(screen_tex, clamp(uv_base + vec2(0.0, step_uv.y), uv_min, uv_max), lod).rgb * 0.125;
	bg_blur += textureLod(screen_tex, clamp(uv_base + vec2(0.0, -step_uv.y), uv_min, uv_max), lod).rgb * 0.125;
	bg_blur += textureLod(screen_tex, clamp(uv_base + vec2(step_uv.x, step_uv.y), uv_min, uv_max), lod).rgb * 0.0625;
	bg_blur += textureLod(screen_tex, clamp(uv_base + vec2(-step_uv.x, step_uv.y), uv_min, uv_max), lod).rgb * 0.0625;
	bg_blur += textureLod(screen_tex, clamp(uv_base + vec2(step_uv.x, -step_uv.y), uv_min, uv_max), lod).rgb * 0.0625;
	bg_blur += textureLod(screen_tex, clamp(uv_base + vec2(-step_uv.x, -step_uv.y), uv_min, uv_max), lod).rgb * 0.0625;

	float head_glow = pow(clamp(1.0 - u, 0.0, 1.0), head_brightness_power) * COLOR.g;
	float eff_boost = brightness_boost + head_brightness_boost * head_glow;
	float eff_lift = brightness_lift + head_brightness_lift * head_glow;
	ALBEDO = (bg_blur * (1.0 + eff_boost) + vec3(eff_lift)) * tint.rgb * tint_color.rgb;
	ALPHA = final_alpha;
}

shader_type spatial;
// Humo del mundo opuesto: flipbook de humo simulado sobre un quad billboard.
//
// Por que flipbook y no ruido procedural: el humo real son FILAMENTOS, y ningun simplex/value noise
// los produce — da grano picado, que es lo que se veia antes. El movimiento y la disolucion ya
// vienen horneados en el sheet (64 cuadros de una simulacion), asi que nadie tiene que animar la
// forma ni disolverla a mano. Es el mismo criterio que FlipbookVFX y los bundles Brackeys que ya
// usa el proyecto (greybox: assets prestados hasta H3, ver [[VFX]]).
//
// Contrato de COLOR (lo escribe el color_ramp del ParticleProcessMaterial, ver WorldMembership):
//   COLOR.r = progreso de vida 0..1 (rampa negro->blanco). Elige el cuadro del flipbook.
//   COLOR.a = curva de opacidad sobre la vida.
// El tinte NO sale del sheet (es gris): lo pone smoke_color con el color de afiliacion.
//
// blend_add = el fondo negro del sheet se vuelve transparente solo y el humo suma luz al bloom.
render_mode blend_add, cull_disabled, unshaded, shadows_disabled, depth_draw_never;

// Spritesheet de humo. filter_linear (NO nearest como FlipbookVFX): acá queremos humo suave, no
// conservar pixeles. Sin mipmaps a propósito — en un atlas los mips altos sangran entre cuadros.
uniform sampler2D flipbook : source_color, filter_linear;
uniform int columns = 8;
uniform int rows = 8;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;

uniform vec3 smoke_color : source_color = vec3(0.35, 0.05, 0.8);
uniform float energy : hint_range(0.0, 8.0) = 1.2;
uniform float opacity : hint_range(0.0, 1.0) = 0.55;
// Vueltas completas del sheet durante la vida de un puff. 1 = la simulacion corre una sola vez,
// que es lo que la hace leer como humo de verdad. Subirlo la acelera y la repite.
uniform float loops : hint_range(0.25, 4.0) = 1.0;
// Metros de fundido contra la geometria que el puff atraviesa (soft particles). 0 = apagado.
uniform float soft_fade : hint_range(0.0, 3.0) = 0.35;
// 0..1 enviado por WorldMembership desde la misma senoide que controla la cascara.
uniform float pulse_alpha : hint_range(0.0, 1.0) = 0.0;

// Semilla por particula: desfasa el cuadro de arranque para que los 28 puffs no corran la MISMA
// simulacion en el mismo instante. flat = constante dentro de cada quad.
varying flat float wisp_seed;

void vertex() {
	// Billboard conservando la escala aleatoria que aplica ParticleProcessMaterial.
	mat4 mv = VIEW_MATRIX * MODEL_MATRIX;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = mat4(
		vec4(sx, 0.0, 0.0, 0.0),
		vec4(0.0, sy, 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0),
		mv[3]);
	wisp_seed = fract(sin(float(INSTANCE_ID) * 12.9898 + 4.1) * 43758.5453);
}

void fragment() {
	float progress = clamp(COLOR.r, 0.0, 1.0);

	// Cuadro del sheet. El desfase por particula evita el efecto "coro" de puffs sincronizados.
	float total = float(columns * rows);
	float frame = floor(fract(progress * loops + wisp_seed) * total);
	float col = mod(frame, float(columns));
	float row = floor(frame / float(columns));
	vec2 uv = (UV + vec2(col, row)) / vec2(float(columns), float(rows));
	vec4 tex = texture(flipbook, uv);

	// El sheet trae DOS datos distintos y hay que usarlos como lo que son: el alpha es la COBERTURA
	// (cuanto humo hay en ese pixel) y el gris del RGB es la DENSIDAD interna (los filamentos).
	// Multiplicarlos atenua dos veces — donde el sheet cubre 0.9 el gris vale 0.3, y el humo
	// desaparecia. La cobertura manda en el alpha; la densidad solo modula el brillo.
	float coverage = tex.a;
	float density = max(max(tex.r, tex.g), tex.b);
	float mask = coverage;

	// Soft particles: sin esto el quad corta con filo recto contra el piso y las paredes.
	if (soft_fade > 0.001) {
		float scene_raw = texture(depth_tex, SCREEN_UV).r;
		vec4 scene_view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_raw, 1.0);
		scene_view.xyz /= scene_view.w;
		mask *= clamp((-scene_view.z - (-VERTEX.z)) / soft_fade, 0.0, 1.0);
	}

	ALBEDO = smoke_color * energy * mix(0.45, 1.0, density);
	ALPHA = mask * opacity * COLOR.a * pulse_alpha;
}

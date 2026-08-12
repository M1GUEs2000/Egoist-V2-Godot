shader_type spatial;
// Una CAPA del estallido de choque (VfxClash): un quad aditivo que muestrea una textura en GRISES
// y la colorea desde el shader. El mismo shader lo usan las cuatro capas del efecto (glow, onda,
// grieta y cruz); lo unico que las separa son su textura y sus curvas, todo en el inspector.
//
// blend_mix, NO blend_add — y es la decision que hace que el efecto se vea en este juego.
//
// El aditivo es la convencion del proyecto y funciona contra cuerpos oscuros, pero el mundo de
// Egoist tiene el cielo y el suelo en gris CLARO (~0.75). Sumar sobre eso solo puede ir hacia
// blanco: con brillo alto el estallido revienta en una bola blanca sin forma, y con brillo bajo
// desaparece. No hay punto intermedio, porque el fondo ya casi no deja rango para sumar.
//
// Mezclando, la capa PINTA su color con la mascara como alpha: el dorado contrasta contra el gris
// y la silueta (el aro fino, las puntas) sobrevive sobre cualquier fondo. El glow no se pierde —
// `glow_hdr_threshold` del mundo es 1.0, asi que un color por encima de 1 sigue disparando el bloom
// aunque no se sume al fondo.
//
// depth_draw_never + depth_test_disabled: el choque nace pegado a un cuerpo (el enemigo empujado, el
// arma parriada) y sin esto lo tapa justo aquello con lo que choco.
render_mode blend_mix, cull_disabled, unshaded, shadows_disabled, depth_draw_never, depth_test_disabled;

// La forma de la capa, en GRISES: blanco = presencia maxima, negro = nada. El color NO va en la
// textura — lo ponen `tint` y `core_color` de abajo, y por eso la misma textura sirve para cualquier
// paleta. repeat_disable: la capa crece encogiendo la UV, y sin esto la forma se repetiria en mosaico
// alrededor al pasarse de [0,1].
uniform sampler2D layer_tex : source_color, filter_linear_mipmap, repeat_disable;

// Vida de la capa, 0 -> 1. La mueve el script (VfxClash) con un Tween sobre `duration`; el shader
// solo la usa para muestrear las curvas. Timing tuneable sin recompilar.
uniform float progress : hint_range(0.0, 1.0) = 0.0;

// Tamano de la FORMA dentro del quad sobre la vida: 1 = llena el quad, 0.2 = ocupa un quinto.
// Crecer por UV (y no escalando el nodo) mantiene el quad fijo, asi que la forma nunca se recorta
// contra su propio borde por mas que la curva la abra de golpe.
// En `ring_mode` esta misma curva es el RADIO del anillo, que es la misma idea: cuanto ocupa la
// forma sobre su vida.
uniform sampler2D scale_curve : filter_linear;
// Alpha de la capa sobre su vida. Es lo que decide si la capa golpea al frame 0 y muere, o si
// acompana hasta el final.
uniform sampler2D alpha_curve : filter_linear;

// ANILLO: ignora `layer_tex` y dibuja un circulo hueco procedural (SDF), con `scale_curve` como
// radio. Existe porque el centro del choque tiene que quedar VACIO: relleno se lee como una pelota
// de luz, y lo que vende el impacto es el aro limpio con las puntas saliendo de el.
// Va en el mismo shader —y no en visual/vfx_impact_ring.gdshader, que ya hace un anillo— porque ese
// otro lo comparte el Mazo y no lleva `depth_test_disabled`: nacido dentro del cuerpo empujado, el
// aro quedaria tapado justo por el enemigo al que se le esta dibujando.
uniform bool ring_mode = false;
// Grosor del aro, en las mismas unidades que el radio. Fino: el aro es una linea, no una dona.
uniform float ring_thickness : hint_range(0.005, 0.5) = 0.05;

// Giro de la forma sobre su vida, en radianes (total, de 0 a 1 de vida). Un poco de spin en la onda
// radial la despega de leerse como un sello fijo; la cruz y el aro van en 0.
uniform float spin = 0.0;
// Giro base, en radianes. Rompe la simetria entre capas que comparten forma.
uniform float spin_offset = 0.0;

// Color del CUERPO de la capa: lo que se ve donde la textura es tenue (los rayos, el halo, las
// astillas de la grieta).
uniform vec4 tint : source_color = vec4(1.0, 0.55, 0.15, 1.0);
// Color del NUCLEO: lo que se ve donde la textura satura. Mas claro/caliente que `tint`; es lo que
// hace que la capa se lea de adentro hacia afuera en vez de plana.
uniform vec4 core_color : source_color = vec4(1.0, 0.95, 0.75, 1.0);
// Donde ARRANCA y donde TERMINA la transicion a `core_color`, medido sobre el gris de la textura.
// Subir `core_start` deja el nucleo solo en lo mas blanco; bajarlo tine casi toda la capa.
uniform float core_start : hint_range(0.0, 1.0) = 0.45;
uniform float core_end : hint_range(0.0, 1.0) = 0.9;

// HUECO del centro: abre un agujero en la forma, medido desde el centro del quad (0 = sin agujero).
// Los flares saturan en su centro, y con tres cruces apiladas en aditivo el medio se vuelve una
// bola blanca que se come el aro. Vaciarlas deja el brillo central a cargo de UNA sola capa (el
// glow) y devuelve el aire adentro del aro, que es lo que hace leer el impacto como un anillo con
// puntas y no como una pelota de luz.
uniform float hollow : hint_range(0.0, 1.0) = 0.0;
uniform float hollow_softness : hint_range(0.01, 1.0) = 0.18;

// CONTRASTE de la forma: eleva la mascara a esta potencia antes de usarla. 1 = la textura tal cual.
// Es el knob que decide si una capa lee como AGUJA o como MANCHA: los flares vienen con un halo
// difuso alrededor de las puntas, y ese halo —al sumarse con blend_add— rellena el centro y engorda
// los brazos hasta que el efecto entero se ve como una pelota de luz. Subirlo mata los grises bajos
// y deja solo lo que de verdad brilla, que es lo que afina las puntas y devuelve el hueco del medio.
uniform float contrast : hint_range(1.0, 8.0) = 1.0;

// Multiplicador general. > 1 empuja el bloom del proyecto: es el knob de "cuanto quema".
uniform float brightness = 2.4;

// Erosion: un ruido se come la capa conforme sube `progress`, para que muera desintegrandose en vez
// de con un fade plano. strength = 0 la apaga (la capa solo se apaga por `alpha_curve`).
uniform sampler2D erosion_noise : filter_linear;
uniform float erosion_scale = 2.0;
uniform vec2 erosion_scroll = vec2(0.0, -0.35);
uniform float erosion_strength : hint_range(0.0, 1.5) = 0.0;
uniform float erosion_softness : hint_range(0.01, 1.0) = 0.35;

void vertex() {
	// Billboard: saca la rotacion del nodo (la capa siempre encara la camara) pero conserva su
	// escala. El choque tiene que leerse igual venga de donde venga el golpe — a diferencia del
	// estallido radial del push viejo, que fijaba su plano con el `aim` y se veia de canto cuando el
	// arco apuntaba a la camara.
	mat4 mv = VIEW_MATRIX * MODEL_MATRIX;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = mat4(
		vec4(sx, 0.0, 0.0, 0.0),
		vec4(0.0, sy, 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0),
		mv[3]);
}

void fragment() {
	// Escala y giro se aplican a la UV alrededor del centro del quad: dividir por la escala AGRANDA
	// la forma (menos UV recorrida = mas textura por pixel).
	float grow = max(texture(scale_curve, vec2(progress, 0.5)).r, 0.001);
	float angle = spin_offset + spin * progress;
	float cs = cos(angle);
	float sn = sin(angle);
	vec2 centered = UV - vec2(0.5);
	vec2 spun = vec2(centered.x * cs - centered.y * sn, centered.x * sn + centered.y * cs);
	vec2 uv = spun / grow + vec2(0.5);

	// El aro no muestrea textura: su forma es la distancia al radio, asi que sale perfectamente
	// limpio a cualquier escala y no gasta un sampler.
	float mask;
	if (ring_mode) {
		float d = length(spun * 2.0);
		mask = 1.0 - smoothstep(0.0, ring_thickness, abs(d - grow));
	} else {
		mask = pow(texture(layer_tex, uv).r, contrast);
		// El hueco se mide sobre la UV YA escalada, o sea en el espacio de la forma: asi crece con
		// ella y la proporcion agujero/punta se mantiene durante toda la vida del efecto.
		if (hollow > 0.0) {
			float from_center = length((uv - vec2(0.5)) * 2.0);
			mask *= smoothstep(hollow, hollow + hollow_softness, from_center);
		}
	}

	// El color va de `tint` (donde la textura es tenue) a `core_color` (donde satura). Es la misma
	// idea que el tajo de la Espada: la capa se colorea de ADENTRO hacia afuera, no de un borde al
	// otro, porque asi lee como energia y no como una calcomania pintada.
	vec3 col = mix(tint.rgb, core_color.rgb, smoothstep(core_start, core_end, mask));

	float a = mask * tint.a * texture(alpha_curve, vec2(progress, 0.5)).r;

	// Erosion (opcional): smoothstep contra el ruido, no step — borde comido en vez de recorte plano.
	// El scroll evita que el ruido se lea como una mascara fija pegada al quad.
	if (erosion_strength > 0.0) {
		float noise = texture(erosion_noise, uv * erosion_scale + TIME * erosion_scroll).r;
		float threshold = progress * erosion_strength;
		a *= smoothstep(threshold, threshold + erosion_softness, noise);
	}

	ALBEDO = col * brightness;
	ALPHA = a;
}

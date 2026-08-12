shader_type spatial;
// Estallido radial: un disco lleno con una corona de PUAS irregulares alrededor. Es la capa
// "Core" de VfxRadialBurst (visual/vfx_radial_burst.gd); las chispas que salen disparadas son
// particulas aparte, no salen de aca.
//
// El centro es un VACIO, no una bola: lo que se pinta es solo la corona entre el agujero y las
// puntas de las puas. Que el medio quede hueco es lo que lo hace leer como algo que se ABRE
// desde un punto; un disco lleno se lee como una pelota puesta encima del personaje.
//
// Contrato de UV: el quad usa UV [0,1] y el shader trabaja en coordenadas centradas
//   p = UV * 2 - 1   ->  r = distancia al centro (0 en el centro, 1 en el borde del quad)
//                        a = angulo alrededor del centro
// Todo el efecto se define en (r, a): la corona es una banda sobre r —recortada por dentro en
// `hole_radius`— y las puas son su borde EXTERNO empujado hacia afuera por un ruido que
// depende de a.
//
// El color NO vive en ninguna textura pintada: sale de `core_gradient`, muestreado a lo ANCHO de
// la corona — offset 0 pegado al agujero, offset 1 en la punta de las puas. Por eso el extremo
// del gradiente es automaticamente el color de las puntas, que es lo que pide el diseno.
render_mode blend_add, cull_disabled, unshaded, shadows_disabled, depth_draw_never;

// ---- Color ----
// Centro -> borde del disco. El extremo (offset 1.0) es tambien el color de las puas.
uniform sampler2D core_gradient : source_color;
// Tinte multiplicado sobre el gradiente (contrato apply_look de VfxInjector).
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
// Brillo; >1 empuja el bloom del proyecto.
uniform float brightness = 2.0;

// ---- Vida ----
// 0->1 a lo largo del efecto. Lo maneja el script con un Tween; el shader solo lo muestrea.
uniform float progress = 0.0;
// Alpha sobre la vida (CurveTexture). Sin curva asignada el efecto no se apaga.
uniform sampler2D alpha_curve;

// ---- Corona ----
// Radio del VACIO del centro, en UV centrada (1.0 = borde del quad). Nada se pinta adentro.
uniform float hole_radius : hint_range(0.0, 1.0) = 0.3;
// Radio donde termina la parte maciza de la corona; de ahi para afuera empiezan las puas.
uniform float ring_radius : hint_range(0.0, 1.0) = 0.42;
// Suavidad de los bordes (interno y externo). Bajo = recorte duro de dibujo; alto = difuso.
uniform float edge_softness : hint_range(0.001, 0.3) = 0.03;

// ---- Puas ----
// Ruido que decide el largo de cada pua segun el angulo. Se muestrea en una linea horizontal,
// asi que conviene seamless para que no haya un salto en la costura del circulo.
uniform sampler2D spike_noise;
// Cuantas veces se repite el ruido alrededor del circulo = densidad de puas.
uniform float spike_tiling = 7.0;
// Cuanto sobresalen las puas mas largas, sumado a ring_radius.
uniform float spike_length : hint_range(0.0, 1.0) = 0.5;
// Afila las puas: >1 hunde los valores medios y deja pocas puntas largas y muchas cortas.
uniform float spike_sharpness : hint_range(0.5, 8.0) = 2.5;
// Cuanto se agrandan las puas a lo largo de la vida (el estallido se ABRE, no solo se apaga).
uniform float spike_growth : hint_range(0.0, 2.0) = 0.6;
// Vueltas que da el patron de puas durante la vida. Chico: solo saca el aire de sticker fijo.
uniform float spike_spin = 0.08;
// Fila del ruido que se muestrea. Cambiarla da un juego de puas distinto con la misma textura.
uniform float spike_seed : hint_range(0.0, 1.0) = 0.5;

// SIN billboard a proposito. El estallido tiene ORIENTACION: su plano es perpendicular a la
// direccion en la que sale la energia —acostado mirando arriba en un salto, parado y encarando el
// empujon en un push— y quien lo spawnea la fija con el `aim` de VfxInjector.spawn_impact. Un
// billboard lo dejaria siempre de frente a la camara, o sea sin decir nada de la accion.
// `cull_disabled` en el render_mode hace que se vea igual desde los dos lados del plano.

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	// atan devuelve [-PI, PI]: se normaliza a [0,1] para poder recorrer el ruido como una linea.
	float a = fract(atan(p.y, p.x) / TAU + 1.0 + progress * spike_spin);

	// Largo de la pua en ESTE angulo. pow afila: el ruido crudo daria una corona pareja.
	float n = texture(spike_noise, vec2(a * spike_tiling, spike_seed)).r;
	float spike = pow(clamp(n, 0.0, 1.0), spike_sharpness);
	float reach = ring_radius + spike_length * spike * (1.0 + progress * spike_growth);

	// La corona = fuera del agujero Y dentro del alcance de la pua. El recorte interno es lo que
	// deja el centro VACIO; sin el, esto seria una bola con puas.
	float inner = smoothstep(hole_radius - edge_softness, hole_radius + edge_softness, r);
	float outer = 1.0 - smoothstep(reach - edge_softness, reach + edge_softness, r);
	float mask = inner * outer;

	// Color a lo ANCHO de la corona: 0 pegado al agujero, 1 en la punta de la pua. Se normaliza
	// contra `reach` (que cambia por angulo), asi que una pua larga recorre el gradiente entero
	// igual que una corta — el degrade sigue la forma en vez de cortarse a media punta.
	float across = clamp((r - hole_radius) / max(reach - hole_radius, 0.001), 0.0, 1.0);
	vec3 color = texture(core_gradient, vec2(across, 0.5)).rgb;

	float life = texture(alpha_curve, vec2(clamp(progress, 0.0, 1.0), 0.5)).r;

	ALBEDO = color * tint.rgb * brightness;
	ALPHA = mask * life * tint.a;
}

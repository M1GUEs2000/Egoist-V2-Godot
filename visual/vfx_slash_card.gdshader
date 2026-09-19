shader_type spatial;
// Slash card: la carta de arco del gesto de arma. La geometria la genera SlashCardMesh
// (visual/slash_card_mesh.gd) y este shader solo la pinta. Las dos UV son todo el contrato:
//
//   UV.x = A LO LARGO del arco. 0 = una punta, 1 = la otra. Es el eje del BARRIDO.
//   UV.y = A LO ANCHO de la banda. 0 = filo EXTERIOR, 1 = borde INTERIOR. Espejada entre las dos
//          caras, asi que el efecto se lee igual de frente y de atras.
//
// La malla es una banda ANCHA a proposito y el shader le come el borde interior: el filo exterior
// queda como una curva limpia y el interior se rompe en lenguas. Esa asimetria es la que hace que
// lea como una llamarada y no como una tajada de melon — un borde interior liso da una media luna
// de geometria, que es justo lo que no se quiere.
//
// Hacerlo con alpha y no con geometria tiene dos motivos: las lenguas se tunean sin regenerar la
// malla, y la cantidad de dientes no cuesta triangulos.
//
// blend_mix, NO blend_add. Un gesto de arma barre el aire libre y el mundo de Egoist es gris claro:
// sumando sobre eso el arco satura a blanco y el alpha deja de tener rango — se ve macizo con alpha
// 0.1 igual que con alpha 1. Es la misma conclusion a la que llego VfxClash. El glow no se pierde:
// el glow_hdr_threshold del proyecto es 1.0, asi que `brightness` > 1 sigue disparando el bloom
// aunque el color no se sume al fondo.
//
// depth_draw_never evita que la cinta se tape a si misma donde el arco se cruza; el depth TEST sigue
// activo, asi que la carta no se ve a traves de las paredes.
render_mode blend_mix, cull_disabled, unshaded, shadows_disabled, depth_draw_never;

// --- Barrido a lo largo del arco ---------------------------------------------------------------
// Mascara de alpha muestreada en UV.x. Con repeat_disable el muestreo CLAMPEA fuera de [0,1], y eso
// es lo que da los dos estados limpios: con el offset bien negativo todo el arco cae antes del
// gradiente y con el offset pasado de 1 cae despues. Sin eso nunca hay un frame completamente
// visible ni uno completamente ido.
uniform sampler2D wipe_gradient : source_color, filter_linear, repeat_disable;
// Que fraccion del gradiente cubre el arco entero. Chico (0.25) = el gradiente es mas largo que la
// carta, asi que el barrido entra y sale de verdad en vez de estar siempre a medio camino.
uniform float wipe_window : hint_range(0.05, 1.0) = 0.25;
// Posicion del barrido. Lo mueve el nodo con su `wipe_curve`; no se anima desde aca.
uniform float wipe_offset = 0.0;
// Por que punta ARRANCA el tajo. Da vuelta UV.x, asi que invierte el barrido y las lenguas juntos:
// las lenguas tienen que quedar detras del barrido, y flipeando solo una de las dos el tajo se
// dibujaria hacia un lado con las llamas apuntando al otro.
uniform bool reversed = false;

// --- Borde interior dentado --------------------------------------------------------------------
// Hasta donde llega la banda desde el filo exterior, en UV.y, ANTES de los dientes. Es el cuerpo
// macizo del tajo. Lo mueve el nodo con su `fill_curve`: la banda crece y se retrae.
uniform float band_fill : hint_range(0.0, 1.0) = 0.40;
// Cuantas lenguas caben a lo largo del arco.
uniform float teeth_count : hint_range(1.0, 24.0) = 5.0;
// Cuanto MAS adentro llega una lengua respecto del cuerpo macizo. 0 = borde interior liso.
uniform float teeth_depth : hint_range(0.0, 1.0) = 0.52;
// Cuanto se AFILA la lengua. Bajo = pinches romos; alto = agujas finas.
uniform float teeth_sharpness : hint_range(0.5, 10.0) = 2.6;
// ANGULO de la lengua: donde cae su PUNTA dentro del carril, de 0 (pegada al arranque) a 1 (pegada
// al final). Lo que inclina la pua es cuan desparejos quedan sus dos lados: con 0.1 el frente sube
// casi vertical y la espalda se estira todo el carril, o sea una pua muy tumbada hacia atras; con
// 0.5 los dos lados miden igual y sale un pincho derecho.
//
// Es un angulo RELATIVO al carril, asi que mover `teeth_count` tambien lo cambia: mas lenguas =
// carriles mas angostos = puas mas paradas con el mismo valor aca.
uniform float teeth_lean : hint_range(0.02, 0.98) = 0.12;
// Cuanto se PEINAN las lenguas hacia atras, medido en anchos de carril que la punta se corre a lo
// largo del arco al hundirse hasta el borde interior. 0 = puas clavadas perpendiculares a la banda,
// que es lo que salia antes y lee como una sierra; >0 las tumba en el sentido por donde el tajo YA
// paso, asi que se leen como fuego que quedo atras en vez de como pinches.
//
// Va en anchos de carril y no en UV para que NO dependa de `teeth_count`: subir la cantidad de
// lenguas no cambia cuanto estan peinadas.
uniform float teeth_rake : hint_range(0.0, 3.0) = 0.6;
// Cuanto varia el largo entre lenguas. En 0 salen todas iguales y el borde lee como una sierra
// mecanica en vez de como fuego.
uniform float teeth_variation : hint_range(0.0, 1.0) = 0.55;
// Corre las lenguas a lo largo del arco. Sirve para que dos cartas seguidas no salgan calcadas.
uniform float teeth_phase = 0.0;
// Ruido que decide el largo de CADA lengua. Se muestrea una vez por diente (por su indice), no por
// pixel: si se muestreara continuo el borde saldria ondulado en vez de dentado.
uniform sampler2D teeth_noise : filter_linear, repeat_enable;
// Que tan blando es el corte del borde interior.
uniform float edge_softness : hint_range(0.001, 0.3) = 0.025;

// --- Color ---------------------------------------------------------------------------------------
// Filo EXTERIOR (UV.y = 0), el borde limpio. Contrato apply_look: VfxInjector lo escribe como
// `tint_color`.
uniform vec4 tint : source_color = vec4(1.0, 0.92, 0.96, 1.0);
// Punta de las lenguas, el extremo interior. Contrato apply_look: `fringe_color`.
//
// Ojo: el impacto (vfx_slash_impact.gdshader) se pinta de adentro hacia afuera a proposito, porque
// es una HERIDA y de borde a borde leia como una hoja. Aca la hoja es exactamente lo que queremos:
// esto es el arco del arma, no la marca que deja.
uniform vec4 fringe_tint : source_color = vec4(1.0, 0.36, 0.55, 1.0);
// Que tan rapido cae del filo hacia las lenguas. Alto = el filo limpio se queda con casi toda la
// banda y el color de las puntas solo asoma en el borde.
uniform float color_falloff : hint_range(0.2, 6.0) = 1.5;
// >1 empuja el bloom del proyecto.
uniform float brightness : hint_range(0.0, 8.0) = 1.4;

void fragment() {
	// Un solo eje para el barrido Y las lenguas, asi `reversed` los da vuelta a los dos de una.
	float along = reversed ? 1.0 - UV.x : UV.x;

	float sweep_u = along * wipe_window + wipe_offset;
	float wipe = texture(wipe_gradient, vec2(sweep_u, 0.5)).a;

	// Cada lengua ocupa un carril de ancho 1/teeth_count. `idx` identifica el carril y `t` es la
	// posicion dentro de el.
	//
	// El `- UV.y * teeth_rake` es el peinado: corre el carril a lo largo del arco en funcion de lo
	// hundido que este el pixel, o sea inclina la lengua ENTERA hacia donde el tajo ya paso. Sin
	// esto la pua crece perpendicular a la banda y lee como diente de sierra.
	float lane = along * teeth_count + teeth_phase - UV.y * teeth_rake;
	float idx = floor(lane);
	float t = fract(lane);
	// Diente ASIMETRICO. `s` es un pico triangular que vale 0 en los dos bordes del carril y 1 en
	// `teeth_lean`: los dos lados se estiran distinto y ESA desproporcion es la inclinacion. Que
	// valga 0 exacto en los bordes es lo que abre la muesca en V entre dos lenguas, sin necesitar el
	// smoothstep que antes tapaba el escalon.
	float peak = clamp(teeth_lean, 0.02, 0.98);
	float s = t < peak ? t / peak : (1.0 - t) / (1.0 - peak);
	float tooth = pow(s, teeth_sharpness);
	float vary = mix(1.0 - teeth_variation, 1.0, texture(teeth_noise, vec2(idx * 0.137, 0.5)).r);
	float fill = clamp(band_fill + teeth_depth * tooth * vary, 0.0, 1.0);

	float band = 1.0 - smoothstep(fill - edge_softness, fill + edge_softness, UV.y);

	// El degrade se normaliza DENTRO de la banda visible: asi el filo exterior y la punta de la
	// lengua conservan su color aunque la lengua sea el doble de larga que el cuerpo macizo. Sin
	// normalizar, las lenguas largas salian de un color y las cortas de otro.
	float across = clamp(UV.y / max(fill, 0.001), 0.0, 1.0);

	ALBEDO = mix(tint.rgb, fringe_tint.rgb, pow(across, color_falloff)) * brightness;
	ALPHA = wipe * band * tint.a;
}

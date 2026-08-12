shader_type spatial;
// Tajo de impacto de la Espada: la marca de corte que queda donde el filo entro en el enemigo
// (VfxSwordImpact, WeaponTuning.hit_vfx_scene). Pariente de vfx_slash_wave.gdshader —SDF procedural
// sin textura de forma— pero distinto en las dos cosas que importan:
//
//   La onda VIAJA: su vida la mide TIME mientras vuela, y el quad conserva su eje de vuelo.
//   El tajo NO viaja: nace, se abre y muere en el sitio, asi que todo corre sobre `progress` (0->1)
//   que le mueve el script con un Tween. El timing queda tuneable en el nodo, no horneado aca.
//
//   La onda es una MEDIA LUNA (disco menos disco): es un arco, y a esta escala un arco lee como una
//   "C". El tajo es una LENTE (disco INTERSECA disco): recto, gordo al centro, afilado en las puntas.
//
// Capas (channel packing de FORMA, un solo fragment y un solo quad):
//   Base       - el contorno del tajo: borde TOMATE, es la brasa que enmarca el corte.
//   Highlight  - el nucleo AMARILLO por el centro del grosor, lo mas brillante. Es el metal caliente.
//   Support    - la erosion, que crece con progress y se come el tajo en vez de apagarlo plano.
//
// El degrade va de ADENTRO hacia AFUERA, no de un borde al otro: un tajo se lee como algo que se
// abrio y esta al rojo por dentro. Pintarlo al reves (filo brillante de un lado, panza apagada del
// otro) lo hace leer como una hoja, no como una herida.
//
// blend_add + unshaded: convencion de efectos del proyecto (el negro se vuelve transparente solo y
// brillo >1 empuja el bloom).
//
// depth_test_disabled es la excepcion, y no es capricho: el tajo nace DENTRO del cuerpo golpeado
// (hit_vfx_blade_bias), y como billboardea hacia la camara, con depth test lo taparia justo el
// enemigo que acaba de recibir el golpe — se veria solo el pedazo que sobresale de la silueta. La
// estela conserva su depth test porque vive en el aire; este no puede.
render_mode blend_add, cull_disabled, unshaded, shadows_disabled, depth_draw_never,
		depth_test_disabled;

// ---- Orientacion ----
// Billboard CILINDRICO alrededor del -Z del modelo, igual que la onda de corte. Ahi ese eje era la
// direccion de vuelo; aca es la TANGENTE DEL SWING (por donde iba la punta de la hoja al conectar,
// ver RibbonTrail.sweep_direction). El tajo rueda hasta encarar la camara pero no pierde la
// direccion del golpe: un billboard libre lo pondria de frente y el corte dejaria de tener sentido
// de giro.

// ---- Forma ----
// El tajo es un PERFIL, no un recorte de discos: para cada punto a lo largo del corte se calcula
// cuanto grosor le toca. Intersecar dos discos (una lente) ya daba algo recto, pero su perfil es un
// circulo y eso engorda las puntas — el afilado depende de la geometria en vez de ser un knob.
// Restarlos, que es lo que hace la onda de corte, daria directamente un arco (una "C").
//
// El perfil es `belly * (1 - (y/span)²)^taper`: gordo al centro, cero exacto en las puntas, y el
// exponente decide cuanto se demora en afilar. Nunca se sale del quad, que era el otro problema de
// jugar con radios.
// Medio LARGO del tajo, en UV (1.0 = toca el borde del quad).
uniform float slash_span : hint_range(0.2, 1.0) = 0.98;
// Medio GROSOR al centro. Es el knob de "mas gordo"; se multiplica por thickness_curve para que el
// tajo se cierre mientras muere.
uniform float slash_belly : hint_range(0.02, 0.9) = 0.5;
// Cuanto AFILA hacia los lados. 0.5 = elipse (lo que daba la lente). Mas alto = el grosor aguanta al
// centro y cae de golpe cerca de las puntas: agujas en vez de bordes redondeados.
uniform float slash_taper : hint_range(0.2, 4.0) = 1.6;
// Curvatura, como una parabola sobre el largo. 0 = RECTO (el default). Existe para poder arquearlo
// a mano si algun gesto lo pide, no para que el tajo sea curvo por naturaleza.
uniform float bow : hint_range(-0.6, 0.6) = 0.0;
uniform float edge_softness : hint_range(0.005, 0.3) = 0.045;
// Giro del tajo DENTRO del plano de la pantalla, en radianes. Existe para cruzar dos tajos en X (el
// zarpazo del Brazo, VfxArmImpact) sin tocar la orientacion 3D del nodo: rotar el nodo cambiaria el
// eje del billboard y los tajos se irian en profundidad en vez de cruzarse. 0 = el tajo de la Espada.
uniform float roll : hint_range(-3.1416, 3.1416) = 0.0;

// ---- Nucleo ----
// El corazon amarillo, definido como FRACCION del grosor local (no en UV): asi se afina solo hacia
// las puntas junto con el tajo y siempre queda orillado de tomate, sea cual sea el belly.
// Donde ARRANCA a apagarse, 0 = solo el centro exacto, 1 = ocupa todo el grosor y se come el borde.
uniform float core_width : hint_range(0.0, 0.95) = 0.18;
// Cuanto del LARGO cubre el nucleo (fraccion de slash_span). Menor que 1 a proposito: el amarillo es
// una lente adentro del cuerpo tomate, no una espina que llega hasta las puntas.
uniform float core_length : hint_range(0.1, 1.0) = 0.66;
uniform float highlight_gain : hint_range(0.0, 6.0) = 3.2;

// ---- Vida ----
// progress 0->1 lo mueve VfxSwordImpact con un Tween sobre `duration`.
uniform float progress : hint_range(0.0, 1.0) = 0.0;
// Alpha del tajo sobre su vida. Blanca por default = no se apaga (util para mirarlo quieto).
uniform sampler2D alpha_curve : hint_default_white;
// Grosor de la panza sobre su vida, como multiplicador de slash_belly.
uniform sampler2D thickness_curve : hint_default_white;

// ---- Erosion ----
// Mismo patron que sword_trail y vfx_impact_ring, pero el umbral sube con progress: el ruido se come
// el tajo mientras muere. Escala baja a proposito: con ruido chico lo picaria en puntitos.
uniform sampler2D erosion_noise : filter_linear, repeat_enable;
uniform float erosion_scale = 1.4;
uniform vec2 erosion_scroll = vec2(-0.6, 0.15);
// Cuanto llega a comerse al final de la vida (en progress = 1).
uniform float erosion_strength : hint_range(0.0, 1.0) = 0.5;
uniform float erosion_softness : hint_range(0.01, 1.0) = 0.35;

// ---- Color ----
// Dos colores, no uno: el nucleo es el metal al rojo y el contorno es la brasa que se apaga. El
// degrade amarillo -> tomate es lo que le da temperatura al corte; con un solo tinte queda plano.
uniform vec4 tint : source_color = vec4(1.0, 0.86, 0.28, 1.0);        // nucleo (apply_look lo pisa)
uniform vec4 fringe_tint : source_color = vec4(1.0, 0.38, 0.12, 1.0); // contorno
uniform float brightness : hint_range(0.0, 12.0) = 2.6;

void vertex() {
	// -Z del modelo = tangente del swing (el nodo llega con look_at hecho, ver VfxInjector).
	vec3 axis = -MODEL_MATRIX[2].xyz;
	float axis_len = length(axis);
	// Un modelo sin escala util deja el quad como esta: mejor un frame raro que un NaN.
	if (axis_len > 0.0001) {
		axis /= axis_len;
		vec3 origin = MODEL_MATRIX[3].xyz;
		vec3 to_cam = CAMERA_POSITION_WORLD - origin;
		vec3 normal = to_cam - axis * dot(to_cam, axis);
		// Degenerado: la camara mira JUSTO por el eje. Cualquier perpendicular sirve.
		if (dot(normal, normal) < 0.000001) {
			normal = abs(axis.y) < 0.99 ? cross(axis, vec3(0.0, 1.0, 0.0)) : vec3(1.0, 0.0, 0.0);
		}
		normal = normalize(normal);
		vec3 across = cross(normal, axis);
		// El roll gira la base {axis, across} alrededor de la normal, o sea dentro del plano de la
		// pantalla: el tajo entero (forma y escala) rota rigido y sigue encarando la camara.
		if (abs(roll) > 0.0001) {
			float cr = cos(roll);
			float sr = sin(roll);
			vec3 rolled_axis = axis * cr + across * sr;
			across = across * cr - axis * sr;
			axis = rolled_axis;
		}
		// La escala del nodo se conserva: X estira a lo LARGO de la tangente, Y a lo ANCHO del tajo
		// (VfxSwordImpact.slash_width usa justo esa Y para aplanarlo).
		float sx = length(MODEL_MATRIX[0].xyz);
		float sy = length(MODEL_MATRIX[1].xyz);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			vec4(axis * sx, 0.0),
			vec4(across * sy, 0.0),
			vec4(normal, 0.0),
			vec4(origin, 1.0));
	}
}

void fragment() {
	// Espacio centrado -1..1. p.x es el GROSOR (a lo largo de la tangente, +1 = adelante del golpe),
	// p.y es el LARGO del tajo.
	vec2 p = UV * 2.0 - 1.0;
	// La curvatura se mete deformando el espacio, no la forma: con bow = 0 esto no hace nada.
	p.x -= bow * p.y * p.y;

	float belly = max(0.001, slash_belly * texture(thickness_curve, vec2(progress, 0.5)).r);
	// Perfil del corte: cuanto grosor le toca a esta altura del tajo. Llega a cero exacto en ±span,
	// asi que las puntas son puntas y no bordes redondeados.
	float along = clamp(abs(p.y) / max(0.001, slash_span), 0.0, 1.0);
	float half_thickness = belly * pow(1.0 - along * along, slash_taper);
	// Distancia con signo al contorno: negativa adentro. El termino de las puntas corta a lo largo.
	float profile = max(abs(p.x) - half_thickness, abs(p.y) - slash_span);

	float base = 1.0 - smoothstep(-edge_softness, edge_softness, profile);

	// Nucleo: se mide en fracciones del grosor LOCAL, asi que el amarillo se afina solo donde el tajo
	// se afina y nunca toca el contorno. El termino del largo lo cierra en lente antes de las puntas.
	float across = clamp(abs(p.x) / max(0.0001, half_thickness), 0.0, 1.0);
	float core_along = clamp(abs(p.y) / max(0.001, slash_span * core_length), 0.0, 1.0);
	float edge = base * (1.0 - smoothstep(core_width, 1.0, across)) * (1.0 - core_along * core_along);

	// La erosion arranca en nada y termina comiendose el tajo: el umbral ES la vida.
	float noise = texture(erosion_noise, UV * erosion_scale + TIME * erosion_scroll).r;
	float threshold = progress * erosion_strength;
	float erode = smoothstep(threshold, threshold + erosion_softness, noise);

	float life_alpha = texture(alpha_curve, vec2(progress, 0.5)).r;

	// Amarillo en el nucleo, tomate en el contorno. El highlight_gain va sobre el color YA mezclado,
	// asi el centro sube de temperatura en vez de solo subir de brillo.
	vec3 color = mix(fringe_tint.rgb, tint.rgb, edge);
	ALBEDO = color * brightness * (1.0 + edge * highlight_gain);
	// El nucleo se erosiona a medias (mix): comido igual que el cuerpo, el tajo pierde el centro
	// caliente que lo hace leer como corte y queda una mancha.
	ALPHA = clamp(base * erode + edge * mix(erode, 1.0, 0.5), 0.0, 1.0) * tint.a * life_alpha;
}

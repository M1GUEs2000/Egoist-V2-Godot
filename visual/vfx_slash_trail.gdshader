shader_type spatial;
// Estela de la onda de corte: la cola que la media luna deja atras mientras viaja.
// Es la capa Support de vfx_sword_slash.tscn — la Base y el Highlight viven en
// vfx_slash_wave.gdshader, sobre su propio quad.
//
// Por que un quad aparte y no channel packing en el mismo shader: la media luna ya esta aprobada
// jugando y su forma esta atada a las proporciones de SU quad (arc_center/arc_radius son UV
// normalizado). Alargar ese quad para que entre la cola habria deformado el arco y obligado a
// re-tunear todo. Un segundo quad cuesta un draw call y no toca nada de lo que ya funciona.
//
// El nodo va desplazado en +Z local (el vuelo es -Z, ver mas abajo), asi que la cola queda DETRAS
// de la onda. El offset de la escena (2.2) es medio quad de la onda mas medio quad de la estela
// menos un solape a proposito: si las dos capas no se pisan, se ve la costura entre panza y cola.
render_mode blend_add, cull_disabled, unshaded, shadows_disabled, depth_draw_never;

// ---- Orientacion ----
// Mismo billboard cilindrico que la media luna, y por el mismo motivo: una estela que billboardea
// libre se pone de frente a la camara y deja de apuntar a donde viaja. Rueda sobre el eje de vuelo
// hasta encarar la camara, pero el eje no se mueve. El eje sale de Projectile.look_at(velocidad):
// el -Z del modelo ES la direccion de vuelo.

// ---- Forma de la cola ----
// La cinta se afina hacia atras: ancha donde nace de la panza, en punta donde muere. Al reves se
// leeria como un cometa entrando, no como un corte saliendo.
// Medio ancho en la CABEZA (donde toca la media luna), en coordenadas del quad (0..1).
uniform float head_width : hint_range(0.05, 1.0) = 0.6;
// Medio ancho en la COLA. Cerca de 0 la estela termina en punta.
uniform float tail_width : hint_range(0.0, 1.0) = 0.08;
// Curva del afinado. 1 = lineal; >1 mantiene el ancho cerca de la cabeza y se afina de golpe al
// final, que es lo que hace que lea como estela y no como triangulo.
uniform float width_bias : hint_range(0.2, 4.0) = 1.8;
// Cuanto se apaga hacia atras. >1 = la cola se desvanece antes de llegar al borde del quad, que es
// lo que evita que se vea el corte recto donde termina el mesh.
uniform float tail_fade : hint_range(0.2, 6.0) = 2.2;
// Suavidad del borde lateral, como fraccion del ancho local.
uniform float edge_softness : hint_range(0.01, 1.0) = 0.45;
// Nucleo brillante que corre por el centro de la cinta: es lo que le da direccion al rastro.
uniform float core_width : hint_range(0.01, 0.6) = 0.12;
uniform float core_gain : hint_range(0.0, 4.0) = 1.4;

// ---- Erosion ----
// Mismo patron que la media luna y que sword_trail: el ruido deshilacha la cinta para que no se
// lea como una banda de papel. Scroll hacia la cola (X positivo en UV = hacia la cabeza), asi el
// detalle parece quedarse atras mientras la onda avanza.
uniform sampler2D erosion_noise : filter_linear, repeat_enable;
uniform float erosion_scale = 1.6;
uniform vec2 erosion_scroll = vec2(-1.8, 0.0);
uniform float erosion_strength : hint_range(0.0, 1.0) = 0.2;
uniform float erosion_softness : hint_range(0.01, 1.0) = 0.55;

// ---- Color ----
// Mismo tinte que la media luna por default, pero mas apagado: la estela es Support, no puede
// competir con el filo.
uniform vec4 tint : source_color = vec4(0.55, 0.85, 1.0, 1.0);
uniform float brightness : hint_range(0.0, 12.0) = 1.1;

void vertex() {
	vec3 axis = -MODEL_MATRIX[2].xyz;
	float axis_len = length(axis);
	if (axis_len > 0.0001) {
		axis /= axis_len;
		vec3 origin = MODEL_MATRIX[3].xyz;
		vec3 to_cam = CAMERA_POSITION_WORLD - origin;
		vec3 normal = to_cam - axis * dot(to_cam, axis);
		// Degenerado: la camara mira justo por el eje de vuelo. Cualquier perpendicular sirve.
		if (dot(normal, normal) < 0.000001) {
			normal = abs(axis.y) < 0.99 ? cross(axis, vec3(0.0, 1.0, 0.0)) : vec3(1.0, 0.0, 0.0);
		}
		normal = normalize(normal);
		vec3 across = cross(normal, axis);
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
	// UV.x = 0 en la cola, 1 en la cabeza (X del quad va a lo largo del vuelo, igual que en la
	// media luna). p.y va a lo ANCHO de la cinta, -1..1.
	float head = clamp(UV.x, 0.0, 1.0);
	float across = UV.y * 2.0 - 1.0;

	// Perfil: la cinta se ensancha hacia la cabeza.
	float half_width = mix(tail_width, head_width, pow(head, width_bias));
	float lateral = abs(across) / max(half_width, 0.0001);
	float body = 1.0 - smoothstep(1.0 - edge_softness, 1.0, lateral);
	// Y se apaga hacia la cola, para que el borde del quad nunca se vea.
	body *= pow(head, tail_fade);

	// Nucleo: la linea brillante del centro, recortada contra el cuerpo para que no sobresalga por
	// donde la cinta ya se apago.
	float core = body * (1.0 - smoothstep(0.0, core_width, abs(across)));

	float noise = texture(erosion_noise, UV * erosion_scale + TIME * erosion_scroll).r;
	float erode = smoothstep(erosion_strength, erosion_strength + erosion_softness, noise);

	ALBEDO = tint.rgb * brightness * (1.0 + core * core_gain);
	// El nucleo se erosiona a medias: si el ruido se lo come igual que al cuerpo, la estela pierde
	// la linea que le da direccion y queda una mancha detras de la onda.
	ALPHA = clamp(body * erode + core * mix(erode, 1.0, 0.5), 0.0, 1.0) * tint.a;
}

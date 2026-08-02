shader_type spatial;
// Onda de corte de la Espada: la media luna que se desprende de la hoja en el tap atras + X con RT.
// Es SDF procedural sin textura de forma, igual que vfx_impact_ring.gdshader — cero arte final antes
// de H3 (ver la boveda, nodo VFX).
//
// Las tres capas viven en el MISMO fragment y comparten quad, por channel packing de forma:
//   Base       - la panza de la media luna: define el ancho y la curvatura del corte.
//   Highlight  - el filo: el borde de afuera, mas fino y mas brillante. Es lo mas notorio del efecto.
//   Support    - la erosion, que deshilacha el contorno y le saca el borde de calco.
// El Impact no vive aca: al conectar sale el `hit_vfx_scene` del arma, que ya existe.
//
// blend_add + unshaded: convencion de efectos del proyecto (el negro se vuelve transparente solo y
// brillo >1 empuja el bloom), igual que flipbook_vfx.gdshader y vfx_impact_ring.gdshader.
render_mode blend_add, cull_disabled, unshaded, shadows_disabled, depth_draw_never;

// ---- Orientacion ----
// El quad NO billboardea libre: eso lo dejaria de frente incluso viajando hacia la camara, y una
// onda de corte tiene que conservar su eje de vuelo. Billboardea CILINDRICAMENTE alrededor de ese
// eje: rueda sobre si misma hasta encarar la camara, pero el eje de vuelo no se mueve. Como el arco
// es simetrico respecto de ese eje, la rodada no se ve.
//
// El eje sale del propio modelo: Projectile hace look_at(velocidad), asi que su -Z ES la direccion
// de vuelo. Nadie tiene que pasarla por parametro.

// ---- Forma de la media luna ----
// La media luna es un disco MENOS otro disco corrido hacia atras, no una banda de grosor constante.
// Es la diferencia que importa: una banda es una "C" —igual de gorda en las puntas que en el medio—
// y una media luna tiene panza al centro y termina en dos puntas afiladas. Las puntas salen solas de
// donde se cruzan los dos circulos; no hay que recortarlas a mano.
//
// Centro del disco de AFUERA, sobre el eje de vuelo y en coordenadas del quad (-1..1). Su borde
// delantero (arc_center + arc_radius) es el filo de la onda.
uniform float arc_center = -0.09;
// Radio del disco de afuera. Mas chico = onda mas cerrada, mas curva.
uniform float arc_radius : hint_range(0.1, 3.0) = 0.99;
// Cuanto atras se sienta el disco que RECORTA. Es literalmente el grosor de la panza al centro, y lo
// que decide si esto lee como hoja fina o como tajo gordo.
uniform float crescent_thickness : hint_range(0.02, 1.0) = 0.55;
// Radio del disco que recorta, como fraccion del de afuera. 1 = media luna simetrica; abajo de 1
// engorda las puntas hasta volverlas romas, arriba de 1 las estira y afila.
uniform float inner_scale : hint_range(0.5, 1.5) = 1.0;
// Suavidad del contorno. Chico = filo duro y recortado; grande = onda difusa.
uniform float edge_softness : hint_range(0.005, 0.3) = 0.05;
// Ancho del filo brillante que corre por el borde de AFUERA (el que corta). Mas chico = mas duro.
uniform float highlight_width : hint_range(0.01, 0.5) = 0.1;
// Cuanto suma el filo sobre la panza. 0 = una sola capa plana, sin foco visual.
uniform float highlight_gain : hint_range(0.0, 4.0) = 1.6;

// ---- Erosion ----
// Mismo patron que sword_trail y vfx_impact_ring: el ruido se come el arco y le quita el borde
// perfecto. Scroll sobre TIME porque la onda vive mientras viaja, no tiene una vida normalizada.
uniform sampler2D erosion_noise : filter_linear, repeat_enable;
// Escala baja a proposito: con ruido chico la erosion pica la media luna en puntitos en vez de
// deshilacharla, y las puntas finas son lo primero que desaparece.
uniform float erosion_scale = 1.2;
uniform vec2 erosion_scroll = vec2(-1.2, 0.0);
uniform float erosion_strength : hint_range(0.0, 1.0) = 0.12;
uniform float erosion_softness : hint_range(0.01, 1.0) = 0.5;

// ---- Color ----
uniform vec4 tint : source_color = vec4(0.55, 0.85, 1.0, 1.0);
uniform float brightness : hint_range(0.0, 12.0) = 2.2;

void vertex() {
	// -Z del modelo = direccion de vuelo (Projectile.look_at). MODEL_MATRIX[2] es la columna Z.
	vec3 axis = -MODEL_MATRIX[2].xyz;
	float axis_len = length(axis);
	// Un modelo sin escala util deja el quad como esta: mejor un frame raro que un NaN.
	if (axis_len > 0.0001) {
		axis /= axis_len;
		vec3 origin = MODEL_MATRIX[3].xyz;
		// Componente de la mirada perpendicular al eje: la normal mas cercana a la camara que
		// respeta el eje de vuelo.
		vec3 to_cam = CAMERA_POSITION_WORLD - origin;
		vec3 normal = to_cam - axis * dot(to_cam, axis);
		// Degenerado: la camara mira JUSTO por el eje de vuelo (la onda viene de frente). Cualquier
		// perpendicular sirve; el arco se ve de canto de todos modos.
		if (dot(normal, normal) < 0.000001) {
			normal = abs(axis.y) < 0.99 ? cross(axis, vec3(0.0, 1.0, 0.0)) : vec3(1.0, 0.0, 0.0);
		}
		normal = normalize(normal);
		vec3 across = cross(normal, axis);
		// La escala del nodo se conserva: X del quad estira a lo LARGO del vuelo, Y a lo ANCHO.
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
	// Espacio centrado -1..1. p.x va A LO LARGO del vuelo (+1 = punta), p.y a lo ANCHO del arco.
	// La base que arma vertex() es derecha (normal = cross(eje, ancho)), asi que el quad no sale
	// espejado y +p.x cae del lado de la punta sin corregir nada.
	vec2 p = UV * 2.0 - 1.0;

	// SDF de los dos discos: negativo adentro, y su valor es la distancia al borde.
	float outer = length(p - vec2(arc_center, 0.0)) - arc_radius;
	float inner = length(p - vec2(arc_center - crescent_thickness, 0.0)) - arc_radius * inner_scale;
	// Diferencia de conjuntos: dentro del de afuera Y fuera del que recorta. De acá salen las puntas.
	float crescent = max(outer, -inner);

	// Base: la panza de la media luna.
	float base = 1.0 - smoothstep(-edge_softness, edge_softness, crescent);
	// Highlight: el filo corre por el borde de AFUERA (`outer`), no por todo el contorno — es el lado
	// que corta. Se recorta contra la base para que no se dibuje donde la media luna ya no existe.
	float edge = base * (1.0 - smoothstep(0.0, highlight_width, abs(outer)));

	// Support: la erosion le come el contorno y le saca el borde de calco.
	float noise = texture(erosion_noise, UV * erosion_scale + TIME * erosion_scroll).r;
	float erode = smoothstep(erosion_strength, erosion_strength + erosion_softness, noise);

	ALBEDO = tint.rgb * brightness * (1.0 + edge * highlight_gain);
	// El filo se erosiona a medias (mix): si se lo come igual que la panza, la onda pierde el borde
	// que la hace leer como corte y queda una mancha.
	ALPHA = clamp(base * erode + edge * mix(erode, 1.0, 0.5), 0.0, 1.0) * tint.a;
}

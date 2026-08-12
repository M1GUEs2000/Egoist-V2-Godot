shader_type spatial;
// Cinta tendida ENTRE dos puntos. La geometria la genera VfxTether como una tira de triangulos en
// espacio de mundo; este shader solo la pinta. Las dos UV son el contrato entre los dos:
//
//   UV.x = A LO LARGO, 0 = el ancla de origen (el gajo del bloque), 1 = el ancla de destino (el jugador).
//   UV.y = A LO ANCHO, 0 y 1 son los dos bordes de la tira, 0.5 es el eje central.
//
// Es un PERFIL, no un recorte (mismo criterio que visual/vfx_slash_impact.gdshader): la tira que
// llega tiene ancho constante y aca se le talla el grosor, asi el afilado se tunea sin regenerar
// geometria. La cinta se afina hacia las DOS puntas, no hacia un lado como sword_trail: no es un
// filo, es un vinculo entre dos anclas y ninguna de las dos manda sobre la otra.
//
// blend_add = el negro se vuelve transparente solo y la cinta suma luz (glow con el bloom del
// proyecto), igual que visual/sword_trail.gdshader. depth_draw_never evita que la tira se tape a si
// misma donde se cruza consigo misma al serpentear; el depth TEST sigue activo, asi que la cinta
// queda tapada por las paredes que hay entre el bloque y el jugador — que es lo correcto: el
// vinculo no atraviesa el nivel.
render_mode blend_add, cull_disabled, unshaded, shadows_disabled, depth_draw_never;

// Ruido de erosion. Procedural (NoiseTexture2D + FastNoiseLite armado por el nodo), sin PNG en
// disco: la regla de la boveda es cero arte final antes de H3.
uniform sampler2D erosion_noise : filter_linear, repeat_enable;

// Cuantas veces cabe el ruido sobre la cinta. X estira el patron a lo largo, Y a lo ancho.
uniform vec2 erosion_scale = vec2(3.0, 1.0);

// Paneo del ruido en UV/segundo. La X POSITIVA es la que hace que la textura viaje del bloque
// hacia el jugador: es la direccion de la energia (el bloque ofrece, no absorbe). Invertirla da
// vuelta la lectura entera del efecto.
uniform vec2 erosion_scroll = vec2(0.45, 0.0);

// Cuanto se come el ruido a la cinta. 0 = cinta llena y pareja; 1 = queda hecha jirones.
uniform float erosion_strength : hint_range(0.0, 1.0) = 0.45;

// Que tan blando es el borde de la erosion. Bajo = recorte duro y sucio; alto = disuelve suave.
uniform float erosion_softness : hint_range(0.01, 1.0) = 0.45;

// Grosor de la cinta al centro, en fraccion del ancho de la tira. 1.0 = usa la tira entera; bajar
// esto adelgaza la cinta sin tocar la geometria (y sin ahorrar overdraw: para eso se baja el ancho
// en el tuning del nodo).
uniform float belly : hint_range(0.05, 1.0) = 0.85;

// Cuanto AFILA hacia las dos puntas. 1 = afinado parejo; mas alto = panza gorda al centro que se
// cierra de golpe cerca de las anclas.
uniform float taper : hint_range(0.2, 6.0) = 1.4;

// Suavidad del contorno de la cinta. Es lo que la hace difusa en vez de una banda recortada.
uniform float edge_softness : hint_range(0.001, 0.5) = 0.22;

// Donde arranca el nucleo brillante, en fraccion del grosor LOCAL (no del ancho de la tira): asi
// el nucleo se afina solo junto con la cinta y siempre queda orillado del color de borde, muevas
// el belly que muevas. Mismo criterio que el core_width del tajo de la Espada.
uniform float core_width : hint_range(0.0, 1.0) = 0.45;

// Cuanto pesa el nucleo sobre el color de borde. >1 lo empuja al bloom.
uniform float core_gain : hint_range(0.0, 8.0) = 2.2;

// Desvanecido en cada ancla, en fraccion del largo. El del jugador suele ir mas alto: la cinta se
// disuelve antes de tocarlo en vez de clavarsele encima.
uniform float fade_at_origin : hint_range(0.0, 0.5) = 0.06;
uniform float fade_at_target : hint_range(0.0, 0.5) = 0.22;

// Color del nucleo y del borde. Los escribe el bloque con la emision y el color PUROS de la
// feature que tiende esta cinta (rojo launch, verde dash, celeste meter...).
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 fringe_tint : source_color = vec4(1.0);

// Multiplicador de brillo. >1 empuja el bloom.
uniform float brightness : hint_range(0.0, 8.0) = 1.8;

// Encendido por proximidad al jugador, escrito por frame desde TraversalBlock._update_tethers.
// 0 apaga la cinta entera; es tambien lo que la corta durante el hit_cooldown del bloque.
uniform float intensity : hint_range(0.0, 1.0) = 1.0;

// Cuanto MULTIPLICA el brillo la proximidad: 1 = la cinta brilla igual de lejos que encima y lo
// unico que sube al acercarse es la opacidad; mas alto = la cinta se calienta y cruza el umbral del
// bloom recien cuando estas cerca. Es el knob de "prende al acercarse" de la cinta, hermano del
// glow_min_energy/glow_max_energy que hace lo mismo con la superficie del bloque.
uniform float proximity_gain : hint_range(1.0, 8.0) = 3.0;

void fragment() {
	float along = UV.x;
	// -1..1 con el eje de la cinta en 0: el perfil se mide en distancia al eje.
	float across = UV.y * 2.0 - 1.0;

	// Perfil: sin(along*PI) vale 0 exacto en las dos anclas y 1 al centro; el exponente decide
	// cuanto se demora en afilar. Piso minimo para que las puntas no degeneren el smoothstep.
	float half_thickness = max(belly * pow(sin(along * PI), taper), 0.0001);

	float distance_to_axis = abs(across);
	float shape = 1.0 - smoothstep(half_thickness - edge_softness, half_thickness, distance_to_axis);

	// El nucleo se mide contra el grosor LOCAL, no contra el ancho de la tira.
	float core = 1.0 - smoothstep(0.0, half_thickness * core_width, distance_to_axis);

	// Mismo patron que sword_trail: el umbral ES la fuerza, y el smoothstep contra el ruido da el
	// borde comido en vez de un recorte plano. Con fuerza 0 el umbral no llega a morder y la cinta
	// queda llena.
	vec2 noise_uv = UV * erosion_scale + TIME * erosion_scroll;
	float noise = texture(erosion_noise, noise_uv).r;
	float erode = smoothstep(erosion_strength, erosion_strength + erosion_softness, noise);

	// Las dos anclas se desvanecen: sin esto la cinta nace y muere con un borde duro, que lee como
	// un palo pegado al bloque en vez de algo que se estira.
	float ends = smoothstep(0.0, max(fade_at_origin, 0.0001), along)
			* (1.0 - smoothstep(1.0 - max(fade_at_target, 0.0001), 1.0, along));

	// La proximidad entra DOS veces y a proposito: en el ALBEDO sube la temperatura (esto empuja el
	// bloom, que es lo que se lee como "brilla mas"), y en el ALPHA sube la presencia. Con blend_add
	// el alpha solo escala lo que se suma, asi que sin el termino del albedo la cinta se ve mas
	// opaca al acercarse pero nunca mas caliente.
	float glow = mix(1.0, proximity_gain, intensity);
	ALBEDO = mix(fringe_tint.rgb, tint.rgb * core_gain, core) * brightness * glow;
	ALPHA = shape * erode * ends * intensity * mix(fringe_tint.a, tint.a, core);
}

shader_type sky;

// Cielo del campo: DOS panoramas equirectangulares mezclados por el viraje de mundo.
//
// Existe porque PanoramaSkyMaterial no sabe mezclar: tiene una sola textura, asi que con el vira el
// cielo solo podria cambiar de golpe. Y el cielo NO puede usar el barrido por posicion como el
// cesped o los arboles: se dibuja al infinito, no tiene una posicion contra la que medir el frente.
// Por eso lee `world_blend`, el numero global que publica WorldVisual y que viaja de 0 a 1 en el
// mismo tiempo que la onda tarda en barrer la geometria: el fondo y el piso terminan juntos.
//
// Sin un nodo WorldVisual en la escena el global queda en 0 y esto dibuja el panorama vivo, que es
// exactamente lo que hacia el PanoramaSkyMaterial que habia antes.
global uniform float world_blend;

uniform sampler2D panorama_living : source_color, filter_linear, hint_default_black;
uniform sampler2D panorama_dead : source_color, filter_linear, hint_default_black;
uniform float energy : hint_range(0.0, 4.0, 0.05) = 1.0;

void sky() {
	// Proyeccion equirectangular, la misma que hace PanoramaSkyMaterial por dentro: la horizontal es
	// el angulo alrededor de Y y la vertical el angulo desde el polo. El -EYEDIR.z alinea la costura
	// donde la pone Godot, para que `sky_rotation` siga significando lo mismo que antes.
	vec2 uv = vec2(
		atan(EYEDIR.x, -EYEDIR.z) / (2.0 * PI) + 0.5,
		acos(clamp(EYEDIR.y, -1.0, 1.0)) / PI
	);
	vec3 living = texture(panorama_living, uv).rgb;
	vec3 dead = texture(panorama_dead, uv).rgb;
	COLOR = mix(living, dead, clamp(world_blend, 0.0, 1.0)) * energy;
}

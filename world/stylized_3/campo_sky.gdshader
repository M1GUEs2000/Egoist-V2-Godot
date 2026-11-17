shader_type sky;

// Cielo del campo: DOS panoramas equirectangulares mezclados por el viraje de mundo.
//
// Existe porque PanoramaSkyMaterial no sabe mezclar: tiene una sola textura, asi que con el vira el
// cielo solo podria cambiar de golpe. Y el cielo NO puede usar el barrido por posicion como el
// cesped o los arboles: se dibuja al infinito, no tiene una posicion contra la que medir el frente.
// Por eso lee el viraje de WorldVisual, que viaja de 0 a 1 en el mismo tiempo que la onda tarda en
// barrer la geometria: el fondo y el piso terminan juntos.
//
// NO lee el global `world_blend` sino este uniform PROPIO, que WorldVisual escribe en el material.
// Con el global el cielo visible cambiaba pero la NIEBLA no: con `fog_aerial_perspective` la niebla
// toma su color del reflejo del cielo (radiance), y Godot solo lo recalcula cuando el MATERIAL del
// cielo cambia — mover un global no lo marca. Se conserva este uniform propio para el viraje;
// TIME tambien anima ahora el desplazamiento horizontal del panorama cuando se habilita.
//
// Sin un nodo WorldVisual en la escena queda en 0 y esto dibuja el panorama vivo, que es exactamente
// lo que hacia el PanoramaSkyMaterial que habia antes.
uniform float sky_world_blend : hint_range(0.0, 1.0) = 0.0;

uniform sampler2D panorama_living : source_color, filter_linear, hint_default_black;
uniform sampler2D panorama_dead : source_color, filter_linear, hint_default_black;
uniform float energy : hint_range(0.0, 4.0, 0.05) = 1.0;
// Misma velocidad UV y reloj que las sombras de nubes; 0 conserva el cielo fijo de otras escenas.
global uniform float cloud_speed;
uniform float sky_motion_multiplier : hint_range(0.0, 2.0, 0.01) = 0.0;

void sky() {
	// Proyeccion equirectangular, la misma que hace PanoramaSkyMaterial por dentro: la horizontal es
	// el angulo alrededor de Y y la vertical el angulo desde el polo. El -EYEDIR.z alinea la costura
	// donde la pone Godot, para que `sky_rotation` siga significando lo mismo que antes.
	vec2 uv = vec2(
		atan(EYEDIR.x, -EYEDIR.z) / (2.0 * PI) + 0.5,
		acos(clamp(EYEDIR.y, -1.0, 1.0)) / PI
	);
	// Solo gira en horizontal: conserva la altura del horizonte y envuelve la costura.
	uv.x = fract(uv.x + TIME * cloud_speed * sky_motion_multiplier);
	vec3 living = texture(panorama_living, uv).rgb;
	vec3 dead = texture(panorama_dead, uv).rgb;
	COLOR = mix(living, dead, clamp(sky_world_blend, 0.0, 1.0)) * energy;
}

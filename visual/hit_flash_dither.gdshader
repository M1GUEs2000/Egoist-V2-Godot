shader_type spatial;
// Fogonazo blanco del golpe, TRAMADO: va como material_overlay sobre las mallas del enemigo (ver
// EnemyBase._play_hit_dither_flash). No toca el material del cuerpo: pinta encima y descarta los
// pixeles que la trama Bayer deja afuera, asi el flash se disuelve en pixeles en vez de fundirse.
// Opaco a proposito: sin alpha no hay orden de transparencias que pelear con el cuerpo.
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

uniform vec3 flash_color : source_color = vec3(1.0);
// Por encima de 1 dispara el bloom del WorldEnvironment.
uniform float brightness = 1.0;
// Fraccion de pixeles encendidos: 1 = blanco solido, 0 = apagado. La anima el .gd.
uniform float coverage : hint_range(0.0, 1.0) = 0.0;
// Tamaño de la celda de la trama en pixeles de pantalla.
uniform float pixel_size : hint_range(1.0, 8.0, 1.0) = 2.0;

// Umbral Bayer 4x4 (misma matriz que pixel_toon_bayer, normalizada a (v + 0.5) / 16).
float bayer4(vec2 fragcoord) {
	vec2 cell = floor(fragcoord / pixel_size);
	float x = mod(cell.x, 4.0);
	float y = mod(cell.y, 4.0);
	float threshold;
	if (y < 1.0) {
		threshold = x < 1.0 ? 0.0 : (x < 2.0 ? 8.0 : (x < 3.0 ? 2.0 : 10.0));
	} else if (y < 2.0) {
		threshold = x < 1.0 ? 12.0 : (x < 2.0 ? 4.0 : (x < 3.0 ? 14.0 : 6.0));
	} else if (y < 3.0) {
		threshold = x < 1.0 ? 3.0 : (x < 2.0 ? 11.0 : (x < 3.0 ? 1.0 : 9.0));
	} else {
		threshold = x < 1.0 ? 15.0 : (x < 2.0 ? 7.0 : (x < 3.0 ? 13.0 : 5.0));
	}
	return (threshold + 0.5) / 16.0;
}

void fragment() {
	if (coverage <= bayer4(FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = flash_color * brightness;
}

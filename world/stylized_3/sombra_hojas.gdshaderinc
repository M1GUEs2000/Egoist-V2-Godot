// Sombra CALADA: le abre huequitos de luz a la sombra proyectada, como el sol colandose entre las
// hojas de una copa.
//
// No sale del arbol sino de quien RECIBE la sombra (el piso y el cesped del campo). Calar la copa
// de verdad -- alpha picado en las hojas para que el shadow pass deje pasar luz -- significaria
// agujerear tambien la copa vista de frente y multiplicar el costo del shadow map; aca el efecto
// cuesta dos muestras de ruido en el fragmento que ya se estaba sombreando igual.
//
// La contra honesta de hacerlo asi: el patron esta anclado al MUNDO, no a la copa que lo tira. No se
// mueve con el viento y cualquier sombra recibe el calado, tambien la del jugador. Con manchas del
// tamano de una hoja eso no se lee, pero subir `leaf_shadow_scale` hasta manchones grandes lo delata.
//
// El ruido entra por parametro y no se toma de zonas.gdshaderinc para que este include no dependa de
// que lo incluyan despues de aquel.

group_uniforms SombraDeHojas;
// Cuanta luz se recupera en el hueco mas abierto. 0 apaga la feature y la sombra vuelve a ser la
// solida de siempre: es el lado apagado del toggle del panel.
uniform float leaf_shadow_amount : hint_range(0.0, 1.0, 0.01) = 0.0;
// Escala del patron, en REPETICIONES POR METRO. En 1.6 la mancha mide unos 60 cm, que es tamano de
// hoja; bajarlo a menos de 0.3 da manchones de varios metros que se leen como nubes, no como copa.
uniform float leaf_shadow_scale : hint_range(0.05, 6.0, 0.01) = 1.6;
// Cuanto ruido hace falta para que ahi pase luz. ALTO = pocos huecos y la sombra sigue cerrada.
uniform float leaf_shadow_threshold : hint_range(0.0, 1.0, 0.01) = 0.52;
uniform float leaf_shadow_softness : hint_range(0.0, 0.5, 0.01) = 0.1;
// El color con el que se rellena lo que SIGUE en sombra. Es el oscuro del cesped y no negro: una
// sombra sobre pasto rebota verde, y en negro el calado se lee como suciedad en la textura.
uniform vec4 leaf_shadow_color : source_color = vec4(0.16831375, 0.4367059, 0.29568632, 1.0);
uniform float leaf_shadow_tint : hint_range(0.0, 1.0, 0.01) = 0.35;
// Cuanto se pasea el patron, en metros. Es la sombra respirando: las hojas de arriba se mueven,
// asi que los huecos que dejan pasar el sol tampoco se quedan quietos. Va CHICO -- una fraccion
// del tamano de la mancha -- porque no es viento, es que la sombra no este congelada. Pasado de
// rosca el suelo se lee como agua.
uniform float leaf_shadow_drift : hint_range(0.0, 0.5, 0.005) = 0.08;
// Vueltas por segundo del recorrido. Lento: a 0.6 el ocho se completa cada diez segundos.
uniform float leaf_shadow_drift_speed : hint_range(0.0, 4.0, 0.05) = 0.6;

// 1 donde el sol pasa entre las hojas, 0 donde la copa tapa.
//
// Dos octavas y no una: con una sola, todos los huecos salen del mismo tamano y la sombra se lee
// como una trama regular. La segunda va a otra frecuencia y corrida, para que se mezclen huecos
// grandes y chicos igual que abajo de un arbol.
// El paseo en forma de OCHO. Es una Lissajous 1:2: la componente vertical va al doble de
// frecuencia que la horizontal, y eso es justo lo que cruza el recorrido en el medio y lo cierra
// en un ocho. Un circulo (sin/cos a la misma frecuencia) se lee como deriva en una direccion; el
// ocho vuelve sobre si mismo y por eso parece que la sombra oscila en el lugar en vez de irse.
vec2 leaf_shadow_paseo(float fase) {
	float t = TIME * leaf_shadow_drift_speed + fase;
	return vec2(sin(t), sin(t * 2.0) * 0.5) * leaf_shadow_drift;
}

float leaf_shadow_holes(sampler2D noise, vec2 world_xz) {
	// Cada octava pasea con su propia fase. Con las dos en fase, el patron entero se traslada en
	// bloque y se nota que es UNA imagen moviendose; desfasadas, los huecos grandes y los chicos se
	// cruzan entre si y parece que hay capas de hojas una encima de otra.
	float a = texture(noise, (world_xz + leaf_shadow_paseo(0.0)) * leaf_shadow_scale).r;
	float b = texture(noise, (world_xz + leaf_shadow_paseo(2.1))
			* leaf_shadow_scale * 2.3 + vec2(37.0, 11.0)).r;
	float pattern = a * 0.62 + b * 0.38;
	return smoothstep(leaf_shadow_threshold - leaf_shadow_softness,
		leaf_shadow_threshold + leaf_shadow_softness, pattern);
}

// La atenuacion de la luz con los huecos ya abiertos. Solo puede SUMAR luz y solo donde ya habia
// sombra (`1.0 - attenuation`): un pixel a pleno sol no se toca, asi el calado aparece nada mas
// abajo de las copas y no como un patron tirado sobre el campo entero.
float leaf_shadow_attenuation(sampler2D noise, float attenuation, vec2 world_xz) {
	if (leaf_shadow_amount <= 0.0) {
		return attenuation;
	}
	float shadowed = 1.0 - attenuation;
	return clamp(attenuation + shadowed * leaf_shadow_holes(noise, world_xz) * leaf_shadow_amount,
		0.0, 1.0);
}

// El relleno de lo que quedo en sombra DESPUES de abrir los huecos. Se suma como luz y no se mezcla
// con el ALBEDO porque el albedo es uno solo para el pixel: la parte iluminada del calado tiene que
// quedar con el color limpio del campo.
vec3 leaf_shadow_fill(float attenuation) {
	if (leaf_shadow_amount <= 0.0) {
		return vec3(0.0);
	}
	return leaf_shadow_color.rgb * leaf_shadow_tint * (1.0 - attenuation);
}

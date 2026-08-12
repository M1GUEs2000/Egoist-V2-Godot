shader_type spatial;
// Glitch del gajo de world switch del TraversalBlock: la porcion de superficie que le toca a la
// feature "cambio de mundo" se rompe en bandas horizontales, como una señal corrupta. Es la firma
// visual de "esto reescribe la realidad", y se ve SIEMPRE, no solo al golpear el bloque: mirandolo
// ya sabes que te va a dar vuelta el mundo, y que tan violento va a ser el vuelco.
//
// Reemplaza al StandardMaterial3D que llevan los otros gajos, asi que tiene que reproducir lo que
// aquel hacia o el bloque se ve distinto segun la feature: albedo apagado (lo oscurece
// TraversalBlock antes de pasarlo, ver _repaint_segments) y emision que sube por proximidad al
// jugador. Por eso `emission_energy` existe como uniform: es el emission_energy_multiplier que
// _update_glow mueve cada frame.
//
// Todo el caos lo maneja `force`: 1.0 es el glitch base y sube con el world_switch_speed del bloque
// (ver TraversalBlock._glitch_force). Mueve CUATRO cosas a la vez -- cuanto se corren las bandas,
// cuantas bandas se rompen, cuantas se tiñen del otro mundo, y cada cuanto cambia el patron -- para
// que "mas rapido" se lea como mas roto y mas erratico, y no como la misma figura pero mas grande.

uniform vec3 albedo_color : source_color = vec3(0.1, 0.02, 0.1);
uniform vec3 emission_color : source_color = vec3(0.6, 0.1, 0.9);
// Es el emission_energy_multiplier del StandardMaterial3D: lo mueve _update_glow por proximidad.
uniform float emission_energy = 0.4;

// Color del mundo en el que el jugador esta AHORA. El gajo de base ya lleva el color del mundo
// DESTINO (a donde te manda el bloque), asi que este es el contrario: las bandas rotas que se
// pintan con el dejan ver, por la grieta, la realidad que el switch esta por tapar. Los dos mundos
// peleando por la misma superficie. Lo escribe TraversalBlock._set_segment_colors en cada switch.
uniform vec3 fringe_color : source_color = vec3(1.0, 0.55, 0.05);
uniform vec3 fringe_albedo : source_color = vec3(0.2, 0.11, 0.01);
// Que fraccion de las bandas ROTAS se tiñe del otro mundo, a fuerza 1. La fuerza lo sube: cuanto
// mas violenta la onda, mas se cuela el otro lado. 0 = el gajo nunca cambia de color (solo se
// rompe la forma).
uniform float color_bleed = 0.5;
// Grosor de la franja teñida DENTRO de la banda que la contiene. 1.0 = ocupa la banda entera;
// 0.75 = un 25% mas fina, recortada parejo arriba y abajo. Bajarlo deja al color del destino
// mandando la lectura del gajo y al otro mundo asomando como una veta.
uniform float fringe_thickness = 0.75;

// Maestro del glitch. 1 = base; TraversalBlock lo sube segun world_switch_speed.
uniform float force = 1.0;
// En cuantas bandas horizontales se parte el cuerpo. Alto = tiras finas tipo scanline rota.
uniform float band_count = 14.0;
// Cuanto se corre de costado una banda rota, en metros de espacio de modelo (escala con el bloque).
uniform float displace = 0.06;
// Separacion de canales de color en las bandas rotas: el borde cromatico del glitch.
uniform float rgb_split = 0.5;
// Cuanto se apaga una banda rota (perdida de señal). 1 = se va a negro del todo.
uniform float dropout = 0.45;
// Patrones nuevos por segundo a fuerza 1. Es el "cada cuanto salta" el glitch.
uniform float churn = 12.0;
// Que fraccion de las bandas se rompe a fuerza 1. A fuerza alta se saturan casi todas.
uniform float band_activity = 0.35;
// Densidad de las scanlines a lo largo del cuerpo.
uniform float scanline_density = 30.0;
// Cuanto oscurecen las scanlines. 0 = sin scanlines.
uniform float scanline_strength = 0.25;
// Velocidad a la que las scanlines recorren el cuerpo hacia arriba.
uniform float scanline_scroll = 2.0;

varying float v_band_rand;  // 0..1 propio de la banda, fijo durante todo el tick
varying float v_broken;     // 1 = esta banda esta rota en este tick, 0 = intacta
varying float v_bleed;      // 1 = esta banda rota ademas se tiñe del mundo contrario
varying float v_local_y;    // altura local ANTES de desplazar, para que las scanlines no tiemblen

// Hash escalar barato y estable: misma entrada -> mismo valor, sin textura de ruido.
float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void vertex() {
	v_local_y = VERTEX.y;
	// La banda sale de la altura en espacio de MODELO: es estable aunque el bloque este escalado
	// 2x-5x (varias instancias de test_scene lo estan), asi que un bloque grande no se parte en mas
	// bandas que uno chico, solo en bandas mas gruesas.
	float band = floor(VERTEX.y * band_count);
	// Tiempo cuantizado: el glitch SALTA a un patron nuevo en cada tick en vez de deslizarse suave,
	// que es lo que lo hace leer como digital y no como una ola. Mas fuerza = mas ticks por segundo.
	float tick = floor(TIME * churn * max(force, 0.001));
	v_band_rand = hash11(band * 17.13 + tick * 71.7);
	// Solo una fraccion de las bandas se rompe por tick. La fuerza abre esta compuerta hasta que,
	// bien arriba, se rompen casi todas a la vez.
	float gate = clamp(force * band_activity, 0.0, 1.0);
	// Hash distinto al de v_band_rand: si compartieran semilla, las bandas que se rompen serian
	// siempre las que mas se corren y el efecto quedaria ordenado en vez de erratico.
	v_broken = step(1.0 - gate, hash11(band * 5.21 + tick * 29.3));
	// De las bandas rotas, solo algunas se tiñen del otro mundo: si se tiñeran todas, el gajo entero
	// cambiaria de color y dejaria de decir a donde te manda el bloque. Tercer hash, por lo mismo que
	// el segundo: con semilla compartida el color caeria siempre en las mismas bandas.
	float bleed_gate = clamp(force * color_bleed, 0.0, 1.0);
	v_bleed = v_broken * step(1.0 - bleed_gate, hash11(band * 11.97 + tick * 47.1));
	// Corrimiento lateral con signo: el tearing horizontal clasico.
	float shift = (v_band_rand * 2.0 - 1.0) * displace * force * v_broken;
	VERTEX.x += shift;
	// Tambien en Z, no solo en X: la camara es isometrica y gira, asi que un corrimiento puro en X
	// desapareceria justo cuando el bloque se mira de canto.
	VERTEX.z += shift * 0.6;
}

void fragment() {
	// Perdida de señal: la banda rota se apaga parcialmente.
	float drop = 1.0 - v_broken * dropout * clamp(force, 0.0, 2.0);
	// Sin textura que desplazar, el "RGB split" se hace pesando distinto cada canal en las bandas
	// rotas: eso es lo que produce el borde cromatico sobre una superficie de color plano. Es un
	// matiz sobre el color que ya hay; el cambio de color de verdad lo hace el fringe de abajo.
	float split = rgb_split * force * v_broken;
	vec3 channels = vec3(1.0 + split, 1.0 - split * 0.5, 1.0 + split * 0.75);
	// Las scanlines van sobre la EMISION, no sobre el albedo: asi se leen junto al glow del proyecto
	// en vez de ensuciar el color base del gajo.
	float scan = 1.0 - scanline_strength * step(0.5, fract(v_local_y * scanline_density - TIME * scanline_scroll));
	// La franja del mundo actual es mas fina que la banda que la contiene: se recorta parejo arriba y
	// abajo hasta fringe_thickness, asi el color del destino sigue mandando y el otro mundo se asoma
	// como una veta en vez de comerse media banda.
	// El fract va aca y no en un varying a proposito: calculado por vertice se interpola mal justo
	// donde da la vuelta de 1 a 0, y dejaria una costura visible dentro del triangulo.
	float band_pos = fract(v_local_y * band_count);
	float fringe_mask = step(abs(band_pos - 0.5), fringe_thickness * 0.5);
	float bleed = v_bleed * fringe_mask;
	// La banda teñida cambia de mundo ENTERA (albedo y emision). Si solo cambiara la emision, el
	// color del otro lado se lavaria contra el albedo del destino y saldria un tono sucio en vez de
	// una franja limpia de la otra realidad.
	vec3 base_albedo = mix(albedo_color, fringe_albedo, bleed);
	vec3 base_emission = mix(emission_color, fringe_color, bleed);
	ALBEDO = base_albedo * drop;
	EMISSION = base_emission * emission_energy * drop * scan * channels;
}

class_name ArmTuning extends Resource
## Tuning del Brazo (puño remoto, habilidad permanente — no WeaponBase, no ocupa slot X/Y).
## Instancia .tres en data/. Primera pasada: solo combate, solo tap.

## Daño del golpe remoto. Bajo a propósito: el Brazo ayuda, no reemplaza a las armas.
@export var damage := 2.0
## Poise que come el golpe. Bajo a propósito: casi nunca quiebra por sí solo.
@export var stun: StunSettings
## Segundos minimos entre dos golpes consecutivos (cadencia).
@export var tap_cadence := 0.15
## Un segundo tap durante la cadencia puede esperar como maximo este tiempo. Solo hay un tap
## bufferizado: mas inputs no forman una rafaga.
@export var tap_buffer_duration := 0.5
## Secuencia mecanica del tap remoto: un AttackStep por golpe, sin repeat (cada press dispara UN
## paso, no una vuelta). Sin clip: el Brazo no tiene animacion todavia, solo abre/cierra el hitbox
## durante `AttackSequence.step_time`. Los pasos se recorren en ronda (pum, pum, pum, y vuelve).
@export var tap_sequence: AttackSequence
## Radio de la esfera de golpe que se posiciona sobre el target.
@export var hitbox_radius := 0.35
## Meter que gana un golpe conectado. Propio y bajo, independiente de WeaponTuning/PlayerTuning.
@export var meter_gain_on_hit := 1.0

@export_group("Combate: cuerda al enemigo")
## El golpe al enemigo ya no aparece encima suyo: sale la cuerda con el antebrazo en la punta (la
## misma rapidez y aceleracion que hacia un filo, `ledge_reach_*`) y el golpe conecta recien cuando
## el puño llega. Al conectar solo le pega: no te lleva al enemigo ni lo trae hacia vos (ver
## PlayerArm._apply_hit_float).
##
## Segundos que la caida queda suspendida al LANZAR la cuerda a un enemigo estando en el aire. A
## diferencia del filo, no se corta al conectar. 0 = sin flote.
@export_range(0.0, 2.0, 0.01, "suffix:s") var enemy_reach_air_float_duration := 0.1
## Cuanta gravedad conservas durante ese flote. 0 = suspension total; 1 = caida normal.
@export_range(0.0, 1.0, 0.01) var enemy_reach_air_float_fall_scale := 0.4
## Multiplica `ledge_reach_acceleration` SOLO en la cuerda al enemigo (combate). La rapidez inicial
## no cambia. 2 = el doble de aceleracion; 1 = igual que la del filo. Filos, interactuables y el
## tap de empujon no se tocan.
@export_range(0.0, 10.0, 0.05) var enemy_reach_acceleration_scale := 2.0
## Mover del JUGADOR cuando el puño impacta a un enemigo estando en el aire (en piso no hace nada).
## Con `only_floater` solo cuelga (`float_duration` / `float_fall_scale`); apagandolo es un recorrido
## real (direction/distance/speed...) con su Floater al terminar. FORWARD/BACK = facing del jugador.
## Ver data/mover_settings.gd.
@export var air_hit_player_mover: MoverSettings
## Gravedad creciente del floater del JUGADOR: cada golpe de Brazo seguido en el aire multiplica el
## `float_fall_scale` de `air_hit_player_mover` por este valor (golpe 1 = base, golpe 2 = base x 1.33,
## golpe 3 = base x 1.33^2...). El Floater lo topa en 1 (caida normal). Cualquier golpe de arma que
## conecte (Espada, Mazo...) o aterrizar reinicia la racha. 1 = sin crecimiento.
@export_range(1.0, 3.0, 0.01) var air_hit_player_float_gravity_growth := 1.33
## Mover del ENEMIGO golpeado si esta en el aire (EnemyBase.request_mover: solo si el golpe lo dejo
## aceptando control vertical). Con `only_floater` solo cuelga; apagandolo lo mueve de verdad.
## FORWARD = lejos tuyo (facing del jugador). Cada cuerpo con su propio perfil.
@export var air_hit_enemy_mover: MoverSettings
## Anti-spam del hold del enemigo: el golpe de Brazo numero n SEGUIDO sobre el mismo enemigo lo
## sostiene `float_duration / base^n` (sin otro golpe en medio). Con 1.1: /1.1, /1.21, /1.331...
## Cualquier otro golpe del jugador (Espada, Mazo...) lo resetea. 1 = sin decaimiento.
@export_range(1.0, 3.0, 0.01) var air_hit_enemy_float_decay_base := 1.1
## Alcance de la cuerda contra un enemigo, en metros, medido torso a torso al lanzar. Un enemigo mas
## lejos se sigue marcando y el tap igual sale, pero la cuerda vuela solo hasta este largo en su
## direccion, no engancha nada y vuelve como latigo (sin golpe).
@export_range(1.0, 40.0, 0.5, "suffix:m") var enemy_reach_range := 11.0
## Multiplica la CARGA en el muñon (ver grupo "Carga de la cuerda") solo del golpe al enemigo. 1 = lo
## que hubiera tardado la cuerda normal; 0.5 = la mitad, el golpe sale y conecta antes. Filos,
## interactuables y el tap de empujon no se tocan.
@export_range(0.0, 2.0, 0.05) var enemy_reach_charge_scale := 0.5

@export_group("Combate: hold al enemigo")
## Mantener L1 sobre un enemigo NO pega: lo engancha. Soltar antes de `hold_ready_time` es un tap
## normal (el golpe sale al soltar); mantenerlo hasta ahi deja el hold LISTO: sale la estrella del
## agarre sobre el enemigo y te suspende un instante. Al soltar L1 el puño vuela y tira segun el
## enemigo (`EnemyBase.apex_arm_response`): los livianos vienen hacia vos, el fuerte te lleva a el.
## Un enemigo sin respuesta (NONE) o fuera de `enemy_reach_range` no engancha: soltar es un tap.
##
## Segundos de L1 apretado para que el hold quede listo.
@export_range(0.05, 1.0, 0.01, "suffix:s") var hold_ready_time := 0.2
## Float del jugador cuando el hold queda listo (solo en el aire). 0 = sin float.
@export_range(0.0, 2.0, 0.01, "suffix:s") var hold_ready_float_duration := 0.2
## Gravedad que conservas durante ese float. 0 = suspension total; 1 = caida normal.
@export_range(0.0, 1.0, 0.01) var hold_ready_float_fall_scale := 0.2
## Con el hold listo la estrella del agarre late en el brazo hasta que sueltes: sale una nueva cada
## `hold_star_pulse_interval` segundos, siguiendo al puño.
@export_range(0.05, 2.0, 0.01, "suffix:s") var hold_star_pulse_interval := 0.3
## Rapidez con la que el antebrazo vuela al enemigo al soltar, antes del tiron.
@export_range(5.0, 300.0, 1.0, "suffix:m/s") var hold_reach_speed := 60.0
## Recorrido del tiron (el cuerpo que viaja: vos o el enemigo). La distancia se calcula sola hasta
## `hold_pull_stop_distance`; su Floater al terminar sostiene a los dos.
@export var hold_pull_mover: MoverSettings
## Separacion final entre los cuerpos al terminar el tiron, en metros.
@export_range(0.1, 5.0, 0.1, "suffix:m") var hold_pull_stop_distance := 1.2

@export_group("Ledges: lock-on")
## El volumen del lock-on fuera de la pared es una CAJA plantada delante del jugador, girada con su
## frente horizontal (no con la camara ni con el stick). Todo filo e interactuable que caiga adentro
## es candidato y gana el mas centrado. Deslizando una pared manda otro volumen (ver "Ledges:
## lock-on en pared"); esta caja no se usa ahi.
##
## Ancho total de la caja, en metros, repartido mitad a cada lado del jugador.
@export_range(0.5, 30.0, 0.1, "suffix:m") var ledge_lock_box_width := 6.0
## Largo de la caja hacia adelante, en metros: arranca en los pies y termina aca.
@export_range(0.5, 30.0, 0.1, "suffix:m") var ledge_lock_box_length := 8.0
## Alto de la caja, en metros, contado desde su base (`ledge_lock_box_bottom`).
@export_range(0.5, 30.0, 0.1, "suffix:m") var ledge_lock_box_height := 9.0
## Donde arranca la base de la caja respecto de los pies, en metros. En negativo la caja baja por
## debajo de los pies y alcanza los filos que quedan abajo.
@export_range(-15.0, 10.0, 0.05, "suffix:m") var ledge_lock_box_bottom := -3.0
## Rayos que barren la caja A LO ANCHO, paralelos y repartidos parejo de un costado al otro. Mas
## rayos = bordes angostos mas faciles de enganchar, y mas consultas de fisica por frame. Impares
## dejan un rayo justo en el centro. A lo alto la barre `ledge_probe_samples`.
@export_range(1, 41, 2) var ledge_scan_rays := 9
## Tamano en metros del circulo billboard sobre el punto de agarre seleccionado.
@export_range(0.1, 2.0, 0.05) var ledge_marker_size := 0.75
## Brillo del aro; valores sobre 1 empujan el bloom sin usar una luz real.
@export_range(0.0, 8.0, 0.1) var ledge_marker_brightness := 2.4
## Separacion del circulo respecto de la pared para evitar z-fighting sin verlo a traves del mundo.
@export_range(0.01, 0.5, 0.01) var ledge_marker_outward_offset := 0.12
## Cuanto se agranda el circulo cuando lo que marca es un INTERACTUABLE y no un filo. El circulo es
## el mismo para los dos —es "el brazo llega hasta aca"—, y el tamaño es lo que los distingue: un
## objeto es una cosa concreta a la que le apuntas, un filo es una linea larga.
@export_range(0.5, 5.0, 0.1) var ledge_marker_interactable_scale := 2.0
## Cuanto brilla el circulo de un INTERACTUABLE mientras el antebrazo todavia vuelve al hombro,
## como fraccion del brillo normal (multiplica brillo y opacidad del aro). El brazo no se vuelve a
## estirar hasta que encaja, asi que el circulo apagado dice "todavia no"; al encajar vuelve entero.
## 1 = sin cambio.
@export_range(0.0, 1.0, 0.05) var ledge_marker_returning_dim := 0.3
## Cuanto tiene que moverse el filo detectado para que el agarre lo siga, en metros. Mientras el
## barrido encuentre un punto a menos de esto del que ya estaba marcado, el marcado se queda quieto:
## los rayos tiemblan de a centimetros al moverte y el circulo no tiene por que temblar con ellos.
## En 0 sigue cada frame, como antes.
@export_range(0.0, 3.0, 0.05, "suffix:m") var ledge_lock_hold_distance := 0.5
## Segundos que el ultimo filo marcado sigue lockeado cuando el barrido deja de encontrar
## candidatos. Sin esto el circulo desaparece apenas el filo se sale un instante del volumen. Si
## aparece otro filo antes, manda ese. En 0 se suelta en el acto.
@export_range(0.0, 5.0, 0.05, "suffix:s") var ledge_lock_grace_duration := 1.5
## Dibuja la caja del lock-on mientras jugas, en fucsia. Es lo que decide que filo y que
## interactuable se marcan, asi que sirve para tunear `ledge_lock_box_*` viendola en vez de a ciegas.
##
## Es una ayuda de tuning, no algo que el jugador tenga que ver.
@export var debug_lock_box := false
## Dibuja TODOS los rayos que tiran los volumenes del lock-on, tal cual salen este frame: la caja
## (fucsia), la semiesfera de pared (azul) y la caja del tap (naranja). Cada rayo llega hasta donde
## golpeo, en color pleno; los que no golpean nada se ven apagados hasta su punta. Los tres se barren
## siempre, este mandando el que sea, asi que tambien se ve el volumen que hoy no mide.
##
## Incluye los rayos de apoyo de cada candidato (el del tope, la pared de cuelgue, la linea de
## vista, la caminata del alcance). Es una ayuda de tuning y cuesta rayos de mas: apagalo al jugar.
@export var debug_scan_rays := false

@export_group("Ledges: lock-on en pared")
## Cuanto RINDE DE MAS el brazo mientras el muro te empuja: impulsando por una WallImpulseSurface, o
## deslizando con el sprint puesto (ver PlayerWallSlide.is_boosted). Se le suma a TRES cosas a la vez:
## el alcance del volumen de pared, la velocidad de la cuerda y su aceleracion.
##
## Es un solo knob y no tres porque las tres cuentan lo mismo: viniendo lanzado tenes menos tiempo
## para elegir y menos todavia para que la cuerda llegue, asi que el brazo tiene que estirarse y
## salir mas rapido en la misma proporcion. Si alguna vez hace falta separarlas, se separan.
##
## Con el volumen de debug prendido (`debug_wall_lock_dome`) la semiesfera se pinta VERDE mientras
## el bono esta activo, asi se ve cuando entra sin tener que adivinarlo.
@export_range(0.0, 200.0, 5.0, "suffix:%") var wall_boost_bonus_percent := 50.0
## Alcance 3D del volumen que busca filos MIENTRAS DESLIZAS una pared. Es propio: pegado al muro el
## brazo alcanza distinto que corriendo por el piso, y atarlos hacia que tunear uno rompiera el otro.
@export_range(0.5, 12.0, 0.1) var wall_ledge_lock_max_range := 4.0
## Apertura del volumen de pared respecto de la mira, en grados desde el centro. A diferencia de un
## cono esto PASA DE 90: en 90 es una semiesfera exacta (todo lo que tengas por delante del
## plano de la mira), y hasta 180 es la esfera entera. Deslizando el rumbo cambia rapido y hace
## falta poder enganchar cosas muy abiertas respecto de donde apuntas.
@export_range(1.0, 180.0, 1.0) var wall_ledge_lock_half_angle := 90.0
## Lo mismo pero a lo alto: cuanto se abre el volumen por encima y por debajo de la mira. Tambien
## pasa de 90, asi que puede llegar hasta lo que tenes justo arriba o justo abajo y mas atras.
## Junto con la apertura horizontal en 90 las dos dan la semiesfera de adelante.
@export_range(1.0, 180.0, 1.0) var wall_ledge_lock_vertical_half_angle := 90.0
## Cuanto pesa la ALTURA al elegir entre dos filos que entran los dos en el volumen. El ganador es
## el mas alineado con tu rumbo, y esto multiplica lo que un candidato se aparta hacia arriba o hacia
## abajo antes de medir: en 1 pesa igual que apartarse a los costados, y subiendolo el que tenes
## justo encima pierde contra el que tenes en diagonal al frente. No cambia QUE filos entran —eso lo
## deciden las aperturas—, solo cual gana.
@export_range(0.1, 6.0, 0.1) var wall_ledge_lock_vertical_bias := 1.0
## Cuanto CORRE el agarre a lo largo del filo, hacia donde vas, mientras deslizas una pared. En 0% se
## agarra donde lo dejo el barrido, que pegado a un muro es siempre el filo de justo encima tuyo; en
## 100% se va al punto mas lejano de ese mismo borde que el brazo todavia alcance.
##
## Es un paseo por el filo y no una eleccion entre candidatos: pegado a la pared los rayos del
## barrido no pueden encontrar nada lejano (todos entran al muro a un metro tuyo o corren paralelos
## sin tocarlo), asi que el alcance se camina con el mismo sondeo del shimmy. Por eso sigue la
## geometria real, dobla esquinas y se planta donde el borde se termina.
@export_range(0.0, 100.0, 5.0, "suffix:%") var wall_ledge_lock_reach_bias := 0.0

## Lo que multiplica al alcance de pared y a la cuerda cuando el muro esta rindiendo de mas. 1.0
## cuando no. Vive aca y no en cada llamador para que las tres cuentas salgan del MISMO numero.
func wall_boost_scale(boosted: bool) -> float:
	if not boosted:
		return 1.0
	return 1.0 + maxf(0.0, wall_boost_bonus_percent) * 0.01

## Rayos a lo ANCHO del volumen de pared. Ojo que lo que encuentra filos no es la apertura sino la
## DENSIDAD: estos rayos se reparten sobre toda la apertura, asi que al abrirla hay que subirlos o
## los filos angostos se cuelan entre dos rayos y abrir el volumen termina detectando menos.
@export_range(3, 41, 2) var wall_ledge_scan_rays := 17
## Rayos a lo ALTO del volumen de pared, repartidos sobre la apertura vertical. Existen porque el
## abanico de pared barre en los dos ejes; la caja normal cubre la altura de otra forma (muestrea
## varias alturas de origen, ver `ledge_probe_samples`).
##
## El costo es el producto: ancho x alto consultas de fisica por frame.
@export_range(1, 15, 2) var wall_ledge_scan_rings := 5
## Dibuja la semiesfera del lock-on de pared mientras jugas, en azul. Solo aparece deslizando, que
## es cuando ese volumen manda; la caja normal tiene su propio interruptor (`debug_lock_box`).
##
## Es una ayuda de tuning, no algo que el jugador tenga que ver.
@export var debug_wall_lock_dome := false

@export_group("Ledges: que cuenta como borde")
## Altura minima del filo respecto de los pies del jugador, DESLIZANDO una pared. En NEGATIVO la
## banda baja por debajo de los pies y se pueden agarrar los filos que quedan abajo. Fuera de la
## pared no cuenta: ahi la altura la decide la caja del lock-on (`ledge_lock_box_bottom` y
## `ledge_lock_box_height`).
@export_range(-6.0, 4.0, 0.05) var ledge_probe_min_height := 0.9
## Altura maxima del filo sobre los pies, deslizando una pared. Un muro mas alto que esto no es un
## borde agarrable: es pared, y le toca al wall slide. Fuera de la pared manda el techo de la caja.
@export_range(0.2, 6.0, 0.05) var ledge_probe_max_height := 2.4
## Alturas distintas que se prueban de la base al techo de la caja del lock-on. Un solo rayo solo
## encuentra las paredes que existen a ESA altura; mas muestras encuentran mas filos y cuestan mas.
## Lo que importa es la SEPARACION entre muestras: al agrandar la caja hacia arriba hay que subir
## esto o los filos finos se cuelan entre dos rayos.
@export_range(1, 16, 1) var ledge_probe_samples := 5
## Cuanto se mete el rayo del filo adentro de la pared para buscar el tope. Demasiado poco roza la
## arista y falla; demasiado se pasa al otro lado de una repisa fina.
@export_range(0.02, 1.0, 0.01) var ledge_lip_depth := 0.25
## Margen extra por encima de la banda desde donde arranca el rayo del filo.
@export_range(0.05, 2.0, 0.05) var ledge_lip_probe_margin := 0.5
## Cuan plano tiene que ser el tope (componente Y de su normal, 1 = horizontal perfecto). Sube esto
## para que las rampas y los techos inclinados dejen de contar como cornisa.
@export_range(0.0, 1.0, 0.01) var ledge_top_min_flatness := 0.7
## Cuanto se aleja de la pared el origen de los rayos que la re-buscan desde afuera (shimmy y
## chequeo de cara colgante).
@export_range(0.1, 2.0, 0.05) var ledge_probe_back_distance := 0.6
## Radio de la esfera que verifica que la pose colgada este libre. El agarre mueve el cuerpo a mano
## y no colisiona: sin este chequeo el jugador se mete dentro de la geometria.
@export_range(0.05, 1.0, 0.05) var ledge_clearance_radius := 0.35
## Alto del lugar libre que tiene que haber ENCIMA del filo para que cuente como borde, en metros.
## Si algo (un objeto apoyado en el borde, una viga, un techo bajo) se mete en ese alto, no es filo.
## Es lugar para las manos, no para pararse: un filo bajo un techo sigue sirviendo para colgarse.
## En 0 no se chequea.
@export_range(0.0, 3.0, 0.05) var ledge_headroom_height := 0.5
## Cuanto se mete hacia ADENTRO del filo ese lugar libre, en metros. Mas grande descarta tambien lo
## que esta apoyado mas atras del borde; mas chico solo lo que lo tapa justo encima.
@export_range(0.05, 2.0, 0.05) var ledge_headroom_depth := 0.3

@export_group("Ledges: cuelgue y recorrido")
## Metros por debajo del filo donde queda el cuerpo al colgarse.
@export_range(0.1, 3.0, 0.05) var ledge_hang_drop := 1.1
## Separacion hacia afuera de la pared para que la capsula no quede metida en la geometria.
@export_range(0.0, 2.0, 0.05) var ledge_hang_wall_clearance := 0.45
## Cuanto puede asomar el filo POR ENCIMA de tus pies y todavia contar como "a tu altura", en
## metros. Hasta ahi agarrarlo es la CORREA (cuerda floja, te seguis moviendo); mas arriba que eso
## hay que subir de verdad y vuelve a ser el impulso de siempre. En 0 solo cuentan los filos
## estrictamente por debajo.
@export_range(0.0, 4.0, 0.05) var ledge_hop_max_rise := 1.0
## Rapidez del COLUMPIO llegando lento (ver Ledge Grab > Columpio desde el wall slide). Es el PISO:
## por debajo del filo la cuerda te sostiene a esta rapidez y el arco no se muere a mitad de vuelta.
@export_range(0.5, 60.0, 0.5) var ledge_swing_speed_min := 8.0
## Rapidez del columpio llegando a tope. Llegar corriendo te da la vuelta larga.
@export_range(0.5, 60.0, 0.5) var ledge_swing_speed_max := 22.0
## Con qué rapidez de entrada el columpio ya cuenta como CORRIENDO y sale al máximo, en metros por
## segundo. Por debajo se interpola hacia el mínimo: eso es llegar deslizándose.
@export_range(1.0, 60.0, 0.5) var ledge_swing_speed_threshold := 14.0
## Angulo del salto del columpio, en grados DESDE LA CARA de la pared: 90 sale perpendicular, para
## atras y nada mas; por debajo reparte la salida entre alejarse del muro y seguir el rumbo que
## llevabas, asi que sale mas rasante y el arco queda mas volcado hacia donde ibas.
##
## Es fijo a proposito: la rapidez del arco decide con cuanta FUERZA salis, nunca hacia donde. Si
## dependiera de la velocidad, el mismo salto daria un angulo distinto cada vez.
@export_range(0.0, 90.0, 1.0) var ledge_swing_jump_angle := 60.0
## Cuanto le FALTA a la camara para quedar exactamente atras tuyo al SOLTARTE de la cuerda, en
## grados. En 0 queda justo en el lado opuesto al rumbo con el que salis, que es lo que muestra el
## vuelo alejandose; abriendola lo ves mas de costado.
##
## Es lo UNICO que la camara hace por el columpio, y pasa una sola vez. Mientras colgas no encuadra
## nada: el arco da vueltas y cualquier encuadre que lo persiga gira con el. La direccion recien
## existe al soltarse. Se planta hacia el lado que la camara ya tenia cerca, asi que nunca cruza de
## largo para mostrar lo mismo espejado.
@export_range(0.0, 90.0, 1.0) var ledge_swing_exit_camera_offset := 0.0
## En cuantos segundos la camara llega a ese encuadre al soltarte. El giro se reparte parejo en ese
## tiempo, asi que esto es lo unico que separa un acompañamiento de un corte: en 0 se planta de una y
## se lee como un tirón, y valores cortos siguen leyendose como un salto porque el vuelo dura mucho
## mas que el giro. Alto = la camara viaja con vos mientras salis.
@export_range(0.0, 3.0, 0.05) var ledge_swing_exit_camera_seconds := 0.6
## Con cuanta fuerza sale el salto del columpio, en porcentaje. Escala la trayectoria ENTERA —el
## empuje del wall jump y la velocidad que traias del arco por igual— asi que baja la potencia sin
## torcer el angulo: a 100 sale con todo, a 50 el mismo arco pero la mitad de lejos.
@export_range(0.0, 150.0, 1.0) var ledge_swing_jump_power_percent := 75.0
## Cuanto te quedas CLAVADO contra el muro al saltar del columpio, en segundos. Es la pausa que deja
## leer el despegue antes de salir disparado: la cuerda ya se tenso, pero todavia no te llevo. En
## cero el salto sale instantaneo y se pierde el golpe de lectura.
@export_range(0.0, 2.0, 0.01) var ledge_swing_jump_pause := 1.0
## Cuanto tenes que PASARTE del filo, en metros horizontales, para que la cuerda se suelte sola. Se
## mide recien cuando ya estas mas alto que el filo: cruzar su vertical por abajo es el fondo del
## arco y no cuenta. En cero se suelta apenas cruzas, que corta la vuelta demasiado temprano.
@export_range(0.0, 4.0, 0.05) var ledge_swing_release_margin := 0.5
## Techo de la rapidez de salida del salto, en metros por segundo. El arco puede juntar mucho mas de
## lo que conviene soltar: esto lo recorta al salir sin tocar el vuelo mientras seguis colgado.
@export_range(1.0, 80.0, 0.5) var ledge_swing_exit_speed_max := 30.0
## Cuanto puede DOBLAR el filo de un paso del shimmy al siguiente. Mas grados = las esquinas se
## siguen solas; menos = una esquina corta el recorrido como si fuera un extremo.
@export_range(0.0, 89.0, 1.0) var ledge_shimmy_max_turn_degrees := 60.0
## Cuanto puede SUBIR o BAJAR el filo de un paso al siguiente. Es lo que deja recorrer una cornisa
## escalonada sin soltarse.
@export_range(0.01, 1.0, 0.01) var ledge_shimmy_height_tolerance := 0.35
## Porcentaje de la potencia maxima de wall jump usado al saltar desde el ledge sin trepar.
@export_range(0.0, 100.0, 1.0) var ledge_wall_jump_power_percent := 80.0

@export_group("Ledges: alcance de la cuerda")
## Rapidez a la que ARRANCA la cuerda hacia el filo, en metros por segundo. El agarre no es
## instantaneo: al apretar sale la cuerda y hasta que su punta NO toca el borde no pasa nada de lo
## que el filo dispara (ni cuelgue, ni columpio, ni empujon). Un filo lejano tarda mas que uno
## cercano, igual que el viaje del cuerpo.
@export_range(0.5, 120.0, 0.5) var ledge_reach_speed := 15.0
## Cuanto acelera la cuerda mientras vuela, en metros por segundo al cuadrado. 0 = rapidez constante.
@export_range(0.0, 200.0, 0.5) var ledge_reach_acceleration := 5.0
## Segundos que la caida queda suspendida al lanzar la cuerda ESTANDO EN EL AIRE. Es el instante de
## lectura mientras la cuerda vuela; al conectar se corta aunque le sobre tiempo. 0 = sin flote.
@export_range(0.0, 2.0, 0.01, "suffix:s") var ledge_reach_air_float_duration := 0.1
## Cuanta gravedad conservas durante ese flote. 0 = suspension total; 1 = caida normal.
@export_range(0.0, 1.0, 0.01) var ledge_reach_air_float_fall_scale := 0.3

@export_group("Carga de la cuerda")
## TODA cuerda del Brazo (filo, interactuable, columpio de wall slide, tap de empujon y golpe al
## enemigo; en el piso y en el aire) no vuela despacio: el brazo se queda CARGANDO en el muñon y
## despues sale disparado. La carga dura lo que hubiera tardado la cuerda normal (`ledge_reach_speed`
## / `ledge_reach_acceleration`, con los bonos de cada cuerda) menos lo que tarda el disparo, asi que
## el tiempo total no cambia: cambia lo que se ve. La carga no flota: el agarre no tiene flote y los
## taps conservan el suyo. Apagado = vuelve la cuerda que vuela.
@export var reach_charge_enabled := true
## Rapidez del disparo al terminar la carga, en m/s, constante. Alta = sale casi instantaneo; su
## tiempo de vuelo se descuenta de la carga.
@export_range(10.0, 400.0, 1.0, "suffix:m/s") var reach_charge_shot_speed := 150.0
## Reloj de la carga en el muñon: el aro del sweet spot que se contrae hasta coincidir justo cuando
## sale el disparo. Vacio = sin reloj.
@export var reach_charge_indicator_scene: PackedScene = preload("res://visual/sweet_spot_indicator.tscn")
## Tamaño del reloj respecto de el del arma.
@export_range(0.05, 3.0, 0.05) var reach_charge_indicator_scale := 0.6
## Color del reloj.
@export var reach_charge_indicator_color := Color(1.0, 0.3, 0.62)

@export_group("Ledges: trepada")
## Impulso unico hacia el cuelgue al conectar desde abajo, en m/s. No garantiza llegar.
@export_range(0.0, 60.0, 0.5) var ledge_pull_impulse: float = 12.0
## Velocidad al recoger la cuerda con el stick hacia la pared, en m/s.
@export_range(0.1, 20.0, 0.1) var ledge_rope_climb_speed: float = 3.0
## Velocidad al dar cuerda con el stick hacia atras, en m/s.
@export_range(0.1, 20.0, 0.1) var ledge_rope_descend_speed: float = 3.0
## Longitud maxima al bajar, en metros. Un agarre inicial mas lejano conserva su alcance.
@export_range(1.0, 40.0, 0.5) var ledge_rope_max_length: float = 12.0
## Aceleracion lateral del pendulo con B y contacto de pared, en m/s2.
@export_range(0.0, 80.0, 0.5) var ledge_pendulum_acceleration: float = 22.0
## Aceleracion lateral del balanceo que da el STICK SOLO mientras colgas de la cuerda, en m/s2. No
## pide boton ni pared: mover el analogo a los lados te mece, y nada mas.
##
## Va bien por debajo de `ledge_pendulum_acceleration` a proposito. El bombeo con B es la tecnica
## —pide muro, pide boton y te lleva lejos—; esto es solo poder acomodarte colgado. Subirlo hasta
## el del bombeo borra la diferencia entre las dos cosas.
@export_range(0.0, 40.0, 0.5) var ledge_rope_sway_acceleration: float = 7.0
## Amortiguacion del cuelgue por segundo. Mas alto apaga antes el balanceo.
@export_range(0.0, 10.0, 0.1) var ledge_rope_damping: float = 0.8
## Amortiguacion del cuelgue por segundo MIENTRAS BOMBEAS (B + muro). Mas bajo que
## `ledge_rope_damping` = el pendulo conserva la energia que le metes y va ganando arco.
@export_range(0.0, 10.0, 0.1) var ledge_pendulum_damping: float = 0.3
## Cuanto crece el bombeo con la rapidez del pendulo, por cada m/s. Solo cuando empujas EN el sentido
## en que ya te movés (como un columpio de plaza): el primer vaiven rinde lo de siempre y cada uno
## siguiente rinde mas. 0 = bombeo plano.
@export_range(0.0, 0.5, 0.005) var ledge_pendulum_speed_gain: float = 0.06
## Cuanto MAS grande sale el salto normal al saltar de la cuerda sin pared, en porcentaje sobre el 100 %
## del salto de piso (altura y avance), cuando el pendulo va a `ledge_rope_jump_full_bonus_speed`. Con
## el pendulo quieto sale el 100 %; entre medio se interpola. 0 = siempre el salto de piso.
@export_range(0.0, 100.0, 1.0, "suffix:%") var ledge_rope_jump_speed_bonus_percent: float = 33.0
## Rapidez del pendulo (m/s) a la que el salto de la cuerda llega a su bonus maximo.
@export_range(1.0, 60.0, 0.5, "suffix:m/s") var ledge_rope_jump_full_bonus_speed: float = 14.0
## Distancia de contacto de la capsula contra el muro, en metros; no es alcance de agarre.
@export_range(0.01, 0.2, 0.01) var ledge_wall_contact_distance: float = 0.08
## Distancia a la pose colgada para agarrar el filo y entrar en shimmy, en metros.
@export_range(0.05, 1.0, 0.01) var ledge_climb_capture_distance: float = 0.5
## Velocidad lateral al recorrer el filo agarrado, en m/s.
@export_range(0.1, 20.0, 0.1) var ledge_traverse_speed: float = 4.0
## Cadencia del clip de shimmy, en % del clip original, con el stick apenas inclinado (rapidez minima
## del recorrido). Interpola hasta el maximo segun la rapidez real / `ledge_traverse_speed`.
@export_range(0.0, 300.0, 1.0, "suffix:%") var ledge_shimmy_animation_speed_min_percent: float = 100.0
## Cadencia del clip de shimmy, en % del clip original, con el stick a fondo (`ledge_traverse_speed`).
@export_range(0.0, 300.0, 1.0, "suffix:%") var ledge_shimmy_animation_speed_max_percent: float = 100.0
## Cuanto se acerca el maniqui a la pared haciendo shimmy, en metros. Solo visual (la capsula sigue en
## la pose de agarre); el cuelgue quieto usa `ledge_hang_visual_wall_offset` del AnimationController.
@export_range(0.0, 1.0, 0.01, "suffix:m") var ledge_shimmy_visual_wall_offset: float = 0.3
## Columpio al filo desde el wall slide: la mano IZQUIERDA agarra la cuerda del Brazo (IK de dos huesos
## encima del clip, ver RopeGripHandIK). Apagado deja el clip tal cual.
@export var ledge_swing_hand_grip_enabled: bool = true
## A cuantos metros del muñon, sobre la cuerda hacia el filo, cierra la mano.
@export_range(0.0, 1.5, 0.01, "suffix:m") var ledge_swing_hand_grip_distance: float = 0.35
## Umbral de la componente del stick hacia la pared para recoger o dar cuerda.
@export_range(0.0, 1.0, 0.05) var ledge_climb_input_threshold := 0.35
## Metros hacia adentro de la plataforma donde aterriza la trepada.
@export_range(0.1, 3.0, 0.05) var ledge_climb_forward := 0.85
## Metros por encima del filo donde aterriza la trepada.
@export_range(0.0, 2.0, 0.05) var ledge_climb_up := 0.15
## Duracion de la trepada corta desde el cuelgue hasta arriba.
@export_range(0.05, 1.0, 0.01) var ledge_climb_duration := 0.22
## Sin lugar para subir, saltar hace el INTENTO: metros que el cuerpo se levanta antes de volver
## al cuelgue.
@export_range(0.0, 1.0, 0.01) var ledge_climb_blocked_rise := 0.25
## Duracion del intento completo, subida y vuelta al cuelgue.
@export_range(0.05, 1.0, 0.01) var ledge_climb_blocked_duration := 0.3
## Doble tap cuando la trepada no entra: si el segundo salto llega dentro de esta ventana desde el
## primero (el del intento), suelta el filo y te impulsa RECTO hacia arriba.
@export_range(0.05, 1.0, 0.01, "suffix:s") var ledge_blocked_boost_window := 0.35
## Altura del impulso recto del doble tap, en metros sobre donde soltaste. 0 = apagado.
@export_range(0.0, 10.0, 0.05, "suffix:m") var ledge_blocked_boost_height := 3.0

@export_group("Ledges: correa (cuerda floja)")
## Agarrarte a un filo a tu altura o mas abajo es la CORREA: la cuerda no te acerca, queda floja y
## vos seguis caminando y saltando. Frena en `ledge_rope_max_length`; si se tensa en el aire quedas
## colgado como siempre, y colgado, pasar por encima del filo o pisar suelo la vuelve a aflojar.
## Soltar L1 la corta.
##
## Cuanto por DEBAJO del filo tiene que estar el cuerpo, en metros, para que la correa tensa en el aire
## te cuelgue. Mas arriba que eso la cuerda solo te frena y seguis con tu control. Es el margen que
## evita que la cuerda rebote entre colgar y aflojarse a la altura del filo.
@export_range(0.0, 10.0, 0.05, "suffix:m") var leash_hang_min_drop := 1.5
## Cuanto serpentea la cuerda floja hacia los costados, en metros, con la correa del todo floja. Se
## achica a medida que se tensa: tirante es una recta.
@export_range(0.0, 3.0, 0.05, "suffix:m") var leash_wave_amplitude := 0.35
## Cuantas ondas entran a lo largo de la cuerda floja.
@export_range(0.0, 10.0, 0.1) var leash_wave_frequency := 2.0
## Velocidad con la que corren las ondas por la cuerda.
@export_range(0.0, 30.0, 0.1) var leash_wave_speed := 6.0
## Cuanto cuelga hacia abajo el medio de la cuerda floja, en metros, del todo floja.
@export_range(0.0, 5.0, 0.05, "suffix:m") var leash_sag := 0.6
## Puntos con los que se dibuja la cuerda floja. Mas = ondas mas suaves.
@export_range(3, 48, 1) var leash_segments := 16

@export_group("Tap de empujon (caja naranja)")
## Un TAP de L1 (soltar antes de `tap_push_max_press`) no cuelga: la cuerda vuela al punto de
## superficie MAS LEJANO dentro del volumen naranja y al llegar te tira hacia el, con el mismo jalon
## balistico del filo por debajo. Combate e interactuables mandan antes: el tap a ellos no cambia.
@export var tap_push_enabled := true
## Segundos maximos entre apretar y soltar L1 para que cuente como tap. Mas que esto es mantener, y
## manda el agarre de siempre. Una cuerda que llega al filo antes de este tiempo espera a saber si
## era tap o mantener antes de agarrar.
@export_range(0.05, 0.5, 0.01, "suffix:s") var tap_push_max_press := 0.15
## El volumen naranja es una PIRAMIDE TRUNCADA plantada en los pies y girada con el frente del cuerpo,
## igual que la fucsia: una cara chica pegada al jugador (`tap_push_near_*`) que se abre hasta una cara
## grande al fondo (`tap_push_far_*`). En el medio, ancho, alto y base se interpolan en linea recta.
## Largo del volumen hacia adelante desde los pies (distancia entre las dos caras).
@export_range(0.5, 30.0, 0.1, "suffix:m") var tap_push_box_length := 8.0
## Ancho de la cara CERCANA (la de los pies), en metros, centrado en el jugador.
@export_range(0.0, 30.0, 0.1, "suffix:m") var tap_push_near_width := 3.0
## Alto de la cara cercana, contado desde su base (`tap_push_near_bottom`).
@export_range(0.0, 30.0, 0.1, "suffix:m") var tap_push_near_height := 3.0
## Base de la cara cercana respecto de los pies. Negativa = baja por debajo de ellos (solo cuenta en
## el aire: en el piso manda `tap_push_ground_min_rise`).
@export_range(-15.0, 10.0, 0.05, "suffix:m") var tap_push_near_bottom := -1.0
## Ancho de la cara LEJANA (la del fondo), en metros, centrado en la linea del jugador.
@export_range(0.5, 30.0, 0.1, "suffix:m") var tap_push_far_width := 6.0
## Alto de la cara lejana, contado desde su base (`tap_push_far_bottom`).
@export_range(0.5, 30.0, 0.1, "suffix:m") var tap_push_far_height := 9.05
## Base de la cara lejana respecto de los pies. Negativa = baja por debajo de ellos.
@export_range(-15.0, 10.0, 0.05, "suffix:m") var tap_push_far_bottom := -3.05
## Rayos a lo ancho de la caja. Cada uno baja de arriba hacia abajo buscando superficie.
@export_range(2, 32, 1) var tap_push_scan_lanes := 9
## Filas de rayos a lo largo de la caja. Se recorren del fondo hacia vos: gana la primera con
## superficie, o sea la mas lejana. Mas filas = el punto lejano se encuentra con mas precision.
@export_range(2, 64, 1) var tap_push_scan_rows := 16
## Pisos de rayos a lo ALTO para encontrar PAREDES. Cada rayo cruza el volumen a lo largo, de la cara
## cercana a la lejana (un rayo vertical nunca toca la cara de un muro). Mas = paredes bajas o
## angostas se encuentran mejor.
@export_range(2, 32, 1) var tap_push_scan_levels := 6
## En el PISO solo valen superficies por encima de tus pies al menos esto, en metros: parado, el tap
## es para subir. En el aire vale cualquier altura dentro de la caja.
@export_range(0.0, 5.0, 0.05, "suffix:m") var tap_push_ground_min_rise := 0.3
## Con cuantos grados hacia arriba sale el jalon. Fijo: la distancia cambia la fuerza, no el angulo.
@export_range(1.0, 89.0, 1.0) var tap_push_angle := 30.0
## Cuanto se pasa el jalon del tiro que caeria justo en el punto, en porcentaje. 100 = cae en el
## punto (sin contar la viada que traias, que se suma encima).
@export_range(25.0, 250.0, 1.0, "suffix:%") var tap_push_overshoot_percent := 100.0
## Techo de la rapidez del jalon, en m/s. Recorta la fuerza del brazo antes de sumarla.
@export_range(1.0, 60.0, 0.5) var tap_push_max_speed := 30.0
## Cuanto de la velocidad VERTICAL que traias se descarta al salir el jalon, en porcentaje. Cayendo
## rapido, la caida se comia el empujon y seguias bajando: 0 = la conserva entera, 100 = la borra.
@export_range(0.0, 100.0, 1.0, "suffix:%") var tap_push_vertical_ignore_percent := 50.0
## Rapidez de la cuerda del tap respecto de la del filo (`ledge_reach_speed` y
## `ledge_reach_acceleration`), en porcentaje. 150 = 50 % mas rapida.
@export_range(10.0, 500.0, 1.0, "suffix:%") var tap_push_reach_speed_percent := 150.0
## Dibuja la caja naranja mientras jugas, y una cruz en el punto al que iria el tap ahora.
@export var debug_tap_push_box := true

@export_group("VFX")
## Efecto que vive permanentemente sobre el hombro izquierdo Y que aparece en cada impacto del
## brazo (una sola escena para los dos usos). Cambialo por cualquier escena de VFX; si el nodo
## raiz expone `one_shot`/`play()` (como los packs Binbun) se maneja el loop/one-shot solo. Si
## es null, no se instancia nada.
@export var vfx_scene: PackedScene
## Hueso del esqueleto UAL donde cuelga el aura permanente. `clavicle_l` = hombro izquierdo.
@export var vfx_aura_bone: StringName = &"clavicle_l"
## Offset local (m) del aura respecto al hueso. +Y la sube "justo arriba del hombro".
@export var vfx_aura_offset := Vector3(0.0, 0.2, 0.0)
## Escala del aura permanente. El efecto de fabrica es grande (~1.5 m); bajalo para que quepa en
## el hombro. A tunear mirando el juego.
@export var vfx_aura_scale := 0.15
## Escala del VFX one-shot que aparece en el punto de impacto. A tunear mirando el juego.
@export var vfx_impact_scale := 0.25
## Si esta activo, pinta el VFX (aura e impacto) con los colores de abajo. Solo funciona en
## efectos que expongan primary_color/secondary_color/emission (los packs Binbun lo hacen). En
## false, el efecto conserva el color con el que viene.
@export var vfx_tint := false
## Color primario (nucleo) del efecto cuando vfx_tint esta activo.
@export var vfx_primary_color := Color(1.0, 0.8, 0.2)
## Color secundario (bordes/humo) del efecto cuando vfx_tint esta activo.
@export var vfx_secondary_color := Color(1.0, 0.4, 0.1)
## Intensidad de emision (glow). Mas alto = mas brillante. Solo si vfx_tint esta activo.
@export var vfx_emission := 4.0

@export_group("Aviso de interactuable listo")
# El objeto fucsia ya se enciende por cercania, pero eso es un GRADIENTE: no dice en que momento
# empieza a responder. Esto es el ESCALON — sale UNA VEZ, en el instante en que el brazo marca el
# objeto. Sale de las DOS puntas del gesto (el hombro del jugador y el objeto) para que se lea de
# donde a donde va. Los dos los dispara PlayerArm; el interactuable no sabe nada de esto.
## Aviso de "este objeto se puede usar AHORA".
@export var ready_vfx_enabled := true
## El estallido. Pensado para `visual/vfx_sweetspot_activate.tscn` — los aros que se expanden — pero
## acepta cualquier escena con el contrato VfxInjector (one_shot/play()/finished). Su paleta se
## REEMPLAZA entera al salir (spawn_impact_recolored), asi que la escena puede ser de otro color.
@export var ready_vfx_scene: PackedScene
## Escala del estallido sobre el OBJETO. Ojo: los aros de esta escena son lineas finas y por debajo
## de ~1.0 caen debajo del pixel y queda una mancha (ver obsidian/Gameplay/VFX > VfxSweetSpotActivate).
@export_range(0.5, 4.0, 0.05) var ready_vfx_scale := 1.2
## Escala del estallido en el HOMBRO. Mas chico que el del objeto a proposito: sale encima de la
## camara y tapa mas. 0 = que solo se anuncie el objeto.
@export_range(0.0, 4.0, 0.05) var ready_vfx_arm_scale := 1.0
## Color del estallido del HOMBRO (el del objeto sale del fucsia del proyecto,
## World.COLOR_ARM_INTERACT).
@export var ready_vfx_arm_color := Color(0.62, 0.25, 0.95)
## Brillo de los dos. El default de la escena es 1.6; subirlo empuja el bloom.
@export var ready_vfx_brightness := 1.6
## Segundos minimos entre dos avisos. Es aparte del guard por objeto (el mismo interactuable no se
## re-anuncia mientras siga marcado, dure lo que dure): esto corta el parpadeo cuando hay VARIOS
## objetos juntos y el marcado va saltando de uno a otro mientras caminas.
@export var ready_vfx_cooldown := 1.0

@export_group("VFX de impacto")
## Zarpazo del golpe conectado (visual/vfx_arm_impact.tscn): el MISMO tajo de la Espada, en X y en
## morado/azul. Reemplaza a `vfx_scene` en el impacto —el aura del hombro sigue usando `vfx_scene`—
## porque el impacto quiere decir GOLPE y el aura quiere decir PODER. Si es null, el impacto vuelve
## a caer en `vfx_scene`, que es como estuvo hasta ahora.
@export var hit_vfx_scene: PackedScene
## Escala del zarpazo. Se aplica sobre el tamano propio del efecto.
@export var hit_vfx_scale := 1.0
## Cuanto se mete el zarpazo HACIA ADENTRO del cuerpo golpeado, 0 = en el contacto, 1 = en el centro
## de la caja visible. Igual que en la Espada: en el contacto pelado el tajo se lee pegado al borde
## de la silueta en vez de atravesarla.
@export_range(0.0, 1.0) var hit_vfx_inset := 0.45

@export_group("VFX de cuerda de agarre")
## Cinta fucsia que une al jugador con el interactuable mientras esta agarrado. Es solo feedback:
## no abre colision, no decide el recorrido y se apaga al soltar o recibir stun.
@export var grab_tether_enabled := true
## Ancho maximo de la cinta en metros. El shader la afina hacia las dos anclas; bajar este valor es
## lo unico que reduce su overdraw de verdad.
@export_range(0.02, 1.0, 0.01) var grab_tether_width := 0.16
## Cantidad de tramos de la cinta. Es una linea recta por defecto, asi que pocos tramos bastan y
## mantienen el coste bajo incluso mientras gira alrededor de un tubo o prisma.
@export_range(2, 32, 1) var grab_tether_segments := 8
## Metros por encima de los pies donde la cinta llega al jugador. 1.0 la hace entrar al torso en
## lugar de clavarse en el suelo.
@export var grab_tether_player_offset_y := 1.0
## Brillo de la cinta. Valores por encima de 1 entran en el bloom del proyecto.
@export_range(0.0, 8.0, 0.1) var grab_tether_brightness := 2.0
## Linea brillante del centro de la cuerda (visual/vfx_arm_rope.gdshader).
@export var grab_tether_core_color := Color(1.0, 0.0, 0.45)
## Trenza fina que envuelve la linea, la que se trama con dither hacia las puntas.
@export var grab_tether_braid_color := Color(1.0, 0.02, 0.06)

@export_group("Estallido de salida y vuelta")
## Estallido que sale del muñon cuando la cuerda arranca y cuando el antebrazo encaja de vuelta
## (VfxBrazoBurst, visual/vfx_brazo_salida.tscn). Vacio = la vuelta cae al estallido del wall
## bounce, como estuvo hasta ahora, y la salida no tiene efecto.
@export var burst_vfx_scene: PackedScene
## Nucleo caliente del estallido.
@export var burst_core_color := Color(1.0, 0.3, 0.62)
## Borde de las lenguas y chispas: el fucsia del Brazo.
@export var burst_edge_color := Color(0.9333, 0.0, 0.3529)
## Tamaño del estallido al salir la cuerda. A 1 las lenguas llegan a ~1.5 m del muñon.
@export_range(0.05, 3.0, 0.01) var reach_burst_scale := 0.5
## Brillo del estallido al salir la cuerda. Por encima de 1 entra en el bloom.
@export_range(0.0, 10.0, 0.1) var reach_burst_brightness := 1.0
## Speedlines del disparo: un cono de lineas que nace en el puño y se abre hacia atras, estirado a lo
## largo de la cuerda (VfxBrazoSpeedlines, visual/vfx_brazo_speedlines.tscn). Reemplaza al estallido
## de SALIDA; la vuelta sigue con `burst_vfx_scene`. Vacio = sale el estallido, como antes.
@export var reach_speedlines_vfx_scene: PackedScene
## Brillo de las speedlines. Por encima de 1 entra en el bloom.
@export_range(0.0, 10.0, 0.1) var reach_speedlines_brightness := 1.0
## Ancho del cono, sin tocar el largo (que lo pone la cuerda). 1 = el de Blender.
@export_range(0.1, 3.0, 0.01) var reach_speedlines_width := 1.0
## Velocidad de la cola despues de que el puño llega: 1 = la de Blender (~0.35 s), 2 = el doble.
@export_range(0.1, 5.0, 0.05) var reach_speedlines_tail_speed := 1.0
## Estrella que sale donde el puño se agarra: un filo, un punto de agarre o un tubo (VfxBrazoBurst,
## visual/vfx_brazo_agarre.tscn). Usa los colores del estallido. Vacio = el filo cae al zarpazo
## (`hit_vfx_scene`), como estuvo hasta ahora, y los objetos no tienen efecto.
@export var grab_star_vfx_scene: PackedScene
## Tamaño de la estrella del agarre.
@export_range(0.05, 4.0, 0.01) var grab_star_scale := 1.6
## Brillo de la estrella del agarre. Por encima de 1 entra en el bloom.
@export_range(0.0, 10.0, 0.1) var grab_star_brightness := 3.0

@export_group("Vuelta del antebrazo")
## Cuanto mas rapido que la cuerda de ida vuelve el antebrazo al muñon. Multiplica
## `ledge_reach_speed` y `ledge_reach_acceleration`: 1.33 = un 33% mas rapido.
@export_range(0.1, 5.0, 0.01) var retract_speed_scale := 1.33
## Amplitud del latigazo en metros con la cuerda entera. Se achica con lo que queda por recoger,
## asi la cinta se endereza de golpe al encajar.
@export_range(0.0, 2.0, 0.01) var retract_wave_amplitude := 0.35
## Ondas a lo largo de la cinta. Mas alto = serpentea mas apretado.
@export_range(0.0, 12.0, 0.1) var retract_wave_frequency := 3.5
## Velocidad de la onda, rad/s. Alta es lo que la hace DURA: un tiron, no un vaiven.
@export_range(0.0, 120.0, 0.5) var retract_wave_speed := 45.0
## Tramos de la cinta durante la vuelta. La onda necesita mas que la cuerda recta.
@export_range(4, 64, 1) var retract_segments := 24
## Tamaño del estallido al encajar (el mismo del wall bounce, en fucsia).
@export_range(0.1, 5.0, 0.05) var retract_snap_vfx_scale := 0.6
## Brillo del estallido al encajar. Por encima de 1 entra en el bloom.
@export_range(0.0, 60.0, 0.1) var retract_snap_vfx_brightness := 3.0

@export_group("Tubo negro: 4 salidas (debug F3)")
## Prueba de salidas del tubo negro (ArmSpinBar), se prende desde el menu F3. Prendido, el tubo SOLO
## te larga en cuatro direcciones del plano del giro —adelante, arriba, atras, abajo— en vez de sus
## dos salidas elevadas (`exit_assist_degrees`), y mientras giras una flecha grande muestra la salida
## que te tocaria si soltaras en ese instante. "Adelante" es hacia donde te balanceabas al engancharte.
@export var spin_bar_four_exits := false
## Cuanto de la vuelta le toca a cada salida, en grados de la direccion en que vas girando. Las cuatro
## se reparten la vuelta entera: la frontera con cada vecina cae en proporcion a los dos anchos, asi
## que agrandar una le quita a sus vecinas. En 90 las cuatro, cuartos iguales; en 0 esa salida no
## existe.
@export_range(0.0, 180.0, 5.0, "suffix:°") var spin_bar_exit_forward_degrees := 90.0
@export_range(0.0, 180.0, 5.0, "suffix:°") var spin_bar_exit_up_degrees := 90.0
@export_range(0.0, 180.0, 5.0, "suffix:°") var spin_bar_exit_back_degrees := 90.0
@export_range(0.0, 180.0, 5.0, "suffix:°") var spin_bar_exit_down_degrees := 90.0

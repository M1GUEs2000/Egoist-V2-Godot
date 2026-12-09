class_name CameraTuning extends Resource
## Tuning de CameraRig: encuadre isometrico + rotacion horizontal por stick.
## Instancia editable: data/camera_tuning.tres.

@export_group("Encuadre")
## Inclinación manual persistente y colisión de suelo en la cámara.
@export var manual_orbit := false
## Inclinación inicial de la órbita manual, o fija en el encuadre isométrico.
@export_range(-89.0, 89.0, 0.5) var pitch := 30.0
## Yaw inicial de la camara (el offset del stick se suma encima; ya no hay recentrado).
@export_range(-180.0, 180.0, 0.5) var center_yaw := 45.0
## Distancia de la camara al target.
@export_range(1.0, 60.0, 0.5) var distance := 18.0
## Altura (m) sobre el origen del jugador a la que apunta la camara (pecho/cuello; 0 = pies).
@export_range(0.0, 3.0, 0.05) var target_height := 1.5
## Suavizado del follow (posicion). Mas alto = alcanza al target mas rapido.
@export_range(0.1, 20.0, 0.1) var damping := 5.0
## Metros que la camara se mantiene siempre por encima de un Terrain3D (con o sin orbita manual).
## Tambien es el radio alrededor de la camara en el que se mide la ladera, para que una pendiente
## empinada no se cuele por el near plane.
@export_range(0.0, 5.0, 0.05) var terrain_clearance := 0.5

@export_group("Sprint FOV")
## Apertura al cobrar sprint: más seca que la transición anterior de 0.3 s, pero no instantánea.
@export_range(0.01, 2.0, 0.01) var sprint_fov_impact_seconds := 0.16
## Regreso normal cuando termina el boost.
@export_range(0.01, 2.0, 0.01) var sprint_fov_release_seconds := 0.22
## Al encadenar otro bloque, cierre rápido a FOV base antes de volver a abrir.
@export_range(0.01, 0.5, 0.01) var sprint_fov_retrigger_reset_seconds := 0.07

@export_group("Landing Roll FOV")
## Aumento porcentual del FOV cuando el jugador alcanza las velocidades de landing roll
## (`landing_roll_min_speed` horizontal o `landing_roll_min_fall_speed` de caida). 0 = apagado.
@export_range(0.0, 50.0, 0.5, "suffix:%") var roll_speed_fov_bonus_percent := 5.0
## Segundos de entrada y salida gradual del aumento de FOV a velocidad de landing roll.
@export_range(0.01, 2.0, 0.01, "suffix:s") var roll_speed_fov_blend_seconds := 0.2

@export_group("Proyeccion ortogonal")
## Tamano vertical del encuadre ortogonal. 0 = conservar el `size` de la Camera3D de la escena.
## Menor = mas cerca; mayor = mas lejos.
@export_range(0.0, 100.0, 0.5) var orthographic_size := 0.0

@export_group("Altura manual")
## Cuánto puede subir o bajar la cámara respecto a su encuadre base. El jugador sigue siendo el
## punto de mira, así que permanece centrado mientras se ajusta la perspectiva.
@export_range(0.0, 20.0, 0.25) var manual_height_limit := 4.0
## Velocidad (m/s) del ajuste vertical manual con `camera_up`/`camera_down`.
@export_range(0.1, 20.0, 0.1) var manual_height_speed := 6.0
## Segundos sin ajustar la altura antes de volver al encuadre base si el jugador está quieto.
@export_range(0.0, 5.0, 0.1) var manual_height_return_delay := 1.0
## Velocidad (m/s) con la que la cámara recupera su altura base.
@export_range(0.1, 30.0, 0.1) var manual_height_return_speed := 12.0

@export_group("Rotacion por stick")
## Cantidad de posiciones equidistantes a las que el stick puede llevar la camara. 0 = giro
## libre; 4 = las cuatro esquinas isometricas, con un salto de 90 grados por pulsacion.
@export_range(0, 8, 1) var yaw_snap_steps := 0
## Velocidad de giro mientras se mantiene el stick, en grados por segundo.
## La rotacion es libre (360, sin tope) y no se recentra sola.
@export_range(1.0, 360.0, 1.0) var yaw_speed := 90.0
## Velocidad vertical de la órbita manual, en grados por segundo.
@export_range(1.0, 360.0, 1.0) var pitch_speed := 100.0
## Zona muerta del eje camera_left/camera_right.
@export_range(0.0, 1.0, 0.01) var input_deadzone := 0.2

@export_group("Lock-on")
## Con lock activo, la cámara mira a un punto entre jugador y target en vez de solo al jugador.
## 0 = solo jugador, 1 = solo target, 0.5 = punto medio.
@export_range(0.0, 1.0, 0.05) var lock_focus_weight := 0.5
## Distancia de la cámara cuando jugador y target están a `lock_zoom_near_separation` metros o
## menos (zoom in en combate pegado).
@export_range(1.0, 60.0, 0.5) var lock_zoom_min_distance := 10.0
## Distancia de la cámara cuando jugador y target están a `lock_zoom_far_separation` metros o
## más (zoom out cuando se pelea a distancia).
@export_range(1.0, 60.0, 0.5) var lock_zoom_max_distance := 20.0
## Separación jugador-target (metros) en o por debajo de la cual la cámara usa `lock_zoom_min_distance`.
@export_range(0.0, 30.0, 0.5) var lock_zoom_near_separation := 3.0
## Separación jugador-target (metros) en o por encima de la cual la cámara usa `lock_zoom_max_distance`.
@export_range(0.0, 60.0, 0.5) var lock_zoom_far_separation := 15.0

@export_group("Wall slide")
## Mientras el jugador esta en wall slide, la camara se planta sola frente a la pared (el stick
## deja de rotarla). false = la pared no toca la camara, el yaw queda como lo dejaste.
@export var wall_slide_frame_enabled := true
## Cuanto se corre la camara desde la normal de la pared, en grados, hacia el lado que vas
## dejando atras (asi ves hacia donde te movas). 0 = justo detras tuyo, con la pared de frente;
## 90 = pegada a la linea de la pared, mirandola de canto. Default 45.
@export_range(0.0, 89.0, 1.0) var wall_slide_yaw_offset := 45.0
## El mismo corrimiento, pero cuando bajas (o subis) casi en vertical por la pared, sin recorrido
## lateral. A 90 la camara queda sobre la linea de la pared y la ve de canto: encuadre tipo 2D, el
## jugador cae en el plano de la pantalla. Entre este valor y `wall_slide_yaw_offset` se mezcla
## solo, segun cuan vertical sea tu movimiento. Igualarlo a `wall_slide_yaw_offset` desactiva la
## apertura vertical.
@export_range(0.0, 90.0, 1.0) var wall_slide_vertical_yaw_offset := 90.0
## Rapidez (m/s) sobre la pared por debajo de la cual la camara ignora el movimiento y sostiene el
## encuadre que ya tenia. Evita que un tramo casi quieto haga bailar el angulo.
@export_range(0.1, 20.0, 0.1) var wall_slide_motion_min_speed := 1.0
## Que tan rapido la camara se acomoda a ese encuadre al engancharte (y lo sigue en paredes
## curvas). Mas alto = mas seco; mas bajo = giro largo y suave.
@export_range(0.1, 20.0, 0.1) var wall_slide_yaw_damping := 4.0
## Segundos en los que la camara se come el TIRON del enganche asistido: pedir el slide sin llegar a
## tocar la pared acerca el cuerpo hasta un metro de golpe (ver PlayerWallSlide._snap_to_box_wall), y
## ese metro el jugador no lo recorrio. Repartido en el tiempo, la camara lo acompana en vez de
## cortar. 0 = se lo come entero en un frame (el corte seco de antes).
@export_range(0.0, 1.5, 0.05) var wall_slide_snap_absorb_time := 0.2
## Ladeo (roll) de la camara mientras deslizas, en grados: la parte de arriba de la imagen se inclina
## hacia AFUERA de la pared. Negativo = hacia la pared. 0 = sin ladeo.
@export_range(-60.0, 60.0, 1.0) var wall_slide_roll_degrees := 30.0
## Lo que tarda en entrar ese ladeo al engancharte, y en enderezarse al soltarte (con entrada y
## salida suaves).
@export_range(0.0, 1.0, 0.05) var wall_slide_roll_seconds := 0.2
## Vaiven de las pisadas mientras corres por la pared: la imagen se mece de lado a lado, en grados,
## al compas del clip de carrera (un ida y vuelta cada dos pisadas). Entra y sale en
## `wall_slide_roll_seconds`. 0 = sin vaiven.
@export_range(0.0, 20.0, 0.1) var wall_slide_step_sway_degrees := 2.0
## Donde esta el pivote del vaiven en la imagen: 1 = el borde de abajo al centro (queda quieto y
## arriba va y viene), 0 = el centro de la imagen, 0.5 = a medio camino.
@export_range(0.0, 1.0, 0.05) var wall_slide_step_pivot := 1.0
## Corre el vaiven dentro del ciclo del clip (0..1) para que el extremo de cada lado caiga justo en
## la pisada. 0.25 = un cuarto de ciclo mas tarde.
@export_range(0.0, 1.0, 0.01) var wall_slide_step_phase_offset := 0.0

@export_group("Wall slide - foco en agarres")
## Mientras estas en wall slide, la camara hace un RECORRIDO COMPLETO hacia el agarre del Brazo que
## tenes por delante en esa misma pared: arranca detras tuyo con el angulo de pared y termina un
## poco PASADA del objeto, con los dos siempre en cuadro. false = la camara te mira solo a vos.
##
## No se autoriza por nivel: el candidato sale de la normal del muro y de tu velocidad, asi que
## alcanza con poner el objeto en la pared — no hay angulo de camara que programar por muro.
@export var wall_focus_enabled := true
## A cuantos metros DETECTA la camara el agarre. Es solo el filtro de "que agarre me interesa": la
## velocidad del recorrido NO sale de aca, sale de la distancia real que habia entre vos y el objeto
## cuando lo engancho (ver `wall_focus_travel_min_distance`), asi el recorrido se hace SIEMPRE
## entero, aparezca el objeto a 5 metros o a 30.
@export_range(0.0, 80.0, 0.5) var wall_focus_range := 30.0
## Distancia por debajo de la cual el recorrido se considera "ya empezado a mitad de camino". Evita
## que un agarre enganchado a quemarropa haga el barrido entero en dos frames, que se lee como un
## latigazo. Es el piso de la distancia de referencia, en metros.
@export_range(0.5, 40.0, 0.5) var wall_focus_travel_min_distance := 6.0
## Cuanto se corre el punto de mira hacia el agarre al ARRANCAR el recorrido. 0 = te mira solo a vos.
@export_range(0.0, 1.0, 0.05) var wall_focus_weight_far := 0.0
## El mismo corrimiento al TERMINAR el recorrido. **0.5 = el punto medio entre vos y el agarre**, que
## es lo que deja a los dos centrados; por encima de 0.5 el encuadre privilegia al objeto y vos
## quedas contra el borde. Que sea mayor que `wall_focus_weight_far` es lo que hace el pan.
@export_range(0.0, 1.0, 0.05) var wall_focus_weight_near := 0.5
## Angulo con el que TERMINA el encuadre, en grados desde la normal de la pared. 0 = la camara
## PERPENDICULAR al carril, o sea de frente a la pared y centrada sobre vos y el agarre — que es
## donde tiene que llegar el recorrido. Arranca en `wall_slide_yaw_offset` (mirando a lo largo del
## carril) y rota hasta este a medida que te acercas: eso es el giro del recorrido.
##
## El signo decide de que lado queda si NO es 0: positivo = del lado de donde venis; negativo = la
## camara cruza al otro lado del carril. Con 0 no cruza, se planta de frente.
@export_range(-90.0, 90.0, 1.0) var wall_focus_yaw_offset := 0.0
## Que porcion FINAL del recorrido la camara ya pasa entera en el encuadre de llegada (perpendicular
## y centrada sobre los dos), en vez de seguir acomodandose hasta el ultimo metro. 0.45 = el giro
## termina cuando te queda un 45% de camino, y ese tramo lo haces con la camara ya de frente al
## objeto. SUBIRLO adelanta el encuadre final (llega antes, dura mas); bajarlo lo demora. 0 = la
## camara sigue girando hasta el final y el encuadre de llegada dura un instante.
@export_range(0.0, 0.9, 0.05) var wall_focus_settle_fraction := 0.45
## Distancia MINIMA de la camara al final del recorrido. Es un piso, no un valor fijo: si vos y el
## agarre no entran en cuadro a esa distancia, la camara se aleja lo necesario (ver
## `wall_focus_fit_margin`). Menor que `distance` = la camara se acerca cuando puede permitirselo.
@export_range(1.0, 60.0, 0.5) var wall_focus_distance := 10.0
## Aire alrededor de vos y del agarre al calcular cuanto tiene que alejarse la camara para que
## entren los dos. 1.0 = ambos justo pegados al borde de la pantalla; 1.3 = un 30% de margen.
## Subilo si en el tramo del medio alguno de los dos roza el borde.
@export_range(1.0, 3.0, 0.05) var wall_focus_fit_margin := 1.3
## Cuantos metros por DETRAS tuyo sigue contando un agarre como "hacia donde voy". No es cero
## porque en una caida por la pared el rumbo apunta hacia abajo, y un agarre a tu misma altura y al
## costado daria casi cero: sin esta tolerancia se descarta justo el que queres ver. Solo se
## descarta lo que quedo claramente atras.
@export_range(0.0, 20.0, 0.5) var wall_focus_back_tolerance := 5.0
## Cuantos metros puede despegarse el objeto del plano de la pared y seguir contando como "de esta
## pared". Filtra agarres que estan en otro muro pero cerca en linea recta.
@export_range(0.5, 20.0, 0.5) var wall_focus_plane_margin := 3.5
## Que tan rapido entra y sale el foco (de apagado a pleno en 1/valor segundos). Mas bajo = el objeto aparece
## en cuadro con mas calma. Es transicion, no reencuadre: la posicion la sigue damponeando `damping`.
@export_range(0.1, 10.0, 0.1) var wall_focus_blend_speed := 2.0

@export_group("Viaje colgado")
## Colgado de un `ArmGrabPoint` que VIAJA (montado sobre una plataforma movil), la camara deja de
## responder al stick y se planta a `grab_travel_yaw_offset` grados del rumbo del viaje. Con 0 la
## camara va detras y el recorrido se hunde hacia el fondo de la pantalla; con 90 lo ves de perfil
## puro. En el medio el viaje cruza el cuadro en diagonal, que es lo que deja leer a la vez hacia
## donde vas y cuanto te falta.
##
## Solo aplica COLGADO (`ArmGrabPoint`), no girando de un tubo ni de una esquina: ahi el recorrido
## dura decimas y lo resuelve el `snap_behind` de la pieza.
@export var grab_travel_frame_enabled := true
## Angulo entre el rumbo del viaje y la camara, en grados.
@export_range(0.0, 90.0, 1.0) var grab_travel_yaw_offset := 30.0
## Metros por segundo desde los que el viaje cuenta como viaje. Por debajo la plataforma cuenta como
## pausada y la camara queda libre (stick normal): las pausas en cada extremo devuelven el control.
@export_range(0.0, 20.0, 0.1) var grab_travel_min_speed := 0.5
## Que tan rapido la camara llega al angulo del viaje (de golpe a suave). Mismo criterio que
## `wall_slide_yaw_damping`.
@export_range(0.1, 20.0, 0.1) var grab_travel_yaw_damping := 3.0
## Mientras la plataforma viaja, el stick puede seguir moviendo la camara: cada toque reinicia esta
## espera en segundos, y recien cuando pasa sin tocar el stick la camara vuelve sola al angulo del
## viaje.
@export_range(0.1, 5.0, 0.1) var grab_travel_override_hold := 1.0

@export_group("Giro en tubo")
## Segundos que tarda el foco en pasar del jugador al EJE del tubo al engancharse, y en volver al
## soltarse (ver PlayerArmGrab.spin_focus). 0 = corte seco.
@export_range(0.0, 2.0, 0.05) var spin_focus_blend_time := 0.35

@export_group("Zoom de evento")
## Segundos que tarda en entrar y en salir el zoom que pide un gesto (hoy el Stab_State de la Espada,
## ver CameraRig.request_zoom). 0 = corte seco.
@export_range(0.0, 2.0, 0.05) var event_zoom_blend_time := 0.2

@export_group("Latigazo al agarrar")
## Al ENGANCHARTE a un agarre del Brazo frenas de golpe (el agarre te pone la velocidad en cero). El
## latigazo es la inercia de ese frenazo: la camara sale disparada hacia donde ELLA venia yendo y
## despues vuelve, como el cuerpo cuando frenas un auto. Cuanto mas rapido llegabas, mas se va.
##
## La IDA es rapida y el REGRESO lento: esa asimetria es el latigazo. Con los dos tiempos iguales el
## gesto se lee como un paneo de ida y vuelta, no como un tiron.
##
## La direccion es el rumbo de la CAMARA (durante el wall slide se viene trasladando a lo largo del
## muro siguiendo el recorrido hacia el agarre), no el del jugador: la del jugador apunta contra la
## pared y el tiron se lee como zoom en vez de como un barrido.
##
## Solo en los agarres (`ArmGrabPoint`); en los tubos (`ArmBar`) no dispara, porque ahi no frenas:
## seguis en movimiento colgado del tubo.
@export var grab_whip_enabled := true
## Rapidez de llegada (m/s) desde la que el latigazo empieza a crecer. Por debajo se usa
## `grab_whip_min_distance` fijo.
@export_range(0.0, 40.0, 0.5) var grab_whip_min_speed := 4.0
## Rapidez de llegada a la que el latigazo ya esta al maximo. Por encima no sigue creciendo.
@export_range(0.5, 60.0, 0.5) var grab_whip_max_speed := 18.0
## Cuantos metros se corre la camara llegando LENTO. Es el piso: 0 = a baja velocidad no pasa nada.
@export_range(0.0, 10.0, 0.1) var grab_whip_min_distance := 0.4
## Cuantos metros se corre llegando A FONDO. Es el techo: por rapido que vengas no se va mas.
@export_range(0.0, 20.0, 0.1) var grab_whip_max_distance := 2.5
## Cuanto tarda la IDA, en segundos. Es el golpe: la camara sale disparada y frena al llegar al tope.
## Corto a proposito — lo que hace que se lea como latigazo y no como un paneo es que la ida sea
## MUCHO mas rapida que el regreso.
@export_range(0.02, 1.0, 0.01) var grab_whip_out_seconds := 0.12
## Cuanto tarda el REGRESO, en segundos. Es la parte lenta: la camara vuelve a su lugar sin apuro,
## acompañando. Subilo para que el retorno se sienta mas pesado.
@export_range(0.05, 4.0, 0.05) var grab_whip_return_seconds := 0.8

@export_group("Shake")
## Interruptor del temblor de camara. false = ninguna fuente sacude la camara.
@export var shake_enabled := true
## Cuantos metros se corre la camara con el trauma al maximo (100%). Es la amplitud BASE: cada
## fuente pide un porcentaje de esto (ver `shake_attack_hit_strength` / `shake_push_strength`).
## El corrimiento es en el plano de la pantalla; en ortogonal moverla en profundidad no se ve.
##
## Se mide contra el `size` de la Camera3D (la altura del mundo que entra en pantalla, ~24 hoy), no
## contra el tamano del personaje: 4 metros al 15% son 0.6, o sea un 2.5% de la pantalla — que es lo
## que se lee como golpe. Un valor "razonable en metros" como 0.6 daba 0.2% y no se veia nada.
@export_range(0.0, 12.0, 0.05) var shake_amplitude := 4.0
## Que tan nervioso es el temblor, en Hz del ruido. Mas alto = vibracion mas rapida y seca; mas
## bajo = un bamboleo lento.
@export_range(1.0, 60.0, 0.5) var shake_frequency := 20.0
## Que tan rapido se apaga la sacudida, en fracciones por segundo (decaimiento exponencial). 8 la
## deja en ~0.5s, 4 en ~1s, 16 en un golpe seco de ~0.25s. Es lo que decide la DURACION, y NO cambia
## con la fuerza: el 5% y el 15% duran lo mismo, solo sacuden distinto.
@export_range(0.5, 30.0, 0.5) var shake_decay := 8.0
## Porcentaje de `shake_amplitude` que pide un ataque al conectar (ver WeaponBase._on_hit).
@export_range(0.0, 1.0, 0.01) var shake_attack_hit_strength := 0.02
## Porcentaje de `shake_amplitude` que pide un push al empujar a alguien (ver
## AttackGlue._push_target). Lo dispara CUALQUIER push, tambien el que te empuja a vos.
@export_range(0.0, 1.0, 0.01) var shake_push_strength := 0.05
## Lo mismo, pero cuando el golpe que pushea salio POTENCIADO: con RT, cargado o en sweet spot (ver
## WeaponBase.is_empowered_hit). Un enemigo nunca llega aca — ninguno de los tres ejes es suyo.
@export_range(0.0, 1.0, 0.01) var shake_push_empowered_strength := 0.08

@export_group("Seguimiento vertical")
## Cuántos metros por sobre/bajo de la última altura "asentada" sigue la cámara al target antes
## de congelarse: pasado el tope, deja de subir/bajar y el jugador sale de cuadro en vertical en
## vez de que la cámara lo persiga (ej. subiendo agarrado de algo). <= 0 desactiva el tope (sigue
## siempre, como antes). Sobreescribible por área con `CameraVerticalZone`.
@export_range(0.0, 60.0, 0.5) var vertical_follow_limit := 10.0
## Una vez pasado el tope, a que velocidad (m/s) la camara termina cediendo y te vuelve a
## alcanzar. Existe para que una caida larga no te deje fuera de cuadro para siempre: el tope
## sigue frenando los tramos cortos (launcher, Brazo), pero si te alejas y no volves, la camara
## arranca a seguirte. 0 = congelamiento permanente (comportamiento viejo). Mas alto = cede antes.
@export_range(0.0, 60.0, 0.5) var vertical_recover_speed := 8.0

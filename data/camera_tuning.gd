class_name CameraTuning extends Resource
## Tuning de CameraRig: encuadre isometrico + rotacion horizontal por stick.
## Instancia editable: data/camera_tuning.tres.

@export_group("Encuadre")
## Inclinacion isometrica fija.
@export_range(-89.0, 89.0, 0.5) var pitch := 30.0
## Yaw inicial de la camara (el offset del stick se suma encima; ya no hay recentrado).
@export_range(-180.0, 180.0, 0.5) var center_yaw := 45.0
## Distancia de la camara al target.
@export_range(1.0, 60.0, 0.5) var distance := 18.0
## Suavizado del follow (posicion). Mas alto = alcanza al target mas rapido.
@export_range(0.1, 20.0, 0.1) var damping := 5.0

@export_group("Sprint FOV")
## Apertura al cobrar sprint: más seca que la transición anterior de 0.3 s, pero no instantánea.
@export_range(0.01, 2.0, 0.01) var sprint_fov_impact_seconds := 0.16
## Regreso normal cuando termina el boost.
@export_range(0.01, 2.0, 0.01) var sprint_fov_release_seconds := 0.22
## Al encadenar otro bloque, cierre rápido a FOV base antes de volver a abrir.
@export_range(0.01, 0.5, 0.01) var sprint_fov_retrigger_reset_seconds := 0.07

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

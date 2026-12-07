class_name PlayerTuning extends Resource
## TODOS los valores tuneables del jugador en un solo Resource (regla v2: los refactors
## nunca más resetean el tuning). Los defaults son los valores tuneados a mano en la v1.
## La instancia editable es data/player_tuning.tres.

@export_group("Locomotion")
## Velocidad horizontal base de movimiento, en m/s (suelo y aire).
@export var move_speed := 6.0
## Cadencia de Fast_Run en porcentaje del clip original, antes del bono de sprint.
@export_range(0.0, 200.0, 1.0, "suffix:%") var run_animation_speed_percent := 100.0
## Velocidad horizontal en tierra mientras se carga un ataque (X o Y sostenido), en m/s.
## Cargar obliga a caminar: reemplaza a move_speed durante la carga, siempre por debajo del
## umbral de Sprint del animation controller para que la pose de caminar-cargando sea consistente.
@export var ground_charge_move_speed := 3.0
## Aceleración del control aéreo, en m/s². En el aire la velocidad de input se CONSERVA
## (inercia) y el stick solo la empuja hacia donde apunta a este ritmo; en el suelo el input
## sigue mandando directo. Referencia: move_speed / air_acceleration = segundos de quieto a
## velocidad plena (9/30 ≈ 0.3 s; invertir el rumbo tarda el doble). Muy alto (>= 1000) ≈
## control instantáneo, como era antes de existir este knob.
@export var air_acceleration := 30.0
## Magnitud mínima del stick/input para contar como movimiento (debajo se ignora).
@export var move_input_deadzone := 0.15
## Si el input apunta a menos de estos grados del target lockeado, el movimiento snapea hacia él (LockOn).
@export var lock_move_snap_angle := 45.0
## Avance (lunge) hacia adelante en cada golpe del combo terrestre, en metros.
@export var attack_step_distance := 0.7
## Fraccion de ese avance que retrocede el enemigo golpeado por un paso con `advances` (0.75 = 75%),
## a la misma velocidad que el lunge. 0 = el golpeado no retrocede.
@export_range(0.0, 2.0, 0.05) var attack_step_hit_recoil_ratio := 0.75
## Puntos de armadura que le quita a un enemigo cada golpe segun el boton (ver
## `EnemyBase.armor_hit_points`). Tutupa (2026-11-04): X 0.75, Y 1.25.
@export_range(0.0, 5.0, 0.05) var armor_hit_points_x := 0.75
@export_range(0.0, 5.0, 0.05) var armor_hit_points_y := 1.25
## Altura maxima (m) de un bordillo que el player sube automaticamente al caminar. 0 = desactivado.
@export_range(0.0, 0.5, 0.01) var ground_step_height := 0.1

@export_group("Sprint")
# El sprint NO es una velocidad aparte: es un nivel 0-1 (boton `meter_button` sostenido) que multiplica
# los valores de abajo. Todo lo demas de este Resource sigue siendo el BASE — con el sprint en 0 el
# movimiento es identico al de siempre. Cada bono es un PORCENTAJE aplicado a sprint pleno: 40 = a
# nivel 1 ese canal vale 1.4x, a nivel 0.5 vale 1.2x. En 0 el canal no participa del sprint.
## Interruptor temporal del sprint manual. false desvincula `meter_button` sin borrar el modulo,
## sus canales ni su tuning; los bloques `sprint_boost` pueden seguir activandolo.
@export var sprint_input_enabled := false
## Segundos que el boost permanece después de dejar de tocar una celda `sprint_boost`. Mientras
## exista contacto caminando o en wall slide, la ventana se sostiene y todavía no empieza a vencer.
@export_range(0.0, 10.0, 0.05) var sprint_block_boost_duration := 1.0
## Descarga visual one-shot al cobrar el bloque. Reusa el contrato de VfxInjector.
@export var sprint_block_vfx: PackedScene
## Centro del cuerpo: los aros quedan atrás en el mundo mientras el Player sale disparado.
@export var sprint_block_vfx_offset := Vector3(0.0, 0.9, 0.0)
@export_range(0.1, 5.0, 0.05) var sprint_block_vfx_scale := 1.0
@export_range(1.0, 60.0, 0.1) var sprint_block_vfx_brightness := 45.82
## Segundos de boton sostenido para pasar de sprint 0 a pleno. Mas bajo = arranca lanzado enseguida.
@export var sprint_charge_seconds := 1.2
## Segundos en volver de sprint pleno a 0 al soltar el boton. Corre igual en tierra que en el aire:
## soltar en pleno salto tambien apaga la carrera. Mas bajo = perdes la carrera apenas soltas.
@export var sprint_decay_seconds := 0.6
## Fraccion del meter COMPLETO por segundo que cuesta tener el sprint activo (nivel > 0). Es sobre
## el total, no por barra: 0.1 = 10% del meter por segundo, o sea un meter lleno se vacia en 10s
## corriendo, valga 2 o 5 barras. Sin meter no se puede cargar y el nivel cae solo: el sprint
## compite con el gasto de combate en vez de ser gratis.
@export_range(0.0, 1.0, 0.01) var sprint_meter_drain_per_second := 0.1
## Si el sprint exige ademas input direccional. true = frenar en seco corta la carga aunque sostengas
## el boton; false = el boton solo alcanza (el nivel sube incluso parado).
@export var sprint_requires_move_input := true
## Bono % a la velocidad horizontal en tierra (move_speed). Es el canal que mas se siente.
@export_range(0.0, 300.0, 1.0) var sprint_move_speed_bonus := 40.0
## Bono % a la distancia del dash iniciado mientras el sprint esta activo. Conserva la duracion
## base del dash, asi que aumentar distancia tambien hace mas fuerte su desplazamiento.
@export_range(0.0, 300.0, 1.0) var sprint_dash_distance_bonus := 25.0
## Bono % a la ALTURA de cuspide del salto y del doble salto (min y max por igual).
@export_range(0.0, 300.0, 1.0) var sprint_jump_height_bonus := 20.0
## Bono % al AVANCE horizontal del salto, aparte de la altura. Alarga el arco sin subirlo mas.
@export_range(0.0, 300.0, 1.0) var sprint_jump_forward_bonus := 30.0
## Bono % a la velocidad INICIAL de deslice al enganchar la pared (escala min y max a la vez, asi
## el rango entero se corre sin deformarse). 100 = con sprint pleno el rango 2-4 pasa a 4-8.
@export_range(0.0, 300.0, 1.0) var sprint_wall_slide_initial_speed_bonus := 100.0
## Bono % a la velocidad FINAL de deslice, o sea al techo al que llega la rampa (min y max a la vez).
## Es el que decide cuanto mas lejos te lleva la pared con sprint: la rampa apunta mas alto y, como
## el wall jump se mide contra este mismo techo, el rebote escala con el.
@export_range(0.0, 300.0, 1.0) var sprint_wall_slide_final_speed_bonus := 40.0
## Bono % a la ACELERACION de la rampa del wall slide. No cambia adonde llegás (eso es el bono de
## velocidad final), cambia QUE TAN RAPIDO llegás: con sprint la rampa se recorre en menos tiempo,
## así que el tramo a potencia plena empieza antes y el slide se siente mas agresivo.
@export_range(0.0, 300.0, 1.0) var sprint_wall_slide_acceleration_bonus := 50.0
## Angulo de arranque del wall slide CORRIENDO, en grados: reemplaza a `wall_slide_start_angle` y se
## interpola contra el nivel de sprint. Va absoluto y no como bono % porque un porcentaje sobre un
## angulo no dice nada, y aca lo normal es que corriendo salgas MAS PLANO, no mas empinado.
@export_range(0.0, 89.0, 1.0) var sprint_wall_slide_start_angle := 10.0
## Bono % a la salida HORIZONTAL del wall jump (escala su min y su max a la vez): que tan lejos te tira.
@export_range(0.0, 300.0, 1.0) var sprint_wall_jump_h_bonus := 30.0
## Bono % a la salida VERTICAL del wall jump (escala su min y su max a la vez): que tan alto te tira.
@export_range(0.0, 300.0, 1.0) var sprint_wall_jump_v_bonus := 20.0
## Bono % al carril Wall Impulse (velocidad inicial, aceleracion y tope de la pared).
@export_range(0.0, 300.0, 1.0) var sprint_wall_impulse_bonus := 25.0
## Bono % al techo global de momentum (momentum_max_speed). IMPORTANTE: todo impulso pasa por ese
## techo, asi que si este bono queda por debajo de los de wall jump / impulse, el recorte se los
## come y el sprint no se nota en las cadenas largas. Regla: dejarlo >= al mayor de esos dos.
@export_range(0.0, 300.0, 1.0) var sprint_momentum_max_bonus := 40.0
## Cambio % al FOV base de la camara. Se interpola con el nivel del sprint: 10 convierte 60 grados
## en 66 y -10 en 54. El limite negativo evita llegar a un FOV nulo.
@export_range(-90.0, 100.0, 1.0) var sprint_fov_bonus := 10.0

@export_group("Jump")
## Altura de cuspide con un toque corto, en metros. Un tap suelta una parabola baja.
@export var jump_min_apex_height := 2.0
## Altura de cuspide al mantener salto hasta el limite. El hold se mide antes de despegar.
@export var jump_max_apex_height := 7.0
## Fraccion del impulso vertical inicial que se convierte en avance horizontal con direccion. 0 = salto vertical; mas alto = mas lejos por la misma altura.
@export_range(0.0, 2.0) var jump_forward_impulse_ratio := 0.7
## Alcance horizontal minimo del salto de piso al pedir direccion sin momentum previo, como porcentaje del alcance maximo. El doble salto siempre usa 100%.
@export_range(0.0, 100.0, 1.0) var ground_jump_min_forward_percent := 33.0
## Duracion total de la parabola, en segundos. Mas bajo = salto rapido y tenso; mas alto = arco lento y flotante.
@export var jump_duration := 0.85
## Segundos de hold para pasar de altura minima a maxima. El salto despega al soltar el boton.
@export var jump_hold_time := 0.25
## Ventana de gracia (coyote) tras caerse de un borde en la que saltar sigue contando como salto de
## piso, en segundos. Protege el doble salto: dentro de la ventana el salto no lo consume. Solo se
## abre al caerse; irse del suelo saltando o impulsado no la arma. 0 = sin gracia.
@export var jump_coyote_time := 0.12
## Porcentaje del arco en que se libera el control aereo. 0 = inmediatamente; 50 = cuspide; 100 = al aterrizar.
@export_range(0.0, 100.0, 1.0) var jump_control_release_percent := 45.0
## Cuanto se frena el avance horizontal en la cuspide. 0 = sin freno; mas alto = mas tiempo de reaccion; 1 = se detiene.
@export_range(0.0, 1.0) var jump_apex_slowdown_strength := 0.2
## Ancho del freno centrado en la cuspide, como porcentaje de la duracion. Mas bajo = pausa puntual; mas alto = frenado mas prolongado.
@export_range(0.0, 100.0, 1.0) var jump_apex_slowdown_window_percent := 30.0
## Fraccion del control aereo normal tras liberarse. 0 = sin correccion; mas alto = se frena y gira con mayor facilidad; 1 = control aereo normal.
@export_range(0.0, 1.0) var jump_post_release_air_control_scale := 0.4
## Estallido verde a los pies al gastar el doble salto (mismo verde que el bloque/dodge de traversal).
@export var double_jump_burst_enabled := true
## Cantidad de motas del estallido de doble salto.
@export_range(0, 128, 1) var double_jump_burst_amount := 20
## Velocidad de salida de las motas en m/s.
@export var double_jump_burst_speed := 4.0
## Gravedad que tira las motas hacia abajo tras estallar (m/s^2 del emisor).
@export var double_jump_burst_gravity := 6.0
## Cuanto dura la estela: tiempo emitiendo motas en los pies del jugador y vida de cada mota
## (nace, desvanece y muere en esta ventana). Mas alto = estela mas larga y persistente.
@export_range(0.05, 3.0, 0.05) var double_jump_burst_lifetime := 0.3
## Lado de cada mota del estallido en metros.
@export_range(0.01, 0.5, 0.01) var double_jump_burst_size := 0.12

@export_group("Floor slide")
## Velocidad horizontal (m/s) a partir de la cual tocar suelo comun engancha el slide por exceso de
## velocidad (el regulador de momentum_slide.tres), que patina hasta volver a move_speed. Tambien es
## el techo del landing roll. Las plataformas con su propio FloorSlideTuning usan el suyo.
@export var momentum_slide_enter_speed := 35.0

@export_group("Landing roll")
## Rol al aterrizar rapido: entre correr y el slide por exceso de velocidad. Apagado = se aterriza
## como siempre (NinjaJump_Land) a cualquier velocidad por debajo del slide.
@export var landing_roll_enabled := true
## El rol solo sale con el stick hacia adelante: angulo maximo (grados) entre el stick y el rumbo
## horizontal con el que se aterriza. Sin stick, o fuera de este cono, se aterriza normal.
@export_range(0.0, 180.0, 1.0) var landing_roll_stick_max_angle := 60.0
## Velocidad horizontal (m/s) a partir de la cual tocar el piso rueda. Va por encima de move_speed:
## llegar corriendo normal no rueda. El techo es momentum_slide_enter_speed: de ahi para arriba
## manda el slide, no el rol.
@export var landing_roll_min_speed := 11.0
## Velocidad de caida (m/s) a partir de la cual tocar el piso rueda aunque no vengas rapido en
## horizontal. Va por encima de la caida de un salto pleno en llano (~20 m/s): caer de un salto
## normal no rueda, caer de altura si. Rueda si se pasa este umbral O el horizontal.
@export var landing_roll_min_fall_speed := 22.0
## Velocidad de caida (m/s) que da el rol mas largo y el rebote mas fuerte (intensidad 1). La
## intensidad final es la mayor entre la del horizontal y la de la caida.
@export var landing_roll_max_fall_speed := 35.0
## Metros que recorre el rol al aterrizar justo en landing_roll_min_speed.
@export var landing_roll_min_distance := 2.0
## Metros que recorre el rol al aterrizar justo por debajo del umbral del slide.
@export var landing_roll_max_distance := 4.0
## Duracion del rol en segundos. Con la distancia define su velocidad (distancia / duracion); el
## clip Roll se estira o comprime para durar exactamente esto.
@export_range(0.1, 1.5, 0.01) var landing_roll_duration := 0.4
## El salto pedido durante el rol es un rebote de wall jump (no un salto de piso). Potencia como
## porcentaje del wall jump pleno (`wall_slide_wall_jump_h_max` y `_v_max`, con sprint encima), al
## aterrizar justo en landing_roll_min_speed.
@export_range(0.0, 200.0, 1.0) var landing_roll_jump_power_min_percent := 60.0
## Potencia del rebote del rol al aterrizar justo por debajo del umbral del slide.
@export_range(0.0, 200.0, 1.0) var landing_roll_jump_power_max_percent := 100.0
## Angulo de salida del rebote del rol sobre el horizonte, en grados. Toda la fuerza se reparte a
## este angulo: mas bajo = mas lejos y rasante, mas alto = mas alto y corto.
@export_range(0.0, 90.0, 1.0) var landing_roll_jump_angle := 30.0
## En que punto del rol sale el salto en cola (0-1 de su duracion). 1 = al terminar el rol entero;
## 0.8 = casi al final, cortandole el ultimo 20 %. Un salto pedido pasado este punto sale al toque.
@export_range(0.0, 1.0, 0.01) var landing_roll_jump_release_point := 1.0

@export_group("Wall slide")
@export_subgroup("Enganche")
## Cuánto vale un toque del botón de wall slide (LT) para engancharse, en segundos. El enganche ya
## no es automático: hace falta pedirlo. La ventana existe para no exigir el frame exacto — se puede
## pedir el slide un instante ANTES de tocar la pared y engancha igual al llegar. Una vez enganchado
## el slide se mantiene solo (assist): el botón no se sostiene, se suelta con el stick hacia afuera.
@export var wall_slide_request_buffer := 0.2
## Velocidad mínima de empuje CONTRA la pared para engancharse al slide (m/s).
@export var wall_slide_min_push_speed := 2.0
## Velocidad de presion contra la pared mientras se eslidea: mantiene el contacto fisico
## (sin esto el estado titila frame a frame).
@export var wall_slide_press_speed := 2.5
## Ventana de gracia (coyote) tras perder contacto con la pared antes de cortar el slide,
## en segundos. Evita que el estado titile en esquinas o micro-separaciones del muro.
@export var wall_slide_release_grace := 0.12
## Choque DE FRENTE: deslizando (o en el columpio) contra una pared casi perpendicular a la del slide,
## el slide se corta en seco y caes recto. Cuanto puede desviarse esa pared de la perpendicular, en
## grados (0 = solo exactamente perpendicular).
@export_range(0.0, 60.0, 1.0) var wall_slide_head_on_max_angle := 30.0
## Frames de hitstop del choque de frente (a 60 fps), con `hitstop_curve`. 0 = sin hitstop.
@export_range(0, 30, 1) var wall_slide_head_on_hitstop_frames := 4

@export_subgroup("Rumbo y freno")
## Autoridad del input vivo para REDIRIGIR el rumbo a lo largo de la pared (0-1). Ojo: el input ya
## no cambia la RAPIDEZ (esa la manda la rampa entera), solo hacia qué lado deslizás. 0 = el rumbo
## de entrada es inamovible; 1 = girás en ~1.4 s de un extremo al otro de la pared.
@export_range(0.0, 1.0) var wall_slide_steer_control := 1.0

# ────────────────────────────────────────────────────────────────────────────────────────────────
# EL FRENO. El rumbo del slide es SIEMPRE horizontal: el wall slide no sube nunca. Lo que antes era
# trepada ahora es freno, y lo único que frena es pedir PARA ATRÁS, o sea en contra de hacia dónde
# venís deslizando: eso le come rapidez a la rampa y abre la caída, así que apretar te hace ir más
# lento y bajar antes. Adelante, arriba y abajo no hacen nada.
# ────────────────────────────────────────────────────────────────────────────────────────────────
## Freno (m/s²) con el stick en contra de tu rumbo. Proporcional a cuánto apuntes para atrás, así que
## en diagonal frena a medias. Compararlo contra wall_slide_acceleration da la idea directa: más alto
## que la aceleración de la rampa = frenás más rápido de lo que acelerás.
@export var wall_slide_brake_back := 25.0
## Medio ángulo del cono de frenado, en grados desde "atrás puro". Fuera del cono el stick no frena
## nada, y dentro se reescala de 0 en el borde a pleno justo para atrás.
##
## No es un lujo: la cámara del wall slide no mira perpendicular al muro sino corrida
## `wall_slide_yaw_offset` grados hacia el lado que vas dejando atrás, así que "arriba" en el stick
## siempre arrastra algo de componente hacia atrás. Este cono es lo que impide que ese resto cuente
## como freno. Si lo subís cerca de 90 vuelve a aparecer; bajarlo exige apuntar más exacto.
@export_range(1.0, 179.0, 1.0) var wall_slide_brake_angle := 45.0
## Ángulo sobre la horizontal, en grados, con el que ARRANCA el rumbo del slide: cada enganche te
## lleva un poquito para arriba y el arco se da vuelta solo cuando la rampa termina y el drenaje
## apaga la subida. 0 = el deslice sale plano.
##
## Es la ÚNICA fuente de subida del wall slide y se fija en el enganche: el stick no puede
## aumentarla ni inclinar el rumbo hacia arriba en vivo (eso era la trepada vieja, que se sacó).
## Subirlo mucho devuelve la sensación de escalera que el sistema evita a propósito.
@export_range(0.0, 89.0, 1.0) var wall_slide_start_angle := 30.0
## Altura, sobre los pies del player, a la que sale el humo del wall slide pegado al muro: donde
## pisan los pies del wall run (WallRun_During los apoya entre 0.3 y 0.7).
@export_range(0.0, 2.0, 0.01) var wall_slide_smoke_height := 0.5

@export_subgroup("Rampa")
# ────────────────────────────────────────────────────────────────────────────────────────────────
# LA RAMPA. El slide es un solo tramo de aceleración: al enganchar arrancás en una velocidad INICIAL
# y acelerás hacia una velocidad FINAL. Cuando llegás a la final, la pared deja de sostenerte y
# empieza la caída. Los dos extremos salen de rangos y el punto dentro del rango lo elige qué tan
# rasante llegaste: la velocidad tangente de llegada se mide contra `wall_slide_entry_speed_min/max`
# (en el min o menos → min, en el max o más → max), así llegar lanzado te da un tramo más rápido Y
# un techo más alto.
#
# Por qué rangos absolutos y no multiplicadores: la salida del slide queda ANCLADA a la velocidad
# final pase lo que pase. Entrés con 5 o con 40, terminás en el mismo techo. Por eso encadenar
# paredes converge en vez de acelerarse rebote a rebote (que era el bug viejo del h_boost).
# ────────────────────────────────────────────────────────────────────────────────────────────────
## Velocidad de llegada (m/s) A LO LARGO del muro que rinde el MÍNIMO de los dos rangos (arranque y
## techo). Por debajo, todo es mínimo. Solo cuenta la componente tangente: llegar de frente es 0.
@export var wall_slide_entry_speed_min := 0.0
## Velocidad de llegada (m/s) A LO LARGO del muro que rinde el MÁXIMO de los dos rangos. Por encima,
## todo es máximo (no escala infinito). Mismo patrón que `entry_speed_min/max` de la ArmBar.
## Antes era `move_speed` fijo: ahora se tunea aparte sin tocar cómo camina el personaje.
@export var wall_slide_entry_speed_max := 10.0
## Velocidad (m/s) con la que ARRANCA el deslice llegando de frente al muro (sin componente lateral).
@export var wall_slide_initial_speed_min := 6.0
## Velocidad (m/s) con la que ARRANCA el deslice llegando rasante (tangente >= wall_slide_entry_speed_max).
@export var wall_slide_initial_speed_max := 10.0
## Velocidad (m/s) a la que LLEGA la rampa si enganchaste de frente. Es el techo del tramo lento.
@export var wall_slide_final_speed_min := 10.0
## Velocidad (m/s) a la que LLEGA la rampa si enganchaste rasante. Es el techo absoluto del slide y
## la referencia contra la que se miden el wall jump y el brillo.
@export var wall_slide_final_speed_max := 15.0
## Aceleración de la rampa (m/s²). Es el knob que decide CUÁNTO DURA el slide: el tramo tarda
## (final − inicial) / esto segundos. Más bajo = deslice largo y planeado; más alto = llegás al
## techo enseguida y la caída empieza casi de una.
@export var wall_slide_acceleration := 8.0

@export_subgroup("Caida")
# CAÍDA. Al tocar la velocidad final el lateral no se corta de golpe: aguanta un momento al 100% y
# después se drena exponencialmente. Así la potencia del wall jump se degrada suave (tenés margen
# para reaccionar) en vez de desplomarse al mínimo en un par de frames.
## Segundos al 100% de la velocidad final antes de que arranque el drenaje. Es la ventana en la que
## el wall jump sale a máxima potencia: subirlo perdona la ejecución, bajarlo la exige.
@export_range(0.0, 2.0, 0.01) var wall_slide_fall_hold_time := 0.15
## Vida media del drenaje lateral (segundos): cada tanto tiempo la velocidad a lo largo del muro cae
## a la MITAD. Al ser exponencial nunca llega a cero seco — se desploma rápido al principio y va
## aflojando. Más bajo = pierde el lateral de golpe; más alto = sigue avanzando de costado al caer.
@export_range(0.05, 3.0, 0.01) var wall_slide_fall_lateral_halflife := 0.35
## Velocidad máxima de caída deslizando, una vez que la rampa terminó y empezó la caída (m/s).
@export var wall_slide_max_fall_speed := 3.4
## Fracción de la gravedad aplicada durante la CAÍDA del slide (0 = no cae, 1 = gravedad completa).
## Solo actúa después de que la rampa llegó a su velocidad final: mientras acelerás, la pared te
## sostiene y no caés nada.
@export_range(0.0, 1.0) var wall_slide_gravity_scale := 0.35

@export_subgroup("Animacion")
# Cadencia de los clips de pared (`wall_slide_loop_animation` y `wall_slide_fall_animation` del
# PlayerAnimationController) mientras el slide está enganchado. Interpola entre los dos % según la
# rapidez del slide (`PlayerWallSlide.slide_speed_frac`): el arranque más lento posible
# (`wall_slide_initial_speed_min`) da el MÍNIMO y el techo actual de la rampa (`final_speed_max` con
# el sprint de ese momento) da el MÁXIMO. Con los dos en 100 el clip corre como siempre.
## Cadencia del clip de pared, en % del clip original, deslizando a la rapidez MÍNIMA del slide.
@export_range(0.0, 300.0, 1.0, "suffix:%") var wall_slide_animation_speed_min_percent := 100.0
## Cadencia del clip de pared, en % del clip original, deslizando a la rapidez MÁXIMA del slide.
@export_range(0.0, 300.0, 1.0, "suffix:%") var wall_slide_animation_speed_max_percent := 100.0

@export_subgroup("Combate en pared")
## Cuántos golpes del combo AÉREO se pueden encadenar pegado a la pared (0 = sin tope, la cadena
## entera). Atacar desde el muro es un recurso de tránsito, no el lugar donde se cierra un combo: con
## el tope en 2 salen los dos primeros golpes y la cadena corta ahí, sin llegar al finisher que
## spikea o empuja. Vive acá y no en el arma porque es una regla del wall slide: vale para cualquiera.
@export_range(0, 8, 1) var wall_slide_attack_max_steps := 2

@export_group("Wall jump")
# ────────────────────────────────────────────────────────────────────────────────────────────────
# EL WALL JUMP. Rangos absolutos, igual que la rampa: hay un rebote mínimo y uno máximo, y tu
# velocidad del momento a lo largo del muro decide dónde caés dentro de ellos. Sin multiplicadores,
# así el rebote no puede escalar solo. El ángulo de salida sale gratis de tener H y V por separado;
# `min_angle` solo decide el reparto HORIZONTAL entre alejarse del muro y seguir de largo.
# ────────────────────────────────────────────────────────────────────────────────────────────────
## Salida HORIZONTAL (m/s) del rebote más flojo: llegás casi sin velocidad a lo largo del muro.
## Es el piso que garantiza que siempre despegues de la pared.
@export var wall_slide_wall_jump_h_min := 8.0
## Salida HORIZONTAL (m/s) del rebote pleno: qué tan lejos te tira yendo a tope por la pared.
@export var wall_slide_wall_jump_h_max := 20.0
## Salida VERTICAL (m/s) del rebote más flojo. Es el piso de subida: aunque llegues cayendo casi
## vertical, el rebote de emergencia igual te levanta algo.
@export var wall_slide_wall_jump_v_min := 8.0
## Salida VERTICAL (m/s) del rebote pleno: qué tan alto te tira yendo a tope.
## Referencia: la altura del salto normal la definen jump_min_apex_height y jump_max_apex_height.
@export var wall_slide_wall_jump_v_max := 16.0
## Porcentaje de la velocidad final del slide en el que el rebote ya entrega el 100%. Con 80, todo
## lo que esté por encima del 80% del techo da salto pleno: hay una MESETA arriba en vez de un pico
## exacto, así no perdés potencia por no clavar el frame justo. Bajarlo la ensancha más.
@export_range(10.0, 100.0, 1.0) var wall_slide_wall_jump_full_power_percent := 80.0
## Ángulo MÍNIMO de salida respecto a la cara de la pared, en grados. Reparte la salida HORIZONTAL
## entre alejarse del muro y seguir tu rumbo: cuanto más rápido vas a lo largo, más rasante salís
## (nunca menos que esto, para no rozar el muro); sin velocidad lateral salís perpendicular (90°).
@export_range(0.0, 90.0) var wall_slide_wall_jump_min_angle := 35.0
## Tiempo en que el rebote manda: bloquea el input de movimiento y el re-agarre de pared.
@export var wall_slide_wall_jump_lock_time := 0.2
## Cuánto te quedás CLAVADO contra el muro al pedir el wall jump, en segundos, antes de que el
## impulso te lleve. Es el mismo golpe de lectura que tiene el salto del columpio al filo
## (`ArmTuning.ledge_swing_jump_pause`): el rebote ya está resuelto —potencia, ángulo y rumbo se
## congelan al apretar— pero todavía no te movió. En cero el salto sale instantáneo, como antes.
@export_range(0.0, 2.0, 0.01) var wall_slide_wall_jump_pause := 0.0
## DEBUG: muestra una flecha de ~2 m mientras deslizás, apuntando al ángulo al que te va a lanzar el
## wall jump ahora mismo (ayuda visual para tunear). Apagar para jugar limpio.
@export var wall_slide_show_jump_arrow := true

## WALL BOUNCE: el rebote que sale de solo TOCAR la pared y saltar, sin haber deslizado nunca. Es un
## gesto propio y no un wall jump degradado — de paso, para corregir el rumbo a mitad de un salto, no
## el remate de una rampa ejecutada. Por eso tiene su pausa y su potencia aparte.
##
## Grupo PROPIO y no un subgrupo de "Wall slide" ni de "Wall jump", aunque el código viva en el mismo módulo: son dos
## gestos que se tunean por separado y mezclarlos obliga a leer veinte knobs ajenos para encontrar
## cuatro. Queda pegado abajo del wall jump igual, que es de donde toma prestado lo que no define:
## el ángulo y los rangos de empuje los sigue mandando el wall jump
## (`wall_slide_wall_jump_*`), que es la forma de movimiento del personaje, y la saturación sale de
## `wall_slide_wall_jump_full_power_percent`.
@export_group("Wall bounce")
## El Wall Bounce solo sale con el stick hacia la pared: angulo maximo (grados) entre el stick y la
## direccion hacia el muro. 90 = cualquier stick con algo de componente hacia la pared (la direccion
## general, no apuntarle exacto). Sin stick, o fuera de este cono, el salto sigue de largo (doble salto).
@export_range(0.0, 180.0, 1.0) var wall_bounce_stick_max_angle := 90.0
## Cuánto DURA el recorrido por la pared, en segundos, antes de que el impulso te lleve. El tiempo
## es fijo y lo que varía con tu velocidad es cuánta distancia cubrís en él (ver los dos knobs de
## abajo), así que el gesto siempre tarda lo mismo aunque llegues más lanzado. Más corto que la
## pausa del wall jump a propósito: este gesto es de tránsito y una espera larga lo vuelve pesado.
## En cero el rebote sale instantáneo y no hay recorrido.
@export_range(0.0, 2.0, 0.01) var wall_bounce_pause := 0.1
## Distancia MÍNIMA del recorrido por la pared, en metros: la que cubrís llegando sin nada de
## velocidad sobre el plano del muro.
@export_range(0.0, 20.0, 0.1) var wall_bounce_travel_min := 1.0
## Distancia MÁXIMA del recorrido, en metros: la que cubrís llegando a `travel_speed_max` o más.
@export_range(0.0, 20.0, 0.1) var wall_bounce_travel_max := 3.0
## Rapidez de llegada, en m/s, a la que el recorrido vale `travel_min`. Por debajo de esta no se
## acorta más: es el piso.
##
## El rango de velocidad es EXPLÍCITO y absoluto, no derivado del techo del slide como la potencia:
## la distancia es una promesa métrica —"acá avanzo un metro, allá tres"— y para leerla en el nivel
## hace falta saber a qué rapidez pasa cada cosa sin tener que multiplicar dos knobs de otro grupo.
## Que sea absoluto además hace que el sprint NO lo mueva: corriendo cubrís más distancia porque
## llegás más rápido, no porque el rango se te haya corrido abajo de los pies.
@export_range(0.0, 60.0, 0.1) var wall_bounce_travel_speed_min := 0.0
## Rapidez de llegada, en m/s, a la que el recorrido llega a `travel_max`. De acá para arriba satura:
## venir más rápido ya no alarga el recorrido. Entre este y el mínimo interpola lineal.
@export_range(0.0, 60.0, 0.1) var wall_bounce_travel_speed_max := 11.0
## Rapidez mínima sobre el plano del muro, en m/s, para que tu rumbo decida hacia DÓNDE recorrés.
## Por debajo el recorrido sale HACIA ARRIBA: es lo que convierte chocar de frente contra una pared
## en trepar un toque, en vez de dejar el gesto sin dirección. Subirlo hace que más llegadas cuenten
## como "sin rumbo" y trepen.
##
## Ojo, no confundir con `travel_speed_min`: este decide la DIRECCIÓN, aquel la DISTANCIA. Son dos
## preguntas distintas y por eso son dos knobs.
@export_range(0.0, 20.0, 0.1) var wall_bounce_travel_dir_min_speed := 1.0
## Ángulo MÍNIMO de salida, en grados sobre el horizonte: por debajo de esto el rebote no sale.
## Es el piso de la reflexión, su única excepción — por encima el ángulo de salida sigue siendo
## exactamente el de entrada.
##
## En 0 lo mínimo es salir recto, que es lo que impide que llegar cayendo devuelva caer (en una
## pared vertical la vertical es tangente, así que la reflexión no la invierte y el gesto se anulaba
## solo justo cuando más se lo busca). Subirlo a 30 hace que toda llegada rasante o descendente
## despegue hacia arriba, y con eso el bounce deja de raspar el muro y pasa a servir para ganar
## altura. Negativo no existe a propósito: el gesto nunca te manda al pozo.
##
## Vale para las DOS mitades. Con el piso arriba de 0 el recorrido por la pared también trepa, no
## solo el despegue.
@export_range(0.0, 90.0, 1.0) var wall_bounce_min_exit_angle := 0.0
## Potencia MÍNIMA del wall bounce, en porcentaje del wall jump pleno: la que sale llegando sin
## velocidad. El piso es alto a propósito — el bounce siempre vale la pena, incluso mal ejecutado.
@export_range(0.0, 150.0, 1.0) var wall_bounce_power_min_percent := 70.0
## Potencia MÁXIMA, en porcentaje del wall jump pleno: la que sale llegando a tope. Entre este y el
## mínimo interpola tu rapidez de llegada, y ese porcentaje escala la trayectoria ENTERA —empuje y
## subida por igual— así que la potencia sube SIN torcer el ángulo, que lo fija la reflexión.
##
## En 100 el bounce a tope iguala al wall jump pleno pero NO lo reemplaza: el wall jump elige su
## ángulo de salida y este lo hereda del tuyo, así que siguen sirviendo para cosas distintas.
@export_range(0.0, 150.0, 1.0) var wall_bounce_power_max_percent := 100.0
## SOBREVELOCIDAD: llegar por encima de `travel_speed_max` (medido igual que el recorrido, sobre el
## plano del muro) suma un boost al despegue encima de la potencia. Apenas pasarlo da el mínimo;
## pasarlo por `overspeed_boost_range` m/s o más da el máximo. Por debajo del techo no hay boost.
## Escala el lanzamiento entero, así que el ángulo de la reflexión no se tuerce.
@export_range(0.0, 200.0, 1.0, "suffix:%") var wall_bounce_overspeed_boost_min_percent := 10.0
## Boost MÁXIMO por sobrevelocidad, en porcentaje extra sobre el lanzamiento.
@export_range(0.0, 200.0, 1.0, "suffix:%") var wall_bounce_overspeed_boost_max_percent := 40.0
## Cuántos m/s por ENCIMA de `travel_speed_max` hacen falta para llegar al boost máximo. Entre el techo
## y techo + este rango el boost interpola lineal; de ahí para arriba satura.
@export_range(0.1, 60.0, 0.1, "suffix:m/s") var wall_bounce_overspeed_boost_range := 10.0

@export_group("Enemy bounce")
## Impulso vertical del rebote sobre enemigos (m/s). Encadenar enemigos no aumenta esta altura.
@export var enemy_bounce_up_speed := 7.2
## Impulso horizontal del rebote (m/s). Sale hacia donde apunte el stick al vencer la pausa, en
## cualquier direccion; con el stick neutro no hay horizontal: sale recto hacia arriba.
@export var enemy_bounce_away_speed := 4.8
## Fraccion de la velocidad horizontal de llegada que se redirige hacia la salida del rebote.
@export_range(0.0, 1.0) var enemy_bounce_momentum_keep := 0.0
## Ventana tras el ultimo contacto en que el salto todavia rebota (segundos).
@export var enemy_bounce_grace := 0.1
## Bloqueo para rebotar del mismo enemigo otra vez; otros enemigos siempre se permiten.
@export var enemy_bounce_cooldown := 0.25
## Tiempo en que el impulso horizontal del rebote manda: bloquea el input de movimiento un instante
## desde el despegue. El rebote con el stick neutro sale solo vertical y no lo usa.
@export var enemy_bounce_lock_time := 0.2
## PAUSA del rebote, la misma idea que `wall_slide_wall_jump_pause`: al apretar, el jugador queda
## quieto en el aire y el enemigo stuneado, y recién al vencer sale el impulso del jugador junto con
## el push del enemigo. Es la ventana para ELEGIR LA DIRECCION: sale hacia donde apunte el stick al
## vencer (neutro = recto hacia arriba). El lock cuenta desde el despegue.
## En cero sale instantáneo, con el stick del momento de apretar (que apunta al enemigo).
@export_range(0.0, 2.0, 0.01) var enemy_bounce_pause := 0.0
## Stun que aplica el rebote (poise, nunca daño). Es lo que le da derecho al push a desplazar al
## enemigo: `EnemyBase.push()` solo mueve si la reserva quedo quebrada, asi que sin esto el empujon
## se descarta entero. Null = el rebote no stunea y solo empuja a un enemigo ya stuneado o aereo.
@export var enemy_bounce_stun: StunSettings
## Reaccion opcional del enemigo al rebote. Null = sin reaccion.
@export var enemy_bounce_push: PushSettings

@export_group("Traversal bounce VFX")
## Estallido blanco que marca la liberacion de un wall jump, rebote de pared o enemy bounce.
@export var traversal_bounce_vfx: PackedScene
## Escala mundial del estallido. 1 = el tamano definido por la escena del VFX.
@export_range(0.1, 5.0, 0.05) var traversal_bounce_vfx_scale := 1.0

@export_group("Motor")
## Gravedad, en m/s² (negativa hacia abajo).
@export var gravity := -20.0
@export_group("Momentum")
## Segundos que tarda en drenarse un exceso equivalente a UNA move_speed, apoyado en el suelo.
## El drenaje es lineal: el doble de exceso tarda el doble de tiempo.
@export var momentum_bleed_seconds_per_unit := 3.0
## Techo DURO de la velocidad horizontal real (m/s): la que se ve en pantalla, ya sumados
## locomocion + momentum + slide. De aca no se pasa nunca. Es el knob que responde "que tan
## rapido puede ir el jugador"; `momentum_max_speed` es plomeria interna que techa solo el
## EXCESO. El dash queda exento (es dueño de su velocidad y corta antes). 0 = sin techo.
@export var max_speed := 45.0
## Techo del exceso acumulable (m/s), SIN contar la locomocion normal: la velocidad real que
## habilita es `move_speed + esto`. Encadenar rebotes compone: sin techo, diverge. Lo leen los
## bloques de launch para saber cuanta distancia pueden prometer, y el sprint lo escala. Para el
## techo que se ve en pantalla, ver `max_speed`.
@export var momentum_max_speed := 18.0
## Multiplicador del drenaje apoyado en el suelo. Es la referencia: dejarlo en 1.0.
@export_range(0.0, 1.0) var momentum_bleed_ground := 1.0
## Multiplicador del drenaje pegado a una pared. 0.5 = la pared te frena la mitad que el suelo.
@export_range(0.0, 1.0) var momentum_bleed_wall := 0.5
## Multiplicador del drenaje en el aire. 0.1 = el aire te frena una decima parte que el suelo.
@export_range(0.0, 1.0) var momentum_bleed_air := 0.1

@export_group("Stun")
## Duración del stun si la fuente no manda una propia, en segundos.
@export var default_stun_duration := 0.45

@export_subgroup("Poise")
# Mismo medidor que los enemigos (combat/poise.gd): los golpes comen poise y el stun entra
# cuando el acumulado supera la reserva. Diferencia clave: el player NO degrada — su escalera
# es un solo escalón, así que cada quiebre le vuelve a costar lo mismo al enemigo.
## Reserva de poise a romper para stunear al player. Subirla = aguanta más presión enemiga.
@export var poise_max := 6.0
## Poise extra mientras el player esté armado (hoy is_armored() es stub: queda listo para cuando exista).
@export var armor_poise_bonus := 6.0
## Drenaje del poise acumulado, en puntos por segundo. Alto = perdona más los golpes espaciados.
@export var poise_decay_per_second := 1.5
## Escalera de degradación tras cada quiebre. [1.0] = el player nunca degrada (siempre al 100%).
@export var poise_break_levels: Array[float] = [1.0]
## Segundos sin recibir golpes tras los que la reserva vuelve al 100%.
@export var poise_recovery_time := 20.0

# Fogonazo BLANCO del golpe que come poise sin quebrarlo: "me dieron, pero aguanté". Tercer color
# del lenguaje de impacto — amarillo = stuneado, rojo = hazard (SpikeWall), blanco = absorbido.
## Color del fogonazo del golpe absorbido.
@export var poise_chip_color := Color(1.0, 1.0, 1.0, 1.0)
## Emisión del fogonazo absorbido. Requiere el glow del WorldEnvironment para el bloom.
@export var poise_chip_emission_energy := 2.0
## Segundos que tarda en apagarse el fogonazo. Corto: es un destello, no un estado.
@export var poise_chip_time := 0.12
## Escala de gravedad durante el stun (1 = normal; menos = flota más en stuns aéreos).
@export_range(0.0, 2.0) var stun_gravity_scale := 1.0
## Frenado del empuje horizontal del stun PUSH (m/s²): qué tan rápido muere el rebote.
@export var stun_bump_decay := 3.5
## Color y emisión del mesh mientras el player está stuneado.
@export var stun_color := Color(1.0, 0.9, 0.15, 1.0)
## Intensidad de la emisión de stun. Requiere glow del WorldEnvironment para bloom.
@export var stun_emission_energy := 1.8

@export_group("Golpe recibido")
## Fogonazo BLANCO en todo golpe que te conecta (stuneado o no), a diferencia del chip que solo
## sale cuando aguantas.
@export var hit_flash_color := Color(1.0, 1.0, 1.0, 1.0)
## Brillo del fogonazo del golpe. Requiere el glow del WorldEnvironment para el bloom.
@export var hit_flash_energy := 3.0
## Segundos que tarda en apagarse el fogonazo.
@export var hit_flash_time := 0.18
## Particulas de sangre por golpe.
@export_range(0, 200, 1) var blood_amount := 22
## Color de la sangre.
@export var blood_color := Color(0.75, 0.02, 0.05, 1.0)
## Rapidez con la que sale disparada la sangre, en m/s.
@export var blood_speed := 5.0
## Segundos de vida de cada gota.
@export var blood_lifetime := 0.55
## Tamaño de cada gota, en metros.
@export var blood_size := 0.09

@export_group("Barra de escape")
## Barra que se llena con cada golpe recibido. Al llenarse te liberas del combo: sale el stun,
## recuperas el control y tienes invulnerabilidad un rato para huir (ver PlayerEscape).
## Cuanto aguanta la barra, en golpes ligeros (cada golpe llena `StunSettings.escape_fill`).
@export var escape_max_fill := 6.0
## Segundos sin recibir golpes antes de que la barra empiece a vaciarse.
@export var escape_decay_delay := 1.2
## Cuanto se vacia la barra por segundo, en golpes.
@export var escape_decay_per_second := 1.5
## Segundos de invulnerabilidad al escapar.
@export var escape_iframe_duration := 1.2
## Color y brillo del destello al escapar.
@export var escape_flash_color := Color(0.6, 0.95, 1.0, 1.0)
@export var escape_flash_energy := 4.0
## Recarga el doble salto y el airdash al escapar, para poder huir por el aire.
@export var escape_restores_air_resources := true

@export_group("Dodge")
## Si el golpe en curso ya pasó esta fracción (0-1), el dodge NO lo corta: se buferea
## y sale apenas termina. Antes del umbral, cancela el ataque y dashea ya.
@export_range(0.0, 1.0) var dodge_cancel_attack_threshold := 0.5
## Ventana de invulnerabilidad al empezar el dodge (i-frames), en segundos. Independiente
## de dash_duration: 0 = sin i-frames. No aplica a force_dash (dash ofensivo).
@export var dodge_iframe_duration := 0.1

@export_group("Dash")
## Distancia recorrida por el dash/dodge, en metros.
@export var dash_distance := 4.0
## Duración del dash, en segundos (velocidad = distancia / duración).
@export var dash_duration := 0.12
## Cuántos dodges seguidos se pueden encadenar EN EL SUELO antes de quedarse sin cargas.
## No aplica al aire: ahí manda `air_dash_max_charges`.
@export_range(1, 10, 1) var dash_max_charges := 3
## Cuántos dodges AÉREOS (empujones) entran en un mismo salto. Se reponen todos juntos al tocar piso
## y con los mismos restauradores de siempre (PlayerDash.restore_airdash).
@export_range(0, 10, 1) var air_dash_max_charges := 1
## Segundos sin dashear que hacen falta para recuperar TODAS las cargas de suelo de una vez.
## No hay cooldown entre dashes: el reloj se reinicia con cada dodge y recarga el pool entero.
@export var dash_charge_refill_delay := 0.5
## El dodge AÉREO no es un dash: es un empujón con la misma fuerza del wall jump pleno, hacia donde
## apunta el stick (sin stick, hacia adelante). Ángulo de salida sobre el horizonte, en grados.
@export_range(0.0, 90.0, 1.0) var airdash_push_angle := 15.0
## Saltar durante un dodge de SUELO (o apenas termina) no es un salto de piso: corta el dash y sale
## el mismo rebote de wall jump que el del landing roll, hacia el stick (sin stick, por el rumbo del
## dash). Apagado = el salto tras dash es el de siempre.
@export var dash_jump_enabled := true
## Fuerza del salto tras dash como porcentaje del wall jump pleno (`wall_slide_wall_jump_h_max` y
## `_v_max`, con sprint encima).
@export_range(0.0, 200.0, 1.0) var dash_jump_power_percent := 100.0
## Angulo de salida del salto tras dash sobre el horizonte, en grados (como landing_roll_jump_angle).
@export_range(0.0, 90.0, 1.0) var dash_jump_angle := 40.0
## Segundos despues de terminar el dodge en los que saltar todavia cuenta como salto tras dash.
@export_range(0.0, 1.0, 0.01) var dash_jump_grace := 0.12
## Fuerza del empujón aéreo como porcentaje del wall jump pleno (`wall_slide_wall_jump_h_max` y
## `_v_max`, con sprint encima). La distancia sale de acá: más fuerza, más lejos.
@export_range(0.0, 100.0, 1.0) var airdash_push_power_percent := 100.0
## Segundos que el jugador queda QUIETO en el aire entre apretar y salir empujado. En cero sale
## en el acto.
@export_range(0.0, 1.0, 0.01) var airdash_push_delay := 0.1
## Dónde nace el aro del empujón (el mismo del doble salto, pero parado mirando hacia la salida),
## relativo al jugador.
@export var airdash_push_vfx_offset := Vector3(0.0, 0.9, 0.0)
## Multiplicador de la duración del aro del empujón (el del doble salto no se toca). 1 = lo mismo
## que el doble salto; más alto, el aro tarda más en abrirse y desvanecerse.
@export_range(0.5, 10.0, 0.1) var airdash_push_vfx_duration_scale := 3.0
## Al dashear con momentum (bump) activo: multiplicador del momentum que ya traías.
@export var dash_bump_momentum_multiplier := 1.5
## Al dashear con momentum: cuánto aporta la velocidad propia del dash al bump resultante.
@export var dash_bump_dash_speed_multiplier := 1.0
## Tope de velocidad del bump ganado por dash + momentum (m/s).
@export var dash_bump_max_speed := 24.0
## Si el dodge hace daño cuando hay barra de meter disponible.
@export var dash_deals_damage := true
## Daño del golpe del dodge (con barra).
@export var dash_damage := 1.0
## Radio de la esfera de golpe que acompaña al dash, en metros.
@export var dash_hit_radius := 0.8
## Offset del hitbox del dash hacia adelante (en la dirección del dash), en metros.
@export var dash_hit_forward_offset := 0.8
## Offset vertical del hitbox del dash, en metros.
@export var dash_hit_vertical_offset := 0.6
## StunSettings del golpe del dodge (hoy: potencia 0, el dodge no stunea).
@export var dash_stun: StunSettings
## Estallido verde al aplicarse el bop de salida del bloque verde (empuje horizontal/vertical).
@export var dash_bop_burst_enabled := true
## Cantidad de motas del estallido de salida.
@export_range(0, 128, 1) var dash_bop_burst_amount := 24
## Velocidad de salida de las motas en m/s.
@export var dash_bop_burst_speed := 7.0
## Gravedad que tira las motas al piso tras estallar (m/s^2 del emisor).
@export var dash_bop_burst_gravity := 9.0
## Cuanto vive cada mota del estallido, en segundos.
@export_range(0.1, 3.0, 0.1) var dash_bop_burst_lifetime := 0.6
## Lado de cada mota del estallido en metros.
@export_range(0.01, 0.5, 0.01) var dash_bop_burst_size := 0.12

@export_group("Meter")
# Acá vive lo que el meter CUESTA, porque el gasto es del jugador. Lo que el meter GANA es de la
# fuente: cada golpe de arma trae `StunSettings.meter_gain_on_hit`; el bonus de kill queda en
# `WeaponTuning`, el Brazo usa `ArmTuning` y los bloques el export de su escena.
## Barras máximas de meter (hasta 5 con mejoras, futuro).
@export var meter_max_bars := 2
## Barras al empezar (arranca vacío; subir para testear ataques cargados).
@export var meter_start_bars := 0.0
## Costo del dash/dodge (en barras; 0.15 = 15% de una barra).
@export var meter_dash_cost := 0.15
## Costo del ataque cargado / sweet spot (en barras).
@export var meter_charged_cost := 1.0
## Ventana tras el cargado para que un kill cuente como kill especial, en segundos.
@export var meter_charged_kill_window := 0.6

@export_group("Parry defensivo")
## Duracion de la ventana de parry defensivo al apretar RT (`meter_button`), en segundos.
@export_range(0.01, 2.0, 0.01, "suffix:s") var parry_window_duration := 0.2
## Costo de meter al abrir la ventana de parry defensivo (en barras). Si el parry es efectivo, se
## devuelve entero (no gasta nada).
@export var meter_parry_cost := 0.3
## Ganancia de meter cuando el parry defensivo resulta efectivo (en barras, ademas de devolver el
## costo de apertura).
@export var meter_parry_gain := 0.1

@export_group("Meter Boost")
# Medidor 0-100 que premia la VARIEDAD (ver obsidian Gameplay/Combate/Meter Boost.md). Sube al
# CONECTAR, una vez por gesto, y escala por la "frescura" de ese gesto: repetir el mismo ataque
# rinde el piso; encadenar cosas distintas rinde entero. Al tope, todo el meter que ganes vale doble.
## Techo del medidor. Es la unidad en la que estan expresadas todas las ganancias de abajo.
@export var boost_max := 100.0
## Cuanto suma un golpe normal conectado (a frescura plena).
@export var boost_gain_normal := 2.5
## Cuanto suma un ataque cargado. Arranca igual que el RT a proposito; knob aparte para despegarlos.
@export var boost_gain_charged := 5.0
## Cuanto suma la variante RT de un tap direccional. Mismo valor que el cargado por default.
@export var boost_gain_rt := 5.0
## Cuanto suma un sweet spot. El gesto de mas destreza es el que mas paga: por encima de RT/cargado.
@export var boost_gain_sweet_spot := 9.0
## Cuanto suma un golpe del Brazo conectado.
@export var boost_gain_arm := 4.0
## Cuanto suma contragolpear a un enemigo en su ventana (parry). Mismo escalon que RT/cargado.
@export var boost_gain_parry := 5.0
## Cuanto suma devolver un proyectil enemigo (deflect). Mismo escalon que RT/cargado.
@export var boost_gain_deflect := 5.0
## Segundos que tarda un gesto ya usado en volver a valer su ganancia entera. Es la palanca madre
## de la mecanica: bajarlo permite maximizar alternando dos ataques; subirlo obliga a variar mas.
@export var boost_variety_recovery := 8.0
## Fraccion de la ganancia que rinde un gesto RECIEN usado (0.08 = 8%). Es el castigo por repetir:
## bajarlo hace que machacar el mismo boton no sume nada.
@export var boost_repeat_floor := 0.08
## Multiplicador del meter ganado con el boost al tope. Se expresa como el TOTAL que cobras, no como
## el extra: 2.5 = ganas un 150% mas de lo normal (lo tuyo mas metro y medio encima).
@export var boost_full_multiplier := 2.5
## Segundos sin un golpe FRESCO antes de que el boost empiece a caer. Corto a proposito: el medidor
## tiene que sentirse siempre queriendo bajar, y sostenerlo tiene que costar variedad continua.
@export var boost_idle_grace := 1.0
## Puntos de boost que se pierden por segundo una vez pasada la gracia. Lento pero constante: la
## presion se tiene que notar sin vaciar el medidor de golpe.
@export var boost_decay_per_second := 3.0
## Que tan fresco tiene que ser un golpe para POSTERGAR el decaimiento (0.4 = 40% de frescura).
## Debajo de esto el golpe suma su miseria pero no compra tregua, asi que repetir deja caer el
## medidor igual. Subirlo exige mas variedad para sostener el boost; bajarlo lo vuelve permisivo.
@export var boost_decay_pause_freshness := 0.4
## Cuanto se multiplica el decaimiento MIENTRAS estas conectando golpes gastados (3.0 = triple).
## Machacar tiene que ser PEOR que no hacer nada: quedarse quieto solo deja caer el medidor, pero
## insistir con el mismo gesto lo tira abajo. Con 1.0 repetir cae al mismo ritmo que estar quieto.
@export var boost_repeat_decay_scale := 2.5
## Cuanto se multiplica el decaimiento en el TOPE del medidor respecto al piso (1.5 = cae un 50%
## mas rapido en 100 que en 0, interpolado por el camino). Hace que lo alto sea resbaladizo sin
## castigar los tramos bajos: sostener 100 cuesta mas que sostener 30. Con 1.0 cae parejo.
@export var boost_decay_top_scale := 1.5
## Cuanto boost te saca el PRIMER golpe recibido, como fraccion del techo (0.2 = 20%). Los golpes
## encadenados suben de a este mismo escalon: 20%, 40%, 60%... (ver boost_damage_chain_window).
@export var boost_damage_penalty_step := 0.2
## Segundos desde el ultimo golpe recibido para que el siguiente cuente como ENCADENADO y castigue
## un escalon mas. Pasado esto, el castigo vuelve al primer escalon.
@export var boost_damage_chain_window := 2.0

@export_group("Input feel")
## Input durante animación se guarda esto y dispara en el primer frame libre (InputBuffer).
@export var input_buffer_time := 0.15
## Tap ejecuta al PRESS; si sigue presionado más que esto → hold (InputBuffer).
@export var input_hold_threshold := 0.18

@export_group("Lock-on")
## Rango máximo 3D para adquirir target (ex LockOnTargeting.maxRange).
@export var lock_max_range := 12.0
## Segundos que el hard lock aguanta con el target TAPADO por el mundo antes de soltarse. Perderlo
## de vista suelta el lock; esto solo evita que un rayo que roza una esquina lo corte en un frame.
## En 0 se suelta en el acto.
@export_range(0.0, 2.0, 0.05, "suffix:s") var lock_lost_sight_grace := 0.25
## Cono de adquisición del lock-on, en grados: distancia angular máxima al CENTRO DE PANTALLA
## (se mide desde la cámara, no desde el jugador — ver LockOn._best_camera_target). Cono circular,
## no separa horizontal de vertical. Referencia: el FOV vertical de la escena es 60, o sea que ~35
## ya cubre pantalla completa; más alto que eso deja de filtrar y lockea cosas fuera de cuadro.
@export var lock_half_angle := 35.0
## Tolerancia vertical del SNAP DE ATAQUE por encima/debajo del plano horizontal, en grados
## (enemigos aereos/GroundLocomotion en distinto nivel). Solo lo usa LockOn.nearest_in_cone; el
## lock-on ya no lo mira. En 90 queda desactivado de hecho (atan2 nunca lo supera).
@export var lock_vertical_half_angle := 35.0
## Cono horizontal del snap del golpe sin lock, en grados, medido desde el jugador contra su
## propio forward (ex LockOnTargeting.lockHalfAngle). Separado de `lock_half_angle` porque ese
## vive en el marco de la cámara: mezclarlos hacía que tunear el lock-on moviera el feel del golpe.
## Hoy lo usa solo el Brazo sin hard lock (LockOn.nearest_in_cone): angosto, pega solo si miras al
## enemigo; si no, el tap sigue de largo al interactuable o al filo.
@export var attack_snap_half_angle := 60.0
## Magnitud que debe alcanzar el stick horizontal de camara para cambiar de target.
@export_range(0.0, 1.0, 0.01) var lock_cycle_press_threshold := 0.6
## Magnitud por debajo de la cual el stick cuenta como neutral y permite otro cambio.
## Debe ser menor que `lock_cycle_press_threshold` para evitar rebotes cerca del umbral.
@export_range(0.0, 1.0, 0.01) var lock_cycle_release_threshold := 0.25
## Guardia contra un segundo gesto accidental al volver a neutral demasiado rapido.
@export_range(0.0, 1.0, 0.01) var lock_cycle_cooldown := 0.15
## Si es true, el reticle solo se muestra con armas afuera (el auto-aim del golpe
## y el snap de movimiento funcionan igual, tengan armas afuera o no).
@export var lock_require_weapons_out := true
## Offset vertical del reticle sobre la cabeza del enemigo.
@export var lock_reticle_height := 0.25

@export_group("Player glow")
## Emision constante del mesh del Player. Se aplica solo a su copia local del material toon.
@export var player_emission_color := Color.WHITE
## Intensidad HDR de la emision del mesh. 0 la apaga: el Player puede iluminar alrededor sin brillar.
@export_range(0.0, 4.0, 0.01) var player_emission_energy := 0.0
## Energia de la luz que el Player proyecta sobre piso, paredes y objetos cercanos.
@export_range(0.0, 8.0, 0.05) var player_glow_light_energy := 0.8
## Radio en metros de esa iluminacion ambiental. 0 la apaga.
@export_range(0.0, 12.0, 0.1) var player_glow_light_range := 4.0

@export_group("Combat")
## Cuánto duran las "armas afuera" tras el último ataque (gatilla el lock-on, batch 6).
@export var weapons_out_duration := 3.0
## Ángulo de la pose de descanso del arma guardada, en grados.
@export var inactive_weapon_angle := 75.0
## Velocidad de giro al cambiar el arma entre pose activa y de descanso (grados/s).
@export var weapon_pose_rotate_speed := 720.0

@export_group("Hitstop")
## Duración del hitstop, en frames (a 60 Hz reales), cuando un golpe de arma conecta con un enemigo.
## Frena el juego ENTERO, Player incluido. 0 lo apaga. Pegarle a una pared o a un objeto no frena nada.
@export_range(0, 60, 1, "suffix:frames") var hitstop_hit_frames := 2
## Hitstop del EMPUJAR (push) a un enemigo: frames que arranca ANTES de que salga el push. El juego
## se congela, el push sale adentro del congelado y el enemigo sale despedido al soltarse. Solo se
## puede anticipar el push programado del gesto (`enemy_push_at`); un golpe que conecta con el push
## ya armado se empuja en el acto y su hitstop dura antes + despues, arrancando en ese instante.
## Si golpe y push se pisan, gana el que termina mas tarde: los hitstops no se suman.
@export_range(0, 60, 1, "suffix:frames") var hitstop_push_before_frames := 4
## Frames que el hitstop del push sigue DESPUES de que el push salio.
@export_range(0, 60, 1, "suffix:frames") var hitstop_push_after_frames := 6
## Velocidad del juego a lo largo del hitstop. X = avance del hitstop (0 = el impacto, 1 = el final),
## Y = escala de tiempo (0 = quieto, 1 = velocidad normal). La de fábrica arranca quieta y vuelve
## exponencialmente. Sin curva, quieto todo el hitstop (corte seco).
@export var hitstop_curve: Curve
## Pausas del Brazo: frames que el juego entero queda QUIETO (corte seco, sin `hitstop_curve`) justo
## cuando termina la carga de la cuerda, antes de que el brazo salga disparado. Una por tipo de
## cuerda; 0 la apaga. Ver PlayerArmGrab._charge_pause_frames.
## Columpio: la cuerda al filo deslizando una pared (arma el columpio al llegar).
@export_range(0, 60, 1, "suffix:frames") var hitstop_arm_swing_frames := 2
## Agarre holdeando L1: la cuerda al filo (ledge grab) y a los interactuables.
@export_range(0, 60, 1, "suffix:frames") var hitstop_arm_hold_frames := 6
## Tap de empujon: la cuerda del tap de L1 que te tira hacia el filo o la caja.
@export_range(0, 60, 1, "suffix:frames") var hitstop_arm_tap_frames := 4
## Enemigos: la cuerda del golpe al enemigo (tambien la que falla y se queda corta).
@export_range(0, 60, 1, "suffix:frames") var hitstop_arm_enemy_frames := 4

@export_group("Smoke FX")
## Velocidad horizontal mínima (m/s) a partir de la cual el jugador deja humo al correr.
## Solo aplica en el suelo; el look vive ENTERO en el emisor RunSmoke — nadie lo tinta en runtime.
@export var run_dust_min_speed := 1.5
## Cuánto dura la ráfaga de humo al ARRANCAR a correr sin sprint. Correr normal no deja humo todo el
## trayecto: lo suelta al despegar y se corta, así el humo dice "arranqué" en vez de "me estoy
## moviendo". 0 lo apaga del todo fuera del sprint.
@export_range(0.0, 2.0, 0.05, "suffix:s") var run_dust_burst_duration := 0.35
## Metros de avance entre pisadas: cada vez que el jugador recorre esta distancia en el suelo suelta
## el puff chico del emisor StepSmoke. Se mide en DISTANCIA y no en tiempo para que la cadencia
## acelere sola con la velocidad (sprint incluido) en vez de desincronizarse. 0 apaga las pisadas.
@export_range(0.0, 8.0, 0.1, "suffix:m") var run_step_smoke_distance := 2.0
## Velocidad de CAÍDA mínima (m/s) para que el aterrizaje levante polvo (emisor LandSmoke). Por
## debajo no sale nada: bajar un bordillo o un escalón no es un impacto y no debería anunciarse.
@export_range(0.0, 40.0, 0.5, "suffix:m/s") var land_smoke_min_fall_speed := 8.0

# SILUETAS DEL SPRINT (ver visual/mesh_afterimages.gd). El resto de su look vive en su propio
# .tres — acá solo queda CUÁNDO arrancan, que es lo único que depende del nivel de sprint.
#
# Heredó el umbral de la cinta del sprint, que ocupaba este mismo lugar y se eliminó el 2026-08-14
# (las siluetas la reemplazan; ver Sprint y Afterimages en la bóveda).
## Nivel de sprint (0-1) a partir del cual el Player deja siluetas. Por debajo no sale ninguna, así
## trotar no las dispara: son la señal visual de que el sprint ya está cargado.
@export_range(0.0, 1.0, 0.05) var sprint_afterimages_min_level := 0.35
@export_group("Traversal burst FX")
# ESTALLIDO RADIAL (visual/vfx_radial_burst.tscn): corona de puas alrededor de un centro vacio +
# chispas disparadas en domo. Marca el ARRANQUE de una habilidad, no un impacto: por eso es radial
# y no tiene direccion.
#
# El COLOR no se tunea desde aca: vive en el gradiente de la escena del efecto (su extremo pinta
# tanto las puntas como las chispas). El estallido del push NO esta aca sino en el arma
# (WeaponTuning.push_vfx_scene): sale sobre el enemigo empujado, no sobre el jugador.
## Estallido al gastar el doble salto. Vacio = sin estallido (queda solo la estela de motas).
@export var double_jump_burst_vfx: PackedScene
## Tamano del estallido del doble salto. Multiplica la escala guardada en la escena.
@export_range(0.1, 6.0, 0.05) var double_jump_burst_vfx_scale := 1.4
## Donde sale, relativo al jugador. A los pies: el doble salto empuja DESDE ahi.
@export var double_jump_burst_vfx_offset := Vector3(0.0, 0.15, 0.0)

@export_group("Dash air hit float")
## Hold del jugador cuando el hitbox del dash ofensivo conecta en el aire (request_float). duration 0
## = sin hang; fall_scale 0 = hold total, 0.15 = deriva lenta. Ver combat/floater.gd.
@export var dash_air_hit_floater: FloaterSettings

@export_group("Air charge float")
## Cargar en el aire cuelga al jugador con un Floater (mismo primitivo que el resto). Reemplaza al
## viejo freno de caida escalonado: ya no hay "desgaste" por uso, cada carga aerea abre la misma
## ventana. El desgaste queda como idea futura del Floater. duration 0 = cargar en aire no sostiene;
## fall_scale 0 = hold total, 0.15 = deriva lenta (como el air stall). Ver combat/floater.gd.
@export var air_charge_floater: FloaterSettings

@export_group("Animacion")
## Cuadros por segundo a los que se MUESTREA el maniqui del player (stop-motion) y, con el, sus
## emisores de humo (RunSmoke, PushSmoke, WallSlideSmoke, StepSmoke, LandSmoke): un solo reloj para
## todo el personaje, ver PlayerAnimationController._sync_smoke_stop_motion. El juego sigue
## corriendo a su framerate: lo unico que cambia es cada cuanto se recalcula la pose del esqueleto,
## asi que la animacion salta de pose en pose en vez de interpolar suave (el look escalonado de
## Direccion de Arte). No altera la duracion de ningun clip ni la ventana de dano de un golpe: el
## arma sigue midiendo su tiempo aparte. 12 = cine de animacion, 24 = apenas perceptible,
## 0 = apagado (interpolacion suave frame a frame, comportamiento historico).
@export_range(0.0, 60.0, 1.0) var animation_fps := 0.0

@export_group("Animacion Llucho")
## Clips del braced en el filo (Hanging_Idle, Braced_Hang_Shimmy_*): altura de la pelvis sobre la
## raiz (m) a la que se lleva el frame 0 de cada clip al importarlo. Mixamo los trae a alturas
## distintas entre si; con esto todos dejan las manos donde las dejaba el clip viejo, asi que
## ledge_hang_visual_drop y el IK siguen valiendo. Subirlo sube el cuerpo respecto del filo.
@export_range(-1.0, 2.0, 0.005) var ledge_clip_pelvis_height := 0.455
## Igual, hacia adelante (m, + = hacia la pared). Mas negativo aleja el cuerpo de la pared.
@export_range(-1.0, 1.0, 0.005) var ledge_clip_pelvis_forward := -0.235
## Doble salto con el stick hacia atras (Run_To_Flip en vez de Front_Twist_Flip): producto punto
## entre el stick y la velocidad horizontal por debajo del cual cuenta como "hacia atras".
@export_range(-1.0, 0.0, 0.05) var run_to_flip_back_dot := -0.5
## Velocidad horizontal minima (m/s) que hay que traer hacia adelante para que salga Run_To_Flip.
@export_range(0.0, 20.0, 0.1) var run_to_flip_min_speed := 2.0
## Colgado del Brazo: cambio de largo de la cuerda (m/s) desde el que se ve Rope_Climb.
@export_range(0.0, 5.0, 0.05) var hang_climb_min_speed := 0.2
## Colgado del Brazo: velocidad del vaiven (m/s) desde la que empieza el balanceo.
@export_range(0.0, 10.0, 0.05) var hang_swing_min_speed := 1.0
## Segundos por debajo de hang_swing_min_speed antes de volver a Hanging. Tiene que pasar el
## instante quieto de cada extremo del pendulo, o el balanceo se cortaria en cada vuelta.
@export_range(0.0, 3.0, 0.05) var hang_swing_settle_time := 0.6
## Colgado del Brazo el maniqui se alinea con la cuerda girando alrededor de las manos: segundos que
## tarda en seguir el angulo (al agarrarse y cuando la cuerda cambia de golpe). 0 = al instante.
@export_range(0.0, 1.0, 0.01) var hang_rope_align_blend_time := 0.08

@export_group("Mover maintain_animation")
## Segundos que se mantiene visible la animacion del ataque despues de terminar un Mover con
## `maintain_animation` prendido. Deja que capas inferiores (aire, locomocion) corran y
## reemplacen la pose despues de este tiempo. Si vale 0, usa swing_time del arma en su lugar.
@export_range(0.0, 2.0, 0.05) var maintain_animation_duration := 0.3

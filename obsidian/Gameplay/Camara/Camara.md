---
title: Camara
tags:
  - egoist
  - gameplay
  - sistema
  - camara
status: active
system_status: E2
hito: H1
---

# Camara

Camara en perspectiva que sigue al jugador con damping, mas rotacion horizontal controlada por
stick dentro de un rango acotado. No incluye el occlusion fade (vive aparte, ver
[[Occlusion Fade de Camara]] en Traversal) ni el lock-on (ver [[Lock On]] en Combate).

## Implementado en Godot

| Pieza | Modulos | Estado | Nota |
|---|---|---|---|
| Follow + rotacion por stick | `CameraRig` (`visual/camera_rig.gd`) | E4 | Esta nota |
| Tuning | `CameraTuning` (`data/camera_tuning.gd`, instancia `data/camera_tuning.tres`) | E4 | Esta nota |

## Órbita manual de juego

El tuning principal activa `manual_orbit` para ajustar la inclinación y mantenerla al soltar
el stick. El eje vertical está invertido. Con teclado se usa **Q/E** y **↑/↓**. Los encuadres
automáticos de wall slide, viaje colgado, giro en tubo y lanzamientos recuperan el pitch base de
30° con el suavizado del seguimiento. En lock-on se conserva el ajuste vertical del jugador.
La cámara mantiene un margen sobre el suelo debajo del jugador. Las paredes y otros
obstáculos se recortan con la oclusión.

**El Terrain3D nunca se atraviesa** (con o sin órbita manual): la cámara se queda siempre
`terrain_clearance` metros por encima del terreno. La altura se lee del mapa de alturas del
Terrain3D y no de la física, porque su colisión es dinámica y el rayo de piso solo mira por
debajo de los pies del jugador. Con el jugador en un valle y la cámara detrás de una loma, la
cámara antes se metía adentro. Se mide el punto de la cámara y cuatro puntos a esa misma
distancia alrededor, para que una ladera empinada no entre por el near plane. *(2026-11-25,
pendiente de probar jugando)*

## Cámara libre de depuración

**F6** entra en vuelo libre desde el encuadre actual. El juego sigue activo y el mando
controla al jugador, que permanece visible. **WASD** desplaza la cámara, el ratón gira la
vista, **Espacio** sube, **Shift** baja y **Ctrl** acelera. **F6** o **Esc** recupera la
cámara normal y los controles de teclado del jugador. **F3** libera el cursor mientras
el menú está abierto.

## Comportamiento

- **Follow**: la camara persigue al `target` (fallback al grupo `"player"` si el export
  llega null) a una posicion calculada por `pitch`/`center_yaw`/`distance` sobre el target,
  con lerp suavizado por `damping`. Igual que antes, la proyeccion (orto/perspectiva) la
  decide la `Camera3D` hija, `CameraRig` no la pisa.
- **Rotacion horizontal**: el jugador mueve la camara a izquierda/derecha con el stick
  derecho (acciones `camera_left`/`camera_right`, con fallback de teclado Q/E). El yaw real
  usado en el follow es `center_yaw + offset`; `offset` gira libre (360°, sin clamp) a
  `yaw_speed` grados/seg mientras el input supera `input_deadzone`, y se queda donde el
  jugador la dejo — no hay recentrado automatico.
- **Centro por area**: `center_yaw` hoy es un valor fijo del tuning (45°, igual que antes de
  esta tarea). "La posicion central varia por area" queda pendiente — falta un mecanismo
  (marcador de zona que le escriba `center_yaw` a `CameraRig` al entrar el jugador). Ver
  Pendiente mas abajo.
- **Detras de donde te mandan** (`snap_behind`): cuando algo lanza al jugador en una direccion
  que el no eligio, la camara se pone detras de esa direccion para que vea hacia donde va antes
  de llegar. Solo mueve el yaw — la posicion la interpola el follow con su damping — y va siempre
  por el camino corto. Acepta una **duracion**: en 0 se planta de una, que es como lo pide el
  [[Bloques|bloque de traversal]] al activar launch/dash (ahi el envion es instantaneo y hay que ver
  el destino ya). La **esquina del Brazo** (`ArmCurvePrism`, ver [[brazo-interactuables|Interactuables
  del Brazo]]) le pasa **lo que dura su recorrido**, asi que el giro reparte los 70° a lo largo del
  arco y termina justo cuando el codo te suelta, en vez de cortar al enganchar. El **riel**
  (`ArmRailGrab`) lo usa al soltarte: durante el viaje dibuja una camara propia del riel y, al
  volver a esta, la planta de una mirando hacia donde miraba la del riel, junto con
  `snap_position()` (el proximo frame la pone en su lugar de seguimiento sin el viaje amortiguado),
  para que el deslizamiento de vuelta llegue a un encuadre quieto con el mismo angulo (ver
  [[brazo-interactuables|Interactuables del Brazo]]).
  Mientras dura, el giro manda sobre el stick, igual que el encuadre de pared y el viaje colgado.
  El lateral se abre siempre hacia el mismo lado, salvo que la pieza pida `nearest_side`: ahi se
  toma el de menos giro entre los dos, que encuadran la misma direccion espejada. Hoy ninguna pieza
  lo pide. *(2026-08-30)*
- **Giro en tubo**: al **engancharte** a un `ArmSpinBar` la camara se planta detras del rumbo con el
  que te tiraste al tubo, en el plano del giro (`camera_turn_seconds` de la pieza): queda del lado
  del que viniste, mirando hacia donde te balanceas, llegues por arriba o por abajo del eje. Sin
  rumbo util (llegaste casi quieto) mira hacia el tubo desde el lado del que te agarraste. Del tubo
  se sale adelante o atras por ese plano, asi que **al soltarte ya mira la salida y no gira de
  nuevo**. *(2026-10-13, pendiente de probar jugando)* Ademas, mientras girás:
  - **Mira el tubo**: el punto de mira deja de ser el jugador y pasa al **eje del tubo**, asi que el
    cuerpo da vueltas dentro del cuadro. Seguir el cuerpo haria girar el encuadre con el, que marea
    y no deja leer la vuelta.
  - **Se aleja**: el encuadre se abre por `camera_zoom_out`, que declara **la pieza** y no el
    `CameraTuning` — cuanto conviene abrirse depende del radio de la vuelta y del espacio que la
    rodea, y eso cambia tubo por tubo. Sirve con las dos proyecciones: en ortogonal escala el `size`
    de la camara, en perspectiva la distancia del rig.
  Las dos entran y salen juntas a lo largo de `spin_focus_blend_time` y **nunca cortan**: al soltarte
  se queda el ultimo eje y el blend hace el regreso.
- **Reposicionamientos que no leer como movimiento** (`absorb_teleport`): el enganche asistido del
  wall slide acerca al jugador hasta un metro de golpe (`PlayerWallSlide._snap_to_box_wall`) y ese
  metro no lo recorrio. La camara se lo come, pero **repartido** en `wall_slide_snap_absorb_time`
  segundos en vez de en un frame: asi acompana el tiron en vez de cortar. En 0 vuelve a ser el corte
  seco. *(2026-08-28)*
- **Ladeo en wall slide**: mientras deslizas, la camara se ladea (roll) `wall_slide_roll_degrees`
  (30°) con la parte de arriba de la imagen hacia AFUERA de la pared; negativo la ladea hacia la
  pared. Entra al engancharte y se endereza al soltarte en `wall_slide_roll_seconds` (0.2 s), con
  entrada y salida suaves. El roll va en la `Camera3D` hija, no en el rig, para que el `look_at` del
  rig no lo borre (igual que el shake). El lado sale de donde queda la pared en pantalla; con la
  pared casi de frente se sostiene el ultimo lado, y si cambia de lado el ladeo cruza suave.
  *(2026-12-09, pedido de Tutupa, pendiente de probar jugando)*
- **Pisadas en wall run**: corriendo por la pared, la imagen se MECE de lado a lado
  `wall_slide_step_sway_degrees` (2°) al compas del clip de carrera: un ida y vuelta por ciclo del
  clip, que son dos pisadas. El pivote es el **borde de abajo** de la imagen, al centro
  (`wall_slide_step_pivot` = 1; 0 = el centro de la imagen): abajo queda quieto y arriba va y viene.
  La camara gira sobre su eje de vista y se corre lo justo para que el pivote no se mueva; la altura
  del pivote sale del encuadre (medio `size` en ortogonal, medio alto visible a la distancia del
  jugador en perspectiva). *(Primero fue un corrimiento lateral sin giro; Tutupa pidio el pivote
  abajo, 2026-12-09)* La fase la da `PlayerAnimationController.wall_run_step_phase()` (la
  posicion del clip `WallRun_During`), asi sigue la cadencia aunque el clip se acelere con la
  rapidez del slide. `wall_slide_step_phase_offset` corre el vaiven dentro del ciclo para que cada
  extremo caiga en la pisada. Bajando por la pared (sin correr) no hay pisadas. Va en la `Camera3D`
  hija, sumado al shake; entra y sale en `wall_slide_roll_seconds`. *(2026-12-09, pedido de Tutupa,
  pendiente de probar jugando)*
- **FOV a velocidad de landing roll**: cuando el jugador alcanza `PlayerTuning.landing_roll_min_speed`
  en horizontal o `PlayerTuning.landing_roll_min_fall_speed` en caida (el mismo umbral que
  `PlayerLandingRoll` y [[Trail de Viento Corporal]]), el FOV sube gradualmente
  `roll_speed_fov_bonus_percent` (+5 %) en `roll_speed_fov_blend_seconds` (0.2 s) con curva suave, y
  vuelve al base en el mismo tiempo al bajar de velocidad. Se multiplica junto al FOV de sprint y al
  pulso de parry dentro de `_update_sprint_fov()`. *(2026-12-09, pedido de Tutupa, pendiente de probar
  jugando)*
- **Encuadre del viaje colgado**: colgado de un `ArmGrabPoint` que se esta MOVIENDO —el que lleva
  una [[Plataformas Moviles|plataforma movil]], por ejemplo— el stick deja de rotar la camara y el
  yaw se planta a `grab_travel_yaw_offset` grados del **rumbo del viaje**. Con 0 la camara iria
  detras y el recorrido se hundiria hacia el fondo de la pantalla; con 90 lo verias de perfil puro.
  Con los 70 de default el viaje cruza el cuadro en diagonal, que es lo que deja leer a la vez hacia
  donde vas y cuanto te falta.
  Funciona **en cualquier direccion**: el rumbo sale de la velocidad real del punto, asi que un tramo
  en diagonal encuadra su diagonal. Lo que no puede expresar es un viaje VERTICAL puro — subir o
  bajar a plomo no tiene rumbo horizontal que encarar, y ahi el encuadre se sostiene donde quedo.
  El lado hacia el que se abre se elige al arrancar (el que exige menos giro desde donde ya estaba la
  camara) y **no se revisa mas**: revisarlo haria saltar la camara de un lado al otro en cada extremo
  de una plataforma que va y vuelve. Por debajo de `grab_travel_min_speed` el angulo se sostiene, asi
  que las pausas en los extremos no devuelven la camara al stick. Al soltarse el stick vuelve a
  mandar desde donde la camara quedo, sin salto.
  **Solo el cuelgue**: girando de un tubo, de una esquina o de la cuerda del columpio, el recorrido
  lo resuelve el `snap_behind` de la pieza y la camara no persigue nada mientras dura.
  *(aprobado jugando, 2026-08-24)*
- **El columpio no se sigue, se despide**: colgado de la cuerda (ver [[Ledge Grab]] > Saltar sin
  soltar la cuerda) la camara no encuadra nada — se queda donde estaba y el stick sigue mandando. El
  arco DA VUELTAS: cualquier encuadre que persiga su rumbo gira con el y se lee como que la camara
  nunca termina de mostrar nada, y plantarla en la salida del salto tapa el resto del recorrido.
  Colgado no hay una direccion que valga la pena mostrar.
  Esa direccion recien existe **al soltarse**, y ahi va el unico movimiento: un `snap_behind` hacia
  la tangente con la que salis, corrido `ledge_swing_exit_camera_offset` y repartido en
  `ledge_swing_exit_camera_seconds` (los dos en `ArmTuning`, no en `CameraTuning`: son de esa
  mecanica y no del encuadre generico). Con el offset en 0 queda justo en el lado opuesto al rumbo.
  Despues no sigue nada. *(2026-09-04)*
- **Encuadre de wall slide**: mientras el jugador esta pegado a una pared (ver
  [[Wall Slide y Wall Jump]]) el stick deja de rotar la camara y el yaw se calcula desde la
  normal del muro, corrido `wall_slide_yaw_offset` grados hacia el lado que el jugador va
  dejando atras — la pared queda en diagonal y se ve a lo largo del carril en vez de tenerla
  plana de frente. El angulo se abre solo hacia `wall_slide_vertical_yaw_offset` (90° =
  camara sobre la linea de la pared, encuadre 2D) segun cuan vertical sea el movimiento sobre
  el muro: recorrido lateral usa el angulo base, caida seca el vertical, y entre medio mezcla
  continua. El lado sale de la velocidad a lo largo de la pared; sin rumbo todavia (caida seca
  recien enganchada) se elige el que exige menos giro desde donde ya estaba la camara. Por
  debajo de `wall_slide_motion_min_speed` el encuadre se sostiene quieto. En paredes curvas el
  yaw sigue la normal frame a frame. Al soltarse la camara queda donde quedo y el stick vuelve
  a mandar. El lock-on tiene prioridad: lockeado manda el encuadre de combate. *(2026-07-19)*
- **Foco en agarres del Brazo (wall slide)**: mientras el jugador esta en wall slide, la camara
  hace un **recorrido completo hacia el agarre que tiene por delante en esa misma pared**: arranca
  detras del jugador con el angulo normal de pared y termina **detras del objeto**, mas de frente,
  con los dos en cuadro. Es informacion de traversal, no decoracion: te muestra a donde podes ir
  antes de que puedas llegar. Ver [[brazo-interactuables]].
  Tres movimientos gobernados por una sola **proximidad** (0 al entrar en `wall_focus_range`, 1
  encima del objeto, con smoothstep para que no pegue un tiron al aparecer):
  - **Punto de mira**: se corre de vos hacia el agarre, de `wall_focus_weight_far` a
    `wall_focus_weight_near`. Como el rig se planta a distancia fija de ese punto, la camara se
    **traslada** con el — no gira sobre si misma. Topado en metros por `wall_focus_max_offset`,
    que es lo que garantiza que el jugador no quede fuera de pantalla en el tramo del medio (a
    media distancia el objeto todavia esta lejos y el peso ya subio; un tope en fraccion no
    alcanzaria, porque lo que importa es cuantos metros te descentra).
  - **Angulo**: se cierra desde el del wall slide (`wall_slide_yaw_offset`, ya mezclado con el
    vertical) hasta `wall_focus_yaw_offset`. Es lo que pone la camara de frente al final para que
    entren los dos; sin esto la camara se desplazaba pero quedaba clavada de canto.
  - **Distancia**: de `distance` a `wall_focus_distance` — la camara se acerca en el mismo gesto.
  **El candidato no se autoriza por nivel**: sale de la normal del muro y de la velocidad del
  jugador, asi que poner el objeto en la pared es todo el trabajo de diseno — no hay angulo de
  camara que programar muro por muro. Es el mas cercano de los que estan hacia donde vas, con tres
  filtros: dentro de `wall_focus_range`, a menos de `wall_focus_plane_margin` del plano de **esa**
  pared (descarta agarres cercanos en linea recta pero de otro muro) y no mas de
  `wall_focus_back_tolerance` metros por detras tuyo — la tolerancia no es cero porque en una caida
  por la pared el rumbo apunta hacia abajo y un agarre a tu misma altura daria casi cero, quedando
  descartado justo el que queres ver. Con histeresis: una vez elegido se sostiene con rango
  ampliado, para que el foco no se apague en el frame en que le pasas al lado y lo vas a agarrar.
  El tope vertical usa la misma cuenta que el lock-on (el ancla mide **siempre** la altura del
  jugador, el foco se corre despues), si no un agarre alto dejaria el ancla arriba y al soltar la
  pared el jugador quedaria fuera del tope con el ancla ya congelada. El foco se resuelve **antes**
  que el yaw de pared, porque el yaw depende de la proximidad; al reves iria un frame atrasado.
  El lock-on sigue teniendo prioridad. *(2026-08-18)*
  **Este recorrido es solo de camara**: el rig lleva un yaw de CONTROL aparte del suyo
  (`CameraRig.control_forward`), que se queda en el angulo del carril mientras el foco se desvia. El
  stick de movimiento se lee contra ese, no contra la orientacion real de la camara — si no, girar
  hacia el agarre cambiaria lo que significa cada direccion del stick y el jugador se iria girando
  solo, arrastrando con el la mira del [[Brazo]]. Fuera del encuadre de pared los dos yaws son el
  mismo. El foco de evento si mueve el control, como cualquier giro normal.
- **Seguimiento vertical con tope**: la camara sigue al target en Y solo dentro de
  `vertical_follow_limit` metros desde la ultima altura "asentada" (`CameraRig._vertical_anchor`,
  que se re-ancla mientras el target esta dentro del tope). Pasado el tope el jugador sale de cuadro
  en vertical (sube/baja) en vez de que la camara lo persiga — pensado para tramos donde se sube
  mucho de golpe (Brazo, launcher). El ancla mide **siempre** la altura del jugador, tambien con
  lock activo: el encuadre lockeado hereda el desplazamiento resultante en vez de anclarse al punto
  de mira, que con un target alto arrastraria el encuadre hacia arriba. Fuera del tope el ancla no
  queda fija: cede hacia el jugador a `vertical_recover_speed` m/s — y solo lo que sobra del tope,
  nunca lo adelanta ni cruza de lado — asi un tramo corto se frena igual pero una caida sostenida
  recupera el encuadre. `vertical_recover_speed = 0` deja el tope sin retorno;
  `vertical_follow_limit <= 0` lo desactiva por completo (sigue siempre).
  `CameraVerticalZone` (`visual/camera_vertical_zone.gd`, Area3D en capa jugador) apila un tope
  distinto por area via `CameraRig.push_vertical_limit`/`pop_vertical_limit` (grupo `"camera_rig"`);
  zonas anidadas usan la mas reciente. *(2026-07-19)*
- **FOV de sprint**: al cobrar un boost de sprint el FOV se abre un pulso proporcional al bonus
  (`sprint_fov_bonus` del `PlayerTuning`), con entrada seca (`sprint_fov_impact_seconds`) y salida
  mas lenta (`sprint_fov_release_seconds`). Encadenar otro boost antes de que se apague reinicia el
  pulso (`sprint_fov_retrigger_reset_seconds`) para que cada impacto se lea aunque el sprint ya
  estuviera pleno. Mientras dura un block boost el FOV sigue la barra restante en vez del pulso. Es
  feedback visual puro: no toca la mecanica de sprint.
- **Altura manual**: `camera_up`/`camera_down` corren la camara en Y sin mover el punto de mira
  (`manual_height_offset`, topado por `manual_height_limit`). Al soltar el input, si el jugador
  sigue quieto `manual_height_return_delay` segundos, la camara vuelve sola al encuadre base a
  `manual_height_return_speed`. Compatible con lock-on y con el foco de pared (se suma encima).
- **Latigazo al agarrar** (`grab_whip_*`): al engancharte a un `ArmGrabPoint` el agarre te frena en
  seco; la camara sigue la inercia de ese frenazo saliendo hacia donde ELLA venia yendo
  (`_follow_heading`, no la direccion del jugador) y vuelve. Ida corta y seca
  (`grab_whip_out_seconds`), regreso largo (`grab_whip_return_seconds`) — esa asimetria es lo que
  se lee como latigazo y no como un paneo. El alcance escala con la velocidad de llegada, entre
  `grab_whip_min_distance`/`grab_whip_max_distance` segun `grab_whip_min_speed`/`grab_whip_max_speed`.
  No dispara en los tubos (`ArmBar`): ahi no hay frenazo, seguis en movimiento colgado.
- **Shake**: `CameraRig.add_trauma()`/`request_shake()` acumulan trauma (0-1, tope 1, aditivo) que
  decae solo (`shake_decay`, exponencial: la duracion no depende de la fuerza del pedido) y se
  aplica como ruido Simplex a la posicion LOCAL de la `Camera3D` hija (nunca al rig, para no
  realimentar el damping). `shake_amplitude` es la base en metros; cada fuente pide un porcentaje de
  eso — hoy `WeaponBase._on_hit` pide `shake_attack_hit_strength` al conectar un golpe, y
  `AttackGlue._push_target` pide `shake_push_strength` (o `shake_push_empowered_strength` si el
  golpe salio potenciado por RT/cargado/sweet spot) al empujar a alguien, jugador incluido.
- **Snap de yaw** (`yaw_snap_steps`): si es mayor a 0, el stick deja de rotar libre y salta de a
  `360/yaw_snap_steps` grados por pulsacion (0 = giro libre, como antes). Al soltar lock-on o wall
  slide la camara vuelve sola a la esquina mas cercana.
- **Foco de evento**: `CameraRig.focus_on_node(node, travel_seconds, hold_seconds)` te muestra algo
  del mundo que acaba de responderte y vuelve sola. **La camara no viaja hasta el objeto: GIRA en
  torno al jugador** hasta quedar de espaldas a el, que es lo que lo pone en el centro de la
  pantalla, entrando por el fondo. El punto de mira nunca deja al jugador, asi que no sale del cuadro
  y no hay ida y vuelta que esperar — el gesto se lee como "la camara giro para mostrarte que
  prendiste", no como "la camara se fue para alla".
  Solo toca el **yaw**: distancia, pitch y damping son los de siempre. El giro sale por el camino
  corto, asi que un objeto a tus espaldas no manda la camara a dar la vuelta larga. El yaw del foco
  se MEZCLA contra el normal (stick o encuadre de pared) en vez de reemplazarlo, asi que al apagarse
  la camara vuelve sola a donde el stick la habia dejado, sin tiron.
  El giro es por TIEMPO, no por velocidad angular — media vuelta dura lo mismo que corregir unos
  pocos grados — y la espera recien corre una vez llegado, asi el sosten es el que se pidio y no se
  lo come el giro. Sigue al NODO, no a una posicion: si el objeto se mueve mientras lo miras, el
  encuadre lo acompaña. Durante un lock-on no aplica (manda el enemigo).
  Lo dispara hoy la [[Plataformas Moviles|plataforma movil]] al prenderse; `clear_event_focus()` lo
  corta antes de tiempo. Es distinto del foco de pared: ese sale de la geometria y no lo pide nadie,
  este lo dispara un sistema puntual y tiene principio y fin. *(2026-08-24)*

## Input

Acciones nuevas en `project.godot`:

| Accion | Gamepad | Teclado (fallback para probar sin control) |
|---|---|---|
| `camera_left` | Stick derecho, eje X negativo | Q |
| `camera_right` | Stick derecho, eje X positivo | E |

## Tuneables (`camera_tuning.tres`)

> [!warning] Tabla vs `.tres`
> Los valores "Default" de abajo son los del script (`data/camera_tuning.gd`); el `.tres` solo
> guarda lo que alguien ya toco. Confirmar siempre contra `data/camera_tuning.tres` antes de asumir
> que algo esta tuneado — un campo ausente ahi corre con el default del script sin que se note.

| Campo | Rol |
|---|---|
| `pitch` | Inclinacion fija. Default 30 |
| `center_yaw` | Yaw de reposo (centro de la rotacion libre). Default 45 |
| `distance` | Distancia camara-target en modo libre. Default 18 |
| `target_height` | Altura (m) sobre el origen del jugador a la que apunta la cámara (pecho/cuello; 0 = pies), aplicada en cámara libre y lock-on. Default 1.5 |
| `damping` | Suavizado del follow de posicion. Default 5 |
| `terrain_clearance` | Metros que la cámara se mantiene sobre el Terrain3D. También es el radio en el que se mide la ladera. Default 0.5 |
| `orthographic_size` | Tamano vertical del encuadre ortogonal (zoom); 0 = conserva el `size` de la `Camera3D` de la escena. Default 0 |
| `event_zoom_blend_time` | Segundos de entrada y salida del zoom de evento que pide un gesto con `CameraRig.request_zoom(source, distancia, altura_de_mira)`: lleva la camara a esa distancia, libre o en lock-on, y sube el punto de mira desde los pies. Hoy lo pide el Stab_State de la [[Espada]] (10 m, pelvis a 1.0 m). Default 0.2 |
| `yaw_snap_steps` | Posiciones equidistantes a las que salta el stick; 0 = giro libre, N = salto de `360/N` grados por pulsacion (ej. 4 = esquinas isometricas). Default 0 |
| `yaw_speed` | Velocidad de giro mientras se sostiene el stick (grados/seg) en modo libre, sin recentrado. Default 90 |
| `input_deadzone` | Zona muerta del eje del stick. Default 0.2 |
| `manual_height_limit` | Cuanto puede subir/bajar la camara en Y con `camera_up`/`camera_down` sin mover el punto de mira. Default 4 |
| `manual_height_speed` | Velocidad (m/s) del ajuste manual de altura. Default 6 |
| `manual_height_return_delay` | Segundos quieto antes de que la altura manual vuelva sola al encuadre base. Default 1 |
| `manual_height_return_speed` | Velocidad (m/s) con que la altura manual recupera el encuadre base. Default 12 |
| `sprint_fov_impact_seconds` | Duracion de la apertura de FOV al cobrar sprint. Default 0.16 |
| `sprint_fov_release_seconds` | Duracion del regreso a FOV normal al soltar. Default 0.22 |
| `sprint_fov_retrigger_reset_seconds` | Cierre rapido a FOV base al encadenar otro bloque antes de reabrir. Default 0.07 |
| `lock_focus_weight` | Con lock activo, cuanto se corre el punto de mira del jugador hacia el target (0=jugador, 1=target). Default 0.5 |
| `lock_zoom_min_distance` / `lock_zoom_max_distance` | Con lock activo, rango de distancia de la camara (zoom in/out) segun separacion jugador-target (ver [[Lock On]]). Default 10 / 20; en `camera_tuning.tres` 9 / 18 (2026-11-10: el maximo era 31 y con el enemigo lejos la camara se iba demasiado atras; aprobado jugando) |
| `lock_zoom_near_separation` / `lock_zoom_far_separation` | Separacion (metros) que mapea a `lock_zoom_min_distance`/`lock_zoom_max_distance`. Default 3 / 15 |
| `vertical_follow_limit` | Tope en metros del seguimiento vertical (<=0 = sin tope). Default 10 |
| `vertical_recover_speed` | Velocidad (m/s) con que el encuadre vuelve a alcanzar al jugador pasado el tope. 0 = tope sin retorno. Default 8 |
| `wall_slide_frame_enabled` | Interruptor del encuadre de wall slide; false deja el yaw como lo dejo el jugador. Default true |
| `wall_slide_yaw_offset` | Grados desde la normal con recorrido lateral. 0 = detras del jugador con la pared de frente; 90 = pared de canto. Default 45 |
| `wall_slide_vertical_yaw_offset` | Grados desde la normal con movimiento vertical seco (90 = vista 2D). Igualarlo a `wall_slide_yaw_offset` desactiva la apertura. Default 90 |
| `wall_slide_motion_min_speed` | Rapidez (m/s) sobre la pared por debajo de la cual el encuadre se sostiene quieto. Default 1 |
| `wall_slide_yaw_damping` | Suavizado con que la camara se acomoda al encuadre de pared. Default 4 |
| `wall_slide_snap_absorb_time` | Segundos en los que se reparte el tiron del enganche asistido del wall slide; 0 = se lo come en un frame (corte seco). Default 0.2 |
| `wall_slide_roll_degrees` | Ladeo (roll) en wall slide, arriba de la imagen hacia afuera de la pared; negativo = hacia la pared; 0 = sin ladeo. Default 30 |
| `wall_slide_roll_seconds` | Lo que tarda el ladeo en entrar y en enderezarse, con smoothstep (tambien el vaiven de pisadas). Default 0.2 |
| `wall_slide_step_sway_degrees` | Grados que la imagen se mece de lado a lado con las pisadas del wall run; 0 = sin vaiven. Default 2 |
| `wall_slide_step_pivot` | Pivote del vaiven: 1 = borde de abajo de la imagen, 0 = centro. Default 1 |
| `wall_slide_step_phase_offset` | Corre el vaiven dentro del ciclo del clip (0..1) para que cada extremo caiga en la pisada. Default 0 |
| `wall_focus_enabled` | Interruptor del foco en agarres del Brazo durante wall slide. Default true |
| `wall_focus_range` | Desde cuantos metros la camara EMPIEZA a detectar el agarre (solo filtro de candidato, no gobierna la velocidad del recorrido). Default 30 |
| `wall_focus_travel_min_distance` | Piso en metros de la distancia de referencia del recorrido; evita que un agarre enganchado a quemarropa haga el barrido entero en dos frames. Default 6 |
| `wall_focus_weight_far` / `wall_focus_weight_near` | Cuanto se corre el punto de mira hacia el agarre al arrancar / al terminar el recorrido (0.5 = punto medio entre los dos). Default 0.0 / 0.5 |
| `wall_focus_yaw_offset` | Angulo (grados desde la normal) con que **termina** el encuadre; 0 = perpendicular a la pared, centrada sobre los dos. Signo decide de que lado si no es 0. Default 0 |
| `wall_focus_settle_fraction` | Que fraccion final del recorrido ya corre con el encuadre de llegada plantado, en vez de seguir girando hasta el ultimo metro. Default 0.45 |
| `wall_focus_distance` | Piso de distancia de la camara ya encima del agarre; se aleja mas si hace falta para que entren los dos (`wall_focus_fit_margin`). Default 10 |
| `wall_focus_fit_margin` | Aire alrededor de jugador+agarre al calcular cuanto tiene que alejarse la camara para que entren los dos (1.0 = pegados al borde). Default 1.3 |
| `wall_focus_back_tolerance` | Metros por detras del jugador que un agarre sigue contando como "hacia donde voy". Default 5 |
| `wall_focus_plane_margin` | Cuanto puede despegarse el objeto del plano de la pared y seguir contando como de esa pared. Default 3.5 |
| `wall_focus_blend_speed` | Que tan rapido entra y sale el efecto (de apagado a pleno en 1/valor segundos). Default 2 |
| `grab_travel_frame_enabled` | Interruptor del encuadre del viaje colgado. false = colgado de algo que viaja manda el stick, como siempre. Default true |
| `grab_travel_yaw_offset` | Angulo entre el rumbo del viaje y la camara. 0 = detras (el viaje se hunde al fondo), 90 = perfil puro. Default 30 |
| `grab_travel_min_speed` | m/s desde los que el viaje cuenta como viaje. Por debajo el angulo se sostiene. Default 0.5 |
| `grab_travel_yaw_damping` | Que tan rapido la camara llega al angulo del viaje. Default 3 |
| `grab_travel_override_hold` | Segundos que el stick sigue mandando tras el ultimo toque antes de que la camara vuelva sola al angulo del viaje. Default 1 |
| `spin_focus_blend_time` | Segundos que tarda el foco en pasar del jugador al eje del tubo (`ArmSpinBar`) al engancharte, y en volver al soltarte; el zoom del tubo viaja con el. 0 = corte seco. Default 0.35 |
| `grab_whip_enabled` | Interruptor del latigazo al engancharte a un `ArmGrabPoint`. Default true |
| `grab_whip_min_speed` / `grab_whip_max_speed` | Rapidez de llegada (m/s) entre la que el latigazo crece de piso a maximo. Default 4 / 18 |
| `grab_whip_min_distance` / `grab_whip_max_distance` | Metros que se corre la camara llegando lento / a fondo. Default 0.4 / 2.5 |
| `grab_whip_out_seconds` | Duracion de la ida (corta y seca — la asimetria con el regreso es lo que se lee como latigazo). Default 0.12 |
| `grab_whip_return_seconds` | Duracion del regreso (largo, sin apuro). Default 0.8 |
| `shake_enabled` | Interruptor general del temblor de camara. Default true |
| `shake_amplitude` | Metros de corrimiento con el trauma al 100%; cada fuente pide un porcentaje de esto. Default 4 |
| `shake_frequency` | Hz del ruido del temblor; mas alto = vibracion mas nerviosa. Default 20 |
| `shake_decay` | Velocidad de apagado del trauma (exponencial); gobierna la DURACION, no cambia con la fuerza. Default 8 |
| `shake_attack_hit_strength` | % de `shake_amplitude` que pide un golpe de arma al conectar. Default 0.02 |
| `shake_push_strength` | % de `shake_amplitude` que pide cualquier push al empujar a alguien (tambien si te empuja a vos). Default 0.05 |
| `shake_push_empowered_strength` | % de `shake_amplitude` cuando el push sale potenciado (RT/cargado/sweet spot). Default 0.08 |

## Pendiente

> [!success] Aprobado jugando (2026-08-27)
> Todo el bloque de abajo (follow, wall slide, foco en agarres, viaje colgado, foco de evento,
> shake, latigazo, altura manual, FOV de sprint) paso playtest de Tutupa. Lo que queda son ajustes
> finos de numeros, no dudas de si la mecanica funciona — coherente con E4 (`system_status`): "solo
> bugs", no feel sin probar.

- Centro por area: definir el mecanismo (zona/trigger) que varie `center_yaw` segun donde
  este el jugador. Unico pendiente de diseno real, no de tuning.
- **Decidir si usar `yaw_snap_steps`**: hoy en 0 (giro libre). Si Areas termina pidiendo lectura
  por esquinas isometricas fijas, este campo ya esta implementado para eso.
- Afinar numeros si hace falta: `yaw_speed`, `wall_slide_yaw_damping`, `vertical_recover_speed`,
  `wall_focus_*` (rango, fit margin), `grab_travel_yaw_offset`/`grab_travel_yaw_damping`,
  `shake_*_strength`/`shake_decay`/`shake_frequency`, `grab_whip_*`, `manual_height_*`,
  `sprint_fov_*`. Ninguno esta guardado todavia en `camera_tuning.tres` — corren con el default
  del script hasta que se toque uno con el juego parado.
- Verificar el foco en un agarre montado sobre un muro real fuera del spawn (los `ArmInteractable`
  del nivel de prueba hoy estan sueltos, no pegados a una pared).

## Relacionado

- [[Wall Slide y Wall Jump]]
- [[Occlusion Fade de Camara]]
- [[Lock On]]
- [[Traversal]]
- [[Combate]]

---
title: Camara
tags:
  - egoist
  - gameplay
  - sistema
  - camara
status: active
system_status: E3
hito: H1
---

# Camara

Camara isometrica que sigue al jugador con damping, mas rotacion horizontal controlada por
stick dentro de un rango acotado. No incluye el occlusion fade (vive aparte, ver
[[Occlusion Fade de Camara]] en Traversal) ni el lock-on (ver [[Lock On]] en Combate).

## Implementado en Godot

| Pieza | Modulos | Estado | Nota |
|---|---|---|---|
| Follow isometrico + rotacion por stick | `CameraRig` (`visual/camera_rig.gd`) | E3 | Esta nota |
| Tuning | `CameraTuning` (`data/camera_tuning.gd`, instancia `data/camera_tuning.tres`) | E3 | Esta nota |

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
  que el no eligio, la camara se planta detras de esa direccion para que vea hacia donde va antes
  de llegar. Solo mueve el yaw — la posicion la interpola el follow con su damping — asi que
  acompana el viaje en vez de cortar de un encuadre a otro. Lo usan el [[Bloques|bloque de
  traversal]] al activar launch/dash y la **esquina del Brazo** (`ArmCurvePrism`, ver
  [[brazo-interactuables|Interactuables del Brazo]]) al enganchar: el codo dobla demasiado rapido
  como para descubrir la salida al terminarlo.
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

## Input

Acciones nuevas en `project.godot`:

| Accion | Gamepad | Teclado (fallback para probar sin control) |
|---|---|---|
| `camera_left` | Stick derecho, eje X negativo | Q |
| `camera_right` | Stick derecho, eje X positivo | E |

## Tuneables (`camera_tuning.tres`)

| Campo | Rol |
|---|---|
| `pitch` | Inclinacion isometrica fija |
| `center_yaw` | Yaw de reposo (centro de la rotacion libre) |
| `distance` | Distancia camara-target en modo libre |
| `damping` | Suavizado del follow de posicion |
| `yaw_speed` | Velocidad de giro mientras se sostiene el stick (grados/seg), libre y sin recentrado |
| `input_deadzone` | Zona muerta del eje del stick |
| `lock_focus_weight` | Con lock activo, cuanto se corre el punto de mira del jugador hacia el target (0=jugador, 1=target) |
| `lock_zoom_min_distance` / `lock_zoom_max_distance` | Con lock activo, rango de distancia de la camara (zoom in/out) segun separacion jugador-target (ver [[Lock On]]) |
| `lock_zoom_near_separation` / `lock_zoom_far_separation` | Separacion (metros) que mapea a `lock_zoom_min_distance`/`lock_zoom_max_distance` |
| `vertical_follow_limit` | Tope en metros del seguimiento vertical (<=0 = sin tope). Default 10 |
| `vertical_recover_speed` | Velocidad (m/s) con que el encuadre vuelve a alcanzar al jugador pasado el tope. 0 = tope sin retorno. Default 8 |
| `wall_slide_frame_enabled` | Interruptor del encuadre de wall slide; false deja el yaw como lo dejo el jugador |
| `wall_slide_yaw_offset` | Grados desde la normal con recorrido lateral. 0 = detras del jugador con la pared de frente; 90 = pared de canto. Default 45 |
| `wall_slide_vertical_yaw_offset` | Grados desde la normal con movimiento vertical seco (90 = vista 2D). Igualarlo a `wall_slide_yaw_offset` desactiva la apertura. Default 90 |
| `wall_slide_motion_min_speed` | Rapidez (m/s) sobre la pared por debajo de la cual el encuadre se sostiene quieto. Default 1 |
| `wall_slide_yaw_damping` | Suavizado con que la camara se acomoda al encuadre de pared. Default 4 |
| `wall_focus_enabled` | Interruptor del foco en agarres del Brazo durante wall slide. Default true |
| `wall_focus_range` | Desde cuantos metros la camara empieza a mostrar el agarre. Muy por encima del `interaction_radius` del objeto a proposito: se lo quiere ver mucho antes de poder agarrarlo. Default 30 |
| `wall_focus_weight_far` | Cuanto se corre el punto de mira hacia el agarre al entrar en rango (0 = detras del jugador). Default 0.2 |
| `wall_focus_weight_near` | Lo mismo ya encima del objeto (1 = la camara mira al agarre). Que sea mayor que `_far` es lo que hace el recorrido. Default 1.0 |
| `wall_focus_yaw_offset` | Angulo (grados desde la normal) con que **termina** el encuadre, detras del objeto. Igualarlo a `wall_slide_yaw_offset` deja el angulo quieto y solo desplaza. Default 30 |
| `wall_focus_max_offset` | Tope en **metros** de cuanto puede alejarse el punto de mira del jugador. 0 = sin tope. Default 8 |
| `wall_focus_distance` | Distancia de la camara ya encima del agarre. Menor que `distance` = se acerca. Default 10 |
| `wall_focus_back_tolerance` | Metros por detras del jugador que un agarre sigue contando como "hacia donde voy". Default 5 |
| `wall_focus_plane_margin` | Cuanto puede despegarse el objeto del plano de la pared y seguir contando como de esa pared. Default 3.5 |
| `wall_focus_blend_speed` | Que tan rapido entra y sale el efecto (de apagado a pleno en 1/valor segundos). Default 2 |

## Pendiente

- Tunear jugando: `yaw_speed` de la rotacion libre y si la falta de recentrado se siente bien.
- Tunear jugando el encuadre de pared: `wall_slide_yaw_damping` (transicion lateral↔2D) y si el
  90° pleno aplana demasiado la lectura de profundidad. *(pendiente de probar)*
- Tunear jugando `vertical_recover_speed`: cuanto tiempo aguanta el jugador fuera de cuadro en una
  caida larga antes de que la camara ceda. *(pendiente de probar)*
- **Tunear jugando el foco en agarres — TODO el bloque `wall_focus_*` esta sin aprobar.** Ninguno
  de esos valores paso por prueba: son defaults puestos al escribirlo, y el `.tres` todavia no los
  tiene guardados (corren con el default del script hasta que se toque uno con el juego parado).
  Lo que hay que resolver jugando: si el recorrido de 70° a 30° se lee como un pan o como un
  latigazo, si `wall_focus_max_offset` 8 alcanza para no perder al jugador en el tramo del medio,
  y si `wall_focus_range` 30 es demasiado anticipo. *(pendiente de probar)*
- **Verificar el foco en un agarre montado sobre un muro real.** Los `ArmInteractable` del nivel
  hoy estan sueltos cerca del spawn, no pegados a una pared, asi que no pasan el filtro de
  `wall_focus_plane_margin` y el efecto no llega a dispararse. *(pendiente)*
- Centro por area: definir el mecanismo (zona/trigger) que varie `center_yaw` segun donde
  este el jugador.

## Relacionado

- [[Wall Slide y Wall Jump]]
- [[Occlusion Fade de Camara]]
- [[Lock On]]
- [[Traversal]]
- [[Combate]]

---
title: Floor Slide
tags:
  - egoist
  - gameplay
  - sistema
  - traversal
status: active
system_status: E2
hito: H1
---

# Floor Slide

Deslizamiento de suelo del player. Modulo inyectable hermano de [[Wall Slide y Wall Jump|wall slide]]
(`PlayerFloorSlide`, nodo hijo `FloorSlide` del player), con **tres vias de entrada** que comparten
toda la maquinaria y se diferencian solo en que dispara cada una:

| Via | Entra cuando | Para que |
|---|---|---|
| **Por plataforma** | se pisa una `FloorSlideSurface` con su `.tres` | hielo y toboganes: la plataforma decide |
| **Por exceso de velocidad** | se toca suelo por encima de `momentum_slide_enter_speed` (`PlayerTuning`) | el **regulador**: devuelve al jugador a `move_speed` sin frenarlo de golpe |
| **Por pendiente** | se toca suelo mas empinado que `min_slope_angle` | **tobogan natural**: desliza la ladera acelerando hasta que deja de ser pendiente |

La plataforma tiene prioridad: si hay superficie bajo los pies manda su tuning. *(2026-08-04)*

## Regulador por exceso de velocidad

Evita salir disparado tras encadenar impulsos. Su tuning es `data/momentum_slide.tres`, asignado al
export `momentum_tuning` del nodo `FloorSlide` (null = sin regulador; el exceso solo se drena por
`momentum_bleed_*`).

- **Umbral de entrada**: `momentum_slide_enter_speed` en `PlayerTuning` (grupo **Floor slide**),
  velocidad horizontal en m/s. El `min_enter_speed` de `momentum_slide.tres` no se lee: el resto de
  ese `.tres` (friccion, techo, volante) sigue mandando. *(2026-11-24)*

- **Solo actua en suelo.** En el aire no interviene, y se re-engancha cada vez que se toca piso por
  encima del umbral: saltar pausa el regulador, no lo esquiva.
- Al enganchar **consume el `bump_velocity`**: el slide pasa a ser dueño del horizontal, asi no
  quedan dos frenos actuando sobre la misma velocidad (ver [[Momentum y Bump]]).
- **Suelta** al bajar a `move_speed`, o al umbral de entrada si ese quedo mas bajo — un umbral por
  debajo de `move_speed` engancha y corta en el frame siguiente, que se ve igual que no entrar nunca.
  Para que el regulador regule, el umbral va **por encima** de `move_speed`.
- Saltar durante el slide conserva `jump_momentum_keep` de la velocidad que se lleva **en ese
  momento**, ya frenada — no el pico de entrada.

## Desliz por pendiente

Antes, el suelo mas empinado que 45 grados (`floor_max_angle`) no era de nadie: no era piso para pararse ni
pared para el wall slide (que solo toma `|normal.y| <= 0.2`, ~78 grados o mas), y el jugador solo caia. Ahora
esa franja desliza. Tuning: `data/slope_slide.tres`, en el export `slope_tuning` del nodo `FloorSlide`
(null = se cae como antes). *(2026-11-17)*

- **Entra solo**, sin boton: tocar con el mundo una superficie entre `min_slope_angle` y pared. Arranca
  con la velocidad de llegada proyectada sobre la ladera, **caida incluida**: caer sobre una pendiente
  ya te pone a deslizar con lo que traias. Absorbe el `bump_velocity` (el slide es dueño del movimiento).
  Parado en piso pisable, rozar la base de un cerro no lo arranca.
- **Acelera cuesta abajo** por el plano de la ladera: `slope_accel` por el seno de la inclinacion (mas
  empinado = mas rapido), techo `max_speed` = **35**. Mientras desliza manda tambien la vertical.
- **Stick**: solo corre el slide de costado (`steer_control`/`steer_accel`); no frena ni sube.
  El encare sigue el rumbo del slide.
- **Fin de la ladera**: cuando deja de haber pendiente (coyote de 0.12 s para los baches del terreno).
  Si llegas a piso **no salis corriendo: mantenes el desliz** con toda la rapidez, mismo humo y animacion,
  y frena con `flat_friction` hasta `move_speed`; recien ahi volves a correr. En pendientes suaves la
  gravedad sigue empujando cuesta abajo. El stick solo gira el rumbo (no acelera ni frena). Caerse de un
  borde vuelca el exceso como momentum; otra ladera lo vuelve a tomar. Si la ladera termina en el aire,
  el exceso sale como momentum y la caida se conserva. *(2026-11-17)*
- **Pegado a la ladera**: ademas de la presion contra el plano, si el cuerpo se separa (terreno que
  curva hacia abajo, velocidad alta) un **snap** lo baja hasta 1 m a lo largo de la normal. El floor snap
  del motor no actua en superficies de mas de 45 grados. *(2026-11-17)*
- **Saltar = [[Wall Slide y Wall Jump#Wall Bounce|Wall Bounce]] contra la ladera**
  (`PlayerFloorSlide.request_slope_bounce`). El golpe visual sale **al apretar**; la pausa
  (`wall_bounce_pause`) la cumple el propio slide, **seguis deslizando pegado** y recien al vencer despega
  (`PlayerWallSlide.fire_slope_bounce`): reflexion de como venias, potencia del Wall Bounce (sube con la
  velocidad), sus locks y el [[Trail de Calor]]. No pide el stick hacia la pared. No gasta el doble salto.
  Si la ladera se acaba durante la pausa, el rebote sale en ese momento. Durante el lock del rebote la
  ladera no te vuelve a enganchar.
- **Humo**: nodo `SlopeSlideSmoke` del player (mismo material que `WallSlideSmoke`), en los pies contra la
  ladera mientras dura el slide de pendiente.
- Animacion: los mismos clips del floor slide (`floor_slide.is_sliding` sigue en true).

`min_slope_angle` (knob de `FloorSlideTuning`, solo lo lee esta via): bajarlo de 45 hace deslizar
tambien pendientes que hoy se caminan.

## Rol al aterrizar (por debajo del slide)

Escalón intermedio entre aterrizar normal y el regulador. Modulo hermano `PlayerLandingRoll`
(nodo `LandingRoll` del player), mismo contrato `setup(body)` y las mismas dos fases. *(2026-10-07)*

**Solo rueda con el stick hacia adelante**: dentro de `landing_roll_stick_max_angle` (60°) del rumbo horizontal con el que aterrizas (cayendo casi a plomo, del frente del personaje). Sin stick, o apuntando a otro lado, se aterriza normal (`PlayerLandingRoll._stick_forward`). Falta que Tutupa lo pruebe jugando. *(2026-10-19)*

| Velocidad horizontal al tocar piso | Resultado |
|---|---|
| < `landing_roll_min_speed` (apenas sobre `move_speed`) | aterrizaje normal (`NinjaJump_Land`) |
| entre ese umbral y `momentum_slide_enter_speed` | **rol** |
| ≥ `momentum_slide_enter_speed` | floor slide (manda el slide, el rol no entra) |

- **Tambien por caida**: si la velocidad de caida al tocar piso pasa `landing_roll_min_fall_speed`, rueda
  aunque el horizontal no llegue (pasa uno u otro umbral). Intensidad = la mayor entre la del horizontal
  y la de la caida (`landing_roll_min_fall_speed` → `landing_roll_max_fall_speed`). Cayendo casi a plomo
  rueda hacia el stick; sin stick, hacia donde encaras. *(2026-10-12)*
- **Solo en el aterrizaje** (AIRBORNE → suelo), no al correr. El techo es `momentum_slide_enter_speed`
  (`PlayerFloorSlide.momentum_enter_speed()`), asi el rango queda pegado al slide si se tunea.
- **Distancia** de `landing_roll_min_distance` a `landing_roll_max_distance` (2-4 m), lineal segun
  donde cayo la velocidad dentro del rango (o la caida, la que de mas). Dura `landing_roll_duration` en linea recta por el rumbo de
  llegada: dueño del horizontal y del encare, y consume el `bump_velocity` como el slide.
- **Salto desde el rol = wall jump, no salto de piso.** Sale por `PlayerWallSlide.launch_from_support`
  (el mismo rebote del agarre y del airdash) hacia el stick; sin stick, por el rumbo del rol. Potencia
  de `landing_roll_jump_power_min_percent` a `_max_percent` del wall jump pleno
  (`wall_slide_wall_jump_h_max`/`_v_max`, con sprint), misma proporcion que la distancia; toda la
  fuerza sale a `landing_roll_jump_angle` sobre el horizonte. Como todo wall jump: impulso en
  `bump_velocity`, lock de input `wall_slide_wall_jump_lock_time`, no gasta el doble salto. Rodando
  **no hay carga**: el salto queda **en cola**. Un corte externo (stun, dash...) lo descarta. *(2026-10-08)*
- **Punto de salida** del salto en cola: `landing_roll_jump_release_point` (0-1 de la duracion del rol).
  1 = al terminar el rol; 0.8 = le corta el ultimo 20 %. Pedido pasado ese punto, sale al toque. *(2026-10-08)*
- Rodar fuera de un borde vuelca la velocidad del rol como momentum. Stun / dash / mover / agarre lo
  cortan como al slide.
- **Salida en slide**: si el rol termina en el piso sin salto en cola y su velocidad
  (`landing_roll_*_distance / landing_roll_duration`) llega a `momentum_slide_enter_speed`, le pasa esa
  velocidad al regulador (`PlayerFloorSlide.engage_momentum`) y se sale patinando hasta `move_speed`
  en vez de corriendo. Hace falta porque el rol pisa el horizontal del Player cada frame y el regulador
  nunca ve su velocidad. Por debajo del umbral se sale corriendo como siempre. *(2026-12-07, falta que
  Tutupa lo pruebe jugando)*
- **Animacion**: clip `Roll` de UAL1 (el del esquive enemigo), estirado para durar
  `landing_roll_duration`. Capa propia en el controlador, entre slide y aire; reemplaza al Land.

Knobs en `PlayerTuning`, grupo **Landing roll**.

## Como se marca una plataforma

Se le agrega un nodo hijo **`FloorSlideSurface`** al cuerpo de la plataforma (StaticBody3D u otro
cuerpo de mundo), con un **`FloorSlideTuning` (.tres)** asignado en su export `tuning`. Cada
plataforma puede llevar su propio `.tres` para ser mas o menos resbaladiza sin tocar codigo — eso es
lo que hace el slide "por plataforma" literal. Sin ese nodo (o sin tuning), la plataforma no desliza.

`PlayerFloorSlide` busca el `FloorSlideSurface` entre los hijos del collider de suelo real bajo el
jugador tras `move_and_slide` (filtra colisiones con `normal.y > 0.5` = suelo, no pared).

## Modelo

Una sola formula cubre hielo y rampa: el termino de pendiente se calcula desde la normal del suelo,
que en plataforma plana es vertical y se anula solo.

- **Enganche**: tocar suelo con velocidad horizontal ≥ `min_enter_speed` (sobre una
  `FloorSlideSurface`, o en cualquier suelo si hay regulador). Mientras desliza, el modulo es el
  **dueño del horizontal** del jugador (reemplaza la locomocion normal), igual que el wall slide
  manda mientras esta pegado.
- **Pendiente** (`slope_accel`, tope `max_speed`): empuja cuesta abajo segun la inclinacion. En plano
  no hace nada → queda hielo puro.
- **Friccion** (`friction`): cuanto frena el slide por si solo. 0 = hielo (no frena nunca).
- **Volante** (`steer_control` 0-1 + `steer_accel`): cuanto puede redirigir el input la direccion del
  slide. 0 = cero control (te llevan la velocidad y la pendiente), 1 = el input arrastra el slide
  hacia el a `move_speed`.
- **Salir**: se acaba la plataforma, se despega o se frena por debajo del enganche → el **exceso**
  sobre `move_speed` se vuelca como `bump_velocity` (ver [[Momentum y Bump]]) para no frenar de golpe;
  de ahi lo drena el modelo de momentum normal. Stun / dash / launch / bump lo cortan en seco (sin
  arrastre, esos setean su propio momentum).

## Wall jump / salto desde el slide

Saltar desde el floor slide **conserva `jump_momentum_keep`** (0-1) de la velocidad del slide como
momentum aereo: 0 = el salto sale limpio, 1 = te llevas todo el slide al aire. Es el knob que pediste
para elegir con cuanto te quedas al saltar.

## Animacion

Usa los mismos tres clips que el wall slide (`Slide_Start` → loop → `Slide_Exit`), derecho sobre el
forward normal del player en vez de acostado contra la pared. Detalle de clips en [[Player]].

## Tuning

`FloorSlideTuning` (`data/floor_slide_tuning.gd`). Instancias: `data/floor_slide_ice.tres` (hielo por
plataforma), `data/momentum_slide.tres` (el regulador) y `data/slope_slide.tres` (pendientes). Knobs: `min_enter_speed` (no en el regulador: ahi manda `PlayerTuning.momentum_slide_enter_speed`), `max_speed`,
`slope_accel`, `friction`, `steer_control`, `steer_accel`, `jump_momentum_keep`, `min_slope_angle` y `flat_friction` (solo pendientes). Todos con comentario
`##` de tooltip en el inspector; los valores vigentes viven en los `.tres`, no en esta nota.

## Verificacion

Probe de regresion headless: `world/floor_slide_probe.tscn` (plataforma plana de hielo, lanza al
player con momentum y cuenta transiciones del estado de slide + frames deslizando). Cubre la via por
plataforma; el regulador todavia no tiene probe propio.

## Pendiente / deferido

- Feedback visual por plataforma (glow/particulas): deferido hasta el 2º caso real (regla de 2); hoy
  la plataforma puede reaccionar leyendo `floor_slide.is_sliding`.
- Rampas reales en `test_scene` + un `.tres` de rampa (hoy el ejemplo es hielo plano).

## Relacionado

- [[Wall Slide y Wall Jump]]
- [[Momentum y Bump]]
- [[Movimiento Base]]
- [[Bloques]]
- [[Traversal]]

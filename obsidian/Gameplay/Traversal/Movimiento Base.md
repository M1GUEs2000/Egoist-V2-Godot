---
title: Movimiento Base
tags:
  - egoist
  - gameplay
  - sistema
  - traversal
status: active
system_status: E3
hito: H1
---

# Movimiento Base

Movimiento terrestre principal del jugador.

## Implementado en Godot

- `Player`
- `PlayerLocomotion`

## Responsabilidad

- Leer input direccional y convertirlo en velocidad sobre el plano del mundo.
- Mantener la locomocion base separada de acciones especiales como dash, launcher, stun o wall slide.
- Dejar que `Player` orqueste el estado general, mientras `PlayerLocomotion` resuelve la decision fina de movimiento.
- Subir automaticamente bordillos de hasta `ground_step_height` (0.5 m actual) cuando el player esta en suelo real. Las pendientes no cuentan como bordillos: el `floor_snap_length` del `CharacterBody3D` mantiene el contacto con suelo real hasta 0.6 m por debajo y se amplia solo durante un step-up para apoyar sobre el bordillo. Solo escala colisiones de `World`: enemigos, paredes altas, saltos e impulsos conservan su comportamiento normal.

## Salto dirigido y control aereo

El salto normal y el doble salto son una parabola calculada, no una fuerza vertical manual. En suelo, al presionar se mide el hold; al soltar, `jump_min_apex_height` / `jump_max_apex_height` y `jump_hold_time` determinan la altura. Si se mantiene más allá del hold máximo, la carga queda en el máximo hasta soltar. En aire, el doble salto es siempre un tap inmediato con `jump_max_apex_height`. Como la altura se conoce antes del despegue, `jump_duration` calcula una unica velocidad inicial y una gravedad constante para todo el arco. El impulso horizontal se deriva de esa misma fuerza vertical mediante `jump_forward_impulse_ratio`. El avance solo existe si habia input direccional al despegar: sin input el salto es recto hacia arriba.

`jump_control_release_percent` decide cuando se libera el control sobre el tiempo total del arco: 0 = al despegar, 100 = al aterrizar. Desde ese punto el input puede frenar, girar o llevar al personaje a los lados con `jump_post_release_air_control_scale`, una fraccion de la aceleracion aerea normal. Sin input, conserva el avance base hacia el aterrizaje. La correccion del jugador puede cambiar ese aterrizaje previsto. *(2026-07-21, pendiente de probar jugando)*

El avance horizontal puede frenarse suavemente al pasar por la cuspide con `jump_apex_slowdown_strength` y `jump_apex_slowdown_window_percent`. La curva cosenoidal no tiene esquinas al entrar o salir del freno; el sistema compensa la velocidad antes y despues de esa ventana, por lo que sin input conserva tanto la distancia como la duracion configuradas.

> [!note] Saltar suelta los locks del stick
> Todo salto propulsado (piso y doble salto) suelta el `lock_movement` que dejan los especiales de la Espada (0.4 s de `swing_time`), igual que ya soltaba el lock del launch de bloque. Ese lock pone en 0 la inercia aerea cada frame: si sobrevivia al despegue, el doble salto tras el push de tap adelante + Y salia con 0 de avance durante 6-8 frames y despues solo rampeaba con el control aereo. *(2026-10-20)*

## Control aereo (inercia)

En el suelo el input tiene autoridad instantanea: la velocidad horizontal es `dir * move_speed` en el mismo frame. En el aire manda la inercia: la velocidad de input se conserva y el stick solo la empuja hacia donde apunta a `air_acceleration` (m/s², `PlayerTuning`); no se puede invertir el rumbo a velocidad plena en un frame. Saltar o caer conserva la velocidad de carrera del despegue. Referencia de tuning: `move_speed / air_acceleration` = segundos de quieto a velocidad plena en el aire (invertir tarda el doble); un valor muy alto (>= 1000) equivale a control instantaneo. *(2026-07-16, pendiente de probar jugando)*

Cuando otro modulo toma el control del movimiento la inercia del input se resetea via `PlayerLocomotion.set_air_velocity()`: al terminar un dash queda apuntando a la salida del dash a velocidad de carrera; el lock post wall jump/rebote y el stun la borran (el impulso real de esas mecanicas vive en `bump_velocity`, ver [[Momentum y Bump]]).

## Superficies de movimiento

`MovementSurface` es un componente explícito hijo del collider de una superficie. Solo una superficie que lo tenga modifica la locomoción: `Player` lo identifica al apoyarse y `PlayerLocomotion` multiplica la velocidad terrestre por `move_speed_multiplier`. Los GridMap y el resto de colisiones no reciben reglas por tamaño o geometría.

La misma superficie puede ofrecer landing help mientras el jugador cae sobre ella: dentro de `landing_help_radius` y hasta `landing_help_height` por encima de su cara superior, añade una velocidad horizontal suave hacia su centro, limitada por `landing_help_max_speed`. La ayuda no actúa durante el ascenso, saltos bloqueados ni agarre del Brazo. `lvl2-001` contiene `MovementSurface_075m`, una superficie azul de 0.75 x 0.75 m con multiplicador 0.5 y landing help activo. *(2026-09-01, pendiente de probar jugando)*

## Humo al correr

El jugador deja humo 3D en el suelo por encima de `run_dust_min_speed` (`PlayerTuning`, grupo *Smoke FX*): emisor `RunSmoke` (`SmokeStylizedVFX`) a los pies, que `Player._update_run_smoke` decide cada frame segun `is_on_floor()` + velocidad horizontal. Se apaga en stun, launch y dash. Sus nubes quedan en coordenadas de mundo, asi el recorrido se lee como estela y no como humo pegado al cuerpo. Los enemigos de suelo conservan su polvo actual: `EnemyBase` lo maneja en `tick_base` con el export `run_dust_min_speed` (excepcion de tuning por escena de enemigos). *(2026-08-01)*

> [!important] Sin sprint es una RAFAGA, no un continuo
> Correr normal suelta humo al **arrancar** (`run_dust_burst_duration`, 0.35 s) y se corta; sostenido
> solo sale con el sprint encendido. Antes salia todo el trayecto y ademas se tintaba de verde con el
> nivel de sprint: eso lo convertia en "me estoy moviendo" —un estado, no un evento— y le sacaba la
> exclusiva al sprint. Ver [[Sprint]] para la decision completa. *(2026-08-14)*

## Tuning

Los valores de feel viven en `PlayerTuning`. Para el salto: altura de cuspide, distancia minima/maxima de aterrizaje, duracion total, tiempo de hold, porcentaje de liberacion y escala de control posterior. `ground_step_height` define el bordillo maximo que se escala automaticamente. Cualquier cambio de aceleracion, velocidad, friccion o control debe hacerse ahi si el knob ya existe; si no existe, primero se crea como tuning.

## Relacionado

- [[Dash y Airdash]]
- [[Launcher y Aire]]
- [[Wall Slide y Wall Jump]]
- [[Traversal]]

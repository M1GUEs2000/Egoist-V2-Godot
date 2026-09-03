---
title: Ledge Grab y Trepada
tags:
  - egoist
  - gameplay
  - sistema
  - traversal
status: active
system_status: E2
hito: H1
---

# Ledge Grab y Trepada

Agarre automático de cornisas, implementado como módulo componible `PlayerLedgeGrabber` (nodo hijo `LedgeGrabber` del player). `Player` orquesta (llama `try_grab` tras cada `move_and_slide` y `try_climb` al pedir salto); toda la decisión fina — raycasts, estados, curvas — vive en el módulo. Tuning en `PlayerTuning`, grupo `Ledge grab`.

## Estado

Máquina de tres estados (`PlayerLedgeGrabber.State`):

| Estado | Qué pasa | Autoridad sobre el cuerpo |
|---|---|---|
| `NONE` | No hay agarre. | Ninguna — el resto de los módulos manda. |
| `HANGING` | Colgado de la cornisa, con shimmy lateral, esperando el salto. | Total: `velocity` y `vertical_velocity` en cero cada tick; la posición la mueve `_shimmy` sobre `_hang_position`, no el motor de físicas. |
| `CLIMBING` | Trepando por una curva hacia arriba de la tapa. | Total: la posición la escribe la curva, no el motor de físicas. |

`Player._physics_process` corta temprano cuando `ledge_grabber.is_grabbing()` es true: cancela wall slide, floor slide y enemy bounce, y le pasa el frame entero a `ledge_grabber.tick(delta)` — el mismo patrón que usan `arm_grab` y `pusher` para las autoridades exclusivas sobre el cuerpo.

## Detección: tres raycasts en cadena

`try_grab(approach_velocity, wall_slide_normal, force_direct_climb)` corre una vez por frame, después de `move_and_slide`, mientras el jugador está en el aire (`ledge_grab_enabled` y `not is_on_floor()`). Encadena tres raycasts contra `World.LAYER_WORLD`, cada uno depende del resultado del anterior:

1. **Pared** (`wall_hit`) — desde el centro X/Z del jugador, en la dirección de aproximación, prueba tres alturas hasta pegarle a algo: la banda inferior de la hitbox, el medio, y cerca del tope (`ledge_grab_top_probe_margin` por debajo de la banda superior). Tres intentos porque la cápsula puede estar clipeando la cornisa en una altura y libre en otra. Filtra por `ledge_grab_max_wall_normal_y` (qué tan vertical tiene que ser esa pared) y aplana la normal a XZ.
2. **Tapa** (`top_hit`) — desde un punto metido `ledge_grab_top_inset` dentro de la pared y a la altura del tope de la hitbox (+ margen), tira un rayo hacia abajo. Si pega, exige que la normal de esa superficie sea casi horizontal (`ledge_grab_min_top_normal_y`) y que el punto de impacto caiga dentro de la banda vertical de la hitbox — si no, no es una cornisa alcanzable, es pared que sigue de largo o techo lejano.
3. **Suelo bajo la tapa** (`ground_hit`) — desde el lado exterior de la pared, a `ledge_grab_ground_probe_start_offset` sobre la tapa, tira hacia abajo hasta `ledge_grab_ground_probe_depth`. Si encuentra suelo a `ledge_grab_min_height_from_ground` o menos por debajo de la tapa, **cancela el agarre**: es un obstáculo bajo (un poyo, un escalón), no una cornisa — ahí se espera que el jugador lo salte normal, no que quede colgado.

La dirección de los tres raycasts sale de `approach_velocity` (aplanada a XZ) salvo que venga una `wall_slide_normal`: en ese caso se usa `-slide_normal`, porque deslizando la normal apunta hacia afuera de la pared y hay que raycastear hacia adentro para encontrar la tapa que el jugador tiene encima.

`_get_hitbox_band()` lee la `CapsuleShape3D` del `CollisionShape3D` del player y devuelve el rango vertical (Y mínimo/máximo) de la hitbox en mundo — es la vara contra la que se miden los tres raycasts.

## Los dos tipos de trepada

La altura de la tapa relativa a la hitbox decide cuál de las dos rutas toma `try_grab`:

```
tope de la hitbox ─┐
                    │  tapa por ACÁ → HANGING (colgarse y pedir salto)
medio de hitbox ────┤
                    │  tapa por ACÁ → trepada DIRECTA (auto, sin pedir nada)
base de hitbox ─────┘
```

`if force_direct_climb or top_position.y <= hitbox_middle_y: _start_direct_climb(...)` — la tapa cae en la mitad inferior de la cápsula, o el llamador fuerza la ruta directa (ver más abajo, wall slide). Si no, cuelga (`State.HANGING`) a la espera de que el jugador pida el salto.

### Trepada directa (`_start_direct_climb`)

Para tapas bajas: el jugador ni se entera de que hubo un agarre, simplemente el arco de subida lo deposita arriba sin cortar el input. Arranca `State.CLIMBING` de una, sin pasar por `HANGING`.

- `_climb_exit_momentum` sale de la velocidad de aproximación (XZ) escalada por `ledge_auto_climb_momentum_scale` — la fracción de la velocidad planar de llegada que sobrevive a la trepada y se entrega como `bump_velocity` al terminar. En `0.5` (valor actual), la mitad del momentum con el que veníamos se conserva de salida; en `0` la trepada te frena en seco arriba, en `1` conserva todo.
- Duración: `ledge_auto_climb_duration` (0.14 s actual) — deliberadamente corta, porque esta ruta se dispara todo el tiempo sin que el jugador la pida (cualquier tapa baja o el wall slide contra una cornisa), y una trepada larga se sentiría como una pérdida de control.
- Arco: usa una curva Bézier cúbica con dos puntos de control a la misma altura, `crest_y = max(inicio, destino) + ledge_auto_climb_arc_height` — el arco extra por encima de la tapa (0.12 m actual). Es **una sola curva** para subir y avanzar a la vez, sin quiebre entre las dos fases (a diferencia de la trepada por salto, ver abajo) — necesario porque esta ruta puede dispararse a media carrera contra un obstáculo bajo y un frenazo intermedio ahí se lee como un tropiezo, no como una asistencia.

### Trepada por salto (`try_climb`, desde `HANGING`)

Para tapas altas: el jugador queda colgado (`State.HANGING`, ver `_start_direct_climb` es el otro camino) y **tiene que pedir el salto** (`Player._unhandled_input`, `ledge_grabber.try_climb(raw_input)` antes de intentar un salto normal) para trepar. No hay momentum de salida (`_climb_exit_momentum = Vector3.ZERO`) porque colgado la velocidad ya se anuló al enganchar.

**El salto no siempre trepa.** `try_climb` recibe el input crudo del stick en el momento de pedirlo y decide entre trepar o soltarse (`_wants_jump_away`):

- **Sin input, o input dentro del cono `ledge_climb_forward_cone_angle`** (medido contra encarar la pared, `-_ledge_normal`) → trepa, la ruta de abajo.
- **Input fuera de ese cono** (a los lados, hacia atrás) → **suelta la cornisa y salta despedido** en la dirección del stick (`_jump_away`), sin trepar nada.

- Duración: `ledge_climb_duration` (0.18 s), independiente de `ledge_auto_climb_duration`.
- Curva: **dos tramos** en vez de una Bézier única — primero `lerp` vertical puro del origen a la altura del destino (55% del tiempo, easing suave), después `lerp` horizontal puro de esa posición elevada al destino final (45% restante). Sin arco extra: acá no hace falta disimular un tropiezo, el jugador ya vio la pausa del `HANGING` y pidió la trepada a propósito.

Ambas rutas comparten el mismo `_climb_target` (calculado con `ledge_climb_forward_offset` y `ledge_climb_body_height`, cuánto se mete el cuerpo en la plataforma y cuánto quedan elevados los pies) y el mismo `easing` cúbico (`smoothstep`, `p*p*(3-2p)`) aplicado al progreso antes de interpolar.

### Salto de soltarse (`_jump_away`)

Cuando el stick pide salir para un lado en vez de trepar, `_jump_away` libera la cornisa (`release()`) y reusa **`PlayerWallSlide.launch_from_support`** — la misma función que ya usaba el rebote pleno del agarre del [[brazo-interactuables|Brazo]] — pero con un tercer parámetro nuevo, `power_percent`, en vez de la potencia plena de siempre. `launch_from_support` generalizado:

```gdscript
func launch_from_support(outward: Vector3, aim := Vector3.ZERO, power_percent := 100.0) -> void:
    ...
    var power_frac := clampf(power_percent, 0.0, 100.0) * 0.01
    var h_speed := t.wall_slide_wall_jump_h_max * power_frac * sprint_scale(...)
    var v_speed := t.wall_slide_wall_jump_v_max * power_frac * sprint_scale(...)
```

- El **Brazo** sigue llamando sin ese tercer parámetro → 100%, sin cambios de comportamiento.
- El **ledge grab** llama con `ledge_jump_away_power_percent` (80% actual): el salto de soltarse pega menos fuerte que un rebote de pared pleno, coherente con que no hubo rampa previa — es un "soltate con impulso", no un wall jump ejecutado.
- La **dirección** la manda el stick (`aim`, el input ya relativo a cámara); sin componente lateral cae a `outward` (`_ledge_normal`, hacia afuera de la cornisa).

## Shimmy lateral (`_shimmy`, solo en `HANGING`)

Colgado, mover el stick a los lados desplaza `_hang_position` a lo largo de la tangente horizontal de la pared (`UP.cross(_ledge_normal)`) a `ledge_shimmy_speed` m/s. Solo la componente lateral del input mueve; adelante/atrás no hace nada acá (esa componente la consume la decisión de salto, ver arriba).

Cada frame que hay input lateral, la posición candidata se valida con **`_probe_shimmy`** — una versión recortada del par de raycasts pared+tapa de `try_grab` (misma altura media de la hitbox, sin el tercer raycast de suelo bajo la tapa): si no encuentra pared+tapa válidas ahí, o la normal nueva se aparta demasiado de la actual (guard interno `dot < 0.5`, ~60°, para no saltar a la vuelta de una esquina), el movimiento de ese frame se descarta entero. **El resultado es que el shimmy se frena solo en el borde de la plataforma** en vez de dejar al jugador colgado del aire o caer.

Cuando la validación pasa, `_ledge_normal` y `_hang_position` se recalculan desde la nueva pared/tapa encontrada — así el shimmy también sigue curvas suaves de la pared, igual que el wall slide reproyecta su rumbo (ver [[Wall Slide y Wall Jump]] > Rumbo, inclinación y freno).

## La trepada automática del wall slide

`Player._physics_process`, después de `move_and_slide`:

```gdscript
var wall_slide_ledge_normal := wall_slide.wall_normal if wall_slide.is_sliding else Vector3.ZERO
if ledge_grabber.try_grab(horizontal_with_momentum, wall_slide_ledge_normal, wall_slide.is_sliding):
    ...
```

Mientras el jugador está deslizando pared (`wall_slide.is_sliding`), **cada frame** se prueba un agarre de cornisa contra la pared que se está deslizando, pasando `force_direct_climb = true`. Esto tiene dos efectos:

1. **La dirección del raycast usa la normal del wall slide**, no la velocidad de aproximación — es más confiable, porque deslizando la velocidad puede tener componente lateral fuerte (el rumbo del slide) mientras la pared real está justo enfrente.
2. **`force_direct_climb = true` fuerza siempre la ruta directa**, sin importar la altura de la tapa. El wall slide nunca deja al jugador colgado esperando un salto — treparse arriba de la pared que se está subiendo es la salida natural y automática de la rampa, coherente con que "subir la pared" ya es lo que el slide inclinado (`wall_slide_start_angle`) viene haciendo. Ver [[Wall Slide y Wall Jump]] para el modelo de rampa en dos fases.

Cuando el agarre prende, `try_grab` devuelve `true` y el bloque en `Player` cancela wall slide, floor slide, enemy bounce, el `Mover`, el `Floater` y el lunge del combo — el ledge grab pasa a ser la única autoridad sobre el cuerpo, igual que cualquier otro estado exclusivo del player.

Este es el motivo por el que `ledge_auto_climb_duration`, `ledge_auto_climb_arc_height` y `ledge_auto_climb_momentum_scale` importan tanto para el feel del wall slide: **cada vez que un wall slide termina contra una tapa alcanzable, esta es la curva que remata la subida**, no la trepada larga con `HANGING`.

## Tuning (`PlayerTuning`, grupo *Ledge grab*)

| Export | Rango | Actual | Qué controla |
|---|---|---|---|
| `ledge_grab_enabled` | bool | `true` | Interruptor general del agarre automático. |
| `ledge_auto_climb_momentum_scale` | 0.0 – 1.0 | **0.5** | Fracción de la velocidad planar de llegada que sale como `bump_velocity` al completar una trepada directa. |
| `ledge_auto_climb_duration` | 0.05 – 0.5 s | **0.14** | Duración de la trepada directa (tapa en la mitad inferior de la hitbox, o forzada por wall slide). |
| `ledge_auto_climb_arc_height` | 0.0 – 0.6 m | **0.12** | Arco extra sobre la tapa durante la trepada directa (altura del punto de control de la Bézier). |
| `ledge_grab_forward_probe_distance` | 0.1 – 1.5 m | 0.55 | Alcance horizontal del raycast de pared, desde el centro de la hitbox. |
| `ledge_grab_max_wall_normal_y` | 0.0 – 1.0 | 0.2 | Qué tan vertical debe ser la pared; 0 = exige vertical exacta. |
| `ledge_grab_top_probe_margin` | 0.01 – 0.5 m | 0.05 | Margen vertical del raycast que busca la tapa, fuera de la mitad superior de la hitbox. |
| `ledge_grab_top_inset` | 0.01 – 1.0 m | 0.12 | Cuánto se mete el raycast de tapa dentro de la plataforma antes de tirar hacia abajo. |
| `ledge_grab_min_top_normal_y` | 0.0 – 1.0 | 0.7 | Inclinación mínima de la superficie superior; 1 = completamente plana. |
| `ledge_grab_min_height_from_ground` | 0.0 – 3.0 m | 1.0 | Altura mínima tapa-suelo para que cuente como cornisa; a 1 m o menos, obstáculo bajo, no se agarra. |
| `ledge_grab_ground_probe_start_offset` | 0.01 – 0.5 m | 0.05 | Altura sobre la tapa donde arranca el raycast que mide el suelo debajo. |
| `ledge_grab_ground_probe_depth` | 1.0 – 30.0 m | 12.0 | Alcance hacia abajo de ese raycast. |
| `ledge_grab_hang_wall_offset` | 0.1 – 1.0 m | 0.45 | Separación horizontal entre el cuerpo colgado y la pared. |
| `ledge_grab_hang_body_offset` | 0.1 – 3.0 m | 1.1 | Distancia vertical entre los pies y la superficie mientras cuelga. |
| `ledge_climb_duration` | 0.01 – 1.0 s | 0.18 | Duración de la trepada por salto (desde `HANGING`). |
| `ledge_climb_forward_offset` | 0.1 – 1.5 m | 0.55 | Cuánto se mete el cuerpo dentro de la plataforma al completar cualquier trepada. |
| `ledge_climb_body_height` | 0.0 – 0.5 m | 0.15 | Elevación de los pies sobre la superficie al acabar cualquier trepada. |
| `ledge_shimmy_speed` | 0.5 – 5.0 m/s | 2.5 | Rapidez del desplazamiento lateral colgado. |
| `ledge_climb_forward_cone_angle` | 10° – 90° | 60° | Cono desde encarar la pared dentro del cual pedir salto trepa en vez de saltar alejándose. |
| `ledge_jump_away_power_percent` | 0 – 100 | 80 | Potencia del salto de soltarse, como % del wall jump pleno (`launch_from_support`). |

`ledge_climb_forward_offset` y `ledge_climb_body_height` son compartidos por las dos rutas (directa y por salto): definen el destino final, no la forma de llegar.

## Integración con `Player`

- `try_grab` se llama una vez por frame de física, siempre después de `move_and_slide()` — necesita la posición ya resuelta por colisiones para raycastear desde ahí.
- `try_climb()` lo dispara `Player._unhandled_input` al pedir salto, **antes** de `_begin_jump_charge()` — colgado, saltar trepa en vez de cargar el salto normal. Chequea primero `arm_grab.release_into_jump()` (el agarre del Brazo tiene prioridad si ambos coincidieran).
- `release()` se llama desde todos los puntos de cancelación fuerte del player: `return_to_spawn`, y los mismos lugares donde se cancelan `wall_slide`/`floor_slide`/`enemy_bounce` al entrar a otro estado exclusivo (stun, dash total, mover total, push, arm grab).
- Mientras `CLIMBING` o `HANGING`, `air_state` se recalcula cada tick contra `World.on_solid_floor`, pero el cuerpo no lo controla el motor de movimiento — es puramente cosmético para que el resto de sistemas (animación, cámara) lean el estado correcto.
- Los raycasts usan `World.LAYER_WORLD` y excluyen el propio `RID` del player (`_raycast`, `params.exclude = [_body.get_rid()]`).

## Relacionado

- [[Wall Slide y Wall Jump]] — el wall slide fuerza siempre la trepada directa contra su propia pared; comparten el mismo raycast de detección de tapa.
- [[Momentum y Bump]] — `_climb_exit_momentum` sale como `bump_velocity`, el mismo canal que usa el rebote de wall jump y el bump de enemigos.
- [[brazo-interactuables|Interactuables del Brazo]] — mismo patrón de autoridad total sobre el cuerpo mientras dura el agarre (`arm_grab.is_grabbing()` corta el frame igual que `ledge_grabber.is_grabbing()`).
- [[Traversal]]

---
title: Lock On
tags:
  - egoist
  - gameplay
  - sistema
  - combate
status: active
system_status: E2
hito: H1
---

# Lock On

Dos ayudas separadas: **soft lock-on** direccional y **hard lock-on** con boton.
El soft asiste el encare inicial de los ataques sin activar los gestos exclusivos del hard,
sin cambiar la camara y sin corregir la locomocion libre. El hard conserva su comportamiento.

## Soft lock-on

- Siempre busca un enemigo golpeable dentro del cono del stick de movimiento relativo a camara.
  Elige el mas cercano dentro de ese cono y del rango 3D. Al soltar el stick conserva la ultima
  direccion indicada; al aparecer el Player parte de su frente.
- Tambien elige **bloques de traversal** ([[Bloques]]), con el mismo cono, rango y linea de vista:
  gana el mas cercano, sea enemigo o bloque. Un bloque se apunta a su **nucleo**
  (`TraversalBlock.lock_on_aim_point`) y la dona se para sobre su punta de arriba, llena. Entra
  al soft por el grupo `soft_lock_target` (`LockOn.SOFT_TARGET_GROUP`). El hard, su ciclado y la
  seleccion del Brazo siguen siendo solo de enemigos. *(2026-10-01, pendiente de probar jugando)*
- `LockOn.soft_target` es independiente de `current_target`/`is_locked`, que siguen siendo hard.
  `attack_target()` prioriza hard, luego soft; sin candidato los golpes conservan su frente normal.
- Los avances de combo usan `PlayerLocomotion._attack_direction`. `WeaponBase.note_attack_started`
  orienta los ataques al comenzar, incluidos recorridos de Mover y el dash cargado de Espada.
  El launcher terrestre de Mazo aplica la ayuda antes de su `force_dash`.
  No modifica distancia ni velocidad de los ataques. Excepcion de tracking: el X cargado
  sweet spot aereo de Espada captura el objetivo hard o, sin hard, el soft al soltar la carga,
  y lo sigue en 3D durante el dash (si el soft es un bloque de traversal, lo persigue hasta su
  nucleo). No cambia de objetivo al mover el stick durante el recorrido.
  El X cargado terrestre y el aereo sin sweet spot conservan su direccion inicial.
- La dona existente muestra el soft al **25% de opacidad**, conserva el llenado por vida y pasa
  a su opacidad habitual con hard. El indicador de aterrizaje sigue siendo exclusivo del hard.
- Inspector: `Player > LockOn > Soft Lock On`, recurso `data/soft_lock_on_tuning.tres`.
  Ajustes: `enabled`, `max_range` (24 m), `half_angle` (60 grados), `vertical_half_angle`
  (45 grados), `reticle_opacity` (0.25). No depende de tener las armas afuera.
- Camara, ciclado, adquisicion por boton, gestos adelante/atras y
  seleccion propia del Brazo conservan sus contratos.

## Hard lock-on y `locked-on-targetless`

Lock por boton dedicado (`lock_on`, R1 / RB / tecla `Q` / clic central).
- **Con enemigo en cono de camara:** `toggle_lock()` ancla un target persistente que ya no se
  recalcula solo cada frame; se suelta con el mismo boton o si el target muere/sale de rango. Con
  lock activo, `camera_left`/`camera_right` dejan de rotar la camara libre y ciclan entre targets en
  rango en su lugar.
- **`locked-on-targetless` (mantener R1 sin enemigo):** si al presionar y **mantener aplastado R1**
  (`lock_on`) no hay ningun enemigo valido en el cono de camara (o si el enemigo marcado muere
  mientras seguis sosteniendo R1), el jugador entra en `is_targetless_locked = true` (`is_locked = true`)
  y guarda en `locked_direction` la direccion horizontal exacta hacia la que estaba mirando al iniciar
  el lock-on. Mientras mantengas R1 aplastado:
  - El encare del jugador queda fijo en `locked_direction` (`Player.facing_is_locked()` /
    `_apply_state_facing()`), por lo que podes desplazarte en cualquier direccion con el stick sin girar.
  - Todos los [[Taps Direccionales]] (`adelante + X/Y`, `atras + X/Y`) quedan habilitados y miden
    adelante/atras contra `locked_direction` (`PlayerLocomotion._lock_reference_direction()`).
  - Al soltar R1 (`on_lock_released()`), el estado `locked-on-targetless` se suelta de inmediato. *(2026-11-13)*

## Godot

`player/lock_on.gd`: `toggle_lock()` ancla el enemigo mas centrado en camara (`_best_camera_target`,
dentro de `lock_half_angle`/`lock_vertical_half_angle`/`lock_max_range`) — ya no el mas cercano a
secas, y ya no cuantizado a 16 direcciones. `cycle_target(direction)` salta al vecino ordenado
izquierda-derecha respecto al forward de camara (`_screen_angle`). `nearest_in_cone(direction)`
queda aparte para la seleccion propia del Brazo sin hard lock, sin tocar el hard ni el soft. Su
cono (`attack_snap_half_angle`) es **angosto, 15 grados**: el Brazo solo pega si miras al enemigo,
y si no, el tap sigue al filo o al interactuable (ver [[brazo-combate|Brazo Combate]]).
Reticle sobre el AABB combinado de las mallas del target
(`_reticle_position`), visibilidad condicionada a lock activo + armas afuera
(`has_visible_target`/`_is_weapons_out`).

`visual/camera_rig.gd`: mientras `player.lock_on.is_locked`, `CameraRig` deja el modo libre
(`_update_free`, con rotacion manual por stick) y entra a `_update_locked` — mantiene el yaw libre
que ya tenia (no orbita a la espalda del jugador respecto al target: el stick queda repurposado
para `cycle_target` mientras dura el lock) y hace zoom in/out de la distancia segun la separacion
jugador-target: `lock_zoom_min_distance` cuando estan a `lock_zoom_near_separation` metros o
menos, `lock_zoom_max_distance` a `lock_zoom_far_separation` o mas, interpolado entre medio.
Orbita un punto de mira entre jugador y target (`CameraTuning.lock_focus_weight`, 0.5 = punto
medio), encuadrando a los dos como en Dark Souls. Pitch se reusa del modo libre.

## Linea de vista: no se lockea a traves del mundo

Ninguna seleccion de enemigo ve a traves de la geometria. `LockOn.can_see` tira un rayo contra
`LAYER_WORLD` del pecho del jugador (1 m) al torso del enemigo (0,8 m, el mismo que usa `Perception`);
si lo primero que toca no es el enemigo, no cuenta. Lo piden:

- el **soft** (`_update_soft_target`);
- la **adquisicion** del hard (`_best_camera_target`) y su **ciclado** (`cycle_target`);
- la seleccion del **Brazo** sin hard (`nearest_in_cone`).

Va al final de cada filtro, porque es el unico que tira un rayo.

El hard **ya anclado tambien se suelta si lo perdes de vista**: cada frame mira al target, y si queda
tapado mas de `lock_lost_sight_grace` (`PlayerTuning`, 0,25 s) el lock se corta. La gracia es solo
para que un rayo que roza una esquina no lo suelte en un frame; en 0 se suelta en el acto.

## Rango/angulo vertical (enemigos aereos)

El hard usa rango 3D (`lock_max_range`) y un cono circular desde la camara para adquirir
(`lock_half_angle`); el ciclado solo filtra por rango y por enemigo golpeable.
`lock_vertical_half_angle` pertenece al selector legado `nearest_in_cone` del Brazo.
El soft tiene su propio rango 3D y conos horizontal/vertical en `SoftLockOnTuning`.

## Dona que se vacia con la vida del target

El `Reticle` dejo de usar `StandardMaterial3D`: ahora tiene un `ShaderMaterial`
(`player/reticle_fill.gdshader`) con un uniform `fill` (0-1). El `TorusMesh` mapea su UV.x
dando toda la vuelta al anillo mayor, asi que el shader recorta por `UV.x > fill` — un pie
chart sin reconstruir geometria. Cada `_process`, `LockOn._target_health_ratio` calcula
`target.health.current / target.health.max_health` y lo empuja al shader: la dona se va
vaciando en tiempo real mientras se le pega al target lockeado, y desaparece (fill 0) justo
antes de que muera.

## Indicador de aterrizaje del target

`LockOn` tiene un `TargetLandingIndicator` (mismo script que [[Landing Indicator]], reusado via
`source`/`enabled`) que sigue al `current_target` y solo se enciende junto con el reticle
(mismo gate que `has_visible_target`). El propio `LandingIndicator` filtra si el target no esta
lo bastante alto sobre el suelo (`min_air_height`).

## Verificacion

Estado **E2** desde 2026-10-01: el soft paso a elegir tambien bloques de traversal, sin probar
jugando todavia. Antes estaba en **E3** por regresion del sistema aprobado en E4: se incorporo el soft, cuya
implementacion y tuning estan en E2 y cuyo feel espera prueba de Tutupa. El hard tenia feel
aprobado (2026-08-27). Verificado con MCP en el juego completo: seleccion por stick, cambio
de direccion, prioridad hard, opacidades 0.25/1.0, encare asistido y descarte por muerte/rango.

## Ultimos detalles

- Tunear jugando `lock_focus_weight` y el rango de zoom (`lock_zoom_min_distance`/
  `lock_zoom_max_distance`/`lock_zoom_near_separation`/`lock_zoom_far_separation`).
  *(pendiente de probar en engine)*
- Ver jugando si el ciclado (Q/E) necesita orden mas inteligente que angulo puro respecto a camara
  (ej. priorizar el mas cercano en empate).
- Validar feel del snap de camara al entrar/salir de lock (hoy solo el damping existente, sin
  blend dedicado).
- Tunear jugando `lock_max_range`/`lock_half_angle`/`lock_vertical_half_angle`/altura del reticle,
  idealmente con [[Flying Enemy]] en escena para validar el cono vertical.
- Revisar si el ring del target de `TargetLandingIndicator` necesita su propio radio/color
  (hoy hereda los defaults de `LandingIndicator`) una vez se vea jugando.
- Ver jugando el color/emision de la dona (`shader_parameter/color`, `emission_energy` en
  `player.tscn`) y si conviene que cambie de color en tramos de vida baja.

## Relacionado

- [[Combate]]
- [[Input Feel]]

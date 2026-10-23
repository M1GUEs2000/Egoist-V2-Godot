---
title: Afiliacion de Mundo
tags:
  - egoist
  - enemigo
  - world-switch
status: active
system_status: E2
hito: H1
---

# Afiliacion de Mundo

La afiliacion de mundo define donde existe y actua un enemigo.

## Modos

| Modo | Funcion |
|---|---|
| `FIXED` | Activo solo en Living o Dead. |
| `BOTH` | Activo en ambos mundos. No se le escapa cambiando. |
| `TIMED` | Alterna su afiliacion cada `shift_interval`, sin tocar el mundo de nadie. La pieza intermitente; se barre con su propia onda de burn (ver abajo). |
| `FOLLOWS` | Sigue el mundo actual del jugador, con posible delay de persecucion. |

## Eco del otro mundo — presencia en dos capas

Todo dueño de `WorldMembership` (enemigo, plataforma, bloque o estructura) lo hereda gratis. Lo que esta en el mundo opuesto **ya no desaparece**: deja de ser solido y pasa a leerse en **dos capas**. *(reescrito 2026-07-13)*

### Capa CONSTANTE — "aca hay algo, y va para alla"

- **Humo** alrededor del contorno + luz tenue, con el glow de su afiliacion (fucsia vivo, verde lima muerto). Su brillo crece con la velocidad. Sigue siendo continuo, como siempre.
	- Cada puff es un billboard con un **flipbook 8x8 de humo simulado** (`visual/other_world_smoke.gdshader` + `wispy_smoke_01_8x8.tga` del bundle Brackeys, greybox prestado hasta H3). El sheet trae la forma Y el movimiento horneados: nadie anima la disolucion.
	- La particula le cuenta su vida al shader por el **`color_ramp`**: el RGB va negro→blanco y es el progreso 0..1, que elige el cuadro del sheet; el alpha sigue siendo la curva de opacidad. El tinte NO sale del sheet (es gris) — lo pone el uniform con el color de afiliacion.
	- Cada puff desfasa su cuadro de arranque con una semilla por `INSTANCE_ID`: sin eso las 28 particulas corren la misma simulacion en el mismo instante y se lee como un coro, no como volumen.
	- `smoke_soft_fade` funde el puff contra la geometria que atraviesa (soft particles); en 0 vuelve el corte con filo recto contra el piso.

> [!warning] Ruido procedural NO sirve para humo
> El primer intento recortaba el puff con simplex/value noise y un disolver por mipmap. Se veia como
> **grano picado**, no como humo: el humo real son filamentos, y ningun ruido crudo los produce.
> Solo lo resuelve una textura que venga de una simulacion. La regla de "cero arte final antes de
> H3" no obliga a procedural — obliga a no autorar arte definitivo, y un sheet prestado del bundle
> es exactamente el greybox que el proyecto ya usa en el resto de los VFX.
- **Afterimages**: copias del mesh que quedan clavadas donde paso el cuerpo y se apagan solas. Solo aparecen por encima de `afterimage_min_speed` — un fantasma quieto no arrastra nada.

### Capa POR PULSOS — el latido

El cuerpo fuera de mundo se muestra como **cascara**: interior vacio, **contorno encendido** (fresnel, `visual/other_world_shell.gdshader`). El latido es una senoide con `anchura`, `altura` y `mitad`: la linea `0` es el umbral. Por debajo o en `0`, no se ve cascara, humo ni estela; por encima, contorno y brillo interpolan entre sus minimos y maximos segun el punto real de la curva. Al cruzar hacia arriba no reinicia ni remapea: reaparece con el valor que le corresponde en ese punto. El pulso manda toda la presencia.

> [!important] El cuerpo ya NO se esconde
> `hide_when_inactive` **dejo de apagar `visible`**; ahora solo apaga la colision. La lectura visual la resuelve la cascara. Es lo que permite que un bloque/plataforma del otro mundo tenga un borde donde brillar — antes desaparecia entero y solo quedaba el humo flotando. Si se apaga `other_world_echo_enabled` no hay cascara, y ahi si el objeto vuelve a esconderse (un cuerpo solido del otro mundo se confundiria con algo golpeable).

> [!warning] Decision: las afterimages SI son siluetas exactas
> La regla vieja del eco era "nunca revelar el mesh ni una silueta exacta". Las afterimages la rompen **a proposito** (decision de 2026-07-13): son copias del mesh, porque la estela *es* el dato — se quiere leer que forma tiene y por donde paso. La cascara, en cambio, sigue respetando el espiritu: da contorno, no volumen solido.

> [!important] La cascara tambien va a pedir mas legibilidad (world switch V3)
> El diseno de riesgo del mundo muerto ([[World Switch]] > V3) necesita que el jugador pueda leer
> que hay del otro lado antes de cruzar, no solo sentir presencia. La vaguedad deliberada de la
> cascara (contorno, no lectura exacta) queda en revision para ese caso de uso — falta decidir
> cuanto sube la legibilidad sin volverla una silueta exacta como las afterimages.
> *(2026-08-20, decision de diseno, sin implementar)*

La cascara y el humo se aplican via `material_override`, que **pisa el material real sin destruirlo**: al volver a este mundo se pone en `null` y el objeto recupera su look intacto (incluido el color que `EnemyBase` pinta en `surface_override_material`, que ocupa otro slot). El humo y las afterimages viven como **hermanos** en la escena, no como hijos — el humo para no depender de la visibilidad del dueño, y las afterimages porque tienen que quedarse quietas donde nacieron (si colgaran del dueño lo seguirian y no habria estela).

`BOTH` y `FOLLOWS` no muestran nada de esto: nunca estan fuera del mundo actual.

### Coordinacion con World Burn

En un cambio con onda, un dueño que va a entrar a su mundo retira la cascara y el humo desde el primer frame: el `world_burn.gdshader` queda visible para revelar su geometria por pixel desde el punto de contacto. Un dueño que sale del mundo conserva su material real durante el barrido y activa su eco al terminar.

`other_world_echo_tail_distance` permite a una pieza grande medir en metros el tramo desde su centro hasta el borde que todavia debe cruzar el frente. `WorldMembership` lo convierte con la velocidad de la onda actual antes de habilitar el eco; si queda en `0`, usa `other_world_echo_delay` en segundos. [[Bloques]] lo usa en las paredes de pinchos.

### Onda local — la pieza intermitente se barre sola

Una pieza en `TIMED` cambia sin que cambie el mundo global, asi que la onda de [[World Switch]] nunca pasa por ella. Con `local_burn_enabled` larga **su propia onda**: esferica, desde su centro, a `local_burn_speed` m/s (12 por defecto).

- El shader es el mismo. Los uniforms `burn_local_*` de `world_burn.gdshader` reemplazan a los globals mientras el barrido corre, y al terminar la pieza vuelve al frente global — hay un solo camino de dibujo con dos fuentes posibles. Si el mundo del frente coincide con la afiliacion de la pieza, la revela adentro del borde; si no, la consume del centro hacia afuera.
- `WorldMembership` toma referencia de los materiales de burn que ya creo el dueño (no los crea ni los pisa) y sincroniza su uniform `affiliation` en cada vuelta, porque en `TIMED` esa afiliacion cambia sola.
- El alcance del frente sale del AABB de los meshes del dueño mas `LOCAL_BURN_MARGIN` (3 m), el tramo extra que necesita el filo para terminar de salir de la geometria. El eco espera a que ese frente termine de cruzar.
- Un switch de mundo global corta el barrido local: la onda grande manda.
- La colision y el daño de la pieza cambian en el instante del volteo, no al terminar el barrido. *(pendiente de probar jugando: en una pieza larga el burn sigue cruzando cuando ya es solida)*

Apagado por default — solo lo pide la pieza que parpadea, el resto se barre con la onda global — y requiere que los meshes del dueño usen `world_burn.gdshader`. Lo hereda cualquier dueño de `WorldMembership`; [[Bloques]] lo usa en la pared de pinchos intermitente. *(2026-08-25)*

Tuneables globales (`data/other_world_smoke_tuning.tres`): curva (`pulse_curve_width`, `pulse_curve_height`, `pulse_curve_midpoint`), contorno (`rim_min_alpha`, `rim_max_alpha`), brillo (`rim_min_energy`, `rim_max_energy`), humo (`other_world_echo_*`, `smoke_pulse_boost`), puff (`smoke_opacity`, `smoke_loops`, `smoke_soft_fade`) y estela (`afterimages_enabled`, `afterimage_interval`, `afterimage_lifetime`, `afterimage_min_speed`, `afterimage_rim_energy`). *(pendiente de tunear jugando)*

## Trigger global

`WorldSwitchTrigger` es ortogonal a la afiliacion: dice que le hace este enemigo al mundo de TODOS, no donde vive el. Como nodo hijo, con `when = ON_HIT` (voltea el mundo en cada golpe) o `ON_DEATH` (al morir).

## Enemigo de world switch

`world_switch_enemy.tscn` (hereda `grounded_enemy.tscn`, con un `WorldSwitchTrigger` hijo en `ON_DEATH`): matarlo voltea el mundo de todos. Es la fuente de world switch que se gana peleando, ver [[World Switch]]. Aguanta mas que el enemigo comun (`Health.max_health = 25`) y cuesta mas de stunear (`poise_max = 12.0`, el doble de reserva): el cambio de mundo se paga.

Se lee distinto del resto sin necesidad de HUD:

- **Color del mundo opuesto**: no usa el rojo de `normal_color`, sino `World.world_color(World.opposite_world(...))` — anuncia el mundo al que te va a mandar, y se repinta solo cuando el mundo cambia. Es el mismo criterio de color de los bloques de world switch (ver [[Bloques]]); el gesto, en cambio, es propio.
- **Latido**: su emision pulsa sola mientras esta vivo y entero.
- **Fogonazo al morir**: el cuerpo se enciende de golpe con el color que venia anunciando y se apaga. Es el acuse de recibo del cambio de mundo.
- El stun manda por encima: mientras dura, gana el amarillo de [[Stun]].

Tuneables (exports de `EnemyBase`, excepcion de enemigos): `world_switch_pulse_min_energy` (0.3), `world_switch_pulse_max_energy` (2.0), `world_switch_pulse_speed` (1.2 pulsos/s), `world_switch_death_flash_energy` (6.0), `world_switch_death_flash_time` (0.3 s). *(2026-07-12, pendiente de probar jugando)*

## Enemigo de la grieta *(2026-07-13)*

`rift_enemy.tscn` (hereda `grounded_enemy.tscn`, con un `RiftSpawner` hijo): pelea normal hasta que
lo tocan. **El primer golpe recibido arranca su reloj** (`delay`, 3 s por defecto); al cumplirse se
va al otro mundo y deja una [[Grieta]] donde estaba.

- El reloj arranca **una sola vez**: los golpes siguientes no lo reinician ni lo adelantan. Pegarle
  mas rapido no acelera su huida — la ventana para matarlo es la misma desde que lo tocaste.
- **Irse no voltea el mundo de nadie.** El `RiftSpawner` solo voltea la `affiliation` de su propio
  `WorldMembership`: el enemigo queda intangible y pasa a leerse como cascara + humo (el mismo eco
  de arriba, gratis). El unico que decide el cambio de mundo es el jugador, cruzando o no la grieta.
- La grieta cuelga de la escena, no del enemigo: se queda donde el cuerpo cruzo aunque el enemigo
  despues se mueva o muera.

> [!info] Es otro eje que `WorldSwitchTrigger`
> `WorldSwitchTrigger` voltea el mundo **directo** (ON_HIT/ON_DEATH): el enemigo decide. `RiftSpawner`
> no cambia el mundo de nadie: **abre una oportunidad** y el jugador decide. Son modulos distintos y
> conviven — el enemigo de world switch (arriba) sigue existiendo tal cual.

`RiftSpawner` (`core/rift_spawner.gd`) es componible en cualquier cosa que tenga `Hurtbox` y
`WorldMembership` hermanos, no solo en este enemigo. Tuneables: `delay` (export) y `rift_tuning`
(el `.tres` de la grieta). *(pendiente de probar jugando)*

## Activarse / desactivarse al cambiar de mundo

Cuando `WorldMembership` emite `changed`, `EnemyBase._on_membership_changed` sincroniza tres cosas segun el enemigo este activo o no: `collision_layer` (ENEMY o 0), la visual, y `hurtbox.monitorable` (si otros hitbox pueden detectar su hurtbox).

> [!bug] Trampa Godot 4.7: monitorable durante el flush
> El switch de mundo suele dispararse desde un golpe/pickup, o sea desde un callback de `area_entered`, que corre **durante el flush de queries de fisica**. Ahi el motor BLOQUEA `area.monitorable = ...` (error `Function blocked during in/out signal`). Si el seteo se bloquea, la hurtbox del enemigo queda desincronizada: el cuerpo pasa a activo (te ve y te ataca) pero **ningun hitbox lo detecta, es intocable**. Se arregla con `hurtbox.set_deferred("monitorable", _is_active)`, que aplica el valor al terminar el flush. *(2026-07-06)*

## Triggers hijos se apagan a mano

`WorldMembership` sincroniza las colisiones directas del nodo padre, pero **no** apaga `Area3D` triggers que vivan como nodos hijos separados: cada dueno debe escuchar `WorldMembership.changed` y apagar su trigger manualmente. Ejemplo: `SpikeWall` apaga su `Trigger` ademas de visual y colision (ver [[Bloques]]). *(2026-07-07)*

## Relacionado

- [[World Switch]]
- [[Enemigos]]

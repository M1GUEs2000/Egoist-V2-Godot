---
title: Capsulas
tags:
  - egoist
  - enemigo
  - combate
  - sistema
status: active
system_status: E2
hito: H1
---

# Capsulas

Tres enemigos **sin animaciones ni clips**, del porte del Player (capsula de 1.95 m), que reparten
entre si los ataques de la [[Esfera]]: veloz, intermedio y fuerte. Igual que la esfera, son
**composicion** sobre `GroundedEnemy` (sin subclase, sin rig, sin ragdoll) y pegan con slash cards
y el aro de carga. Ningun `.gd` nuevo: todo es escena + `.tres`.

## Los tres tipos

La velocidad del **combo normal** (el de cerca, 3 golpes) se mide contra el combo de la esfera
(0.22 s por golpe = 100) y cambia por `step_time` de su secuencia; la de movimiento, contra el
intermedio = 100. El
movimiento por `chase_speed`/`strafe_speed`/`backpedal_speed` de `GroundLocomotion` (9 / 9 / 8 = 100).

| Tipo | Escena | Ancho (radio) | Combo | Movimiento | Especiales |
|---|---|---|---|---|---|
| Veloz | `enemies/capsulas/capsula_veloz.tscn` | 0.28 (flaca) | 120 % (`capsula_veloz_combo_sequence.tres`, 0.183 s) | 110 % (9.9 / 9.9 / 8.8) | Dash rapidisimo → combo aereo del lanzador |
| Intermedio | `enemies/capsulas/capsula_intermedia.tscn` | 0.4 (= Player) | 80 % (`capsula_intermedia_combo_sequence.tres`, 0.275 s) | 100 % (9 / 9 / 8) | Dash normal (el "ataque fuerte" amarillo de la esfera) |
| Fuerte | `enemies/capsulas/capsula_fuerte.tscn` | 0.6 (gordo) | 50 % (`capsula_fuerte_combo_sequence.tres`, 0.44 s) | 90 % (8.1 / 8.1 / 7.2) | Proyectil que agarra (`GrabAttack`) y pusher |

Color de cuerpo para distinguirlos en greybox: veloz celeste, intermedio amarillo, fuerte rojo.
El resto (IA veloz, esquive, percepcion, poise, vida) es el de la esfera.

## Dash rapidisimo → lanzador (veloz)

`capsula_veloz_dash_launcher_option.tres` tiene la banda, la carga (aro verde, 0.6 s) y el lunge del
dash lejos de la esfera (6..12 m, 11 m en 0.12 s, frena a 1 m). Su secuencia,
`capsula_veloz_dash_launcher_sequence.tres`, es el lanzador de la esfera donde **el golpe del dash es
el que sube** (`damage_scale` 1.5, slash card larga, stun de 1.5 s): si conecta, al cerrar su ventana
de daño suben los dos 5 m (el `AttackMovementProfile` del lift, `WINDOW_END`), y siguen los dos
aereos y el remate con push, todo como un solo gesto `auto_chain`. Si el dash falla, no hay combo
(cada paso exige que el anterior haya conectado).

> [!bug] Por que la subida va en el dash y no en un paso aparte
> La primera version era dash → paso "lift" → aereos, como el lanzador de la esfera. El lift sube a
> quien conecta EN SU PROPIA ventana (`run_window_end_travel(window_hits)`), y despues de un dash de
> ~90 m/s el Player quedaba fuera del alcance de ese segundo golpe: nadie subia y el Player se quedaba
> en el piso. Colgar el lift del golpe del dash lo ata al impacto que ya conecto.

## Reusa sin tocar

Las capsulas referencian `esfera_heavy_option`, `esfera_pusher_option`,
`esfera_charge_telegraph` y `esfera_grab_projectile.tscn` tal cual: tunear esos `.tres` cambia
tambien a la esfera. Si una capsula necesita su propio valor, se duplica el `.tres` con prefijo
`capsula_`.

## Pendiente

- Probar jugando los tres y tunear (anchos, alturas de la slash card pensadas para la esfera de 1 m,
  `hand_height` 0.9).
- No estan en ningun nivel: hay que instanciarlas a mano.

## Relacionado

- [[Esfera]]
- [[Ataques Enemigos]]
- [[Enemigos]]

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

La velocidad del **combo normal** (el de cerca, 3 golpes) y la de movimiento se miden contra el
intermedio = 100. El combo cambia por `step_time` de su secuencia (0.22 s por golpe = 100); el
movimiento por `chase_speed`/`strafe_speed`/`backpedal_speed` de `GroundLocomotion` (9 / 9 / 8 = 100).

| Tipo | Escena | Ancho (radio) | Combo | Movimiento | Especiales |
|---|---|---|---|---|---|
| Veloz | `enemies/capsulas/capsula_veloz.tscn` | 0.28 (flaca) | 133 % (`capsula_veloz_combo_sequence.tres`, 0.165 s) | 110 % (9.9 / 9.9 / 8.8) | Dash rapidisimo → combo aereo del lanzador |
| Intermedio | `enemies/capsulas/capsula_intermedia.tscn` | 0.4 (= Player) | 100 % (`esfera_combo_sequence.tres`) | 100 % (9 / 9 / 8) | Dash normal (el "ataque fuerte" amarillo de la esfera) |
| Fuerte | `enemies/capsulas/capsula_fuerte.tscn` | 0.6 (gordo) | 66 % (`capsula_fuerte_combo_sequence.tres`, 0.333 s) | 90 % (8.1 / 8.1 / 7.2) | Proyectil que agarra (`GrabAttack`) y pusher |

Color de cuerpo para distinguirlos en greybox: veloz celeste, intermedio amarillo, fuerte rojo.
El resto (IA veloz, esquive, percepcion, poise, vida) es el de la esfera.

## Dash rapidisimo → lanzador (veloz)

`capsula_veloz_dash_launcher_option.tres` tiene la banda, la carga (aro verde, 0.6 s) y el lunge del
dash lejos de la esfera (6..12 m, 11 m en 0.12 s, frena a 1 m). Su secuencia,
`capsula_veloz_dash_launcher_sequence.tres`, es el lanzador de la esfera con el **golpe del dash como
primer paso** (`advance_on_hit`, `damage_scale` 1.5, slash card larga): si conecta, el paso se corta
en el acto y sale el que sube a los dos, los dos aereos y el remate con push, todo como un solo gesto
`auto_chain`. Si el dash falla, no hay combo (cada paso exige que el anterior haya conectado).

## Reusa sin tocar

Las capsulas referencian `esfera_combo_sequence`, `esfera_heavy_option`, `esfera_pusher_option`,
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

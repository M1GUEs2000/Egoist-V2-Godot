---
title: Esfera
tags:
  - egoist
  - enemigo
  - combate
status: active
system_status: E3
hito: H1
---

# Esfera

Enemigo veloz **sin animaciones ni clips**. Existe para que el jugador (muy veloz) se sienta bien siendo golpeado y tenga algo que leer y a lo que reaccionar: el golpe se "dibuja" con slash cards, no con animacion. Cero arte final (ver [[Enemigos]]).

> [!info] No es una subclase
> `enemies/esfera/esfera_enemy.tscn` usa `GroundedEnemy` tal cual. La esfera es **composicion**: una malla esferica, sin `AnimationController`, sin rig y sin ragdoll. Todos esos nodos son opcionales para `EnemyBase` (`get_node_or_null`).

## Como pega sin clips

- Un `AttackStep` con `AttackClip` de **nombre vacio** corre solo por tiempos: la duracion la pone `step_time` de la secuencia, la ventana de daño sale de `hitbox_open/hitbox_close` y el recovery de `recovery`. Ver [[Ataques Enemigos]].
- La mano orbital de `MeleeAttack` sigue barriendo el `BladeHitbox` de forma procedural (no es animacion): el hitbox existe, la hoja no se ve.
- Todo golpe pasa por `Hurtbox`/`on_hurtbox_hit` con su `StunSettings`. `poise_damage` decide el stun; `escape_fill` llena la barra de escape del player (ver [[Stun]]).

## Estado de la pieza 1 (esfera base)

| Cosa | Valor |
|---|---|
| Escena | `enemies/esfera/esfera_enemy.tscn` |
| Combo | `data/enemies/attacks/esfera_combo_sequence.tres`: 3 golpes ligeros de 0.22 s, sin clip, `auto_chain`, cada uno con su slash card blanca (inclinada, espejada, inclinada al reves). `poise_damage` 100 y `escape_fill` 1.0 por golpe: el combo entero llena 3/6 de la barra de escape |
| Velocidad | `chase_speed` / `strafe_speed` 9 en `GroundLocomotion` (el enemigo normal usa 5) |
| Alcance del combo | `attack_range` 2.0, cooldown 0.4 s |

## La slash card es el unico visual

`MeleeAttack` solo dibujaba la card de un paso si el clip tenia nombre (emitia `visual_clip_started`). `begin_sequence_step_damage_window` ahora anota el `AttackClip` del paso cuando su nombre es vacio, asi la card sale en la ventana de daño del paso (`hitbox_open/close`) sin tocar a los enemigos con animacion.

## Pendiente

- Cargas con telegraph en los ataques fuertes.
- Especiales: dash veloz con carga, agarre a distancia, pusher y lanzador.
- IA veloz con LimboAI (combos, reaccion a distancia, variedad por pesos).

## Relacionado

- [[Ataques Enemigos]]
- [[Enemigos]]
- [[IA]]

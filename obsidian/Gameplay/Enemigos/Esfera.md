---
title: Esfera
tags:
  - egoist
  - enemigo
  - combate
status: active
system_status: E2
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
| Golpe provisorio | `data/enemies/attacks/esfera_golpe_sequence.tres` (un paso, 0.3 s, sin clip) |
| Velocidad | `chase_speed` / `strafe_speed` 9 en `GroundLocomotion` (el enemigo normal usa 5) |
| Alcance del combo | `attack_range` 2.0, cooldown 0.4 s |

## Pendiente

- Slash card como unico visual del golpe (hoy se pierde sin clip con nombre, ver `MeleeAttack._on_damage_window_opened`).
- Combo, cargas con telegraph, especiales (dash, agarre, pusher, lanzador) e IA veloz.

## Relacionado

- [[Ataques Enemigos]]
- [[Enemigos]]
- [[IA]]

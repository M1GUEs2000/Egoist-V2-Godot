---
title: Orbe de Impulso
tags:
  - egoist
  - enemigo
  - gameplay
  - traversal
  - sistema
status: active
system_status: E2
hito: H1
aliases:
  - LiftOrbEnemy
---

# Orbe de Impulso

Enemigo de traversal: una bola flotante de 1 m de diámetro que, al morir, **eleva recto hacia arriba todo lo que esté cerca**. Matarla en el aire devuelve el doble salto como cualquier kill (ver [[Reset Aereo por Kill]]), y además el estallido te sube unos 5-6 m.

## Base técnica

- `LiftOrbEnemy` (`enemies/lift_orb_enemy.gd`) extiende `EnemyBase`: compone `Health` (1 golpe), `Hurtbox` y `WorldMembership` en Ambos mundos.
- Escena: `enemies/lift_orb_enemy.tscn`. Hay una instancia de prueba en `stylized_scene_3`.
- No usa `GroundedEnemy` ni IA: es pasivo y solo viaja.

## Flota siempre

Nunca cae. `launch`, `push`, spike y piques no le hacen nada (`can_accept_vertical_control` devuelve `false`), y el stun lo deja **suspendido y quieto** en su lugar, sin retroceso ni inclinación, igual que el [[Flying Enemy]]. Durante el stun el viaje se pausa. Fuera de mundo sigue viajando.

## Viaje

Mismos knobs y misma semántica que el viaje de [[Plataformas Moviles]]: se tunea en **tiempo**, la velocidad sale de `distance / trip_duration`.

| Export | Qué es |
|---|---|
| `trip_duration` | Segundos que dura cada tramo. |
| `pause_between_trips` | Espera en cada extremo. |
| `trip_count` | Tramos antes de quedarse: 1 = solo ida, 2 = ida y vuelta. |
| `moves_forever` | Ida y vuelta infinito (ignora `trip_count`). |
| `direction` | Eje **local**: `(1,0,0)` a los lados, `(0,1,0)` arriba/abajo. En cero no viaja. |
| `distance` | Metros hasta el extremo. |

`hover_height` / `hover_frequency` solo mecen el `Visual`; la colisión no oscila.

## Impulso al morir

El área es un **cilindro** centrado en el orbe: `lift_radius` (4 m) de radio y `lift_height` (12 m) de alto total, o sea 6 m por encima y 6 m por debajo. Al morir se ve un instante ese cilindro exacto (`lift_flash_color`, `lift_flash_time`).

- **Jugador**: `Player.launch_arc` sin componente horizontal, el mismo arco de los [[Bloques]] de launch: altura y duración mandan (`lift_player_height` 5.5 m, `lift_player_duration` 1.1 s, cima en la mitad). `lift_player_lock_time` apaga el stick al salir para que la subida sea recta; saltar y dashear lo cortan. Con `lift_restores_air_resources` devuelve doble salto y airdash aunque lo hayas matado desde el suelo.
- **Enemigos**: `launch` + stun, en el orden del launcher. Quiebra cualquier poise, armadura incluida (`lift_enemy_height`, `lift_enemy_hang_time`, `lift_enemy_stun_time`).

El impulso sale **diferido al final del frame** de la muerte: si saliera en el acto, las reacciones del golpe que lo mató (hang del Floater, Mover del ataque) lo pisarían.

Verificado en vivo: el jugador sube ~5.3 m y un `AggressiveEnemyA` 5.5 m, stuneado y en el aire.

## Pendiente

- Tunear jugando: altura/duración del impulso, alto del cilindro, viaje.
- Decidir si el impulso también alcanza objetos físicos (hoy: jugador y enemigos).
- Lectura visual final (H3).

## Relacionado

- [[Enemigos]]
- [[Roster Enemigos]]
- [[Reset Aereo por Kill]]
- [[Plataformas Moviles]]
- [[Launcher y Aire]]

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
| Combo | `data/enemies/attacks/esfera_combo_sequence.tres`: 3 golpes ligeros de 0.22 s, sin clip, `auto_chain`, cada uno con su slash card blanca (inclinada, espejada, inclinada al reves). `poise_damage` 100 y `escape_fill` 1.0 por golpe: el combo entero llena 3/6 de la barra de escape |
| Velocidad | `chase_speed` / `strafe_speed` 9 en `GroundLocomotion` (el enemigo normal usa 5) |
| Alcance del combo | `attack_range` 2.0, cooldown 0.4 s |

## Cargas (pieza 3)

Los ataques **fuertes siempre cargan**: la carga es el `windup` de su `EnemyMeleeAttackOption` y se ve con un telegraph, no con una pose.

- **Ataque fuerte** (`esfera_heavy_option.tres` + `esfera_heavy_sequence.tres`): banda `3.2..6.0 m` (el minimo queda por encima del ring de espera, `attack_range 2.0 * 1.5 = 3.0`; ver [[Ataques Enemigos]]), carga `0.9 s`, lunge hasta 4 m en 0.2 s, un solo golpe de `damage_scale 2.0` con slash card grande, `escape_fill` 2.0 (un golpe pesado, el doble de uno ligero).
- **Telegraph**: `AttackChargeTelegraph` (nodo hijo `ChargeTelegraph`) escucha `MeleeAttack.charge_started`/`charge_ended` y dibuja el mismo aro de reloj del sweet spot (`SweetSpotIndicator`, el de la carga de la cuerda del Brazo) que se cierra exacto cuando sale el golpe, mientras el cuerpo (`Visual`) crece hasta `body_scale_peak`. El ataque no sabe como se ve su carga: solo emite las dos señales.
- **Tuning**: tiempos en `windup` de la opcion; aspecto en `data/enemies/attacks/esfera_charge_telegraph.tres` (`ChargeTelegraphTuning`: tamaño, altura y color del aro, crecimiento del cuerpo).
- Una carga cancelada (stun, muerte) tambien emite `charge_ended`: el aro se apaga y el cuerpo vuelve a su tamaño.

## Especiales

Cada uno es una `EnemyMeleeAttackOption` en `attack_options` (banda de distancia + peso), sin codigo nuevo. El minimo de toda banda va por encima del ring de espera (3.0 m).

| Especial | Banda | Carga | Detalle |
|---|---|---|---|
| Dash (`esfera_dash_option.tres`) | 6..12 m | 0.6 s | Como el lunge pero mucho mas veloz: hasta 11 m en 0.12 s (~90 m/s), frena a 1 m del objetivo. Un golpe de `damage_scale` 1.5 con slash card larga y horizontal, `escape_fill` 1.5. Carga con el mismo aro del ataque fuerte, mas corta. |

| Agarre (`GrabAttack`, un `RangedAttack`) | 8..16 m | 0.7 s | Proyectil dorado a 30 m/s, recto (sin homing) y de 1 s de vida, asi que se lee y se esquiva. Si conecta con el Player, `Projectile.player_pull_speed` (35 m/s) lo jala hacia la esfera con `Player.pull_toward` y lo deja a 1.2 m. El jugador lo corta saltando o dasheando. Hace 3 de daño y no stunea por si mismo. Parryable como cualquier proyectil: deflectarlo se lo devuelve a la esfera. Usa el mismo aro de carga que los demas. |

| Pusher (`esfera_pusher_option.tres`) | 3.2..5.5 m | 0.8 s | Lunge de hasta 3.5 m y un golpe de `damage_scale` 1.5; a los 0.3 de la ventana el `AttackMovementProfile.enemy_push` (30 m/s a 20°) lo manda volando via `Player.push()`, que exige estar stuneado (lo esta: `poise_damage` 100). `escape_fill` 2.0. |
| Lanzador (`esfera_launcher_option.tres`) | 3.2..5.0 m | 0.85 s | Todo vive en `esfera_launcher_sequence.tres`, un `AttackSequence` de 5 pasos con `auto_chain`: (1) golpe con `advance_on_hit`; (2) el que SUBE (`requires_previous_hit`): su `AttackMovementProfile` pone `player_travel` (el atacante, o sea la esfera) y `enemy_travel` (quien recibe, o sea el Player) a 5 m hacia arriba a 20 m/s, cada uno con 1.4 s de Floater. Los dos arrancan AL CERRAR la ventana de daño (`player_travel_at_window_end` y `enemy_travel_at = WINDOW_END`): subir durante el swing sacaba a la esfera del alcance de su propio golpe y el Player no se elevaba; (3) y (4) golpes aereos; (5) remate con `enemy_push` (30 m/s a 10 grados, via `Player.push()`). Cada paso exige que el anterior haya conectado, asi que si el primer golpe falla no hay combo. El stun de cada paso es su propio `StunSettings` (`escape_fill` 1 / 1.5 / 1 / 1 / 2). |

### Color de la carga

Cada especial se lee por el color de su aro (`charge_color`, en la opcion o en el `RangedAttack`; transparente = el color del tuning del telegraph):

| Ataque | Color |
|---|---|
| Ataque fuerte (dash corto) | Amarillo |
| Dash lejos | Verde |
| Agarre | Morado |
| Pusher | Naranja |
| Lanzador | Celeste |

El agarre es un `RangedAttack` (y no una opcion melee) porque el arbol de LimboAI solo conoce los estados `ATTACK_MELEE` (`MeleeAttack`) y `ATTACK_RANGED` (`RangedAttack`). Sin `AttackLoadout`, la esfera equipa los dos.

Los cinco especiales estan hechos. El lanzador es el unico que mueve a la esfera: el hook es `request_attack_mover` en `GroundedEnemy`, que `AttackMovement` llama para el `player_travel` de un atacante enemigo (el `request_mover` de un enemigo tiene un gate pensado para cuando LO golpean). Ignora los perfiles `only_floater`, asi que los combos de siempre no cambian.

## IA veloz

No hay arbol ni codigo propio: la esfera usa el mismo `GroundedEnemy` y el arbol de LimboAI de siempre (`EnemyLimboTreeBuilder`), y su personalidad sale de knobs en `esfera_enemy.tscn` (ver [[Comportamientos]]). Es el criterio de [[Ataques Enemigos]]: agregar o cambiar un ataque es un Resource, no una rama del arbol.

| Eje | Knob | Esfera | Enemigo comun |
|---|---|---|---|
| Ritmo entre combos | `attack_pause_min/max` | 0.25 / 0.6 s | 0.8 / 1.6 s |
| Giro dentro del combo | `combo_turn_speed` / `combo_swing_turn_speed` | 240 / 30 °/s | 120 / 20 |
| Esquive reactivo al telegraph del player | `evade_chance`, `evade_reaction_time`, `evade_cooldown`, `evade_distance`, `evade_duration`, `evade_range` | 0.5, 0.08 s, 1.5 s, 4 m, 0.2 s, 6 m | 0.3, 0.2 s, 4 s, 3 m, 0.45 s, 3.5 m |
| Velocidad | `chase_speed`, `strafe_speed`, `backpedal_speed` | 9, 9, 8 | 3, 3.2, 2.8 |
| Percepcion | `vision_range`, `vision_half_angle`, `alert_duration` | 20 m, 110 °, 0.15 s | 12 m, 70 °, 0.6 s |

**Variedad por pesos**: cada opcion declara su `selection_weight` y el sorteo se hace una vez por ventana, entre las bandas legales a esa distancia. Hoy: ataque fuerte 1.0, pusher 0.8, lanzador 1.2, dash 1.0 y agarre 1.0 (los dos ultimos se solapan en 8..12 m). El combo base solo es legal a menos de 2 m.

> [!warning] El ring de espera manda sobre el gesto
> Tras pegar, la esfera retrocede y orbita a `attack_range * melee_ring_fraction` = 3.0 m. Todas las bandas especiales empiezan en 3.2 m o mas (por encima del ring, regla de [[Ataques Enemigos]]), asi que **desde el ring siempre sale el combo cercano** y los especiales salen cuando el jugador esta mas lejos. Con un jugador muy veloz eso pasa solo; si en la prueba la esfera se siente de un solo gesto, el knob es `melee_ring_fraction`.

## La slash card es el unico visual

`MeleeAttack` solo dibujaba la card de un paso si el clip tenia nombre (emitia `visual_clip_started`). `begin_sequence_step_damage_window` ahora anota el `AttackClip` del paso cuando su nombre es vacio, asi la card sale en la ventana de daño del paso (`hitbox_open/close`) sin tocar a los enemigos con animacion.

## Pendiente

- Tunear jugando la IA veloz (pausas, esquive y pesos de arriba) y el combo aereo del lanzador (`distance`, `speed` y `float_duration` de los dos Movers). El combo aereo funciona con el modo juggle de `Player.request_mover` (stuneado, el Mover y el Floater siguen corriendo); si el golpe que debia stunear no conecta, no hay combo.

## Relacionado

- [[Ataques Enemigos]]
- [[Enemigos]]
- [[IA]]

---
title: Roster Enemigos
tags:
  - egoist
  - enemigo
  - roadmap
status: active
hito: H1
---

# Roster Enemigos

Roster por hito y area. H1 usa placeholders claros; arte final entra H3.

## H1 - Playa

| Tipo | Mundo/cordura | Estado |
|---|---|---|
| [[Melee Living]] | Living, Sane | `grounded_enemy.tscn` provee el comportamiento base y se prueba en `test_scene`; falta instanciar/configurar su variante Living y tunearla dentro de Playa. |
| [[Ranged Dead]] | Dead, Sane/Not so sane | Prefab `ranged_dead.tscn` y mecanica existentes en `test_scene`; falta integrarlo y tunearlo dentro de Playa. |
| [[Armored Enemy]] | Living o Dead | El flag `armored` existe y se prueba en instancias de `test_scene`; falta su lectura/prefab final y colocarlo/tunearlo en Playa. |
| Enemigo de world switch | Sigue el default de `grounded_enemy.tscn` | Escena `world_switch_enemy.tscn` lista: al morir voltea el mundo de todos. Late con el color del mundo opuesto (ver [[Afiliacion de Mundo]]). Falta tunear jugando. |
| [[Ultra Agresivo]] | Sigue el default de `grounded_enemy.tscn` (Dead) | Prefab `ultra_aggressive_enemy.tscn` listo: berserker carmesi con cuernos, ataca al jugador Y a otros enemigos con histeresis de target. Es el motor de [[Ecosistema Vivo]]. Stats de primer pase, falta tunear jugando. *(2026-07-13)* |
| Enemigo de la grieta | Sigue el default de `grounded_enemy.tscn` | Prefab `rift_enemy.tscn` listo: el primer golpe recibido arranca su reloj y, al cumplirse, se va al otro mundo dejando una [[Grieta]] cruzable. Irse no voltea el mundo — cruzar la grieta si. Modulo `RiftSpawner`, ver [[Afiliacion de Mundo]]. Falta headless y tunear jugando. *(2026-07-13)* |
| Enemigo hibrido | Sigue el default de `grounded_enemy.tscn` (Dead) | Prefab `hybrid_enemy.tscn` listo: melee + ranged por `AttackLoadout` (elige por distancia) y `WorldSwitchTrigger` en `ON_DEATH` — matarlo voltea el mundo. Ver [[Ataques Enemigos]]. Stats de primer pase, falta tunear jugando. *(2026-07-13)* |
| [[Orbe de Impulso]] | Ambos | Prefab `lift_orb_enemy.tscn` listo: flota, viaja con los knobs de las plataformas moviles y al morir eleva recto (5.5 m) al jugador y enemigos en un cilindro de 4 m de radio. Falta tunear jugando. *(2026-09-29)* |

## H2+

- Jefe Playa.
- Enemigos ligados a NPCs/mascaras.
- [[Flying Enemy]]: prototipo implementado para patrulla horizontal, aleteo y stun suspendido; falta decidir combate, comportamiento reactivo y rol en el roster.
- Animales como enemigos.
- Insane que atacan todo.
- Enemigo n-patas con locomocion procedural (IK por pata) — idea no comprometida, ver [[ideas]].
- **Enemigo "Rescatista" / cuerda** (idea 2026-07-09): si el jugador tira a un
  enemigo al vacio, este NPC le lanza una cuerda, lo agarra y lo trepa de vuelta
  a la plataforma. Contra-mecanica a los knockback/launcher del jugador (Mazo
  tumba masas, launchers al vacio). Preguntas de diseno pendientes:
  - Alcance/tiempo de reaccion de la cuerda (no debe salvar siempre; ventana).
  - Si el jugador puede cortar la cuerda o interrumpir el rescate golpeando al
    rescatista o al que cae.
  - Si rescata a cualquiera o solo a aliados de su mundo/cordura.
  - Que pasa si lanzan al rescatista mismo al vacio.
  - Reusa el sistema de launch/fall del player o uno propio para el enemigo caido.
  - Ver [[Ataques Enemigos]] y [[Estados de Combate Enemigo]] para el estado nuevo.

## Por areas desde la boveda vieja

| Area/entorno | Enemigos |
|---|---|
| Beach / Outskirts / Building | Sane |
| Flying rocks | Sane, world switch avanzado |
| Ruined flying boat | Not so sane |
| Flying woods | Sane, Insane, kill-switch-world |
| Waterfall | Not so sane, chase |
| Fortress | Sane, armored, Insane boss |

## Relacionado

- [[Areas]]
- [[Mascaras y Cordura]]
- [[Jefes]]

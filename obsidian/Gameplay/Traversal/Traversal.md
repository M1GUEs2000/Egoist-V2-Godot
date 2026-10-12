---
title: Traversal
tags:
  - egoist
  - gameplay
  - sistema
  - traversal
status: active
system_status: E2
hito: H1
---

# Traversal

Traversal cubre movimiento, salto, airdash, momentum, cadenas, bloques y world switch como herramientas de exploracion y plataforming.

Esta nota es el indice del sistema. El detalle vive en una subnota por modulo o tipo de movimiento para que el nodo no se vuelva un cajon mezclado.

## Implementado en Godot

| Pieza | Modulos | Estado | Nota |
|---|---|---|---|
| Movimiento base | `Player`, `PlayerLocomotion` | E3 | [[Movimiento Base]] |
| Valores para niveles | Distancias de salto, dash y pared | — | [[Valores Traversal]] |
| Sprint | `PlayerSprint` | E2 | [[Sprint]] |
| Dash / airdash | `PlayerDash` | E3 | [[Dash y Airdash]] |
| Launcher / aire | `PlayerLauncher` | E2 | [[Launcher y Aire]] |
| Momentum por bump | `Player.bump()`, `Player.clamp_max_speed()` | E2 | [[Momentum y Bump]] |
| Wall slide / wall jump | `PlayerWallSlide`, `WallImpulseSurface` | E2 | [[Wall Slide y Wall Jump]] |
| Ledge grab y trepada | `LedgeProbe`, `PlayerArm`, `PlayerArmGrab` | E3 | [[Ledge Grab]] |
| Floor slide (plataforma + regulador) | `PlayerFloorSlide`, `FloorSlideSurface`, `FloorSlideTuning` | E2 | [[Floor Slide]] |
| Plataformas (pieza componible) | `Platform` + `WorldMembership`, `WorldBurnPaint` | E1 | [[Plataformas]] |
| Plataformas móviles y giratorias | `Platform.enable_move` / `enable_spin`, preset `MovingPlatform` | E1 | [[Plataformas Moviles]] |
| Plataformas caedizas | `Platform.enable_fall`, preset `FallingPlatform` | E1 | [[Plataformas Caedizas]] |
| Push (empuje en arco a enemigos) | `PushSettings` | E4 | [[Push]] |
| Rebote en enemigos | `PlayerEnemyBounce` | E1 | [[Rebote en Enemigos]] |
| Reset aereo por kill / carga | `PlayerAirKillReset` | E3 | [[Reset Aereo por Kill]] |
| Checkpoints | `Checkpoint`, `CheckpointTuning`, `Player.set_respawn_transform()` | E2 | [[Checkpoints]] |
| World switch | `WorldManager`, `WorldMembership`, `WorldSwitchTrigger`, `ActionWorldSwitchModifier` | E2 | [[World Switch]] |
| Grieta | `WorldRift`, `WorldRiftTuning`, `RiftSpawner` | E3 | [[Grieta]] |
| Bloques traversal | `TraversalBlock`, `BreakOnDeath`, `SpikeWall` | E2 | [[Bloques]] |
| Cadenas | `PlayerSwing` | E0 | [[Cadenas]] |
| Occlusion fade de camara | `CameraOcclusionFade` | E2 | [[Occlusion Fade de Camara]] |
| Landing indicator | `LandingIndicator` | E4 | [[Landing Indicator]] |
| Impulse Area (zona verde) | `GreenJumpZone`, `GreenJumpZoneTuning` | E2 | [[Impulse Area]] |
| Helping Hand (mano amiga / tether reactivo) | `GreenJumpZoneTetherTip`, `VfxTether`, `GreenJumpZone` | E2 | [[Helping Hand]] |
| Colores de mundo | `World.world_color()` | E2 | [[Colores de mundo]] |

## Reglas madre del nodo

> [!important]
> Dodge no cambia mundo automaticamente. Dodge puede disparar switch solo si una maldicion/bonus lo modifico.

> [!important]
> Ninguna pieza hardcodea color en su `.tscn`: todo se tiñe desde `World`. La convencion de
> mundo y de feature vive en [[Colores de mundo]], que es su unica fuente de verdad.

- El feel de traversal se valida jugando; headless solo confirma que no este roto.
- Los valores de movimiento viven en tuning (`PlayerTuning` o exports del nodo cuando corresponda), no como constantes nuevas de paso.
- H1 prioriza lectura mecanica y greybox: nada de arte final antes de H3.
- **Contrato dash + bloques:** el volumen de cualquier dash (dodge terrestre, airdash o `force_dash`) activa los `TraversalBlock` que atraviesa, igual que un golpe de arma. La activacion respeta `hit_cooldown`; no abre el `DashHitbox`, por lo que un dodge sin barra no genera un impacto de dano contra enemigos.

## Pendiente H1

- Implementar [[Cadenas]] con agarre, subir/bajar, impulso de salida y cooldown de reagarre.
- Construir un greybox de [[Playa]] con loop salto + airdash + switch + bloques.
- Probar que no haya softlocks si el jugador consume mal un switch.

Lo que todavia no existe vive en el kanban ([[tareas]]) o, si no esta comprometido, en [[ideas]].

## Relacionado

- [[Combate]]
- [[Areas]]
- [[hitos]]

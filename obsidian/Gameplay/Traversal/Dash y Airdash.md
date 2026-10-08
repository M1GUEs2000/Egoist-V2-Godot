---
title: Dash y Airdash
tags:
  - egoist
  - gameplay
  - sistema
  - traversal
status: active
system_status: E2
hito: H1
---

# Dash y Airdash

Dash defensivo/ofensivo y su variante aerea. Implementado en `PlayerDash`.

## Reglas actuales

- **Dodge:** choca con enemigos y objetos, no los traspasa. *(2026-07-06)*
- Si hay barra, el dodge puede hacer dano, pero no aplica stun; el stun del dash normal es 0 en suelo y aire. *(2026-07-07)*
- **Dash ofensivo** (`PlayerDash.force_dash`, ej. el X cargado de la espada): atraviesa enemigos y choca con objetos.
- La diferencia es el flag `pass_through_enemies` en `_start_dash`: solo el ofensivo quita la capa `enemy` del `collision_mask`.
- **Particulas brillantes:** emisor `DashParticles` (`GPUParticles3D`, hijo de `Dash`) que `PlayerDash` prende en `_start_dash` y apaga en `_end_dash`. El color NO se hardcodea: se pinta desde `World.COLOR_TRAVERSAL_DASH` en `_tint_particles_from_world` (ver [[Colores de mundo]]); el material del `.tscn` es solo preview. El bloom lo da el `WorldEnvironment` con glow. Look tuneable en el `ParticleProcessMaterial`. *(2026-07-10)*

- **Airdash = empuje, no dash:** en el aire el dodge no hace el dash lineal, sino un empujón tipo wall jump hacia donde apunta el stick (sin stick, hacia adelante), a `airdash_push_angle` (15°) sobre el horizonte. La fuerza es `airdash_push_power_percent` del wall jump pleno (`wall_slide_wall_jump_h_max`/`_v_max`, con sprint). Después mandan gravedad y momentum; la distancia sale de la fuerza. Reusa `PlayerWallSlide.launch_from_support` con `elevation_deg`. Antes de salir el jugador queda quieto `airdash_push_delay` (0.1 s); al salir dispara el paquete del doble salto (aro parado mirando la salida en `airdash_push_vfx_offset`, con su duración multiplicada por `airdash_push_vfx_duration_scale`, siluetas y estela verde). No tiene i-frames, daño, partículas de dash ni activa bloques. *(2026-10-07)*
- **Recarga del airdash:** tocar suelo, `restore_airdash` (bloques, [[Reset Aereo por Kill]]) y **engancharse a un wall slide** (ver [[Wall Slide y Wall Jump]]). *(2026-08-10)*
- **Activacion de bloques:** el volumen de todo dash (`dodge`, airdash y `force_dash`) activa cualquier `TraversalBlock` que atraviesa, incluso sin barra. Respeta el `hit_cooldown` del bloque. Esta ruta no abre el `DashHitbox`, asi que no dispara reacciones de impacto en enemigos sin hacer dano. El feedback de golpe vive en el bloque, igual que para Espada y Mazo.

## World switch

> [!important]
> Dodge no cambia mundo automaticamente. Dodge puede disparar switch solo si una maldicion/bonus lo modifico.

El cambio de mundo vive en [[World Switch]], no en dash por defecto.

## Relacionado

- [[Movimiento Base]]
- [[World Switch]]
- [[Combate]]
- [[Afterimages]] — siluetas del dash; un `force_dash` que costo barra sale con el color de combate
- [[Traversal]]

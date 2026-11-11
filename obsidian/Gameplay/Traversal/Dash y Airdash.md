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
- **Particulas brillantes:** emisor `DashParticles` (`GPUParticles3D`, hijo de `Dash`) que `PlayerDash` prende en `_start_dash` y apaga en `_end_dash`. El color NO se hardcodea: se pinta desde `World.COLOR_TRAVERSAL_DASH` en `_tint_particles_from_world` (ver [[Colores de mundo]]); el material del `.tscn` es solo preview. El bloom lo da el `WorldEnvironment` con glow. Look tuneable en el `ParticleProcessMaterial`. *(2026-07-10)* Desde 2026-10-08 solo lo usa el `force_dash`.
- **Dash de humo:** el `dodge` en suelo y el empujón aéreo ya no sacan partículas ni siluetas: los pinta `DashSmoke` (`visual/dash_smoke.tscn`, hijo del Player). La mitad trasera/baja del cuerpo se deshace en humo (corte por instance uniforms `dash_cut_*` del `pixel_toon`) y salen estelas verdes `#C1FE1A` planas de frente a cámara que pasan por encima y por debajo de humo gris-negro, más escamas. Suelo: `start(dir)`/`stop()` desde `_start_dash`/`_end_dash`; aire: `burst(dir)` desde `burst_air_push` durante `air_emit_time`. Forma y tiempos en `data/dash_smoke_tuning.tres`; color/ruido de cada capa en `visual/dash_smoke_{estela,highlight,humo}.tres`. El `force_dash` conserva partículas y siluetas. Fuente de arte: escena `DashHumo` de `tools/art_sources/slash_vfx_anatomy.blend`. Visto en juego por Tutupa. *(2026-10-08)*
- **Dash de humo de los golpes pagados:** el mismo efecto, segundo nodo `MeterDashSmoke` (otra instancia de `visual/dash_smoke.tscn` en el Player), sale mientras un gesto pagado —RT o cargado, `WeaponBase.is_paid_attack_playing()`— desplaza al jugador. `Player._update_meter_dash_smoke` lo pide cada frame antes de cualquier return (el golpe mueve por dash, Mover o Pusher) y `DashSmoke.follow` lo prende solo con velocidad horizontal ≥ `follow_min_speed` (3 m/s, `dash_smoke_tuning.tres`). Comparte el tuning de forma y el humo negro con el dash verde; cambia el color: `color_profile` apunta a `data/mesh_afterimages_tuning.tres` (el MISMO recurso de las [[Afterimages]] de combate), así que estelas, highlight, filo y escamas salen en el gradiente magenta ↔ cian de las siluetas, con su mismo `pingpong` (`gradient_span` × `snapshot_interval`) pasado a tiempo de nacimiento de cada muestra. Las cintas usan `visual/dash_smoke_meter_{estela,highlight}.tres` (`use_vertex_color` del shader). Las siluetas magenta siguen saliendo igual. Con [[Sweet Spots|sweet spot]] (`WeaponBase.sweet_spot`) suma `sweet_spot_extra_streaks` (3) estelas y multiplica los highlights por `sweet_spot_highlight_multiplier` (×2); son cintas `sweet_only` creadas al final del reparto, así que no le cambian la forma a las de siempre. El corte del cuerpo tiene dueño (`DashSmoke._cut_owner`): manda el último dash que arrancó. Falta que Tutupa lo vea jugando. *(2026-10-09)*

- **Airdash = empuje, no dash:** en el aire el dodge no hace el dash lineal, sino un empujón tipo wall jump hacia donde apunta el stick (sin stick, hacia adelante), a `airdash_push_angle` (15°) sobre el horizonte. La fuerza es `airdash_push_power_percent` del wall jump pleno (`wall_slide_wall_jump_h_max`/`_v_max`, con sprint). Después mandan gravedad y momentum; la distancia sale de la fuerza. Reusa `PlayerWallSlide.launch_from_support` con `elevation_deg`. Antes de salir el jugador queda quieto `airdash_push_delay` (0.1 s); al salir dispara el dash de humo (`DashSmoke.burst`; el paquete del doble salto queda solo como fallback si el Player no tiene `DashSmoke`). No tiene i-frames, daño, partículas de dash ni activa bloques. *(2026-10-07)*
- **Dodge de suelo que se sale del borde:** cuenta como aire. Mientras dura, si no hay piso debajo el Player pasa a `AIRBORNE` (sin coyote: el dodge ya fue un impulso propio), y `PlayerDash.can_dash_jump` exige piso real. Así, dashear al vacío y saltar gasta el doble salto en vez de salir como salto de piso o rebote tras dash gratis. Falta que Tutupa lo pruebe jugando. *(2026-10-19)*
- **Recarga del airdash:** tocar suelo, `restore_airdash` (bloques, [[Reset Aereo por Kill]]) y **engancharse a un wall slide** (ver [[Wall Slide y Wall Jump]]). *(2026-08-10)*
- **Varios airdashes por salto:** `PlayerTuning.air_dash_max_charges` (1 por defecto, el comportamiento de siempre). `PlayerDash` cuenta los usados (`_airdashes_used`) y los repone todos juntos con los mismos restauradores de arriba. `airdash_changed(available)` sigue diciendo solo si queda alguno. *(2026-11-11)*
- **Menu de debug F3** (`ui/player_debug_menu.gd`, lo agrega GameManager): botones − / + para `dash_max_charges` (tierra) y `air_dash_max_charges` (aire), y casillas para apagar el doble salto (`Player.double_jump_enabled`) y el [[Brazo]] (`PlayerArm.enabled`). Los números se escriben en el `PlayerTuning` en memoria (no tocan el `.tres`); `PlayerDash.refresh_charges()` re-emite las señales del HUD. Los botones no toman foco, así que el mando sigue moviendo al jugador. Falta que Tutupa lo pruebe. *(2026-11-11)*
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

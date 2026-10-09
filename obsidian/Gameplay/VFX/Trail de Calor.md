---
title: Trail de Calor
tags:
  - egoist
  - gameplay
  - vfx
  - traversal
status: active
system_status: E4
hito: H1
---

# Trail de Calor

Estela de calor en las **manos** del Player despues de los saltos de rebote. Subnota de [[VFX]].

| Pieza | Archivo |
|---|---|
| Nodo | `visual/hand_heat_trail.gd` (`HandHeatTrail`) · escena `visual/hand_heat_trail.tscn`, instanciada en `player.tscn` |
| Shaders | `visual/hand_heat_trail_estela.gdshader` (cinta dither) · `visual/hand_heat_trail_calor.gdshader` (distorsion de pantalla) |
| Tuning | `HandHeatTrailTuning` → `data/hand_heat_trail_tuning.tres` |

## Cuando sale

| Gesto | Donde se dispara |
|---|---|
| Wall jump y [[Wall Slide y Wall Jump#Wall Bounce\|Wall Bounce]] | `PlayerWallSlide._fire_wall_jump()` — al **despegar**, no al apretar: la pausa del rebote es quieta. |
| Salto que sale del rol | `Player._fire_roll_released_jump()` |

`burst()` emite `emit_time` segundos (llamarlo de nuevo extiende el tiempo) y se corta al tocar
suelo pasado `floor_grace`. No sale por `VfxInjector`: es un nodo fijo del Player, como el humo del
[[Dash y Airdash|dash]].

## Dos capas por mano

Cada mano (`hand_l`, `hand_r`) deja dos cintas camera-facing en mundo (`ImmediateMesh`, `top_level`),
muestreadas de la pose global del hueso:

- **Calor**: banda ancha que desplaza la pantalla con ruido (`hint_screen_texture`). Se dibuja
  primero.
- **Estela**: cinta fina con la mascara `TrailMask` de Blender y dither Bayer.

`UV.x` = edad de la muestra, `UV.y` = a lo ancho. `max_segment_length` corta la cinta ante un
teleport en vez de tender una banda recta.

## Tuning

| Grupo | Knobs |
|---|---|
| Disparo | `bones`, `emit_time` (0.5 s), `floor_grace` (0.1 s) |
| Estela | `estela_half_width` (0.045), `estela_lifetime` (0.3 s) |
| Calor | `calor_half_width` (0.19), `calor_lifetime` (0.38 s) |
| Muestreo | `min_sample_distance`, `max_segment_length` |

Color: `set_tint(color)` escribe el `tint_color` de instancia de las cintas.

## Verificacion

E4: aprobado por Tutupa jugando (2026-10-08).

## Relacionado

- [[VFX]]
- [[Wall Slide y Wall Jump]]
- [[Trail]]

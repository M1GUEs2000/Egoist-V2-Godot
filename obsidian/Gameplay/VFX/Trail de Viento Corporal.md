---
title: Trail de Viento Corporal
tags:
  - egoist
  - gameplay
  - vfx
  - traversal
status: active
system_status: E2
hito: H1
---

# Trail de Viento Corporal

Seis cintas de viento **transparente luminoso con desenfoque gaussiano** que salen del cuerpo del Player (desde la espalda hasta las piernas) cuando alcanza las velocidades de [[Floor Slide|landing roll]]. Subnota de [[VFX]].

| Pieza | Archivo |
|---|---|
| Nodo | `visual/body_wind_trail.gd` (`BodyWindTrail`) · escena `visual/body_wind_trail.tscn`, instanciada en `player/player.tscn` |
| Shader | `visual/body_wind_trail.gdshader` · material `visual/body_wind_trail.tres` |
| Tuning | `BodyWindTrailTuning` → `data/body_wind_trail_tuning.tres` |
| Referencia Blender | `tools/art_sources/slash_vfx_anatomy.blend`, escena `TrailAire` (`Trails_Cuerpo`, `TrailVientoLuz`) |

## Cuando sale

Lee los mismos umbrales que `PlayerLandingRoll.try_start()` directamente desde `PlayerTuning` (una sola fuente de verdad, nunca se desincroniza al retunear el rol):

- Velocidad horizontal `>= PlayerTuning.landing_roll_min_speed` (hoy `15.0 m/s`), **o**
- Velocidad de caida `>= PlayerTuning.landing_roll_min_fall_speed` (hoy `25.0 m/s`).

Se enciende suavemente en `fade_in_time` (0.12 s) y se apaga suavemente en `fade_out_time` (0.18 s). No sale por `VfxInjector`: es un nodo fijo en `player.tscn`, igual que [[Trail de Calor]] y el dash de humo.

## 6 puntos y ritmo 4 de 6

Seis sockets en espacio local del `Player` (`-Z` frente, `+Z` espalda, `+Y` altura, `-X` izquierda, `+X` derecha) — anclados al cuerpo y no a `Visual` para que el espejado `scale.x = -1` del wall run no invierta ni salte las cintas:

| Socket | Offset local (`Player`) | Fase |
|---|---|---|
| `P1 EspaldaAlta_L` | `(-0.14, 1.40, 0.13)` | `0/6` |
| `P2 EspaldaAlta_R` | `( 0.14, 1.38, 0.13)` | `3/6` |
| `P3 EspaldaBaja_L` | `(-0.11, 1.10, 0.12)` | `5/6` |
| `P4 Cadera_R` | `( 0.12, 0.94, 0.12)` | `1/6` |
| `P5 Muslo_L` | `(-0.12, 0.66, 0.08)` | `2/6` |
| `P6 Pantorrilla_R` | `( 0.12, 0.32, 0.07)` | `4/6` |

Cada cinta corre con ciclo de `cycle_duration` (1.5 s) y `active_fraction = 4/6` (~0.6667): en todo momento hay **4 cintas activas** (una naciendo, dos corriendo, una soltando) y **2 en pausa**, relevandose sin cortes secos.

## Forma y shader optico

- **De gruesa a fina:** nace ancha en el cuerpo (`head_width = 0.29 m`) y se afina suavemente hacia la punta (`tip_width = 0.035 m`) con `pow(1 - u, 0.85)`. Largo objetivo escalonado `2.85–3.60 m` en mundo, con ondulacion organica fija al recorrido y torsion suave (`twist_degrees = 28°`) sobre cintas camera-facing (`ImmediateMesh`, `top_level = true`, `cast_shadow = OFF`).
- **100 % transparente (sin pintura blanca):** `body_wind_trail.gdshader` usa `render_mode blend_mix, unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled` y muestrea `hint_screen_texture` (`filter_linear_mipmap`) con un **kernel gaussiano 3x3 + mipmap LOD** y leve refraccion de aire, devolviendo el fondo desenfocado aclarado (`bg_blur * (1 + brightness_boost) + brightness_lift`) modulado por una mascara transversal gaussiana suave (`pow(smoothstep(1, 0, abs(UV.y * 2 - 1)), 2.2)`) y ruido estirado de flujo (`6.5 × 1.6`, rango `[0.65, 1.2]`).
- **Compatible con `PixelArtViewport` y `PixelArtOutlinePost`:** al no escribir profundidad ni roughness/normal, no genera contornos oscuros propios ni ensucia la paleta de outlines; su `ALPHA` suave se compone encima de `PixelArtOutlinePost` (`render_priority = -128`).

## Tuning

| Grupo | Archivo | Knobs clave |
|---|---|---|
| Activacion | `data/body_wind_trail_tuning.tres` | `enabled`, `use_landing_roll_thresholds`, `only_while_airborne`, `respect_slide_ceiling`, `fade_in_time`, `fade_out_time` |
| Ritmo | `data/body_wind_trail_tuning.tres` | `cycle_duration`, `active_fraction`, `birth_fade_fraction`, `release_fade_fraction`, `strand_phases` |
| Forma y puntos | `data/body_wind_trail_tuning.tres` | `head_width`, `tip_width`, `taper_exponent`, `trail_length_min/max`, `sample_lifetime`, `wobble_*`, `twist_degrees`, `socket_offsets` |
| Optica y mascara | `visual/body_wind_trail.tres` | `brightness_boost`, `brightness_lift`, `blur_radius`, `blur_lod`, `refract_strength`, `opacity`, `edge_power`, `flow_*` |

## Verificacion

Estado **E2**: implementado con knobs en `.tres`, pendiente de integracion con el Tester y aprobacion de feel jugando por Tutupa.

## Relacionado

- [[VFX]]
- [[Trail de Calor]]
- [[Trail]]
- [[Floor Slide]]

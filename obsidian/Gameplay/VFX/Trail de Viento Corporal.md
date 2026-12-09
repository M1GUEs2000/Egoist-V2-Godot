---
title: Trail de Viento Corporal
tags:
  - egoist
  - gameplay
  - vfx
  - traversal
status: active
system_status: E3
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

Un solo sistema cubre tanto la **velocidad alta** como los **eventos de rebote/impulso** (reemplaza al viejo [[Trail de Calor]] de las manos, que ya no se monta en `player.tscn`):

1. **Por velocidad (trail normal):** lee los mismos umbrales que `PlayerLandingRoll.try_start()` directo desde `PlayerTuning`:
   - Velocidad horizontal `>= PlayerTuning.landing_roll_min_speed` (hoy `15.0 m/s`), **o**
   - Velocidad de caida `>= PlayerTuning.landing_roll_min_fall_speed` (hoy `25.0 m/s`).
   Se enciende suavemente en `fade_in_time` (0.12 s) y se apaga suavemente en `fade_out_time` (0.18 s).
2. **Por evento (`burst()`, con gradiente de brillo):** en los gestos donde antes salia el heat trail — **wall jump**, **Wall Bounce** (`PlayerWallSlide._fire_wall_jump`), **salto del landing roll** (`Player._fire_roll_released_jump`), **dash jump** (`Player._fire_dash_jump`) y **[[Impulse Area|zona verde de impulso]]** (`GreenJumpZone`) — el mismo `BodyWindTrail` se dispara de inmediato durante `event_burst_duration` (0.5 s, cortado al aterrizar tras `event_floor_grace = 0.1 s` si bajaste de velocidad) con un **gradiente de brillo** que arranca mas fuerte (`head_brightness_boost`, `head_brightness_lift`, `head_brightness_power`) y va perdiendo el brillo a lo largo de la cinta (`UV.x: 0 → 1`) y del burst (`COLOR.g`, regulado por `event_glow_decay`). Si seguis a velocidad de landing roll al terminar el burst, continua sin corte en el trail normal.

No sale por `VfxInjector`: es un nodo fijo en `player.tscn`, igual que el dash de humo.

## 6 puntos en huesos y ritmo 4 de 6

Seis sockets anclados directamente a huesos del `Skeleton3D` (`_skeleton.global_transform * (_skeleton.get_bone_global_pose(idx) * offset)`), igual que [[Trail de Calor]], para seguir la pose real del cuerpo en cualquier animacion (sprint inclinado, flips, rol, slide, wall run, balanceo). Si el `AnimationController` espeja `Visual` (`scale.x = -1` en wall run), el cambio de signo del determinante abre tramo nuevo para no cruzar la cinta de un lado al otro en un frame:

| Socket | Hueso (`Skeleton3D`) | Offset local del hueso | Fase |
|---|---|---|---|
| `P1 EspaldaAlta_L` | `spine_03` | `( 0.14,  0.26, -0.13)` | `0/6` |
| `P2 EspaldaAlta_R` | `spine_03` | `(-0.14,  0.24, -0.13)` | `3/6` |
| `P3 EspaldaBaja_L` | `spine_01` | `( 0.11,  0.11, -0.14)` | `5/6` |
| `P4 Cadera_R` | `pelvis` | `(-0.12, -0.01, -0.13)` | `1/6` |
| `P5 Muslo_L` | `thigh_l` | `( 0.02,  0.23,  0.09)` | `2/6` |
| `P6 Pantorrilla_R` | `calf_r` | `(-0.02,  0.16,  0.04)` | `4/6` |

Cada cinta corre con ciclo de `cycle_duration` (1.5 s) y `active_fraction = 4/6` (~0.6667): en todo momento hay **4 cintas activas** (una naciendo, dos corriendo, una soltando) y **2 en pausa**, relevandose sin cortes secos.

## Forma y shader optico

- **De gruesa a fina:** nace ancha en el cuerpo (`head_width = 0.29 m`) y se afina suavemente hacia la punta (`tip_width = 0.035 m`) con `pow(1 - u, 0.85)`. Largo objetivo escalonado `2.85–3.60 m` en mundo, con ondulacion organica fija al recorrido y torsion suave (`twist_degrees = 28°`) sobre cintas camera-facing (`ImmediateMesh`, `top_level = true`, `cast_shadow = OFF`).
- **100 % transparente (sin pintura blanca) + trama Bayer 4×4:** `body_wind_trail.gdshader` usa `render_mode blend_mix, unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled` y muestrea `hint_screen_texture` (`filter_linear_mipmap`) con un **kernel gaussiano 3x3 + mipmap LOD** y leve refraccion de aire, devolviendo el fondo desenfocado aclarado (`bg_blur * (1 + brightness_boost) + brightness_lift`) modulado por una mascara transversal gaussiana suave (`pow(smoothstep(1, 0, abs(UV.y * 2 - 1)), 2.2)`), ruido estirado de flujo (`6.5 × 1.6`, rango `[0.65, 1.2]`) y **dithering ordenado Bayer 4×4** (`Trama`: `dither_enabled`, `dither_pixel_size = 3.0`, `dither_strength = 1.0`, mismo patron que [[Trail de Calor]]).
- **Compatible con `PixelArtViewport` y `PixelArtOutlinePost`:** al no escribir profundidad ni roughness/normal, no genera contornos oscuros propios ni ensucia la paleta de outlines; su `ALPHA` suave se compone encima de `PixelArtOutlinePost` (`render_priority = -128`).

## Tuning

| Grupo | Archivo | Knobs clave |
|---|---|---|
| Activacion y eventos | `data/body_wind_trail_tuning.tres` | `enabled`, `use_landing_roll_thresholds`, `only_while_airborne`, `respect_slide_ceiling`, `fade_in_time`, `fade_out_time`, `event_burst_duration`, `event_floor_grace`, `event_glow_decay` |
| Ritmo | `data/body_wind_trail_tuning.tres` | `cycle_duration`, `active_fraction`, `birth_fade_fraction`, `release_fade_fraction`, `strand_phases` |
| Forma y puntos | `data/body_wind_trail_tuning.tres` | `head_width`, `tip_width`, `taper_exponent`, `trail_length_min/max`, `sample_lifetime`, `wobble_*`, `twist_degrees`, `socket_bones`, `socket_offsets` |
| Optica, brillo de eventos y trama | `visual/body_wind_trail.tres` | `brightness_boost`, `brightness_lift`, `head_brightness_boost`, `head_brightness_lift`, `head_brightness_power`, `blur_radius`, `blur_lod`, `refract_strength`, `opacity`, `edge_power`, `flow_*`, `dither_enabled`, `dither_pixel_size`, `dither_strength` |

## Verificacion

Estado **E3**: feel y tuning aprobados jugando por Tutupa (2026-12-09). Incluye anclaje a huesos, dithering Bayer 4×4, FOV +5 % en 0.2 s y unificacion de eventos con gradiente de brillo.

## Relacionado

- [[VFX]]
- [[Trail de Calor]]
- [[Trail]]
- [[Floor Slide]]

---
title: Trail de Dash Verde
tags:
  - egoist
  - gameplay
  - vfx
  - traversal
status: active
system_status: E2
hito: H1
---

# Trail de Dash Verde

Trail evaporativo continuo en segmentos con **dithering Bayer 4×4** que sale del cuerpo del Player durante el **dash terrestre y el airdash**. Subnota de [[VFX]].

| Pieza | Archivo |
|---|---|
| Nodo | `visual/body_evap_trail.gd` (`BodyEvapTrail`) · escena `visual/dash_trail.tscn`, instanciada como `DashTrail` en `player/player.tscn` |
| Shaders | `visual/body_evap_trail.gdshader` (estela) · `visual/body_dash_cut.gdshader` (dither Bayer 4×4 verde en todo el personaje) |
| Materiales | `visual/dash_trail_main.tres` (6 cintas principales) · `visual/dash_trail_thread.tres` (6 hebras finas) |
| Tuning | `BodyEvapTrailTuning` → `data/dash_trail_tuning.tres` |
| Referencia Blender | `tools/art_sources/slash_vfx_anatomy.blend`, escena `TrailDashVerde` (`TrailDashVerde_Shader`, `GN_EvapSepararArriba`) |

## Cuando sale y reusabilidad

- **Dodge terrestre:** `PlayerDash._start_dash()` llama `dash_trail.start(dir)` y `_end_dash()` llama `dash_trail.stop()` (solo en el dodge del jugador, no en `force_dash`).
- **Airdash / empujon aereo:** `Player.burst_air_push()` llama `dash_trail.burst(aim)` (emite durante `air_burst_duration = 0.24 s`).
- **Convivencia con `DashSmoke`:** `BodyEvapTrailTuning.replace_dash_smoke = true` por default reemplaza a `DashSmoke` en dodge terrestre y aereo (sin afectar `MeterDashSmoke` de combate). Apagarlo permite superponer ambos.
- **Reusable para sweetspot y cargados:** la clase `BodyEvapTrail` expone `start(dir, override_tuning)`, `burst(dir, duration, override_tuning)`, `stop()`, `set_tint(color)` y los 5 colores de la paleta viven como uniforms en sus `ShaderMaterial` — sumar un perfil de sweetspot o cargado es duplicar los `.tres` con otra paleta, sin cambiar el shader ni el script.

## Como funciona (sin costuras → evaporacion hacia arriba)

1. **100 % continuo en los 6 huesos del `Skeleton3D` y del largo real del desplazamiento:** usa los mismos 6 anclajes que [[Trail de Viento Corporal]] (`spine_03` ×2, `spine_01`, `pelvis`, `thigh_l`, `calf_r`), sin ciclo 4-de-6 ni techo fijo de metros: si el dash recorre 3 m, 10 m o 20 m, el trail cubre el desplazamiento completo (`u = 0..1` sobre `head_arc`) y se evapora entero por tiempo.
2. **Dos capas escalonadas en ladrillo:**
   - **6 cintas principales:** `0.32 m → 0.045 m` (`taper = 0.85`), `4` carriles transversales escalonados en ladrillo, `wobble = 0.13 m` (`freq = 0.3`), `twist = 28°`, `hold = 0.14 s`, `evap = 0.72 s`.
   - **6 hebras finas brillantes:** `0.068 m → 0.014 m` (`taper = 0.80`), `2` carriles escalonados, `wobble = 0.16 m` (`freq = 0.38`), `twist = 65°`, `hold = 0.18 s`, `evap = 0.78 s`, subida mas liviana (`rise_mult = 1.22`).
3. **Evaporacion progresiva de inicio a fin por segmentos independientes (nunca se dobla como latigo ni se retrae):**
   - Cada segmento combina su `t_birth` + una ola espacial `evap_wave_duration` (`0.45 s`) desde donde **empezo** el dash (`arc = 0`) hasta donde **termino** (`arc = head_arc`) + jitter organico chico (`-0.04..+0.08 s`): asi incluso en dashes muy rapidos (~0.15 s) la evaporacion barre claramente desde el punto de salida hacia el final.
   - Al vencer su hold, cada ladrillo sube en **`+Y`** a su propia altura (`0.55..1.75 m`, curva `pow(evap_life, 1.35)`), deriva suavemente a los lados (`±0.22 m`) y un poco hacia atras (`0.05..0.32 m`, nunca hacia el jugador).
   - En el shader, sus bordes locales (`UV2`) pasan de `1.0` (unido sin costuras) a una brizna ovalada suave entre `evap_life = 0..0.18`, su alpha cae con `pow(1 - evap_life, 1.35)` × erosion de ruido antes del **dither Bayer 4×4** (`dither_pixel_size = 2.0`), y se enfria por las 5 paradas exactas: `#BEFF31 → #81FF26 → #49FF30 → #1DCF7C → #00A89F`.
   - Va en pass transparente (`blend_mix`, `depth_draw_never`) para evitar contornos negros de `PixelArtOutlinePost` sobre los puntos dithered.
4. **Dithering Bayer 4×4 verde brillante en todo el personaje (`visual/body_dash_cut.gdshader`):**
   - Durante el dash terrestre y el airdash, `BodyEvapTrail` aplica temporalmente `body_dash_cut.gdshader` como `material_override` sobre todas las mallas skineadas del personaje (`Mannequin`, `Poncho`, `Hombrera`, `Brazo`, `BrazoHuesos`).
   - Todo el modelo se transforma al verde mas brillante (`#BEFF31`, emisivo `body_dither_energy = 1.65`) y se trama en puntos **Bayer 4×4** (`body_dither_coverage = 0.45`, `body_dither_pixel_size = 2.0`, con ruido organico `body_dither_noise = 0.18`).
   - Corre en pass transparente (`ALPHA = 1.0`, `depth_draw_never`) para que `PixelArtOutlinePost` no dibuje bordes negros sobre cada punto de la trama.
   - Entra rapido (`body_dither_in_time = 0.04 s`) y al terminar el dash/burst recompone al personaje a solido (`body_dither_out_time = 0.22 s`), devolviendo `material_override = null` cuando termina.

## Rendimiento

El costo es de CPU, no de GPU: un dash de 5 m deja ~650 ladrillos vivos (6 huesos × 6 carriles, cortes cada `segment_length` 0.28 m, ~1.3 s de vida) y la malla se rearma entera cada frame. Por eso se arma con **arrays indexados reusados** (`LayerBuf`: 4 vertices + 6 indices por quad, indices y `UV2` escritos una sola vez) en **una sola pasada** sobre los segmentos, con la evaporacion calculada una vez por frame en `_expire_segments` (`Seg.evap`), y se sube con un `add_surface_from_arrays` por capa. La version con `ImmediateMesh` (24 llamadas por quad y dos pasadas por la lista) trababa el juego al dashear. Si aun pesa, la palanca de tuning es la cantidad de ladrillos: `main_lanes`, `thread_lanes` y `segment_length` (cambian el look). *(2026-12-10)*

## Tuning

| Grupo | Archivo | Knobs clave |
|---|---|---|
| Activacion y segmentos | `data/dash_trail_tuning.tres` | `enabled`, `replace_dash_smoke`, `air_burst_duration`, `segment_length`, `max_segment_length` |
| Cintas y hebras | `data/dash_trail_tuning.tres` | `main_*` (`head_width`, `tip_width`, `lanes`, `hold_time`, `evap_duration`, `wobble_*`, `twist_degrees`) y `thread_*` |
| Evaporacion | `data/dash_trail_tuning.tres` | `evap_wave_duration`, `seg_delay_min/max`, `seg_rise_min/max`, `seg_rise_power`, `seg_lateral_max`, `seg_back_min/max` |
| Dither del cuerpo | `data/dash_trail_tuning.tres` | `body_dither_enabled`, `body_dither_color`, `body_dither_energy`, `body_dither_coverage`, `body_dither_noise`, `body_dither_noise_scale`, `body_dither_pixel_size`, `body_dither_in_time`, `body_dither_out_time` |
| Paleta, glow y trama | `visual/dash_trail_main.tres` · `visual/dash_trail_thread.tres` | `color_stop_0..4`, `base_glow`, `head_glow_boost`, `head_glow_power`, `seg_soften_end`, `evap_alpha_power`, `evap_erosion`, `dither_*` |

## Verificacion

Estado **E2**: implementado con knobs en `.tres` y conectado al dash terrestre y aereo; pendiente de integracion con el Tester y aprobacion de feel jugando por Tutupa.

## Relacionado

- [[VFX]]
- [[Trail de Viento Corporal]]
- [[Dash y Airdash]]

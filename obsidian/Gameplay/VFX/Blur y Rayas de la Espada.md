---
title: Blur y Rayas de la Espada
tags:
  - egoist
  - gameplay
  - vfx
  - combate
status: active
system_status: E2
hito: H1
---

# Blur y Rayas de la Espada

Dos capas que deja el swing de la [[Espada]] encima de (o en lugar de) la [[Trail|estela]]: un **blur** que desenfoca y aclara lo que se ve detrás de la hoja, y **rayas** de tinta del color de la hoja con centro negro que siguen el arco. Subnota de [[VFX]]. *(2026-12-15, pendiente de aprobar jugando)*

Port de la escena `TrailEspadas` de `C:/Users/Tutupa/Documents/Blender/Espadas_Cristal.blend` (objetos `TE_Viento_*` y `TE_Rayas_*`), que Tutupa aprobó renderizada.

| Pieza | Archivo |
|---|---|
| Nodo | `visual/sword_swing_fx.gd` (`SwordSwingFx`), nodo `SwingFx` en `combat/weapons/sword/sword.tscn` |
| Shaders | `visual/sword_swing_blur.gdshader` · `visual/sword_swing_streaks.gdshader` |
| Tuning | `data/weapons/sword/sword_swing_fx_tuning.gd` (`SwordSwingFxTuning`) · instancia `sword_swing_fx_tuning.tres` |

## Cuándo sale

Lo prende y apaga `SwordTrail` (`emit` / `stop`), así que sale con la misma ventana de daño que la estela y no hay un segundo lugar que lo decida. Al cortar el muestreo, lo dibujado se apaga solo por su edad.

## La hoja vigente

Cada swing muestrea la hoja que se ve: la **verde** en X y la **rosa** en Y (`SwordSwingFx.set_heavy`, que llama `Sword._show_blade`). Usa tres markers de `BladeMesh` por hoja: `Grip` (el agarre), `GuardVerde` / `GuardRosa` y `TrailTip` / `TipRosa`. La rosa es un 31 % más larga, así que su blur y sus rayas llegan más lejos.

## Tiempo del swing

UV.x de las dos mallas es el tiempo desde que arrancó el swing, medido en `time_unit` (0.5 s = los 15 cuadros de Blender). El shader recibe `progress` (el x de ahora) y cada tramo tiene edad `(progress − x) / life`.

## Blur

- **Cinta:** el borde interno va de la guarda + `blur_inner_fraction` (12 %) del largo de la hoja, y el externo llega a la punta + `blur_tip_margin` (0.06 m).
- **Máscara:** nace entre edad 0 y 0.2 y se desvanece entre 0.16 y 1. A lo ancho es `pow(1 − |2y − 1|, 2.2)` por un ruido de flujo, y el arranque del swing entra fundido.
- **Óptica:** el mismo principio que [[Trail de Viento Corporal]], con screen texture, kernel gaussiano 3×3 más mipmap y trama Bayer 4×4. **Sin tinte:** aclara el fondo `1 + blur_brightness × máscara` (2.2, como en Blender) y lo deforma con `blur_refract`, que reemplaza el pase de calor del compositor.

## Rayas

- **Haces:** 3, a `streak_bands` (0.41 / 0.65 / 0.89) del largo agarre → punta, con 3 a 5 trazos cada uno, sorteados al arrancar el swing.
- **Variación por trazo:**
  - el radio se corre ± `streak_radius_jitter`;
  - el ancho, el temblor y su frecuencia salen al azar;
  - las puntas se afinan `max(0.06, sin(πu)^0.6)`;
  - cada trazo arranca en x ∈ `streak_start` y termina en x ∈ `streak_end`.
- **Ningún trazo pasa la punta:** el borde externo más el temblor quedan `streak_tip_clearance` antes. Tutupa marcó uno que se pasaba en Blender.
- **Shader:** el trazo es visible si `0 < edad < 1 − streak_break × ruido`, así la cola se rompe como tinta. Es negro donde `|2y − 1| < core` (uno de `streak_cores` por trazo) y del color de la hoja en el resto:
  - verde `#BEFF31` (`streak_color_light`);
  - rosa `#FF1A8C` (`streak_color_heavy`).
- **Render:** unshaded, sin sombras, opaco con `discard`. Es un solo efecto: el color entra por uniform.

## La estela clásica

La cinta de [[Trail]] queda **oculta** por defecto (`SwordTrailTuning.ribbon_visible = false`), porque en Blender Tutupa aprobó el look sin ella. Igual sigue muestreando, porque de ella salen la dirección del barrido y el punto de contacto de los golpes. Se oculta por capas (`layers = 0`) porque `WeaponBase._begin_swing_slash` reescribe `visible` en cada swing.

## Relacionado

- [[Espada]]
- [[Trail]]
- [[Trail de Viento Corporal]]
- [[VFX]]

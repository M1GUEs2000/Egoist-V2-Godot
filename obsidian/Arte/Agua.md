---
title: Agua
tags:
  - egoist
  - arte
  - sistema
status: active
system_status: E2
hito: H3
---

# Agua

El proyecto tiene **dos aguas**, cada una con su shader y su material:

| Agua | Archivos | Look |
|---|---|---|
| Toon (Wind Waker) | `visual/water_toon.gdshader` + `water_toon_material.tres` | Azul claro, espuma de circulos, unshaded. Paleta desde [[Viraje de Mundo]]. |
| Puerto | `visual/water_harbor.gdshader` + `water_harbor_material.tres` + `water_harbor.tscn` | Oscura y turbia; solo brillan las luces que le caen, en chispas. |

Esta nota documenta el **agua de puerto**. Las dos son planares, no volumetricas: el juego no pide
nadar ni flotar.

## Agua de puerto

Referencia de Tutupa: puerto de noche, agua verde azulada oscura, y los destellos de ventanas y
faroles partidos por olas chicas. **Sin reflejo** (planar descartado el 2026-11-17): los
destellos salen de la luz, no de reflejar la escena. Espuma solo en la orilla, no en mar abierto.

### Capas

| Capa | Que hace | Knobs (en el `.tres`) |
|---|---|---|
| Oleaje | Vertice: dos senos perpendiculares **multiplicados** (va y viene). | `swell_*` |
| Cuerpo | Color turbio, mas claro donde el fondo esta cerca, con brillo propio para leerse de noche. | `deep_color`, `shallow_color` (+ `_dead`), `body_glow`, `depth_fade`, `alpha_*` |
| Olas chicas | Normal map (NoiseTexture2D seamless, generada al cargar) leido dos veces a escala y rumbo distintos. | `ripple_tile`, `ripple_speed`, `ripple_strength` |
| Chispas | En `light()`: corte **duro** sobre la normal de las olas chicas contra el half-vector. Cada luz (sol, Omni, Spot) deja su camino de chispas. | `glint_cutoff`, `glint_strength`, `diffuse_amount` |
| Crestas | La parte alta de cada ola se pinta mas clara en bandas planas, como la toon. Es lo que hace **ver** el oleaje: sin esto el plano sube y baja pero se ve quieto. | `crest_*` |
| Orilla | Donde el agua toca algo (roca, muelle, Player): banda de espuma **rellena** con el borde mordido por ruido, el mismo metodo que la orilla de la toon. Brilla sola (emision). Reemplazo a los anillos de chispas (2026-11-17: se veian raros). | `foam_color`, `foam_glow`, `shore_*` |

> [!tip] Para que una ventana brille sobre el agua
> Necesita una luz (OmniLight3D o SpotLight3D) cerca del agua. Lo que no es luz no se refleja.

### Decisiones tecnicas

- **Transparente, no opaca**: una opaca escribe normales en el buffer del contorno del pixel art y
  cada ola chica dibujaria una linea. Transparente se dibuja despues del contorno.
- **Las olas chicas no van a `NORMAL`**: viajan a `light()` por un varying. Solo las chispas ven el
  picado fino; ambiente y niebla ven el oleaje.
- **Colores en el material**, no en `WorldVisualTuning`: es provisorio mientras no este en una
  escena con WorldVisual. Si entra a una, se migran ahi como los de la toon.

### Costo

Por pixel de agua: dos taps del normal map (con mipmaps), un tap de profundidad y, por cada luz que
la toca, un `dot` y un `step`. Sin ruido procedural, sin copia de pantalla, sin segunda camara.
`water_harbor.tscn` no proyecta sombra.

## Relacionado

- [[Viraje de Mundo]]
- [[Direccion de Arte]]
- [[Playa Arte]]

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
| Anillos | Alrededor de lo que corta el agua (roca, muelle, pilote, Player): una banda de espuma **rellena** pegada al objeto y anillos que se alejan y se afinan, con el borde corrido por ruido. Por distancia **horizontal** (ver abajo), no por profundidad de pantalla. Brillan solos (emision). | `foam_*`, `ring_*`, `shore_noise*` |

### Anillos: por que una captura desde arriba

La orilla de la toon (y la del tutorial de gameidea.org) mide la profundidad de pantalla: lo que
hay **detras** de cada pixel de agua. Con un objeto metido en el agua eso pinta la espuma sobre su
parte sumergida, del lado de la camara, siguiendo su silueta: **nunca un anillo en el agua**
(probado 2026-11-17, "se forman en el objeto").

`WaterContactMap` (`visual/water_contact_map.gd`, hijo del agua en `water_harbor.tscn`) mide la
distancia horizontal de verdad, en dos pasadas de GPU:

1. **Captura**: una camara ortogonal mira hacia abajo una rebanada fina alrededor de la superficie
   (`slice_above` / `slice_below`). Lo que aparece ahi corta el agua.
2. **Distancia**: `water_contact_distance.gdshader` convierte esa mascara en metros hasta lo mas
   cercano. El agua la lee por posicion de mundo.

- El agua de nivel_6 mide kilometros: la captura cubre solo `area_size` alrededor del Player y se
  rehace cuando el Player se aleja `recenter_distance`. **No es por frame**.
- **Player**: no entra en la captura; el agua recibe su posicion cada frame y le dibuja su propio
  circulo, solo con los pies cerca de la superficie (`player_wade_depth`, `player_hover`).
- **Player, enemigos y el agua** se sacan de la captura pasandolos un frame a la capa visual 20,
  que la camara principal sigue viendo: no parpadean. Ningun otro sistema puede usar la capa 20.
- Knobs de la captura: `data/water_contact_tuning.tres`. `foam_band + ring_distance` del material
  tiene que entrar en `max_distance` o los anillos se cortan en seco.
- Los enemigos **no** tienen anillos propios (solo quedan fuera de la captura).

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

Por pixel de agua: dos taps del normal map (con mipmaps), un tap de profundidad, un tap del mapa
de contacto, dos de value noise (borde de los anillos) y, por cada luz que la toca, un `dot` y un
`step`. Sin copia de pantalla. La captura de contacto (192x192 + busqueda de 21x21 taps) corre
solo al recentrar, no por frame. `water_harbor.tscn` no proyecta sombra.

## Relacionado

- [[Viraje de Mundo]]
- [[Direccion de Arte]]
- [[Playa Arte]]

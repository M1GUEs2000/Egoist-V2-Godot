---
title: Humo Dither
tags:
  - egoist
  - gameplay
  - vfx
  - sistema
status: active
system_status: E2
hito: H1
---

# Humo Dither

Columna de humo de ambiente hecha de **cards billboard** que se deshacen en puntitos al subir.
Subnota de [[VFX]]. Hoy vive plantada en `stylized_scene_3` (nodo `HumoDither`).

| Pieza | Archivo |
|---|---|
| Shader | `visual/smoke_dither.gdshader` |
| Emisor | `visual/vfx_smoke_dither.tscn` (`GPUParticles3D` + `QuadMesh`, material embebido) |

## Cards, no nubes 3D

Es la contracara de [[Humo del Push]]: aquel usa mallas con volumen para que la camara que orbita no
delate el plano; este **acepta** el plano a cambio de la lectura de la referencia (humo de pixel art
tramado). Cada particula es un quad con billboard **esferico**, no cilindrico como el [[Cesped]]: el
humo es una masa sin "arriba" propio. El billboard conserva la escala de la particula (`scale_curve`).

## La transparencia es dither, no alpha

La card es **opaca con `discard`**: la cobertura del puff se compara contra un Bayer 4x4 en pantalla
y lo que no pasa no se dibuja. Consecuencias:

- Los puffs no necesitan orden de dibujado entre si (no hay transparencia real).
- Trama con la **misma matriz** que el cesped y el piso (`smoke_bayer` es copia literal de
  `pixel_toon_bayer`, igual que `grass_bayer`). Con el `PixelArtViewport` de la escena, 1 celda =
  1 pixel del render chico.
- Esquiva la trampa del aditivo contra el mundo claro (ver [[VFX#Aditivo o mezcla: lo decide el FONDO contra el que sale el efecto]]).

> [!warning] `INSTANCE_CUSTOM` solo existe en `vertex()`
> La fase de vida (`INSTANCE_CUSTOM.y`) viaja a `fragment()` por el varying `v_life`. Leerla directo
> en el fragment rompe la compilacion y las cards salen como **cuadrados oscuros** llenos.

## Contrato de color

| Canal | Lo escribe | Que hace |
|---|---|---|
| `COLOR.rgb` | `color_ramp` del emisor | Salmon abajo (lo alumbra el fuego) → gris arriba. |
| `COLOR.a` | `alpha_curve` del emisor | Cobertura restante. Al bajar, el dither se come el bulto del borde hacia adentro. |

El shader agrega un sombreado falso por altura DENTRO de cada puff: panza iluminada (`underlight`),
techo en sombra (`top_shade`), para que los bultos se separen entre si. Es `unshaded`: no usa las
luces de la escena.

## Tuning

| Donde | Knobs |
|---|---|
| Material — Forma | `blob_radius`, `edge_noise`, `noise_scale`, `noise_travel`, `edge_softness` |
| Material — Trama | `dither_pixel_size`, `density` (hoy 1.6: nucleo solido, borde tramado) |
| Material — Color | `brightness`, `underlight`, `top_shade` |
| Emisor | `amount` 40, `lifetime` 5 s, velocidad 2.2–3.0, `color_ramp`, `alpha_curve`, `scale_curve`, turbulencia |
| `QuadMesh` | `size` 2.4 m |

## Estado

E2: funciona y tiene knobs. Primer disparo aprobado a ojo en juego (2026-09-28); falta decidir
donde se usa de verdad y aprobarlo jugando en ese contexto.

## Pendiente

- Decidir usos reales (fuego, chimeneas, mundo muerto) y si pide color por mundo.
- Sin soft particles: donde una card atraviesa el piso o una pared corta con filo recto.

## Relacionado

- [[VFX]]
- [[Humo del Push]]
- [[Cesped]]

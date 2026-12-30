---
title: Mapa de Zonas
tags:
  - egoist
  - gameplay
  - mundo
status: draft
---

# Mapa de Zonas

Como se conectan las zonas 0-5, X e Y, y que abre cada una. *(Tutupa, 2026-12-29.)*
La idea viene de las dos campanas de Dark Souls 1, pero con habilidades en vez de campanas.

```mermaid
flowchart TD
  Z0[0] --> Z1[1 - centro]
  Z1 --> Z2[2 - dagas y dash aereo]
  Z1 --> Z3[3 - Saturno]
  Z1 -->|pared + cubo| Z4[4]
  Z3 -.->|ruta oculta| ZX[X]
  ZX -.-> Z4
  Z4 --> Z5[5 - boss]
  Z4 -.->|dagas| ZY[Y]
  Z3 -.->|atajo| Z0
  Z4 -.->|atajo| Z1
  Z5 -.->|atajo| Z2
```

## Reglas

- Desde **1** se entra a **2 y 3 en cualquier orden**.
- **4** tambien sale de 1, y pide las dos llaves: **Saturno** rompe la pared y el **dash aereo**
  atraviesa el cubo.
- **X** es oculta y solo se entra desde 3. Permite saltarse la 2 (0 → 1 → 3 → X → 4). Es a proposito.
- **Y** es opcional y se entra con las [[Dagas]].
- **Atajos** que se abren desde la zona mas avanzada: 3 → 0, 4 → 1 y 5 → 2. El de 4 → 1 es la vuelta
  para quien llego por X sin dash aereo.

## Que se consigue

| Zona | Al principio | Al final |
|---|---|---|
| 2 | Dagas (no son obligatorias) | Dash aereo (obligatorio) |
| 3 | — | Saturno (obligatorio) |

Saturno y el dash aereo tambien abren caminos en otras zonas, no solo la puerta a 4.

## Cubo de dash

Como los de Celeste: si entras con un dash, sales por el otro lado. Sirve con cualquier dash, pero el
de la puerta a 4 se pone donde solo se llega con el aereo. Sin implementar.

- **No es el bloque Dash verde** de [[Bloques]], que te lanza al golpearlo.
- Hoy el airdash es un empuje y no activa bloques (ver [[Dash y Airdash]]): el cubo tiene que
  reconocerlo.

## Que se enseña

- Con tutorial: la pared de Saturno y el cubo de dash.
- Sin tutorial, solo con pista visual: los secretos de las dagas.

## Por definir

- En que otras zonas van las paredes de Saturno y los cubos de dash.
- Que abre el brazo fuerte, que antes era la llave de Y.
- X y el camino obligatorio de 4 y 5 no pueden pedir dash aereo, por la ruta que se salta la 2.

## Relacionado

- [[Areas]]
- [[Armas]]
- [[Traversal]]
- [[Exploracion]]

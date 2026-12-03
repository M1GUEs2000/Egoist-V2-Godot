---
title: Arboles con hojas
tags:
  - egoist
  - arte
  - sistema
status: active
system_status: E2
hito: H1
---

# Arboles con hojas

Arboles con copa de hojas billboard, tecnica del pack `3DPixelArt_Tutorial_Vegetation` (Eduardo Schildt, MIT) que vive en `world/stylized_2/tutorial/`. Sistema aparte de [[Arboles estilizados]].

Reparto de trabajo: **Tutupa modela tronco y ramas a mano** en Blender y marca las copas con icoesferas; el script genera las hojas, las raices y deja la malla lista para Godot.

## Flujo en Blender

Archivo: `tools/art_sources/arboles_hojas.blend` (materiales `Corteza_*`, `Hojas_Atlas` y `Hojas` con fake user).

1. Tronco: malla con origen en la base, Z arriba, rotacion/escala aplicadas, que baje ~1 m bajo el suelo (asi no flota en pendientes). Material `Corteza_musgo`, `Corteza_sauce` o `Corteza_sicomoro`.
2. Copas: icoesferas (`Icosphere*` o `Copa*`) donde van las hojas y del tamano que deben tener. Se respetan posicion, escala no uniforme y rotacion. Hijas del tronco; sin padre van al tronco mas cercano.
3. Correr `tools/hojear_arboles.py` (Text Editor > Run Script). Crea `<Tronco>_Hojas` y `<Tronco>_Raices` como hijos y escribe en el tronco el atributo `bend`. Las icoesferas quedan en wireframe, se pueden mover y volver a correr.

Knobs del script: `CANOPY_MODE` (`monton` = hojas grandes sueltas dentro de la icoesfera; `bola` = cascara de quads como el tutorial), `LEAF_SPACING` (densidad, hoy 0,75), `LEAF_ATLAS`, `PREVIEW_HALF_SIZE` (None = color plano con `leaf_alpha.png`), raices (`ROOT_COUNT`, `ROOT_LENGTH`).

`tools/build_arboles_hojas.py` es el generador procedural anterior (seis formas de prueba); quedo como referencia, Tutupa prefirio modelar las ramas.

> [!warning] Vista previa en Blender: apagarla antes de exportar
> Cada hoja es un quad de ~0,5 m en orientacion al azar; agrandarla y girarla hacia la camara lo hace el shader de Godot. Para verlo en Blender, el script le pone a `<Tronco>_Hojas` el modificador `Preview_Godot` (grupo `Preview_Billboard_Godot`): mismo calculo que el shader, hacia el objeto `Camera` (mirar con Numpad 0 o *Lock Camera to View*), tamano `PREVIEW_HALF_SIZE` = `leaf_half_size` del `.tres`. Sin viento ni inclinacion. **Apagarlo antes de exportar** o el `.glb` se lleva las hojas ya agrandadas.

## Datos en la malla

- `COLOR.r`: peso de flexion hacia el sol, `(z/alto)^1.5`. Las hojas usan el centro de la tarjeta (se mueven rigidas); las raices van en 0.
- `COLOR.g`: azar por tarjeta (fase del viento y celda del atlas).
- `UV` (0..1 por tarjeta): esquina del billboard. glTF invierte V: en Godot `(UV.x, 1 - UV.y)` es el UV de Blender.
- `UV2` (`UVAtlas`): celda del atlas de ramitas.
- Normales custom de "bola" (forma de la copa + centro de todas las copas) para que la luz vea una masa.

## Godot

- `assets/models/arboles_hojas/SM_Arbol_01.glb`: export con vertex color activo, `generate_lods=false` (los LOD deshacen las tarjetas).
- `assets/models/arboles_hojas/arbol_01.tscn`: **es la escena a instanciar**. Envuelve el GLB con editable children y pone los materiales por `material_override` (el `_subresources` externo del `.import` no se aplico al reimportar) y `extra_cull_margin` para lo que crecen las hojas en el shader.
- `visual/arboles_hojas/arbol_hojas.gdshader`: billboard en vertex, atlas por `UV2`, viento con `wind_noise`, `LIGHT_VERTEX` sin billboard, luz cel en escalones + rim.
- `visual/arboles_hojas/arbol_tronco.gdshader`: corteza nearest, luz en escalones.
- Ambos inclinan el arbol hacia el sol con la global `light_direction` (hacia el sol; la empuja `cloud_shadows.gd`). Solo se ve jugando: en el editor vale `(0,-1,0)`.

Tuning en los `.tres` (`M_Arbol_Hojas_Musgo.tres`, `M_Arbol_Corteza_Musgo.tres`): `leaf_half_size`, `tint`, `light_steps`, viento y `lean_amount`. **`lean_amount` tiene que ser igual en hojas y corteza** o la copa se despega de las ramas.

## Texturas

- `assets/textures/corteza/`: `corteza_musgo_256`, `corteza_sauce_256` (256x256) y `corteza_sicomoro_256` (256x512, la fuente es 1:2). Reducidas de las texturas de Tutupa para el look low-poly.
- `assets/textures/hojas/hojas_helecho_atlas_128.png` (**en uso**): una hoja de helecho elegida por Tutupa, en 8 variantes (giro, espejo, brillo) en celdas de 128 px, grilla 4x2, tallo abajo, alpha recortado.
- `hojas_musgo_atlas_128.png`: 8 ramitas de `moss_01` (Poly Haven), el atlas anterior.

## Estado

- `SM_Arbol_01` (de Tutupa) en `nivel_6`, `Terreno/Arbol01`, junto al `TrainingDummy`. 1799 tarjetas de helecho (`leaf_half_size` 0,6), 634 tris de tronco, 360 de raices.
- Las raices son de diseno, fijas en la malla. Pendiente: generarlas al colocar el arbol, pegadas al terreno.

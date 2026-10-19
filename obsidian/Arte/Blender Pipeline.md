---
title: Blender Pipeline
tags:
  - egoist
  - arte
  - blender
status: planned
hito: H3
---

# Blender Pipeline

El arte final empieza en H3. Antes de eso, placeholders y greybox.

El estilo objetivo es el 3D pixel art (ver [[Direccion de Arte]]): este pipeline
produce los modelos que ese estilo renderiza — el workflow de displacement con
noise + decimate planar de esa nota entra en el paso de modelado low-poly.

## Targets

| Asset | Tris | Textura |
|---|---:|---|
| Mascara | 1k-2k | 512 |
| Jugador | 8k-15k | 2048 + mascara |
| Enemigo estandar | 3k-6k | 1024 |
| Jefe | 15k-25k | 2x2048 |
| Props | 0.5k-3k | Atlas por area |

## Workflow por asset

1. Silueta.
2. Blockout.
3. Modelado low-poly.
4. UVs y textura.
5. Rig si aplica.
6. Export GLB/FBX para Godot, o mejor: el `.blend` directo en el proyecto (ver abajo).

## Edición en vivo: el `.blend` dentro del proyecto

Godot 4 importa `.blend` directo, usando el Blender 5.1 configurado en *Editor Settings >
FileSystem > Import > Blender*. Con el `.blend` guardado dentro del repo, no hay export manual:

- **Modelar → Ctrl+S → clic en la ventana de Godot**: reimporta el mesh.
- **Imágenes (splat, texturas pintadas) → Image > Save (Alt+S) → clic en Godot**: la imagen tiene
  que apuntar a un PNG dentro del proyecto. Guardar el `.blend` NO guarda las imágenes.
- Se edita la copia del proyecto; la de `Documents/Blender` queda como respaldo y deja de valer.
- En el `.import` del `.blend`: sin cámaras ni luces (`blender/nodes/cameras`, `punctual_lights`
  en false) y colisión por nodo en `_subresources` si hace falta.
- Tocar el `.import` a mano no dispara un reimport: se reimporta desde el dock Import.
- Reimportar un modelo usado por una escena abierta puede crashear el editor: guardar antes.

Ejemplo completo con splat: `Varas`, en [[Superficies Splat]].

## Niveles armados en Blender

Los niveles se arman en Blender con Empties etiquetados y Godot los importa armados: el metodo
completo vive en [[Niveles]].

## Geometria que el juego tiene que agarrar

> [!warning] Cuidado con las estructuras finas
> El ledge grab detecta bordes en la geometria (`world/ledge_probe.gd`), no los declara nadie. Una
> pieza fina NO se agarra aunque parezca un borde perfecto:
> - Los rayos del lock-on salen a 9 alturas separadas ~1 m: un canto mas bajo que eso se cuela
>   entre dos rayos.
> - Debajo del filo tiene que haber **al menos 0.66 m de pared** (60% de `ledge_hang_drop`); si no,
>   se descarta como repisa flotante.
>
> Regla: todo lo que deba agarrarse lleva **caras laterales verticales de 1 m o mas** y **tope
> plano**. Paso con las `Varas` (tablas de 0.28 m). Se probo aceptar filos finos por codigo y se
> descarto: cambiaba la regla de que es un borde para todo el juego. Se resuelve en el modelo.

## Clips del player

Las animaciones hechas sobre el Llucho (`Tipejo llucho pruebas.blend`) van una por `.glb` a
`animaciones/`, y `PlayerAnimationController` las copia a su libreria (`CUSTOM_ANIMATION_SOURCES`):

- Un clip por archivo, con el nombre del clip, a 30 fps.
- Solo los 65 huesos UAL: `poncho_*` y `brazo_rojo_*` tienen sus propias capas (overlays de ropa y
  `BrazoIdlePlayer`).
- El nodo raiz del armature se llama `Armature`. Las rutas de los tracks salen de ese nombre: con
  otro, el clip se reproduce sin mover ningun hueso.
- En el `.glb.import`: `animation/remove_immutable_tracks=false`. Con `true` Godot borra las pistas
  constantes (root quieto, pelvis clavada) y el clip hereda la pose del anterior.
- **Root quieto y pelvis clavada en X=0, Y=0**: ver [[Animacion]] > Regla de oro. Sin eso el clip se
  ve corrido, diagonal o deja al player chueco.

## Convenciones

- `SK_` para skeletal.
- `SM_` para static mesh.
- Modelar para camara isometrica, no para close-up.

## Relacionado

- [[Direccion de Arte]]
- [[Personaje y Mascara]]
- [[Playa Arte]]
- [[Enemigos Arte]]
- [[Superficies Splat]]
- [[Player]]


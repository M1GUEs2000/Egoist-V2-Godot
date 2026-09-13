---
title: Stylized Scene 2
tags:
  - egoist
  - arte
  - sandbox
status: active
hito: H3
---

# Stylized Scene 2

`world/stylized/stylized_scene_2.tscn` es una copia de [[Stylized Scene]] con las dos
islas y sus objetos conservados. Agrega el bosque del tutorial de Eduardo Schildt
al lado derecho, en `TutorialForest`, con origen `(81.4, 2.7263222, 0)`.

## Recursos propios

- `world/stylized_2/baseline/`: copias de materiales, MeshLibrary, isla y tuning
  del sandbox original. `Controls` sigue siendo la autoridad del tuning de las islas.
- `world/stylized_2/tutorial/`: assets del pack `3DPixelArt_Tutorial_Vegetation`,
  con licencia MIT incluida. Rutas remapeadas y UIDs regenerados; no depende del
  proyecto anidado ni de su cache `.godot`. Las tres meshes binarias de vegetacion
  se convirtieron a `.tres` mediante Godot para conservar geometria y materiales.
- Viento del tutorial convertido de uniforms globales a parametros de material,
  con el ruido y los valores del pack. No agrega globals a `project.godot`.

## Comparacion visual

El bosque conserva la distribucion del tutorial: cinco arboles, tres rocas,
10 000 instancias de cesped corto, cuatro grupos de 100 instancias de cesped alto,
35 flores y hojas que caen. El suelo tiene colision y alcanza los parches altos.

`Controls.light_dither_enabled = false`: apaga el dithering de iluminacion
direccional y puntual en los materiales de la copia. Conserva los controles de
halftone y las mascaras de vegetacion. No cambia el shader compartido.

Los objetos del tutorial usan la capa visual 2 y reciben `TutorialSun`, con el
color calido y la energia 1.2 del pack, mas `TutorialWarmLight`. El sol original
ilumina la capa visual 1. Comparten cielo, niebla y el pixelado existente; no se
incorpora el compositor de contornos del pack en esta variante.

## Validacion

### Cesped fino de Egoist en dos alturas

`IslandGrass/Grass` mantiene el atlas propio y las hojas finas, con 50 000
intentos, tamano `(0.9, 1.0)`, variacion 0.35 y manchones de 6 m
(`clump_threshold = 0.40`, `clump_softness = 0.14`). Los controles de cantidad
y tamano de esta capa siguen en `Controls`.

`IslandGrass/GrassUnderstory` reutiliza `StylizedGrass` y el mismo atlas: 50 000
intentos, tamano `(0.75, 0.38)`, variacion 0.25, semilla 37 y sin claros ni
flores. Cubre las bases con hojas cortas. Se ajusta desde ese nodo y su material
`world/stylized_2/baseline/stylized_grass_understory.tres`, independiente de
`Controls`: viento y empuje menores, puntas menos brillantes y dithering de luz
en cero. Conserva las dos paletas y el barrido de mundo del shader existente.

Ambas capas usan una mascara blanca de 60 m para limitar el campo a la isla;
el generador redondea su grilla a 72 m y la mascara descarta lo que cae afuera.
Conteo verificado en runtime: 26 547 mechones altos y 34 707 bajos (61 254 total),
frente a los 46 030 anteriores. La captura muestra cobertura baja en los claros
y puntas finas conservadas. No requiere nuevos modelos ni cambios al generador
o shader compartidos. Aprobacion visual jugando pendiente.

Recarga desde disco comprobada con los mismos conteos y dithering apagado.
Durante el cambio de escena de la prueba aparecio un error de
`WorldMembership._update_other_world_echo` (linea 436: transform de un nodo
fuera del arbol), en el sistema compartido; no hubo errores del cesped.

### Bosque del tutorial

Abre en el editor y carga dentro del juego iniciado desde la main scene mediante
MCP. Captura revisada: arboles, cesped, flores y rocas visibles; conteos de
MultiMesh comprobados; jugador apoyado en suelo; ambos anchos de dithering de
los materiales toon en cero. Sin errores nuevos de editor o runtime en la prueba.
La aprobacion de look y feel jugando queda en manos de Tutupa.

La main scene de `project.godot` permanece igual. La variante puede cargarse
durante una ejecucion del proyecto para evaluarla.

## Relacionado

- [[Stylized Scene]]
- [[Direccion de Arte]]

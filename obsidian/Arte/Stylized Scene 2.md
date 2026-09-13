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

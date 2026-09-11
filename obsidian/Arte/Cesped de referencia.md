---
title: Cesped de referencia
tags:
  - egoist
  - arte
  - cesped
status: prototype
---

# Cesped de referencia

Asset experimental en `assets/models/cesped_referencia/`, inspirado en la referencia
de hierba fina vertical con puntas claras. No reemplaza el sistema [[Cesped]].

Tres GLB de una malla y un material: short (75 tris, 27 cm), medium (95 tris,
43 cm), tall (65 tris, 56 cm). Geometría opaca de dos caras, color por vértice,
origen a ras del suelo y UV.v raíz 0 / punta 1. Fuente editable en
`source/grass_mechones.blend`; generadores reproducibles en la misma carpeta.

Los tres `grass_*_mesh.tres` son ArrayMesh directamente asignables a MultiMesh.
`grass_multimesh_patch.tscn` contiene 760 instancias en tres MultiMeshInstance3D,
en un óvalo de 3,3 × 2,2 m. No tiene lógica de ejecución ni suelo propio.
`preview.png` es una presentación renderizada en Blender.

Validación: Godot 4.7 cargó los GLB, generó las mallas y guardó/reabrió el
PackedScene con sus tres nodos. El MCP del editor confirmó la carga del
ArrayMesh medium dentro del proyecto. Apariencia en juego pendiente de revisión.

Material estático: sin viento, viraje de mundo, flores ni integración toon.
Esas integraciones pertenecen a una pasada posterior sobre el asset aprobado.

Relacionado: [[Cesped]], [[Blender Pipeline]], [[Direccion de Arte]].

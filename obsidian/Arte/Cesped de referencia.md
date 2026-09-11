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
origen a ras del suelo. UV.v en Blender: raíz 0 / punta 1; en Godot tras glTF:
raíz 1 / punta 0. Fuente editable en
`source/grass_mechones.blend`; generadores reproducibles en la misma carpeta.

Los tres `grass_*_mesh.tres` son ArrayMesh directamente asignables a MultiMesh.
`grass_multimesh_patch.tscn` contiene 760 instancias en tres MultiMeshInstance3D,
en un óvalo de 3,3 × 2,2 m. No tiene lógica de ejecución ni suelo propio.
`preview.png` es una presentación renderizada en Blender.

Validación: Godot 4.7 con renderer OpenGL cargó los GLB y guardó/reabrió el
PackedScene desde disco sin caché, verificando los buffers de las 760 instancias,
escalas no degeneradas y posiciones distintas. El MCP recargó la escena y una
captura del viewport confirmó el parche visible. Apariencia en juego pendiente.

El generador rechaza `--headless`: el renderer dummy omitía los buffers de
transformaciones al serializar MultiMesh, aunque el PackedScene cargaba sin error.

El paquete original conserva material estático, sin flores ni viraje de mundo.
[[Stylized Scene]] usa estas mallas con viento, empuje del jugador, paleta editable,
billboard cilíndrico opcional y sectores MultiMesh. El parche independiente sigue estático.

Relacionado: [[Cesped]], [[Blender Pipeline]], [[Direccion de Arte]].

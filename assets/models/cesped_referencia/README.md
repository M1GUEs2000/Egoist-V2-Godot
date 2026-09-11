# Césped de referencia

Tres mechones originales de geometría fina, base oscura y puntas verde amarillo.

| Variante | Hojas | Triángulos | Altura máxima aproximada |
|---|---:|---:|---:|
| short | 15 | 75 | 28 cm |
| medium | 19 | 95 | 44 cm |
| tall | 13 | 65 | 56 cm |

Arrastra `grass_multimesh_patch.tscn` a tu escena: parche ovalado de 3,3 × 2,2 m,
760 instancias repartidas entre tres MultiMeshInstance3D, sin script de ejecución.
El parche solo contiene césped: colócalo a ras del suelo existente.

Para tu propio MultiMesh, asigna `grass_short_mesh.tres`, `grass_medium_mesh.tres`
o `grass_tall_mesh.tres` a su propiedad Mesh. Para Terrain3D, usa los GLB como
escenas de origen del instancer. Cada GLB contiene una sola malla y un material.

Origen a ras del suelo, escala en metros, +Y vertical al importar en Godot.
Material opaco de dos caras con color por vértice; no requiere texturas.
En Blender UV.v va de 0 en la raíz a 1 en la punta; glTF invierte V:
en Godot la máscara de flexión es `1.0 - UV.y` (raíz 0, punta 1).
El material actual es estático: todavía no integra viento, viraje de mundo ni
el shader toon del terreno. Flores no incluidas en esta primera versión.

`preview.png` es un render de presentación en Blender, no una captura del juego.
`source/grass_mechones.blend` contiene las tres mallas editables separadas;
los GLB se exportan individualmente con origen cero antes de separarlas.
`source/.gdignore` evita que Godot importe el archivo Blender y los generadores.

Regenerar: Blender en segundo plano con `--python source/generate.py`;
después Godot con `--path source --script build_godot.gd` (sin `--headless`:
el renderer dummy no conserva el buffer de transformaciones del MultiMesh).

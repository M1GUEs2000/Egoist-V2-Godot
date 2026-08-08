# Pixel Art (WIP aislado)

Base experimental del look 3D pixel art de Egoist. El `test_scene` usa el toon en su greybox y
renderiza su mundo 3D mediante `PixelArtViewport`; Player, HUD y la cámara de gameplay no cambian.

## Archivos

- `shaders/pixel_toon.gdshader`: material spatial con luz cuantizada en bandas + dithering Bayer
  4x4 en el borde entre bandas (halftone punteado), para luz direccional Y puntual por igual —
  `toon_steps` controla las bandas del sol, `light_dither_steps` las de luces puntuales (VFX,
  particulas, emisivos), ambas comparten `light_dither_pixel_size` como tamaño de celda.
- `shaders/pixel_outline_post.gdshader`: composición de pantalla que detecta siluetas por depth y
  aristas internas por normal-roughness. Requiere Forward+.
- `pixel_toon_material.tres`: material neutro de prueba que usa el toon shader.
- `pixel_art_viewport.gd`: componente que comparte el World3D, espeja la cámara actual y renderiza
  el mundo a media resolución con escala nearest-neighbor.

## Postproceso futuro

1. Duplicar el material del mesh que se quiera evaluar y reemplazar su shader por `pixel_toon`.
   No reutilizar el `.tres` neutro en un mesh con texturas finales: es solo una muestra de los
   uniforms disponibles.
2. El shader de outlines no se conecta todavía: un quad que copia la pantalla no incluye de forma
   segura los VFX transparentes. Integrarlo después como `CompositorEffect` POST_TRANSPARENT.
3. Ajustar el tamaño del render, thresholds y colores jugando. El outline asume el renderer
   Forward+ del proyecto porque lee depth y normal-roughness.

El césped MultiMesh y cualquier cambio de cámara se decidirán en una integración posterior.

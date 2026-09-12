---
title: Arboles estilizados
tags:
  - egoist
  - arte
  - sistema
status: active
system_status: E2
hito: H1
---

# Arboles estilizados

Tres variantes de prototipo creadas en Blender para `world/stylized/stylized_scene.tscn`: copa ancha (`broadleaf`), alta y estrecha (`spire`) e inclinada (`windswept`). Hay seis ejemplares bajo `StylizedTrees`: una terna en la isla plana para comparar siluetas y otra entre el cesped. Son decorativos, sin colision propia.

## Archivos

- `assets/models/stylized_trees/`: tres GLB de 1.962 triangulos cada uno y `foliage_spray.svg`, mascara vectorial original de ramitas. El verde recorta la silueta.
- `world/stylized/trees/`: escenas reutilizables, material de hojas por variante, corteza compartida y shaders.
- `tools/build_stylized_trees.py`: generador para ejecutar dentro de Blender. Exporta solo los objetos seleccionados de cada variante; las mallas separan tronco y follaje.
- `tools/art_sources/stylized_trees.blend`: fuente editable. `.gdignore` evita importarla automaticamente junto con los GLB.

## Color y cambio de mundo

`Controls.tree_materials` recibe los materiales de las tres copas. `_push_grass()` les pasa los seis colores vivo/muerto, las texturas y umbrales de parches, la variacion y la direccion del viento. Se tunean desde el mismo panel que el cesped de esta escena.

Las hojas eligen el parche por el origen del arbol. `tree_world.gdshaderinc` reproduce el frente espacial del cesped (`burn_origin`, `burn_radius`, `burn_world`, `burn_color`), incluido ruido, erosion y filo luminoso. **No usa `world_blend` temporal**: este sandbox usa barrido por posicion. `WorldScan` ya existente conduce ambos. La corteza tambien vira, entre sus dos marrones propios.

Las escenas reutilizables conservan colores de respaldo para poder abrirse solas. Para compartir la paleta al colocarlas en otro sandbox, agregar sus materiales a `Controls.tree_materials`.

## Hojas y tuning

Las cartas guardan ancho/alto en UV2. El shader reconstruye el centro de cada carta y la orienta hacia la camara principal, tambien durante el render de sombras. Las rotaciones individuales y el tono por racimo rompen la repeticion. Las hojas son `unshaded`, con Fresnel basado en `NORMAL` y `VIEW`; la corteza recibe luz, con rugosidad 0.8 y metalico 0.

En cada material de hojas: `alpha_threshold`, `color_strength`, `fresnel_strength`, `fresnel_power`, `billboard_strength`, `use_wind`, `sway_strength`, `wind_speed` y `crown_height`. Amplitud y velocidad propias del arbol; la direccion acompaña al cesped. El recorte opaco evita ordenar cientos de transparencias. Ambos shaders incluyen el recorte de oclusion para dejar ver al jugador.

## Verificacion

Modelos importados por MCP de Godot y materiales comprobados contra el cesped. Revision GPU desde una vista auxiliar dentro del juego completo iniciado con `mode="main"`; cambio de mundo probado en ambos sentidos. E2: falta aprobacion visual de Tutupa jugando para promover a E3. La referencia guia silueta y follaje; el color final lo determina la paleta del sandbox.

## Relacionado

- [[Cesped]]
- [[Viraje de Mundo]]
- [[Blender Pipeline]]

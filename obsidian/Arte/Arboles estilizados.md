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

`Controls.tree_materials` recibe los materiales de las tres copas. `_push_grass()` les pasa los seis colores vivo/muerto, las texturas y umbrales de parches y la variacion. Se tunean desde el mismo panel que el cesped de esta escena. El viento se ajusta por material de arbol.

Las hojas eligen el parche por el origen del arbol. `tree_world.gdshaderinc` reproduce el frente espacial del cesped (`burn_origin`, `burn_radius`, `burn_world`, `burn_color`), incluido ruido, erosion y filo luminoso. **No usa `world_blend` temporal**: este sandbox usa barrido por posicion. `WorldScan` ya existente conduce ambos. La corteza tambien vira, entre sus dos marrones propios.

Las escenas reutilizables conservan colores de respaldo para poder abrirse solas. Para compartir la paleta al colocarlas en otro sandbox, agregar sus materiales a `Controls.tree_materials`.

## Hojas y tuning

Las cartas guardan ancho/alto en UV2. El shader reconstruye el centro de cada carta y la orienta hacia la camara principal, tambien durante el render de sombras. Las rotaciones individuales y el tono por racimo rompen la repeticion. Las hojas son `unshaded`, con Fresnel basado en `NORMAL` y `VIEW`; la corteza recibe luz, con rugosidad 0.8 y metalico 0.

Abrir `world/stylized/trees/broadleaf_leaves.tres`, `spire_leaves.tres` o `windswept_leaves.tres` y desplegar **Shader Parameters**. Cada material afecta a todos los ejemplares de su variante; hacerlo unico antes de ajustar un solo ejemplar.

| Grupo | Controles |
|---|---|
| Texture | `foliage_texture`, `texture_scale`, `alpha_threshold` |
| Color | `foliage_colour`, `color_strength` |
| Fresnel | `fresnel_colour`, `fresnel_strength`, `fresnel_power` |
| Billboard | `billboard_strength`, `vertex_offset_scale`, `flip_normal` |
| Wind | `use_wind`, `wind_strength`, `wind_speed`, `wind_direction` (XYZ) |
| Canopy | `foliage_density`, `crown_height` |
| Grass Palette | Paletas, parches y frente de cambio de mundo |

`foliage_density` va de 0 (sin hojas) a 1 (todos los racimos modelados), con descarte estable por racimo. No crea geometria adicional: para una copa mas tupida usar tambien `vertex_offset_scale`; sumar racimos por encima del modelo requiere Blender. El escalado conserva el centro de cada carta, incluso con billboard apagado.

`foliage_colour` y `fresnel_colour` son tintes multiplicativos: blanco conserva los colores recibidos del cesped, otro color los tiñe en ambos mundos. Esto conserva el barrido al ajustar los controles del video. La direccion XYZ del viento es independiente del cesped. Los nombres anteriores `sway_strength` y `wind_velocity` fueron migrados a `wind_strength` y `wind_direction` conservando sus valores.

El recorte opaco evita ordenar cientos de transparencias. Ambos shaders incluyen el recorte de oclusion para dejar ver al jugador.

## Plantas de Tree It (stylized_scene_3)

Aparte de las tres variantes de Blender, la `stylized_scene_3` siembra un arbol y un arbusto hechos en **Tree It** y exportados a OBJ (`assets/models/arboles/`). Los siembra `world/stylized_3/plantas_sembrador.gd` (`PlantasSembrador`), por sectores, 500 de cada uno sobre un campo de 500 m.

**Una malla por capa, no la malla entera.** Tree It exporta un solo OBJ con una superficie por material, pero un `MultiMeshInstance3D` dibuja una sola superficie y su `material_override` las pisa todas por igual. Por eso el OBJ se parte en un archivo por grupo de material y cada capa se siembra con su propio MultiMesh, compartiendo un unico juego de transforms:

| Origen | Capas | Triangulos |
|---|---|---|
| `Mediano-Poblado.obj` | `Arbol-Corteza` + `Arbol-Hojas` | 6.049 + 1.056 |
| `Arbusto-Flores.obj` | `Arbusto-Ramas` + `Arbusto-Hojas` + `Arbusto-Flores-Petalos` | 2.327 + 320 + 240 |

Los OBJ enteros se conservan como fuente; la escena ya no los referencia.

**La corteza lleva LOD y las hojas no.** Es el reparto que manda: la corteza es el 85% de los triangulos y su silueta no depende del alfa, asi que decimarla no se nota. Las hojas son cartas recortadas por alfa y decimarlas borra cartas ENTERAS de golpe — ese era el popping de follaje que `lod_bias` solo tapaba a medias. Por eso las capas de hoja importan con `generate_lods=false` y `generate_shadow_mesh=false` (el shadow mesh fusiona vertices y le rompe la reconstruccion de la carta al billboard), y con `generate_tangents=true`, que el billboard necesita. La corteza es al reves: sin tangentes (su shader no usa UV) y con LOD y shadow mesh.

**El corte es por sector, no por planta.** `sector_size` (64 m) es la granularidad del frustum culling: cada sector es un MultiMesh que se dibuja entero o no. Chico cullea fino pero multiplica draw calls; grande son pocos draw calls y se dibujan plantas de mas en los bordes. No tiene que coincidir con la grilla del cesped (8 m): las plantas son fijas y no se desvanecen junto a las matas. `view_distance` se elige contra la niebla de la escena — con `fog_depth_end = 80` y densidad 0.9, pasados ~100 m el objeto aporta el 10% del pixel, asi que 150 m para arboles y 90 m para arbustos cortan sin que se vea.

El `custom_aabb` de cada sector se calcula a mano y no del buffer: el MultiMesh no sabe que el vertex shader empuja los vertices con viento y billboard, y sin margen (`WIND_REACH`) un sector se cullea aunque sus hojas todavia se vean.

**El shader de follaje** (`world/stylized/trees/tree_it_foliage.gdshader`) es compartido por hojas de arbol, hojas de arbusto y flores. Va en `cull_back`, no `cull_disabled`: con `billboard_strength = 1.0` la carta queda siempre encarada y su dorso es coplanar con su frente, asi que dibujarlo es pagar el doble de fragment por el mismo pixel. Ademas re-afila el alfa contra el nivel de mip (`mip_alpha_sharpen`), porque el mipmap promedia la mascara, los bordes caen por debajo del umbral de recorte y la hoja adelgaza hasta desaparecer sola a distancia.

Los arbustos no proyectan sombra: la de una planta de 1,7 m queda tapada por el cesped y cuesta un segundo pase de geometria.

## Verificacion

Modelos importados por MCP de Godot y materiales comprobados contra el cesped. Revision GPU desde una vista auxiliar dentro del juego completo iniciado con `mode="main"`; cambio de mundo probado en ambos sentidos. E2: falta aprobacion visual de Tutupa jugando para promover a E3. La referencia guia silueta y follaje; el color final lo determina la paleta del sandbox.

## Relacionado

- [[Cesped]]
- [[Viraje de Mundo]]
- [[Blender Pipeline]]

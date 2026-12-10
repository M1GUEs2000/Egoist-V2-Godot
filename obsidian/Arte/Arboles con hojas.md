---
title: Arboles con hojas
tags:
  - egoist
  - arte
  - sistema
status: active
system_status: E3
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
- Arboles 02 a 05 (troncos de TreeIt, `.obj` en cm escalados a m): fuente en `C:/Users/Tutupa/Documents/Proyectos/Modelos/Arboles/Arboles.blend`, copas = esferas hijas del tronco (`SM_Arbol_0X_Hoja_###`) con la misma logica de `monton` que `hojear_arboles.py`. Mismo patron `arbol_0X.tscn` + `.glb` (`.import` con `generate_lods=false`). Corteza distinta por arbol: 02 `M_Arbol_Corteza_Sauce`, 03 `M_Arbol_Corteza_Musgo`, 04 `M_Arbol_Corteza_Sicomoro`, 05 `M_Arbol_Corteza_Oscura` (musgo con tinte). Hojas: todos `M_Arbol_Hojas_Musgo` por ahora. 04 y 05 traen raices propias del TreeIt (sin `_Raices` generadas); 05 va sin hojas.
- `visual/arboles_hojas/arbol_hojas.gdshader`: billboard en vertex, atlas por `UV2`, viento con `wind_noise`, `LIGHT_VERTEX` sin billboard, luz cel en escalones + rim, oclusion de camara (`camera_occlusion.gdshaderinc`) y 3 tintes aleatorios por arbol (`tint`, `tint_2`, `tint_3`, `use_random_tints`, hash deterministico por `MODEL_MATRIX[3].xyz`, compatible con `MultiMesh`).
  - Con `cull_disabled` Godot da vuelta `NORMAL` en las caras traseras, y el billboard deja **todas** las tarjetas de espaldas a la camara: la bola salia invertida (copa oscura arriba, clara abajo). `fragment()` la des-invierte con `if (!FRONT_FACING) NORMAL = -NORMAL;`. El `tree2` de `stylized_scene_2` no lo necesita porque usa `cull_back`.
- `visual/arboles_hojas/arbol_tronco.gdshader`: corteza nearest, luz en escalones y oclusion de camara (`camera_occlusion.gdshaderinc`).
- Colisiones y oclusion en `arbol_01.tscn`..`arbol_05.tscn`: `ArbolTrimesh` (`visual/arboles_hojas/arbol_trimesh.gd`) genera un `StaticBody3D` con `ConcavePolygonShape3D` (trimesh exacto via `mesh.create_trimesh_shape()`, cacheado por `Mesh`, capa `LAYER_WORLD = 1`) desde la malla de tronco/ramas (excluye hojas y raices), mas `OclusorCopa` (`StaticBody3D`, capa `LAYER_OCCLUDER = 16`, solo tapa el rayo de camara sin volver solida la copa; 05 sin copa). `ArbolBosque` los conserva (y rescata cualquier `CollisionObject3D` hijo de un `MeshInstance3D`) al agrupar las mallas en `MultiMesh`.
- Ambos inclinan el arbol hacia el sol con la global `light_direction` (hacia el sol; la empuja `cloud_shadows.gd`). Solo se ve jugando: en el editor vale `(0,-1,0)`.

## Rendimiento (arbol suelto)

Mismo criterio que [[Cesped procedural]]:

| Distancia (origen del arbol a la camara principal) | Hojas (densidad) | Ancho de las que quedan |
|---|---|---|
| Hasta 15 m (`lod_start`) | 100 % | 1x |
| 28 m | 50 % | 1,41x |
| 48 m | 25 % | 1,8x (tope `max_width`) |
| 90 m en adelante | 12 % | 1,8x |

- Cada tarjeta tiene un rango fijo (hash de `COLOR.g`): los LOD son subconjuntos estables, no se rebaraja la copa. La densidad baja en **tramos rectos entre esos puntos** (no escalones): cada hoja se va cuando la densidad pasa por su rango (franja `lod_softness`), asi la copa se ralea de a poco. Con `lod_dither` (por defecto) la hoja **se disuelve con trama Bayer 8x8 en pantalla, como el cesped**, sin cambiar de tamano (corrimiento de trama por tarjeta para que dos superpuestas no se agujereen igual); apagado, se encoge (lo viejo: con hojas de mas de 1 m se veia como pop). `dither_pixel_size` agranda el punto de la trama. Con umbrales fijos por arbol, media copa se encogia a la vez y se veia como pop. Las que quedan crecen `1/sqrt(densidad)` para cubrir lo mismo. Una tarjeta descartada colapsa a un punto (triangulos degenerados): **no se pintan, pero sus vertices se siguen ejecutando**, igual que el cesped.
- La distancia se mide a `MAIN_CAM_INV_VIEW_MATRIX`, tambien en las pasadas de sombra: la sombra pierde las mismas hojas que la vista.
- Se mide desde el **origen del arbol** (`MODEL_MATRIX[3]`), no por vertice: las tarjetas miden ~50 cm y, por vertice, en el borde del descarte una misma tarjeta quedaba mitad viva y mitad mandada a `z = 1e6`, lo que dibujaba lineas de las hojas hacia la camara.
- Ambos shaders usan `skip_vertex_transform`: billboard e inclinacion en espacio de vista, sin `inverse(MODEL_MATRIX)` por vertice. Funcionan igual dentro de un MultiMesh.
- **Los arboles nunca desaparecen por distancia** (pedido de Tutupa: nada de pop, solo menos detalle). `arbol_01.tscn` no tiene `visibility_range_end`; las raices no proyectan sombra.
- Knobs en `M_Arbol_Hojas_Musgo.tres`: `lod_start`, `lod_distances`, `lod_keep`, `lod_softness`, `max_width`, `fade_end` (0 = sin fin, el valor actual), `fade_length`.
- **En el editor las copas van siempre a la densidad mínima** (`lod_keep.z`) para que el editor no se arrastre (pedido de Tutupa). Lo decide la global `arboles_lod_editor` (`project.godot`, default 0): `ArbolBosque._ready` la pone en 1 solo con `Engine.is_editor_hint()`, en el RenderingServer (no se guarda). Jugando vale 0 y el LOD es el de siempre. Para ver la copa completa hay que correr el juego.

## Bosque (`ArbolBosque`)

Para muchos arboles, el equivalente a los sectores + MultiMesh del cesped. Lo armo Neon Worker.

- Archivos: `visual/arboles_hojas/arbol_bosque.gd` (`@tool`, `class_name ArbolBosque`), `data/arbol_bosque_tuning.gd` (`ArbolBosqueTuning`) y `data/arbol_bosque_tuning.tres`.
- Uso: un nodo `ArbolBosque` en la escena con las instancias de `arbol_01.tscn` (u otras variantes) como **hijos directos**; se mueven, rotan y escalan normal en el editor.
- Al jugar (`_ready()`) agrupa los hijos en `_BosqueSectores/Sector_<x>_<z>` y libera los `MeshInstance3D` originales (si un arbol trae `CollisionObject3D`, conserva el nodo y su colision).
- Editor: `editor_preview` arranca apagado (los arboles siguen seleccionables); prendido oculta los originales y muestra los sectores, con boton `Reconstruir bosque`. Antes de guardar (`NOTIFICATION_EDITOR_PRE_SAVE`) restaura la visibilidad: la escena nunca se guarda con arboles ocultos.
- Sectores: celda XZ de `sector_size` segun la posicion de la raiz del arbol (tronco, hojas y raices del mismo arbol caen juntos). Un `MultiMeshInstance3D` por `(mesh, material, cast_shadow, visibility_range_end)`, con las mallas del GLB y los mismos `.tres`; sin `use_colors` ni `use_custom_data`.
- `custom_aabb` = union de las mallas del sector + `max(extra_cull_margin, aabb_margin)`. `visibility_range_end` = `min(rango de la malla, view_distance)` + media diagonal del AABB, sin fade del motor (el fade lo hace el shader).
- Knobs en `data/arbol_bosque_tuning.tres`: `sector_size` (32 m), `view_distance` (0 = sin limite, el valor actual: los arboles no hacen pop), `aabb_margin` (3 m), `cast_shadows` (true, respeta el `cast_shadow` de cada malla), `shadow_distance` (70 m: desde ahi el sector apaga sus sombras; 0 = sombras hasta `view_distance`; usa la camara activa o la de `camera_output`), `shadow_update_interval` (0,15 s).

### Plantado (`PlantadorArboles`)

- `visual/arboles_hojas/plantador_arboles.gd` (`@tool`, solo editor): planta `escena_arbol` (o, si `escenas_arbol` tiene escenas, una al azar de esa lista; repetir una la hace mas frecuente) al azar sobre Terrain3D en un disco de `radio` alrededor del nodo, como hijos de `destino` (el `ArbolBosque` hermano), y llama `rebuild()`.
- En `nivel_6`: `Terreno/PlantadorArboles` con `radio` 150, `cantidad` 300, `separacion_min` 9, `escala` 0,8–1,25, `pendiente_max` 30°, `altura_min` 4 (deja costa y agua) y `despejar` (dummy, player, `Arbol01`) con `radio_despeje` 12. Con esas reglas entran 134.
- Botones `Plantar` (borra lo plantado antes y vuelve a plantar; mismo `semilla` = mismo bosque) y `Borrar plantados`. Solo toca hijos con meta `plantado_por_plantador`: los arboles puestos a mano no se borran.
- Los plantados quedan como instancias normales: se pueden mover o borrar a mano, pero el proximo `Plantar` los pisa.

### Sombra falsa (`SombraFalsaArboles`)

Las sombras reales se apagan por sector desde `shadow_distance` (70 m; con 45 m el corte se notaba). Desde ahi hacia afuera el suelo y el cesped pintan una **sombra falsa**, como la de nubes (pedido de Tutupa: que lejos no se pierda la sombra).

- `visual/arboles_hojas/sombra_falsa_arboles.gd` (`@tool`, `Terreno/SombraFalsaArboles` en `nivel_6`): en `_ready` mide la copa de cada arbol del `ArbolBosque` hermano (AABB de las mallas con `filtro_malla` = "Hojas"), pinta un mapa visto desde arriba (una mancha por copa, R8) y lo publica en las globales `tree_shadow_map`, `tree_shadow_rect`, `tree_shadow_height` (altura media de copa), `tree_shadow_strength` y `tree_shadow_fade`. Boton `Hornear` para rehacerlo en el editor tras mover arboles.
- `sombra_falsa_arboles.gdshaderinc` (lo incluye `controls_light.gdshaderinc`, o sea `terrain_ground` y `procedural_grass`): proyecta el mapa segun `light_direction` hasta la altura de copa, igual que `get_cloud_noise()`. `controls_attenuation()` la combina con `min(ATTENUATION, falsa)`: donde ya hay sombra real no oscurece el doble.
- Aparece entre `shadow_distance - transicion` y `shadow_distance` (lee el `shadow_distance` del tuning del bosque).
- Knobs en `data/sombra_falsa_arboles_tuning.tres`: `fuerza` (0,8), `transicion` (40 m: la falsa entra de 30 a 70 m, degradado largo para tapar el corte de la real), `escala_radio` (0,85), `nucleo` (0,45), `metros_por_pixel` (0,5), `filtro_malla`.
- Es una mancha redonda por copa: no tiene la forma de las hojas ni se estira con el sol bajo. Lejos alcanza.
- Tambien escucha el `changed` del tuning del bosque: si cambia `shadow_distance`, rehornea y republica el fundido.

### Fundido de la sombra real (dither)

- `visual/arboles_hojas/sombra_real_dither.gdshaderinc` (lo incluyen `arbol_hojas` y `arbol_tronco`): en la **pasada de sombra** (se detecta porque `INV_VIEW_MATRIX` no es la camara principal), cada arbol deja de escribir el shadow map con trama Bayer 8x8 segun la distancia de su origen a la camara principal. El PCF suaviza la trama: en el piso la sombra se aclara de a poco.
- Usa la misma ventana `tree_shadow_fade` que la falsa: la real se va mientras la falsa entra (cruce). Cuando el sector apaga su `cast_shadow` en `shadow_distance`, sus arboles ya no escribian nada: el corte no se ve.
- Con `tree_shadow_strength` 0 (escena sin `SombraFalsaArboles`) no hace nada: la sombra real queda entera.

## Panel (`ControlsV2` > Arboles)

En `nivel_6`, `Ambiente/ControlsV2` tiene el grupo **Arboles** (subgrupos Hojas, Tronco, LOD de hojas, Sombras, Plantado). Son **proxies**: no guardan nada en la escena, leen y escriben directo `M_Arbol_Hojas_Musgo.tres` (incluidos `tint`, `tint_2`, `tint_3`, sus brillos individuales `tint_brightness` / `tint_2_brightness` / `tint_3_brightness`, `tint_recolor` por luminancia aclarada y `use_random_tints`), `M_Arbol_Corteza_Musgo.tres`, `data/arbol_bosque_tuning.tres`, `data/sombra_falsa_arboles_tuning.tres` y `Terreno/PlantadorArboles` (`cantidad`, `radio`, `separacion_min`, `semilla` + botones `Plantar arboles` y `Borrar plantados`, que rehornean `SombraFalsaArboles`). `inclinacion_sol` escribe `lean_amount` en hojas y corteza a la vez. El grupo "Arboles" heredado de `StylizedControls` (arboles estilizados viejos, `tree_*`) queda oculto en `ControlsV2`; sigue en la clase base para las escenas stylized.

Tuning en los `.tres` (`M_Arbol_Hojas_Musgo.tres`, `M_Arbol_Corteza_Musgo.tres`): `leaf_half_size`, `tint`, `light_steps`, viento y `lean_amount`. **`lean_amount` tiene que ser igual en hojas y corteza** o la copa se despega de las ramas.

## Texturas

- `assets/textures/corteza/`: `corteza_musgo_256`, `corteza_sauce_256` (256x256) y `corteza_sicomoro_256` (256x512, la fuente es 1:2). Reducidas de las texturas de Tutupa para el look low-poly.
- `assets/textures/hojas/hojas_celandine_atlas_128.png` (**en uso**): 5 hojas de `celandine_01` (Poly Haven, elegida por Tutupa) recortadas sin tallo ni tiras de pasto, mas 3 espejadas, en celdas de 128 px, grilla 4x2, base abajo, alpha binario. Cualquier atlas nuevo tiene que respetar esa grilla (las UV2 de la malla la asumen).
- `hojas_helecho_atlas_128.png`: una hoja de helecho en 8 variantes (giro, espejo, brillo), el atlas anterior.
- `hojas_musgo_atlas_128.png`: 8 ramitas de `moss_01` (Poly Haven), el atlas anterior.

## Estado

- `SM_Arbol_01` (de Tutupa) en `nivel_6`, `Terreno/Arbol01`, junto al `TrainingDummy`. 1799 tarjetas de helecho (`leaf_half_size` 0,6), 634 tris de tronco, 360 de raices.
- Las raices son de diseno, fijas en la malla. Pendiente: generarlas al colocar el arbol, pegadas al terreno.

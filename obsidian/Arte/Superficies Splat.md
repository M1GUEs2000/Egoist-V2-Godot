---
title: Superficies Splat
tags:
  - egoist
  - arte
  - sistema
aliases:
  - Splatmap
  - SplatSurface
  - Puente pintado
status: active
system_status: E2
hito: H3
---

# Superficies Splat

> [!abstract] Qué es esta nota
> Cómo se pinta una malla con varios materiales desde Blender: el splatmap dice **qué material**
> va en cada punto y la orientación de la cara dice **qué versión** de ese material (piso, pared o
> techo). Hoy lo usa el puente de [[Stylized Scene]] (`stylized_scene_3`). Es la única fuente
> para la parte técnica; el color del césped sigue viviendo en [[Cesped]] y en las paletas.

## La técnica

Se llama **texture splatting** (splatmap) y es la forma estándar de mezclar materiales en una
superficie: la usan Unity Terrain, las capas del Landscape de Unreal y Terrain3D. Una textura de
control, pintada sobre la UV del modelo, guarda **pesos** en sus canales, y el shader mezcla una
capa por canal. Un píxel mitad azul mitad verde es mitad piedra, mitad césped.

**El negro es una capa más.** Lo que no está pintado (R+G+B = 0) es el "vacío", así que tres
canales RGB dan **cuatro** capas.

### Splatmap por UV contra pintura por vértice

Las dos variantes se usan mucho; para una pieza grande y única como el puente conviene la de UV.

| | Splatmap por UV (lo que usamos) | Pintura por vértice |
|---|---|---|
| Resolución de la mezcla | La de la imagen (1024 px) | La de la malla (necesita muchos vértices) |
| Costo | Una textura más | Casi gratis |
| Bordes | Finos, del detalle que se pinte | Blandos, siguen los triángulos |
| Uso típico | Piezas grandes o únicas | Props repetidos, niveles modulares |

## Qué es cada color

La tabla vive en el nodo `SplatSurface`, no en el shader: cambiar qué es un color es cambiar un
export. Así está el puente hoy:

| Color | Capa | Piso | Pared |
|---|---|---|---|
| Negro | Vacío | `concrete_wall_01` | la misma |
| Azul | Piedra | `ground_tiles_24` | `white_bricks_wall_01` |
| Verde | Césped | color del piso del campo + matas | color del piso del campo, sin matas |
| Rojo | Por definir | (se pinta como el negro) | — |

Cada capa trae **color, normal (convención GL) y AO**. Las texturas son de 1k y están copiadas en
`world/stylized_3/puente/texturas/`.

## Suelo, pared y techo: la orientación

Se sabe por la **normal** de la cara, comparada contra "arriba":

- Piso: la normal apunta hacia arriba, `normal.y ≈ 1`.
- Pared: la normal es horizontal, `normal.y ≈ 0`.
- Techo: apunta hacia abajo, `normal.y ≈ -1`.

La física del juego usa la misma idea: `CharacterBody3D` decide `is_on_floor()` / `is_on_wall()`
con `floor_max_angle` (45° por defecto), y un `RayCast3D` devuelve la normal del punto tocado.

En el shader, la transición no es un corte seco en 45°: se mezcla en una franja
(`wall_start` = 0.55 a `wall_end` = 0.75 en `normal.y`) para que la curva que une el piso con la
pared no marque una línea. **El techo cae del lado de pared** mientras no haya variante de techo.

> [!important] Solo las capas que lo necesiten tienen variante de pared
> Hoy solo la **piedra**. Cada variante suma tres texturas al material, y el shader ya lee 16
> (splat, 4 capas × 3, más los 3 ruidos de zonas del césped). Algunas placas no aceptan muchas
> más en un solo material. Si hace falta crecer: variantes sin AO propio, o texture arrays.

### La pared se proyecta desde el mundo, no por UV

La UV del puente es un **smart UV**, que rota las islas. Por UV, los ladrillos saldrían acostados
en alguna pared. La variante de pared se proyecta desde el mundo: la U corre a lo largo de la
pared y la V es la altura, así el ladrillo siempre queda derecho. Se mezclan las dos proyecciones
verticales (la que mira a X y la que mira a Z) según hacia dónde mira la cara, así no hay costura
en las curvas. Por eso el shader calcula la **normal final a mano** (`NORMAL`, no `NORMAL_MAP`):
mezcla la normal por UV de las capas del piso con la normal proyectada de la pared.

## El verde: césped

Hace dos cosas:

1. **El piso toma el color del piso del campo.** `SplatSurface` copia **a 10 Hz** (como
   `TerrainGrass`) los uniforms que el material del puente comparte con el material de las matas
   (y, si falta alguno, con `campo_ground.tres`): zonas, manchón. A las hojas de pared les copia
   aparte los que comparten con las matas: paleta y viento (`wind_noise`, `wind_scale`,
   `wind_speed`, `wind_strength`, `wind_direction`). Se repite porque ControlsV2 y `WorldVisual`
   los reescriben en vivo. Solo escribe lo que cambió.
2. **Siembra matas** del material de `blade_material` sobre las caras verdes que miran hacia arriba
   (`grass_min_up` = 0.7). Las paredes verdes toman el color y llevan hojas de pared, no matas.

### Matas con el estándar de nivel_6

Si `blade_material` usa `procedural_grass.gdshader` (en Nivel 7: `terrain_grass_material.tres`,
el mismo que `Terreno/CespedGPU` y que maneja `ControlsV2`), las matas son **mechones del campo
GPU**:

- La CPU solo pone la raíz de cada mechón; el shader hace tamaño (`blade_dimensions`), giro,
  viento, paleta, luz, empuje del jugador y fundido por distancia (`fade_end`). Cualquier slider de
  ControlsV2 mueve a la vez el terreno y el splat. El shader lo sabe por el instance uniform
  `placed_tufts` = 1 de cada sector (apagado por defecto: el terreno no cambia).
- Malla `grass_tuft.obj` (las tres tarjetas aprobadas), sin sombras propias.
- **LOD de tres niveles** con `grass_tuning` (`terrain_grass_tuning.tres`, el mismo del terreno):
  cada sector de 16 m va con sus mechones barajados; el shader desvanece uno por uno los que
  sobran desde `lod_distances`, y cuando todo el sector pasó el umbral la CPU baja
  `visible_instance_count` a `lod_density` (100 / 50 / 25 %).
- Corte del motor (`visibility_range_end`) justo detrás de `fade_end`, **sin `FADE_SELF`** (pasaría
  el sector a transparente). Las hojas de pared y las matas del modo viejo tampoco lo usan ya.
- **Las hojas de pared se optimizan igual que los mechones**: ramilletes barajados por sector,
  buffer armado de una, `placed_lod_counts` por sector y el mismo `visible_instance_count` por
  distancia. En el shader (`puente_hojas_pared.gdshader`) cada ramillete se achica hasta
  `fade_end` (sin pop), se ralea por `INSTANCE_ID` y usa la luz de ControlsV2: escalones, nubes y
  sombra falsa de los árboles, como el césped. `lod_distances`, `fade_end` y
  `sector_fade` **no** salen del césped: las hojas tienen alcance propio (son muchas menos que las
  matas), `wall_leaves_full_distance` (100 m al 100 %), `wall_leaves_half_distance` (150 m al
  50 %, después 25 %) y `wall_leaves_view_distance` / `wall_leaves_view_fade` (se achican hasta
  desaparecer a 220 m). `lod_transition` sí lo copia el sync.
- **Sombra de las hojas**: `wall_leaves_up_bias` vale 0 en Nivel 7. Con el 0.85 de antes, la
  normal miraba al cielo y las hojas tomaban sol de lleno aunque la pared estuviera de espaldas
  al sol o en sombra. Con 0 se iluminan con la normal de la pared y se oscurecen junto con ella.
- **El piso y las paredes del splat** (`puente_splat.gdshader`) usan la misma luz que el suelo del
  terreno (`terrain_ground.gdshader`): `controls_light_amount` + `controls_attenuation`. Las nubes
  y la sombra falsa de los árboles oscurecen todo el modelo junto con el pasto; `light_model`,
  `cloud_shadow_strength` y compañía los copia el sync desde el material del césped.
- `blade_size`, `size_variation`, `view_distance` y `view_fade` no se usan en este modo: mandan el
  material y el tuning. `grass_density` (12 en Nivel 7, como el terreno) y `max_blades` sí.
- Nivel 7 tiene su propio material de hojas, `world/levels/nivel_7/nivel_7_hojas_pared.tres` (copia
  de `puente_hojas_pared.tres`): el viento de nivel_6 no se escribe sobre los puentes.

Con `cesped_campo.tres` (puentes, varas) sigue el modo viejo: tarjetas del atlas con fila por
instancia.

> [!warning] Las matas dependen del sembrador del campo
> `cesped_campo.tres` es un material compartido: quien le empuja el billboard, el atlas y la
> posición del jugador es el `StylizedGrass` del campo. Un puente en una escena sin ese sembrador
> sembraría matas con el material a medio configurar.

Las zonas se muestrean en el XZ del mundo, igual que las matas, para que el color de abajo caiga
en la misma zona que la mata de arriba. En las paredes el XZ no cambia con la altura y el color se
estiraba en **rayas verticales**: ahí se le suma la altura, en proporción a cuán empinada es la
cara.

## Volumen: AO antes que normal map

El ambiente de `stylized_scene_3` es un **color plano** (`ambient_light_source = 2`), que ignora la
normal. El normal
map solo se lee donde pega el sol, y el pixelado (`pixel_scale = 2`) se come el detalle fino. Por
eso el volumen sale del **AO**, que oscurece juntas y grietas directo en el color y se ve con
cualquier luz.

## Archivos

| Archivo | Rol |
|---|---|
| `world/stylized_3/puente/puente.tscn` | El puente: modelo + nodo `Splat`. Se instancia en `Puente3` de `stylized_scene_3`. |
| `world/stylized_3/puente/splat_surface.gd` (`class_name SplatSurface`) | Declara qué es cada color, empuja las texturas al material, sincroniza el verde con el campo y siembra las matas. `@tool`. |
| `world/stylized_3/puente/puente_splat.gdshader` + `.tres` | Solo mezcla: pesos del splat, orientación, AO, normales. |
| `world/stylized_3/puente/puente_splat.png` | El splatmap. |
| `world/stylized_3/puente/puente.glb` | El modelo, exportado de `Puente.002`. Colisión trimesh generada desde su `.import`. |
| `world/stylized_3/puente/puente_v4.tscn` | El puente V4: instancia `assets/models/walls/PuenteV4.glb` (un solo objeto, unido en Blender) con **un** nodo `Splat` y los mismos knobs que `puente.tscn`. Sus splatmaps son los que el GLB trae embebidos (`PuenteV4_PuenteV4.png`, `PuenteV4_Pilares.png`, importados sin compresión). Colisión trimesh desde el `.import` del GLB. |

## Workflow Blender → Godot

1. En `Documents/Blender/Arbol_Anime/Puente.blend`, pintar la imagen `Puente` sobre `Puente.002`.
2. **Guardar la imagen** (Image > Save). Apunta directo a `puente_splat.png` del proyecto, así que
   Godot la reimporta solo. Guardar el `.blend` no alcanza: la imagen se guarda aparte.
3. Si cambia la **malla**: reexportar `Puente.002` a `puente.glb` (solo el seleccionado, sin
   materiales).
4. Hacer foco en la ventana de Godot.

### Flujo en vivo: el `.blend` dentro del proyecto

Para una pieza nueva conviene no exportar GLB: Godot importa el `.blend` directo (usa el Blender
5.1 configurado en *Editor Settings > FileSystem > Import > Blender*). Así está `Varas`:

| Archivo | Rol |
|---|---|
| `assets/models/varas/Varas.blend` | El modelo. Se edita **esta** copia, no la de `Documents/Blender`. |
| `world/stylized_3/varas/varas_splat.png` | El splat. La imagen del `.blend` apunta acá. |
| `world/stylized_3/varas/varas.tscn` | Modelo + nodo `Splat` (`uv_meters` 175). |

- Pintar → **Alt+S** (Image > Save) → clic en Godot: se reimporta el PNG y `SplatSurface` resiembra
  solo (escucha el `changed` de sus splatmaps).
- Modelar → **Ctrl+S** → clic en Godot: se reimporta el mesh.
- El `.import` del `.blend` va sin cámaras ni luces y con materiales en *placeholder*: `SplatSurface`
  los reemplaza igual, y exportarlos desempaquetaba imágenes viejas que el `.blend` traía adentro.
- Cambiar un parámetro del `.import` a mano no reimporta solo: Godot compara el archivo fuente, no la
  configuración. Hay que reimportar desde el dock Import.

### Pintar un nivel entero (Nivel 7)

En un nivel armado en Blender ([[Niveles]]) se pinta **todo el nivel en una sola imagen**: todas las
piezas pintables comparten un atlas de UV a la misma densidad, así que un solo splatmap y un solo
`uv_meters` sirven para todas.

| Archivo | Rol |
|---|---|
| `world/levels/nivel_7/nivel_7.blend` | Las piezas de la colección `Nivel_7`. |
| `world/levels/nivel_7/nivel_7_splat.png` | El splat del nivel: 2048², negro de arranque. Su `.import` va sin compresión (`compress/mode=0`, `detect_3d/compress_to=0`). |

Qué está preparado en el `.blend` *(2026-12-10)*:

- **Piezas pintables:** las paredes (`pared_*`, `curso_*`) y los pisos (`Cube*`) de `Nivel_7`. Las
  piezas del Brazo, la zona verde, la mano hold y los gizmos no se pintan: el import las reemplaza
  por su escena.
- **UV:** `UVMap` de cada pieza, hecho con *Smart UV Project* (66°, margen 0.004) sobre todas juntas
  **en coordenadas de mundo** (se desplazan los vértices al mundo, se desenvuelve y se vuelven), así
  la escala del objeto no estira la trama. Densidad: **1 unidad de UV = 152.7 m** (≈13 px por metro).
- **Materiales:** `M_Greybox_Pared` y `M_Greybox_Piso_Splat` (el de los pisos, que antes no tenían
  material) llevan un nodo de imagen `Splat_Nivel7` **suelto** (sin conectar) y activo: se ve en
  modo sólido con color *Texture*, y como no está conectado no cambia lo que exporta el glTF.
- **Texture Paint:** modo *Single Image* con lienzo `nivel_7_splat` y paleta `Splat_Nivel7` (negro,
  azul, verde, rojo).

Pintar:

1. Seleccionar la pieza y entrar a **Texture Paint** (el lienzo ya es `nivel_7_splat`, sirve para
   cualquier pieza).
2. Elegir el color de la paleta `Splat_Nivel7` y pintar. Para un borde duro, *Falloff* constante;
   para mezclar capas, el falloff suave por defecto.
3. **Alt+S** (Image > Save): guarda el PNG. Guardar el `.blend` no lo guarda.

Una pieza duplicada copia la UV de la original: comparte su lugar en el atlas y lo que se pinte
en una aparece en la otra. Para darle lugar propio hay que rehacer el atlas con el mismo método, y
eso cambia la UV de todo: lo ya pintado queda corrido. Conviene sumar las piezas antes de pintar.
En Godot: las 18 piezas llevan la Custom Property `splat = res://world/levels/nivel_7/nivel_7_splat.tscn`,
y `level_import.gd` les cuelga una copia de esa plantilla (un `SplatSurface` con el splatmap del
nivel, `uv_meters` 152.7 y la tabla de colores copiada de `Varas`) en vez de `world_burn`. Los
colores y knobs del nivel se tunean en `nivel_7_splat.tscn` y valen para todas las piezas. Pintar →
Alt+S → clic en Godot: el PNG se reimporta y cada `SplatSurface` resiembra solo. Una pieza nueva
necesita la misma Custom Property.

## Knobs (Inspector del nodo `Splat` en `puente.tscn`)

Se tunea en `puente.tscn`, no en `stylized_scene_3`: ahí el puente está instanciado y no se ven
sus hijos. Lo que se cambie vale para todas las copias.

| Knob | Qué hace |
|---|---|
| `blend_sharpness` | Dureza del borde entre capas del splatmap (0.1 a 16.0). 1 = degradé suave tal cual se pintó en Blender; <1 = más difuso; >1 = corte más duro. |
| `normal_strength` | Relieve de los normal maps (0-6). |
| `ao_strength` | Cuánto oscurece el AO; más de 1 exagera las juntas. |
| `wall_start` / `wall_end` | Franja de la transición piso → pared, en `normal.y`. |
| `*_tile_meters` | Tamaño de una repetición de cada textura, en metros. |
| `*_tint` | Tinte por capa. |
| `grass_density`, `grass_threshold`, `grass_softness`, `grass_min_up` | Cuántas matas de césped en piso, desde cuánto verde, borde ralo, qué tan horizontal. |
| `wall_leaves_texture`, `wall_leaves_alpha_scissor`, `wall_leaves_scale` | Textura 1 de hojas (ej. `Fern Leaf.png`), su umbral de recorte alfa y su **tamaño/escala independiente**. |
| `wall_leaves_texture_2`, `wall_leaves_alpha_scissor_2`, `wall_leaves_scale_2` | Textura 2 de hojas (ej. `leaf_alpha.png`), su umbral de recorte alfa y su **tamaño/escala independiente**. |
| `wall_leaves_texture_tuning` | Balance de mezcla entre texturas (0 a 100): 100 = 100% Textura 1, 0 = 100% Textura 2, 50 = mitad y mitad (50/50). |
| `wall_leaves_variation` | Variación aleatoria de tamaño entre ramilletes de hojas. |
| `wall_leaves_direction`, `wall_leaves_angle` | Dirección de crecimiento/caída (`COLGANDO_ABAJO`, `TREPANDO_ARRIBA`, `ALEATORIO`) y ajuste fino de giro en grados (-180° a 180°). |
| `wall_leaves_wall_offset` | Despegue respecto al muro en metros (evita que las hojas queden enterradas en piedras). |
| `wall_leaves_sun_strength` | **Fuerza del sol** sobre las hojas (0.0 a 3.0, default 1.3). Sube este valor para iluminarlas con más fuerza bajo el sol. |
| `wall_leaves_up_bias` | **Inclinación hacia el cielo/sol** (0.0 a 1.0, default 0.75). Hace que las hojas capturen la luz solar directa desde arriba en vez de quedar en penumbra de pared. |
| `wall_leaves_brightness` | **Multiplicador de brillo del albedo** (0.5 a 3.0, default 1.15). Aclara u oscurece el tono del follaje. |
| `wall_leaves_use_texture_color` | Si es true, multiplica el color del césped por el color propio del PNG. Si es false (default), usa el color puro y limpio del césped usando la textura solo como silueta. |
| `wall_leaves_material`, `wall_leaves_density`, `wall_leaves_threshold` | Material (`puente_hojas_pared.tres`), densidad y umbral de verde. |
| `surface_splat_maps`, `surface_uv_meters` | Solo para mallas unidas: splatmap y metros por UV de cada superficie. Vacíos = `splat_map` y el `uv_meters` del material para toda la malla. |

`uv_meters` (184) vive en el material: una unidad de UV del puente son 184 m, porque el smart UV
tiene densidad pareja. Con eso los tamaños de textura se dan en metros reales.

### Una malla unida con varios splatmaps

Al unir objetos en Blender (Ctrl+J), cada material queda como una **superficie** de la malla, y cada
pieza conserva su splatmap y su densidad de UV. `SplatSurface` lo resuelve con dos exports:

- `surface_splat_maps`: el splatmap de cada superficie, por índice.
- `surface_uv_meters`: el `uv_meters` de cada superficie (0 = el del material).

Con esos llenos, en vez del `material_override` pone una copia de `surface_material` en cada
superficie; los knobs siguen siendo uno solo. En `puente_v4.tscn`: superficie 0 = pilares
(`Pilares`, 35.7), 1 = tablero (`PuenteV4`, 452.9), 2 = `Cube` (`Pilares`, 48.1). La densidad se
mide como √(área 3D / área UV) de cada superficie, con la escala del nodo aplicada. El orden de las
superficies es el de los materiales en el glTF: si en Blender cambia el orden de los slots, cambia
el índice.

El shader del puente ([puente_splat.gdshader](file:///c:/Users/Tutupa/Documents/Proyectos/Egoist/Godot/egoist-v-2/world/stylized_3/puente/puente_splat.gdshader)), el césped ([cesped_campo.gdshader](file:///c:/Users/Tutupa/Documents/Proyectos/Egoist/Godot/egoist-v-2/world/stylized_3/cesped_campo.gdshader)) y las hojas de pared ([puente_hojas_pared.gdshader](file:///c:/Users/Tutupa/Documents/Proyectos/Egoist/Godot/egoist-v-2/world/stylized_3/puente/puente_hojas_pared.gdshader)) comparten el sistema de color de `zonas.gdshaderinc`. El albedo base, zonas de color, manchones oscuros, puntas iluminadas y el frente de viraje del mundo muerto se sincronizan frame a frame desde el césped hacia las hojas de pared para que el color sea exactamente idéntico. Todos incorporan además el dither Bayer 4x4 de oclusión de cámara.

## Cómo extenderlo

- **Darle material al rojo:** asignar `red_albedo` / `red_normal` / `red_ao` en el grupo
  *Rojo: por definir*. Mientras esté vacío se pinta como el negro.
- **Variante de pared para otra capa:** copiar el patrón de la piedra (`blue_has_wall`, las tres
  texturas `blue_wall_*` y el bloque proyectado desde el mundo en el shader). Mirar primero el
  presupuesto de texturas.
- **Variante de techo:** hoy el techo usa la pared. Separarlo es un segundo `smoothstep` sobre
  `normal.y` negativo. En el puente casi no hay techo que ver: es un canal en U abierto.
- **Quinta capa:** el canal alfa del splatmap.
- **Mejora pendiente conocida:** mezcla por altura (el césped entra primero en las juntas de la
  piedra usando el mapa de altura), la mejora que más se nota en los bordes entre capas.

## Trampas

- **El splat se importa sin compresión VRAM** (`detect_3d/compress_to=0` en su `.import`): la
  siembra lo lee píxel a píxel y la compresión arruina los pesos.
- **Exports nuevos en `SplatSurface` se guardan como `null`** si `puente.tscn` estaba abierta. Pasó
  dos veces en esta sesión. Después de agregar un export, setearlo a mano en el nodo, guardar y
  buscar `null` en el `.tscn`.
- **Un `.gdshader` editado desde afuera no recompila** hasta que la ventana de Godot recupera el
  foco; ni el scan ni el reimport del MCP alcanzan.
- La carta de las matas está **copiada** en `StylizedGrass`, `AreaShape3D` y `SplatSurface` (nombrar
  `StylizedGrass` arrastra sus preloads). Si cambia `CARD_SIZE` o `VARIANT_ROW`, cambiarlo en los
  tres. Pendiente juntarla en un solo lugar.

## Estado

- Funciona en el editor: capas, AO, sincronización del verde y siembra verificados con captura. La
  variante de pared (ladrillo) y el arreglo de las rayas en las paredes verdes, confirmados por
  Tutupa.
- Sin aprobar jugando: la escena principal (`lvl1-004`) no pasa por el puente.

## Relacionado

- [[Stylized Scene]]
- [[Cesped]]
- [[Blender Pipeline]]
- [[Direccion de Arte]]

---
title: Cesped
tags:
  - egoist
  - arte
  - vfx
status: active
system_status: E4
hito: H1
---

# Cesped

> [!note] Campo procedural del sandbox
> `stylized_scene_3` usa [[Cesped procedural]]: mechones originales colocados por ID en GPU, LOD de cantidad/geometria,
> rafagas y ensanchamiento de canto. Es una variante independiente, en E2 pendiente de playtest.
> `nivel_6` usa [[Cesped Terrain3D]]: la misma silueta adaptada a heightmaps, con suelo de la misma paleta.

> [!abstract] Que es esta nota
> El sistema tecnico del cesped: que archivos lo arman, como resuelve forma/viento/billboard/color,
> y como interactua con el modelo de luz compartido del greybox. Los VALORES de color (los hex)
> viven en [[Paleta Mundo Vivo]] / [[Paleta Mundo Muerto]]; el mecanismo de viraje por mundo vive en
> [[Viraje de Mundo]]. Esta nota es la unica fuente para la parte tecnica del shader/patch.

> [!important] Hay DOS cespedes vivos en el proyecto
> El que cubre el terreno hoy es el **nuevo** (`visual/grass_new/`, base Dylearn), plantado por el
> Instancer de Terrain3D. El **viejo** (`visual/grass.gdshader` + `GrassPatch`) sigue en el repo y
> en `lvl1-003`, y es el que describe el grueso de esta nota. Los dos leen `world_blend` y viran
> por mundo, pero **no comparten shader ni modelo de luz**: ver [[#Cesped nuevo (grass_new)]].

## Que es

Parche de cesped de ejemplo para H1 (greybox): quads billboard en `MultiMesh`, tecnica inspirada en
el paquete de referencia BinbunGrass (video breakdown), pero reescrita para compartir el modelo de
luz del resto del greybox en vez de traer un toon propio. **No es el pasto final de H3** — el stack
objetivo (ver [[Direccion de Arte]]) apunta a un tono unico por instancia sombreado desde el origen
del modelo; esto es un placeholder funcional para probar densidad, color por mundo y feel de viento
antes de esa pasada.

## Arquitectura de archivos

| Archivo | Rol |
|---|---|
| `visual/grass.gdshader` | Vertex (billboard, viento, desplazamiento del jugador) + fragment (corte de silueta, color por parche). Incluye `pixel_toon_light.gdshaderinc` para `light()`. |
| `visual/grass_material.tres` | `ShaderMaterial` unico: knobs de forma/viento/dither + los 4 colores fallback (los pisa `WorldVisual` si hay uno en la escena). |
| `visual/grass_patch.gd` (`class_name GrassPatch`) | Nodo `@tool` que arma el `MultiMesh` sobre un rectangulo (area/densidad/semilla) y empuja `player_position` al material cada frame. |
| `assets/BinbunGrass/src/texture/basic/grass_basic_atlas.png` | Atlas 2x2 de siluetas (degradado gris, no binario) usado por `shape_atlas`. |
| `data/world_visual_tuning.gd` / `.tres` | `WorldVisualTuning`: fuente unica de `living_grass_primary/secondary` y `dead_grass_primary/secondary`. |
| `visual/world_visual.gd` | Nodo `WorldVisual`: empuja esos 4 colores a todos los materiales listados en su export `grass_materials`. |

## Forma: atlas + dither, no alpha blend

`shape_atlas` es un degradado gris SUAVE por brizna (nucleo blanco → borde negro), no una silueta
binaria. El fragment la afila con `smoothstep(shape_threshold ± shape_softness, ...)` **antes** de
compararla contra el mismo Bayer 4x4 que usan las luces puntuales de `pixel_toon_light.gdshaderinc`
(`pixel_toon_bayer`), y descarta con `discard` en vez de alpha blend real:

- Corta con el MISMO grano de dithering que el resto de la escena (un solo lenguaje visual).
- Evita el problema clasico de orden de dibujado entre briznas superpuestas (no hay transparencia
  real que ordenar).
- `shape_threshold` elige donde cae el borde dentro del degradado; `shape_softness` es el ANCHO de
  la franja punteada (en 0 el corte es practicamente duro, sin grano). Bajarlo fue la respuesta a
  "tiene demasiado dithering ese cesped".

## Viento: doble ruido divergente

`wind_noise()` toma dos muestras de `pixel_toon_value_noise` en direcciones que divergen de
`wind_direction` por `± wind_divergence_deg`, cada una a su propia escala (la segunda multiplicada
por `GRASS_DIVERGE_SCALE = 2π`, un numero irracional para que las dos no vuelvan a alinearse en un
ciclo corto), y las **multiplica** en vez de promediarlas — eso da el caracter de rafaga: casi
siempre cerca de 0 salvo cuando ambas coinciden arriba. Solo mueve la punta de la brizna
(`height_t = (1 - UV.y)²`, la base queda clavada al piso). `fake_perspective_strength` estira el UV.x
cuando la camara mira casi de frente a la direccion del viento, para simular profundidad sin
geometria extra.

## Billboard: cilindrico en Y, no esferico

> [!warning] Leccion de esta sesion
> La primera version usaba billboard esferico completo (`MAIN_CAM_INV_VIEW_MATRIX` columnas 0/1/2
> como base entera del objeto). Con la camara isometrica FIJA del proyecto (pitch 30°, ortogonal),
> eso inclina TODAS las briznas el mismo angulo hacia camara: en vez de un pastizal se veia una sola
> masa puntiaguda "peinada" para un lado. Se reemplazo por billboard solo en yaw: `billboard_up` fijo
> en `(0,1,0)`, `billboard_forward` es el forward de camara aplastado al plano XZ. La brizna queda
> parada y solo gira para encarar la camara en el eje horizontal, como pasto real.

Consecuencia directa: como el billboard reemplaza rotacion/escala del `MODEL_MATRIX` (solo conserva
la traslacion), la escala por brizna no puede viajar en el transform de la instancia — viaja en
`INSTANCE_CUSTOM` (x = alto, y = ancho), que arma `grass_patch.gd` al construir el `MultiMesh`.

## Color: degradado por parche, no por hoja

`patch_t = pixel_toon_value_noise(v_world.xz * patch_noise_scale)` elige un punto entre los dos
extremos de la paleta **por mata** (varios metros cuadrados), no de raiz a punta de una hoja
individual. `sparkle_chance` hace que una brizna suelta salte a un tono mas claro para romper la
repeticion. El mix final entre mundo vivo/muerto (`ALBEDO = mix(living, dead, world_blend)`) lo hace
la GPU sola leyendo el `global uniform float world_blend` — mecanismo completo en [[Viraje de Mundo]].

> [!note] `patch_noise_scale` es el tamano de parche, no el color
> Mas alto = parches MAS CHICOS y mas frecuentes (mismo criterio inverso que `cloud_shadow_tiling`).
> Si el cesped se ve "de un solo color plano", el area del `GrassPatch` es mas chica que el tamano de
> parche del ruido — subir `patch_noise_scale` (o agrandar el area) hasta que se vean ambos extremos
> dentro del mismo parche.

## Desplazamiento por jugador

`grass_patch.gd._process()` busca al jugador por el grupo `"player"` (mismo patron que
`WorldManager._resolve_origin`, sin un manager de personajes dedicado hasta que un segundo
consumidor lo necesite — regla de 2) y empuja su posicion global al uniform `player_position` cada
frame. El vertex shader calcula una mascara radial (`player_radius`, `player_falloff_power`) y
empuja la punta de la brizna en la direccion contraria al jugador (`player_strength`). Sin ningun
`GrassPatch` en la escena, `player_position` queda en su default lejano `(100000, 100000, 100000)` y
el cesped no reacciona a nadie.

## Interaccion con la iluminacion del toon shader (pixel_toon_light)

El fragment de `grass.gdshader` solo escribe `ALBEDO` y `ROUGHNESS = 1.0`; toda la luz (direccional
en bandas, dithering de puntuales, sombra de nubes, rim) la aporta `light()` de
`pixel_toon_light.gdshaderinc`, sin duplicar modelo — la misma razon por la que existe ese include
compartido (ver su comentario de cabecera: dos modelos de luz en el mismo frame no matchean).

> [!important] `NORMAL` fijo a `(0, 1, 0)`, no la cara del billboard
> `vertex()` escribe `NORMAL = vec3(0.0, 1.0, 0.0)` — arriba en mundo, **no** `billboard_forward`
> (la cara que realmente mira a camara). Consecuencias reales:
>
> - **La banda de luz direccional es casi la misma en TODO el campo de cesped**, sin importar hacia
>   donde gira cada brizna para encarar camara: `dot(normal, light_dir)` solo depende de la elevacion
>   del sol, no de la brizna. La unica variacion espacial que ve la direccional viene de
>   `pixel_toon_cloud_shadow(v_world)`, que resta luz ANTES de cuantizar en bandas.
>   - **Esto es el knob real detras de los parches verdes mas oscuros que se ven en el editor**:
>     no son un tono de la paleta (`living_grass_secondary` / `dead_grass_secondary`) sino la sombra
>     de nubes procedural pisando esa banda hacia abajo. `grass_material.tres` la tiene ENCENDIDA
>     (`cloud_shadow_strength = 0.3`, a diferencia del default `0.0` del include — es la unica
>     `.tres` del proyecto que la prende) con `cloud_shadow_density = 0.55` y viaja con
>     `cloud_shadow_wind`. Se tunea en el grupo compartido del material (mismos uniforms que
>     `pixel_toon.gdshader`), no en el grupo `Colors` propio del cesped. Bajar `cloud_shadow_strength`
>     (o subirla si se quiere mas lectura de nube) es el knob a mover.
> - **El rim de puntuales** (`silhouette = pow(1 - dot(normal, VIEW), rim_light_power)`) tampoco seria
>   por giro de brizna sino por angulo de camara contra el plano horizontal: con la camara isometrica
>   fija, ese termino es practicamente constante, asi que el rim de puntuales en cesped se comporta
>   distinto que en geometria real (donde `dot(normal, VIEW)` sí varia con la silueta visible).
>   `grass_material.tres` ya compensa bajando `rim_light_boost` a `0.3` (default del include: `5.0`).
> - **Sin sombra propia**: `cast_shadow = SHADOW_CASTING_SETTING_OFF` en `grass_patch.gd`, o sea el
>   cesped no tapa luz a nada mas. Si recibe sombra de otros objetos normalmente via `ATTENUATION`.
> - **Sin especular**: `ROUGHNESS = 1.0` apaga el highlight; toda la lectura de luz es diffuse +
>   bandas + rim.
>
> Usar `NORMAL` fijo (en vez de `billboard_forward`) fue una decision deliberada de esta sesion para
> que el cesped se lea como una alfombra vista desde arriba en vez de un cartel plano que se ilumina
> distinto segun gire hacia camara — pero significa que la variacion de brillo del cesped depende
> casi enteramente de la sombra de nubes, no de la forma de la brizna. Si en H3 se retoma el criterio
> de "un tono por instancia" de [[Direccion de Arte]], este es el punto exacto a revisar.

## Colocacion actual

`world/lvl1-003.tscn` tiene el nodo `WorldVisual` con `grass_materials = [grass_material.tres]` y
dos parches de ejemplo (`GrassPatchDemo`, `GrassPatchDemo2`), ambos retuneados a mano en el editor
(no son los defaults del script):

| Nodo | Posicion | area_size | density | blade_size | height_scale_range | width_scale_range |
|---|---|---|---|---|---|---|
| `GrassPatchDemo` | `(100, 34.99, 4)` | `(7.11, 7.12)` | `29.5` | `(0.62, 0.96)` | `(0.31, 1.83)` | `(0.62, 1.54)` |
| `GrassPatchDemo2` | `(94.85, 34.99, 60.18)` | `(7.11, 7.12)` | `29.5` | `(0.62, 0.96)` | `(0.31, 1.83)` | `(0.62, 1.54)` |

Comparten el mismo `grass_material.tres`, asi que cualquier knob de forma/viento/dither/cloud-shadow
que se tune ahi afecta a los dos parches a la vez.

## Cesped nuevo (grass_new)

El que cubre el terreno. Vive en `visual/grass_new/`: `grass_new.gdshader` (base del demo de
Dylearn, con el viraje de mundo y el modelo de luz portados en Egoist), cuatro `ShaderMaterial` y
tres cards que el Instancer de Terrain3D planta como `MultiMesh` por celda. Sus colores salen de
`WorldVisualTuning` (`*_grass_new_*`, cinco slots por mundo — ver [[Paleta Mundo Muerto]]) y los
empuja `WorldVisual`.

A diferencia del viejo, **no vira por tiempo sino por posicion**: cada brizna calcula su propio
`local_world_blend` contra `burn_origin`/`burn_radius` con la misma erosion de ruido que el piso,
asi que el frente del switch cruza el pasto y el suelo sin costura (ver [[Viraje de Mundo]]).

### Luz

No incluye `pixel_toon_light.gdshaderinc`: trae el toon hibrido del demo para el sol y su propio
dithering Bayer para las puntuales. Tres cosas lo definen:

- **`terrain_instancer_normal = true`** en los tres materiales del terreno: la `NORMAL` se clava en
  **+Y mundo** para que el spin aleatorio del Instancer no cambie como cae la luz en cada brizna.
- **`point_light_wrap`** (0-1, hoy `0.8`): cuanto ignoran las omni/spot esa normal. Con la normal
  en +Y, `N·L` degenera en un gate de ALTURA —una luz baja o lejana le llega a la brizna con el
  angulo casi rasante—, asi que el wrap mezcla hacia half-lambert: en 1.0 la brizna toma la luz
  por alcance puro, como follaje sin volumen. En 0.0 vuelve al lambert crudo del demo.
- **La puntual aporta su color PURO** (`DIFFUSE_LIGHT += LIGHT_COLOR * stepped`), sin pasar por el
  albedo — multiplicarla por un albedo de mundo muerto se comia el color de la luz. Es la razon de
  que la paleta del piso decida cuanto se lee un bloque encima (ver [[Paleta Mundo Muerto]]).

`light_dither_steps` (8) cuantiza esa cobertura: lo que reciba menos de 1/8 de luz cae a cero.
Subirlo recupera rango bajo a costa de despegarse del grano de dithering del resto de la escena.

## Estado

- Listo para el prototipo: silueta, color y dithering aprobados jugando; solo requiere correcciones de bugs.
- Pendiente si se decide que la sombra de nubes en cesped no aporta: bajar `cloud_shadow_strength`
  a `0.0` en `grass_material.tres` (o a un valor mas sutil) es un cambio de un solo numero, sin tocar
  shader.

## Relacionado

- [[Stylized Scene]]
- [[Viraje de Mundo]]
- [[Paleta Mundo Vivo]]
- [[Paleta Mundo Muerto]]
- [[Direccion de Arte]]
- [[VFX]]

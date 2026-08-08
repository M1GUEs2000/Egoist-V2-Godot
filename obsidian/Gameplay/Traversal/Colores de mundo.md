---
title: Colores de mundo
tags:
  - egoist
  - gameplay
  - traversal
  - convencion
status: active
system_status: E2
hito: H1
---

# Colores de mundo

> [!important] Convencion del proyecto
> **NARANJA = mundo vivo. MORADO = mundo muerto.**
> Vale para todo el desarrollo (greybox). Cuando entre el arte definitivo se revisa, pero
> hasta entonces cualquier pieza que exista en un solo mundo, o que cambie segun el mundo,
> se pinta con estos dos colores y con ningun otro.
>
> En bloques de world switch, el color comunica el **mundo destino**, no la pertenencia
> del bloque: morado manda al muerto; naranja manda al vivo. La convencion se mantiene,
> solo se aplica al destino.

> [!important] Colores de mundo != colores de feature
> Una feature de traversal **nunca** reusa un color de mundo. Si lo hiciera, chocaria con
> el bloque de world switch que apunta a ese mundo: parado en el muerto, un bloque de
> launch y uno de "cambiar a vivo" se verian identicos. Por eso launch tiene su propio
> `COLOR_TRAVERSAL_LAUNCH` (rojo) en vez de tomar `COLOR_LIVING`.

## Donde vive

Fuente unica de verdad: `data/world_colors_tuning.tres` (`WorldColorsTuning`), leido por
`core/world.gd` (`World.colors_tuning`). Nadie hardcodea el color en un `.tscn` ni en su propio
script. Cada color tiene su par `_emission` (mas apagado) para el glow. Cambiar los valores en
el inspector del `.tres` cambia el color en todo el proyecto: los 9 consumidores (bloques,
spike wall, enemigos, grietas, eco del otro mundo) pasan siempre por `World.world_color()` /
`World.world_emission()`, nunca leen el campo directo.

## Piezas de Structures y GridMap: pintado por afiliacion (V3, color plano)

*(2026-08-08)* Las piezas greybox del pack modular de Structures y los tiles de `GridMapWorldBurn`
se tiñen con **color plano** desde `WorldColorsTuning` (`data/world_colors_tuning.tres`), no con
textura:

```gdscript
World.colors_tuning.prototype_both   # gris claro -> pieza en ambos mundos (Mode.BOTH)
World.colors_tuning.prototype_none   # verde      -> pieza SIN afiliacion de mundo
World.world_color(World.Kind.LIVING) # naranja    -> mundo vivo (mismo que bloques/enemigos)
World.world_color(World.Kind.DEAD)   # morado     -> mundo muerto

World.prototype_material_v3(color)       # ShaderMaterial (pixel_toon) de color plano
World.paint_all_surfaces(root, material) # pinta cada superficie de cada MeshInstance3D
```

Quien pinta segun quien tenga el modulo:

- Pieza **con `WorldMembership`**: el modulo pinta solo si su export `paint_prototype_material`
  esta en `true` (apagado por default: `WorldMembership` tambien vive en enemigos, que pintan
  su propio color en `EnemyBase` y no deben ser pisados). El color sale de `mode`/`affiliation`:
  naranja si `LIVING`, morado si `DEAD`, gris claro si `Mode.BOTH` (ignora `affiliation`). Se
  repinta cuando cambia el mundo, junto al resto de `_apply_world`.
- Pieza **sin `WorldMembership`**: lleva el modulo hijo `PrototypeDefaultPaint`, que la pinta de
  **verde** en `_ready`. Verde = "esta pieza no participa del sistema de mundos".
- **Tiles de GridMap** (`GridMapWorldBurn`, `world_burn.gdshader`): el uniform `use_flat_color`
  hace que `ALBEDO = albedo_color` sin samplear textura. Mismo mapeo naranja/morado/gris. NO usa
  pixel_toon: su propio shader ya integra un toon lighting equivalente con el quemado del switch.

> [!note] Por que pixel_toon en las piezas de Structures
> `prototype_material_v3()` usa `visual/pixel_art/shaders/pixel_toon.gdshader` (ver [[VFX]] /
> `visual/pixel_art/README.md`), el mismo shader que `test_scene.tscn` ya aplica a mano en su
> piso/bloques/plataformas. Asi las piezas nuevas comparten el look (bandas de luz + dithering
> Bayer en luces puntuales) con el resto del greybox en vez de quedar lisas. Los parametros
> (`toon_steps=4`, `light_dither_steps=8`, `rim_light_boost=0.3`, `rim_light_power=2.0`) son los
> mismos que usa `test_scene` — en particular `rim_light_boost`, que en el shader por default
> vale `5.0` (600%, ilegible) y test_scene lo baja a `0.3`. La escena tambien necesita su propio
> `PixelArtViewport` (baja resolucion + `pixel_outline_post.gdshader`) para que el look final se
> vea completo; sin eso el shader sigue funcionando pero a resolucion nativa.

> [!bug] El dithering solo pasaba con luces puntuales *(corregido 2026-08-08)*
> `pixel_toon.gdshader` solo aplicaba el punteado Bayer 4x4 a luces NO direccionales; la luz
> direccional (el sol, la luz principal de casi todo nivel) caia en una rama aparte con banding
> liso, sin trama. Con eso, cualquier pieza iluminada solo por el sol se veia con bandas planas
> en vez del halftone punteado que se ve en el resto del greybox pixel art bajo luces puntuales.
> Se unifico: ahora las dos ramas pasan por la misma funcion `dithered_bands()`, la direccional
> usando `toon_steps` como cantidad de bandas y la puntual `light_dither_steps`, ambas con el
> mismo `light_dither_pixel_size`. Afecta a TODOS los materiales que usan pixel_toon (test_scene
> incluido), no solo a `prototype_material_v3()`.

> [!note] Triplanar y superficies
> El pintado por color recorre **todas** las superficies de cada mesh, no solo la 0 —
> `surface_override_material` es indexada, se escribe con `set_surface_override_material(idx, mat)`.

> [!important] V2 (texturas Kenney) dormido, no borrado
> `World.PROTOTYPE_TEXTURE_LIVING/DEAD/BOTH/NONE` y `World.prototype_material(texture)` siguen en
> `core/world.gd`, intactos y **sin ningun consumidor**. Se dejaron a proposito por si hace falta
> volver a texturas — no borrar sin decision explicita. El shader `world_burn.gdshader` conserva
> tambien su camino de textura original (`use_flat_color = false`), por si algun material lo pisa.

```gdscript
# Mundo (data/world_colors_tuning.tres, WorldColorsTuning)
living            := Color(1.0, 0.55, 0.05)  # naranja
dead              := Color(0.55, 0.15, 0.9)  # morado

# Feature de traversal (independientes del mundo, siguen en core/world.gd)
const COLOR_TRAVERSAL_LAUNCH  := Color(0.9, 0.1, 0.08)   # rojo
const COLOR_TRAVERSAL_DASH    := Color(0.1, 0.85, 0.25)  # verde
const COLOR_TRAVERSAL_METER   := Color(0.15, 0.85, 1.0)  # celeste
const COLOR_TRAVERSAL_CURSE   := Color(1.0, 0.85, 0.1)   # amarillo

World.world_color(kind)    -> Color   # albedo
World.world_emission(kind) -> Color   # glow
```

## Como aplicarla

- Pieza de **un solo mundo**: se pinta con el color de ese mundo. El nombre del nodo y de
  la configuracion deberian decir cual mundo representa.
- Pieza que **existe en los dos** (misma escena, distinto `WorldMembership.affiliation`):
  un export raiz `world: World.Kind` y el material se genera por codigo desde
  `World.world_color(world)`. Ver `SpikeWall._paint_world_colors()` como referencia.
  Los materiales que queden en el `.tscn` son preview de editor, no la fuente.
- Pieza **neutra** (existe siempre, `Mode.BOTH`): no usa ninguno de los dos. Que no
  compita con la lectura de mundo.
- Pieza de **world switch**: usa el color del mundo destino (`World.opposite_world` del
  mundo actual). Un bloque morado te manda al muerto; el mismo bloque, visto desde el
  muerto, se repinta naranja para indicar que manda al vivo.

> [!warning] Tonos que compiten
> Naranja "de vivo" y amarillo "de maldicion" son vecinos. Si un bloque con maldicion deja
> de leerse contra una pieza del mundo vivo, separar los tonos. Para gritar "peligro" sin
> decir "vivo", usar forma o emision, no el color del mundo.

## Estado

| Pieza | Mundo | Pinta desde |
|---|---|---|
| `TraversalBlock` | Neutro / destino | `World` + `TraversalBlockTuning` |
| `SpikeWall` | Ambos (`world`) | `World.world_color()` |
| `WorldScan` (onda del switch) | Destino | `World.world_emission()` (ver [[World Switch]]) |
| Piezas de Structures (con `WorldMembership`) | Segun `mode`/`affiliation` | `WorldMembership.paint_prototype_material` + `prototype_material_v3` |
| Piezas de Structures (sin `WorldMembership`) | Ninguno (verde) | `PrototypeDefaultPaint` + `prototype_material_v3` |
| Tiles de GridMap (`GridMapWorldBurn`) | Segun sufijo `_living`/`_dead`/ninguno | `world_burn.gdshader` (`use_flat_color`) |

## WorldEnvironment con glow

`test_scene` ya tiene un `WorldEnvironment` (Environment inline, glow HDR threshold 1.0, tonemap
Filmic, fondo oscuro). Es el bloom que hace que TODA la emision alta se lea como halo: glow de
carga de la espada, `HitSparks`, glow verde del wall slide, emision de los bloques y las
particulas brillantes del dash. Es distinto de `WorldVisual` (E0), que sera el sistema de DOS
Environments por mundo con lerp — sigue pendiente. Las particulas del dash pintan su color desde
`World.COLOR_TRAVERSAL_DASH` en codigo, nunca hardcodean el verde en el `.tscn`.

## Pendiente

- Definir el color neutro de las piezas `Mode.BOTH`.
- `WorldVisual` (E0) deberia derivar los dos Environments de estos mismos colores, partiendo del
  `WorldEnvironment` unico que ya existe.

## Relacionado

- [[Bloques]]
- [[Traversal]]
- [[Afiliacion de Mundo]]

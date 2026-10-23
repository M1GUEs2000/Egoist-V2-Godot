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

> [!important] Convencion del proyecto *(2026-10-21)*
> **Manda `data/world_colors_tuning.tres`.** Cada mundo se lee por su **glow**:
>
> | Mundo | Albedo | Glow (emision) |
> |---|---|---|
> | Vivo | turquesa `#1DBDA3` | **fucsia** `#EE005A` |
> | Muerto | azul petroleo `#1D415B` | **verde lima neon** `#C1FE1A` |
>
> Lo que el jugador ve depende de **en que mundo esta**: parado en el vivo, lo del otro mundo
> (eco, world switch) brilla **verde neon**; parado en el muerto, brilla **fucsia**.
>
> En bloques de world switch, el color comunica el **mundo destino**, no la pertenencia
> del bloque: verde neon manda al muerto; fucsia manda al vivo.
>
> La convencion vieja (**naranja = vivo, morado = muerto**) quedo obsoleta. El **morado** ya no es
> de mundo: es candidato a color de "evolucion" de habilidades (ver [[ideas]]).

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
World.world_color(World.Kind.LIVING) # turquesa   -> mundo vivo (mismo que bloques/enemigos)
World.world_color(World.Kind.DEAD)   # petroleo   -> mundo muerto

World.prototype_material_v3(color)       # ShaderMaterial (pixel_toon) de color plano
World.paint_all_surfaces(root, material) # pinta cada superficie de cada MeshInstance3D
```

Quien pinta segun quien tenga el modulo:

- Pieza **con `WorldMembership`**: el modulo pinta solo si su export `paint_prototype_material`
  esta en `true` (apagado por default: `WorldMembership` tambien vive en enemigos, que pintan
  su propio color en `EnemyBase` y no deben ser pisados). El color sale de `mode`/`affiliation`:
  turquesa si `LIVING`, petroleo si `DEAD`, gris claro si `Mode.BOTH` (ignora `affiliation`). Se
  repinta cuando cambia el mundo, junto al resto de `_apply_world`.
- Pieza **sin `WorldMembership`**: lleva el modulo hijo `PrototypeDefaultPaint`, que la pinta de
  **verde** en `_ready`. Verde = "esta pieza no participa del sistema de mundos".
- **Tiles de GridMap** (`GridMapWorldBurn`, `world_burn.gdshader`): el uniform `use_flat_color`
  hace que `ALBEDO = albedo_color` sin samplear textura. Mismo mapeo turquesa/petroleo/gris. NO usa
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

> [!note] Triplanar y superficies
> El pintado por color recorre **todas** las superficies de cada mesh, no solo la 0 —
> `surface_override_material` es indexada, se escribe con `set_surface_override_material(idx, mat)`.

> [!important] V2 (texturas Kenney) dormido, no borrado
> `World.PROTOTYPE_TEXTURE_LIVING/DEAD/BOTH/NONE` y `World.prototype_material(texture)` siguen en
> `core/world.gd`, intactos y **sin ningun consumidor**. Se dejaron a proposito por si hace falta
> volver a texturas — no borrar sin decision explicita. El camino de textura de `world_burn.gdshader`
> (`use_flat_color = false`) si se usa: lo toma `WorldBurnPaint` para las mallas de nivel que traen
> textura de Blender (ver [[Niveles]]).

```gdscript
# Mundo (data/world_colors_tuning.tres, WorldColorsTuning)
living            := #1DBDA3  # turquesa   (living_emission #EE005A fucsia)
dead              := #1D415B  # petroleo   (dead_emission   #C1FE1A lima neon)
# Los defaults del .gd siguen en naranja/morado; el .tres los pisa.

# Feature de traversal (independientes del mundo, siguen en core/world.gd)
const COLOR_TRAVERSAL_LAUNCH  := Color(0.9, 0.1, 0.08)   # rojo
const COLOR_TRAVERSAL_DASH    := Color(0.757, 0.996, 0.102)  # lima neon #C1FE1A
const COLOR_TRAVERSAL_METER   := Color(0.15, 0.85, 1.0)  # celeste
const COLOR_TRAVERSAL_CURSE   := Color(1.0, 0.85, 0.1)   # amarillo

# Interaccion con el Brazo (ver brazo-interactuables). No es feature de traversal: marca "esto
# responde al brazo" y no lo habla ningun bloque.
const COLOR_ARM_INTERACT      := Color(0.933, 0.0, 0.353) # fucsia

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
  mundo actual). Visto desde el vivo, el bloque brilla verde neon y te manda al muerto; el
  mismo bloque, visto desde el muerto, brilla fucsia para indicar que manda al vivo.

> [!warning] Los glows de mundo son exactamente colores de feature
> El glow del vivo (`#EE005A`) es el **mismo hex** que `COLOR_ARM_INTERACT` (fucsia del [[Brazo]]),
> y el glow del muerto (`#C1FE1A`) es el **mismo hex** que `COLOR_TRAVERSAL_DASH` (lima de
> traversal). Eso contradice la regla de arriba (una feature nunca reusa un color de mundo):
> parado en el muerto, un interactuable del Brazo y un world switch al vivo brillan igual; parado
> en el vivo, un bloque verde de dash y un world switch al muerto tambien. Falta decidir si es
> querido o si se separan tonos. Juzgarlo a ojo jugando.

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
particulas brillantes del dash. Las particulas del dash pintan su color desde
`World.COLOR_TRAVERSAL_DASH` en codigo, nunca hardcodean el verde en el `.tscn`.

> [!important] El verde de traversal paso de bosque a lima neon
> `COLOR_TRAVERSAL_DASH` era `(0.1, 0.85, 0.25)`, un verde bosque que contra el cesped se perdia.
> Hoy es **`#C1FE1A`**, lima neon. Es UNA constante y por eso el cambio arrastra a todo el
> vocabulario de traversal de una: particulas del dash, bloque verde, burst del doble salto, los
> iconos de dodge del HUD y las siluetas de [[Afterimages]].
>
> El **humo de correr quedo afuera** y a proposito: se tintaba de verde con el sprint y dejo de
> hacerlo el mismo dia (ver [[Sprint]]). Decia lo mismo que las siluetas y lo decia peor; es polvo
> del piso, no una feature de traversal.
>
> Que arrastre a todos es el punto: es lo que hace que el jugador lea "esto es traversal" sin
> aprender un color por mecanica. Si alguna pieza tiene que salirse, se le da color propio en su
> tuning — no se rompe la constante. *(2026-08-14)*

`WorldVisual` es un sistema **distinto de este** y ya esta implementado (no se resolvio con dos
Environments, sino con un solo `Environment` mas un global shader parameter). Vira cielo, mar,
cesped, ambiente, niebla y luz direccional por tiempo, en vez de repintar piezas por afiliacion.
Ver [[Viraje de Mundo]], [[Paleta Mundo Vivo]] y [[Paleta Mundo Muerto]].

> [!note] Discrepancia resuelta *(2026-10-21)*
> La nota declaraba naranja/morado y el `.tres` tenia turquesa/petroleo con glow fucsia/lima.
> Tutupa decidio: **manda el `.tres`**. La convencion de arriba ya esta alineada.

## Pendiente

- Definir el color neutro de las piezas `Mode.BOTH`.
- Decidir el choque de hex entre glows de mundo y colores de feature (ver arriba).
- Los defaults de `data/world_colors_tuning.gd` siguen en naranja/morado (solo importa si se crea
  un `WorldColorsTuning` nuevo sin el `.tres`).

## Relacionado

- [[Bloques]]
- [[Traversal]]
- [[Afiliacion de Mundo]]

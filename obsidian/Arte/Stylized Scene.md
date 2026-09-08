---
title: Stylized Scene
tags:
  - egoist
  - arte
  - sandbox
status: active
hito: H3
---

# Stylized Scene

> [!important] Es un sandbox, no un sistema del juego
> `world/stylized/stylized_scene.tscn` existe para **mirar** el look objetivo de
> [[Direccion de Arte]] antes de H3, con todo tuneable en vivo. Nada de lo que se toca aca llega al
> juego: escribe solo sobre materiales `.tres` propios de `world/stylized/`. El look de verdad se
> sigue tuneando en sus materiales, y el cesped del juego sigue siendo [[Cesped]].
>
> Su unica dependencia compartida es `visual/pixel_art/shaders/pixel_toon_light.gdshaderinc`, que
> tambien usan `grass.gdshader`, `grass_new.gdshader`, `pixel_toon.gdshader` y `world_burn.gdshader`.
> Cualquier cambio ahi si sale del sandbox.

## Que es

Dos islas identicas de 60x60 lado a lado — `IslandPlain` en `x = -30`, `IslandGrass` en `x = +30` —
instancias de la misma `stylized_island.tscn`, para que la **unica** diferencia entre ellas sea el
cesped y se pueda comparar con y sin. Comparten materiales y props (esfera, caja, cilindro, toro,
prisma). Adentro va el Player real, no una capsula.

## El panel de Controls es la unica autoridad

`world/stylized/stylized_controls.gd` es un `@tool` que corre en el editor y desde el inspector
remoto con el juego andando. Un solo slider cae en todos los materiales de la escena en vez de
abrirlos uno por uno. Grupos, en orden: **Toon → Rim → Halftone → Colores → Cesped → Pixelado →
Luces → Cielo**.

En `_ready()` el panel **pisa** lo que tengan puestos los nodos: es el unico lugar donde se tunea la
escena, asi que no hay dos fuentes de verdad para el mismo numero.

> [!warning] El bug de serializacion en `null` — paso cinco veces
> Cuando un script gana un `@export` nuevo y su nodo ya existe en una escena abierta, Godot guarda la
> propiedad como `null` en el `.tscn`, **pisando el default del script**. Sintoma tipico: una
> propiedad que "no hace nada", o valores que se resetean solos (paso con `pixel_scale`, con las diez
> propiedades del cesped y con `sun_energy`/`sun_color`).
>
> Receta: despues de agregar exports, setear **cada uno** explicitamente en el nodo, volver a guardar
> y hacer grep de `= null` en el `.tscn`. Si no aparece nada, quedo limpio.

Las referencias a nodos son `@export_node_path` con un default que ya apunta bien
(`^"../PixelArtViewport"`, `^"../IslandGrass/Grass"`, `^"../WorldEnvironment"`) en vez de exports
tipados: asi no hay que arrastrar nada en el inspector a mano.

## Cesped: BinbunGrass, con su propio modelo de luz

`stylized_grass.gd` siembra un MultiMesh de quads billboard sobre un cuadrado, con posiciones
deterministas por semilla.

> [!important] `StylizedGrass` NO es `@tool`, a proposito
> Un MultiMesh construido en el editor **se serializa dentro del `.tscn`**: con 120k hojas la escena
> paso de 30 KB a 11 MB de floats, y ese buffer se regenera igual en cada `_ready`. Sin `@tool` el
> editor nunca lo arma, la escena queda liviana y el tuneo en vivo sigue andando — que es donde
> importa, porque el pixelado tampoco se ve sin correr el juego.

Dos bugs reales que aparecieron y su causa:

- **"Se rompe el cesped en ciertos angulos"** — `custom_aabb` en cero mientras el shader reemplaza la
  orientacion en `vertex()` para billboardear y encima desplaza por viento y por jugador. Nada de eso
  existe para el culler, asi que las hojas del borde se salen del AABB y el motor las descarta. Se
  arregla calculando un `custom_aabb` que cubra el barrido del billboard, el viento y el empuje.
- **Caida de FPS** — las hojas tenian `cast_shadow` prendido: 24k billboards con alpha se redibujan
  por cada split de la direccional. Apagado por default; ademas la sombra sale mal, porque el
  billboard orienta la hoja hacia la camara tambien cuando quien mira es el sol.

### Luz del cesped

El shader vive en `world/stylized/stylized_grass.gdshader`, copia del original del pack para que el
pack quede intacto. **Lo unico que cambia es `light()`**, y arregla dos sintomas de la misma linea
(`ndotl = dot(LIGHT, NORMAL) * ATTENUATION`, sin clampear y sin `LIGHT_COLOR`):

- **Mancha negra alrededor del jugador**: `NORMAL` esta forzada a `(0,1,0)`, asi que una luz puntual a
  ras del piso queda por debajo del plano de la hoja y el producto punto sale **negativo**. Sumar un
  negativo a `DIFFUSE_LIGHT` **resta** luz, justo donde mas deberia haber.
- **El cesped no se dejaba iluminar por las luces de color**: el original ignora `LIGHT_COLOR`, asi
  que aunque iluminara salia blanco.

`light_color_amount` es la perilla: en `0` colapsa exactamente al comportamiento del pack, en `1` el
cesped toma el color de la luz. Ojo — `LIGHT_COLOR` trae **la energia ademas del color**, asi que con
esto en `1` subir el sol amarillea y brilla el pasto. Si el cesped quedo prendido, la palanca es
`Sun Energy`, no el shader.

> [!warning] `size_variation` no hace nada con `billboard` prendido
> El billboard reemplaza la base de la instancia por la de la camara, y eso descarta la rotacion
> **y la escala** por instancia. Pendiente: reinyectar la escala en la matriz del billboard.

## Cielo: AllSky Free

Los 10 cielos son **paneles equirectangulares** (una sola PNG 2:1), no cubemaps ni geometria. Godot
los dibuja con `PanoramaSkyMaterial` en el fondo del `Environment`: por cada pixel convierte la
direccion del rayo a UV. No hay malla ni draw call de esfera.

El `Environment` toma el ambiente del cielo, asi que `Sky Energy` aclara **toda** la escena, no solo
el fondo. Para cielo brillante con sombras duras: subir `Sky Energy` y bajar `Ambient Energy`.

> [!warning] Godot ignora carpetas con un `project.godot` adentro
> Las texturas de AllSky **nunca se importaban**, por mas scan o reimport: el pack traia su propio
> `project.godot` en `assets/textures/AllSkyFree_Godot/AllSkyFree/`, y Godot saltea entera cualquier
> subcarpeta que contenga uno (la trata como proyecto anidado y ni la escanea). Renombrado a
> `project.godot.disabled` y las 10 se importaron solas.
>
> Mismo problema, todavia sin tocar, en `assets/assets_por_aprobar/Shaders/3DPixelArt_Tutorial/` y
> `3DPixelArt_Tutorial_Vegetation/`.

Tres de los cielos son 16384x8192 **sin compresion VRAM ni mipmaps**: ~512 MB de VRAM cada uno. Para
el sandbox da igual; si alguno termina en el juego hay que bajarle resolucion o comprimirlo.

## Arboles: retro_nature_pack

`world/stylized/arboles_retro.meshlib.tres` — 14 items (`tree01`..`tree08` con follaje,
`tree01_winter`..`tree06_winter` desnudos), colocados en el GridMap `arboles_retro` con celda de 5 m
y sin centrado en X/Z, asi la coordenada de celda por 5 es la posicion en metros.

Lo que el pack **no** trae y hubo que construir:

- Los `.glb` vienen **sin materiales y sin texturas**, y los `.obj` sin `mtllib`. Las PNG estan
  sueltas en `textures/trees/`, sin nada que las vincule al modelo.
- `tree02_winter.glb` esta **roto** (132 bytes, cero meshes). Los `.obj` estan todos sanos, asi que la
  MeshLibrary se armo desde los OBJ.
- **La copa son planos cruzados con alpha**, no geometria solida. Sin transparencia se ven como cajas
  negras.

> [!important] El `.mtl` no alcanza para la transparencia
> El importador OBJ de Godot lee `map_Kd` (la textura se aplica), pero **no activa transparencia**
> aunque la PNG tenga alpha, y `d < 1` tampoco basta. La via que funciona es cambiar el `.import` a
> `importer="scene"` y usar `_subresources` para (a) apuntar el material a un `.tres` propio con
> `use_external` y (b) guardar el mesh a archivo con `save_to_file`. La MeshLibrary apunta a esos
> `.res`.
>
> Para que salga **un** mesh por arbol y no tronco y copa sueltos, los dos objetos del OBJ se fusionan
> en uno solo antes de importar.

Cada arbol tiene su `StandardMaterial3D` en `.tres`: alpha scissor 0.5, `cull_mode` desactivado (los
cards se ven de ambos lados) y filtro **nearest**, que es lo que pide el pixel art. **Cambiar de
estacion es cambiarle la textura al material** — el pack trae `fall`, `spring`, `summer` y `winter`
de cada arbol.

Los items **no tienen colision** (`shapes = []`) y usan `StandardMaterial3D`, no el toon.

## Assets vendorizados: la regla

Todo lo copiado a `world/stylized/` (el shader del cesped, los OBJ de arboles con sus texturas)
existe para que **el pack quede intacto**: son assets vendorizados y una reimportacion pisaria
cualquier edicion hecha adentro.

> [!warning] BinbunGrass esta duplicado en el proyecto
> Vive en `assets/models/grass/` y otra vez en `assets/assets_por_aprobar/Shaders/Cesped/`. Godot lo
> avisa solo con `UID duplicate detected` en cada arranque. Sin resolver.

## Estado

- Anda y se tunea en vivo entero. No esta aprobado jugando: es una herramienta para mirar, no una
  feature.
- El cesped del sandbox **no comparte modelo de luz con el toon** — usa el `light()` del pack. Es una
  decision abierta a proposito (ver la misma tension en [[Cesped]]: dos modelos de luz en el mismo
  frame no matchean).
- Pendientes: `size_variation` bajo billboard; colision de los arboles si se decide que la necesitan.

## Relacionado

- [[Direccion de Arte]]
- [[Cesped]]
- [[Blender Pipeline]]
- [[Paleta Mundo Vivo]]
- [[Paleta Mundo Muerto]]

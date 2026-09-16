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

## Cesped: mechones de geometria de referencia

`stylized_grass.gd` usa las tres mallas de [[Cesped de referencia]], con su propio
`stylized_grass.gdshader`. Sustituye los quads con atlas de BinbunGrass en este
sandbox. El cesped de Terrain3D sigue siendo [[Cesped]].

- 48 000 mechones sobre 57 ? 57 m, mezclados 40% short / 50% medium / 10% tall.
- Sectores de 8 m, un MultiMesh por variante presente: 192 nodos con este preset.
  El culler puede descartar sectores fuera de camara. Los AABB incluyen la flexion.
- `StylizedGrass` sigue sin `@tool`: solo genera buffers en runtime. Los setters
  agrupan cambios en una sola reconstruccion diferida, sin guardar floats en el TSCN.
- `grass_blade_size` ahora indica ancho y altura del mechon medio, en metros:
  `(0.65, 0.55)` con variacion `0.35`; las otras variantes conservan sus proporciones.

### Forma, color y pixelado

Geometria opaca de dos caras, sin atlas ni transparencia. Las hojas se orientan en
varias direcciones dentro de cada mechon: hay volumen incluso con billboard apagado.
El billboard opcional es cilindrico (solo gira alrededor de Y), conserva la escala
y no inclina las raices al mover la camara. El preset usa orientacion natural.

`Controls` conserva los tres colores de paleta y la variacion por parche. Suma:

- `grass_root_darkness`: oscurece la base.
- `grass_tip_color` / `grass_tip_brightness`: color e intensidad del aclarado en puntas.
- `grass_light_steps`: bandas de iluminacion del follaje.
- `grass_wind_strength`: amplitud separada de `grass_wind` (direccion/velocidad).

Los controles de corte alpha se retiraron: no corresponden a estas mallas opacas.
El pixelado sigue en `PixelArtViewport` con filtro nearest y `pixel_scale = 2`.
No se modifica el shader compartido ni el pipeline de pixelado.

### Viento, jugador y luz

El shader desplaza en coordenadas mundo, independiente del giro de cada instancia.
Usa una rafaga de ruido y una oscilacion pequena. La raiz queda fija: la UV importada
por glTF tiene V=1 en la raiz y V=0 en la punta; la mascara es `(1.0 - UV.y)^2`.

`grass_player_strength`, `grass_player_radius` y `grass_player_falloff` siguen
controlando el empuje. Se reduce por distancia vertical para que saltar alto o pasar
por debajo de la isla no doble las hojas. Sin jugador, la posicion vuelve al valor
lejano. El desplazamiento lateral combinado tiene tope de 2.5 m para respetar el AABB.

Normal de follaje hacia arriba, wrap ajustable para luces bajas, luz coloreada y
sombras recibidas. No emite luz ni usa especular. Cast shadows sigue apagado por coste.

Validado en Godot 4.7: tres variantes, 48 000 instancias con buffers y escalas validas;
controles de paleta/viento/billboard; UV de raiz; posicion del jugador; vaciar y
regenerar sin duplicados. Captura del juego con pixelado revisada. Una lectura local
marco 144 FPS en RTX 3050, no un benchmark general. Aprobacion visual jugando pendiente.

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
- El cesped usa su propio modelo de luz de follaje; el toon de los props no cambia.
- Pendientes: aprobar el look del cesped jugando; colision de arboles si se necesita.

## Relacionado

- [[Stylized Scene 2]] — copia con bosque del tutorial al lado y dithering de luces apagado.
- [[Direccion de Arte]]
- [[Cesped]]
- [[Blender Pipeline]]
- [[Paleta Mundo Vivo]]
- [[Paleta Mundo Muerto]]

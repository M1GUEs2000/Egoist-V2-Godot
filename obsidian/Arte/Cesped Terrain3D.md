---
title: Cesped Terrain3D
tags:
  - egoist
  - arte
  - sistema
status: prototype
system_status: E2
hito: H1
---

# Cesped Terrain3D

`world/nivel_6.tscn` tiene `Terreno/CespedGPU` (`TerrainGrass`). Cubre las zonas transitadas
del terreno sin pintar cada mechon: es una ventana de 184 m de lado centrada en la camara,
con corte individual a 88 m. Sigue las alturas, evita huecos y pendientes superiores a 65 grados.
No guarda transforms por hoja ni modifica los datos esculpidos de Terrain3D o las ruinas.

## Archivos

- `visual/terrain_grass/terrain_grass.gd`: adaptador de [[Cesped procedural]], sectores y mascara
  de obstaculos a distintas alturas. Escucha cambios/ediciones de los mapas para reconstruir.
- `terrain_surface.gdshaderinc`: obtiene cada raiz de los heightmaps GPU de Terrain3D, con
  interpolacion bilineal, filtros de pendientes y control de regiones ausentes/holes.
- `terrain_grass_material.tres`: mascara `grass_5.png` (hebras mas gruesas), escala UV 1.74, offset (0,-0.03),
  scissor 0.35 y proporcion original 0.9 x 0.9 m. Paleta por [[Viraje de Mundo|WorldVisual]].
  La textura queda guardada en el uniform `grass_alpha` del recurso externo; define la silueta
  recortada de las tarjetas. `ControlsV2 > Grass Mask Threshold` regula el umbral de recorte.
- `terrain_ground.gdshader`: geometria/geomorph/holes del shader minimo de Terrain3D instalado,
  con los colores de `zonas.gdshaderinc`. Preserva el relieve y sustituye el checker/material gris.
- `data/terrain_grass_tuning.gd` / `.tres`: radio, densidad, tamaño, pendiente y hundimiento de raiz;
  hereda los LOD, rafagas, oscilacion individual y anti-canto de `ProceduralGrassTuning`.

## Panel ControlsV2

`Cielo - Movimiento > Sky Clouds Living` acepta una PNG de nubes con alfa: al asignarla,
el panorama de fondo queda fijo y solo se desplaza esta capa. El cielo sin nubes se asigna
a `Sky Background Living` en el mismo panel. Se requieren ambas PNG para activar las capas;
el panorama original de WorldVisualTuning queda como fallback al quitar una textura. La capa
respeta la semitransparencia y desaparece junto al mundo vivo durante el viraje al muerto.
Sin una capa asignada se conserva el movimiento del panorama completo.

`Sky Motion Multiplier` usa el mismo `TIME` y `cloud_speed` global de las sombras de nube.
Su default es 0.7 (70 % de la velocidad UV); 0 detiene la capa, y `Cloud Speed = 0` detiene
ambos movimientos. Conserva la altura del horizonte. Es sincronizacion visual de velocidad
UV, no correspondencia exacta entre las nubes pintadas y las sombras procedurales.

`Ambiente/ControlsV2` reemplaza el nodo `Controls` de esta escena. Su script
`visual/terrain_grass/controls_v2.gd` hereda todos los paneles de `StylizedControls`:
cielo, luces, niebla, nubes, arboles, pixelado y world_burn. El material GPU conserva la textura,
UV y proporciones originales del cesped del usuario.

- `Grass Path` apunta a `../../Terreno/CespedGPU`, `Grass Material` al material nuevo.
- `Contornos` expone `Outline Brightness` (0-3: menos de 1 oscurece, 1 conserva, mas de 1
  aclara el color local) y `Outline Strength` (0-1). Actualizan en vivo el material de
  `Render/PixelArtViewport/Camera3D/PixelArtOutlinePost`, enlazado por `Outline Material`.
  En `nivel_6` empiezan en 1.3 y 0.85; el panel es la fuente de estos dos valores.
- `Outline Depth Threshold` (0.004) detecta separaciones de profundidad; no esta en metros.
  `Outline Normal Threshold` (0.22) detecta cambios de orientacion entre pixeles. Bajar los
  umbrales detecta diferencias menores; las curvas con normales suaves pueden necesitar un
  umbral de normales menor que las esquinas de una caja. La distancia, resolucion y niebla
  tambien afectan la deteccion/visibilidad; no se decide por tipo de objeto.
- `Grass Count`, `Grass Area` y `Grass Blade Size` escriben el Resource de distribucion;
  `Grass GPU Settings` expone densidad, alcance, pendiente, LOD y anti-canto. Ambos caminos
  se reflejan mutuamente, con guardas para no crear ciclos de senales.
- Viento, direccion, cuantizacion, alfa/dither, puntas, reaccion al jugador y luz llegan
  a uniforms reales del shader. Las flores son opcionales (umbral 1 = apagadas), usando
  la fila floral del atlas existente; el default conserva la silueta `grass_4.png`.
- Parches, paleta y modelo de luz actualizan tambien el suelo mediante una unica llamada
  diferida, sin resembrar ni reconstruir sectores por cada slider de material.
- `Grass Tuning` apunta a la paleta de `WorldVisual` de esta escena. Con colores globales
  activos, los colores locales siguen cediendo a ese recurso, como indica su tooltip.
- `Grass Clouds Enabled` activa para suelo/pasto la sombra de nubes del panel; empieza
  apagado para conservar el aspecto anterior. Las nubes de los otros materiales no cambian.

Los hooks de geometria/flores del panel original conservan su comportamiento en las otras
escenas; solo ControlsV2 adapta esos setters al Resource de TerrainGrass.

Verificado por MCP: edicion en vivo de cantidad, viento, parches/suelo y pixelado;
cambios de densidad en el Resource reflejados en el panel. Tambien se verificaron cantidad
y amplitud de viento desde el inspector del editor. Los valores usados para comprobarlo
se restauran al terminar.

## Rendimiento y cobertura

Hay 529 sectores de 8 x 8 m y solamente tres buffers MultiMesh compartidos: 531, 266 y 133
instancias por sector para los tres LOD. Se reciclan hasta dos sectores por frame. El numero
de regiones del mapa no multiplica este presupuesto: cualquier region valida se cubre al acercarse.
Los sectores fuera de frustum/rango se descartan; las hojas fuera de regiones/holes se rechazan
en vertex. No hay compactacion compute ni draw indirecto; los vertices enviados aun cuestan.

El cambio de cantidad usa distancias 28/48 m. La CPU baja de LOD cuando todo el AABB del sector
cruzo el umbral; el shader desvanece cada mechon por su distancia individual. Esto evita limites
cuadrados de densidad/altura. La geometria usa 2/1/1 segmentos y las sombras propias estan apagadas.

Las ruinas se excluyen con una mascara CPU de 8x8 muestras por sector, no consultas por mechon.
El RID de colision de Terrain3D se excluye de esa consulta: el suelo no puede borrarse su propio pasto.
Los AABB verticales dependen de las alturas reales de cada sector y se actualizan al reciclarlo.
La mascara de obstaculos se refresca al reconstruir/reciclar; no sigue objetos moviles cada frame.

## Color e iluminacion

El suelo copia colores, ruidos, escalas y umbrales del material del cesped al reconstruir.
Tambien comprueba los uniforms compartidos a 10 Hz, tanto en editor como jugando: editar
`ControlsV2 > Grass Material > Oscuros > Shade Amount` (o escala, piso, pasos, colores y ruidos)
actualiza el suelo automaticamente. Solo escribe los valores distintos; no reconstruye sectores.
Esto cubre ediciones directas de ShaderMaterial que no pasan por los setters del panel ni
garantizan una senal `Resource.changed`. `tools/check_ground_palette_sync.gd` verifica este contrato.
Ambos usan las mismas zonas mundiales y barrido vivo/muerto; el suelo usa el color de base,
mientras las puntas del cesped conservan su brillo. Ambos iluminan con normal mundial +Y
para mantener el look de las tarjetas aun en pendientes.

`LIGHT_VERTEX` conserva su valor por defecto: la posicion interpolada de la superficie visible.
No sustituirlo por el centro del sector (cuadros de 8 m) ni por la raiz del mechon: la raiz esta
hundida 0.025 m en el suelo y causa autosombra falsa, que varia con la proyeccion de sombras
al girar la camara. Se conservan las sombras reales de rocas, muros y del propio relieve.
El checker de Terrain3D se desactiva antes de activar el override para evitar codigo debug incompatible.

## Verificacion

Verificado en Godot 4.7 Forward+ mediante MCP, ejecutando el juego completo:

- La escena carga con 62 regiones y los tres buffers compartidos.
- 100 muestras (incluidas coordenadas negativas) de la lectura de heightmap coinciden con
  `Terrain3DData.get_height`: error maximo observado 0.0000021 m.
- Todos los parametros compartidos de color del suelo coinciden con el cesped.
- Un desplazamiento de camara de 128 m en X y 64 m en Z conserva los mismos 529 nodos;
  el campo vuelve al origen sin crecer en cantidad de sectores.
- Ultima ejecucion sin errores nuevos de juego/shader. Terrain3D conserva un aviso sobre
  `free_editor_textures` y su Assets embebido; no afecta estas comprobaciones.

El aspecto final y feel quedan pendientes de aprobacion jugando. No se atribuye una mejora
de FPS universal a partir de estas pruebas.

## Relacionado

[[Cesped]], [[Cesped procedural]], [[Niveles]], [[Viraje de Mundo]].

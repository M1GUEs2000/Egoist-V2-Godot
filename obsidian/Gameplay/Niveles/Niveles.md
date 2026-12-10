---
title: Niveles
tags:
  - egoist
  - gameplay
  - niveles
  - blender
status: active
---

# Niveles

> [!important] Este es EL metodo para hacer niveles
> Casi todos los niveles se arman asi: **en Blender**, con Empties etiquetados para las piezas del
> juego. Godot importa el `.blend` directo y un script lo convierte en el nivel jugable. Antes de
> armar, modificar o revisar un nivel, se lee esta nota entera.

Blender es la **fuente** del nivel. Lo que se toque a mano en Godot sobre el resultado del import se
pierde en el proximo reimport: posicion, tipo, mundo y medidas de cada pieza se cambian en Blender.
El *feel* de cada pieza (velocidades, camara, tiempos) sigue viviendo en su escena de Godot, con sus
defaults; Blender solo pisa lo que declara.

## Como funciona

```
nivel.blend  --(Godot importa con Blender 5.1)-->  glTF con extras  --(level_import.gd)-->  nivel armado
                                                                                          |
escena jugable (.tscn) = ambientacion + Player + instancia del .blend  <------------------'
```

- `world/levels/level_import.gd`: el `EditorScenePostImport` comun a todos los niveles.
- Cada objeto de Blender lleva **Custom Properties** (Object Properties > Custom Properties). Llegan a
  Godot como el metadata `extras` y el script las lee.
- **Guardar en Blender (Ctrl+S) y hacer clic en la ventana de Godot reimporta el nivel solo.** No hay
  export manual.

## Receta para un nivel nuevo

1. **Carpeta**: `world/levels/<nivel>/`. El `.blend` va ahi adentro, nunca en `Documents/Blender`
   (una copia fuera del repo no llega a Godot).
2. **El `.import` del `.blend`**: copiar el de `world/levels/playa_escombros/` (cambiando solo lo que
   haga falta). Lo importante: `import_script/path="res://world/levels/level_import.gd"`, sin
   camaras ni luces. Escribirlo **antes** del primer scan; si Godot ya lo importo, cambiar el script
   desde el dock Import y reimportar.
3. **Armar en Blender**: geometria como mallas comunes, piezas como Empties con `egoist_tipo` (tabla
   de abajo), y `egoist_mundo` en lo que pertenezca a un mundo.
4. **Escena jugable**: `world/levels/<nivel>/<nivel>.tscn`, copiando la de la playa: ambientacion de
   la escena 3 (cielo, niebla, sol, CameraRig, pixel art, sombras de nubes, WorldVisual,
   luciernagas), el Player y un nodo `Nivel` que instancia el `.blend`.
5. **Probar**: el juego se corre entero (la main scene de `project.godot`). Para jugar el nivel nuevo
   hay que apuntar la main scene a el.

## Que se pone en Blender

### Etiquetas

| Custom Property | Que dice | Valores |
|---|---|---|
| `egoist_tipo` | Que es | Piezas: `punto`, `tubo`, `riel`, `plataforma`, `zona_verde`, `mano_hold` · Empty hijo: `destino` · Geometria: `muro_impulso` |
| `egoist_mundo` | En que mundo existe (cualquier objeto: malla o Empty) | `vivo`, `muerto`, `ambos`, `alterna` |

Sin `egoist_tipo`, una malla es **geometria**: se queda como esta y recibe colision estatica con su
forma exacta (`colision = false` la deja sin). Sin `egoist_mundo`, la cosa es solida en los dos
mundos. Con mundo recibe un [[Afiliacion de Mundo|WorldMembership]]: fuera de su mundo se ve como
cascara y no choca; `alterna` es el modo TIMED (cambia sola cada tantos segundos).

Toda malla de geometria se viste con `world_burn` (el shader del world switch, que tambien abre el
agujero de oclusion de camara), via `WorldBurnPaint`. Del material de Blender pasan el **color
base** y, si las tiene, la **textura de color** y el **normal map**: con textura se samplea por las
UVs de la malla, en nearest (el pixelado se conserva); sin textura la malla queda de color plano.
Metal, rugosidad, transparencia y emision se pierden. Las UVs las pone Blender: para que la trama
tenga el mismo tamaño en toda la geometria, se proyectan en espacio de mundo. Con la Custom Property `world_burn = False`
la malla conserva su material de Blender tal cual (vidrios, metales, emisivos), a cambio de que la
camara no la atraviese. La trama de luz es **por objeto y opt-in**: solo la lleva la malla con
`dither = True` (sol y puntuales); el resto queda liso aunque `Controls` tenga el dither prendido.
La trama vive en la superficie del objeto, no en la sombra que proyecta: para que esa sombra caiga
limpia el sol del nivel va con `shadow_blur = 0` y `light_angular_distance = 0`. El modelo de luz de todo el `world_burn` (Toon/Motor y la trama de las luces
puntuales) son los Shader Globals `world_burn_light_model` y `world_burn_light_dither` del proyecto.
El color de la **linea de contorno** de una malla se elige con la Custom Property `contorno` (entero
0..31): es el indice en la paleta del contorno (ver [[Direccion de Arte#Color de contorno por modelo]]).
Sin la propiedad, 0.
Una malla con la Custom Property `splat` (ruta a la plantilla `res://.../<nivel>_splat.tscn`) no
lleva `world_burn`: el import le cuelga una copia de esa plantilla, un `SplatSurface` que la pinta con
el splatmap de Blender (ver [[Superficies Splat#Pintar un nivel entero (Nivel 7)]]). Su shader ya trae el recorte de
camara y las zonas del mundo; `contorno` y `dither` no se aplican.

**Luces**: un nivel con `blender/nodes/punctual_lights=true` en su `.import` importa las luces de
Blender. Llegan con sombra y 12 m de alcance (Custom Property `alcance` para otro); la energia en
Godot es la potencia de Blender / 4π (25 W ~ 2).

Una malla con `egoist_tipo = muro_impulso` es geometria igual (colision siempre, `colision` se
ignora) y ademas es una pared de [[Wall Slide y Wall Jump#Wall Impulse|Wall Impulse]]: su cuerpo
recibe una `WallImpulseSurface` con `data/wall_impulse_default.tres`. Con la Custom Property
`tuning` (ruta `res://` a otro `WallImpulseTuning`) usa ese. La senal verde permanente sale de las
caras pintadas con el material `WallImpulseEmit` (y la malla necesita otro material mas, que es el
que se ve en esas caras); sin caras pintadas el muro funciona igual, solo brilla al usarlo.

### Piezas

Cada pieza es un objeto **malla con la forma real de la pieza** (la del juego, en metros), asi el
nivel se lee y se mide en Blender. La malla no llega al juego: el import la reemplaza por la escena
de la pieza. Las medidas salen de la **escala del objeto**; se rota el objeto para orientar la pieza.
Para poner una pieza nueva se **duplica** una del catalogo (`Shift+D`; si tiene `destino`, con el
hijo seleccionado tambien). Las mallas `Forma_*` son compartidas: no editarlas en Edit Mode.

| `egoist_tipo` | Pieza en Godot | Forma en Blender | Medida / props |
|---|---|---|---|
| `punto` | ArmGrabPoint | Disco fucsia (`Forma_Punto`) | — |
| `tubo` | ArmSpinBar | Barra sobre X (`Forma_Tubo`) | Largo = escala X |
| `riel` | ArmRailGrab | Arco + bola en la entrada (nodos `Egoist_Riel`) | Radio = escala X (uniforme) · `giro` 90 o 180 · `espejo` |
| `plataforma` | Platform | Caja gris centrada (`Forma_Plataforma`) | Tamaño = escala (3 ejes) · `mover`, `girar`, `caer`, `tiempo_viaje`, `tiempo_giro` |
| `zona_verde` | GreenJumpZone ([[Helping Hand]] pull) | Caja verde que nace en el origen (`Forma_ZonaVerde`) | Ancho = escala X · largo = escala Y · alto = escala Z |
| `mano_hold` | HelpingHandHold ([[Helping Hand]] hold) | Cono verde (`Forma_ManoHold`) | Hijo `destino` (opcional: prende el viaje) · `velocidad` (m/s) |
| `destino` | — (lo lee su padre) | Empty flecha, **hijo** de la pieza | A donde va la pieza |

- **Esquinas = `riel` de 90.** El prisma (ArmCurvePrism) ya no se usa en niveles.
- **Riel**: es horizontal a la altura del Empty y su centro es el origen. Se entra por el lado −X
  y dobla hacia +X; si dobla para el otro lado, `espejo = True`.
- **Recorridos** (plataforma que viaja, mano hold): un Empty **hijo** con `egoist_tipo = destino`. El
  glTF no exporta curvas, asi que el camino es un punto. La plataforma saca de ahi su `direction` y
  su `distance`.
- **Cualquier export de la pieza** se puede poner como Custom Property con su nombre exacto
  (`trip_duration`, `spin_speed_max`, `fall_delay`...) y se aplica tal cual. Si el nombre no existe,
  el import avisa con un warning.
- **Riel**: el arco lo dibujan nodos leyendo `giro` y `espejo` del propio objeto (drivers), asi que
  cambiar esas propiedades redibuja la forma. La bola marca por donde se entra.
- **Mano hold**: se rota **solo en Z** (el giro horizontal). La forma ya cuelga hacia abajo; un
  giro en X o Y llega tal cual a Godot y deja la mano patas arriba (sus areas de enganche miran al
  cielo). El columpio va del lado −X (inicio) al +X (final) local.
- **Zona verde**: el origen es la base de la caja; el lado largo de la lamina (escala X) es el
  ancho, y el jugador la cruza a lo largo de Y de Blender. Sus exports (`mode`, `tuning`...) van como
  Custom Property con el nombre exacto.
- Un Empty con `egoist_tipo` sigue funcionando igual (la playa esta armada asi); la forma es solo
  para verla.

### Convenciones

- Nombre del objeto = tipo + numero + mundo: `tubo_03_muerto`, `plataforma_mueve_02`. El nombre pasa
  tal cual al nodo de Godot.
- Colecciones por clase (`Suelo`, `Escombros`, `Interactuables`, `Manos`, `Plataformas`): solo
  ordenan Blender, Godot no las ve.
- Greybox hasta H3: colores planos por mundo (gris neutro, verde vivo, violeta muerto, celeste ambos,
  naranja alterna) para leer el nivel en Blender.
- `show_name` prendido en los Empties para leer el nivel desde el viewport.
- **Referencias que no van al juego** (el personaje para escala, mallas que miden saltos): en un
  nivel con `blender/nodes/visible=2` (Renderable) en su `.import`, se les apaga el render en
  Blender (icono de camara en el Outliner) y Godot no las importa. Sin eso, toda malla es geometria
  con colision.

## Cuidados

> [!warning] Reimportar con la escena abierta puede crashear el editor
> Antes de volver de Blender, **guardar la escena en Godot** y, mejor, tener abierta otra escena.

- El nivel se reimporta solo cuando cambia el `.blend` y Godot recibe foco. Un cambio en
  `level_import.gd` o `WorldBurnPaint` (corren en el import) no alcanza: hay que volver a guardar el
  `.blend` en Blender.

- La geometria que se tiene que agarrar (filos) sigue la regla de [[Blender Pipeline#Geometria que el juego tiene que agarrar]]:
  caras laterales de 1 m o mas y tope plano.
- Los `.blend1` (backups de Blender) no se commitean.
- El Mar de la playa tiene colision (se camina sobre el agua) hasta que haya zona de respawn.
- **Tipo nuevo**: se agrega a `PIECES` en `level_import.gd` (y su caso en `_configure` si sus medidas
  salen de la escala), y se documenta en la tabla de esta nota.

## Niveles

| Nivel | Carpeta | Que es |
|---|---|---|
| Playa con escombros | `world/levels/playa_escombros/` | Greybox de prueba con todas las piezas y los cuatro mundos. |
| Prueba nivel 5 | `world/levels/prueba_nivel_5/` | Greybox con el catalogo de piezas (coleccion `Traversal`, un ejemplar de cada una con su forma real, incluida la `zona_verde`) para duplicar al armar, y dos muros curvos de impulso (`muro_impulso_01/02`). La geometria (pisos, paredes, muros, salas) lleva `M_StoneTileWall`: textura y normal pixelados (128 px en un lienzo de 1k) en `textures/`, UVs en mundo a 3 m por repeticion. Importa solo lo renderizable y las luces. Coleccion `Sala_Materiales`: cuatro cuartos (con/sin ventanas, con/sin luces) con muestras de materiales en `world_burn` y con su material de Blender, para comparar. |
| Nivel 6 | `world/nivel_6.tscn` (datos del terreno en `world/nivel_6_terrain/`) | **Excepcion al metodo de Blender**: el suelo es un nodo `Terrain3D` que se esculpe y pinta en Godot. Ambientacion copiada del nivel 5 (cielo, niebla, sol, CameraRig, pixel art, sombras de nubes, WorldVisual) + Player en (0, 2, 0). El suelo no tiene `.blend`, pero las ruinas si: `world/levels/nivel_6_ruinas/nivel_6_ruinas.blend` (muros, pilares y rocas con el `.import` de la playa, geometria con colision exacta) se arma en Blender sobre una copia del terreno (heightmap exportado de las regiones de Terrain3D, mismas coordenadas: Godot X/Y/Z = Blender X/−Y/Z) y se instancia en el origen de `nivel_6.tscn`. Nodos agrupados: `Ambiente` (ControlsV2, CloudShadows, WorldScan), `Terreno` (Terrain3D, CespedGPU; ver [[Cesped Terrain3D]]), `Jugador` (Player, CameraRig), `Render` (pixel art); `WorldEnvironment`, `Sun` y `WorldVisual` quedan en la raiz porque `WorldVisual` los busca como hermanos y `WorldVisual.find_in` lo busca entre los hijos de la raiz. *(2026-11-11)* |

| Nivel 7 | `world/levels/nivel_7/` | Greybox base para armar un nivel con wall slide (`.import` de la playa; todavia sin escena jugable `.tscn`). **A Godot llega solo la coleccion `Nivel_7`**: el `.import` lleva `blender/nodes/active_collection_only=true`, asi que el `.blend` se guarda con `Nivel_7` como coleccion activa (si se guarda con otra activa, se importa esa). Todo lo demas (cursos, catalogos, gizmos) queda en Blender como kit para copiar adentro de `Nivel_7`. Coleccion `Cursos_WallSlide`: los seis cursos de casillas de [[Valores Traversal]] (recto, arriba, abajo y sus versiones sprint; 5 paredes alternando entre dos lineas, con salida y llegada de 10 × 10 m), la cadena `Curso_cuspide` (10 paredes 8 × 15) y los tres modulos de `Curso_abajisimo` copiados de `lvl1-003`. Lectura de la tabla de casillas: **lado** = separacion entre las dos lineas de pared (de centro a centro), **frente** = hueco entre el final de una pared y el inicio de la siguiente, **vertical** = desnivel entre paredes seguidas; paredes de 1 × 8 × 24 m (normal) y 1 × 16 × 54 m / 40 m (sprint), como en `lvl1-003`. Ademas `Paredes_Catalogo` (los seis largos de la tabla de paredes greybox), `Muros_Impulso` (los dos muros curvos del nivel 5) y `Catalogo_Brazo` (un ejemplar de cada pieza: punto, tubo, riel 90/180, las cuatro plataformas, mano hold y zona verde). Materiales greybox planos; rotulos y medidores con el render apagado. Coleccion `Gizmos_Alcance` (render apagado, no llega al juego; se oculta entera desde el Outliner): lineas de referencia sacadas de [[Valores Traversal]]. Siete arcos de salto (normal 11 m, doble 22 m, salto + dash 18 m, doble + dash 30 m, doble adelante y arriba 16 × 8 m, doble adelante + dash 22 × 8 m, vertical 4 / 8 m), con origen en el despegue y +X hacia donde se salta. Dos plantillas de wall jump, normal (verde) y sprint (rojo): origen en el despegue, 2 m antes del final de la pared; +X es el rumbo del slide y +Y sale del muro. Llevan arcos de 11 m (reenganche a la misma altura / cuspide) y 16 m (maximo), la salida a 45° y una celda de 2 × 2 × 2 m por recorrido de casillas. Ademas, cada pared de los cursos de casillas y de la cuspide lleva de hijo su propio gizmo apuntando a la celda donde engancha la pared siguiente (se mueve y se duplica con ella). Las piezas del Brazo no tienen gizmo: su alcance no esta medido. La excepcion es `zona_verde_01`: lleva de hijo `gizmo_zona_verde_busqueda_30m` (verde lima), los dos frustums de busqueda del [[Helping Hand]] con el tuning activo de `data/green_jump_zone_default.tres` (30 m hacia cada lado, de 4 × 4 m en la cara a 30 × 30 m al final, centrados en la mitad de la altura de la zona; +Y de Blender es el frente, -Z en Godot) y una seccion a 15 m que marca `tether_max_length`. El arco del lanzamiento no tiene gizmo: no esta medido. El gizmo sigue a la zona al moverla o rotarla, pero no al escalarla: si cambia el tamaño de la zona, rehacerlo. *(2026-12-07)* Cada pared del recorrido de `Nivel_7` lleva de hijo un gizmo de wall jump normal por cara (`gizmo_wj_normal_<pared>_a` / `_b`, en `Gizmos_Alcance`): origen 2 m antes del final de la pared a media altura, +X hacia donde sigue el recorrido, compensado para no heredar la escala de la pared. El gizmo es verde (salida a 45° y celda recta; sin los arcos de 11/16 m, que Tutupa saco porque estorbaban) y lleva de hijos `_arriba` (azul, celda de subida) y `_abajo` (rojo, celda de bajada): al seleccionarlo con hijos se mueven juntos; la plantilla `gizmo_wall_jump_normal_casillas` esta armada igual. Las areas de la mano hold (troncos de piramide con los defaults de `helping_hand_hold.gd`: inicio hacia −X, final hacia +X, 15 m de largo, ancho 1.5 → 10 m, grosor 3 → 10 m) son aristas sueltas de la propia malla `Forma_ManoHold`, asi que toda mano copiada las trae; si una mano lleva `start_*`/`end_*` como Custom Property, sus areas reales difieren del dibujo. Paredes y pisos de `Nivel_7` estan listos para pintar el splat en una sola imagen (`nivel_7_splat.png`, atlas de UV a densidad pareja): el metodo vive en [[Superficies Splat]]. *(2026-12-10)* |

## Relacionado

- [[Cesped Terrain3D]] — cobertura procedural de `nivel_6`, con paleta compartida entre suelo y pasto.
- [[Blender Pipeline]]
- [[Brazo]]
- [[Helping Hand]]
- [[Plataformas]]
- [[Afiliacion de Mundo]]
- [[Areas]]

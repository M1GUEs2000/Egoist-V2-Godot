---
title: World Switch
tags:
  - egoist
  - gameplay
  - sistema
status: active
system_status: E2
hito: H1
---

# World Switch

Mecanica central de los dos mundos.

## Decision V2

Switch por triggers ganados, no dodge gratis.

## V3: el switch como riesgo, no como espectaculo

> [!important] Ya no es "cambiar seguido" en combate
> El switch de mundo dejo de ser un efecto que se dispara varias veces por pelea. La pregunta que
> responde ahora es otra: **"¿que hago para no caer al mundo muerto en combate, y si caigo, como
> salgo?"** Reemplaza el Go/no-go viejo de [[Combate]] (ver esa nota). *(2026-08-20, decision de
> diseno, sin implementar)*

El mundo muerto es mas dificil (mas enemigos, menos curas, enemigos mas fuertes — numeros y sistema
todavia sin definir) pero no deja al jugador varado: gana **meter mas rapido** ahi, asi tiene mas
recursos justo cuando mas los necesita. El mundo vivo sigue dando progreso real; el muerto da mejor
progreso. No es todo o nada.

### Dos formas de entrar, dos reglas de salida

| Entrada | Como pasa | Salida |
|---|---|---|
| **Forzada** | El nivel/la historia te mete (ej. un golpe enemigo con `world_switch_on_player_hit`, un tramo scripteado) | **Garantizada por diseno**: el nivel deja una [[Grieta]] a mano, alcanzable, no depende de encontrar nada al azar |
| **Voluntaria** | El jugador se arriesga por mejor recompensa | **Hay que buscarla**: explorar o cazar a un enemigo con la habilidad de grieta (ver [[Grieta]] > Quien la deja hoy). Sin garantia — es el costo del riesgo elegido |

La logica: si el jugador no eligio entrar, el juego le debe una salida clara. Si eligio entrar, se
gana la salida.

> [!warning] El rift enemy pasa de gimmick a pieza central
> `RiftSpawner`/`rift_enemy.tscn` ([[Grieta]]) estaba pensado como un detalle puntual: el reloj
> arranca al primer golpe y a los 3s (default) se va dejando la grieta. Si ahora es la valvula de
> escape voluntaria de TODO el loop de riesgo del mundo muerto, necesita mas peso de diseno del que
> tiene hoy: presencia mas clara, quiza mas tiempo, y decidir si es SIEMPRE el mismo enemigo o
> cualquier enemigo del mundo muerto puede traer la habilidad. Pendiente de rediseñar con ese peso
> en mente, no solo de tunear.

### El golpe que te manda al muerto necesita su propio feedback

Un switch forzado en combate no puede usar la misma coreografia fluida del switch voluntario (el
barrido/`WorldScan` que ya existe, ver mas abajo). Pide un beat mas duro — hitstop breve, quiza
flash — antes de que arranque el barrido, para que se lea como un golpe de mala noticia y no como
una transicion ambiental. Es un pendiente de diseno propio, separado del burn visual existente.
*(2026-08-20, sin implementar)*

### Las sombras ya no son solo ambiente

Ver [[Afiliacion de Mundo]] > Eco del otro mundo: la vaguedad deliberada del eco (humo + contorno,
"nunca silueta exacta") queda en revision para este proposito. Si el jugador tiene que decidir si le
conviene cruzar viendo lo que hay del otro lado, el eco tiene que ser lo bastante legible para
leerlo, no solo para sentir presencia. *(2026-08-20)*

### Progresion

Vida, barras de meter, habilidades, brazos nuevos y armas nuevas se inclinan hacia el mundo muerto
pero no son exclusivos de el — quedarse en el vivo sigue dando progreso real. Detalle en
[[Exploracion]].

## Modulos

- `WorldManager`
- `WorldMembership`
- `WorldSwitchTrigger` (modulo componible ON_HIT/ON_DEATH; lo usa `world_switch_enemy.tscn`. El switch de los bloques no pasa por el: corre inline en `TraversalBlock.enable_world_switch`)
- `ActionWorldSwitchModifier`
- `WorldRift` + `RiftSpawner` (ver [[Grieta]])
- `WorldScan` + `WorldScanTuning`
- `GridMapWorldBurn` (afiliacion de los tiles de un `GridMap`, ver abajo)
- `terrain_world_burn.gdshaderinc` (filo del fuego sobre el terreno de Terrain3D, ver abajo)
- `WorldBurnPaint` (helper estatico que viste las meshes de una pieza simple con `world_burn`; lo
  comparten `MovingPlatform`, `FallingPlatform` y `SpikeWall` para elegir mundo y quemarse con el
  switch, ver [[Plataformas Moviles]] y [[Plataformas Caedizas]])

## Triggers

- `TraversalBlock` con world switch OnHit: brilla con el color del mundo destino. Lo activa un golpe de arma o cualquier dash que atraviese su volumen; implementacion inline en `traversal_block.gd`, no usa `WorldSwitchTrigger`.
- Enemigo OnDeath: `world_switch_enemy.tscn` voltea el mundo al morir y late con el color del mundo destino (ver [[Afiliacion de Mundo]]). Es el switch que se gana peleando.
- Proyectil enemigo OnHit al jugador: `Projectile.world_switch_on_player_hit` (export, default `false`). Si un proyectil con el flag activo pega al `Player` (no a otro enemigo ni al mundo), llama `WorldManager.switch_world(global_position)` ademas del dano normal. Vive en el proyectil, no en `WorldSwitchTrigger`: es un flag por `projectile_scene`, asi que cada enemigo ranged decide con que variante dispara (ver [[Ataques Enemigos]]).
- [[Grieta]]: una puerta temporal que alguien dejo abierta. Cruzarla voltea el mundo; es de un solo uso y se cierra sola si nadie llega a tiempo. Es el switch que se gana **llegando**, no peleando. La abre cualquier sistema via `WorldRift.spawn()`; hoy la deja el enemigo del `RiftSpawner` al irse (ver [[Afiliacion de Mundo]]).
- Maldicion amarilla: golpear un `TraversalBlock` con `enable_action_curse` entrega la maldicion al instante; su proxima accion cambia de mundo. El bloque no necesita romperse.
- Boton/HUD o especiales futuros.

## Scan de cambio de mundo *(2026-07-12, pendiente de probar)*

El switch no es instantaneo en el espacio: sale una **onda** desde el trigger que lo disparo y el
mundo destino aparece **barrido por el frente**, no todo junto.

- **Origen**: el trigger pasa su posicion global a `WorldManager.switch_world(origin)` (el bloque
  golpeado, el enemigo que murio). Sin origen la onda nace en el jugador; sin jugador no hay onda y
  el switch cae de golpe.
- **Gameplay**: cada `WorldMembership` se voltea cuando la onda lo alcanza. El retardo es
  `distancia / speed`, clampeado a `max_radius` para que ninguna esquina lejana tarde una eternidad
  en existir (`WorldManager.scan_delay_for`). Si el mundo vuelve a cambiar mientras una membresia
  espera, esa espera se descarta (token `switch_count`).
- **Visual**: el **unico** efecto es el filo encendido que `visual/world_burn.gdshader` quema sobre
  la propia geometria al paso del frente (el "burn", ver arriba). El color es siempre el del **mundo
  destino** (`World.world_emission`), segun [[Colores de mundo]].
- **Tuneables**: `data/world_scan_tuning.tres` — solo `speed` y `max_radius`, los dos numeros que
  comparten el gameplay y el barrido. `speed = 0` apaga la onda. La FORMA del filo (`burn_edge`,
  `burn_erosion`, `burn_heat`) se tunea en el material de cada pieza, no ahi.

> [!important] `WorldScan` no dibuja nada: es el driver del burn
> El nodo (`visual/world_scan.gd`) solo publica los globals que lee `world_burn.gdshader`:
> `burn_origin`, `burn_radius`, `burn_world` y `burn_color`. **Sin el nodo en la escena no hay
> barrido** — los globals quedan en su default (radio en reposo) y todo se dibuja por afiliacion, de
> golpe. El nombre "Scan" es historico; se conserva para no tocar las seis escenas que lo instancian.

> [!note] La cascara wireframe se saco *(2026-08-12)*
> Habia una segunda capa visual: una esfera aditiva de trama de poligonos con filo fresnel
> (`visual/world_scan.gdshader`) mas una `OmniLight3D` que viajaba con el frente. Se eliminaron las
> dos —shader borrado, y con ellas los knobs `fade_out`, `energy`, `alpha`, `rim_power`, `grid_*`,
> `light_energy` y `light_range_scale` del tuning— para que el switch tenga **una** sola lectura: el
> fuego sobre la geometria. Dos efectos simultaneos desde el mismo origen competian entre si y la
> burbuja tapaba justo el filo que hay que mirar. Git lo recuerda si hace falta volver.

## El terreno de Terrain3D: por ahora, solo el filo

El terreno **se quema** al paso del frente: `visual/terrain_world_burn.gdshaderinc` pinta la banda
encendida donde el fuego esta cruzando. Nada mas — el terreno todavia **no cambia de textura** ni de
colision al switchear.

Lo del cambio de textura (`_living` / `_dead` por sufijo en el asset dock, como la MeshLibrary del
GridMap) esta disenado pero **no implementado**: se saco para dejar primero el filo funcionando y
aprobado jugando. Ver [[#Pendiente del terreno]].

No usa `WorldMembership` ni `GridMapWorldBurn` por la misma razon que el GridMap no usaba el
primero, un paso mas lejos: un `Terrain3D` no tiene hijos `MeshInstance3D`, ni celdas, ni un shader
propio del proyecto — su malla, su colision y su texturizado son internos al addon y se dibujan con
un shader **generado en C++**. La unica puerta es el shader override del `Terrain3DMaterial`.

El filo sale del MISMO frente que el resto: el `.gdshaderinc` lee los globals que publica
`WorldScan` (`burn_origin`, `burn_radius`, `burn_color`), los mismos que consume
`world_burn.gdshader` para las paredes y el GridMap. No hay un segundo reloj que pueda desfasarse.

> [!important] El ruido de erosion es el MISMO que el de las piezas sueltas
> `tburn_noise` es funcion por funcion el `burn_noise` de `world_burn.gdshader`, con las mismas
> constantes y sampleado igual en el plano XZ global. Es lo que hace que el borde de fuego del
> terreno y el de una pared encima se rompan con las mismas lenguetas en vez de leerse como dos
> ondas distintas. **Si se toca uno hay que tocar el otro.**

### Como se enchufa (dos pasos a mano en el editor)

1. En el `Terrain3DMaterial`, activar **`shader_override_enabled`**. Terrain3D vuelca su shader
   actual a un `Shader` editable, respetando la config del material.
2. Sobre ese shader, dos lineas:
   ```glsl
   // debajo del render_mode del principio
   #include "res://visual/terrain_world_burn.gdshaderinc"

   // al final de fragment(), despues del ALBEDO = ...
   EMISSION += terrain_burn_edge(v_vertex);
   ```

`v_vertex` es la posicion global del fragmento, el mismo dato contra el que mide
`world_burn.gdshader`.

Los cuatro knobs (`burn_edge`, `burn_erosion`, `burn_erosion_scale`, `burn_heat`) quedan en el
inspector del material, con los mismos defaults que `GridMapWorldBurn`: el filo del terreno y el de
una pared al lado tienen que leerse igual.

> [!warning] El shader override queda CONGELADO
> Desde que se activa, el shader del terreno deja de recibir las mejoras del addon: es una copia. No
> hay otra via — se genera en C++ y no expone puntos de extension. Por eso la logica NO se pega
> dentro del override: vive en el `.gdshaderinc`, y el override lleva **dos lineas**. Rehacerlo tras
> actualizar Terrain3D es volver a pegar esas dos.

> [!warning] Este proyecto NO se verifica headless
> Terrain3D **crashea** (signal 11) corriendo `--headless`: no tiene GPU y su GDExtension segfaultea
> al cargar las regiones. Pasa con la escena sin tocar, asi que un crash headless no dice nada sobre
> el estado del proyecto. Se verifica con el MCP godot-ai. Y no correr headless contra el proyecto
> mientras el editor lo tiene abierto: compiten por `.godot/` y pueden dejar al editor sin abrir
> (se recupera moviendo `.godot/editor/` y `.godot/shader_cache/`, sin tocar `.godot/imported/`).

### El filo: verificado

Verificado en juego con el MCP en `lvl1-003` *(2026-08-12)*: congelando `burn_radius` en 8 m sobre
la posicion del jugador, el anillo sale nitido sobre el terreno — nucleo blanco, borde erosionado en
lenguetas, en el color del mundo destino. Falta que Tutupa apruebe el feel en un switch real
(velocidad y grosor a la escala del juego).

### El cambio de textura: intentado y NO funciona todavia

El plan era remapear el texture id en `accumulate_material()` del override (`int id = texture_id[0]`
y `[1]`), sin tocar el control map. **No alcanza con eso** — el intento del 2026-08-12 dejo el
terreno **blanco**. Los tres hallazgos, para no re-diagnosticarlos:

> [!warning] 1. Terrain3D REINDEXA los ids del asset dock
> Los slots pasaron de `living=1 / dead=2` a `dead=0 / living=1` solos, al quedar un slot vacio en
> el medio. **Ningun codigo puede asumir ids fijos**: hay que leerlos del dock por nombre (que es
> por lo que el par se arma por sufijo `_living`/`_dead` y no por id).

> [!warning] 2. `Terrain3DMaterial` no registra los uniforms nuevos del override
> Un uniform agregado al override **no aparece** en su `_shader_parameters`, y
> `set_shader_param()` / `get_shader_param()` devuelven `null` para el. Reasignar el shader o
> apagar y prender `shader_override_enabled` no lo arregla: el addon fija su lista de uniforms y no
> la refresca. Lo unico que llega al shader es el **valor default declarado en el codigo**. O sea:
> nada configurable desde el inspector del material. La via para pasarle datos es un
> **global uniform** de `project.godot`, como los `burn_*` que ya usa el filo.

> [!warning] 3. Cambiar el id adentro de `accumulate_material()` rompe el sampleo
> El terreno sale blanco. Los `texture_weight` y la condicion del segundo bloque
> (`texture_id[1] != texture_id[0]`) se calculan **afuera** de la funcion con los ids ORIGINALES,
> asi que cambiar el id adentro deja los pesos apuntando a otra cosa y `total_weight` puede quedar
> en 0 — y la normalizacion `1.0 / total_weight` se va a infinito. El proximo intento tiene que
> remapear **antes**, donde se decodifican los ids del control map, para que pesos y condiciones se
> calculen ya con los ids nuevos.

Prerequisito ya hecho: los dos slots estan en `lvl1-003` apuntando a
`assets/textures/terrain/ground_05_256/`. Pendiente aparte: sus `normal_texture` estan vacios, les
falta `ground_05_normal_rough_256.png` (RGB normal + A roughness).

## GridMaps: la afiliacion es del TILE, no del nodo

`GridMapWorldBurn` (`world/grid_map_world_burn.gd`), nodo hijo de un `GridMap`, es lo que hace que
un nivel construido con tiles participe del switch. No usa `WorldMembership`: ese modulo trabaja
sobre los hijos del dueño (`MeshInstance3D` para la cascara, `CollisionShape3D` para la colision) y
voltea el objeto entero de una vez. Un `GridMap` no tiene ninguno de los dos — su malla y su
colision son internas — y un piso de 120 m aparecerian de golpe en vez de barrerse.

> [!important] La regla es el sufijo del nombre del item en la MeshLibrary
> | Nombre del item | Afiliacion |
> |---|---|
> | `..._living` | solo solido/visible en el mundo vivo |
> | `..._dead` | solo en el mundo muerto |
> | sin sufijo | **ambos: nunca se quema, nunca cambia** |
>
> No hay flag por celda ni por nodo. El item id que guarda cada celda ya es metadata por celda, asi
> que **un mismo `GridMap` puede tener zonas vivas, muertas y neutras** segun con que tile se pinto
> cada una. Sin sufijo reconocido queda en "ambos", que es el default seguro: un tile mal nombrado
> se ve siempre en vez de desaparecer sin explicacion.

> [!warning] El nombre del item lo da el `MeshInstance3D`, no el `Node3D`
> En la escena fuente (`world/Mesh Libraries/prototipado.tscn`) cada item es
> `Node3D` → `MeshInstance3D` → `StaticBody3D` → `CollisionShape3D`. Al exportar
> (Scene > Export As > MeshLibrary) el nombre del item sale del **`MeshInstance3D`**. Renombrar solo
> el `Node3D` contenedor no cambia nada: la variante exporta con el nombre del base, sin sufijo — o
> sea afiliacion "ambos" — y encima pisa al item del nodo base. Los dos nodos van con el **mismo
> nombre**. `tools/fix_proto_variant_names.gd` lo verifica y corrige.

Consecuencia de diseño: **un tile sin variante no puede cambiar de mundo**. Para que una zona
participe del switch hay que pintarla con un item que lleve sufijo, y ese item tiene que existir en
la MeshLibrary. `tools/add_world_variants.gd` duplica un item base en sus dos variantes (idempotente,
la lista de items va en su `TARGETS`).

> [!warning] Cada variante necesita su propio mesh
> `GridMapWorldBurn` escribe el uniform `affiliation` sobre el material del `ArrayMesh` **de la
> MeshLibrary**. Dos items que compartan la misma instancia de mesh se pisan entre si, y la variante
> `_living` termina con la afiliacion de la `_dead`. Al crear una variante se duplica el mesh
> (`duplicate(true)`), ademas de copiar shapes, transform y navmesh del item base.

- **Colision**: un `GridMap` no puede apagar colision por zona (`collision_layer` es todo-o-nada), asi
  que las celdas se sacan y reponen con `set_cell_item()` al paso del frente. El mapa original se
  guarda al arrancar y hace de fuente de verdad. `sweep_collision` lo apaga (queda solo el efecto
  visual) y `collision_timing` elige en que momento del cruce del fuego cae la celda que se va: `-1`
  apenas la toca, `0` en la mitad (default), `+1` cuando ya paso. Las celdas que **llegan** se
  reponen siempre al cruzar el centro del filo, o habria piso solido invisible.
- **Presupuesto por frame**: `set_cell_item()` no borra una celda — ensucia su octante, y Godot lo
  reconstruye ENTERO al final del frame, shapes de fisica incluidos. Como el clamp de `max_radius`
  hace que todo lo que queda fuera del alcance de la onda comparta el mismo eta, sin tope caeria
  junto en un solo frame. `max_cells_per_frame` (default 200) limita cuantas se aplican por frame y
  el resto sigue en el siguiente; `0` saca el tope. Por encima de unas ~120 celdas/frame el barrido
  visible no se toca: solo se reparte la cola que ya quedo fuera del frente, donde no hay nada que
  mirar.
- **Eco del otro mundo**: `ghost_enabled` arma un `GridMap` secundario sin shapes ni navegacion con
  las celdas inactivas, dibujadas como contorno fantasmal; `ghost_smoke_enabled` les suma el **mismo**
  humo que los cuerpos fuera de mundo (ver [[Afiliacion de Mundo]]), tuneado desde el mismo
  `data/other_world_smoke_tuning.tres`. En el `GridMap` vertical solo humea la celda mas baja de cada
  columna, o la pared entera se lee como cortina.
- **Color prototipo**: con `paint_prototype_texture`, cada tile se pinta **en runtime** de color plano
  segun su afiliacion, tomado de `data/world_colors_tuning.tres` (`living`, `dead`, `prototype_both`),
  la misma fuente que las piezas sueltas (ver [[Colores de mundo]]).

> [!important] En el editor no corre nada de esto
> `GridMapWorldBurn` no es `@tool`: en el editor no hay barrido, ni color por afiliacion, ni celdas
> que aparezcan y desaparezcan. Lo unico que se ve al pintar es la **textura del material del item**.

**Las texturas del editor son a proposito distintas de los colores del juego.** Al pintar, cada item
lleva su material de prototipo (`world/Mesh Libraries/`): `mat_proto_living.tres` naranja,
`mat_proto_dead.tres` morado, `mat_proto_both.tres` gris — texturas Kenney, la unica señal de que
tile se esta poniendo en la grilla. En runtime esas texturas no se usan: manda el color plano de
`world_colors_tuning.tres`. Que el naranja del editor salga turquesa jugando **no es un error, es el
tuning** (naranja/morado son la convencion vieja, ver [[Colores de mundo]]). Lo que si es error es que el material no coincida con el sufijo del nombre: ahi las tres
variantes se ven iguales al pintar aunque en runtime funcionen bien.

Los tiempos salen de `WorldManager.scan_delay_for()`, el mismo que usa el shader, asi que colision y
fuego van juntos. Tres matices: la celda mide 2 m, asi que la frontera de colision es escalonada
mientras la visual es por pixel; el ruido de erosion mueve el filo del fuego unos metros, pero la
colision sigue la esfera perfecta; y cada celda se agenda en un **slot** de 1/60 s, que es la
granularidad mas fina que el barrido puede llegar a mostrar.

### Agregar un tile que cambie de mundo

1. En `world/Mesh Libraries/prototipado.tscn`, duplicar el `Node3D` del item base. **`Node3D` y
   `MeshInstance3D` van con el mismo nombre**, terminado en `_living` o `_dead`.
2. Poner el `mat_proto_*` que corresponde en `surface_material_override/0` del `MeshInstance3D`.
3. `Scene > Export As > MeshLibrary`, sobre el `.meshlib` que use el `GridMap` del nivel.
4. Pintar las celdas con el item nuevo y guardar la escena del nivel.
5. `--headless --script res://tools/check_world_tiles.gd` — dice cuantas celdas de cada `GridMap`
   cambian de mundo y cuantas quedaron neutras. Si el numero no subio, el tile no llego.

Un `GridMap` puede estar apuntando a un `.meshlib` distinto del que se acaba de exportar: el nivel
guarda la referencia por nodo, no por proyecto. Es lo primero a mirar cuando el paso 5 da cero.

## Relacionado

- [[Traversal]]
- [[Colores de mundo]]
- [[Afiliacion de Mundo]]
- [[Decisiones Congeladas]]

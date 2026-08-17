---
title: Bloques
tags:
  - egoist
  - gameplay
  - sistema
status: active
system_status: E2
hito: H1
---

# Bloques

Objetos golpeables de traversal.

| Bloque | Script | Funcion |
|---|---|---|
| Traversal block | `TraversalBlock` | Bloque componible: launch/bump, dash, meter, maldicion y/o world switch por exports. |
| Breakable wall | `BreakOnDeath` + `Health` | Desaparece al romperse. |
| Spike wall | `SpikeWall` | Stun PUSH + rebote, restaura doble salto y airdash. Existe en los dos mundos. |
| Sprint boost | item GridMap `sprint_boost` + `PlayerSprint` | Da sprint pleno gratuito durante 1 s al tocarlo caminando o en wall slide; no se activa en aire libre. |

## Sprint boost

Celda cubica de 2 m, color celeste de meter (`World.COLOR_TRAVERSAL_METER`), disponible en
`prototipadoV5.meshlib`, `prototipadov2.meshlib` y en la libreria chica
`sprint_boost.meshlib`. `PlayerSprint` la reconoce por el nombre del item en la colision real del
`GridMap`, por lo que la misma pieza funciona horizontal o rotada como muro sin `Area3D` por celda.

El nivel actual contiene `SprintBoostTest`, un GridMap de una celda cerca del spawn para probarlo.
Duracion en `PlayerTuning.sprint_block_boost_duration` (1 s). Ver [[Sprint#Bloque sprint boost]].

## Traversal block

`world/blocks/traversal_block.tscn` reemplaza los prefabs separados de Tomato, Purple dash, Action curse y World switch. Cada instancia activa caracteristicas con exports; puede tener una o varias a la vez.

### Cuerpo

El cuerpo ya no es una capsula: es un **rombo de lados concavos** modelado en Blender (`assets/models/blocks/traversal_block.blend`, exportado a `.glb`) y partido en **tres piezas**, que entran a la escena como el nodo `Body`:

| Pieza | Que es |
|---|---|
| `Core` | El nucleo, el tercio central. Es lo UNICO que prende. |
| `TipTop` / `TipBottom` | Las dos puntas, separadas del nucleo por un hueco. Siempre oscuras. |

- La figura mide lo mismo de alto que la capsula vieja (3.166) y se apoya en Y=0, asi que las instancias ya escaladas 2x-5x no cambian de tamano.
- Esta girada 45 a proposito: una **cara plana** mira a -Z local (el rumbo del dash, donde sale la flecha) y, como la camara isometrica esta a 45, el jugador la ve por su **diagonal ancha**.
- Los gajos de color por feature envuelven **solo el nucleo** — antes cubrian el cuerpo entero. `_read_core_shape` mide el `Core` real y de ahi salen el glow, la omni, el estallido al golpe y el nacimiento de las cintas; el derrame hacia abajo nace del fondo de la figura completa para no salir desde adentro de la punta.
- La forma del gajo replica la del modelo (superelipse concava en la vertical, seccion de 4 caras en la horizontal). Las constantes `CORE_*` del script son el contrato con el `.blend`: si cambia el exponente, los lados o el giro alla, cambian aca. El tamano no — ese se deriva del AABB, asi que reescalar el modelo no pide tocar codigo.

| Caracteristica | Efecto | Color |
|---|---|---|
| Launch / bump | Suma momentum horizontal, aplica bump vertical, restaura doble salto y airdash. | Rojo |
| Dash | Fuerza dash hacia la cara **-Z local del bloque** (fija, no depende de por donde llega el jugador; rotar el `TraversalBlock` en el editor cambia el rumbo, incluida la inclinacion vertical). Una flecha cono+vara semitransparente en esa cara muestra el rumbo; el script es `@tool`, asi que la flecha se **previsualiza en el viewport del editor** y aparece/desaparece al togglear `enable_dash` (solo el bloque verde la dibuja). Al terminar naturalmente, aplica un bop corto: momentum hacia adelante en la proyeccion horizontal de la flecha (`dash_bop_forward_speed`) y empuje hacia arriba (`dash_vertical_bop_speed`); ambos son exports por instancia y `0` los desactiva. Si el dash se cancela, no hay bop. Cuando ese bop empuja al player (al terminar el dash) sale un **estallido verde** en el player, tuneado en `PlayerTuning` (`dash_bop_burst_*`). El dash **daña al atravesar** enemigos (`dash_deals_damage`, prende el `DashHitbox` del player). | Verde |
| Meter | Suma barras de meter al jugador. | Celeste |
| Maldicion | Al golpearlo, el jugador adquiere la maldicion: su proxima accion cambia de mundo. No requiere romperlo. | Amarillo |
| World switch | Cambia de mundo al golpearlo. | Color del mundo destino |

- El cuerpo del bloque se divide en partes iguales segun la cantidad de caracteristicas: mitades, tercios o cuartos. Cada parte prende entera, no solo una franja. `world switch` no tiene color fijo; visto desde vivo muestra morado porque manda al muerto, visto desde muerto muestra naranja porque manda al vivo.
- El bloque **prende por proximidad al jugador** dentro de `proximity_radius`, en dos capas. Los valores viven en `traversal_block_tuning.tres`, no en la nota:
  - **Emision**: la superficie brilla, de `glow_min_energy` lejos a `glow_max_energy` encima. El albedo va apagado a proposito; si llevara el color pleno, el sol lo iluminaria siempre y el encendido no se leeria.
  - **Luz real** (`OmniLight3D`, una por bloque, sin sombras): ilumina el entorno. Color = promedio de las features del bloque; energia de 0 lejos a `light_energy_max` encima, con alcance `light_range`. Poner `light_energy_max = 0` deja solo la emision de superficie.
- Los colores viven en `World`, no en la escena. Ver [[Colores de mundo]]: las features usan colores propios y nunca reusan un color de mundo.
- `hits_to_break = 0` significa indestructible. Valores mayores usan `Health` + `BreakOnDeath` para romperse tras esa cantidad de golpes.
- **Cooldown de activacion** (`hit_cooldown`, default 0.3s, grupo *Caracteristicas*): un golpe durante el cooldown no dispara nada, sin importar que feature tenga el bloque (launch, dash, meter, maldicion o world switch). Es un solo cooldown por bloque, universal a todas sus features — ya no hay un cooldown separado solo para el dash. Mientras dura, la emision de superficie, la luz real y las particulas de derrame se apagan del todo (`_set_glow_off`) como aviso visual de que todavia no responde.
- El launch ahora alimenta el modelo de [[Momentum y Bump]]: encadenar bloques compone exceso hasta `momentum_max_speed`, y el exceso se drena por superficie en vez de morir de golpe al aterrizar.
- **Entrada por dash:** el volumen de `dodge`, airdash y `force_dash` activa el `TraversalBlock` que atraviesa igual que un golpe de arma. Comparte el mismo `hit_cooldown` universal; durante ese cooldown ni el golpe ni otro dash reactivan sus features.
- Un bloque con `enable_dash` tambien se puede activar sin golpearlo: [[brazo-traversal|Brazo Traversal]] lo marca a distancia y teletransporta al jugador encima (`TraversalBlock.activate()`, mismo efecto que un golpe).
- **VFX al golpe**: cada impacto (`_on_hit`, incluido el dash) muestra un tajo de Espada y el aro de `vfx_sweetspot_activate`, recoloreados segun el bloque. Reemplazan el estallido viejo de motas; sus escalas viven en `traversal_block_tuning.tres`, grupo *VFX de impacto*. Ambos sobreviven aunque el golpe rompa el bloque (se cuelgan del padre).

## Spike wall

Pared de pinchos reusable (`world/blocks/spike_wall.tscn`). **Una sola escena para los dos mundos**: el export raiz `world` decide en cual existe y de que color se pinta. En `test_scene` hay `DeadSpikeWall` 1-3 (moradas) y `LivingSpikeWall` (naranja). *(pendiente de probar)*

- Root `StaticBody3D` con colision fisica contra el jugador y un `WorldMembership` hijo. `SpikeWall._ready` escribe `world` en `membership.affiliation` y llama `membership.refresh()` — el `_ready` del modulo hijo ya corrio con la afiliacion vieja. Si el mundo actual no coincide, apaga visual, colision y trigger.
- El color NO vive en el `.tscn`: `_paint_world_colors()` genera los materiales de rayas y pinchos desde `World.world_color(world)` (ver [[Colores de mundo]]). Los materiales del `.tscn` son solo preview de editor. Cuerpo siempre negro; pinchos traseros al 40% de brillo.
- Un `Area3D` (`Trigger`) detecta player y enemigos. Al tocarla: calcula la normal perpendicular hacia afuera, aplica **daÃ±o + stun PUSH + empuje**; el stun es rojo para distinguir el hazard del stun amarillo de combate. El player conserva doble salto y airdash tras el rebote; el enemigo recibe el mismo impacto y arco de push. El stun respeta el threshold efectivo del receptor (ver [[Combate]]).
- Cooldown `hit_cooldown` para evitar multiples rebotes por frame.
- Exports: `world`, `stun_duration`, `stun_poise_damage`, `push_horizontal_speed`, `push_vertical_speed`, `hit_cooldown`.
- Como el `Trigger` es un nodo hijo separado, la spike wall lo apaga manualmente escuchando `WorldMembership.changed` (ver [[Afiliacion de Mundo]]).

## Pendiente

- Prefabs H1.
- Tuning de impulsos por zona.
- Probar la spike wall jugando.
- Probar jugando el cuerpo nuevo (rombo de tres piezas con solo el nucleo encendido): que el
  hueco entre punta y nucleo se lea a distancia de juego y que el bloque siga siendo obvio como
  golpeable. La `CollisionShape3D` de la Hurtbox sigue siendo una capsula y queda corta contra
  la punta de arriba: decidir si se estira o si golpear solo la panza es lo correcto.
- Probar jugando el nuevo rumbo fijo del dash verde (rotar el bloque en vez de que el jugador
  decida la direccion) y el tamaño/alpha de la flecha (E3→E2 hasta reprobarse).

Lo que todavia no existe (efecto del color negro, bloques dañinos) vive en [[ideas]].

## Relacionado

- [[Traversal]]
- [[Playa]]
- [[brazo-traversal|Brazo Traversal]]

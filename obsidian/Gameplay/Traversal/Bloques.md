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
| Spike wall | `SpikeWall` | Hazard de pinchos reutilizable: daño, stun PUSH y rebote; su mundo se elige por instancia. |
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
| World switch | Cambia de mundo al golpearlo. **Decidido, sin implementar (Tutupa, 2026-11-09):** cada golpe sortea dónde empezás en el mundo muerto entre 2 o 3 lugares; todos tienen su salida. | Color del mundo destino |

- El cuerpo del bloque se divide en partes iguales segun la cantidad de caracteristicas: mitades, tercios o cuartos. Cada parte prende entera, no solo una franja. `world switch` no tiene color fijo; visto desde vivo brilla verde neon porque manda al muerto, visto desde muerto brilla fucsia porque manda al vivo (ver [[Colores de mundo]]).
- El bloque **prende por proximidad al jugador** dentro de `proximity_radius`, en dos capas. Los valores viven en `traversal_block_tuning.tres`, no en la nota:
  - **Emision**: la superficie brilla, de `glow_min_energy` lejos a `glow_max_energy` encima. El albedo va apagado a proposito; si llevara el color pleno, el sol lo iluminaria siempre y el encendido no se leeria.
  - **Luz real** (`OmniLight3D`, una por bloque, sin sombras): ilumina el entorno. Color = promedio de las features del bloque; energia de 0 lejos a `light_energy_max` encima, con alcance `light_range`. Poner `light_energy_max = 0` deja solo la emision de superficie.
- Los colores viven en `World`, no en la escena. Ver [[Colores de mundo]]: las features usan colores propios y nunca reusan un color de mundo.
- `hits_to_break = 0` significa indestructible. Valores mayores usan `Health` + `BreakOnDeath` para romperse tras esa cantidad de golpes.
- **Cooldown de activacion** (`hit_cooldown`, default 0.3s, grupo *Caracteristicas*): un golpe durante el cooldown no dispara nada, sin importar que feature tenga el bloque (launch, dash, meter, maldicion o world switch). Es un solo cooldown por bloque, universal a todas sus features — ya no hay un cooldown separado solo para el dash. Mientras dura, la emision de superficie, la luz real y las particulas de derrame se apagan del todo (`_set_glow_off`) como aviso visual de que todavia no responde.
- El launch ahora alimenta el modelo de [[Momentum y Bump]]: encadenar bloques compone exceso hasta `momentum_max_speed`, y el exceso se drena por superficie en vez de morir de golpe al aterrizar.
- **El dash cancela el ataque:** si el bloque de dash se activa con cualquier ataque (tap, combo, cargado, secuencia), el dash le gana a todo: corta la secuencia entera, el recovery, el lunge, el float y la pose del golpe, y recien ahi larga el dash. Sale diferido al final del frame, porque las reacciones del arma al impacto (float aereo, Mover del golpe) corren despues de avisarle al bloque y lo pisarian (`TraversalBlock._dash_cancelling_attack`).
- **Entrada por dash:** el volumen de `dodge`, airdash y `force_dash` activa el `TraversalBlock` que atraviesa igual que un golpe de arma. Comparte el mismo `hit_cooldown` universal; durante ese cooldown ni el golpe ni otro dash reactivan sus features.
- **Te colgas de el con el Brazo**, como de un filo: cualquier bloque, de cualquier color, con el mismo lock-on y alcance que los filos. La cuerda te cuelga de su **cintura** (el anillo de su parte mas ancha, `ring_point`), subis, te agarras y haces shimmy alrededor dando la vuelta entera. **El brazo no lo activa**: se activa pegandole, tambien agarrado. Si el bloque te mueve (`moves_player`: launch o dash), el golpe primero te suelta del agarre y despues te empuja. Lo resuelve un hijo `ArmHandle` (`TraversalBlockArmHandle`) que el bloque crea al nacer, y el filo es un `BlockLedgeProbe`; ver [[brazo-interactuables#Bloques de traversal|Interactuables del Brazo]]. El viejo teletransporte del brazo al bloque verde ya no existe. *(2026-10-01, pendiente de probar jugando)*
- **Soft lock-on**: todo bloque es objetivo del soft igual que un enemigo (grupo `soft_lock_target`), mientras su Hurtbox pueda recibir golpes. Se apunta a su nucleo (`lock_on_aim_point`, respeta la escala de la instancia) y la dona tenue se para sobre la punta de arriba (`lock_on_top_position`). Asi el X cargado aereo de la [[Espada]] lo persigue igual que a un enemigo, y los golpes normales lo encaran. Ver [[Lock On]]. *(2026-10-01, pendiente de probar jugando)*
- **VFX al golpe**: cada impacto (`_on_hit`, incluido el dash) muestra un tajo de Espada y el aro de `vfx_sweetspot_activate`, recoloreados segun el bloque. Reemplazan el estallido viejo de motas; sus escalas viven en `traversal_block_tuning.tres`, grupo *VFX de impacto*. Ambos sobreviven aunque el golpe rompa el bloque (se cuelgan del padre).

## Spike wall

Hazard reusable implementado *(2026-08-25)*. Hay una escena base (`world/blocks/spike_wall.tscn`) y cuatro prefabs listos para colocar en `assets/models/walls/`:

| Escena | Modelo GLB | Tamaño |
|---|---|---|
| `pared_pinchos_10x10.tscn` | `pared_pinchos_10x10.glb` | 10 x 10 m |
| `pared_pinchos_20x10.tscn` | `pared_pinchos_20x10.glb` | 20 x 10 m |
| `pared_pinchos_20x20.tscn` | `pared_pinchos_20x20.glb` | 20 x 20 m |
| `pared_pinchos_20x35.tscn` | `pared_pinchos_20x35.glb` | 20 x 35 m |

- Cada prefab es un `StaticBody3D` con `SpikeWall`, instancia su GLB y conserva sus `StaticBody3D` y `CollisionShape3D` importados. El `Area3D` hijo `Trigger` detecta el contacto de player y enemigos.
- El export raíz `world` ofrece **Ambos**, **Vivo**, **Muerto** e **Intermitente**. Configura el `WorldMembership`, el trigger y todas las colisiones de la pared; fuera de su mundo no hacen daño ni bloquean.
- **Intermitente**: la pared alterna entre vivo y muerto sola, sin tocar el mundo de nadie, y cada vuelta se barre con su propia onda de world burn. Sus exports son `blink_start_world` (en qué mundo arranca), `blink_interval` (segundos en cada mundo, parejo en los dos lados) y `blink_burn_speed` (velocidad de esa onda, en m/s). El color de los pinchos sigue a la afiliación: naranja mientras está viva, morado mientras está muerta. Ver [[Afiliacion de Mundo]] > Onda local. *(2026-08-25, pendiente de probar jugando)*
- Al tocarla, calcula la normal perpendicular hacia afuera y aplica **daño + stun PUSH + empuje**. El stun es rojo; el player recupera doble salto y airdash tras el rebote, y un enemigo recibe el mismo daño con arco de push. `hit_cooldown` evita rebotes múltiples por frame. Los exports del hazard son `stun_duration`, `stun_poise_damage`, `damage`, velocidades de push, arco de enemigos y `hit_cooldown`.
- Las dos superficies del GLB usan `world_burn.gdshader`: el contorno rojo se mantiene rojo y los pinchos toman el color del mundo (ver [[Colores de mundo]]). El burn revela u oculta la geometría por píxel desde el contacto del frente hasta el borde opuesto, sea la onda global del switch o la propia de una pared intermitente; al quedar fuera de mundo, la silueta y el humo aparecen después de que el frente termina de cruzar la pared. Ver [[Afiliacion de Mundo]].

## Pendiente

- Prefabs H1.
- Tuning de impulsos por zona.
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

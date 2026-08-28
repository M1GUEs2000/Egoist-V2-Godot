---
title: Interactuables del Brazo
aliases:
  - brazo-interactuables
  - Interactuables del Brazo
tags:
  - egoist
  - gameplay
  - brazo
  - traversal
  - sistema
status: active
system_status: E2
hito: H2
---

# Interactuables del Brazo

Objetos del mundo que responden al tap del [[Brazo]]. No son [[Bloques|bloques de traversal]]: no se golpean, no se rompen y no viven en `world/blocks/`. Cada uno declara **su propia area** y adentro de ella el brazo lo marca y lo usa.

Todos son **fucsia** (`World.COLOR_ARM_INTERACT`), el color que en el juego significa "esto responde al brazo".

## El area manda

El area es la regla del OBJETO, no del brazo: cada instancia declara `interaction_radius` (metros, esfera alrededor de su origen) y el brazo lo alcanza desde cualquier lado dentro de ella. No hay filtro de cono de mira ni de linea de vision — un interruptor que pide 20 metros se usa desde 20 metros, mires donde mires.

**Alcanza con TOCARLA**: lo que se mide contra el area es la capsula de colision del jugador, no el punto de sus pies. Rozarla con un hombro ya habilita el tap; no hay que meterse entero adentro. Es lo que hace usable un objeto colgado alto — con el punto pelado, un radio de 4 m sobre la cabeza pedia pararse casi debajo. El glow usa la misma medida, asi que el brillo no promete antes ni despues de lo que responde.

Dos anillos del mismo radio dibujan el area en el viewport y en el juego: uno acostado sobre el piso (alcance horizontal) y otro parado (cuanto sube y cuanto baja). Se reconstruyen al mover el radio en el editor.

El objeto se enciende con la cercania del jugador dentro del area y se apaga del todo mientras corre su `interaction_cooldown`, mismo lenguaje visual que el [[Bloques|bloque de traversal]] en su `hit_cooldown`.

**Lo invisible no existe para el brazo**: un interactuable oculto no se marca ni se puede usar, por mucho que estes dentro de su area. Es lo que le permite a un dueño apagar un interactuable entero con solo esconderlo, sin sacarlo de la escena — asi lo usa la [[Plataformas Moviles|plataforma movil]] con el interruptor que trae pegado.

> [!warning] La esquina es la excepcion
> `ArmCurvePrism` **no usa el area redonda**: su alcance son sus cajas de entrada, y no dibuja anillos. Una esquina no se dobla desde cualquier lado — hay que llegar por uno de sus dos tramos, y una esfera no sabe expresar eso. En ese nodo `interaction_radius` queda solo como la distancia a la que el cuerpo se enciende. El cooldown funciona igual que en todos.

## Prioridad del tap

El brazo resuelve un solo target por frame, en este orden (ver `PlayerArm`):

1. **Enemigo** en el cono de combate.
2. **Interactuable** cuya area toca al jugador — el mas cercano; uno en cooldown no cuenta ni se marca.
3. **Bloque de dash verde** en el cono/rango de traversal (ver [[brazo-traversal|Brazo Traversal]]).

El marcador es el mismo punto morado (`ArmMarker`) de los otros dos usos. Al usarse, el objeto recibe el **zarpazo del brazo** (`ArmTuning.hit_vfx_scene`, el mismo del golpe a un enemigo): usar el brazo siempre se ve igual, pegue o no.

## El aviso de "desde ahora podes"

El glow del objeto sube con la cercania, y eso es un **gradiente**: dice que te estas acercando, no en que momento el objeto empieza a responder. El escalon lo marca un estallido que sale **una sola vez**, en el instante en que el brazo lo marca.

Es el **mismo estallido de aros de los [[Sweet Spots]]** (`visual/vfx_sweetspot_activate.tscn`), recoloreado entero con `VfxInjector.spawn_impact_recolored`, asi que no arrastra el amarillo de la ventana de carga. Sale de las **dos puntas del gesto** para que se lea de donde a donde va: **fucsia** sobre el objeto y **morado** en el hombro del jugador (el mismo hueso del que cuelga el aura permanente).

Lo dispara `PlayerArm`, **no** el `ArmInteractable`. El aviso es del BRAZO —dice "voy a ir ahi si apretas"—, asi que respeta la misma prioridad que el marcador morado: con un enemigo en el cono el tap no va al objeto, y un objeto anunciandose solo estaria mintiendo. De paso el interactuable no aprende nada y la escena se declara una sola vez, en el `ArmTuning`.

> [!important] Sale al ENTRAR, no mientras estas adentro
> El efecto es one-shot y el aviso permanente ya lo llevan el glow y el marcador. Dos reglas lo sostienen:
> - **El mismo objeto no se re-anuncia**: mientras siga siendo el marcado, no vuelve a salir por mucho que te quedes en su area. Se rearma cuando el marcado pasa a otro objeto o a ninguno.
> - **`ready_vfx_cooldown` (1 s)** corta el parpadeo del otro caso: varios objetos juntos y el marcado saltando de uno a otro mientras caminas. Un aviso que cae dentro del cooldown se pierde, no se encola.

| Knob (`ArmTuning`) | Default | Que es |
|---|---|---|
| `ready_vfx_scene` | `vfx_sweetspot_activate.tscn` | El estallido. Acepta cualquier escena con el contrato `VfxInjector`. |
| `ready_vfx_scale` | 1.2 | Tamaño sobre el objeto. |
| `ready_vfx_arm_scale` | 1.0 | Tamaño en el hombro. **0** = que solo se anuncie el objeto. |
| `ready_vfx_arm_color` | rosa del brazo | Color del estallido del hombro; el del objeto sale de `World.COLOR_ARM_INTERACT`. |
| `ready_vfx_brightness` | 1.6 | Brillo de los dos. |
| `ready_vfx_cooldown` | 1.0 | Segundos minimos entre dos avisos. |

> [!warning] Su piso de escala es alto
> La escena esta hecha de lineas finas: por debajo de ~1.0 los aros caen debajo del pixel y queda una mancha (ver [[VFX]] > VfxSweetSpotActivate). Para que se vea mas, se sube la escala — nunca se baja.

## Contrato

`ArmInteractable` (`world/interactables/arm_interactable.gd`) es la base: area, marcado, fucsia, cooldown y fogonazo. **Que hace la interaccion no lo decide el nodo**: emite `interacted(by)` y lo escucha quien tenga que abrirse o moverse. Los que sujetan al jugador extienden `interact()` y le hablan a `PlayerArmGrab`.

| Nodo | Que es | Rango tipico |
|---|---|---|
| `ArmInteractable` | Base generica. Sola en escena es el bloque de prueba: solo el fogonazo. | libre |
| `ArmGrabPoint` | Cilindro de pared del que te colgas quieto. | 1 m |
| `ArmSpinBar` | Tubo de puntas **negras**: vueltas de gimnasta. | 4 m |
| `ArmCurvePrism` | **Prisma**: esquina con trayectoria fija. | sus cajas de entrada, no el radio |

El primer consumidor real de `interacted` es la [[Plataformas Moviles|plataforma movil]]: con
`needs_activation` se queda quieta hasta que el Brazo usa su interruptor, que puede ser uno externo
del nivel o el que la plataforma trae pegado como hijo y viaja con ella.

Pendiente de especificar: el **interruptor** de 20 metros (abre puertas y mecanismos) es un consumidor de `interacted`, no un nodo nuevo. Y falta una quinta idea sin definir.

## Estar agarrado

`PlayerArmGrab` (`player/player_arm_grab.gd`, instanciado por codigo en `Player._ready` como Floater/Mover/Pusher) es el estado del jugador sujeto por un interactuable. Mientras dura es **autoridad total sobre el cuerpo**, igual que el Pusher: `Player._physics_process` corta antes de locomocion, gravedad, wall slide y [[Momentum y Bump|momentum]]. Mueve `global_position` a mano, sin `move_and_slide`, asi que **el recorrido tiene que estar libre** — igual que el de un Mover.

Tres formas con un solo motor:

- **Cuelgue** — pendiendo de un punto, que puede estar moviendose.
- **Orbita** — girando alrededor del eje de un tubo o un prisma. Con presupuesto de angulo infinito y arranque donde estas parado son las vueltas; con presupuesto y punto de entrada fijos es la esquina.
- **Cuerda** — viajando derecho hacia un prisma, enganchado desde un wall slide. Se convierte en orbita al saltar, o llega y corre la esquina de cerca (ver [[#La cuerda — agarrarse de lejos desde un wall slide]]).

Que las tres sean el mismo estado es lo que hace que la cuerda no tenga que bloquear nada a mano: en cuanto el agarre manda, la gravedad, el input y el wall slide ya estan suspendidos.

**Ninguna salida cuesta recursos aereos**: soltarse devuelve doble salto y airdash. Estar agarrado cuenta como tener apoyo.

| Objeto | Sale con | Que impulso da |
|---|---|---|
| `ArmGrabPoint` | Salto o dash | Salto: rebote de [[Wall Slide y Wall Jump|wall jump]] a potencia PLENA, **con el rumbo del stick** (`PlayerWallSlide.launch_from_support`); sin stick, hacia afuera del cilindro. |
| `ArmSpinBar` | Salto | Girando: la tangente como momentum horizontal mas el salto de piso completo (`Player.jump_from_support`). Ya colgado: solo el salto, sin momentum. |
| `ArmCurvePrism` | Sale solo | La tangente al terminar el codo, o sea su direccion de salida. |
| `ArmCurvePrism` con cuerda | Salto (arranca el arco) o llegando | Lo mismo: el salto no es una salida sino el comienzo del recorrido. |

**El dash esta prohibido girando** (spin, curva y cuerda): la pieza es dueña del recorrido hasta que termina, y el dodge se descarta entero. Desde el cuelgue si dashea. Un golpe (stun) te baja de cualquiera.

## Agarre de pared — `ArmGrabPoint`

Cilindro que sale de la pared. Te agarras de la **base** — la punta libre, marcada por el nodo hijo `GrabPoint`, que se mueve a ojo en el editor. Rango corto: hay que pasarle al lado. Sirve para cortar una caida o un [[Wall Slide y Wall Jump|wall slide]] y leer la ruta.

El cuelgue no vence solo salvo que `max_hang_duration` lo diga. La direccion del rebote de salida es la cara **-Z local** del nodo (la misma convencion que la flecha del bloque de dash y `Player.forward`): rotarlo en el editor rota el rebote. Se recalcula frame a frame, asi que si el cilindro gira, el rebote sale hacia donde apunta en ese momento.

| Knob | Default | Que es |
|---|---|---|
| `hang_offset` | (0, -1.1, 0) | donde descansa el cuerpo respecto del punto: el "cuelga de las manos". Su largo es la cuerda |
| `snap_duration` | 0.12 | viaje hasta quedar colgado (tiempo, no velocidad) |
| `max_hang_duration` | 0 | 0 = indefinido |

### El cuerpo pende, no queda clavado

El cuelgue sigue al **nodo** del que pendes, no a una posicion del mundo: un agarre montado sobre algo que se mueve —el interruptor de una [[Plataformas Moviles|plataforma movil]], por ejemplo— **te lleva con el**.

Y te lleva **colgando**. La cuerda es un pendulo con tres fuerzas sobre su direccion: tira de vuelta al reposo (`swing_stiffness`), se rezaga mientras el punto viaja (`swing_inertia`) y apaga las oscilaciones (`swing_damping`). El rezago es la parte que se ve — arrancas inclinado en contra del movimiento y te meces hasta acomodarte.

Ese rezago se mide contra la **velocidad** del punto, no contra su aceleracion. Un pendulo de verdad solo se inclina mientras acelera y vuelve a la vertical en pleno viaje, y eso deja de leerse apenas la plataforma agarra ritmo; medido asi la inclinacion se sostiene todo el trayecto, que es como se cuenta que te estan llevando. Es feel, no fisica.

Lo que se integra es la **direccion** de la cuerda, nunca la posicion: el cuerpo sale siempre de punto + direccion x largo, asi que la cuerda no se estira por rapido que acelere lo que te lleva. Con `swing_inertia` en 0 el cuelgue vuelve a ser rigido y seguis al punto sin doblarte.

| Knob | Default | Que es |
|---|---|---|
| `swing_stiffness` | 14.0 | cuanto tira la cuerda de vuelta al reposo: alto te endereza rapido |
| `swing_inertia` | 1.0 | cuanto te rezagas mientras el punto viaja; 0 = clavo rigido |
| `swing_damping` | 3.0 | cuanto se apagan las oscilaciones despues de cada arranque o frenada |

Y la camara encuadra el viaje: mientras el punto te lleva, el stick deja de mandar y el yaw se planta en diagonal contra el rumbo, para que veas hacia donde vas y cuanto te falta. Los knobs son el bloque `grab_travel_*` del `CameraTuning`; ver [[Camara]].

Esto vale solo para el **cuelgue**. La orbita gira contra un eje resuelto al engancharse, asi que un tubo o un prisma montado sobre algo que se mueve todavia deja al jugador atras.

*(aprobado jugando, 2026-08-24)*

## Los que se agarran del largo — `ArmSpinBar` y `ArmCurvePrism`

De estos dos te agarras del **largo**: el punto de sujecion es la proyeccion del jugador sobre el eje, clampeada a las puntas, asi que agarrarlo cerca de una punta o del medio no es lo mismo. El largo de la pieza es su **eje X local** (`bar_length` define hasta donde se puede agarrar, independiente del mesh) y giras a `orbit_radius` metros de el.

Las dos velocidades salen de **lo rapido que llegas**, interpolando entre `entry_speed_min` y `entry_speed_max`: llegar caminando da los minimos, llegar lanzado los maximos. La velocidad con la que sales despedido es `exit_speed_min`/`exit_speed_max`.

Se diferencian a ojo por la **forma**, que se lee de lejos: el de las vueltas es un tubo redondo de puntas negras, la esquina es un **prisma**.

### El tubo de puntas negras — vueltas

El giro **pierde intensidad**: arranca a la velocidad que le dio tu llegada (`spin_speed_min`/`spin_speed_max`, grados por segundo) y decae por vida media hasta apagarse. Ahi el jugador **queda colgado** del punto mas bajo del tubo, todavia agarrado.

- `min_spins` (2) son **vueltas garantizadas**: mientras queden, el giro no baja de `spin_speed_min`, asi que llegar lento igual rinde esas vueltas.
- `spin_slowdown_halflife` son los segundos en perder la mitad de la velocidad.
- Cumplido el minimo, por debajo de `settle_speed_degrees` el giro se apaga y pasa a cuelgue.

**Saltar a tiempo importa**: girando, el salto conserva la tangente como momentum horizontal; ya colgado, es el salto de piso completo y sin momentum. Dejar que se apague cuesta el impulso.

El **sentido** es el que ya traias; llegando quieto cae al default del tubo (`spin_reversed`). Sin animacion todavia.

### El prisma — esquina

No es un agarre libre: es un **codo con trayectoria fija**, para doblar de un tramo al siguiente. Sirve para esquinas concretas — de subir a avanzar recto, de avanzar a bajar — y no para cualquier lado.

**La curva es fija, pero empieza donde entras.** El prisma declara el recorrido y la salida, no desde donde arranca: enganchar tarde te hace el tramo que queda, no el codo entero desde el principio. Lo que nunca se negocia es **donde te suelta** — entres donde entres, la esquina termina en su salida. Tu llegada decide dos cosas: por cual de las dos puntas lo recorres, y cuanto del codo te queda por delante.

Solo hay viaje de entrada (`entry_snap_duration` largo) cuando enganchas **antes** del codo, porque ahi no hay tramo que continuar y el prisma te lleva a su punta. Enganchado sobre el arco, ese tiempo es apenas el ajuste al radio de la orbita.

Al enganchar, la camara se planta **casi detras de la direccion de salida**, abierta 70° hacia un lateral (`camera_side_offset_degrees` del prisma; `CameraRig.snap_behind` sigue siendo el mismo gesto que usan los [[Bloques|bloque de traversal]]). Como solo mueve el yaw, el rig viaja hacia ese encuadre mientras el codo te dobla: llegas al final ya mirando hacia donde te escupe. Un codo de 90 grados a `curve_speed_degrees` alto dura menos de dos decimas — descubrir la salida al terminarlo llega tarde para encadenar. Ver [[Camara]].

La orientacion se lee asi:

| Pieza | De donde sale |
|---|---|
| Plano de la curva | perpendicular al largo del prisma (su eje X local) |
| **Salida** | la cara **-Z local** del nodo |
| **Entrada** | esa direccion rotada `sweep_degrees` hacia atras — con los 90 de default, entras perpendicular a como salis |

`sweep_degrees` mueve la ENTRADA, nunca la salida. El ritmo es `curve_speed_degrees` (grados por segundo).

La esquina es de **doble mano**: se recorre en los dos sentidos, y las **cajas de entrada** son a la vez su alcance y el lado por el que entras. Son los `Area3D` `EntryBack` y `EntryFront` de la escena, que se mueven, se rotan y se escalan a mano en el editor. Estar parado en una es lo unico que habilita el tap; si estas en las dos, decide la punta mas cercana. Apagar `bidirectional` la vuelve de una sola mano y la caja de adelante deja de contar.

**Cada lado admite varias cajas**: todo `CollisionShape3D` colgado de esa `Area3D` cuenta y se pinta, asi que un tramo largo o en L se cubre con dos o tres cajas en vez de estirar una sola. Las que trae la escena son dos por lado.

Cada caja se pinta, **solo en el viewport del editor**, del **mismo color que la flecha de su propia punta** (`entry_color_back` / `entry_color_front`): parado en la caja verde entras por la punta verde y salis por la flecha del otro color. Es la forma de armar la esquina sin confundir los lados.

El preview dibuja la **trayectoria exacta**: el arco del codo en blanco y, en cada punta, su tramo recto de salida con la punta de flecha ya coloreada. Se rota el nodo hasta que esa curva sea la esquina que pide el nivel, sin tener que probarla jugando.

#### La cuerda — agarrarse de lejos desde un wall slide

Deslizando una pared (ver [[Wall Slide y Wall Jump]]) el tap **no ejecuta la esquina**: tiende la cuerda. Y **la cuerda tira**: el wall slide termina ahi mismo y el cuerpo pasa a viajar **derecho hacia el prisma**, a la velocidad que traias en ese instante.

Es un riel, no un deslice. **No baja** — la gravedad no corre —, no se drena, no acelera, y **el input no toca nada**: ni el rumbo, ni el freno, ni el lado. Enganchar cierra la fase de ejecucion; la unica decision que queda es **cuando saltar**, y esa es la que elige el radio:

- **Te impulsas del muro** → el arco arranca ahi mismo y su radio pasa a ser **tu distancia al eje del prisma**. Como el riel te acerca a ritmo constante, saltar temprano da el arco amplio y saltar tarde uno cerrado.
- **No saltas nunca** → el riel te deja en el prisma y, al bajar la distancia al `orbit_radius`, la esquina se cobra igual que si la hubieras agarrado de cerca.

Agarrado de la cuerda **el dash esta prohibido**, igual que girando: la pieza es dueña del recorrido. Lo unico que te baja es un golpe (stun).

**El salto hacia afuera del muro no se programa: cae de la geometria.** El prisma esta adelante tuyo sobre la pared, asi que el radio corre a lo largo del muro y la tangente en tu punto es su normal. Ese impulso hacia afuera *es* el primer instante del arco, no un rebote aparte — el wall jump normal no llega a existir.

Lo que cambia con el radio y lo que no:

| Pieza | Con la cuerda |
|---|---|
| Radio | tu distancia al eje, no el `orbit_radius` del prisma |
| Arranque | donde estas parado: sin viaje de entrada ni snap |
| Recorrido | lo que falte hasta la salida, **sin recortar** a `sweep_degrees` — saltando temprano el arco es mas que un codo, y eso es lo que lo hace amplio |
| Rapidez | la del riel, y **recien ahi vuelve a acelerar** con la aceleracion y el techo que tenia el slide |
| Salida | **igual que siempre**: el mismo punto y los rangos `exit_speed_min/max` del prisma |

La rapidez se lleva en **lineal** (m/s), no en `curve_speed_degrees`: por eso un arco amplio tarda proporcionalmente mas en vez de dispararte. Enganchar lejos compra recorrido, no potencia — el mismo criterio de rangos absolutos que sostiene el [[Wall Slide y Wall Jump|wall slide]], y lo que evita que la cadena espirale.

Dos limites duros: `tether_max_radius` (metros al eje) es hasta donde la cuerda engancha, y sirve para que el arco no barra volumen que no este libre — el recorrido se mueve a mano, sin colisionar. Y si al saltar el prisma quedo angularmente **detras** tuyo, el presupuesto daria casi una vuelta entera: ahi la cuerda se descarta y el apreton hace el wall jump de siempre.

Para que todo esto se pueda pedir, las **cajas de entrada tienen que cubrir el tramo de pared** por el que se desliza, no solo la boca del codo. Varias cajas por lado es lo normal.

Fuera del wall slide nada de esto existe: el tap ejecuta el codo de cerca, como siempre.

*(aprobado jugando, 2026-08-20)*

## La camara los muestra sola

Durante un [[Wall Slide y Wall Jump|wall slide]], la camara hace un recorrido hacia el agarre que
tenes por delante en esa misma pared: arranca detras tuyo y termina detras del objeto, con los dos
en cuadro. No hay que autorizar nada por nivel ni programar angulos muro por muro — el candidato
sale de la normal de la pared y de tu velocidad, asi que **colgar el objeto de la pared es todo el
trabajo**. Los knobs son el bloque `wall_focus_*` del `CameraTuning`; ver [[Camara]].

Para que se dispare, el interactuable tiene que estar **montado sobre la pared** por la que
deslizas (dentro de `wall_focus_plane_margin`). Uno suelto en el aire cerca del muro no cuenta.

## Relacionado

- [[Camara]]
- [[Brazo]]
- [[brazo-traversal|Brazo Traversal]]
- [[Bloques]]
- [[Wall Slide y Wall Jump]]
- [[Traversal]]

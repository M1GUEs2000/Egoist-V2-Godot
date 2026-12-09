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
system_status: E3
hito: H2
---

# Interactuables del Brazo

Objetos del mundo que responden al tap del [[Brazo]]. El brazo los marca con el mismo lock-on que los filos y les tira la cuerda; el objeto se activa cuando la punta llega. Los propios no son [[Bloques|bloques de traversal]]: no se golpean, no se rompen y no viven en `world/blocks/`. Pero los bloques de traversal **tambien** entran como interactuables (ver [[#Bloques de traversal]]).

Todos son **fucsia** (`World.COLOR_ARM_INTERACT`), el color que en el juego significa "esto responde al brazo".

Ese color es suyo aunque viajen montados sobre otra cosa: `WorldBurnPaint` no viste las meshes que cuelgan de un `ArmInteractable`, así que una pieza vestida de world burn —una [[Plataformas|plataforma]], por ejemplo— no le repinta encima su tono ni el color del mundo. El mismo interruptor se ve igual en el suelo que sobre una plataforma.

## El alcance es del BRAZO, no del objeto

> [!important] Hay que apuntarle
> **El objeto no tiene alcance propio**: lo pone el lock-on del brazo, con la misma **caja** que los
> filos (`ledge_lock_box_*`, ver [[Ledge Grab#La caja normal y la semiesfera de pared]]). Deslizando
> una pared pasa a los del volumen de pared (`wall_ledge_lock_max_range`, `wall_ledge_lock_half_angle`),
> igual que los filos: pegado al muro el brazo llega distinto. Ahi la apertura VERTICAL no entra (ver
> el final de esta nota).

**Alcanza con TOPARLO.** El volumen se mide contra la CAJA del cuerpo y no contra un punto suyo: se
prende apenas el borde del volumen la roza, sin tener que cubrirla entera. Con la caja del lock-on es
un cruce de dos cajas (`LedgeProbe.lock_box_touches`): en planta por ejes separadores, a lo alto por
intervalos. *(2026-10-01, pendiente de probar jugando)*

Para elegir el **mas centrado** (y para la apertura de la semiesfera) el angulo se resuelve **por arco**: en planta la caja es convexa, asi que desde afuera abarca un
intervalo angular que definen sus cuatro esquinas. Si la mira cae dentro de ese arco el angulo es
cero —la atraviesa—, y si no, es lo que falta hasta el borde del arco mas cercano. Parado sobre la
caja tambien es cero. Probar puntos sueltos en vez del arco da de mas justo cuando la mira entra por
el MEDIO de un lado: ahi ninguna esquina esta alineada y una pieza larga cruzada delante tuyo pide
tenerla bastante mas adentro para responder.

> [!warning] Nada de esferas envolventes
> Descontar el angulo que abarca una **esfera** envolvente va bien con un cubo, pero en una pieza
> LARGA —el prisma, la barra giratoria— la semidiagonal no tiene nada que ver con el grosor, y esas
> se ofrecerian mucho antes de que el volumen las roce. La caja es la forma real de estas piezas.

Gana el mas **centrado** respecto de hacia donde mira el jugador, igual que entre filos. Un objeto
que te queda al costado o detras no responde por cerca que estes, y uno en cooldown no cuenta ni se
marca.

El rango se mide desde el torso (`grab_tether_player_offset_y`) y no desde los pies. La cuerda se
VE nacer un poco mas arriba, en el muñon del brazo (ver [[Brazo#Como se ve: muñon, antebrazo y cuerda]]),
pero eso es solo dibujo.

**Hace falta linea de vista.** Si hay mundo solido entre el brazo y el objeto, no se ofrece. Antes
daba igual porque nada se dibujaba entre los dos; ahora la cuerda **viaja**, y verla atravesar una
pared para encender algo del otro lado es peor que no poder usarlo. Se prueba con un rayo contra el
mejor candidato: si queda tapado no hay interactuable, en vez de ir bajando por la lista — con
objetos sueltos por el nivel, el segundo candidato casi nunca es el que el jugador queria.

El rayo va **hasta el marcador**, que es adonde la cuerda vuela de verdad, y se corta un poco antes
de tocarlo.

> [!warning] Los agarres metidos en la pared
> El rayo apuntaba al **centro** del cuerpo y se estiraba hasta tocarlo. Un
> [[#Agarre de pared — `ArmGrabPoint`|grab point]] sale de un muro con la base adentro: su centro cae del otro lado y la linea choca siempre,
> asi que el agarre **no se ofrecia nunca** por mas que el cilindro estuviera entero a la vista. Y
> aunque no lo estuviera, el ultimo tramo raspaba el muro del que sale y lo tapaba su propio soporte.
>
> La pregunta correcta es si se puede llegar **a donde el jugador ve el circulo**, no si el centro
> del nodo esta despejado. Lo que importa es una pared **en el camino**, no la pared en la que el
> objeto esta apoyado.

El objeto se enciende por estar **marcado** y se apaga del todo mientras corre su
`interaction_cooldown`, mismo lenguaje visual que el [[Bloques|bloque de traversal]] en su
`hit_cooldown`. Antes el glow era un gradiente por cercania; con el alcance en un cono la distancia
dejo de significar nada y lo unico que vale la pena leer es si te responde o no.

**Lo invisible no existe para el brazo**: un interactuable oculto no se marca ni se puede usar. Es lo
que le permite a un dueño apagar un interactuable entero con solo esconderlo, sin sacarlo de la
escena — asi lo usa la [[Plataformas Moviles|plataforma movil]] con el interruptor que trae pegado.

> [!note] La esquina tampoco es una excepcion
> `ArmCurvePrism` pasa por el mismo lock-on que el resto. Sus **cajas de entrada** siguen ahi, pero
> ya no deciden si la alcanzas sino por que **LADO** la recorres (`_entry_side`), que es lo que
> siempre fueron en realidad: el color de cada caja es el de la flecha de su punta. Si no estas en
> ninguna caja, el lado sale de la punta mas cercana, que es de donde venis.

## La cuerda viaja hasta el objeto

El apreton **solo lanza la cuerda**; el objeto se activa cuando la punta lo toca, exactamente como el
filo (ver [[Ledge Grab]]). Es la misma cuerda y el mismo tiempo: `ledge_reach_speed`
y `ledge_reach_acceleration` deciden cuanto carga antes de salir disparada.

El destino se **recalcula cada frame** en vez de congelarse al lanzar, porque un interruptor montado
sobre una plataforma se mueve mientras la cuerda vuela.

Si lo que persigue desaparece a mitad de vuelo —el objeto se esconde, se libera o entra en
cooldown— la cuerda se cae sin activar nada. Y al llegar se vuelve a preguntar si el objeto sigue
disponible: entre el apreton y el toque pasa tiempo, y en ese tiempo puede haber cambiado.

Soltar L1 o apretarlo de nuevo corta la cuerda en vuelo, igual que con el filo.

**La cuerda carga**: igual que hacia un filo, no vuela despacio sino que el brazo carga en el muñon
y sale disparado, en el mismo tiempo total. Sin flote. Ver
[[Brazo#La cuerda CARGA y sale disparada]].

## Prioridad del tap

El brazo resuelve un solo target por frame, en este orden (ver `PlayerArm`):

1. **Enemigo**: el del hard lock-on si hay uno; si no, solo uno que estes mirando (cono angosto de `attack_snap_half_angle`, 15 grados por lado). El soft lock-on no cuenta.
2. **Interactuable** en la caja del lock-on (o la semiesfera, deslizando) — el mas centrado; uno en cooldown no cuenta ni se marca. Siempre le gana al filo que tenga detras. Incluye a los bloques de traversal (ver [[#Bloques de traversal]]).
3. **Filo** detectado (ver [[Ledge Grab]]).

El marcador de un interactuable es el **circulo del lock-on**, el mismo de los filos, y no el punto morado. El circulo significa "el brazo llega hasta aca y te podes enganchar", y desde que el alcance del objeto es el mismo lock-on del filo, un interactuable es exactamente eso; el punto morado queda para el enemigo, que es otra cosa. Sobre un objeto va **agrandado** (`ledge_marker_interactable_scale`, x2) para que no se lea como un filo: un objeto es una cosa concreta a la que le apuntas, un filo es una linea larga.

**El circulo no esta clavado en un punto: se desliza por el cuerpo siguiendote.** Cae siempre en el
punto de la caja mas cercano a vos, asi que acompaña tu altura y tu costado — en una barra larga te
sigue a lo largo de la barra, en un cubo salta al borde que tenes enfrente. Es lo mismo que hacen
los filos con su `closest_anchor`. Se despega hacia el jugador `ledge_marker_outward_offset` para no
pelear el z-buffer con la cara que lo sostiene.

**Apagado mientras el antebrazo vuelve.** El brazo no se vuelve a estirar hasta que el antebrazo
encaja en el hombro (el apreton durante la vuelta se pierde, sin buffer). Mientras tanto el circulo
sigue en su lugar pero brilla a `ledge_marker_returning_dim` (0.3) de lo normal —brillo y opacidad
del aro juntos— y vuelve entero al encajar: el circulo apagado dice "todavia no". Solo sobre
interactuables; el de los filos no cambia.

**Se ajustan POR INSTANCIA**, en la escena de cada objeto: `marker_offset` (corrimiento fino, en ejes de mundo) y `marker_scale` (multiplica al x2 del brazo). En cero el circulo ya cae donde corresponde, asi que el offset es para corregir un caso puntual y no para colocarlo. Es de mundo y no local porque varios de estos nodos estan rotados 90 grados —el grab point mira hacia afuera de su pared— y un offset local saldria de costado.

> [!important] Que se mide contra que
> El lock-on y la linea de vista se miden contra el **cuerpo** (`world_bounds`): la pregunta es si lo tocas, y eso lo decide la forma del objeto, no donde elegiste dibujarle el circulo. La **cuerda** vuela hasta el `marker_position`, que es donde el jugador vio el circulo. Y el fogonazo sale del cuerpo otra vez. Mover el marcador cambia donde ves el circulo y adonde va la punta, pero no desde donde el objeto responde.

### Ver la caja mientras jugas

`ArmTuning.debug_lock_box` dibuja en fucsia las doce aristas de la caja del lock-on, para tunear `ledge_lock_box_width`, `_length`, `_height` y `_bottom` viendola en vez de a ciegas. Sale de los **mismos knobs** y del mismo frente que usa la seleccion, asi que lo dibujado es literalmente lo que se mide: si la caja miente, es un bug del dibujo.

Se dibuja tambien deslizando, pero ahi no mide: el volumen de pared tiene su propio dibujo azul (ver [[Ledge Grab#La caja normal y la semiesfera de pared]]).

Va con `no_depth_test`: una caja que se esconde detras de la pared que estas midiendo no sirve para lo unico que se dibuja.

**Deslizando no hay cono vertical** para los objetos: un interruptor a tus pies queda a 80 grados por debajo del hombro aunque lo tengas tocando, asi que un cono vertical lo descartaria justo cuando estas encima. En la caja lo que esta arriba o abajo lo decide su altura. Al usarse, el objeto recibe el **zarpazo del brazo** (`ArmTuning.hit_vfx_scene`, el mismo del golpe a un enemigo): usar el brazo siempre se ve igual, pegue o no.

## El aviso de "desde ahora podes"

El glow dice **si el objeto responde**, y el estallido marca el instante en que empieza a hacerlo: sale **una sola vez**, cuando el brazo lo marca.

Es el **mismo estallido de aros de los [[Sweet Spots]]** (`visual/vfx_sweetspot_activate.tscn`), recoloreado entero con `VfxInjector.spawn_impact_recolored`, asi que no arrastra el amarillo de la ventana de carga. Sale de las **dos puntas del gesto** para que se lea de donde a donde va: **fucsia** sobre el objeto y **morado** en el hombro del jugador (el mismo hueso del que cuelga el aura permanente).

Lo dispara `PlayerArm`, **no** el `ArmInteractable`. El aviso es del BRAZO —dice "voy a ir ahi si apretas"—, asi que respeta la misma prioridad que el marcador morado: con un enemigo en el cono el tap no va al objeto, y un objeto anunciandose solo estaria mintiendo. De paso el interactuable no aprende nada y la escena se declara una sola vez, en el `ArmTuning`.

> [!important] Sale al ENTRAR, no mientras estas adentro
> El efecto es one-shot y el aviso permanente ya lo llevan el glow y el marcador. Dos reglas lo sostienen:
> - **El mismo objeto no se re-anuncia**: mientras siga siendo el marcado, no vuelve a salir por mucho que le sigas apuntando. Se rearma cuando el marcado pasa a otro objeto o a ninguno.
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

`ArmInteractable` (`world/interactables/arm_interactable.gd`) es la base: disponibilidad, marcado, fucsia, cooldown y fogonazo. **Que hace la interaccion no lo decide el nodo**: emite `interacted(by)` y lo escucha quien tenga que abrirse o moverse. Los que sujetan al jugador extienden `interact()` y le hablan a `PlayerArmGrab`.

| Nodo | Que es | Rango tipico |
|---|---|---|
| `ArmInteractable` | Base generica. Sola en escena es el bloque de prueba: solo el fogonazo. | libre |
| `ArmGrabPoint` | Cilindro de pared del que te colgas quieto. | 1 m |
| `ArmSpinBar` | Tubo de puntas **negras**: vueltas de gimnasta. | 4 m |
| `ArmCurvePrism` | **Prisma**: esquina con trayectoria fija. | sus cajas de entrada, no el radio |
| `ArmRailGrab` | **Riel**: manija que te lleva por una curva de 90 o 180 grados y te suelta al final. | el lock-on, como todos |
| `TraversalBlockArmHandle` | Lo que hace interactuable a un [[Bloques|bloque de traversal]]: la cuerda te cuelga de su cintura como de un filo. No lo activa. Lo crea el bloque. | el lock-on, como todos |

### Bloques de traversal

Todo [[Bloques|TraversalBlock]], de cualquier color, crea al nacer un hijo `ArmHandle`
(`TraversalBlockArmHandle`, `world/blocks/traversal_block_arm_handle.gd`), que extiende
`ArmInteractable`. Con eso el bloque pasa por **todo** lo de esta nota sin excepciones: el lock-on
de los filos, la linea de vista, el circulo agrandado, la cuerda que viaja y el aviso de "desde
ahora podes".

> [!important] El brazo NO activa el bloque
> La cuerda solo te **cuelga**. El bloque se activa como siempre: **pegandole**, tambien estando
> colgado o agarrado de el.

Cuando la punta llega, te cuelga de la **cintura** del bloque —el anillo de su parte mas ancha— como
de un [[Ledge Grab|filo]], de cualquier color que sea. Es el agarre de filo **entero**, sin rama
propia: para `PlayerArmGrab` el bloque es un filo mas (`BlockLedgeProbe`, ver
[[Ledge Grab#Bloques de traversal]]).

- **Impulso y cuerda** como en un filo: stick hacia el bloque recoge cuerda y subis, hacia afuera
  das cuerda, a los costados te meces. Soltar L1 en la cuerda te larga.
- **Al llegar, te agarras** (a `ledge_climb_capture_distance`) y quedas **encarando al bloque**,
  para pegarle.
- **Shimmy alrededor**: el stick lateral te lleva por el anillo, y das la vuelta entera — un anillo no
  tiene extremo.
- **No se sube encima**: arriba no hay piso. Saltar agarrado te suelta con el rebote del wall jump
  hacia donde apunta el stick (sin stick, hacia afuera del bloque). Dash vuelve a la cuerda.
- **Pegarle agarrado lo activa.** Si el bloque te mueve (launch o dash) primero te suelta y despues
  aplica su empujon con sus reglas de siempre; si no (world switch, meter, maldicion), seguis
  agarrado.

Detalles:

- **La caja que mide el lock-on es el rombo entero**, puntas incluidas
  (`TraversalBlock.world_body_bounds`). El zarpazo y el aviso salen del nucleo.
- **Sin cooldown**: colgarse no gasta nada del bloque. Solo deja de ofrecerse si esta oculto o roto.
- **No se pinta fucsia ni prende luz propia**: el bloque ya tiene su cuerpo y su glow, por eso el
  handle no corre el `_ready` de la base.

*(2026-10-01, pendiente de probar jugando)*

El primer consumidor real de `interacted` es la [[Plataformas Moviles|plataforma movil]]: con
`needs_activation` se queda quieta hasta que el Brazo usa su interruptor, que puede ser uno externo
del nivel o el que la plataforma trae pegado como hijo y viaja con ella.

Pendiente de especificar: el **interruptor** de 20 metros (abre puertas y mecanismos) es un consumidor de `interacted`, no un nodo nuevo. Y falta una quinta idea sin definir.

## Estar agarrado

`PlayerArmGrab` (`player/player_arm_grab.gd`, instanciado por codigo en `Player._ready` como Floater/Mover/Pusher) es el estado del jugador sujeto por un interactuable. Mientras dura es **autoridad total sobre el cuerpo**, igual que el Pusher: `Player._physics_process` corta antes de locomocion, gravedad, wall slide y [[Momentum y Bump|momentum]]. Mueve `global_position` a mano, sin `move_and_slide`, asi que **el recorrido tiene que estar libre** — igual que el de un Mover.

Dos formas con un solo motor (`Mode.HANG` y `Mode.ORBIT`):

- **Cuelgue** — pendiendo de un punto, que puede estar moviendose.
- **Orbita** — girando alrededor del eje de un tubo o un prisma, siempre con el radio de tu agarre. Con presupuesto de angulo **infinito** son las vueltas del tubo; con presupuesto **finito** es la esquina, que se suelta sola al gastarlo.

Que las dos sean el mismo estado es lo que hace que ninguna tenga que bloquear nada a mano: en cuanto el agarre manda, la gravedad, el input y el wall slide ya estan suspendidos.

**Ninguna salida cuesta recursos aereos**: soltarse devuelve doble salto y airdash. Estar agarrado cuenta como tener apoyo.

### El giro se SOSTIENE con el boton

Girando —tubo o prisma— seguis en la pieza **mientras mantengas L1**, y soltarlo te larga. Es la misma mano que la cuerda: la tiraste y la estas sosteniendo, asi que quedarse en un tubo dejo de ser gratis. Lo resuelve `PlayerArmGrab.release_on_input_release`, llamado desde el mismo gate de `PlayerArm._process` que ya corta la cuerda en vuelo al soltar.

El [[#Agarre de riel — `ArmRailGrab`|riel]] tambien se sostiene con L1: cuelga como un grab point, pero es un recorrido.

**El cuelgue del grab point y el filo NO se sueltan solos.** Son agarres para PARARSE a leer la ruta, y perderlos por dejar de apretar convertiria "mirar a donde sigo" en una cuenta regresiva. De esos se sale saltando.

**Soltar no es una salida aparte**: entrega exactamente la misma tangente que la salida automatica del prisma (`_release_along_tangent`), con el `exit_speed_min` / `exit_speed_max` que declara la pieza, completa: el giro del tubo no se apaga. Cuanto rinde soltarse es entonces cosa del tubo o del prisma, no del brazo. Cortar a mitad del codo te manda **hacia donde ibas**, no hacia la salida del prisma — que todavia no alcanzaste.

| Objeto | Sale con | Que impulso da |
|---|---|---|
| `ArmGrabPoint` | Salto o dash | Salto: rebote de [[Wall Slide y Wall Jump|wall jump]] a potencia PLENA, **con el rumbo del stick** (`PlayerWallSlide.launch_from_support`); sin stick, hacia afuera del cilindro. Soltar el boton no lo baja. |
| `ArmSpinBar` | Soltar o saltar | Soltar: una de las dos salidas del tubo como momentum horizontal, y nada mas. Saltar: eso mismo **mas** el salto de piso completo (`Player.jump_from_support`). |
| `ArmCurvePrism` | Soltar, o sale solo | La tangente: al terminar el codo es su direccion de salida; soltando antes, la del punto del arco en el que estabas. |
| `ArmRailGrab` | Soltar, saltar, o sale solo al chocar | La tangente del riel con la velocidad del carro (al chocar, exactamente la salida de 90 o 180), levantada entre 20° y 35°. Saltando: ese rumbo como momentum mas el salto de piso completo. |

### La cuerda dice que estas sujeto

Mientras `PlayerArmGrab` tiene autoridad sobre el cuerpo, una cinta fucsia (`VfxTether`) une el
ancla real del interactuable con el muñon del brazo, y el antebrazo cuelga en esa ancla: el pivote
que viaja en un `ArmGrabPoint`, o el punto del eje donde se engancho en un `ArmSpinBar` /
`ArmCurvePrism`. Se actualiza desde el mismo `tick` que resuelve el agarre, asi que no se queda un
frame atras ni decide colisiones o movimiento. Al soltar, terminar el prisma o recibir stun el
antebrazo vuelve al muñon como latigo — todo eso vive en [[Brazo#Como se ve: muñon, antebrazo y cuerda]].

Los knobs de la cinta viven en `ArmTuning`: `grab_tether_enabled`, `grab_tether_width`,
`grab_tether_segments`, `grab_tether_player_offset_y` y `grab_tether_brightness`. Usa
`World.COLOR_ARM_INTERACT` / `World.COLOR_ARM_INTERACT_EMISSION`, el mismo fucsia de los objetos,
y mientras sostiene va recta: es un vinculo legible, no una estela ni una cuerda fisica.

**El dash esta prohibido girando** (spin y curva): la pieza es dueña del recorrido hasta que termina, y el dodge se descarta entero. Desde el cuelgue si dashea. Un golpe (stun) te baja de cualquiera.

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

## Agarre de riel — `ArmRailGrab`

Para **doblar esquinas**. Una manija cuelga de una varilla montada en un carro, y el carro corre por
un riel curvo horizontal. Te enganchas a la manija, el carro te lleva por la curva solo y al chocar
contra el tope del final te suelta con lo que llevabas. La manija es la del modelo
`Agarre Curva.blend` (reconstruida por codigo desde su perfil); riel, carro, varilla y los dos topes
**negros** —el mismo negro de las puntas del tubo: ahi se acaba— se arman por codigo con los mismos
knobs que la trayectoria, asi que nunca se desincronizan. `world/interactables/arm_rail_grab.gd`.

**Te quedas colgado desde donde te enganchaste**: no viajas hasta la manija. La cuerda mide lo que
medias al engancharte (entre `min_rope_length` y `max_rope_length`), arranca inclinada hacia donde
estabas y la velocidad con la que llegaste se vuelve vaiven: si llegaste lanzado, te columpias como
pendulo (`PlayerArmGrab.hang_where_grabbed`, con los `swing_*` del grab point). La manija viaja, asi
que ademas te rezagas. A diferencia del grab point, **se sostiene con L1**, como el tubo y el prisma:
es un recorrido, no un lugar donde pararse.

**La cuerda es la del filo**: L2 trepa y R2 da cuerda (`ledge_rope_climb_speed` /
`ledge_rope_descend_speed` del `ArmTuning`, entre los topes de la pieza), y el stick te mece hacia
cualquier lado (`ledge_rope_sway_acceleration`). *(2026-11-10, antes el stick arriba/abajo trepaba)* Dar cuerda se corta si abajo hay mundo: el cuelgue mueve el
cuerpo sin colisionar.

**En el viaje manda una camara propia del riel.** No se mueve la del jugador: el riel trae sus
propias `Camera3D` como hijos de su escena — `Camera90` para el de 90 y `Camera180` para la U — y al
arrancar el viaje corta a la del tipo de curva. Esa camara **siempre gira para mirarte** (a `camera_look_height`, 1.5 m sobre tus pies). Al soltarte —choque, L1, salto— se
vuelve a la camara del jugador **con el mismo angulo** que tenia la del riel (ver el deslizamiento
abajo). Colgado de frente, sin viaje, no cambia nada. *(2026-12-07, pedido de Tutupa)*
Solo con el deslizamiento en 0, la del jugador gira en cambio hacia detras de tu salida, abierta
`camera_side_offset_degrees` (30° en la escena) hacia afuera de la curva, en `camera_turn_seconds`
(0.4 s).

- **Se editan en la escena del riel** (`arm_rail_grab.tscn`), con el Preview del editor: posicion y
  lente de cada una. Arrancan afuera de la curva — la de 90 sobre la bisectriz, afuera de la esquina;
  la de 180 a 3/4 del arco, del lado de la salida, viendo la U entera.
- **La de 180 RECORRE la curva por afuera.** Si una camara tiene un hermano `<nombre>Start`
  (hoy `Camera180Start`), arranca en la pose de ese nodo y viaja hasta la suya por un arco alrededor
  del centro de la curva, girando hacia donde va el carro —por afuera, sin cruzar la U—, al paso del
  carro: en la recta de entrada espera en el inicio mirando donde empieza la curva, y llega cuando el
  carro termina la curva, mirando la salida. Radio y altura se interpolan derecho entre las dos.
  `Camera180Start` arranco como espejo exacto de la `Camera180` que acomodo Tutupa (arriba a la
  derecha, del lado de la salida). La de 90 no tiene `Start`: se queda quieta.
  *(2026-12-07, dibujo de Tutupa: "empieza" arriba a la izquierda, "termina" arriba a la derecha)*
- **Entrar es un corte, salir no.** Al soltarte la camara del riel se DESLIZA hasta donde esta la del
  jugador en `camera_exit_slide_seconds` (0.4 s) —posicion, giro y lente, con entrada y salida suaves,
  persiguiendo a la del jugador que sigue moviendose— y recien ahi le pasa el mando. 0 = corte tambien
  al salir. *(2026-12-07, pedido de Tutupa; 0.4 s el 2026-12-09)*
- **La del jugador espera con el mismo angulo.** En el instante de soltarte, la camara del jugador se
  planta detras tuyo mirando hacia donde miraba la del riel (`snap_behind` de una) y en su lugar de
  seguimiento, sin el viaje amortiguado (`CameraRig.snap_position`). El deslizamiento llega a un
  encuadre quieto que ya mira para el mismo lado, y el pase de mando no se nota. Antes la del jugador
  giraba a otro encuadre (detras de tu salida, 0.4 s) MIENTRAS la del riel la perseguia: llegaba a
  otro angulo y a los tirones. *(2026-12-09, pedido de Tutupa, en la de 180)*
- **Se acomodan sin espejar y para el viaje de ida.** Un riel `mirrored` las espeja solo (x -> -x), y
  el viaje de vuelta con `stay_at_end` las refleja al otro lado de la curva (la U respecto de X = 0, la
  de 90 respecto de su bisectriz). Terminado el viaje vuelven a su lugar de la escena.
- **El cambio de camara es el de `StylizedCameraSwitch`**: con el pixelado se le cambia la FUENTE al
  `PixelArtViewport` (`set_source_camera`), que ademas la deja `current` en el viewport raiz para los
  VFX; sin pixelado, `make_current`.

> [!note] Lo que se cambio
> Primero miraba de costado y giraba recien al soltar (dos giros peleandose). Despues fue detras tuyo,
> clavada a la tangente del carro: el mundo giraba cientos de grados por segundo. Despues la camara
> del jugador viajaba a un punto fijo calculado (`CameraRig.request_anchor`); Tutupa pidio en cambio
> una camara aparte, editable en la escena, a la que se corta y de la que se vuelve.
> *(2026-12-07, pendiente de probar jugando)*

**Solo te lleva si lo tomas desde atras.** Engancharte del lado hacia el que va el recorrido es
agarrarlo de frente: te quedas colgado y el carro no arranca. Soltando, vuelve a estar disponible.

**El recorrido simula fisica, pero la salida la controla el riel.** Sales por la **tangente del riel
en el punto del carro**, con la velocidad del carro por `exit_speed_scale`: al chocar es exactamente
la salida de 90 o de 180, y tu vaiven no la desvia. Esa salida siempre sube, entre
`exit_angle_min_degrees` (20°, con el carro a `ride_speed_min` o menos) y `exit_angle_max_degrees`
(35°, a `ride_speed_max` o mas). Saltando no: te llevas el mismo rumbo como momentum y la vertical la
pone el salto. Colgado de frente, sin viaje, no hay recorrido que imponer y sales con tu vaiven.

**La orientacion**, en ejes locales: el riel va a la altura del nodo y su centro es el origen. Se entra
por `-X · rail_radius` avanzando hacia **-Z**; la curva dobla hacia +X y sale hacia **+X** (90) o
**+Z** (180). `mirrored` la espeja para doblar al otro lado.

**Tramo recto de entrada** (`entry_straight`): el riel arranca `entry_straight_length` (3 m) antes, en
recta sobre +Z, y recien despues dobla. Se lee desde lejos por donde se entra. El carro espera al
principio de la recta y el recorrido la incluye. Viene **prendido** en todos los rieles; apagado, el riel es
la curva sola, como antes.
*(2026-10-21, pendiente de probar jugando)*

### Es fisico

- **El carro arranca desde quieto** y acelera (`ride_acceleration`) hasta su velocidad de crucero, que
  sale de lo rapido que llegas: entre `entry_speed_min`/`max` se interpola `ride_speed_min`/`max`.
  Si te soltas a mitad, el carro termina el recorrido solo.
- **La varilla es un pendulo** colgado del carro: se queda atras al arrancar, se abre hacia afuera en
  la curva, el tiron de engancharte la mueve hacia donde estabas (`grab_tug`) y tu peso la inclina
  hacia donde se mece tu cuerpo (`rider_pull`). Se mueve **poco**: tiene tope (`rod_max_angle_degrees`)
  y solo le llega una fraccion de la inercia del carro (`rod_inertia`) — con la fisica entera, la
  centrifuga de la curva la dejaba pegada al tope todo el viaje.
- **Al final el carro choca**: rebota contra el tope (`crash_restitution`) y un resorte amortiguado lo
  vuelve a apoyar (`crash_stiffness`, `crash_damping`) durante `settle_time`. La varilla sale
  despedida hacia adelante y la pieza hace su fogonazo.

### Despues del viaje

- `stay_at_end` **encendido**: el carro se queda donde termino y **el final pasa a ser el inicio**: el
  proximo agarre recorre el riel de vuelta.
- **Apagado**: despues de `return_delay` vuelve solo al inicio deslizandose (`return_speed`,
  `return_acceleration`) y se asienta con el mismo choque.

Mientras se mueve sin nadie, la manija **no se ofrece**: solo se agarra quieta en un extremo.

| Knob | Default | Que es |
|---|---|---|
| `turn` | 180 | Cuanto dobla el riel: 90 o 180 |
| `stay_at_end` | false | Se queda en el final (ida y vuelta) o vuelve solo al inicio |
| `mirrored` | false | Dobla hacia -X en vez de +X |
| `entry_straight` / `entry_straight_length` | true / 3 m | Tramo recto antes de la curva, del lado de la entrada |
| `rail_radius` / `rail_thickness` | 3 / 0.22 m | Radio de la curva y grosor del riel |
| `rod_length` / `handle_scale` | 1.5 m / 2.0 | Largo de la varilla y tamaño de la manija respecto del modelo |
| `min_rope_length` / `max_rope_length` | 1.3 / 8 m | Topes del largo de la cuerda que sale de donde te enganchaste |
| `swing_damping` | 1.5 | Cuanto se apaga el vaiven (mas bajo que el grab point, para que se lea) |
| `entry_speed_min` / `max` | 4 / 25 m/s | Llegadas que dan el viaje lento y el rapido |
| `ride_speed_min` / `max` | 15 / 35 m/s | Crucero del carro segun la llegada |
| `ride_acceleration` | 37 m/s² | Arranque del carro |
| `exit_speed_scale` | 1.5 | Cuanto de la velocidad del carro te llevas al salir |
| `return_speed` / `return_acceleration` / `return_delay` | 10 / 15 / 0.3 s | La vuelta sola al inicio |
| `exit_angle_min_degrees` / `max` | 20° / 35° | Cuanto sube la salida, segun la velocidad |
| `crash_restitution` | 0.3 | Rebote contra el tope |
| `rod_inertia` / `rod_max_angle_degrees` | 0.3 / 28° | Cuanto se mueve la varilla |
| `Camera90` / `Camera180` (+ `Camera180Start`) (hijos) | afuera de la curva | Las camaras del viaje; se acomodan en la escena. Con `Start`, la camara recorre la curva desde esa pose |
| `camera_look_height` | 1.5 m | A que altura sobre tus pies mira la camara del riel |
| `camera_exit_slide_seconds` | 0.4 s | Lo que tarda en deslizarse de la camara del riel a la del jugador al soltarte |

*(2026-09-29, pendiente de aprobar jugando. Hay dos de prueba sobre la plataforma del spawn de
`stylized_scene_3`.)*

## Los que se agarran del largo — `ArmSpinBar` y `ArmCurvePrism`

De estos dos te agarras del **largo**: el punto de sujecion es la proyeccion del jugador sobre el eje, clampeada a las puntas, asi que agarrarlo cerca de una punta o del medio no es lo mismo. El largo de la pieza es su **eje X local**, y `bar_length` lo manda entero: hasta donde se puede agarrar **y el mesh**, que se estira con el. Lo que se agarra es siempre lo que se ve — antes el mesh era aparte y cada instancia estirada pedia corregir `bar_length` a ojo.

`bar_length` se mide en **metros del mundo**, asi que escalar la pieza desde el nivel no la desincroniza: el mesh se compensa y sigue midiendo lo que mide el agarre. Los meshes se declaran de **un metro** en su eje del largo (el cilindro del tubo, el prisma de la esquina), y `ArmBar` resuelve por orientacion cual de los tres ejes locales es ese. Las **cajas de entrada** del prisma tambien siguen: cada forma del lado se estira hasta medir `bar_length` a lo largo del eje, asi que alargar el prisma ensancha por donde se entra — que aca es lo que decide el alcance, no el radio. Solo se estira ese eje: lo que la caja mide de alto y de fondo sigue siendo tuning propio de cada lado.

**El radio de la orbita lo pone tu agarre, no la pieza.** Es tu distancia perpendicular al eje en el instante de enganchar, encerrada entre `min_orbit_radius` y `max_orbit_radius`. Agarrarse a medio metro y agarrarse a cuatro no son la misma vuelta, y enganchar **no te acerca ni te aleja** del eje: el giro arranca donde estabas. Los dos topes existen porque pegado al eje el giro seria infinito, y muy largo barreria terreno que la orbita no chequea. `orbit_radius` ya no decide el recorrido — queda como referencia del preview y del lado de entrada.

Las dos velocidades salen de **lo rapido que llegas**, interpolando entre `entry_speed_min` y `entry_speed_max`: llegar caminando da los minimos, llegar lanzado los maximos. La velocidad con la que sales despedido es `exit_speed_min`/`exit_speed_max`.

Se diferencian a ojo por la **forma**, que se lee de lejos: el de las vueltas es un tubo redondo de puntas negras, la esquina es un **prisma**.

### El tubo de puntas negras — vueltas

El giro es una **vuelta de gimnasta con ritmo de pendulo**, y **no se apaga nunca**: gira mientras sostengas L1.

- **Bajando acelera**: en el punto mas bajo va a `spin_speed_max` (360 °/s).
- **Subiendo frena**: en la **cuspide**, justo encima del tubo, baja a `spin_speed_min` (25 °/s) y queda **casi quieto** un instante, pero **pasa**: no se pausa, y del otro lado vuelve a acelerar. Cerca de la cuspide el pendulo se demora solo: cuanto mas bajo `spin_speed_min`, mas tiempo se queda arriba.
- La velocidad depende **solo de la altura** del cuerpo respecto del eje (conservacion de energia: `v² = v_cuspide² + (v_abajo² − v_cuspide²) · (1 − altura) / 2`, en `PlayerArmGrab._pendulum_speed`). Ni lo rapido que llegues ni el **stick** la cambian: el ritmo es siempre el mismo y se lee para salir a tiempo.
- Con el eje inclinado el contraste se achica; con `spin_speed_min = spin_speed_max` gira parejo.

> [!note] Lo que se fue *(2026-12-07, pedido de Tutupa)*
> Antes el giro arrancaba a la velocidad de tu llegada, tenia vueltas garantizadas (`min_spins`), se apagaba por rozamiento (`spin_slowdown_halflife`) hasta dejarte colgando, y el stick bombeaba (`steer_acceleration_degrees`) — con el analogo te dabas todas las vueltas que quisieras. Se borro todo eso junto con `swing_gravity_degrees`: el pendulo ahora es la altura y nada mas.

**Del tubo se sale adelante o atras, nunca a plomo.** La salida no es la tangente cruda: se convierte en una de las dos unicas que tiene el tubo — a lo largo de su perpendicular, elevadas `exit_assist_degrees` (35°) sobre el horizonte. De que mitad del giro te sueltes decide **cual** de las dos, y solo eso. Soltarse en los costados del arco, donde la tangente cruda apuntaba a plomo, cae al lado fijo de la pieza en vez de escupirte derecho hacia arriba.

Como la elevacion es fija, el empuje horizontal es siempre el mismo sueltes donde sueltes: ya no hay forma de desperdiciar la vuelta, ni de sacarle un extra por timing. La vertical de esa salida la pisa el salto de piso, asi que los 35° se leen como momentum, no como arco.

**La llegada se conserva.** Si te enganchas mas rapido de lo que el pendulo da en ese punto —el
caso tipico es caerle encima al tubo por arriba, justo en la cuspide—, el giro arranca a tu rapidez
(rapidez de antes del contacto sobre el radio, tope `spin_speed_max`) en vez de clavarte en la
velocidad de cuspide, que se sentia como un frenazo al entrar. El sobrante es energia que se suma
al pendulo y se gasta con vida media `entry_energy_half_life` (0.5 s, mas o menos la primera
vuelta) hasta quedar en el ritmo de siempre. Cuenta la rapidez ENTERA y no solo la que va a lo
largo del giro: cayendo sobre la cuspide casi toda es vertical, y con la tangente sola el frenazo
seguia igual. Llegando lento no cambia nada; en 0 no hay empujon. Acelera el giro pero **no** la
salida, que sigue yendo por llegada y altura.

**Soltar abajo rinde, soltar arriba no.** La velocidad de salida la pone lo rapido que llegaste
(`exit_speed_min`/`exit_speed_max`) y la recorta la **altura** a la que soltas: abajo de todo rinde
entera, en la cuspide `exit_speed_floor` (0.4 = 40%), y en el medio lineal con la altura (los
costados, 70%). Va por altura y no por los °/s del pendulo a proposito: retocar el giro para que se
vea bien no cambia la fuerza de las salidas, que manda solo `exit_speed_floor`. Con el eje vertical
no hay arriba ni abajo y rinde entera siempre. En 1.0 no recorta nada. El salto desde el tubo suma
su vertical aparte, igual que antes.

**Prueba de 4 salidas (menu F3, "Tubo negro").** Una casilla cambia las dos salidas elevadas por
**cuatro** exactas en el plano del giro: adelante y atras en horizontal, arriba y abajo a plomo.
"Adelante" es hacia donde te balanceabas al engancharte. Mientras giras, una **flecha amarilla
grande** sale del centro del jugador y apunta a la salida que te tocaria si soltaras en ese
instante. Cuatro sliders dan el **ancho** de cada salida en grados de la direccion del giro
(`spin_bar_exit_*_degrees` en `ArmTuning`, 90 por defecto = cuartos iguales): las cuatro se
reparten la vuelta y la frontera entre dos vecinas cae en proporcion a sus anchos, asi que agrandar
una le quita a las de al lado; en 0 esa salida no existe. Cada flecha cae siempre en el mismo
punto del giro, asi que su fuerza es fija: ATRAS (cuspide) rinde `exit_speed_floor`, ADELANTE
(abajo) entera, ARRIBA y ABAJO (costados) el 70%. Es una prueba de diseño: apagada, el tubo sale
como arriba.

**Gizmo del salto maximo (solo editor).** Cada tubo dibuja en el viewport dos lineas verdes, una por salida: la trayectoria aproximada del salto **mas largo** que se puede hacer desde el. Sirve para medir a ojo, armando el nivel, hasta donde llega. Supone lo mejor: llegar a toda velocidad (`exit_speed_max`), **saltar** (no soltar) con el stick hacia la salida y sin sprint, saliendo desde el eje en el centro del tubo. Se calcula con los numeros reales: el momentum de la salida asistida (que se frena en el aire con `momentum_bleed_air`) mas el salto de piso completo de `PlayerTuning`. Las cruces marcan la cuspide y donde vuelve a pasar a la altura del tubo. Se redibuja solo al mover el tubo o cambiar esos valores; jugando no existe (`ArmSpinBar._rebuild_jump_preview`). Es una aproximacion: el control aereo y el sprint pueden estirarlo o acortarlo. *(2026-12-07)*

El **sentido** es el que ya traias; llegando quieto cae al default del tubo (`spin_reversed`).

**Animacion**: colgado del brazo estirado **moviendo las piernas**: el loop del balanceo adelante-atras
de la cuerda (`spin_bar_animation` = `Start_Swinging_Adelante_a_Atras_During`). Como el giro ya no
se apaga, el `Hanging` quieto (`arm_hang_animation`) no deberia aparecer en el tubo. El maniqui **rota alrededor del eje del tubo** con la vuelta: manos hacia el eje,
pies hacia afuera, como un gimnasta. Al engancharte el cuerpo encara el plano del giro (perpendicular al
tubo, hacia donde te balanceabas) para dar la vuelta de frente. Solo gira el Visual; el giro entra en
`hang_rope_align_blend_time` y despues sigue la vuelta sin retraso
(`PlayerAnimationController._update_spin_visual`). Falta que Tutupa lo pruebe jugando. *(2026-11-24)*

**Al engancharte la camara se planta detras de tu balanceo**: detras del rumbo con el que te tiraste al tubo (tu velocidad horizontal, sin lo que va a lo largo del eje), en `camera_turn_seconds`. Llegues por arriba o por abajo del eje, queda del lado del que viniste mirando hacia donde te balanceas; llegando casi quieto, mira hacia el tubo desde el lado del que te agarraste. Del tubo se sale adelante o atras por ese mismo plano, asi que **al soltarte ya mira la salida y no gira de nuevo**. *(2026-10-13, pendiente de probar jugando)*

**Girando, ademas, la camara mira el TUBO y se aleja**: el foco pasa a su eje —el jugador da vueltas dentro del cuadro— y el encuadre se abre por `camera_zoom_out`, que declara cada tubo. Las dos cosas viajan a lo largo de `spin_focus_blend_time` y **nunca cortan**. Despues del giro de enganche el stick vuelve a ser tuyo. Ver [[Camara]].

### El prisma — esquina

No es un agarre libre: es un **codo con trayectoria fija**, para doblar de un tramo al siguiente. Sirve para esquinas concretas — de subir a avanzar recto, de avanzar a bajar — y no para cualquier lado.

**La curva empieza donde entras, y con TU radio.** El prisma declara la **direccion** de salida y el sentido; el resto lo pone tu agarre. Enganchar tarde te hace el tramo que queda, no el codo entero desde el principio, y enganchar lejos del eje da un arco ancho que tambien te suelta lejos. Lo que no se negocia es **hacia donde** te escupe; **desde que punto**, si.

**No hay viaje de entrada.** El arco arranca en el cuerpo, sin snap ni acercamiento previo: enganchar no te mueve.

Al enganchar, la camara **empieza a girar** hacia casi detras de la direccion de salida, abierta 70° hacia un lateral (`camera_side_offset_degrees` del prisma; `CameraRig.snap_behind`, el mismo gesto que usan los [[Bloques|bloques de traversal]] — alla si se planta de una, porque el launch es instantaneo). El giro **no es un corte**: dura exactamente lo que dura el recorrido, asi que termina de acomodarse justo cuando el codo te suelta. Arranca desde donde este mirando y va por el camino corto, asi que venir de frente o de costado cambia **cuanto** gira, no cuanto tarda. Descubrir la salida al terminar el codo llegaria tarde para encadenar. Ver [[Camara]].

La orientacion se lee asi:

| Pieza | De donde sale |
|---|---|
| Plano de la curva | perpendicular al largo del prisma (su eje X local) |
| **Salida** | la cara **-Z local** del nodo |
| **Entrada** | esa direccion rotada `sweep_degrees` hacia atras — con los 90 de default, entras perpendicular a como salis |

`sweep_degrees` mueve la ENTRADA, nunca la salida — y ademas es el umbral por debajo del cual el presupuesto de angulo se completa con una vuelta entera (ver mas abajo).

El ritmo sale de **lo rapido que llegas**, entre `curve_speed_min` y `curve_speed_max`, igual que la velocidad de salida. Se declara en **metros por segundo, no en grados**: el prisma saca los grados dividiendo por el radio de tu agarre, y el radio entra ahi y en ningun otro lado. En grados, agarrarse en el borde de la caja recorria un arco tres veces mas largo en el mismo tiempo — quedarse **quieto** y enganchar de lejos te disparaba a 50 m/s. Medido en metros, agarrarse lejos solo compra **recorrido**: el arco es mas ancho y por eso **tarda** mas, pero se viaja igual de rapido que pegado a la pieza. Como `orbit_radius_for` nunca baja de `min_orbit_radius`, el giro tampoco se dispara pegado al eje.

### La mano la elige la CARA

La esquina es de **doble mano**, y de que lado te lleve lo decide **de que cara del prisma te agarraste**. Nada mas: no hay nada que colocar por instancia.

El prisma es un triangulo, o sea **tres caras largas — la base y las dos iguales** — y esas tres parten el aire a su alrededor **sin huecos ni solapes**. Cada cara igual es un tramo del codo. La **base cae al lado mas cercano** (se parte por su bisectriz), asi que agarrarse por atras siempre responde, y siempre hacia el tramo que tenias mas a mano.

Se resuelve con una sola pregunta (`_entry_side`): de las dos caras del recorrido, **cual mira mas hacia vos**. Eso reparte las tres solo, para cualquier `sweep_degrees` y con la pieza rotada como sea.

Las caras salen de la **malla** (`_face_normals`), no de `sweep_degrees`: el jugador elige su lado **mirando** la pieza, asi que lo que tiene que mandar es la cara que ve. Las tapas de las puntas se descartan por ser **las unicas dos caras antiparalelas** — se dan la espalda una a la otra, y las tres caras de un triangulo nunca lo son. Es un criterio de la propia malla porque el eje de la barra no sirve para distinguirlas: nada garantiza que el cuerpo entre alineado con el, y en las escenas actuales viene bastante torcido.

> [!warning] Lo que se borro
> Antes el lado lo decidian dos `Area3D` (`EntryBack` / `EntryFront`) colocadas a ojo por instancia, con su propio estirado en los tres ejes, su pintado en el viewport y un test capsula-contra-forma escrito a mano. **Colocarlas mal era la forma normal de que la esquina respondiera para el lado equivocado**, y la pieza ya tenia la respuesta encima: sus caras. Se fue todo eso, y con el el flag `bidirectional` — un interruptor que anulaba las caras contradice la pieza.

El preview dibuja la **trayectoria exacta**: el arco del codo en blanco y, en cada punta, su tramo recto de salida con la punta de flecha ya coloreada. Se rota el nodo hasta que esa curva sea la esquina que pide el nivel, sin tener que probarla jugando.

#### Enganchar desde un wall slide

Deslizando una pared (ver [[Wall Slide y Wall Jump]]) el tap ejecuta la esquina **igual que desde el piso**: no hay un modo aparte. Lo que cambia es lo que ya cambia siempre — el radio sale de donde te agarraste — mas dos cosas propias del muro:

- **Rebote de wall slide.** Enganchar desde un slide dispara el golpe visual del wall jump hacia afuera de la pared (`Player.spawn_traversal_bounce_vfx`) y corta el slide. **El impulso no se toca**: el recorrido sigue siendo el de la pieza, lo unico que se agrega es que se LEA como que rebotaste el muro. El arco ya te despega solo.
- **Vuelta extra si venis en linea con la salida.** Bajando por la MISMA pared donde termina el prisma, tu radial ya es el de salida y el presupuesto de angulo daria casi cero: sin arco que gastar, la pieza te escupiria en una recta pegada al muro. Cuando el presupuesto sale menor que `sweep_degrees` se le suma una vuelta entera, asi que el codo te despega perpendicular, barre ancho y recien ahi te suelta.
  **Menos pegado al prisma**: por dentro de `min_orbit_radius` no hay vuelta que valga la pena — de tan cerca ya estas practicamente en la salida — y la pieza vuelve a lo de siempre, te lleva a su radio y te manda por lo que quede.

Para que se pueda pedir, las **cajas de entrada tienen que cubrir el tramo de pared** por el que se desliza, no solo la boca del codo. Varias cajas por lado es lo normal.

> [!warning] La cuerda no existe
> Esta nota describia una **cuerda**: el tap desde un wall slide tendia un riel hacia el prisma, el salto elegia el radio y todo eso tenia su propio `tether_max_radius`. **Nunca se construyo** — `PlayerArmGrab` solo tiene cuelgue y orbita, y no hay ningun `tether_*` en el codigo del Brazo. Lo que si quedo es la mitad que importaba, y para todos los agarres: el radio lo pone tu enganche, no la pieza.

## La camara los muestra sola

Durante un [[Wall Slide y Wall Jump|wall slide]], la camara hace un recorrido hacia el agarre que
tenes por delante en esa misma pared: arranca detras tuyo y termina detras del objeto, con los dos
en cuadro. No hay que autorizar nada por nivel ni programar angulos muro por muro — el candidato
sale de la normal de la pared y de tu velocidad, asi que **colgar el objeto de la pared es todo el
trabajo**. Los knobs son el bloque `wall_focus_*` del `CameraTuning`; ver [[Camara]].

Para que se dispare, el interactuable tiene que estar **montado sobre la pared** por la que
deslizas (dentro de `wall_focus_plane_margin`). Uno suelto en el aire cerca del muro no cuenta.

## Helping Hand (Mano Amiga)

A diferencia de los interactuables de anclaje estático fijo (`ArmGrabPoint`, barras, prismas), las [[Helping Hand]] son apéndices dinámicos y reactivos del mundo proyectados hacia el jugador. Cuentan con percepción 3D de largo alcance (30 m), reposo orgánico aleatorio y una punta interactuable (`GreenJumpZoneTetherTip` extends `ArmInteractable`) que se extiende hacia el jugador para ofrecerse al lock-on del Brazo. Al enganchar con **L1**, ejecuta una asistencia guiada (arrastre al núcleo y disparo potenciado). Ver nodo completo en [[Helping Hand]].

## Relacionado

- [[Camara]]
- [[Brazo]]
- [[brazo-traversal|Brazo Traversal]]
- [[Helping Hand]]
- [[Impulse Area]]
- [[Bloques]]
- [[Wall Slide y Wall Jump]]
- [[Traversal]]

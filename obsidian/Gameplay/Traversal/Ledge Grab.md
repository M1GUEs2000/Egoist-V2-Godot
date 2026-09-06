---
title: Ledge Grab
tags:
  - egoist
  - gameplay
  - sistema
  - traversal
  - brazo
status: active
system_status: E2
hito: H1
---

# Ledge Grab

Agarre remoto de bordes con el [[Brazo]]. **Los bordes no se colocan**: se detectan en la geometria
del nivel, asi que cualquier filo del mundo es agarrable sin declarar nada. Un nivel nuevo trae
ledges por el solo hecho de tener paredes.

## Que cuenta como borde

`LedgeProbe` (`world/ledge_probe.gd`) lee el mundo con dos rayos contra `LAYER_WORLD`:

1. **El rayo de pared**, horizontal: da la cara y su normal (`outward`). Sin pared vertical no hay
   borde — el mismo filtro de "pared" que usa el [[Wall Slide y Wall Jump|wall slide]].
2. **El rayo del filo**, hacia abajo desde encima de la banda de altura y corrido `ledge_lip_depth`
   adentro de la pared: lo primero que golpea es el tope. Un muro mas alto que la banda arranca el
   rayo dentro del solido y no devuelve nada, asi que se descarta solo: eso es pared, no cornisa.

Ademas el candidato tiene que tener **cara donde colgarse** bajo el filo y **hueco libre** para el
cuerpo en la pose colgada (esfera de `ledge_clearance_radius`); el agarre mueve el cuerpo a mano y
no colisiona, asi que sin ese chequeo el jugador entraria en la geometria.

El tope tiene que ser plano (`ledge_top_min_flatness`): una rampa no es un borde.

### La banda va para los dos lados

La banda de altura se mide **respecto de los pies**, y su piso (`ledge_probe_min_height`) puede ser
**negativo**: ahi baja por debajo del jugador y los filos que quedan ABAJO son tan agarrables como
los de arriba. Es lo que deja engancharse a una cornisa mientras la sobrevolas en vez de tener que
mirarla desde el pozo. El cono vertical del lock-on ya era simetrico, asi que no habia nada mas que
abrir.

El filo propio no se ofrece solo: parado al borde de un acantilado, los rayos que salen por debajo
de los pies arrancan DENTRO de la plataforma y no ven su propia cara (los rayos ignoran las caras
traseras). Lo que se detecta abajo es siempre otra geometria.

Ensanchar la banda pide subir `ledge_probe_samples`: lo que decide si un filo fino se engancha o se
cuela entre dos rayos es la **separacion** entre muestras, no cuantas son.

### Y tiene que seguir estando ahi

El agarre **congela un punto del espacio**, asi que todo lo que se mueva o desaparezca miente. Un
filo asi no se corrige para que el agarre lo siga: directamente **no es candidato**
(`LedgeProbe._is_anchorable`). Quedan afuera:

- Cualquier `Platform` con `enable_move`, `enable_spin` o `enable_fall` — entre ellas las
  [[Plataformas Moviles]] y las [[Plataformas Caedizas]]. Colgarte de una te dejaba pegado al aire
  que ella dejo atras. Una `Platform` con los tres apagados **si** es agarrable: es geometria quieta.
- Cualquier `RigidBody3D`: si la fisica lo puede empujar, no es anclaje.
- Todo lo que viva en un solo mundo — un `WorldMembership` hijo con `mode` distinto de `BOTH`. Al
  cambiar de mundo desaparece y te deja colgado de nada (ver [[World Switch]]).

El filtro vive en `_resolve_lip`, que es por donde pasan **todos** los caminos: el barrido del
marcador, el sondeo del columpio y cada paso del shimmy.

## Hacia donde se busca

El barrido no sale del forward del cuerpo sino de la **mira** (`Player.aim_forward`), que se inclina
con el rumbo: deslizando una pared apunta hacia donde te dirigis de verdad, caida incluida, asi que
al bajar el volumen baja con vos. El cuerpo no puede inclinarse —la capsula de colision y el
`Hurtbox` cuelgan de el— y por eso la mira existe aparte: es una direccion, no una rotacion. Fuera
del slide la mira y el forward son lo mismo.

El volumen se **rota rigido** con ella: se arma un marco pegado a la mira, con su lateral y su
vertical propios, y tanto los rayos como los filtros se miden ahi. Asi conserva su forma en vez de
ladearse o angostarse al inclinarse. La banda de altura del filo **viaja con el rayo** —se mide desde
donde el rayo toco la pared y no desde los pies—, de modo que baja junto con la mira sin ensancharse.

### El cono normal y la semiesfera de pared

Son **dos volumenes distintos**, cada uno con sus knobs en `ArmTuning`:

| | Cuando manda | Forma |
|---|---|---|
| **Cono** (`ledge_lock_*`) | En el piso y en el aire. Y **siempre** para los [[brazo-interactuables\|interactuables]]. | Aperturas horizontal y vertical topadas en 90 grados. Abanico de `ledge_scan_rays` en un solo eje, con `ledge_probe_samples` alturas de origen. |
| **Semiesfera** (`wall_ledge_lock_*`) | Deslizando una pared. | Aperturas que **pasan de 90** y llegan a 180: en 90/90 es todo lo que tenes por delante, mas alla se cierra hacia atras. Abanico en **los dos ejes** (`wall_ledge_scan_rays` x `wall_ledge_scan_rings`) y una sola altura de origen, porque el barrido vertical ya cubre ese trabajo. |

La semiesfera existe porque pegado al muro el rumbo cambia rapido y el filo que queres suele quedar
muy abierto respecto de donde apuntas. Cada apertura se lee en su propio plano contra la profundidad
de la mira, que es lo que la deja pasar del cuarto de vuelta.

Y no eligen igual. En el cono gana el mas centrado **en horizontal**; en la pared gana, por default,
el mas alineado con tu rumbo, medido en **3D**. La diferencia importa porque un filo justo encima no
se aparta nada a los costados: con la medida horizontal da casi cero por mas que este a 90 grados de
elevacion, y le gana siempre al que tenes en diagonal al frente, que es el que ibas a agarrar.
`wall_ledge_lock_vertical_bias` estira lo que un candidato se aparta en vertical antes de medir, asi
que subirlo hunde todavia mas a los de arriba y abajo. No cambia QUE filos entran —eso lo deciden
las aperturas—, solo cual gana.

### Pegado al muro el alcance se CAMINA

Los rayos del barrido no pueden traer un filo lejano de la pared que estas deslizando, y no es
cuestion de subirlos: `side` es **exactamente la normal del muro** (la mira vive en el plano de la
pared, asi que `aim × UP` da la normal), o sea que el abanico tiene sus polos sobre ella y lo que un
rayo entra al muro es `|sin θ|`, con θ moviendose de a un paso angular. Llegar a un filo a `reach`
sobre esa misma pared pide un rayo a menos de `asin(radio / reach)` grados del paralelo, y con la
apertura **abierta** —que es justamente para lo que existe la semiesfera— ninguno cae ahi: todos
entran de golpe y mueren contra el muro a un metro tuyo, devolviendo siempre el filo de encima.

Por eso el alcance se **camina**: `wall_ledge_lock_reach_bias` corre el agarre a lo largo del filo
que el barrido encontro, en pasos de `LedgeProbe.step_along` —el mismo sondeo del shimmy—. En 0% el
agarre se queda donde lo dejo el barrido, que pegado a un muro es siempre el filo de justo encima; en
100% se va al punto mas lejano de ese borde que el brazo todavia alcance.

Se camina **hacia donde vas**: el lado lo elige la tangente del filo contra tu rumbo, porque el borde
de atras esta igual de lejos y no te sirve. Al heredar `step_along` hereda el shimmy entero — sigue
la geometria real, dobla esquinas dentro de `ledge_shimmy_max_turn_degrees` y se planta donde el
borde se termina. El recorrido corta ahi o cuando el paso siguiente ya se sale de
`wall_ledge_lock_max_range`.

> [!important] Lo que encuentra filos es la DENSIDAD, no la apertura
> Los rayos se reparten sobre TODA la apertura, asi que abrirla sin subir los rayos deja huecos de
> decenas de grados y termina detectando **menos** que un volumen chico. Mover
> `wall_ledge_lock_half_angle` pide mover `wall_ledge_scan_rays` con el. Referencia: el cono normal
> barre con un rayo cada 9 grados. El costo es el producto ancho x alto.

### Con el muro empujando, el brazo rinde mas

Mientras el muro te esta LANZANDO —impulsando por una `WallImpulseSurface`, o deslizando con el
sprint puesto— el Brazo se estira. `PlayerWallSlide.is_boosted` es la condicion, y
`wall_boost_bonus_percent` (50% por default) le entra a **tres cosas a la vez**:

- el **alcance** de la semiesfera de pared, tanto para filos como para [[brazo-interactuables|interactuables]];
- la **velocidad** de la cuerda;
- su **aceleracion**.

Las tres cuentan lo mismo desde el lado del jugador: venis lanzado, tenes menos tiempo para elegir a
que engancharte y menos todavia para que la cuerda llegue. Por eso es **un solo knob** y no tres con
numeros propios, y por eso las dos situaciones (impulso y sprint) son una sola condicion.

`is_boosted` implica estar deslizando: despegado del muro no hay nada que potenciar, y sin esa base
el salto del columpio —que deja la maquinaria viva pero ya te tiene en el aire— seguiria contando.

> [!note] El bono de la cuerda se CONGELA al lanzarla
> `_reach_boost` se captura en `_begin_reach` y no se recalcula. La cuerda salio rapida, llega
> rapida: recalcularla la haria frenar en pleno vuelo al despegarte del muro, justo cuando el
> jugador ya no puede hacer nada al respecto.

`debug_wall_lock_dome` dibuja la semiesfera en azul y `debug_lock_cone` el cono en fucsia, los dos
con sus aperturas y su alcance. La semiesfera se pinta **VERDE** mientras el bono esta activo, y con
el alcance ya multiplicado: lo que se ve es el volumen que de verdad esta midiendo. El de pared se ve
**siempre**, tambien fuera del slide, para poder tunearlo sin estar pegado a un muro; ojo entonces
con que solo MIDE deslizando.

## Flujo jugable

Hay **dos entradas** y dan cosas distintas: desde el aire, el viaje recto de abajo; **desde un wall
slide, el columpio** (ver [[#Columpio desde el wall slide]]).

1. `PlayerArm` barre el volumen que corresponda y se queda con el filo mas centrado.
2. Un circulo fucsia procedural marca el punto de agarre.
3. Al pulsar `arm_attack` (L1), `PlayerArmGrab` toma autoridad total y te lleva hasta la pose
   colgada. El `VfxTether` del Brazo une el borde con el torso durante todo el agarre.
4. El stick se proyecta sobre la tangente para recorrer el borde.
5. Salto + stick contra la pared trepa, **desde cualquier punto del borde**.
6. Saltar en otra direccion suelta con `PlayerWallSlide.launch_from_support` al 80% de potencia.

La prioridad del tap queda: enemigo -> `ArmInteractable` en area -> borde en cono/rango ->
bloque verde de traversal.

## Al filo que esta ABAJO no te colgas: te empuja

Colgarse es para los filos a los que hay que **subir**. Si el borde esta por debajo tuyo ya lo estas
sobrevolando, y bajar a colgarte para despues trepar deshace el camino que ya tenias hecho.

Ahi el agarre no es un agarre: es un **empujon**. El brazo te tira UNA vez, en el momento del
apreton, y desde ahi volas por tu cuenta con la gravedad y el control de siempre. No hay modo, no
hay autoridad, no hay cuerda y no hay trayecto —por eso tampoco hay tether que dibujar—. Es un
jalon, no un teleport: **el aterrizaje no esta garantizado**, y quedarse corto o pasarse de largo
son resultados validos y no bugs.

> [!important] Es un gesto AEREO
> Con los pies en el piso, un filo a tu altura o mas abajo **ni se ofrece**: no lo marca el circulo y
> no se agarra. Tirarte de un borde estando parado al lado no es traversal, es caerte. El filtro
> vive en `LedgeProbe.scan`, o sea en el barrido del lock-on, justamente para que el marcador y el
> agarre digan lo mismo.

Estando en el aire, va el empujon si el filo esta **a tu altura o por debajo**. `ledge_hop_max_rise` decide cuanto puede
asomar sobre tus pies y todavia contar como "a tu altura": hasta ahi le pasas por encima, y mas
arriba que eso hay que subir de verdad y vuelve a ser el cuelgue de siempre.

### La fuerza es la que SUPERA el borde, no la que aterriza en el

Sale a `ledge_hop_angle` grados hacia arriba, siempre, vengas de donde vengas: la inclinacion es el
gesto y no depende de nada. La FUERZA se despeja del tiro parabolico que aterrizaria justo pasando
el filo, con la gravedad real del jugador, y `ledge_hop_overshoot_percent` le suma el margen para
**pasarlo en vez de rozarlo**. Por eso escala sola con la distancia sin que nadie la calibre: un
borde lejano jala mas que uno cercano porque cruzarlo cuesta mas.

| Knob (`ArmTuning`) | Que decide |
|---|---|
| `ledge_hop_angle` | Con cuantos grados hacia arriba sale el jalon. Fijo. |
| `ledge_hop_overshoot_percent` | Cuanto se pasa del minimo que alcanza el borde. 100 lo roza —te podes quedar colgando del canto—; de ahi para arriba lo supera con margen. |
| `ledge_hop_max_rise` | Cuanto puede asomar el filo sobre tus pies y todavia contar como "a tu altura". En 0 solo cuentan los estrictamente por debajo. |
| `ledge_hop_max_speed` | Techo de la rapidez del jalon. Recorta la FUERZA DEL BRAZO antes de sumarla, no el resultado: pasado cierto punto el borde deja de cruzarse de una, y eso es lo que le pone un limite util al alcance. |

Un borde **a tu altura y pegado** puede quedar por encima de la recta que sale con el angulo: ahi la
inclinacion no da para alcanzarlo y la cuenta se iria a infinito. Ese caso sale como **jalon a
fondo** —con todo, y el techo de rapidez decide cuanto es todo—, que es la respuesta honesta: el
brazo tira lo que puede.

> [!important] El objetivo es cruzar, no aterrizar en un punto
> La cuenta apunta a **superar el borde**. No decide donde caes, y no hay que confundir las dos
> cosas: es la diferencia entre un empujon con intencion y un riel.

De donde sale la imprecision, entonces: el jalon **se suma** a lo que ya traias y despues nadie lo
corrige. Llegar con viada y jalar da mas que jalar parado, asi que el mismo borde desde el mismo
lugar te deja en sitios distintos segun como llegaste. Por eso no pasa por `Player.bump`, que pisa
el momentum a proposito — ese contrato es de los [[Bloques]], que prometen una distancia y tienen
que entregarla vengas como vengas. El techo global del momentum sigue mandando, asi que encadenar
jalones no acumula infinito.

Un filo que cae justo debajo de los pies no tiene distancia horizontal y por lo tanto no tiene hacia
donde empujar: ese caso lo atiende el viaje recto de siempre.

## El viaje al filo, y como se corta

El viaje se mide por **velocidad**, no por tiempo: arranca a `ledge_snap_speed` y acelera con
`ledge_snap_acceleration` hasta que el paso del frame se pasaria del destino. Por eso un filo lejano
tarda mas que uno cercano en vez de llegar todo en el mismo tiempo, y la rapidez con la que llegas
es la misma sin importar de donde saliste.

Mientras el viaje dura se puede **cortar** con salto, dodge o `arm_attack` de nuevo. Cortar no es
frenar: ya no vas al filo, pero la velocidad y la direccion con las que ibas hacia el pasan a ser tu
impulso (`cancel_ledge_snap`). Saltar y dodgear salen **hacia donde ibas** y no hacia donde apunta el
stick, y por `ledge_snap_cancel_lock_time` el stick no redirige: la direccion ya la eligio el
trayecto. El salto suma su empuje frontal encima; `ledge_snap_cancel_speed_percent` decide cuanto del
viaje te llevas.

Es la unica ventana de cancelacion. Una vez colgado manda el borde: saltar es trepar o rebotar.

## Columpio desde el wall slide

Llegando **deslizando**, el filo deja de ser un destino y pasa a ser un **eje**: no viajas hacia el
punto, giras alrededor de el como si te agarraras de una cuerda. El wall slide **no se corta** — lo
unico que cambia es hacia donde apunta su rumbo, asi que rampa, freno y wall jump siguen siendo los
de siempre (ver [[Wall Slide y Wall Jump]]).

El rumbo se recalcula cada frame como la **tangente al filo** desde donde estas parado, en el plano
de la pared, conservando el lado hacia el que ya ibas. El pivote es el `anchor` del filo, asi que la
cuerda cuelga DEL punto: el arco arranca **bajando** y recorre largo antes de subir. Esa vuelta larga
es la gracia — no es un atajo hacia la cornisa, es lo que te lleva hasta ella.

El arco es **puro**: la caida acumulada se descarta mientras dura. Sumarla deformaba el circulo, y
como un radio grande hace un arco largo, la caida crecia hasta arrancarte de la vuelta justo en los
agarres mas lejanos.

### La rapidez sale de un rango absoluto

Igual que la rampa del slide, y por la misma razon (ver [[Wall Slide y Wall Jump]] > Por que rangos
absolutos): **la rapidez con la que llegas elige el punto dentro del rango, no se suma**.

| Knob (`ArmTuning`) | Que decide |
|---|---|
| `ledge_swing_speed_min` | Llegando lento. Es tambien el PISO por debajo del filo. |
| `ledge_swing_speed_max` | Llegando a tope: la vuelta larga. |
| `ledge_swing_speed_threshold` | Con que rapidez de entrada ya cuenta como CORRER y sale pleno. Por debajo se interpola hacia el minimo: eso es llegar deslizandose. |

### Arriba y abajo del filo son dos reglas distintas

- **Por debajo**: la cuerda SOSTIENE. La rapidez no baja del piso, asi que la vuelta no se muere a
  mitad de camino y podes recorrer la pared todo lo que el muro de.
- **Por encima**: la cuerda deja de sostener. Se abre la fase de caida del slide y la rapidez se
  drena; cuando llega al piso, el columpio entrega el **viaje recto de siempre** hacia el filo. Por
  eso se llega **siempre**: el arco que no alcanza la cornisa termina en el agarre normal igual.

### Saltar sin soltar la cuerda

El wall jump **funciona colgado**, y es el truco central del columpio: te despega del muro de
verdad, pero la cuerda no se suelta. Ese empuje hacia afuera deja de ser un alejarse y se convierte
en giro — **el plano del arco deja de ser la pared y pasa a contener el salto**, asi que terminas
pasando POR ENCIMA del punto en vez de alejarte de el. La cuerda no se estira: de la velocidad
resultante se descarta lo que va a lo largo de ella y sobrevive solo lo que gira.

El angulo es **fijo** (`ledge_swing_jump_angle`, 60 grados), no el del rebote normal: salis igual
vengas como vengas. Se mide desde la cara de la pared igual que el wall jump — 90 es perpendicular
puro, para atras y nada mas; por debajo la salida se reparte entre alejarse del muro y seguir el
rumbo que llevabas, asi que sale mas rasante y el arco queda mas volcado hacia donde ibas.

La rapidez del arco decide con cuanta FUERZA salis, **nunca hacia donde**: se suma a la potencia del
tuning sobre la misma direccion, y `ledge_swing_jump_power_percent` escala el total. Sumarla como
vector hacia que el giro te torciera la salida y el angulo terminaba dependiendo de la velocidad.

Antes de salir hay una **pausa clavado contra el muro** (`ledge_swing_jump_pause`): la cuerda ya se
tenso pero todavia no te llevo. Es el golpe de lectura del despegue; en cero el salto sale
instantaneo y se pierde.

La **camara no acompaña el arco**. Mientras la cuerda te sostenga se queda donde estaba: el arco da
vueltas, y cualquier encuadre que lo persiga gira con el — seguirlo se leia como que la camara nunca
terminaba de encuadrar nada, y plantarla en la salida del salto tapaba el resto del recorrido.
Colgado, el rumbo cambia todo el tiempo y no hay una direccion que valga la pena mostrar.

Esa direccion recien existe **al soltarte**, y ahi la camara hace su unico movimiento del columpio:
se planta en el lado opuesto a la tangente con la que salis (`ledge_swing_exit_camera_offset` decide
cuanto le falta para quedar exactamente atras, y `ledge_swing_exit_camera_seconds` en cuanto llega —
el giro es **gradual**, se reparte a lo largo del vuelo en vez de plantarse de golpe),
asi ves el vuelo alejarse. Despues no sigue nada: el stick vuelve a mandar de inmediato (ver
[[Camara]]).

Saltar **te saca del estado de wall slide**: pasas a contar como aereo aunque el arco siga corriendo
(la camara y todo lo que consulta `is_sliding` lo necesitan). El arco es la maquinaria, no el estado.

### La pared es la unica condicion del entorno

Mientras el eje viva, **nada del entorno corta el slide**: ni perder el contacto, ni rozar el piso,
ni cuanto te alejaste del filo (el rango de lock-on solo elige el borde al apretar; durante el
columpio nadie lo consulta). Esa excepcion vive arriba de todo en `update_after_move`, y el
aterrizaje de `Player` la respeta.

La unica excepcion a la excepcion es **quedarse sin muro**, y solo por debajo del filo: ahi te
soltas aunque sigas apretando, y salis con el rumbo que el arco te dejo puesto. Habiendo saltado
esto **no corre**: ya te despegaste a proposito y lo unico que te sostiene es la cuerda, asi que
perder el muro es el objetivo y no el final. Se pregunta con un
**rayo** y no con el contacto fisico — el arco se despega y se vuelve a acercar todo el tiempo, asi
que medirlo por contacto lo cortaba en cada micro-separacion. Lo que importa es si el muro TODAVIA
ESTA, no si lo estas tocando.

### Pasarte del filo te suelta solo

Colgado y **por encima** del punto, cruzar su **vertical** te suelta aunque sigas apretando: ahi ya
no colgas de el, le estas pasando por arriba, y no queda nada que te sostenga. No es una altura: es
la horizontalidad del agarre. `ledge_swing_release_margin` decide cuanto tenes que pasarte.

La vertical se cruza **dos veces** por vuelta y la de abajo **no cuenta a proposito**: ese es el
fondo del arco, justo el tramo donde la cuerda si tira para arriba. Sin esa condicion el columpio se
moria en el primer medio arco.

### La soltada conserva la trayectoria

La suelte el boton o el propio arco, **salis exactamente por donde ibas girando**. No hay angulo de
salida que corrija nada: la tangente ya es la trayectoria que veias, y torcerla se leia como un
tiron justo al salir. Lo unico que toca la salida es `ledge_swing_exit_speed_max`, y solo el modulo.

El vuelo se le **entrega al cuerpo** como momentum, no se deja en el slide: si estas en el aire o se
acabo el muro, el slide se corta al terminar el frame y con el moria la velocidad del arco. Sin ese
traspaso la soltada se leia como haber soltado el boton — te quedabas sin nada justo al salir.

### El lock-on se clava mientras dura

Colgado de la cuerda el marcador **no se re-escanea**: se queda en el filo que agarraste hasta que
lo sueltes. El arco te pasea por medio nivel, asi que el candidato mas centrado cambia todo el
tiempo y el circulo terminaba señalando una cornisa que no era la tuya.

## El agarre se sostiene, el cuelgue no

El boton (`arm_attack`) se **mantiene apretado** durante las dos formas de viajar al filo, y soltarlo
corta el trayecto conservando la direccion:

| Estado | Soltar el boton |
|---|---|
| Columpio | Corta el eje: salis por la tangente en la que ibas girando, con el tope de salida puesto si habias saltado. |
| Viaje recto | `cancel_ledge_snap`: salis con el trayecto puesto como impulso. |
| **Colgado del filo** | **Nada.** Ya te agarraste; el boton deja de importar. |
| **Empujon al filo de abajo** | **Nada.** Es un impulso instantaneo: cuando soltas ya paso. |

Que el cuelgue NO se sostenga es a proposito: agarrarse es la ejecucion, quedarse agarrado no tiene
por que cobrar un boton apretado. La trepada tampoco entra — una vez que arranco es automatica. El
empujon al filo de abajo no entra por otra razon: no dura, asi que no hay nada que sostener.

## El recorrido no tiene largo

Cada paso lateral vuelve a sondear el filo un poco mas alla (`LedgeProbe.step_along`). Por eso el
recorrido **sigue la geometria real**: dobla esquinas mientras el giro entre en
`ledge_shimmy_max_turn_degrees` y sube o baja escalones dentro de `ledge_shimmy_height_tolerance`.

El **extremo** es simplemente el primer paso donde el sondeo no encuentra borde: el cuerpo no
avanza mas. No hay margen de punta que configurar porque no hay puntas declaradas.

Esa misma ausencia de puntas es lo que mueve la trepada al stick: sin "final del recorrido" al que
apuntar, lo que decide trepar es empujar contra la pared (`ledge_climb_input_threshold`), que es lo
que el jugador ya hace.

## Autoridad y salida

`PlayerArmGrab` incorpora `LEDGE` y `LEDGE_CLIMB`; no existe un segundo motor de agarre. Mientras
uno de esos modos corre, `Player._physics_process` suspende locomocion, gravedad, dash y wall slide
por el mismo gate que ya usan cuelgue y orbita. El nodo del que se cuelga es el **collider de la
pared**: si desaparece, el agarre se suelta. Stun y respawn llaman `release()` y cortan el tether.

El climb no comprueba espacio libre en su destino: es el mismo contrato de recorrido libre que
tienen `Mover` y los otros agarres del Brazo.

## Tuning

Todo vive en `ArmTuning`, en estos grupos:

| Grupo | Que decide |
|---|---|
| Ledges: lock-on | Alcance del cono (`ledge_lock_max_range`), sus dos aperturas, rayos del abanico, tamaño/brillo/offset del circulo. |
| Ledges: lock-on en pared | El volumen que manda deslizando: alcance propio, las dos aperturas (hasta 180), el sesgo vertical del desempate, los rayos de sus dos ejes, cuanto corre el agarre por el filo hacia adelante (`wall_ledge_lock_reach_bias`), el bono con el muro empujando (`wall_boost_bonus_percent`) y el dibujo azul/verde. Ver [[#El cono normal y la semiesfera de pared]] y [[#Pegado al muro el alcance se CAMINA]]. |
| Ledges: que cuenta como borde | Banda de altura del filo respecto de los pies (el piso en negativo alcanza los filos de abajo), muestras de altura, profundidad y margen del rayo del filo, planitud del tope, hueco para el cuerpo. |
| Ledges: cuelgue y recorrido | Caida, separacion de la pared, velocidad lateral, velocidad y aceleracion del viaje, angulo y gravedad del arco hacia un filo de abajo, tolerancias de giro y altura del shimmy, 80% del wall jump, y los cuatro knobs del columpio de abajo. |
| Ledges: cancelar el viaje | Cuanto del trayecto te llevas al cortarlo y cuanto tarda el stick en volver a mandar. |
| Ledges: trepada | Umbral del stick, destino (adentro y arriba) y duracion. |

El salto del columpio agrega cuatro:

| Knob (`ArmTuning`) | Que decide |
|---|---|
| `ledge_swing_jump_angle` | Angulo de salida, en grados desde la cara de la pared. 90 = perpendicular puro; por debajo reparte entre alejarse y seguir el rumbo. |
| `ledge_swing_exit_camera_offset` | Cuanto le FALTA a la camara para quedar exactamente en el lado opuesto al rumbo, al SOLTARTE. En 0 queda justo atras. Es lo unico que la camara hace por el columpio. |
| `ledge_swing_exit_camera_seconds` | En cuantos segundos llega a ese encuadre. Es lo unico que separa el acompañamiento del corte: en 0 se planta de una y se lee como un tiron. |
| `ledge_swing_jump_power_percent` | Con cuanta fuerza salis. Escala la trayectoria ENTERA —empuje del wall jump y velocidad del arco por igual— asi que baja la potencia sin torcer el angulo. |
| `ledge_swing_jump_pause` | Cuanto te quedas clavado contra el muro antes de salir. |
| `ledge_swing_release_margin` | Cuanto tenes que pasarte del filo, en metros horizontales, para que se suelte sola. |
| `ledge_swing_exit_speed_max` | Techo de la rapidez de salida. El arco junta mas de lo que conviene soltar. |

## VFX

El circulo usa `visual/ledge_lock_marker.gdshader`: base ancha + highlight pulsante en un solo quad
billboard, `blend_mix`, sin samplers ni luces. Durante el agarre se reutiliza `VfxTether.configure_arm`
con `World.COLOR_ARM_INTERACT`; no hay un efecto paralelo.

## Verificacion

El columpio vive en `PlayerWallSlide` y no en `PlayerArmGrab`, justamente porque el slide no se
corta: es un rumbo distinto del mismo sistema, no un modo de agarre nuevo.

`tools/check_arm_ledge.gd` vigila la geometria que el agarre deriva del filo (pose colgada, circulo,
trepada, tangente), el alcance del cono, la salida al 80% y que el shimmy siga re-sondeando.

Fuera del script quedan el salto colgado, la soltada automatica al pasarte del filo, el filtro de
filos inestables y el paseo del agarre por el borde (`wall_ledge_lock_reach_bias`): todos piden
fisica, nivel cargado y ojo, asi que se aprueban jugando. El sistema queda E2 hasta validar el viaje
y su cancelacion, el recorrido lateral, las esquinas y la trepada.

## Relacionado

- [[Traversal]]
- [[Camara]] — el arco saltado usa el encuadre del viaje colgado
- [[brazo-traversal|Brazo Traversal]]
- [[Wall Slide y Wall Jump]] — el columpio es un rumbo suyo, y su wall jump es el que sale colgado
- [[Plataformas Moviles]] y [[Plataformas Caedizas]] — filos que se mueven, y por eso no agarrables
- [[VFX]]

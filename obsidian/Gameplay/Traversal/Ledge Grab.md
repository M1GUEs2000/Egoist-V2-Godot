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
cuerpo en la pose colgada (esfera de `ledge_clearance_radius`); el detector descarta asi poses bloqueadas antes de ofrecer el borde. La trepada tambien
resuelve colisiones de capsula durante el recorrido.

El tope puede subir o bajar detrás de una cara casi vertical. `ledge_top_min_flatness` limita
la pendiente del tope a unos 45° con el valor actual (0,7). Una rampa continua sin cara de
cuelgue queda fuera. El anclaje y la banda de altura se calculan en la intersección de la pared
con el plano superior, aunque el rayo haya medido el tope unos centímetros más adentro.

### Encima del filo tiene que haber lugar

Un filo con algo **justo encima** —un objeto apoyado en el borde, una viga, un techo bajo— no es un
filo. `LedgeProbe._has_headroom` apoya una caja sobre el tope: sale un poco hacia afuera de la pared
(donde van los brazos), entra `ledge_headroom_depth` (0,3 m) hacia adentro y tiene
`ledge_headroom_height` (0,5 m) de alto. La base de la caja y el origen de los rayos acompañan
la pendiente local. Si algo de `LAYER_WORLD` ocupa ese espacio, se descarta. Es una caja y
no un rayo para que tampoco se cuele lo fino. Es lugar **para las manos**, no para pararse: bajo un
techo alto igual podes colgarte y recorrer, y el "no quepo" de la trepada sigue igual. En 0 de alto no
se chequea. *(2026-11-23, aprobado jugando)*

> [!warning] Los niveles de Blender colisionan con TRIMESH
> `ConcavePolygonShape3D` es una cascara sin "adentro": una caja que queda **entera dentro** de una
> roca no la toca, y los rayos no ven sus caras traseras (`backface_collision` viene apagado). Por
> eso la caja sola no alcanzaba y el filo bajo una roca apoyada seguia contando. Se suman dos rayos
> de caras delanteras por punto: uno hacia **arriba** (el piso de lo que hay encima; mas cerca que el
> alto pedido = no entra) y otro hacia **abajo** desde ahi hasta el filo: si pega en un techo sin
> haber cruzado un piso, el filo esta **dentro** de un solido. Ver `LedgeProbe._has_headroom`.

Lo que se apoya **al ras** del borde no anula nada: su tope pasa a ser el filo (un escalon mas alto),
igual que una losa que asoma por encima.

### El rayo del filo sigue buscando

Lo primero que toca el rayo del filo al bajar puede no ser el filo: un techo inclinado, una viga, algo
que esta encima. Antes eso descartaba la pared entera. Ahora, si ese tope no sirve (demasiado inclinado, fuera de
la banda, sin lugar encima, sin pared o hueco para colgarse), el rayo **sigue bajando desde ahi** y
prueba el tope de abajo, hasta `LedgeProbe.LIP_MAX_TRIES` (4) veces. La banda no cambia: el Brazo
sigue buscando filos muy arriba y muy abajo. Verificacion: `tools/check_ledge_headroom.gd` por
`game_eval` (muro liso, roca o losa encima, rampa flotante, filo en subida y bajada, pendiente
demasiado fuerte y techo bajo sobre una subida), cada
caso con colision convexa y trimesh, y medido directo y con el barrido real de la caja del lock-on.

### La banda va para los dos lados

La banda de altura se mide **respecto de los pies** y puede bajar por debajo de ellos: los filos que
quedan ABAJO son tan agarrables como los de arriba. Es lo que deja engancharse a una cornisa mientras
la sobrevolas en vez de tener que mirarla desde el pozo.

En el piso y en el aire la banda **es la altura de la caja del lock-on**: de `ledge_lock_box_bottom`
(negativa = por debajo de los pies) a `ledge_lock_box_bottom + ledge_lock_box_height`. Deslizando una
pared manda la banda propia de ese volumen, `ledge_probe_min_height` / `ledge_probe_max_height`.

El filo propio no se ofrece solo: parado al borde de un acantilado, los rayos que salen por debajo
de los pies arrancan DENTRO de la plataforma y no ven su propia cara (los rayos ignoran las caras
traseras). Lo que se detecta abajo es siempre otra geometria.

Agrandar la caja hacia arriba pide subir `ledge_probe_samples`: lo que decide si un filo fino se
engancha o se cuela entre dos rayos es la **separacion** entre muestras, no cuantas son.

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

En el piso y en el aire el volumen es una **caja** plantada en los pies y girada con el **frente
horizontal del cuerpo** (`LedgeProbe.lock_box_forward`): apunta siempre adonde mira el jugador, no
se inclina ni sigue a la camara. Ver [[#La caja normal y la semiesfera de pared]].

Deslizando una pared el barrido sale de la **mira** (`Player.aim_forward`), que se inclina con el
rumbo: apunta hacia donde te dirigis de verdad, caida incluida, asi que al bajar el volumen baja con
vos. El cuerpo no puede inclinarse —la capsula de colision y el `Hurtbox` cuelgan de el— y por eso la
mira existe aparte: es una direccion, no una rotacion.

La semiesfera se **rota rigido** con ella: se arma un marco pegado a la mira, con su lateral y su
vertical propios, y tanto los rayos como los filtros se miden ahi. Asi conserva su forma en vez de
ladearse o angostarse al inclinarse. La banda de altura del filo **viaja con el rayo** —se mide desde
donde el rayo toco la pared y no desde los pies—, de modo que baja junto con la mira sin ensancharse.

### El marcado no tiembla con los rayos

El barrido corre cada frame y el punto que devuelve se corre de a centimetros al moverte. El lock-on
**se queda con el filo que ya tenia marcado** mientras el barrido nuevo caiga a menos de
`ledge_lock_hold_distance` (0,5 m por default) de el; recien cuando el punto se movio mas que eso,
salta al nuevo. Marcador y agarre leen el mismo filo sostenido (`PlayerArm._nearest_ledge`). En 0
sigue cada frame.

Y si el barrido se queda **sin candidatos**, el ultimo filo sigue lockeado durante
`ledge_lock_grace_duration` (1,5 s por default): salirse un instante del volumen no borra el
circulo. Si aparece otro filo antes, manda ese; pasada la gracia sin nada, se suelta.

### La caja normal y la semiesfera de pared

Son **dos volumenes distintos**, cada uno con sus knobs en `ArmTuning`. Los dos valen igual para
filos y para [[brazo-interactuables|interactuables]]:

| | Cuando manda | Forma |
|---|---|---|
| **Caja** (`ledge_lock_box_*`) | En el piso y en el aire. | Rectangular, plantada en los pies y girada con el frente del cuerpo. Rayos **paralelos** hacia adelante desde una grilla de `ledge_scan_rays` carriles a lo ancho por `ledge_probe_samples` alturas, cada uno tan largo como la caja. |
| **Semiesfera** (`wall_ledge_lock_*`) | Deslizando una pared. | Aperturas que **pasan de 90** y llegan a 180: en 90/90 es todo lo que tenes por delante, mas alla se cierra hacia atras. Abanico en **los dos ejes** (`wall_ledge_scan_rays` x `wall_ledge_scan_rings`) y una sola altura de origen, porque el barrido vertical ya cubre ese trabajo. |

Las medidas de la caja (`.tres` actual):

| Knob | Valor | Que es |
|---|---|---|
| `ledge_lock_box_width` | 6 m | Ancho total, mitad a cada lado del jugador |
| `ledge_lock_box_length` | 8 m | Largo hacia adelante, desde los pies |
| `ledge_lock_box_height` | 9,05 m | Alto, desde la base |
| `ledge_lock_box_bottom` | -3,05 m | Donde arranca la base respecto de los pies |

En la caja gana el filo **mas centrado a lo ancho**. Como los carriles de los costados salen a metros
del jugador y pueden arrancar detras de una pared que tiene al lado, un filo solo se ofrece si hay
**linea de vista** desde donde nace la cuerda hasta su marcador (`LedgeProbe._sight_blocked`). Un
interactuable entra con que la caja **roce** su caja (`LedgeProbe.lock_box_touches`). *(2026-10-01,
reemplaza al cono `ledge_lock_max_range` / `ledge_lock_half_angle` / `ledge_lock_vertical_half_angle`;
pendiente de probar jugando)*

La semiesfera existe porque pegado al muro el rumbo cambia rapido y el filo que queres suele quedar
muy abierto respecto de donde apuntas. Cada apertura se lee en su propio plano contra la profundidad
de la mira, que es lo que la deja pasar del cuarto de vuelta.

Y no eligen igual. En la caja gana el mas centrado **a lo ancho**; en la pared gana, por default,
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
> `wall_ledge_lock_half_angle` pide mover `wall_ledge_scan_rays` con el. El costo es el producto
> ancho x alto.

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

`debug_wall_lock_dome` dibuja la semiesfera en azul, con sus aperturas y su alcance, y
`debug_lock_box` las doce aristas de la caja en fucsia. La semiesfera se pinta **VERDE** mientras el
bono esta activo, y con el alcance ya multiplicado: lo que se ve es el volumen que de verdad esta
midiendo. Los dos se ven **siempre** con su interruptor prendido, para poder tunearlos en cualquier
lado; ojo entonces con que la semiesfera solo MIDE deslizando y la caja solo fuera de la pared.

`debug_scan_rays` dibuja los **rayos** de los tres volumenes a la vez —caja en fucsia, semiesfera en
azul, caja del tap en naranja—, grabados mientras se tiran (`LedgeProbe.cast`), no recalculados: cada
rayo llega hasta donde golpeo en color pleno, y los que no tocan nada se ven apagados. Incluye los de
apoyo (tope, pared de cuelgue, linea de vista, caminata del alcance) y barre los tres volumenes aunque
mande uno solo, asi que cuesta rayos de mas: es solo para tunear.

## Bloques de traversal

Un [[Bloques|bloque de traversal]] tambien es un filo, aunque no tenga colision: su **cintura** (el
anillo de su parte mas ancha) es un borde del que te colgas con el Brazo. No lo trae el barrido de
rayos — lo marca el lock-on de los [[brazo-interactuables#Bloques de traversal|interactuables]] —,
pero una vez que la cuerda llega es un `LedgeProbe` mas: `BlockLedgeProbe`
(`world/blocks/block_ledge_probe.gd`). Por eso hereda el agarre entero (impulso, cuerda, captura,
shimmy, dash a la cuerda, soltar L1) sin una rama nueva en `PlayerArmGrab`.

Lo que cambia, y solo para estos filos:

| | Filo del mundo | Cintura de un bloque |
|---|---|---|
| De donde sale | Rayos contra `LAYER_WORLD` | La forma del bloque (`TraversalBlock.ring_point`), respetando escala y giro |
| Shimmy | Re-sondea; se corta donde se acaba el borde | Camina el anillo por angulo y **da la vuelta entera** |
| Filo por debajo | Correa floja | Siempre cuelga (`is_below` es falso): arriba no hay piso |
| Agarrado | Encare libre | **Encara al bloque**, para pegarle |
| Saltar agarrado | Sube, o wall jump libre si hay pared | **Nunca sube**: wall jump hacia el stick (sin stick, hacia afuera), con el bloque como apoyo |

El bombeo con B pide muro real y en un bloque no hay, asi que alli solo queda el balanceo con el
stick. El brazo **no activa** el bloque: se activa pegandole, y si te mueve, te suelta primero.

## La cuerda CARGA antes de salir

La cuerda al filo no vuela despacio: el brazo **carga** en el muñon (con el reloj del sweet spot) y
sale **disparado**, en el mismo tiempo total que tardaba la cuerda. Vale en el piso, en el aire y
deslizando una pared, donde la cuerda que llega arma el columpio como siempre. **Sin flote**:
mientras carga seguis cayendo como si nada (`ledge_reach_air_float_*` queda solo para el tap de
empujon). Es comun a todas las cuerdas del Brazo: ver [[Brazo#La cuerda CARGA y sale disparada]].
*(2026-10-15, aprobado jugando)*

## Flujo jugable: trepar

El boton del Brazo (`arm_attack`, L1) lanza la cuerda. Desde el aire conecta con la trepada
de `PlayerArmGrab`; desde [[Wall Slide y Wall Jump|wall slide]] conserva el columpio original
de `PlayerWallSlide`, con su velocidad y giro. El arco entrega el cuerpo al agarre al llegar al filo.

- **Desde abajo:** impulso unico hacia el borde. La gravedad y las colisiones deciden hasta
  donde llega. Si queda corto, la cuerda sostiene al jugador a la distancia alcanzada.
- **Mantener L1:** sostiene la cuerda durante el impulso, cuelgue y salto sujeto. Una vez
  agarrado al filo, se puede soltar L1: el agarre, shimmy y subida final se mantienen.
- **En cuerda, L2 trepa y R2 da cuerda** (baja sin soltarse). A **0,5 m de la pose de agarre** se
  agarra al filo, salvo que estes apretando R2. *(2026-11-10, pendiente de probar jugando)*
- **En cuerda, el stick solo te mece, hacia cualquier lado** (relativo a la camara). Sin boton y sin
  pedir muro: es acomodarse colgado, no la tecnica. Ver abajo.
- **B + lateral con contacto de muro:** bombea un pendulo alrededor del ancla fija. No hace dash
  ni consume airdash.
- **Agarrado al filo el stick solo recorre el borde** (shimmy). Subir y bajar son **botones**:
  saltar monta la plataforma, dash vuelve a la cuerda. Ver abajo.
- **Salto con muro durante la trepada:** impulsa perpendicular **sin soltar la cuerda**.
  Conserva el ancla y su largo; solo soltar L1 libera el agarre. El salto del columpio de wall slide
  tambien conserva su eje.
- **Salto SIN muro, colgado de la cuerda:** es el **salto normal de piso**, pero sale mas grande
  cuanto mas rapido va el pendulo: de 100 % (quieto) hasta 133 % (`ledge_rope_jump_speed_bonus_percent`)
  a `ledge_rope_jump_full_bonus_speed` m/s. El bonus escala altura y avance (`Player.jump_from_support`,
  parametro `power_scale`) y conserva el rumbo del vaiven. Colgado de un punto/tubo del Brazo el salto
  sigue siendo el de piso a 100 %.
  *(2026-10-19, aprobado jugando)*
- **El bombeo gana arco:** empujar con B en el sentido en que ya te movés rinde mas cuanto mas rapido
  vas (`ledge_pendulum_speed_gain`), y mientras bombeas el amortiguado baja a
  `ledge_pendulum_damping`. *(2026-10-19, aprobado jugando)*
- **Desde encima del borde:** la correa (cuerda floja) descrita abajo.

El salto de pared usa `ledge_wall_jump_power_percent`, independiente del impulso inicial
`ledge_pull_impulse`. El agarre conserva los recursos aereos; no recarga por sostener L1.
En cuerda el ancla es fija; agarrado al filo el shimmy la desplaza siguiendo la geometria.

### Colgado, los gatillos mueven la cuerda y el stick te mece

| Gesto | En cuerda (del filo o de un punto del Brazo) |
|---|---|
| L2 (`wall_slide`) | Trepa: recoge cuerda (`ledge_rope_climb_speed`). |
| R2 (`meter_button`) | Da cuerda: bajas (`ledge_rope_descend_speed`). Los dos gatillos juntos se anulan. |
| Stick, cualquier direccion | **Te mece** hacia donde apunte. `ledge_rope_sway_acceleration`. |

Antes el stick hacia la pared recogia y hacia afuera daba cuerda, y por eso el balanceo solo valia a
los lados. Con trepar y bajar en los gatillos el stick quedo entero para balancearse. Colgado, L2 no
pide wall slide (si no, el pedido quedaba vivo y te pegaba a un muro al soltarte). *(2026-11-10)*

Colgado, el cuerpo **encara hacia donde se balancea**, no hacia la pared. Es lo que deja que el
columpio entregue un wall slide decente: al llegar al muro ya venis mirando hacia donde viajas, que
es el rumbo con el que el slide engancha. En los extremos del arco la velocidad pasa por cero y su
direccion no dice nada, asi que por debajo de `SWING_FACE_MIN_SPEED` el encare no se toca — sin ese
piso el cuerpo hace trompos alrededor del punto muerto.

Lo aplica el propio agarre y no `Player._apply_state_facing`: durante el agarre la locomocion esta
suspendida, y el encare es parte de la autoridad que el agarre tiene sobre el cuerpo.

El balanceo con el stick es **flojo a proposito** y el amortiguado de la cuerda
(`ledge_rope_damping`) se lo come rapido: mece un poco y no te cruza medio nivel. La tecnica que
te lleva lejos sigue siendo el **bombeo con B**, que pide muro, pide boton y usa
`ledge_pendulum_acceleration` — bastante mas fuerte. Igualar los dos numeros borra la diferencia
entre acomodarse y bombear.

Las dos formas comparten el mismo techo: el cuerpo **no supera la altura del ancla**.

### Agarrado al filo el stick NO sube ni baja

Colgado de la **cuerda** el stick te mece y los gatillos trepan o bajan. Agarrado al
**filo** el balanceo desaparece — el stick queda entero para el shimmy y no hay componente vertical
que valga nada.

| Gesto | Agarrado al filo |
|---|---|
| Stick lateral | Recorre el borde (shimmy). |
| Stick hacia la pared o hacia afuera | **Nada.** |
| Saltar sin stick, o con el stick hacia el filo | Monta la plataforma (`LEDGE_CLIMB`). |
| Saltar con el stick a un costado o hacia atras | Suelta el filo y hace un **wall jump libre** hacia donde apunta el stick. Sin pared de apoyo, el salto se consume y seguis agarrado. |
| Dash | Vuelve a la cuerda (`LEDGE_ROPE`), sin soltar el agarre. |

El stick ya esta ocupado recorriendo el filo, y todo shimmy tiene algo de componente hacia la pared:
leerla montaba o descolgaba sin que nadie lo pidiera. Con la subida y la bajada en botones, agarrarse
**ya es estar agarrado** — no hay un estado intermedio esperando que el stick vuelva a neutral.

Saltar agarrado al filo **sube** si el stick esta quieto o apunta al filo (`wants_climb`, con
`ledge_climb_input_threshold`). Si apunta a un costado o hacia atras es un **wall jump libre** en esa
direccion: suelta el filo, no queda cuerda, y usa la potencia de `ledge_wall_jump_power_percent`.
El salto perpendicular **sujeto** sigue perteneciendo a la cuerda, que es donde todavia colgas de algo.

### Sin lugar arriba, se INTENTA

Antes de subir, la trepada se prueba con la **capsula real** (`test_move`) por los mismos dos tramos
que recorre: sacar los pies por encima del filo y entrar a la plataforma. El segundo barrido termina
con el cuerpo parado en el destino, asi que tambien dice si ahi se cabe de pie. Y tiene que haber
**piso** bajo el destino: sin eso un muro fino es un filo y subir te tiraria del otro lado.

Si no entra, saltar no sube ni hace otra cosa: el cuerpo **se levanta un poco y vuelve al cuelgue**
(`ledge_climb_blocked_rise`, `ledge_climb_blocked_duration`). Es el gesto de "no quepo" — el apreton
tiene respuesta y te quedas agarrado, con el shimmy disponible para buscar un tramo despejado.

Se decide al apretar y no al ofrecer el filo: un borde sin lugar arriba sigue sirviendo para colgarse
y recorrerlo. El freno por colision durante la subida sigue como red, para lo que aparezca a mitad
de camino.

## La cuerda no atraviesa el mundo: se QUIEBRA

Donde la cuerda toca geometria se dobla, y a partir de ese quiebre **el giro cuelga de ahi**. El
ancla sigue siendo el filo, pero el pivote que manda el arco pasa a ser la esquina.

Dos cosas cambian a la vez, y las dos importan:

- **Hacia donde vas.** El arco deja de girar alrededor del filo y gira alrededor de la esquina, asi
  que columpiarse contra un bloque te tira hacia otro lado.
- **Cuanto te queda.** El tramo enrollado ya no es cuerda libre: se descuenta del largo total. Por
  eso enrollarse **acorta** el arco en vez de solo torcerlo, y cada quiebre lo acorta mas.

Vale para la cuerda **tensa y la floja** (la correa): es la misma cuerda, y los quiebres sobreviven al
pasar de una a otra. Tirarte de una plataforma atado a un filo de abajo apoya la cuerda en el borde y
**colgas de ese borde** hasta superarlo. Colgar, aflojar (pasar por encima) y el techo del cuerpo se
miden contra el **pivote actual** —el filo o la esquina—, no contra el filo.
*(2026-11-10, pendiente de probar jugando)*

El quiebre cae en la **esquina real**: si el frame anterior la cuerda iba libre, se parte a la mitad el
tramo entre las dos posiciones del cuerpo (`ROPE_CORNER_STEPS`) hasta dar con el borde, y el quiebre se
despega de las dos caras de la esquina. Antes caia donde la recta de ese frame entraba al bloque —a
veces el medio de una cara— y el cuerpo pegaba un tiron. Los rayos salen del torso, no de los pies:
parado, el rayo a los pies se quebraba contra el piso. Y del lado del filo salen de la **arista
misma** (apenas por encima y afuera), no del pivote del cuelgue: ese va corrido
`ledge_hang_wall_clearance` hacia afuera a la altura del filo, y agarrado al filo de la plataforma
donde estabas parado el rayo pegaba en la pared del propio filo, gastaba los quiebres ahi y la cuerda
atravesaba el borde por el que te tiraste. El rayo de cada quiebre se tira **desde el cuerpo hacia
el pivote**: colgado de un quiebre la cuerda baja pegada a la cara del bloque, y mirando desde el
pivote el rayo entraba a esa cara a centimetros de el y el segundo quiebre no nacia. Desde el cuerpo
el primer golpe es la arista de la que la cuerda sale hacia vos.

Se desenrolla cuando la cuerda se **endereza** en la esquina (el doblez cambia de lado: la superaste
trepando, saltando o volviendo). Por linea de vision se soltaba apenas el doblez era chico y se
volvia a quebrar al frame siguiente. En un mismo tick primero se suelta lo que sobra y despues se
agrega lo que falta — al reves, un quiebre recien puesto se soltaria en el mismo frame en que nacio.

Trepando colgado de una esquina se sube hasta `ledge_hang_drop` por debajo de ella; para superarla
se salta (con muro, wall jump sujeto).

**El quiebre se desliza por la arista.** Si el tramo anterior al ultimo quiebre ve libre la esquina
nueva, el contacto solo se corrio por la misma arista (inclinada, o una roca redonda): el ultimo
quiebre se **mueve** ahi en vez de sumar otro, y vale tambien con el tope lleno. Antes cada frame del
balanceo apilaba un quiebre nuevo en zigzag sobre la misma arista, llegaba al tope en un solo
balanceo y desde ahi la cuerda atravesaba la roca (la probe `[ROPE]` lo mostro en las ruinas del
nivel 6). *(2026-11-11, pendiente de probar jugando)*

**La cuerda se tensa.** Un quiebre del medio sobra si su vecino de atras ve libre al de adelante, y
se quita: la cuerda tirante busca el camino mas corto y sobre una roca convexa se resbala hacia arriba
en vez de quedar enrollada. Antes solo se soltaba el ultimo quiebre, y rodear la roca de la que
colgabas enrollaba la cuerda en espiral una vuelta entera: el ultimo tramo pasaba bajo el ancla y se
veian dos cuerdas. El ultimo quiebre lo sigue soltando el doblez. *(2026-11-11, pendiente de probar
jugando)*

Tope de **20 quiebres** (`ROPE_MAX_WRAPS`, pedido de Tutupa; antes 4: las rocas facetadas de las
ruinas lo llenaban en un balanceo). **Con el tope lleno la cuerda no se extiende mas**: si necesita
otro quiebre, se suelta (agarre o correa) y el antebrazo vuelve como al soltar L1. Cada quiebre se separa de la cara que lo produjo
por `ROPE_WRAP_SKIN`, o el rayo del frame siguiente vuelve a golpear el mismo punto y la cuerda se
quiebra infinitas veces sobre si misma.

Nada de esto es tuneable: son rayos contra `LAYER_WORLD` y la geometria decide. Agarrado **al filo**
no corre —ahi no colgas de ninguna cuerda— y los quiebres se tiran al capturar, al soltar L1 y al
lanzar una cuerda nueva.

## Al filo que esta ABAJO: la correa

Si el filo esta **a tu altura o por debajo** (`ledge_hop_max_rise` decide cuanto puede asomar sobre
tus pies y todavia contar), agarrarlo no te acerca: la cuerda queda **floja**, serpenteando, y vos
seguis siendo dueño del cuerpo — caminas, saltas, todo. Es la **correa** (`PlayerArmGrab.start_leash`).
Vale en el piso y en el aire, y por eso parado el lock-on ahora **si ofrece** estos filos.
*(2026-10-08, pendiente de probar jugando)*

- **Largo**: `ledge_rope_max_length` (12 m). Floja no hace nada.
- **En el piso** al llegar al largo la cuerda **frena** en planta: no te podes alejar mas y seguis
  en el piso.
- **En el aire** al llegar al largo se **tensa**, pero solo te **cuelga** (`LEDGE_ROPE`: trepar, dar
  cuerda, mecerte, bombear, agarrarte al filo) si estas al menos `leash_hang_min_drop` (1,5 m) por
  **debajo** del filo. Mas arriba solo te frena y seguis con tu control.
- **Colgado, la cuerda se afloja** al pasar por encima del filo (seguis volando con lo que traias) o al
  **pisar suelo** (seguis caminando, en el piso, no en el aire). Queda la correa con el largo entero.
  El impulso inicial desde abajo (`LEDGE_IMPULSE`) no se afloja: ese viaje va hacia el filo.
- **Por que el margen**: colgar pide estar bastante por debajo y aflojar pasa por encima, asi que entre
  una cosa y la otra hay espacio y la cuerda no rebota entre colgar y soltar a la altura del filo.
- Verificacion: `tools/check_ledge_leash.gd` (caer del borde, tope en el piso, pasar por encima y
  aterrizar, colgado tocando un piso de abajo).
- **Se sostiene con L1**: soltarlo la corta. Stun y respawn tambien.
- La cuerda floja se dibuja con ondas y panza proporcionales a cuanta cuerda sobra: knobs
  `leash_*` en `ArmTuning`, grupo **Ledges: correa (cuerda floja)**.

El **empujon** por encima del filo ya no sale del agarre: es del **tap** de L1 (ver
[[brazo-traversal#Tap de empujon (caja naranja)]]), con sus knobs `tap_push_*`. Los knobs viejos
`ledge_hop_angle` / `_overshoot_percent` / `_max_speed` se borraron.

> [!warning] Pendiente
> El borde de la plataforma donde estas parado sigue sin verse: los rayos del barrido salen por debajo
> de los pies desde DENTRO de la plataforma y no ven su propia cara. Lo que se marca abajo es siempre
> otra geometria.

Deslizando una pared no hay jalon: el filo de abajo arma el **columpio espejo** — pasas por encima
del punto, bajas del otro lado y suelta sin colgarte (ver
[[Wall Slide y Wall Jump#Con el filo ABAJO, el columpio es el espejo]]).

## Estados

`PlayerArmGrab.Mode` separa los movimientos mediante un `match`:

| Estado | Responsabilidad y salida |
|---|---|
| `LEDGE_IMPULSE` | Impulso de entrada; al terminar la subida pasa a cuerda. |
| `LEDGE_ROPE` | Subir/bajar y pendulo. A 0,5 m pasa al agarre del filo. |
| `LEDGE_JUMP` | Salto contra muro, sujeto al mismo ancla. Evita recapturar al despegar. |
| `LEDGE_HOLD` | Agarrado al filo: shimmy con el stick, saltar monta, dash vuelve a cuerda. X/Y solo tap (en todo agarre: sin cargados ni taps direccionales, ver [[Taps Direccionales]]). |
| `LEDGE_CLIMB` | Subida corta sobre la plataforma, respetando colisiones. |

El columpio de wall slide conserva su propia autoridad hasta entregar el cuerpo mediante
`catch_ledge`. La transicion no vuelve a aplicar el impulso inicial ni el jalon de un filo inferior.
`Player` vuelve a comprobar la autoridad despues del tick de pared para no mover dos veces al capturar.

## Autoridad y colisiones

`PlayerArmGrab` suspende locomocion y wall run durante el agarre y resuelve su propia velocidad.
El impulso inicial se suma a la velocidad de llegada una sola vez. La cuerda limita la distancia al
pivote vigente —el filo, o el ultimo quiebre si viene doblada—; acercarse durante el impulso recoge
la holgura, sin un pull automatico al destino.

El movimiento y las correcciones de cuerda pasan por `move_and_collide`. La trepada final primero
levanta los pies sobre el filo y luego entra a la plataforma. Si el tope sube, el destino suma
la altura que gana la pendiente hasta el punto de entrada. Un obstaculo devuelve al cuelgue.
El contacto para salto y bombeo se consulta con la capsula en ese instante, no con el estado viejo
del wall run. Se prueban tambien los laterales para las esquinas y se filtra `World.LAYER_WORLD`.

## Tuning

En `data/arm_tuning.tres`, grupo **Ledges: trepada**:

| Knob | Efecto |
|---|---|
| `ledge_pull_impulse` | Impulso inicial desde abajo, en m/s. Menos fuerza deja colgado antes. |
| `ledge_rope_climb_speed` | Velocidad para recoger cuerda, m/s. |
| `ledge_rope_descend_speed` | Velocidad para bajar, m/s. |
| `ledge_rope_max_length` | Limite de cuerda al descender, m. |
| `ledge_pendulum_acceleration` | Fuerza del bombeo: B + stick, con contacto de muro. m/s2. |
| `ledge_rope_sway_acceleration` | Fuerza del balanceo que da el stick solo, sin boton ni muro. Va bien por debajo del bombeo. m/s2. |
| `ledge_rope_damping` | Amortiguacion del balanceo por segundo. |
| `ledge_pendulum_damping` | Amortiguacion mientras bombeas (B + muro). Mas bajo = conserva energia. |
| `ledge_pendulum_speed_gain` | Cuanto crece el bombeo por m/s de pendulo, solo empujando a favor del movimiento. 0 = plano. |
| `ledge_rope_jump_speed_bonus_percent` | Cuanto MAS grande sale el salto de la cuerda sin pared a la rapidez maxima (33 = hasta 133 %). |
| `ledge_rope_jump_full_bonus_speed` | Rapidez del pendulo (m/s) a la que el salto llega a su bonus maximo. |
| `ledge_wall_contact_distance` | Margen corto de contacto de capsula, m. |
| `ledge_climb_capture_distance` | Umbral de captura al filo: **0,5 m** hasta la pose de agarre. |
| `ledge_traverse_speed` | Velocidad del shimmy, m/s. |
| `ledge_shimmy_animation_speed_min_percent` / `_max_percent` | Cadencia del clip de shimmy (% del clip) con el stick apenas inclinado / a fondo; interpola por rapidez real sobre `ledge_traverse_speed`. Se ajustan en vivo en F3 > "Velocidad animación de shimmy" (se guardan en `user://player_debug.cfg`). |
| `ledge_shimmy_visual_wall_offset` | Metros que el maniquí se acerca a la pared **haciendo shimmy** (solo visual; la cápsula queda en la pose de agarre). El cuelgue quieto usa `ledge_hang_visual_wall_offset` del AnimationController. F3 > "Velocidad animación de shimmy" > "Pegado pared". |
| `ledge_swing_hand_grip_enabled` / `ledge_swing_hand_grip_distance` | **Columpio al filo desde el wall slide**: el clip sigue siendo el del wall slide (sin manos arriba), así que la **mano izquierda agarra la cuerda del Brazo** por IK de dos huesos encima del clip (`RopeGripHandIK`, mismo solver que `LedgeHangLimbIK.solve_two_bone`). Cierra a `distance` metros del muñón sobre la cuerda hacia el filo (`PlayerArmGrab.ledge_swing_grip_point`); entra y sale con fundido de 0.12 s. Los demás cuelgues de la cuerda no lo usan: su clip ya tiene las manos arriba. |
| `ledge_climb_input_threshold` | Umbral del stick para recoger o dar cuerda. Solo aplica **en cuerda**: agarrado al filo el stick no sube ni baja. |
| `ledge_climb_forward`, `ledge_climb_up`, `ledge_climb_duration` | Destino y tiempo de la trepada final. |
| `ledge_climb_blocked_rise`, `ledge_climb_blocked_duration` | El intento cuando no hay lugar: cuanto se levanta y cuanto tarda en volver al cuelgue. |

`ledge_wall_jump_power_percent` sigue en **Ledges: cuelgue y recorrido** y escala la potencia
horizontal y vertical del salto perpendicular. Los knobs de deteccion, cuerda en vuelo y jalon
por encima conservan su funcion. `ledge_swing_*` vuelve a gobernar el columpio que entra desde
wall slide; la trepada desde el aire usa los parametros de cuerda.

## Animacion

Agarrado al filo el maniqui encara la pared, cuelga con `Hanging_Idle`, hace el shimmy con
`Hanging_Moving` (o su espejo, segun el lado) y pega manos al filo y pies a la pared por IK. El agarre
solo expone `grabbed_ledge()` y `ledge_shimmy_velocity()`; todo lo visual vive en
`PlayerAnimationController`. Ver [[Player#Colgado del filo (agregado post-plan)]].

## VFX

El circulo usa `visual/ledge_lock_marker.gdshader`: base ancha + highlight pulsante en un solo quad
billboard, `blend_mix`, sin samplers ni luces. Durante la cuerda se reutiliza `VfxTether.configure_arm`
(la cuerda del Brazo, linea brillante + trenza); no hay un efecto paralelo. La cinta sale del muñon del
brazo y el antebrazo viaja en su punta (ver [[Brazo#Como se ve: muñon, antebrazo y cuerda]]). Al
conectar con el filo sale la estrella del agarre.

**Agarrado al filo el Brazo vuelve**: en `LEDGE_HOLD` (shimmy) y `LEDGE_CLIMB` la cuerda se apaga y
el antebrazo se recoge al muñon como al soltar; colgado de la cuerda (`LEDGE_ROPE`, dash desde el
agarre) vuelve a salir al filo. *(2026-12-10, pedido de Tutupa: el puño se quedaba clavado donde
agarro mientras hacias shimmy. Entre 2026-10-12 y 2026-12-10 la cinta seguia en esos estados; antes de
eso se apagaba igual que ahora.)*

Y se dibuja por el **recorrido real**: `VfxTether.update_tether_path` muestrea cada tramo por
separado y los concatena, de modo que la cinta dobla en la esquina en vez de cruzar por dentro del
bloque que la esta doblando. Con la cuerda derecha es exactamente la cinta de dos puntos de siempre.

## Verificacion

`tools/check_ledge_climb.gd` se ejecuta por MCP dentro del juego completo. Crea un muro temporal,
comprueba impulso insuficiente y suficiente, subir/bajar, pendulo limitado, bloqueo de dash,
salto sujeto con muro, balanceo con el stick colgado, captura a ambos lados del umbral de 0,5 m,
shimmy, que el stick vertical no
haga nada agarrado al filo, que saltar monte y que el dash devuelva a la cuerda, transicion desde
wall slide, soltada de L1, preservacion del jalon desde arriba y que con techo saltar agarrado
al filo se levante y vuelva al cuelgue. Luego restaura
al jugador y elimina el muro. La geometria del detector sigue en `tools/check_arm_ledge.gd`.

Estado **E2** mientras se valida jugando la detección de filos con pendiente
(ver [[Metodologia V2]]).

## Relacionado

- [[Traversal]]
- [[brazo-traversal|Brazo Traversal]]
- [[Wall Slide y Wall Jump]]
- [[Camara]]
- [[VFX]]

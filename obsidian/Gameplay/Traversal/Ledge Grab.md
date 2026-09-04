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

## Flujo jugable

Hay **dos entradas** y dan cosas distintas: desde el aire, el viaje recto de abajo; **desde un wall
slide, el columpio** (ver [[#Columpio desde el wall slide]]).

1. `PlayerArm` barre el cono de mira con un abanico de `ledge_scan_rays` rayos, a un maximo 3D de
   3 m, y se queda con el filo mas centrado.
2. Un circulo fucsia procedural marca el punto de agarre.
3. Al pulsar `arm_attack` (L1), `PlayerArmGrab` toma autoridad total y te lleva hasta la pose
   colgada. El `VfxTether` del Brazo une el borde con el torso durante todo el agarre.
4. El stick se proyecta sobre la tangente para recorrer el borde.
5. Salto + stick contra la pared trepa, **desde cualquier punto del borde**.
6. Saltar en otra direccion suelta con `PlayerWallSlide.launch_from_support` al 80% de potencia.

La prioridad del tap queda: enemigo -> `ArmInteractable` en area -> borde en cono/rango ->
bloque verde de traversal.

## El viaje al filo, y como se corta

El viaje se mide por **velocidad**, no por tiempo: arranca a `ledge_snap_speed` y acelera con
`ledge_snap_acceleration` hasta que el paso del frame se pasaria del destino. Por eso un filo lejano
tarda mas que uno cercano en vez de llegar todo en el mismo tiempo, y la rapidez con la que llegas
es la misma sin importar de donde saliste.

### Al filo de abajo se sale rasante

Hacia arriba el viaje apunta al filo desde el primer frame. Hacia **abajo** no: tirarse en picada se
leia como una caida y no como un jalon, asi que el arranque se aplana a `ledge_snap_dive_angle`
grados bajo la horizontal y el rumbo se vuelca hacia el destino a medida que se recorre el trayecto.
El peso es cuanto se avanzo, no un reloj, asi que el rumbo termina de apuntar al filo justo al
llegar y el borde se toma igual de limpio que viniendo de arriba.

Es solo el ARRANQUE: no hay desvio que puedas quedarte, el destino es el mismo. Un filo justo debajo
de los pies no tiene hacia donde salir rasante y conserva el rumbo directo, y con el knob en 90 el
viaje vuelve a ser la linea recta de siempre.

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

La **camara acompaña el arco** de punta a punta: al saltar deja de encuadrar la pared y se planta
detras del rumbo, corrida `ledge_swing_jump_camera_offset` grados para no quedar exactamente atras
—de frente exacto la salida se ve plana, de costado se ve el cuerpo contra la pared que estas
dejando— y lo sigue frame a frame hasta que sueltes. Es el mismo encuadre del viaje colgado, con
otra fuente de rumbo (ver [[Camara]]).

Pero el seguimiento **no arranca con el salto**: la primera parte del arco se mira desde el encuadre
que dejo el despegue, y recien pasados `ledge_swing_jump_camera_follow_turn` grados de giro la camara
sale a buscar el rumbo. El principio del recorrido es el que muestra de DONDE saliste —la pared, el
filo, el envion— y engancharse al rumbo desde el frame uno lo tapaba. La medida es el **giro
acumulado desde el salto** y no una fraccion del arco porque el arco no tiene largo conocido: cuanto
vas a girar depende de cuando cruces la vertical del filo o de cuando sueltes.

Lo que **no** puede compartir con el viaje colgado es la firmeza del seguimiento: una plataforma
viaja derecho y el arco **gira**, asi que la camara se queda atrasada tantos grados como velocidad
angular tenga el arco dividida por el damping. Con el del viaje colgado ese atraso era de decenas de
grados y la camara no llegaba nunca a ponerse detras del rumbo: acompañaba el arco desde el costado
y se leia como que no encuadraba nada. Por eso el arco tiene el suyo
(`ledge_swing_jump_camera_damping`), igual que ya tenia su propio lateral.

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

Que el cuelgue NO se sostenga es a proposito: agarrarse es la ejecucion, quedarse agarrado no tiene
por que cobrar un boton apretado. La trepada tampoco entra — una vez que arranco es automatica.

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

Todo vive en `ArmTuning`, en cuatro grupos:

| Grupo | Que decide |
|---|---|
| Ledges: lock-on | Rango de 3 m, conos, rayos del abanico, tamaño/brillo/offset del circulo. |
| Ledges: que cuenta como borde | Banda de altura del filo respecto de los pies (el piso en negativo alcanza los filos de abajo), muestras de altura, profundidad y margen del rayo del filo, planitud del tope, hueco para el cuerpo. |
| Ledges: cuelgue y recorrido | Caida, separacion de la pared, velocidad lateral, velocidad y aceleracion del viaje, angulo rasante de salida hacia un filo de abajo, tolerancias de giro y altura del shimmy, 80% del wall jump, y los cuatro knobs del columpio de abajo. |
| Ledges: cancelar el viaje | Cuanto del trayecto te llevas al cortarlo y cuanto tarda el stick en volver a mandar. |
| Ledges: trepada | Umbral del stick, destino (adentro y arriba) y duracion. |

El salto del columpio agrega cuatro:

| Knob (`ArmTuning`) | Que decide |
|---|---|
| `ledge_swing_jump_angle` | Angulo de salida, en grados desde la cara de la pared. 90 = perpendicular puro; por debajo reparte entre alejarse y seguir el rumbo. |
| `ledge_swing_jump_camera_offset` | Cuanto le FALTA a la camara para quedar exactamente atras. El giro dura lo que dure la pausa. |
| `ledge_swing_jump_camera_follow_turn` | Cuanto tiene que girar el arco, en grados desde el salto, antes de que la camara empiece a seguir el rumbo. Hasta ahi se queda en el encuadre del despegue. En 0 sigue desde el principio. |
| `ledge_swing_jump_camera_damping` | Con que firmeza la camara sigue el rumbo del arco. Es el suyo y no el del viaje colgado porque el arco gira: bajo, la camara queda atrasada y nunca llega a ponerse detras. |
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

El salto colgado, la soltada automatica al pasarte del filo y el filtro de filos inestables se
agregaron **despues** de esa verificacion y ninguno esta cubierto por el script: los tres piden
fisica, nivel cargado y ojo. Se aprueban jugando.

`tools/check_arm_ledge.gd` vigila la geometria que el agarre deriva del filo (pose colgada, circulo,
trepada, tangente), el rango de 3 m, la salida al 80% y que el shimmy siga re-sondeando. La
deteccion contra el mundo real pide fisica y nivel cargado: se aprueba jugando. El sistema queda E2
hasta validar el viaje y su cancelacion, el recorrido lateral, las esquinas y la trepada.

## Relacionado

- [[Traversal]]
- [[Camara]] — el arco saltado usa el encuadre del viaje colgado
- [[brazo-traversal|Brazo Traversal]]
- [[Wall Slide y Wall Jump]] — el columpio es un rumbo suyo, y su wall jump es el que sale colgado
- [[Plataformas Moviles]] y [[Plataformas Caedizas]] — filos que se mueven, y por eso no agarrables
- [[VFX]]

---
title: Wall Slide y Wall Jump
tags:
  - egoist
  - gameplay
  - sistema
  - traversal
status: active
system_status: E2
hito: H1
---

# Wall Slide y Wall Jump

Movimiento de pared implementado como modulo componible `PlayerWallSlide` (nodo hijo `WallSlide` del player). `Player` orquesta; la decision fina vive en el modulo. Tuning en `PlayerTuning`: grupo `Wall slide` (subcarpetas Enganche, Rumbo y freno, Rampa, Caida, Combate en pared) y grupo `Wall jump` aparte.

## La maquina de estados

`PlayerWallSlide` es una maquina de estados explicita: `enum State` con **un solo estado a la vez**, y todas las transiciones pasan por `_change_state`, que ademas limpia lo que cada estado deja al salir (el columpio, el rebote en pausa). `state_changed(previous, next)` se emite en cada transicion.

| Estado | Que pasa |
|---|---|
| `NONE` | Sin enganche. |
| `SLIDE` | Deslizando: rampa y caida (sub-estado `slide_phase`: `RAMP` / `FALLING`). |
| `IMPULSE` | Carril [[#Wall Impulse]]: manda entero, la rampa no interviene. |
| `JUMP_PAUSE` | El rebote ya resuelto espera su pausa (wall jump o Wall Bounce). `_pause_origin` dice de donde salio. |
| `SWING` | [[#Columpio al filo y transicion a agarre\|Columpio]] apoyado en el muro: la cuerda sostiene. |
| `SWING_PAUSE` | Pausa del salto del columpio. |
| `SWING_FREE` | Despegado por el salto: colgado solo de la cuerda. |

```
NONE ─(pedido + pared)─▶ SLIDE ─(superficie + stick)─▶ IMPULSE
SLIDE / IMPULSE / NONE(bounce) ─(salto con pausa)─▶ JUMP_PAUSE ─(vence)─▶ NONE
SLIDE ─(L1 a un filo)─▶ SWING ─(salto)─▶ SWING_PAUSE ─(vence)─▶ SWING_FREE
SWING ─(soltar con muro)─▶ SLIDE      SWING* ─(agarre)─▶ SLIDE → agarre / ─(soltada)─▶ NONE
cualquiera ─(piso, dash, perder el muro, cancel)─▶ NONE
```

- `slide_phase` va aparte de `state` porque es ortogonal: el columpio acelera y se drena con la misma rampa que el slide.
- `is_sliding`, `is_impulsing` e `is_ledge_swinging` son lecturas derivadas del estado. El columpio despegado (`SWING_PAUSE`/`SWING_FREE`) **no** cuenta como `is_sliding`: hacia afuera estas en el aire.
- Combinaciones que antes eran posibles y ya no: capturar el carril a mitad de columpio, armar un columpio desde el carril o la pausa del rebote, y enganchar un slide nuevo durante la pausa de un Wall Bounce.

## El modelo: rampa en dos fases

El slide es **un solo tramo de aceleracion**. Al enganchar se arranca en una velocidad inicial y se acelera hacia una velocidad final; al tocar la final empieza la caida.

Los dos extremos salen de **rangos**, y el punto dentro del rango lo elige un solo numero: que tan rasante se llego: la velocidad tangente de llegada medida contra `wall_slide_entry_speed_min/max` (en el min o menos → min, en el max o mas → max), el mismo patron que la `entry_speed_min/max` de la [[brazo-interactuables|ArmBar]]. Llegar lanzado da un tramo mas rapido **y** un techo mas alto.

| Fase | Que pasa | Knobs |
|---|---|---|
| **1 — Rampa** | Acelera de la velocidad inicial a la final. La pared **sostiene**: no se cae nada. | `wall_slide_entry_speed_min/max`, `wall_slide_initial_speed_min/max`, `wall_slide_final_speed_min/max`, `wall_slide_acceleration` |
| **2 — Caida** | Arranca la gravedad. El slide aguanta al 100% y despues se drena. | `wall_slide_fall_hold_time`, `wall_slide_fall_lateral_halflife`, `wall_slide_gravity_scale`, `wall_slide_max_fall_speed` |

- **La duracion del slide la decide `wall_slide_acceleration`**: el tramo tarda `(final − inicial) / aceleracion` segundos. Es el knob para alargar o acortar el deslice.
- La fase 2 se abre al llegar al techo **o al frenar** (ver [[#Rumbo, inclinacion y freno]]).
- El drenaje de la fase 2 es **exponencial por vida media**: cada `wall_slide_fall_lateral_halflife` segundos queda la mitad. Nunca corta seco y es independiente del framerate.
- `wall_slide_fall_hold_time` es la ventana en que el rebote todavia sale **pleno** tras terminar la rampa. Subirlo perdona la ejecucion, bajarlo la exige.
- La caida por gravedad se acumula en una variable **aparte** de la velocidad del slide. Van separadas para que la gravedad no contamine lo que mide la potencia del rebote ni el brillo.

## Rumbo, inclinacion y freno

**El slide no trepa.** El rumbo es siempre horizontal sobre la pared (`_wall_tangent_vector` descarta todo lo que empuja contra el muro), y la unica fuente de subida del sistema es el angulo de arranque.

- **Inclinacion:** al enganchar, el rumbo sale levantado `wall_slide_start_angle` grados sobre la horizontal — cada enganche lleva un poco para arriba y el arco se da vuelta solo cuando la rampa termina y el drenaje apaga la subida. Corriendo el angulo es otro (`sprint_wall_slide_start_angle`), interpolado contra el nivel de sprint, asi que enganchar a medio sprint da un arranque intermedio como el resto de los canales.
- **Se fija en el enganche y el stick no la toca.** Ni la levanta ni la aplana: el giro trabaja solo sobre la parte horizontal del rumbo y la inclinacion se reconstruye igual al final.
- **El input no acelera**, solo elige el lado (`wall_slide_steer_control`) y frena. La rapidez la manda la rampa entera; esa separacion es lo que mantiene la salida del slide anclada a un techo conocido.

**El freno** es lo unico que el stick le puede quitar a la rampa: pedir para atras come rapidez a `wall_slide_brake_back` m/s² y **abre la fase de caida** aunque la rampa no haya llegado al techo. Sin eso la fase 1 seguiria sosteniendo al jugador en el aire y frenar dejaria flotando pegado al muro.

- Se mide **contra el rumbo**, no contra la normal de la pared. El input llega en coordenadas de camara, asi que medirlo contra el muro hace que cada pared de una cadena interprete la misma direccion del stick distinto.
- Solo cuenta dentro de un cono de `wall_slide_brake_angle` (45°) desde atras puro, reescalado de 0 en el borde a pleno justo para atras. El cono es necesario porque el encuadre del slide corre el yaw hacia el lado que se va dejando (ver [[Camara]]), de modo que "arriba" en el stick siempre arrastra algo de componente hacia atras.
- Adelante, arriba y abajo no hacen nada.

*(2026-08-17)*

## El encare lo dicta el rumbo

Pegado al muro el stick **no gira al jugador**: el encare sale de hacia donde te dirigis de verdad —
el rumbo por su rapidez, con la caida acumulada sumada, asi que se va acomodando solo a medida que la
fase 2 se come la trepada. En el carril de [[#Wall Impulse]] manda el rumbo del riel. Lo unico que el
stick hace con el encare es lo mismo que hace con el rumbo: elegir el lado y frenar.

Tras el **rebote**, el encare se queda en la direccion del salto mientras dura
`wall_slide_wall_jump_lock_time`, el mismo lock que corta el input de movimiento. Vale para los dos
saltos, el de pared y el de un apoyo del Brazo (`launch_from_support`). Terminado el lock, el encare
vuelve al stick.

El encare sale **horizontal** aunque el rumbo venga inclinado: la capsula de colision y el `Hurtbox`
cuelgan del cuerpo, y un pitch ahi los acostaria. Cuando el rumbo se va a plomo contra el muro no
queda componente horizontal y el jugador conserva el lado que llevaba. Lo que si se inclina es la
**mira** del Brazo, que es una direccion aparte y no rota nada (ver [[Ledge Grab]] > Hacia donde se
busca).

El maniqui no sigue este encare: durante el slide se acuesta contra la normal de la pared por su
cuenta (ver [[#Feedback visual]]). El encare es el eje logico — lo que leen el lock-on del [[Brazo]],
el scan de filos y los movers.

## Enganche y despegue

- Engancharse requiere estar en el aire + empuje real contra la pared (`wall_slide_min_push_speed`) + pedirlo con el boton (`wall_slide_request_buffer` deja pedirlo un instante antes de llegar). La pared se detecta con las colisiones de `CharacterBody3D` tras `move_and_slide`, filtrando `World.LAYER_WORLD`.
- **El stick nunca suelta del muro.** El slide termina por wall jump, dash, tocar suelo, perder contacto, drenarse o **enganchar un interactuable del Brazo**, que pasa a ser autoridad total sobre el cuerpo (ver [[brazo-interactuables|Interactuables del Brazo]]). Hay ventana de gracia coyote (`wall_slide_release_grace`) al perder contacto, asi el estado no titila en esquinas.
- **Engancharse recarga doble salto y airdash**, igual que tocar suelo (`_restore_air_resources`, en el frame del enganche). La pared es un apoyo: si la cadena entre muros exigiera llegar con los recursos aereos intactos, encadenar castigaria por haberlos gastado para LLEGAR ahi. No es gratis — el enganche cuesta el pedido con el boton, asi que hay que ejecutar el slide, no rozar el muro. La recarga es del **enganche**, no del rebote: el wall jump sigue sin consumir ni recargar nada.
- **Enganche asistido**: si pediste el slide sin tocar la pared pero la caja `WallSlideBox` del player (`player.tscn`, se edita entera desde el inspector) ve un muro, el pedido te **acerca** a el (`move_and_collide`, la camara ignora el tramo) y engancha sin exigir el empuje minimo. El acercamiento es reposicionar, no movimiento: no toca ninguna velocidad, asi que la rampa (y cualquier rebote) sale de la velocidad con la que venias **antes** del tp. La misma caja asiste al [[#Wall Bounce]] y al [[Rebote en Enemigos]].
- Mientras se desliza se aplica presion constante contra la pared (`wall_slide_press_speed`) que sostiene el contacto fisico.
- Se cancela al tocar suelo, dashear, ser lanzado, recibir bump o entrar en stun.
- **Choque de frente**: deslizando, en el carril del Wall Impulse o en el columpio pegado al muro, si te topas con una pared casi perpendicular a la del slide (`wall_slide_head_on_max_angle`, 30° de margen) y contra tu rumbo, el slide se corta en seco: hitstop de `wall_slide_head_on_hitstop_frames` (4) con `hitstop_curve`, y caes recto, sin momentum, bump ni inercia aerea. El columpio se suelta con el. Es lo primero que mira `update_after_move` (`PlayerWallSlide._try_head_on_stop`). Falta que Tutupa lo pruebe jugando. *(2026-10-19)*
- API: `apply_slide_velocity`, `update_after_move`, `try_wall_jump`, `cancel`, `blocks_move_input`.

## Wall jump

- Contra una pared, el boton de salto SIEMPRE produce el rebote, nunca un salto vertical ni el doble salto: si el slide no esta activo ese frame pero hay contacto real, se re-detecta la normal y rebota igual. Ese caso tiene nombre propio: el [[#Wall Bounce]]. **Excepcion:** el Wall Bounce pide el stick hacia la pared; sin eso el salto sigue de largo (doble salto). *(2026-10-19)*
- **Unica excepcion**: enganchando un interactuable del Brazo desde el slide, el recorrido pasa a ser de la pieza y ya no hay pared que rebotar. El impulso hacia afuera del muro que se ve es el arco, no un wall jump — lo que si sale es el **golpe visual** del rebote, para que se lea como que rebotaste el muro (ver [[brazo-interactuables|Interactuables del Brazo]]).
- Es un **impulso de la pared**, no un salto del jugador: no consume el doble salto ni lo recarga. La recarga la da el **enganche** del slide, no el rebote (ver [[#Enganche y despegue]]).
- **Todo sale de una sola fraccion 0-1** (`_wall_jump_power_frac`): rapidez horizontal, subida y angulo se interpolan con ella entre su minimo y su maximo. Sin multiplicadores ni pisos por separado.

| Pieza | Como sale |
|---|---|
| Horizontal | `lerp(wall_jump_h_min, wall_jump_h_max, frac)` |
| Vertical | `lerp(wall_jump_v_min, wall_jump_v_max, frac)` |
| Angulo | `lerp(90°, wall_slide_wall_jump_min_angle, frac)` |

- La fraccion mide **la velocidad del sistema que este mandando**, no la del cuerpo: `_slide_speed` (la rampa) en una pared normal, la del riel en un Wall Impulse, y la velocidad real sobre el plano solo en el [[#Wall Bounce]], cuando el slide ya se corto y no hay rampa que leer. **Deja afuera la caida por gravedad**: si la caida contara, colgarse de la pared valdria mas que deslizarla bien — el incentivo al reves.
- **Satura en `wall_slide_wall_jump_full_power_percent`** del techo del slide. Eso crea una **meseta** arriba en vez de un pico exacto: todo el tramo final de la rampa, mas la ventana de hold, entrega el 100%. No hay que clavar un frame.
- El **angulo** se mide desde la cara de la pared: a rebote pleno se sale al `min_angle` (rasante, nunca menos, para no rozar el muro); sin velocidad lateral se sale perpendicular (90°, recto para atras). Tener H y V por separado ya define la inclinacion vertical; el `min_angle` solo reparte la salida **horizontal** entre alejarse del muro y seguir de largo.
- El calculo vive en `_wall_jump_velocity`, que comparten el salto real y la flecha de debug, asi nunca difieren.
- **Rebote desde un apoyo que no es la pared** (`launch_from_support`): rapidez y subida son las plenas (los `max`, con sprint) — colgado no hay rampa que medir, y medirla daria el minimo justo cuando el salto tiene que ser el mas fuerte. El **rumbo lo elige el stick**; sin stick sale hacia afuera del apoyo. No reparte la salida entre normal y rumbo lateral como el rebote de pared: sin rampa ni rumbo previo, esa mezcla empuja contra el muro. Lo usa el agarre del [[brazo-interactuables|Brazo]].
- Durante `wall_slide_wall_jump_lock_time` el rebote manda: input de movimiento y **volver a engancharse al muro** quedan bloqueados; el lock se corta al tocar suelo.
- **Flecha de debug** (`wall_slide_show_jump_arrow`): mientras se desliza, una flecha de ~2 m apunta al angulo real de lanzamiento segun la velocidad del momento.

### La pausa: el rebote se resuelve al apretar, no al despegar

Apretar salto no te mueve todavia. El cuerpo queda **clavado al muro** durante
`wall_slide_wall_jump_pause` y recien ahi sale el impulso. Es el mismo golpe de lectura que ya tenia
el salto del columpio al filo (`ArmTuning.ledge_swing_jump_pause`): se ve que rebotaste antes de
salir disparado, y el rebote se lee como un evento en vez de una teletransportacion.

- **La velocidad se congela al APRETAR.** Potencia, angulo y rumbo se calculan ahi y esperan. Durante
  la pausa la rampa no corre, asi que recalcular al soltar entregaria el minimo **justo por haber
  esperado** — el castigo al reves.
- **Clavado significa clavado**: la rampa, la caida, el freno y el carril no avanzan, y la gravedad
  queda pisada. Lo unico que sigue es la presion contra la pared, sin la cual se pierde el contacto
  y el estado titila justo mientras el rebote espera.
- El **golpe visual** sale al apretar, no al despegar: es lo que hace legible la pausa.
- Los **locks** cuentan desde el despegue, no desde el boton: la pausa no se los come.
- **Machacar el boton** durante la pausa no hace nada. Sin eso, el segundo apretón recalculaba el
  rebote con la rampa ya en cero —o sea, el minimo— y encima estiraba la espera: castigaba por
  haber saltado bien.
- Lo que **cancela** el slide (piso, dash, stun, perder la pared) descarta tambien el rebote
  pendiente. Un salto que no salio no sobrevive al corte del estado.
- En **cero** el rebote sale instantaneo, como antes de que la pausa existiera.

## Wall Bounce

El rebote que sale de **solo tocar la pared y saltar**, sin haber deslizado nunca. Tiene el mismo **enganche asistido** que el slide: sin contacto real pero con la `WallSlideBox` viendo un muro, el salto te acerca a el y rebota. Recorrido, reflexion y potencia leen `approach_velocity`, que el tp no toca: sale el rebote de como llegaste, no del acercamiento. No es un wall jump
degradado: es un gesto propio, **de transito** — corregir el rumbo a mitad de un salto, rebotar de
taquito en un pasillo— frente al wall jump, que es el **remate de una rampa** que veniste ejecutando.

**Solo sale con el stick hacia la pared**: en la direccion general del muro: `wall_bounce_stick_max_angle` (90°) acepta cualquier stick con componente hacia la pared, no hace falta apuntarle exacto (`PlayerWallSlide._stick_toward_wall`). Sin stick o apuntando a otro lado, el salto no rebota y cae a la cadena de siempre (rebote en enemigo, coyote, doble salto). En el enganche asistido la normal se mira con `_probe_box_wall` **antes** del snap: si el stick no pide el rebote, no te acerca al muro. El wall jump desde un slide y el salto del columpio no llevan este gate. Falta que Tutupa lo pruebe jugando. *(2026-10-19)*

Y no sale del mismo molde. El wall jump te clava y te lanza; el bounce **recorre la pared primero**:

```text
 en planta, pared abajo

  entras a 45°          salis a 45°
        ↘              ↗
          ↘          ↗
            ↘──────↗
             recorrido 1-3 m
  ═══════════════════════════════  pared
```

### Las dos mitades del gesto

**1 — Recorres.** El cuerpo raspa la pared siguiendo el rumbo con el que llegaste, y recien despues
despega.

- El rumbo es tu velocidad proyectada sobre el plano del muro **con la vertical puesta**. Llegar a
  45° hacia arriba recorre 45° hacia arriba. (Detalle de implementacion: NO usa
  `_along_wall_velocity`, que aplana la vertical para el reparto horizontal del wall jump — con esa
  medicion todos los recorridos saldrian planos.)
- **Sin rumbo utilizable, sube.** Por debajo de `wall_bounce_travel_dir_min_speed` el recorrido sale
  hacia arriba: es lo que convierte chocar de frente contra un muro en trepar un toque, en vez de
  dejar el gesto sin direccion.
- La **distancia** va de `wall_bounce_travel_min` a `wall_bounce_travel_max` segun tu rapidez sobre
  el plano, interpolada por un rango de velocidad **propio y en m/s**
  (`wall_bounce_travel_speed_min` / `_max`). No comparte la saturacion de la potencia, y no es un
  descuido: la potencia se mide contra el techo del slide porque compite con el wall jump, pero la
  distancia es una **promesa metrica** que hay que poder leer sobre el nivel — "a esta rapidez
  avanzo un metro, a esta otra tres". Derivarla de dos knobs de otro grupo obligaba a hacer la
  cuenta a mano para saber donde caia cada metro.
- Por ser **absoluto**, el sprint no lo mueve: corriendo cubris mas terreno porque llegas mas
  rapido, no porque el rango se te haya corrido abajo de los pies.
- **El tiempo es fijo, la distancia es lo que varia.** El recorrido entero entra en
  `wall_bounce_pause`, asi que llegar mas lanzado cubre mas terreno en el mismo rato en vez de
  tardar mas. El gesto siempre dura lo mismo y se puede planificar.
- Viaja por `velocity`, asi que **la geometria lo frena** como a cualquier movimiento: raspar hacia
  una esquina no te mete dentro del mundo.

**2 — Salis.** El rumbo se **REFLEJA** en la pared, como una bola de billar.

> [!important] El angulo de salida es el de entrada
> Entras a 45°, salis a 45°. A 10°, salis a 10° y seguis casi de largo. A 90° —de frente— salis a
> 90°, recto para atras. La componente contra la pared se invierte, la tangencial se conserva.

- **Lo dibuja el jugador, no el sistema.** Es a proposito lo contrario del wall jump, que tiene su
  angulo propio (`min_angle`) y te lo impone porque ahi el rebote es una forma de movimiento del
  personaje. Aca la pared solo devuelve lo que le trajiste: la salida se elige con COMO LLEGAS.
- **La inclinacion sale gratis.** La reflexion conserva la tangencial entera, vertical incluida, asi
  que llegar subiendo hace salir subiendo sin ningun knob que lo herede aparte. Hacia abajo no: ahi
  entra el piso de 0 grados.
- **La subida NO se suma aparte**, a diferencia del wall jump. Sumarla torceria hacia arriba el
  angulo que la reflexion acaba de fijar, y ese angulo es justo lo que este gesto promete respetar.
  La potencia es la misma bolsa que la del wall jump (empuje y subida combinados), solo que
  repartida por tu angulo de entrada en vez de por los rangos.
- Llegar **sin velocidad** no deja rumbo que reflejar: ahi si salis hacia afuera del muro.

> [!important] Piso de angulo: `wall_bounce_min_exit_angle`
> Lo que apunte por debajo de ese angulo se **levanta hasta el**, conservando su rumbo horizontal.
> Por encima, la reflexion queda intacta.
>
> Es la **unica** excepcion al contrato, y nacio porque la reflexion pura tenia un agujero: en una
> pared vertical la vertical es tangente, o sea que la reflexion no la toca y llegar cayendo
> devolvia caer. El gesto se anulaba solo justo en el momento en que mas se lo busca — venis
> cayendo, buscas la pared para salvarte, y te escupia mas abajo todavia.
>
> **En 0** (el default) el piso es el horizonte: lo minimo es salir recto, nunca hacia abajo.
> **Subirlo** cambia lo que el gesto significa — con 30 toda llegada rasante o descendente despega
> hacia arriba, y el bounce pasa de corregir el rumbo a ganar altura. Negativo no existe a
> proposito: el gesto nunca te manda al pozo.
>
> Vale para las **dos mitades**: con el piso arriba de 0 el recorrido por la pared tambien trepa.
> Ahi se corrige el rumbo pero **no** la rapidez — la caida sigue contando para cuanto terreno
> cubris, solo que lo cubris de costado o trepando en vez de hacia el pozo.
>
> Corrige el angulo y **conserva el largo**, asi que mover el piso cambia hacia donde empuja el
> rebote, nunca cuanto. La potencia la sigue mandando su propio rango.
>
> Cayendo **a plomo** contra el muro no queda nada horizontal sobre lo que apoyarse: el lanzamiento
> se va por la normal y el recorrido sube, que es el mismo respaldo de llegar sin velocidad.

> [!warning] A ras del muro salis a ras del muro
> Con el piso en 0, entrar a 10° significa salir a 10°, rozando la pared. Es lo pedido, no un bug.
> Si al jugarlo raspa, el arreglo es **subir `wall_bounce_min_exit_angle`** — nunca tocar la
> reflexion, que es el contrato.

> [!danger] La reflexion se mide con `approach_velocity`, NUNCA con `velocity`
> `move_and_slide` reescribe `velocity` con lo que el cuerpo REALMENTE pudo moverse, y pegado a una
> pared eso borra la componente contra el muro. Reflejar esa velocidad devuelve el mismo vector
> tangente, asi que el bounce salia **siempre a 0°**, a ras de la pared, entrases como entrases: no
> quedaba angulo de incidencia que invertir.
>
> Por eso `Player` guarda `approach_velocity` justo antes del move: es la velocidad con la que
> LLEGAS. Cualquier cosa que quiera leer el angulo de un choque tiene que usar esa, no `velocity`.
> Lo mismo vale para la distancia del recorrido, que sufria el mismo recorte.

### Sus numeros

Viven en su **grupo propio** `Wall bounce` de `PlayerTuning`, no dentro de "Wall slide": son
dos gestos que se tunean por separado y mezclarlos obliga a leer veinte knobs ajenos para
encontrar cuatro. Queda pegado abajo del wall slide igual, que es de donde toma prestado lo que
no define (angulo, rangos de empuje y saturacion):

| Knob | Que hace |
|---|---|
| `wall_bounce_pause` | Cuanto DURA el recorrido. Mas corto que la pausa del wall jump: un gesto de paso con la misma espera se vuelve pesado. |
| `wall_bounce_power_min_percent` / `_max` | El rango de potencia, en porcentaje del wall jump **pleno**. Entre los dos interpola tu rapidez de llegada. |
| `wall_bounce_min_exit_angle` | Angulo minimo de salida, en grados sobre el horizonte. En 0 el piso es "nunca hacia abajo"; subirlo hace que el gesto gane altura. Vale para el recorrido y para el despegue. |
| `wall_bounce_travel_min` / `_max` | Los dos extremos de la distancia recorrida, en metros. |
| `wall_bounce_travel_speed_min` / `_max` | El rango de rapidez de llegada, en m/s, que mapea a esa distancia: en el minimo cubris `travel_min`, en el maximo `travel_max`, y de ahi para arriba satura. |
| `wall_bounce_travel_dir_min_speed` | Debajo de esta rapidez el recorrido sube en vez de seguir tu rumbo. Decide la DIRECCION, no la distancia. |

No hay knob de angulo de salida, y no es un olvido: el angulo **es** tu angulo de entrada. Ponerle
un numero encima romperia el contrato del gesto. Lo que **si** es knob es el PISO
(`wall_bounce_min_exit_angle`): no fija el angulo, solo dice por debajo de que no se baja, asi que
convive con la reflexion en vez de reemplazarla.

### Cuanta potencia entrega

El bounce vale entre **70% y 100% del wall jump pleno**, y donde caigas dentro de ese rango lo
decide **tu rapidez de llegada**. Una sola fraccion 0-1 mueve todo, igual que en el resto del
sistema; el porcentaje escala la trayectoria **entera** —empuje y subida por igual— asi que la
potencia sube sin torcer el angulo, que lo fija la reflexion.

- **La unidad de medida es el wall jump PLENO**, no el que saldria en esa situacion. Asi hay un solo
  numero que interpretar en vez de dos interpolaciones encadenadas.
- **Mide la velocidad ENTERA, no la tangencial.** En un rebote reflejado, llegar de frente es llegar
  fuerte. Medir solo la tangencial —como hace el rebote del slide— cobraba dos veces: de frente la
  tangencial vale cero, asi que devolvia el rebote mas debil justo cuando llegabas mas rapido.
- **El piso es alto a proposito** (70%): el bounce siempre vale la pena, incluso mal ejecutado. Es
  un gesto de transito, no algo que haya que clavar.
- **A tope iguala al wall jump pero no lo reemplaza**: el wall jump elige su angulo de salida y el
  bounce lo hereda del tuyo. Siguen sirviendo para cosas distintas, asi que empatar en potencia no
  vuelve decorativo al slide.
- La regla de **dejar afuera la caida por gravedad** (ver [[#Wall jump]]) no hace falta aca: el
  bounce satura en el wall jump pleno, asi que dejarse caer contra un muro no puede dar mas de lo
  que ya vale el rebote legitimo. No hay incentivo al reves que corregir.
- Los **rangos de empuje** los sigue mandando el wall jump: son forma de movimiento del personaje,
  no propiedad de este gesto. El bounce los comparte (`_wall_jump_speeds`) y solo los escala.
- **No espera al slide**: la espera corre aunque no haya enganche vivo. Este rebote deja el estado
  del slide apagado, asi que su recorrido vive fuera de la maquinaria de la rampa.
- **No consume ni recarga** recursos aereos, igual que el wall jump: la recarga la da el enganche
  del slide (ver [[#Enganche y despegue]]).

> [!warning] "Re-agarre" ya no nombra a esto
> Antes esta nota llamaba "re-agarre" al rebote por contacto, pero el mismo termino nombra volver a
> engancharse al muro durante el lock del rebote. Son cosas distintas: este gesto es **Wall Bounce**;
> "re-agarre" queda solo para el enganche bloqueado por el lock.

*(2026-09-18)*

## Atacar desde la pared

Se puede golpear deslizando, pero la pared **no es donde se cierra un combo**:

- **Solo los dos primeros golpes del combo aéreo** (`wall_slide_attack_max_steps`, en `PlayerTuning`).
  La cadena corta ahí y no llega a su finisher — nada de spikear al suelo ni empujar desde el muro.
  El corte cobra el recovery del combo, así que tampoco se puede repetir 1-2 a repetición.
- El tope se lee **al arrancar** la cadena: llegar a una pared a mitad de un combo aéreo no lo
  recorta, y despegarse no lo alarga. En tierra no existe.
- La regla es del wall slide, no del arma: vale para cualquier arma con combo aéreo (Espada y Mazo).
  El motor la recibe como `max_chain_steps` de `run_attack_sequence` — es contexto, no dato de la
  `AttackSequence`, que sale entera en el aire libre.
- El golpe no corta el slide: los `MoverSettings` de solo hang no tienen autoridad para cancelarlo
  (ver [[Mover y Floater]] > Reglas de autoridad).
- **Visualmente el golpe solo mueve el torso**: las piernas siguen el loop del slide y el maniquí
  no se despega del muro mientras pega (ver [[Player]] > Golpes por mitades de cuerpo).

La condición de las dos cosas es el **contacto** (`can_attach`), la misma que enciende la pose contra
la pared: lo que el maniquí muestra y lo que el combo deja hacer no se contradicen. *(2026-08-16)*

## Columpio al filo y transicion a agarre

Conectar el Brazo desde wall slide conserva el columpio de `PlayerWallSlide`: el filo es el eje
y el rumbo gira alrededor de el. El salto conserva la cuerda y cambia el plano del arco como antes.
Los parametros `ArmTuning.ledge_swing_*` controlan esa entrada y salida.

Al llegar a **0,5 m de la pose colgada**, el arco entrega el cuerpo a `PlayerArmGrab.catch_ledge`.
Ahi se queda agarrado y puede recorrer el filo con el stick (shimmy). No aplica otro impulso ni
monta solo la plataforma: para subir encima hay que **saltar**, y el **dash** devuelve a la cuerda.
Ver [[Ledge Grab]].

### Para que lado gira

El arco sale **hacia donde apunta la camara** a lo largo de la pared (en wall slide la camara mira
hacia donde vas, ver [[Camara]]). El sentido se decide una sola vez al enganchar
(`PlayerWallSlide._aim_swing_toward_camera`) y despues solo se sigue girando para el mismo lado.
Antes se elegia por parecido con el rumbo del slide, que no lleva la caida: enganchando por encima
del punto, o despues de bajar deslizando, el arco salia para el lado contrario. Aprobado por Tutupa
jugando. *(2026-11-10)*

### Si se termina la pared, quedas colgado de la cuerda

Mientras el columpio se apoya en la pared, perder el muro lo cortaba y salias volando. Ahora, si el
filo sigue **por encima tuyo** en ese momento, el arco entrega el cuerpo a la **cuerda del filo**
(`LEDGE_ROPE` de [[Ledge Grab]], el mismo agarre que desde el aire) con la velocidad que traias. Desde
ahi recoges cuerda con el stick hacia la pared y a 0,5 m de la pose colgada te agarras al filo para
trepar.

Si ya pasaste el filo por arriba, o es el espejo (filo abajo), perder el muro sigue soltando por la
tangente. Saltando (`SWING_FREE`) perder el muro no corta nada, como antes.

### Con el filo ABAJO, el columpio es el espejo

Si al engancharlo el filo queda **por debajo de los pies**, el arco se invierte: en vez de pasar por
debajo del punto y subir del otro lado, pasas **por encima** y bajas del otro lado. Todo lo que
depende de la altura se da vuelta junto:

| | Filo arriba | Filo abajo (espejo) |
|---|---|---|
| Donde la cuerda sostiene la rapidez | Por debajo del punto | Por encima del punto |
| Donde se abre la caida y el arco se drena | Pasada la altura del punto, hacia arriba | Pasada la altura del punto, hacia abajo |
| Cruce de la vertical que suelta | Por encima del punto | Por debajo del punto |
| Como termina | Agarrado al filo (0,5 m de la pose colgada, o las manos tocan un borde) | **Suelta**, nunca cuelga: seguis deslizando con el rumbo del arco |

Nunca termina colgado porque al filo de abajo no se cuelga nadie — es la misma regla que el
empujon desde el aire (ver [[Ledge Grab]]). Cuando el arco se queda sin rapidez, o el punto esta
casi pegado, suelta en vez de agarrar. `_swing_inverted` se decide una vez al enganchar y no cambia
durante el arco.

La trepada que empieza desde el aire es otro estado, no reemplaza el columpio de pared.
Su salto con contacto de muro tampoco suelta: entra en `LEDGE_JUMP` y conserva el ancla.

## Feedback visual

- Humo mientras se desliza: emisor `WallSlideSmoke` (`SmokeStylizedVFX`) hijo del player, que `PlayerWallSlide` prende/apaga al entrar y salir del slide. Sus nubes usan coordenadas de mundo, por lo que terminan de disolverse en la pared cuando el player se despega.
- Al despegar de un wall jump o un Wall Bounce (no al apretar: la pausa es quieta) se dispara el [[Trail de Viento Corporal]] con gradiente de brillo (`PlayerWallSlide._fire_wall_jump` → `BodyWindTrail.burst()`).
- Mientras se desliza, la camara se planta sola frente a la pared en vez de responder al stick, y se abre a vista 2D cuando la bajada es vertical seca (ver [[Camara]]).
- **Cadencia del clip de pared segun la rapidez**: con el slide enganchado, los clips de pared (`wall_slide_loop_animation` en el wall run y `wall_slide_fall_animation` en la caida) corren a un % que interpola entre `wall_slide_animation_speed_min_percent` y `wall_slide_animation_speed_max_percent` (`PlayerTuning`, subgrupo Animacion). La fraccion es `PlayerWallSlide.slide_speed_frac`: 0 en el arranque mas lento posible (`wall_slide_initial_speed_min`) y 1 en el techo actual de la rampa (`wall_slide_final_speed_max` con el sprint del momento, el mismo "pleno" del rebote y el brillo; en un Wall Impulse, el `max_speed` del carril). En la caida baja sola con el drenaje lateral. Pegado sin enganchar (la pose de aviso) y la entrada `slide_start_animation` corren al 100%. Con los dos en 100 no cambia nada. Se tunean desde el F3 (`ui/player_debug_menu.gd`).

## Wall Impulse

Un `StaticBody3D` con hijo `WallImpulseSurface` y su `WallImpulseTuning` convierte el wall slide en un carril. Captura el primer input horizontal tangencial para escoger el **sentido**, ignora el stick posterior, anula la caida y arranca con `initial_speed`; despues acelera con `acceleration` hasta `max_speed`. En una curva, el vector se recalcula como la tangente de la normal actual conservando el sentido inicial, asi no pierde velocidad al pasar de tramo curvo a recto dentro del mismo mesh. `angle_degrees` inclina el carril respecto a esa tangente: `0` horizontal, negativo baja y positivo sube.

**El carril es exclusivo**: mientras esta activo manda entero y la rampa del slide no interviene. Su velocidad puede superar el techo normal del wall slide; al perder contacto se entrega como momentum aereo y vuelve a respetar `momentum_max_speed`.

### Wall jump desde el carril

El rebote tiene la **misma forma** que el normal (rangos min/max interpolados por la velocidad del momento), pero los rangos son **por pared**: `wall_jump_h_min/max` y `wall_jump_v_min/max` viven en el `WallImpulseTuning`, no en el `PlayerTuning`. Asi un carril rapido puede tirar mucho mas lejos que un muro comun sin tocar el tuning del player.

- La fraccion se mide contra el techo **del carril** (`max_speed`), no contra el del slide. "Rebote pleno" significa "vas a tope EN ESTE riel"; con el techo del slide, un carril lento nunca habria llegado al rebote pleno.
- El **angulo** lo sigue mandando el player (`wall_slide_wall_jump_min_angle`): es forma de movimiento del personaje, no propiedad de la superficie.
- El sprint escala estos rangos por los mismos canales `WALL_JUMP_H` / `WALL_JUMP_V` que el rebote normal.

**Particulas:** `WallImpulseSurface` inyecta una senal verde aditiva permanente: crea un emisor por cada `MeshInstance3D` de la pared y lo dimensiona con el AABB real, asi las motas caen de toda la geometria desde el inicio. Una segunda rafaga movil y una `OmniLight3D` verde siguen el punto de contacto. Sus knobs viven en el mismo `.tres` de la pared.

## Por que rangos absolutos

La rapidez del slide **no se le suma a la que traias**: se entre con 5 o con 40, la rampa termina en el mismo techo y el rebote sale del mismo rango fijo. Lo que traias define el rumbo y donde caes dentro de los dos rangos, nada mas.

Eso es lo que hace que **la cadena entre paredes converja a un punto fijo en vez de escalar**. Sembrar el momentum de entrada y rebotar con multiplicadores sobre pisos y topes hace lo contrario: cada rebote se alimenta del anterior y la cadena espirala.

El costo es tener ~20 knobs en vez de ~14, pero todos en **m/s, m/s² o grados** — magnitudes con significado directo — en vez de multiplicadores abstractos cuya banda util hay que deducir.

## Verificacion

Chequeos de regresion: `world/wall_slide_probe.tscn` (cae pegado a una pared pidiendo el enganche y cuenta transiciones del estado de slide; sin flicker deben ser ~2) y `world/wall_impulse_probe.tscn` (captura el primer input tangencial y verifica que no cambie al alterar el stick).

Wall Impulse esta integrado y jugable: sus paredes (`assets/models/walls/wall_curve.tscn` y `wall_spiral.tscn`) estan colocadas 8 veces en `world/lvl_1_v_0_1.tscn`.

Estado **E2** (2026-12-07): integrada la cadencia del clip de pared segun la rapidez del slide
(`wall_slide_animation_speed_min/max_percent`), pendiente del playtest de Tutupa. Antes **E3**: baja de E4 por el paso a la cuerda al terminarse la pared (2026-09-23), pendiente de
probarse jugando. Antes aprobado por Tutupa jugando (2026-09-23), incluido el columpio con su espejo
con el filo abajo. La base ya estaba aprobada (2026-08-27 y 2026-08-17: rampa, rangos absolutos, angulo de
arranque, freno hacia atras y rebote por rangos).

`tools/check_ledge_swing_below.gd` (por MCP con el juego entero) verifica el espejo: sube, cruza por
encima del punto, baja del otro lado y suelta sin colgarse.

## Relacionado

- [[Sprint]]
- [[Movimiento Base]]
- [[Launcher y Aire]]
- [[Momentum y Bump]]
- [[Camara]]
- [[Ledge Grab]] — el columpio al filo es un rumbo de este sistema
- [[Afterimages]] — siluetas mientras desliza; le gana al sprint si se dan los dos
- [[Traversal]]

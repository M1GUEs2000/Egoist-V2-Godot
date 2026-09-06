---
title: Wall Slide y Wall Jump
tags:
  - egoist
  - gameplay
  - sistema
  - traversal
status: active
system_status: E3
hito: H1
---

# Wall Slide y Wall Jump

Movimiento de pared implementado como modulo componible `PlayerWallSlide` (nodo hijo `WallSlide` del player). `Player` orquesta; la decision fina vive en el modulo. Tuning en `PlayerTuning` grupo `Wall slide`.

## El modelo: rampa en dos fases

El slide es **un solo tramo de aceleracion**. Al enganchar se arranca en una velocidad inicial y se acelera hacia una velocidad final; al tocar la final empieza la caida.

Los dos extremos salen de **rangos**, y el punto dentro del rango lo elige un solo numero: que tan rasante se llego, medido contra `move_speed` (tangente 0 → min, tangente >= `move_speed` → max). Llegar lanzado da un tramo mas rapido **y** un techo mas alto.

| Fase | Que pasa | Knobs |
|---|---|---|
| **1 — Rampa** | Acelera de la velocidad inicial a la final. La pared **sostiene**: no se cae nada. | `wall_slide_initial_speed_min/max`, `wall_slide_final_speed_min/max`, `wall_slide_acceleration` |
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
- Mientras se desliza se aplica presion constante contra la pared (`wall_slide_press_speed`) que sostiene el contacto fisico.
- Se cancela al tocar suelo, dashear, ser lanzado, recibir bump o entrar en stun.
- API: `apply_slide_velocity`, `update_after_move`, `try_wall_jump`, `cancel`, `blocks_move_input`.

## Wall jump

- Contra una pared, el boton de salto SIEMPRE produce el rebote, nunca un salto vertical ni el doble salto: si el slide no esta activo ese frame pero hay contacto real, se re-detecta la normal y rebota igual.
- **Unica excepcion**: enganchando un interactuable del Brazo desde el slide, el recorrido pasa a ser de la pieza y ya no hay pared que rebotar. El impulso hacia afuera del muro que se ve es el arco, no un wall jump — lo que si sale es el **golpe visual** del rebote, para que se lea como que rebotaste el muro (ver [[brazo-interactuables|Interactuables del Brazo]]).
- Es un **impulso de la pared**, no un salto del jugador: no consume el doble salto ni lo recarga. La recarga la da el **enganche** del slide, no el rebote (ver [[#Enganche y despegue]]).
- **Todo sale de una sola fraccion 0-1** (`_wall_jump_power_frac`): rapidez horizontal, subida y angulo se interpolan con ella entre su minimo y su maximo. Sin multiplicadores ni pisos por separado.

| Pieza | Como sale |
|---|---|
| Horizontal | `lerp(wall_jump_h_min, wall_jump_h_max, frac)` |
| Vertical | `lerp(wall_jump_v_min, wall_jump_v_max, frac)` |
| Angulo | `lerp(90°, wall_slide_wall_jump_min_angle, frac)` |

- La fraccion mide **la velocidad del sistema que este mandando**, no la del cuerpo: `_slide_speed` (la rampa) en una pared normal, la del riel en un Wall Impulse, y la velocidad real sobre el plano solo en el re-agarre, cuando el slide ya se corto y no hay rampa que leer. **Deja afuera la caida por gravedad**: si la caida contara, colgarse de la pared valdria mas que deslizarla bien — el incentivo al reves.
- **Satura en `wall_slide_wall_jump_full_power_percent`** del techo del slide. Eso crea una **meseta** arriba en vez de un pico exacto: todo el tramo final de la rampa, mas la ventana de hold, entrega el 100%. No hay que clavar un frame.
- El **angulo** se mide desde la cara de la pared: a rebote pleno se sale al `min_angle` (rasante, nunca menos, para no rozar el muro); sin velocidad lateral se sale perpendicular (90°, recto para atras). Tener H y V por separado ya define la inclinacion vertical; el `min_angle` solo reparte la salida **horizontal** entre alejarse del muro y seguir de largo.
- El calculo vive en `_wall_jump_velocity`, que comparten el salto real y la flecha de debug, asi nunca difieren.
- **Rebote desde un apoyo que no es la pared** (`launch_from_support`): rapidez y subida son las plenas (los `max`, con sprint) — colgado no hay rampa que medir, y medirla daria el minimo justo cuando el salto tiene que ser el mas fuerte. El **rumbo lo elige el stick**; sin stick sale hacia afuera del apoyo. No reparte la salida entre normal y rumbo lateral como el rebote de pared: sin rampa ni rumbo previo, esa mezcla empuja contra el muro. Lo usa el agarre del [[brazo-interactuables|Brazo]].
- Durante `wall_slide_wall_jump_lock_time` el rebote manda: input de movimiento y re-agarre quedan bloqueados; el lock se corta al tocar suelo.
- **Flecha de debug** (`wall_slide_show_jump_arrow`): mientras se desliza, una flecha de ~2 m apunta al angulo real de lanzamiento segun la velocidad del momento.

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

## El columpio al filo

Enganchar un borde con el Brazo **deslizando** no corta el slide: el rumbo pasa a girar alrededor del
filo como una cuerda. Es un rumbo distinto del mismo sistema — rampa, freno y wall jump siguen
intactos — asi que vive aca y no en `PlayerArmGrab`. La regla completa esta en [[Ledge Grab]] >
Columpio desde el wall slide.

Lo que el columpio le pide al slide, y por que:

- **`update_after_move` no corta nada mientras el eje viva.** Ni perder el contacto, ni el piso. El
  arco se despega y vuelve todo el tiempo, y cortarlo por contacto lo mataba a mitad de vuelta. El
  aterrizaje de `Player` respeta la misma excepcion.
- **La caida acumulada se descarta.** Sumada encima deformaba el circulo, y en los arcos largos
  terminaba arrancandote de la vuelta.
- **Por debajo del filo la rapidez tiene piso; por encima se abre la fase de caida.** Sin abrirla, la
  rampa seguiria acelerando y el columpio no terminaria nunca.
- **Quedarse sin muro por debajo del filo es lo unico que lo suelta** aunque se siga apretando, y se
  pregunta con un rayo, no con `is_on_wall()`.
- **El wall jump se puede usar colgado, y no suelta la cuerda.** Te despega del muro igual que
  siempre, pero el eje aguanta y convierte ese empuje en giro: el plano del arco deja de ser la
  pared. Sale a 90 grados y no a 45, y la rapidez del arco solo le suma modulo.
- **Saltar te saca del estado.** `is_sliding` pasa a false apenas te despegas, aunque el arco siga
  corriendo: contas como aereo. El slide es la maquinaria del columpio, no su estado — sin esa
  division la camara seguia tratandote como pegado a la pared en pleno vuelo.
- **El stick no manda mientras el eje viva.** Ni el freno ni el volanteo corren: el rumbo y la
  rapidez los decide el arco. Volantear reproyecta el rumbo contra el plano de la PARED, que
  despues del salto es justo el plano al que el rumbo es perpendicular — lo aplastaba a nada.

## Feedback visual

- Humo mientras se desliza: emisor `WallSlideSmoke` (`SmokeStylizedVFX`) hijo del player, que `PlayerWallSlide` prende/apaga al entrar y salir del slide. Sus nubes usan coordenadas de mundo, por lo que terminan de disolverse en la pared cuando el player se despega.
- Mientras se desliza, la camara se planta sola frente a la pared en vez de responder al stick, y se abre a vista 2D cuando la bajada es vertical seca (ver [[Camara]]).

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

Estado **E3**: regresa de E4 por el columpio al filo (2026-09-03) — el modulo cambio, asi que la
aprobacion de feel del codigo anterior no se hereda. La base sigue aprobada por Tutupa jugando
(2026-08-27 y 2026-08-17: rampa, rangos absolutos, angulo de arranque, freno hacia atras y rebote por
rangos); lo que falta re-aprobar es el slide con el columpio encima.

## Relacionado

- [[Sprint]]
- [[Movimiento Base]]
- [[Launcher y Aire]]
- [[Momentum y Bump]]
- [[Camara]]
- [[Ledge Grab]] — el columpio al filo es un rumbo de este sistema
- [[Afterimages]] — siluetas mientras desliza; le gana al sprint si se dan los dos
- [[Traversal]]

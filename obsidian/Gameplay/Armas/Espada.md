---
title: Espada
tags:
  - egoist
  - gameplay
  - arma
  - combate
status: active
system_status: E2
hito: H1
---

# Espada

Arma base / equilibrada. Velocidad media. Sirve para mantener el flujo del combate. En Godot V2 vive en `combat/weapons/sword/` con `Sword` y `SwordTuning`.

**Habilidad especial:** si matas a un enemigo con X cargado, recuperas 1 barra de meter para usar de nuevo.

## Terrestre

| Input                | Descripcion                                                                                                                |
| -------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| Combos de X y de Y   | Ver [[#Combos]]. |
| X cargado            | Corte pasante: avanzas recto en la pose de `Sword_Dash` (congelada) y atraviesas a TODOS los enemigos del camino, a cada uno le sale un tajo potenciado. Terminas donde se acaba la distancia; una pared te frena. No es el dash: es un Mover propio. Rompe armadura. |
| X cargado sweet spot | El mismo corte pasante. Cada enemigo cortado queda stuneado `ground_charged_x_sweet_launch_delay` (0.4 s) con su propio timer, que arranca al cortarlo: salen en el orden en que los atravesaste, disparados 5 m hacia arriba con el humo del push detras. La subida es un **launcher de verdad**: primero el recorrido y, ya en el aire, su stun (`ground_charged_x_sweet_launch_stun`), que lo acuesta y pone la animacion de launcher. El stun del corte dura exactamente la espera. |
| Tap adelante + X (lock-on) | Vueltas estaticas: no mueven al Player, no empujan al enemigo y nunca sueltan onda en piso. RT gasta medio meter, activa el brillo y repite la vuelta mas veces. |
| Tap atras + X (lock-on) | Animacion del launcher con golpe de hoja normal y retroceso del Player; no eleva ni mueve al enemigo. Si RT esta presionado al llegar X dentro de `tap_back_x_window`, gasta medio meter, el retroceso sale mas lejos y mas rapido, y **a mitad del swing se desprende una onda de corte** que atraviesa a todo lo que toca (ver [[VFX]]). |
| Y cargado            | Launcher. Area pequena/media. Gasta 1 barra (con kill window, como el X cargado); sin barra cae al tap normal. *(2026-07-28: antes era gratis)* |
| Tap atras + Y (lock-on) | Launcher sin gastar barra que eleva solo al enemigo. "Atras" se calcula alejandose del objetivo lockeado y Y debe llegar dentro de `tap_back_y_window`; al iniciar, el Player vuelve a encarar al objetivo y limpia su momentum horizontal. |
| Tap adelante + Y (lock-on) | En aire reproduce el launcher al reves: 2 golpes normales o 4 al mantener RT (cuesta 0.5 barras); el tercer remate usa un Pusher curvo para el Player y empuja al enemigo. El Pusher solo sale si esa ventana conecto; `pusher_at` decide si sale junto o despues del push enemigo. Y debe llegar dentro de `tap_forward_y_window`. |
| Y cargado sweet spot | Golpe hacia arriba que sube a los enemigos un poco. Despues te elevas con otro Y. Aumenta un poco el AOE.                  |
| Ataque X + Salto     | X y, dentro de `x_jump_window` (0.15 s), salto: un launcher con el clip `Sword_Launcher` que sube a Player y Enemy, gratis y sin sweet spot. Nace del Y cargado de suelo pero tiene su propia secuencia (`sword_x_jump.tres`) y se tunea aparte. Solo X primero y solo desde el suelo; salto primero es un salto normal. El salto se consume y el tap X que ya salio se reemplaza. Con RT gasta `x_jump_meter_cost` (0.5), brilla y aplica los bonos `rt_*` y los `repeat_with_meter` del paso. *(2026-10-07)* |

## Aereo

| Input                | Descripcion                                                                                                                                                                        |
| -------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Combos de X y de Y   | Ver [[#Combos]]. |
| X cargado            | Te lleva hasta el enemigo. Recorrido recto en la pose de `Sword_Dash` (Mover propio, no el dash) que **siempre persigue** al objetivo hard o, sin hard, al soft (que puede ser un bloque de traversal: lo persigue hasta su nucleo); sin objetivo va recto. Le pega al PRIMER enemigo que toca, sigue hasta quedar pegado a el (`charged_x_hit_gap`, 0.9 m de su centro) y remata con el primer golpe del combo aereo (`charged_x_follow_up`), que cuelga a Player y enemigo 0.1 s con gravedad 0. *(2026-09-29)* |
| X cargado sweet spot | **Stab_State**: el recorrido persigue igual y, al conectar, te clavas al enemigo (el stab no hace daño). Quedan pegados como un solo cuerpo: Floater de 1.5 s con gravedad 0.05 y despues caen juntos, a la misma altura y sin que los cuerpos se empujen; la camara queda a 10 m mirando la pelvis mientras dura, en la pose `Sword_Stab_Idle`. Cuatro salidas: **salto** = rebote de wall jump al 100 % a 45 grados hacia el stick (neutro: 90, derecho arriba), sin gastar el doble salto, pega y empuja al enemigo al lado contrario; **X** = el combo aereo desde el golpe A; **atras + X** (alejandose del enemigo) = spike, el remate del tercer golpe del combo aereo; **adelante + X** (hacia el) = lo saca hacia arriba y adelante con el push de tap atras + Y aereo. Sin salida, a los 2 s te soltas solo con un enemy bounce. Dodge, Y y el Brazo no salen mientras dura. *(2026-10-09)* |
| Tap adelante + X (lock-on) | Vueltas con Floater y sin onda. RT + medio meter usa mas vueltas y Floaters RT propios para Player y Enemy. |
| Tap atras + X (lock-on) | Una vuelta y retroceso corto, sin onda. RT usa mas vueltas, retroceso largo y Floaters propios; **a mitad del swing** suelta la onda de corte, con launcher aereo independiente. |
| Y cargado            | Tres golpes seguidos con las animaciones del combo aereo, y un remate que saca al enemigo en diagonal hacia abajo (30 grados, alejandose del jugador). Gasta 1 barra; sin barra cae al combo aereo normal. |
| Tap atras + Y (lock-on) | Plunge sin barra: hachazo y, al cerrar el swing, Player y enemigo golpeado caen juntos. En whiff el Player tambien cae. El tap se lee contra el eje jugador-objetivo y fija el facing al enemigo durante el hachazo. |
| Tap adelante + Y (lock-on) | Vuelta final, Mover de avance hacia el objetivo y push al enemigo, a diferencia de la variante terrestre. |
| Y cargado sweet spot | Los dos primeros golpes van repetidos (A B A B) y despues entra el MISMO remate en diagonal: cinco golpes en vez de tres. Cuesta lo mismo que la version normal — el premio es el largo del gesto, no un final distinto. |

## Combos

Estado actual: **E2, pendiente de probar jugando**. Las cuatro cadenas viven en
`data/weapons/sword/attacks/`: `sword_ground_combo` / `sword_heavy_ground_combo` y
`sword_air_combo` / `sword_heavy_air_combo`.

**X/Y comparten el avance:** cada tap elige el perfil de ese boton en la posicion actual,
sin reiniciar la cadena. `X X Y` ejecuta el tercer golpe de Y; `Y Y espera X` entra al
primer golpe de la rama de espera de X. Dentro de una rama tambien se puede cambiar:
`Y Y espera X Y` termina con el segundo golpe de la rama de Y. Los unicos golpes automaticos son
los **dobles cortes** de X terrestre (ver abajo): dos pasos con un solo press (`auto_advance`). Por
eso X e Y se alinean **por press**, no por indice de paso (`AttackSequenceRunner._same_press_index`):
`X X X Y` saca el cuarto golpe de Y y `Y Y Y X` la estocada final de X. *(2026-11-11)*

**Y en la rama extendida de X saca el finisher de Y** (pedido de Tutupa, *2026-11-12, E2*). Las
ramas largas de X (`X X espera X X X`, `X X X espera X X`, `X X espera X espera X X`) tienen un press
mas que su par de Y. Si apretas Y en un press de la rama de X que ya no tiene siguiente en Y, sale
el **ultimo golpe** de la rama de Y que cuelga de la misma espera y el combo termina:
`X X X espera Y` y `X X X espera X Y` sacan los dos el slam de `Y Y Y espera Y`. Donde las ramas
coinciden (`X X espera X Y` -> segundo golpe de `Y Y espera Y Y`) se sigue alineando por press;
`X X espera X X Y` vuelve a sacar ese segundo golpe, el finisher de esa rama de Y.
Solo va de X a Y: X en la rama de Y alinea por press como siempre.

"Espera" = dejar pasar `wait_threshold` (X: 0.20 s; Y: 0.13 s, segun el boton que pide entrar en la rama) despues de terminar el golpe, dentro de
`chain_window` (0.35 s). Cada golpe sostiene al Player 0.3 s. F1 muestra las plantillas
con un solo boton y recuerda que se pueden alternar X/Y.

| Contexto | Plantillas X | Plantillas Y |
|---|---|---|
| Tierra | X X X X ? X X espera X X X ? X X X espera X X | Y Y Y Y ? Y Y espera Y Y ? Y Y Y espera Y |
| Aire | X X X ? X X espera X X ? X X espera X espera X X | Y Y Y ? Y Y espera Y Y ? Y Y espera Y espera Y |

**Aviso de espera:** cada entrada efectiva en una rama, incluida la segunda espera aerea, dispara el mismo estallido del checkpoint (`VfxSweetSpotActivate`) a 1 m sobre los pies del Player: blanco para X y rojo para Y. Lo decide el boton que abre esa rama, tambien al mezclar X/Y. No aparece por solo dejar pasar tiempo ni en los golpes siguientes sin otra espera. Escena, offset, escala, brillo y colores en `SwordTuning.wait_branch_vfx_*`.

**Y aereo, golpe por golpe** (pedido de Tutupa, *2026-11-11, E2*). Floater del Player en cada golpe
(tiempo / gravedad). **Empujoncito al conectar:** todo golpe sin Mover propio que PEGA sube un poco al
Player: Mover FORWARD a 45 grados, v3, 0.45 m (~0.15 s), y al terminar el Floater de ese golpe. Un
swing al aire no lo cobra. Vive en `AttackMovementProfile.player_hit_travel` (ver [[Mover y Floater]]).

| Combo | Golpes |
|---|---|
| Y Y Y | diagonal arriba -> abajo izq -> der (0.2 s / 0.1) · diagonal abajo -> arriba der -> izq (0.25 s / 0) · diagonal arriba -> abajo izq -> der (0.25 s / 0.1) que empuja al enemigo en diagonal hacia abajo (push -25 grados, v20, un rebote, el de siempre) |
| Y Y espera Y Y | los dos primeros iguales · el Player sube con un Mover **PARTIAL** de 1.5 m en diagonal hacia arriba (FORWARD a 45 grados, v20; Floater 0.2 s / 0.1) y el enemigo sale con un **push especial** suave en diagonal hacia arriba (55 grados, v10), sin empujoncito · **push especial** en diagonal hacia arriba (45 grados, v18; Floater del Player 0.25 s / 0.1) *(2026-11-12)* |
| Y Y espera Y espera Y | los tres primeros iguales · **doble corte** de un press: diagonal abajo -> arriba der -> izq + horizontal izq -> der que empuja al enemigo en diagonal hacia abajo (push normal -45 grados, v20, **un rebote al 50 %**: `floor_bounce_decay_percent = 50`); los dos con 0.25 s / 0.1 *(2026-11-12)* |

- Elegidos por mi, sin pedido: v18 del push hacia arriba, v20 del push del remate del doble corte, el Floater de los
  dos golpes del doble corte y los clips (los de siempre: `Regular_A/B/C`).
- El golpe del push hacia arriba conserva el corte vertical arriba -> abajo que tenia.

**X aereo, golpe por golpe** (pedido de Tutupa, *2026-11-11, E2*). Cada golpe declara su Floater
(tiempo / gravedad, `float_duration` / `float_fall_scale`) para Player y enemigo; en los golpes que
empujan, el Floater es solo del Player y el enemigo sale con el push:

| Combo | Golpes |
|---|---|
| X X X | vertical arriba -> abajo (0.15 s / 0.1) · diagonal abajo -> arriba der -> izq (0.2 s / 0) · **doble corte**: dos diagonales arriba -> abajo der -> izq (0.2 s / 0.1); el segundo conserva el remate de siempre (push -30 grados, v25, un rebote) |
| X X espera X X | los dos primeros iguales · **doble corte** de horizontales der -> izq, cada uno con un Mover UP de 1 m para Player y enemigo en modo PARTIAL (0.15 s / 0.1) · vertical arriba -> abajo (0.2 s / 0.1) con el **push especial** recto (20 grados, v17, un rebote que pierde 50%) *(2026-11-12)* |
| X X espera X espera X X | los tres primeros iguales (la segunda espera se mide tras el doble horizontal) · **dos presses**: estocada con el **push especial** recto (20 grados, v17; Player en Floater 0.2 s / 0.1) · estocada que sale al llegar: Mover FORWARD 5 m con **tracking 3D** que persigue al enemigo (`AFTER_MOVER`, `tracking_requires_target`: sin enemigo no hay Mover y pega en el lugar) y push normal vertical hacia abajo (-90 grados, v15, un rebote que pierde 50%) *(2026-11-12)* |

- Los remates que no pediste cambiar (push del X X X y del X X espera X X) se quedaron como estaban.
- Estocadas: clip `Sword_Dash` y carta recta, como en tierra.
- Los Movers del enemigo (UP 1 m, adelante 4 m) necesitan que el golpe quiebre la poise.

**X terrestre, golpe por golpe** (pedido de Tutupa, *2026-11-11, E2*). "Doble corte" = un press, dos
golpes seguidos (el primero con `auto_advance`), cada uno con su ventana de dano:

| Combo | Golpes |
|---|---|
| X X X X | diagonal abajo -> arriba der -> izq · horizontal izq -> der · **doble corte**: diagonal abajo -> arriba der -> izq + diagonal arriba -> abajo der -> izq · **estocada** que empuja al enemigo hacia adelante (push 0 grados, v15) |
| X X espera X X X | los dos primeros iguales · **estocada** con el push especial horizontal (20 grados, v17) · **doble corte** de dos diagonales iguales arriba -> abajo izq -> der: primero avanza el Player (Mover FORWARD 5 m, v25, `AFTER_MOVER`) y al terminar salen los dos golpes · **estocada** con el push especial horizontal (20 grados, v17). *(2026-11-12; reemplaza la estocada con Mover y el slam)* |
| X X X espera X X | los tres primeros iguales (la espera se mide tras el doble corte) · diagonal arriba -> abajo der -> izq con el **push especial** diagonal hacia arriba (70 grados, v17) · vertical abajo -> arriba en la que primero el Player sube en diagonal tras el enemigo (Mover FORWARD 5 m a 45 grados, `pitch_degrees`, `AFTER_MOVER`) y al terminar sale el golpe, que empuja recto con el **push especial** a 0 grados (v17; a 0 no hay cuspide, asi que no saca camara lenta). Su push se arma al salir el golpe, no al arrancar el Mover (`AttackMovement.arm_deferred_push`). *(2026-11-12)* *(2026-11-12)* |

- Las estocadas de X usan el clip `Sword_Dash` y la carta recta (`vfx_slash_recto` en `slash`,
  `cut = "tabla"`, offset (0, 1, -1.8)).
- Las diagonales abajo -> arriba y el vertical abajo -> arriba del final usan los clips de siempre
  (`Regular_A/B/C`, `Sword_Launcher`): la carta sale orientada por `cut`, pero la hoja la dibuja esa
  animacion, que no barre en esa direccion. Pendiente de clips propios.
- Los pushes "especiales" sacan la camara lenta en la cuspide, la estrella y el Brazo-link del
  [[Push]] especial: cada golpe declara su arco y apunta a `push_especial.tres` en `especial` (hay
  uno solo, *2026-11-12*). A 0 grados o hacia abajo el arco no sube y la cuspide no arranca.
- **Los pushes rectos o hacia arriba de las ramas de espera de X son especiales**; los que bajan
  (diagonal abajo o abajo) son normales (Tutupa, *2026-11-12*). Los de la cadena principal siguen
  normales.
- La camara lenta del especial solo sale si el push **sube**: la cuspide es el punto donde deja de
  subir, y un push plano o hacia abajo nunca la tiene (`EnemyBase.push`). Por eso las estocadas
  "rectas" de las ramas salen a **20 grados**, no a 0. *(2026-11-12)*
- El avance de 5 m de `X X espera X X X` persigue solo en horizontal (`tracking_vertical = false`):
  el Player no deja el piso aunque el enemigo ya este en el aire, y el combo sigue en tierra.
- Los Movers del Player que van a buscar al enemigo (los dos de 5 m terrestres y la estocada de 4 m
  aerea) tienen `tracking`: lo persiguen en 3D y frenan a 1.5 m para pegar ahi. El de `X X X espera X X`
  conserva `pitch_degrees = 45` solo para cuando no hay objetivo. *(2026-11-12)*

**Y terrestre, golpe por golpe** (pedido de Tutupa, *2026-11-11, E2*). Las ramas son las mismas que
las de X; cambian los cortes y lo que le hace cada golpe al enemigo:

| Combo | Golpes |
|---|---|
| Y Y Y Y | horizontal izq -> der · diagonal arriba-abajo der -> izq · otra diagonal der -> izq · **estocada** (`Sword_Dash`, carta recta `vfx_slash_recto`) que empuja al enemigo recto (push 0 grados, v22) *(2026-11-12)* |
| Y Y espera Y Y | los dos primeros iguales · **estocada** con el **push especial adelante** (25 grados, v15) *(2026-11-12)* · **estocada** en la que primero avanza el Player (Mover FORWARD 4 m, v20, `AFTER_MOVER`) y recien al terminar sale el golpe, con el **push especial** diagonal hacia arriba (70 grados, v17) *(2026-11-12)* |
| Y Y Y espera Y | los tres primeros iguales · **dos golpes de un press** *(2026-11-12)*: (1) vertical abajo -> arriba (`Sword_Launcher`, `auto_advance`) con push especial a **90 grados** (v17) y Mover UP de 5 m del Player (v20, Floater 0.2 s) · (2) **slam** vertical arriba -> abajo: Mover DOWN (8 m, v30, frena en el piso) para Player y enemigo y `slam` (baja al enemigo a 30 m/s, 0.7 s en el piso), asi baja pegado a la hoja; suelta la **onda circular** a la mitad del radio (`ring_wave_slam_radius` 3.5 m vs 7 del Proyectil) **al tocar el piso**: el Mover DOWN del Player frena con FLOOR y recien ahi nace el anillo (`Sword._on_player_mover_finished`); si el recorrido se corta de otra forma, no sale |

- Las estocadas de la rama de espera usan el clip `Sword_Dash` y `cut = "tabla"` (la carta es la del clip); la de `Y Y Y Y` lleva la carta recta como las de X.
- La segunda estocada usa `animation_timing = AFTER_MOVER` en su `player_travel`: el Mover arranca
  primero y el clip y la ventana de daño salen al cerrarse. Es el primer `.tres` que lo usa.
- Los clips de los golpes no cambiaron (solo los cortes): el arco de la hoja lo sigue dibujando la
  animacion de siempre. `test_sword_combo_routes` ya no le exige a X ni a Y terrestres el patron de
  diagonales: solo cortes validos y la misma estructura por press.

**Avance aereo:** en Y, los dos primeros golpes y el primer vertical de la rama avanzan hacia
el objetivo; en X avanzan todos salvo el ultimo del doble corte de X X X y las estocadas, que
traen su propio Mover o push. El remate conserva su propio push. El enemigo retrocede el 80% del avance,
sin sumarle el knockback del stun (ver [[Combate]]).

**Slam** (`AttackStep.slam`): si el golpe stunea, el enemigo queda acostado y se levanta.
En piso se acuesta en el lugar; en aire baja a `slam_down_speed` (30 m/s) y aterriza acostado.
Lo usan el remate de `Y Y Y espera Y` y el de `X X espera X X`. Ver [[Stun]].

El push de Y congela el doble de hitstop que el de X (`heavy_push_hitstop_scale`) y el push repetido no
pierde fuerza (`PushSettings.repeat_push_decay_percent` = 0). Ver [[Combate]].

## Estado Godot

X cargado aereo rehecho (floater contra enemigo en el aire; sweet spot invisible de ida y vuelta):
sweet spot aprobado por Tutupa jugando (2026-09-29); el remate del normal, verificado por MCP y pendiente de probar jugando. Regresion de E4 a E3 por este cambio.

- **Casi todo el arma son datos.** Los dos combos, los cuatro taps direccionales y los cargados X/Y
  corren por el runner de secuencias (`WeaponBase.run_attack_sequence`): cada uno es
  un `AttackSequence` en su propio `.tres`. En `sword.gd` queda solo lo que no es dato — si el gesto
  cuesta barra, si exige estar en el aire, encarar al objetivo, los locks de facing/movimiento y el
  fallback sin barra. Ver [[Armas]] > Los combos tambien son datos. *(2026-07-30)*
  El metodo sigue siendo de `WeaponBase`, pero el motor ya no: vive en `AttackSequenceRunner`, un
  nodo hijo del arma. Para tocar como encadena un combo se va ahi, no a `weapon_base.gd`; para tocar
  cuanto empuja se va a `AttackMovement`. Ver [[Armas]] > Donde vive que cosa. *(2026-08-04)*
- El hitbox cuelga del hueso de la mano y el arco de cada golpe lo dibuja su `AttackClip`; el swing
  procedural ya no existe. Ver [[Contrato AttackClip]].
- Tap X/Y usa la misma cadena de combo terrestre/aerea; solo el cargado bifurca por slot.
- El launcher comun de la Espada fija el facing al target bloqueado y corta input/momentum horizontal durante el swing. Y cargado terrestre y sweet spot del X elevan tambien al Player.
- Los gestos `tap atras/adelante + Y` solo se arman desde input de movimiento neutral y consumen la primera direccion al salir de neutral. Girar el stick de forma continua no debe crear un especial al atravesar esas direcciones.
- Los cuatro gestos direccionales de X/Y, sus ventanas y sus rutas de suelo/aire se documentan en [[Taps Direccionales]].
- El meter button (`meter_button`, RT — el mismo que carga el sprint, ver [[Meter]] > El meter button) combinado con `tap adelante/atras + X` cuesta `tap_x_meter_cost` y activa flash y valores mejorados. Adelante X nunca dispara; atras X dispara con RT, y suelo y aire definen launchers independientes.
- Mantener X despues de cualquier tap X direccional sigue cargando desde ese mismo press: la hoja muestra el progreso durante el tap, pero el cargado no se ejecuta hasta que hayan terminado tanto sus vueltas como su Mover. El float aereo de carga tambien espera ese cierre para no competir por la autoridad vertical. El flash RT usa un overlay HDR rojo-anaranjado sobre todas las mallas reales de `Visual`, y su duracion la calcula la propia secuencia (`automatic_sequence_duration`), asi que cambiar pasos o repeticiones no lo desincroniza.
- **X cargado de suelo = corte pasante.** `ground_charged_x_sequence` es un paso con choreography `ground_charged_x` y un `player_travel` FORWARD, `stop_on` DISTANCE|WALL y `maintain_animation` (la pose de `Sword_Dash` queda congelada mientras viaja). `Sword` abre el `ChargedXDashHitbox` + barrido mientras el Mover dure, saca `LAYER_ENEMY` de la mascara del Player para atravesar cuerpos, y cobra una vez a cada Hurtbox (el array del barrido es el mismo `_already_hit` del hitbox). Cada impacto saca el tajo potenciado (`_spawn_hit_vfx`). El sweet spot lanza a cada enemigo con `EnemyBase.request_mover(..., with_smoke = true)` tras su timer, independiente de la rutina del arma. *(2026-09-29)*
- **X cargado AEREO = recorrido con tracking.** `charged_x_sequence` es un paso `air_charged_x` con el mismo tipo de `player_travel` que el de suelo (FORWARD, DISTANCE|FLOOR|WALL, `maintain_animation`). Antes de arrancar encara al objetivo; en cada frame `Mover.steer` lo reorienta en 3D. El primer contacto cobra el golpe, apaga el `Area3D` y pide un tramo extra (copia del `player_travel`, sin FLOOR) hasta `charged_x_hit_gap` del centro del enemigo; al cerrar la ventana encara al enemigo y corre `charged_x_follow_up` (`sword_air_charged_x_follow.tres`: copia del golpe A del combo aereo con `paid_meter`, floaters 0.1 s / 0 para Player y enemigo en su perfil y `overrides_air_hit` para que el air-hit-stall generico no los pise). El launcher `rt_only` del sweet spot, el `force_dash` y el teletransporte atras ya no existen. *(2026-09-29)*
- **Sweet spot aereo = Stab_State.** `SwordStab` (`combat/weapons/sword/sword_stab.gd`, hijo `Stab` de la Espada) es dueño del cuerpo: al conectar el recorrido (con `damage` 0 en el `ChargedXDashHitbox`), `Sword` le pasa el Hurtbox diferido y el stab stunea al enemigo, lo sujeta con `hold_in_place` y lo arrastra cada frame con `move_and_collide` a `stab_gap` del Player. Solo se clava si el enemigo ya no aguanta poise (`can_accept_vertical_control`). Las salidas entran por los verbos de `WeaponBase` `is_stabbing` / `try_stab_jump` / `try_stab_x`: el salto lo consulta `Player._on_jump` antes del wall jump; X lo intercepta `PlayerCombat` antes de los taps direccionales, y el stick se mide contra el enemigo clavado, no contra el lock-on. La pose la pone `PlayerAnimationController._update_stab_visual` (`stab_animation`, `Sword_Stab_Idle` en loop), que manda sobre el clip del lunge y su `maintain_animation`. Terminan el stab sin salida: tocar piso, stun, agarre del Brazo, enemigo muerto o aterrizado. *(2026-10-09)*
- ~~Historico:~~ Su primer paso conserva clip, dano y stun
  en `AttackSequence`, pero `Sword` ejecuta un `PlayerDash.force_dash`: recto en suelo y en aire
  normal; solo aire + sweet spot + objetivo hard/soft reorienta el dash durante fisica. El
  primer impacto corta el dash, atraviesa y reposiciona al Player. El segundo paso es un
  `VerticalHitbox` con `repeat = 0`, `repeat_with_meter = 1`, `rt_only` y
  `requires_previous_hit`: por eso el launcher existe solo con sweet spot y solo si conecto el dash.
  *(2026-08-03)*
- El Sweet Spot del X cargado reduce su coste y encadena launcher al conectar. Ver [[Sweet Spots]].
- Habilidad especial de X cargado existe parcialmente por ventana de kill.
- Dos aros envuelven la hoja al cargar; su coincidencia marca la ventana de [[Sweet Spots]].
- **Y cargado aereo: tres golpes que rematan en diagonal.** `AttackSequence` con `auto_chain`
  (`sword_air_charged_y.tres`): los tres pasos salen solos, reusan las animaciones del combo aereo
  (Regular_A, Regular_B, el tramo 2.4-2.7 de Heavy_Combo) y el ultimo saca al enemigo con un Mover
  propio, 30 grados por debajo de la horizontal y alejandose del Player. El Player no se mueve en
  ningun paso. Soltada dentro del sweet spot repite los dos primeros golpes antes del remate
  (`sword_air_charged_y_sweet.tres`, cinco golpes) y no cambia de precio: el remate es literalmente
  el mismo recurso (`sword_air_charged_y_knock.tres`), compartido por las dos.

- **Ataque X + Salto.** `PlayerCombat` anota el press de X; al presionar salto, `Player._unhandled_input`
  pregunta antes `combat.try_x_jump()`, que llama el verbo `WeaponBase.try_x_jump` (default apagado).
  `Sword` corre `x_jump_sequence` (`sword_x_jump.tres`) con `kind`
  `x_jump`. `InputBuffer.cancel()` descarta el press de X para que soltarlo no dispare el cargado.
  Aprobado por Tutupa jugando. *(2026-10-07)*

## Hojas light (X) y heavy (Y)

La Espada se parte por boton: **X es light** (hoja mas corta, menos dano, mas rapida) e **Y es heavy**
(mas ancha y larga, mas dano, mas lenta). Vale para todo lo que sale de cada boton: combo, taps
direccionales, cargados, X + salto y las salidas con X del Stab. *(2026-10-28)*

- **Tamaño = shape en `sword.tscn`.** `BladeHitbox` tiene dos `CollisionShape3D`: `CollisionShape3D`
  (light, radio 0.72) y `HeavyCollisionShape3D` (heavy, 1.3x de largo; el radio fue 1.08, despues
  0.5, y desde 2026-11-10 es 0.9: mas gorda que la de X, aprobado jugando). Solo una esta
  prendida a la vez; `Hitbox` usa siempre la prendida (chequeo de solapamiento y wireframe de debug).
- **Dano y velocidad = `SwordTuning`, categoria "Hojas"**: `light_damage_scale` / `heavy_damage_scale`
  (multiplican el dano del paso) y `light_speed_bonus` / `heavy_speed_bonus` (% sobre la velocidad de
  los datos: acorta pasos, ventana de encadene y recovery; va por `AttackGlue.attack_speed`).
- **Cuando cambia:** cada press elige la hoja de su boton (`Sword._use_blade`) y se aplica al empezar
  el paso siguiente (`apply_step_hit_profile`). Un Y apretado a mitad de un golpe de X no le cambia
  la hitbox al golpe que ya sale; el golpe encolado sale heavy. Asi un combo mezclado (X X Y) ya pega
  cada golpe con la hoja de su boton, aunque la cadena todavia sea la misma para los dos.
- El tap Y elige su perfil en la misma posicion del combo que X; las mezclas conservan tambien la rama de espera.
- Pendiente: el `VerticalHitbox` (Y cargado de suelo, tap atras + Y suelo) no escala su dano por hoja.
  La malla de la hoja tampoco cambia de tamaño todavia.

## Menu de pausa: variantes por gesto

Menu de pausa (con joystick: A confirma, B vuelve), split light/heavy, cargado "Proyectil" y la
persistencia de la eleccion: aprobados por Tutupa jugando (2026-10-28). Espada en **E3**.

`pause` (Escape / Start) abre el menu de pausa (`ui/pause_menu.tscn`, `PauseMenu`, un `CanvasLayer`
instanciado en `player.tscn` —no en el HUD, que la main scene no tiene—): pausa el juego
con `GameManager.set_state(PAUSED)` y, en **Espada**, muestra **cuatro filas: X (suelo), X (aire),
Y (suelo), Y (aire)**, cada una con el **tipo** elegido para ese boton ahi (`Sword.LOADOUT_SLOTS`).
Los gestos no se eligen sueltos: los taps direccionales (adelante/atras) y el cargado de ese boton
derivan del tipo de su fila (`Sword.LOADOUT_GESTURES`). Cada gesto corre su variante que se llama
igual que el tipo; si no tiene una con ese nombre, corre la "Actual". Las opciones de la fila son
los nombres de las variantes de todos sus gestos, sin repetir. Pedido de Tutupa *(2026-10-28, E2)*.

- La opcion 0 de cada fila es siempre **Actual**: la secuencia de siempre del `SwordTuning`
  (`tap_forward_x_ground_sequence` y familia). Las demas salen del array `<gesto>_<tramo>_options`
  del tuning, que es una lista de `SwordMove` (nombre + `AttackSequence`). Se cargan en el inspector
  de `sword_tuning.tres`, cada una en el grupo de su gesto.
- La variante solo cambia **que secuencia corre**. El coste de RT, los locks, encarar al objetivo y
  el bono de dano siguen siendo del gesto, no de la variante.
- Lo elegido (por fila) vive en el arma (`Sword._loadout_choice`), no en el `.tres`: el recurso es compartido y
  no se muta en runtime. Se **guarda** en `user://sword_loadout.cfg` cada vez que se cambia y se
  recupera al armar la Espada, asi que sigue elegido en la proxima corrida. Va por nombre de opcion:
  una que ya no exista en el tuning vuelve a "Actual". *(2026-10-28)*
- En los **cargados** la variante reemplaza al gesto entero (`Sword._run_charged_variant`): nada de
  corte pasante, stab ni launcher, solo su secuencia. El sweet spot le llega como `with_meter`, asi
  que el premio lo declara la secuencia con `repeat_with_meter`. Cobra la misma barra que el cargado
  "Actual" de su boton. Arrays: `charged_x_ground_options` y familia. *(2026-10-28)*

### Cargado "Dash" (X) *(2026-10-28, E2)*

Pedido por Tutupa: el primer tipo del juego. Se elige en las filas **X (suelo)** y **X (aire)** del menu
de pausa. Usa el mismo recorrido que el X cargado "Actual" (`sword_charged_x_dash_ground.tres` /
`sword_charged_x_dash_air.tres`, choreography `ground_charged_x_dash` / `air_charged_x_dash`); cambian
los sweet spots. Knobs en el grupo `dash_` de `SwordTuning`.

- **Suelo sin sweet spot**: atraviesa a todos los enemigos del camino, como el Actual.
- **Suelo con sweet spot**: a cada enemigo cortado, `dash_ground_sweet_delay` (0.4 s) despues de SU
  corte, le caen `dash_ground_sweet_slashes` (5) slashes seguidos, cada uno con el 20 % del daño del
  corte (`dash_ground_sweet_slash_damage_scale`). Queda stuneado hasta entonces. No hay launcher.
- **Aire sin sweet spot**: siempre persigue. Con lock-on duro atraviesa al **marcado** (los demas
  no lo frenan); sin lock-on persigue al soft y atraviesa al primero que toca. No frena en el enemigo
  ni hay stab: sigue de largo hasta el final del recorrido.
- **Aire con sweet spot**: al conectar, el Player atraviesa al enemigo `dash_air_sweet_passes` (4)
  veces, ida y vuelta, y cada pasada pega. Termina del lado donde empezo, frente al enemigo y
  mirandolo, con un Floater corto (`dash_air_sweet_end_float`). Ambos flotan mientras dura.

### Cargado "Dash" (Y): torbellino *(2026-10-28, E2)*

Pedido por Tutupa. Filas **Y (suelo)** y **Y (aire)** del menu. Secuencia `sword_charged_y_dash.tres`
(choreography `whirlwind`: el paso pone el daño/stun y la carta circulo que gira); el resto es
codigo (`Sword._run_whirlwind`) con knobs en el grupo `whirl_` de `SwordTuning`. Mientras gira no
sale otro ataque.

- **Suelo sin sweet spot**: el Player es un torbellino que avanza recto `whirl_duration` (2 s) a
  `whirl_speed`. Cada enemigo que toca (radio `whirl_radius`) recibe un golpe y sale empujado
  **perpendicular al recorrido**, hacia su lado (`whirl_push`: 15°, v18).
- **Suelo con sweet spot**: dura 1 s mas (`whirl_sweet_extra_duration`), el radio crece
  (`whirl_sweet_radius_scale` 1.3) y la direccion la manejas con el stick. Los enemigos que toca se
  quedan **pegados a los costados** del torbellino (a la izquierda o la derecha de la marcha, segun el
  lado por el que los agarro, a `whirl_sweet_side_distance`; giran con el), reciben un golpe cada `whirl_sweet_tick` (0.2 s, 25 % del daño) y
  al terminar salen con el mismo push.
- **Aire sin sweet spot**: el mismo torbellino en el aire, persiguiendo al objetivo (hard o soft).
- **Aire con sweet spot**: como el de suelo con sweet spot, pero el stick mueve hacia donde mira la
  camara, con su inclinacion: mirando arriba sube, mirando abajo baja.

### Taps de X "Dash" *(2026-10-28, E2)*

Pedido por Tutupa. Salen al elegir "Dash" en las filas **X (suelo)** y **X (aire)**. Todo es dato
(`sword_tap_<adelante|atras>_x_dash_<ground|air>.tres`), salvo el plunge con RT, que espera a tocar
suelo (`Sword._run_dash_plunge`). RT cobra lo mismo que en los taps "Actual".

| Gesto | Sin RT | Con RT |
|---|---|---|
| Atrás, suelo | Un corte horizontal (der → izq) al arrancar y retrocede 5 m. | Lo mismo, 2 vueltas verticales en el lugar y después el lunge: vuelve 5 m hacia adelante con un horizontal izq → der que empuja a **15°**; frena al pegar. |
| Adelante, suelo | Dash de hasta 8 m que frena al impactar y te deja frente al enemigo. No atraviesa: no te volvés intangible. | Si impactó, 5 swings rectos más (`vfx_slash_recto`). |
| Atrás, aire | Plunge: hachazo vertical y, al cerrarse, bajan los dos juntos (el enemigo se alinea a tu altura). Sin enemigo, caés solo igual. | El mismo plunge; al tocar suelo, el launcher del tap atrás Y (push a **90°**) lo vuelve a subir. Vos te quedás en el piso. |
| Adelante, aire | Dash recto de 7 m sin tracking; al impactar, los dos quedan quietos 0.3 s (Floater). | Dash de 10 m (`rt_travel_distance_bonus` 43 %) y, si impactó, 5 swings rectos más, flotando los dos. |

**Detección del impacto** (pedido de Tutupa, *2026-10-28, E2*): los dashes que frenan al impactar
(adelante X suelo/aire, adelante Y suelo/aire —el de suelo desde *2026-11-11*— y el lunge del atrás X + RT) llevan choreography
`dash_impact`. Cada tick de física, `Sword._run_dash_impact` mira el tramo que viene (dos ticks de
recorrido, a la altura del torso). Si ahí hay un enemigo, deja al Player pegado delante de él (a su
radio de cápsula) y corta el Mover como Stop On Hit. Así, a 30 m/s, ya no se pasa de largo.

**La hoja no pega hasta el contacto** (pedido de Tutupa, *2026-11-11, E3*): la ventana de daño de un paso
`dash_impact` no se abre al arrancar el dash; queda guardada (`Sword._defer_dash_impact_window`) y
la abre la detección, por lo que le queda al paso. Recién ahí cobra la hoja, con el push y el hang
del paso. Si el dash termina sin detectar a nadie, la hoja nunca se abre: el dash se pierde sin golpe
y los pasos con `requires_previous_hit` no salen.

### Taps de Y "Dash" *(2026-10-28, E2)*

Pedido por Tutupa. Filas **Y (suelo)** y **Y (aire)** en "Dash"
(`sword_tap_<adelante|atras>_y_dash_<ground|air>.tres`, todo dato). Los de suelo arrancaron como
copia de los "Actual" para que el Dash tenga los suyos propios.

| Gesto | Sin RT | Con RT |
|---|---|---|
| Atrás, suelo | Igual al Actual: launcher que eleva solo al enemigo (push 90°). | El mismo launcher y el segundo golpe ya no es un push: el enemigo sube con un **Mover** (UP 5 m), junto con el Player. |
| Adelante, suelo | Igual al Actual. | Igual al Actual. |
| Atrás, aire | Corte diagonal que bota al enemigo a **−45°** hacia abajo. Floater 0.3 s. | Lo mismo, pero el enemigo rebota una vez en el piso y tu Floater dura el doble (0.6 s). |
| Adelante, aire | Dash recto de 7 m; al impactar manda al enemigo **recto** (push 0°). | El dash no empuja: al impactar, dos golpes más con los dos flotando, un recto y después un vertical de abajo a arriba que lo manda a **50°**. |

### Cargado "Proyectil" (sweet spot) *(2026-10-28)*

Pedido por Tutupa. Igual en suelo y en aire (la misma secuencia en los dos slots):

- **X (light)**: el tajo que sale hoy con RT en los taps direccionales (`tap_x_meter_projectile_*`).
  Uno normal, **dos con sweet spot** (`sword_charged_x_projectile.tres`, Sword_Dash).
- **Y (heavy)**: el Player da una vuelta entera (Sword_Regular_C) y sale una **onda circular** que se
  expande desde el (`SwordRingWave`, `combat/weapons/sword/sword_ring_wave.tscn`). Una normal, **dos
  con sweet spot** (`sword_charged_y_projectile.tres`). El paso la pide con
  `choreography = &"ring_wave"`; alcance, duracion, dano y altura en el grupo `ring_wave_` del tuning.
  La onda queda donde nacio y le pega una vez a cada enemigo; no se parrea.
- Pendiente de feel: en el aire el Player cae mientras dispara (los pasos no declaran Floater).
- Una fila sin tipos se ve deshabilitada, para que se vea aunque todavia no tenga opciones.

## Tuning

`SwordTuning` (instancia `data/weapons/sword/sword_tuning.tres`) sigue la organizacion por tipo de ataque de [[Armas]]: categoria por familia, grupo por golpe, subgrupo por tramo y un campo por cuerpo. La Espada no escribe velocidad vertical ni llama verbos especializados: pide perfiles `MoverSettings`/`FloaterSettings` a Player y EnemyBase, que son los duenos de su fisica (ver [[Mover y Floater]]).

### Ataques normales (tap)

Las cuatro cadenas son **datos**: `ground_combo` / `heavy_ground_combo` para tierra y `air_combo` / `heavy_air_combo` para aire. Cada pareja comparte topologia (indices y ramas `wait_steps`) y mantiene perfiles propios. `Sword` pasa ambas al runner mediante `alternate_sequence`; al cambiar de boton intercambia las colas conservando el press (un doble corte con `auto_advance` cuenta como uno). `tests/test_sword_combo_routes.gd` vigila la alineacion y las doce plantillas. Ver [[Armas]] > Los combos tambien son datos.

| Knob / perfil | Que mueve |
|---|---|
| `ground_combo` / `heavy_ground_combo` | 4 golpes, ventana 0.35 s; espera de 0.20 s con X / 0.13 s con Y tras el golpe 2 (dos verticales) o el 3 (un horizontal). X/Y conservan posicion y rama al alternarse. |
| `air_combo` / `heavy_air_combo` | 3 presses, ventana 0.35 s; espera de 0.20 s con X / 0.13 s con Y tras el segundo abre la rama de dos presses, y una segunda espera tras el primero de ellos cambia el remate. Los cortes de X estan en [[#Combos]]. |
| `air_finisher_hitbox_v_scale` | Alarga la capsula de la hoja a lo largo de su eje mientras dura el hachazo, extendiendo el alcance del corte. Antes estiraba tambien un disco aereo; ese disco se elimino el 2026-08-03 y en aire golpea la hoja real (el [[Mazo]] conserva el suyo). Aplica al finisher, al plunge y al tap atras + Y aereo, que comparten coreografia. |
| `air_hit_enemy_floater` | Hold del Enemy al conectarle un golpe aereo normal (`request_float`). Se renueva por golpe (`max`), asi queda pegado durante el combo y cae al dejar de golpearlo. Gate: enemigo aereo y quebrado. No se aplica al golpe que ya esta sacando al enemigo (perfil con `enemy_travel` en `ON_HIT`), porque el Floater le pelearia al Mover; un recorrido en `WINDOW_END` si lo recibe, y de hecho lo necesita. |

Los perfiles aereos viven en el `AttackMovementProfile` de cada paso; el primer vertical de la rama usa solo Floater y avance, y el ultimo aplica su push.

> [!warning] Un paso = un golpe
> Cada paso abre su propia ventana de dano. Antes la cadena entera compartia una, asi que el combo de 4 cobraba **una vez**. Ahora cobra cuatro: el dano total de los dos combos se multiplico sin que se toque un solo numero. Se ajusta con `damage_scale` por paso. Pendiente de tunear jugando. *(2026-07-30)*

El hold simetrico del jugador, `air_hit_player_floater`, vive en `WeaponTuning`: es comun a todas las armas.

### Cargados (hold)

| Knob / perfil | Que mueve |
|---|---|
| `ground_charged_x_sequence` | Corte pasante de suelo: clip `Sword_Dash`, stun y el Mover del recorrido (`distance` 11, `speed` 45, DISTANCE\|WALL, `maintain_animation`). |
| `ground_charged_x_sweet_launch_delay` | Segundos que cada enemigo cortado espera stuneado antes de salir disparado en el sweet spot (0.4). |
| `ground_charged_x_sweet_launch` | Mover del enemigo en el sweet spot: UP 5 m (speed 20, accel 10, float 0.3), con humo del push. |
| `ground_charged_x_sweet_launch_stun` | Stun del launcher, aplicado ya en el aire: dispara la animacion de launcher. `airborne` (1.0) es cuanto vuela stuneado. |
| `charged_x_sequence` | Solo AEREO. Un paso (`air_charged_x`) con el recorrido; antes eran dos: impacto del `force_dash` y launcher `rt_only` exclusivo del sweet spot, condicionado al impacto anterior. |
| `charged_x_hit_gap` | Sin sweet spot: a cuantos metros del centro del enemigo frena el recorrido despues de conectar (0.9). |
| `charged_x_follow_up` | Sin sweet spot: el remate al llegar pegado — el primer golpe del combo aereo, con sus floaters de 0.1 s / 0 en el perfil. |
| `stab_enabled` | Prende el Stab_State del sweet spot aereo. false = el sweet spot es solo el recorrido. |
| `stab_float_duration` / `stab_float_fall_scale` | Floater compartido al clavarse (1.5 s, gravedad 0.05). |
| `stab_duration` | Segundos pegados antes del enemy bounce automatico (2.0). |
| `stab_gap` | Metros entre Player y centro del enemigo mientras estan pegados (0.9). |
| `stab_camera_distance` / `stab_camera_focus_height` | Camara durante el stab: queda a 10 m del Player y mira a 1.0 m sobre sus pies (la pelvis). Lo aplica `CameraRig.request_zoom`; entrada y salida con `event_zoom_blend_time` del CameraTuning. |
| `stab_direction_dot` | Alineacion del stick con el enemigo para leer atras/adelante + X (0.5). |
| `stab_jump_power_percent` / `stab_jump_angle` / `stab_jump_neutral_angle` | Salto del stab: potencia del wall jump (100), angulo con stick (45) y neutro (90). |
| `stab_jump_stun` / `stab_jump_enemy_push` | Golpe del salto (daño 5) y empujon del enemigo al lado contrario (arco del enemy bounce, 20 grados). |
| `stab_back_x_sequence` | Atras + X: spike (`sword_stab_back_x.tres`, copia del remate del combo aereo). |
| `stab_forward_x_sequence` | Adelante + X: arriba y adelante (`sword_stab_forward_x.tres`, push 65 grados / 18 de tap atras + Y aereo). |
| `charged_x_dash_hit_radius` | Radio del `Area3D` y el `ShapeCast3D` que acompanan el recorrido sin tunneling (lo comparten el X cargado de suelo y el aereo). |
| `ground_charged_y_sequence` | La Y cargada terrestre como secuencia de un paso: el `AttackClip` declara el recorte de `Sword_Launcher` y su ventana; el paso usa `VerticalHitbox` y su perfil sube a ambos cuerpos, con Enemy en `BEFORE_DAMAGE`. |
| `ground_charged_y_deals_damage` | Si el `VerticalHitbox` del launcher terrestre cobra daño además de elevar. |
| `x_jump_sequence` | Ataque X + Salto: clip, Movers de Player y Enemy y stun del launcher. RT es su `with_meter` (bonos `rt_*` + `repeat_with_meter`). |
| `x_jump_window` | Segundos que el salto puede llegar despues de X (0.15). 0 apaga el gesto. |
| `x_jump_meter_cost` | Barras que cobra RT en este gesto (0.5, como los demas RT). |
| `aerial_charged_y_sequence` | La Y cargada aerea entera como datos: tres pasos con `auto_chain`, y el Mover diagonal del Enemy dentro del perfil del ultimo. Reemplazo del perfil suelto `aerial_charged_y`. |
| `aerial_charged_y_sweet_sequence` | La misma Y cargada aerea soltada en la ventana de sweet spot: cinco pasos (A B A B + remate). null = el sweet spot no cambia nada y sale la version normal. |

### Taps direccionales

Ventanas en segundos; `0` desactiva el gesto. El contrato de input esta en [[Taps Direccionales]].

**Cada gesto (gesto x tramo) es una `AttackSequence` propia, salvo el tap atras + Y terrestre.** Adentro de cada paso viven el clip, el `AttackMovementProfile` con todo lo que el golpe le hace a la posicion de los cuerpos, y las vueltas como `repeat` / `repeat_with_meter`. RT vive dentro del perfil como porcentajes sobre esa misma base. Debajo del gesto quedan los knobs de coreografia e input, que si conservan su valor propio para RT porque no son posicion. Ver [[Mover y Floater]] > Perfil de movimiento por ataque.

| Gesto | Secuencia | Coreografia, input y dano RT |
|---|---|---|
| Tap adelante + X | `tap_forward_x_ground_sequence` · `tap_forward_x_air_sequence` | `tap_forward_x_window` · `tap_forward_x_ground_meter_damage_bonus` · `tap_forward_x_air_meter_damage_bonus` |
| Tap atras + X | `tap_back_x_ground_sequence` · `tap_back_x_air_sequence` | `tap_back_x_window` · `tap_back_x_ground_meter_damage_bonus` · `tap_back_x_air_meter_damage_bonus` |
| Tap adelante + Y | `tap_forward_y_ground_sequence` · `tap_forward_y_air_sequence`. Van partidas por tramo porque el empujon al enemigo (`enemy_push` del perfil) solo sale en aire; con una sola secuencia habria empujado tambien en piso. | `tap_forward_y_window` |
| Tap atras + Y | SUELO: `tap_back_y_ground`, perfil suelto y no secuencia; sigue usando la ventana vertical legacy porque el gesto comparte el golpe pero no la secuencia del cargado. Sube al Enemy en `BEFORE_DAMAGE`; el slot del Player queda vacio. AIRE: `tap_back_y_air_sequence` (plunge: los dos bajan en `WINDOW_END`, con `enemy_travel_aligns_y`). | `tap_back_y_window` · `tap_back_y_ground_hitbox_duration` |

> [!info] Las vueltas son repeticiones del paso, no un `int`
> `tap_forward_x_spins` y familia dejaron de existir: cada vuelta es una repeticion del paso
> (`AttackStep.repeat`, y `repeat_with_meter` para RT), o sea su propia ventana de dano y su propio
> `register_hit`. Un paso con `repeat = 0` y `repeat_with_meter` mayor es como se declara un golpe
> que solo existe pagando barra. La repeticion es una copia literal: si la primera vuelta tiene que
> desplazarte y las otras no, eso son dos pasos, no un campo.

Que hace RT en cada gesto de X, ya expresado como bonos:

| Gesto | Base | Con RT |
|---|---|---|
| Adelante X suelo | perfil en `null`: vueltas puras, no mueve a nadie | igual, solo mas vueltas |
| Adelante X aire | cuelga al Player y al Enemy que conecta | `rt_player_hang_bonus -100` (el Player no cuelga) y `rt_enemy_hang_bonus -33` |
| Atras X suelo | retrocede 3 m a 10 m/s | `+33%` distancia, `+80%` velocidad, `+100%` aceleracion, y suelta la onda |
| Atras X aire | vueltas en el sitio, sin recorrido | `rt_only`: aparece el retroceso de 2 m, cuelga al cerrarlo y suelta la onda |

Con RT la hoja tambien cambia de color: el arco pasa de azul a rojo mientras dura el golpe. Es lo
unico que dice "esto costo barra" **mientras** sale — todo lo demas (mas dano, mas recorrido, la
onda) no se ve hasta que conecta o hasta que el gesto ya termino. Detalle en [[Trail]].

Ademas, cada tramo tiene su **bono % de dano con RT**, hoy en `0` (RT pega igual, solo hace mas cosas). Vive en el tuning y no en el perfil porque el dano no es posicion: ver [[Armas]] > La variante RT es un porcentaje. El bono escala el `1.0` base del hitbox y lo limpia la entrada del ataque siguiente, por eso la Espada llama `reset_hit_profile()` en todas sus entradas de ataque.

El vuelo y dano del proyectil siguen compartidos bajo `tap_x_meter_projectile_*`, pero el disparo es un beat de la secuencia (`AttackStep.fires_projectile` + `projectile_at`) y no el cierre de un recorrido: asi se puede declarar "sale en el segundo golpe de los tres que agrega RT" y desprenderlo a mitad del swing. La forma visual/hitbox vive en `tap_x_meter_projectile_scene` (`vfx_sword_slash.tscn`): es una onda de corte procedural con `Projectile`, no una esfera creada por codigo. Lo que la onda le hace al cuerpo que impacta vive en el perfil del paso, a mano y sin porcentajes — es lo unico del perfil que no le pertenece a ninguno de los dos cuerpos del swing. Son dos slots **alternativos**, uno por variante: el terrestre eleva con `rt_projectile_enemy_mover` y el aereo manda a volar con `rt_projectile_enemy_pusher`, que empuja en la direccion en que viajaba la onda. Los dos en `null` conservan el proyectil y desactivan solo su reaccion. Ver [[Mover y Floater]] y [[Push]].

## H1 — aprobado jugando (2026-08-27)

Los bonos de RT, el dano por `damage_scale` de cada gesto multi-paso, `sword_tuning.tres`, el hold
vs tap, el dano de golpes finales/cargados y el reset aereo por kill ([[Reset Aereo por Kill]])
pasaron playtest de Tutupa. Lo que quede de aca en mas son bugs puntuales, no dudas de feel.

## Relacionado

- [[Armas]]
- [[Combate]]

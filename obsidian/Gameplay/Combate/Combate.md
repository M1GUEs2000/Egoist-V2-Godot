---
title: Combate
tags:
  - egoist
  - gameplay
  - sistema
  - combate
status: active
system_status: E2
hito: H1
---

# Combate

Combate del jugador: slots X/Y, espada, hitboxes, parry, meter, combo aereo e input feel.

## Implementado en Godot

| Pieza | Modulos |
|---|---|
| Golpeables | `Health`, `Hurtbox`, `Hitbox` |
| Input | `InputBuffer` |
| Combo global | `ComboTracker` |
| Armas | `WeaponBase` + sus dos subsistemas `AttackSequenceRunner` / `AttackMovement`, `Sword`, `Mace` (**legacy** desde 2026-10-28: fuera del juego, ver [[Mazo]]). Que hace cada uno: [[Armas]] > Donde vive que cosa |
| Tuning | `WeaponTuning`, `SwordTuning`, `StunSettings`, `PushSettings`, `PlayerTuning` |
| Movimiento dirigido | [[Mover y Floater]] (`MoverSettings` y `FloaterSettings`) |
| Gestos y carga | [[Taps Direccionales]], [[Sweet Spots]], [[Finisher]], `InputBuffer`. Combinacion de botones: X + Salto (verbo `WeaponBase.try_x_jump`, ver [[Espada]]) |
| Meter | `PlayerMeter` |
| Meter Boost | `PlayerMeterBoost` — medidor 0-100 de variedad; al tope el meter rinde 150% mas. Ver [[Meter Boost]]. **E3: feel aprobado, falta juice** *(2026-08-11)* |
| Loadout | `ActionLoadoutMenu` (overlay en HUD) |
| Stun del player | `PlayerStun` (nodo hijo `Stun`) |

## Reglas actuales

- **Jump-cancel de ataque y recovery**: saltar (suelo, coyote, doble salto, wall jump, slope bounce, rebote en enemigo o apoyo) corta cualquier rutina de ataque viva, limpia el `combo_recovery` post-cadena y suelta los bloqueos de lunge/encare/movimiento del golpe anterior, permitiendo atacar en el primer frame tras despegar. *(2026-12-01)*
- El meter que se GANA lo decide la fuente: cada golpe de arma lo declara su `StunSettings.meter_gain_on_hit`
  dentro del `AttackStep` (o el stun base del arma); el bonus de kill queda en `WeaponTuning`. Los golpes
  que gastaron meter (RT, cargados y sweet spots) no acreditan ninguno de los dos. `PlayerMeter` solo recibe
  el monto. Detalle en [[Meter]]. *(2026-08-03)*
- **Ningun cargado es gratis**: el Y cargado terrestre (launcher) de Espada y Mazo pasa a costar 1
  barra, y sin barra cae al tap normal. El gesto `tap atras + Y` del lock-on sigue gratis porque es
  un tap, no un cargado. *(2026-07-28, pendiente de tunear jugando)*
- Mientras un ataque esta cargado, el HUD **late** sobre el tramo de meter que va a consumir,
  descontado desde el tope hacia abajo. El monto lo calcula el arma
  (`WeaponBase.charged_meter_cost`), no el HUD. Ver [[Meter]] > Preview de gasto. *(2026-07-28)*
- Slot X es ataque ligero; slot Y es ataque pesado.
- La misma arma cambia comportamiento segun slot.
- Las armas son procedurales hasta H3: no dependen de animaciones de combate.
- **La slash card ES el golpe** (Espada, 2026-10-28): la hoja y su hitbox recorren la card del paso; los clips de combate ya no se reproducen (ver seccion De donde sale el arco de un golpe). El Mazo es legacy: no se migra.
- El stun es universal: la fuente define potencia/duracion/tipo (`StunSettings`), pero el receptor decide si entra con su threshold (ver seccion Stun universal). *(2026-07-07)*
- **El parry defensivo con RT se va a quitar** *(2026-12-29, decision de Tutupa)*: RT queda solo para potenciar ataques y la defensa por timing pasa a la X de [[Shiryu]]. El codigo sigue activo hasta que se quite.
- El **parry hace daño de poise, no de HP**: hay **dos parrys**, el **ofensivo** (contragolpear a un enemigo en su ventana con un golpe de arma) y el **defensivo** (presionar **RT / R2** (`meter_button`) abre una ventana de `0.2 s` que cuesta `0.3` barras de meter, suelta siluetas del jugador desplazadas a ambos lados con el gradiente rojo y celeste de los cargados, y si un ataque enemigo te pega en esa ventana no hace daño ni stun, se reembolsan las `0.3` barras y ganás `+0.1` barras). Ambos aplican poise al enemigo (`WeaponTuning.parry_poise_normal/_charged_x/_charged_y`; el defensivo usa siempre `parry_poise_normal`). Si quiebra la reserva → estado **vulnerable cian** + stun 1.5s + daño multiplicado (`ParryTuning`, `data/parry_tuning.tres`); si no, fogonazo blanco. El X cargado (dash) y el Y cargado terrestre (launcher) también parrian. Detalle en [[Stun]] > Parry. *(2026-11-13: agregado parry defensivo en RT; pendiente de tunear jugando)*
- Los **proyectiles enemigos son parryables**, pero su parry es un **deflect**, no el cian: el arma da vuelta el proyectil y lo manda homing contra quien lo tiró, que se auto-staggerea comiendo el daño y el stun de su propio tiro. No abre el estado vulnerable ni usa `current_parry_poise` (`Projectile.try_parry`; knobs en `DeflectTuning`, `data/deflect_tuning.tres`). Detalle en [[Stun]] > Parry de proyectil. *(2026-07-14, pendiente de tunear jugando)*
- El dodge tiene i-frames: mientras dura la ventana (`PlayerTuning.dodge_iframe_duration`) el player no puede ser stuneado (gate en `Player.try_apply_stun`, ver [[Stun]] > I-frames del dodge). No aplica al `force_dash` ofensivo. El esquive enemigo (`EVADE`) todavia no existe (planeado H2). *(2026-07-13, pendiente de tunear jugando)*
- Cada golpe de un combo, en tierra o en aire, avanza al jugador hacia el enemigo lockeado (o hacia su frente) con `Player.attack_step`. Distancia en `PlayerTuning.attack_step_distance`. *(2026-07-09)*
  - Si el paso tiene `advances` y conecta, el enemigo golpeado **retrocede el 80% de ese avance**, a la misma velocidad que el lunge (`PlayerTuning.attack_step_hit_recoil_ratio`; verbo `EnemyBase.hit_recoil`, lo dispara `AttackGlue.register_step_hit`). No pide poise quebrado y **anula el knockback horizontal del stun** de ese golpe: el retroceso es exactamente el 80% del avance *(2026-11-10, antes 75% sumado al knockback: en el combo aereo el enemigo se alejaba mas de lo que el Player avanzaba y la hoja dejaba de llegarle; aprobado jugando 2026-11-10)*; **tambien en el aire** (solo en el plano: la altura sigue siendo de su Floater o su gravedad); caido o empujado no actua. Solo el Player lo provoca: un enemigo que avanza no empuja al Player. *(2026-10-22, aprobado jugando con 0.75)*
  - **Sin choque fisico en el aire:** mientras el Player o el enemigo esten en el aire, sus cuerpos se atraviesan; vuelven a chocar recien con los dos en el piso (`EnemyBase._sync_player_air_pass`, excepcion de colision en ambos cuerpos). Los golpes no cambian (hitbox/hurtbox son otra capa). El snap del rebote sobre enemigos levanta la excepcion solo para su move (`PlayerWallSlide.assist_snap`). *(2026-10-22, pedido de Tutupa)*
- El golpe aereo flota solo si conecta; si falla, cae mas fuerte. Un golpe aereo normal conectado tambien suspende al enemigo golpeado con un Floater propio, simetrico al hang del jugador (ver [[Espada]] `air_hit_enemy_floater`).
- Un move puede pedir un **hang propio** con `Player.request_float(duration, fall_scale)` (componente Floater, ver [[Plan Autoridad Vertical]]): frena la caida en seco (o la escala) y sostiene al jugador un tiempo exacto, sin gastarle el doble salto. **Salto y Floater se cancelan mutuamente** (gana el ultimo pedido): saltar —piso, doble salto, wall jump o rebote en enemigo— corta cualquier hang activo, y a la inversa un golpe que pide Floater cancela el salto en curso, suba o caiga, y toma la vertical. `request_float` no actua en piso ni mientras el dash es dueño de la vertical (el dash cargado la conserva hasta terminar).
- El arco balistico de un golpe sale de `push`: una mecanica aislada con solver propio, que no depende de Mover/Floater. Un ataque lo pide por `AttackMovementProfile.enemy_push` para el enemigo y por `MoverSettings.pusher` para el Player. Los verbos `slam`, `slam_bounce` y `slam_arc` siguen declarados en `EnemyBase` pero ya no los llama nadie; ver [[Plan Autoridad Vertical]] F5.
- Los combos normales de Espada comparten posicion entre X/Y: cambiar de boton conserva el golpe y la rama de espera. Ver [[Espada]] > Combos.
- El push es un verbo generico que cualquier ataque puede armar con `WeaponBase.arm_push`: a `push_at` del swing empuja lo ya golpeado, y lo que conecte despues se empuja al instante. Usa `WeaponTuning.push` y sirve en tierra o aire. *(2026-07-09)*
- Un enemigo empujado (`push`) o stuneado en el aire cae **acostado** y, al tocar el piso, pasa a un ragdoll fisico (RigidBody capsula) que rueda y se para en ~0.5s. Solo cambia la pose y la reaccion de aterrizaje; el hang del stun y el arco del push no se tocan (ver [[Stun]]). *(2026-07-10)*
- Los enemigos tambien son superficies de traversal: el player puede rebotar desde su colision con `PlayerEnemyBounce`; si `enemy_bounce_push` existe, el enemigo recibe `push()` como reaccion opcional.
- El hang del jugador al conectar un golpe aereo normal es un `FloaterSettings` por arma (`WeaponTuning.air_hit_player_floater`): duracion y `fall_scale` fijos, renovados por golpe (el Floater usa `max()`), sin escalado por combo. *(2026-07-21)*
- Al cargar, dos aros envuelven el arma: el exterior se contrae y al coincidir con el interior marca
  la ventana de [[Sweet Spots]]. Reemplaza el glow de hoja, las motas y el estallido al soltar; usa
  `InputBuffer.held_duration()` para compartir exactamente el reloj del gameplay. *(2026-09-01)*
- Al empezar una carga en aire, `Player.apply_air_charge_float()` cuelga al jugador con un Floater (`PlayerTuning.air_charge_floater`, un `FloaterSettings`), sin escalado ni anti-spam; no toca momentum horizontal. `PlayerAirKillReset` solo devuelve doble salto y airdash al matar en aire. *(2026-07-21)*

## Autoridad vertical

La referencia de implementacion, perfiles, modos TOTAL/PARTIAL y reglas de cancelacion vive en
[[Mover y Floater]].

Los ataques deciden los perfiles `MoverSettings` y los datos de `Floater`; Player y EnemyBase solo
los ejecutan. Un Mover TOTAL toma el cuerpo completo y uno PARTIAL controla solo Y, conservando los
contactos y la locomocion del Player. Todo golpe nuevo que afecte a un enemigo cancela su
Mover/Floater anterior, salvo el perfil preparado por ese mismo golpe antes del dano.

Espada usa Mover/Floater para sus rutas verticales, incluido hop, finisher y plunge. Todos los floats
verticales del jugador (impacto aereo, sweet spot, dash, carga aerea, Brazo) son `FloaterSettings` por
ataque, igual que los Movers; el whiff aereo le suma `WeaponTuning.air_whiff_fall_scale_bonus` (0.5) al float en curso y le deja `air_whiff_float_time_scale` (0.5) de lo que le faltaba: si la ventana cierra sin conectar, cae mas y flota menos. Todos los golpes de los cuatro combos de la Espada (X/Y, tierra/aire) cuelgan al Player 0.3 s (`float_duration` de su `player_travel`) *(2026-10-28, aprobado por Tutupa jugando)*. Cada golpe de combo declara su boton (`AttackStep.button`). La Espada empareja las secuencias X/Y: el tap elige el perfil del boton en el mismo indice y rama, sin reiniciar. Los demas consumidores del runner conservan la validacion de boton. El hitstop del push de un golpe de Y dura `SwordTuning.heavy_push_hitstop_scale` (2) veces el de X (`PlayerTuning.hitstop_push_before/after_frames`), y el debilitamiento del push repetido (`PushSettings.repeat_push_decay_percent`) queda apagado en 0 por ahora *(2026-10-28, aprobado por Tutupa jugando)*. Mazo corre sobre el mismo contrato:
sus dos launchers de Y piden un `MoverSettings` propio para el enemigo, y el arco de su Y cargado
aereo sale del solver balistico de `PushSettings` (`MoverSettings.pusher` para el Player,
`enemy_push` para el enemigo), no de un Mover lineal. El ground pound de su X cargado aereo escribe
`vertical_velocity` directo a proposito: es una caida recta, no un arco.

## De donde sale el arco de un golpe

> [!important] La slash card ES el golpe *(2026-10-28, pedido de Tutupa; E3, aprobado jugando el 2026-10-28)*
> Las animaciones de combate eran placeholder y se dejaron de reproducir: el maniqui sigue en su
> capa de locomocion mientras ataca. Ahora el arco del golpe lo dibuja la [[Slash Card]] del paso, y
> **la hoja (visible) y su `BladeHitbox` recorren esa carta**: lo que se ve barrer es lo que pega.
> Es de la Espada; el [[Mazo]] es legacy y no se migra. Las animaciones buenas entran despues,
> sobre este sistema.

Como funciona:

- Fuera del golpe la hoja sigue colgada del hueso de la mano (o en la espalda, envainada): el
  `BladeHitbox` y los meshes llevan el grupo `hand_attachment_payload` y `PlayerAnimationController`
  los muda al `BoneAttachment3D`.
- Al abrir la ventana sale la card (`WeaponBase._begin_swing_slash`) y el arma avisa
  `card_swing_started`: el controller le **presta** el payload de vuelta al `Hand/Pivot` del arma, y
  `CardBlade` (`combat/weapons/card_blade.gd`) para el Pivot cada tick de fisica en la **cabeza del
  corte**: arranca en el borde interno de la carta y apunta al externo, acostada en su plano.
- La cabeza sale de la propia carta (`VfxSlashArc.head_progress` / `head_edges`, medidos de la UV de
  la capa Base), asi que sirve igual para la media luna, el circulo, el recto y la elipse blanca, con
  su giro, escala y espejo.
- Al cerrar la ventana (`stop_trail`) o cortarse la rutina, `card_swing_ended`: la hoja vuelve a la
  mano. El recorrido de un Mover ya no la sostiene (eso era la pose congelada del clip).
- `AttackGlue.begin_damage_window` ubica la carta ANTES de prender la hoja: el chequeo de lo que ya
  esta solapado (`Hitbox.begin_swing`) ve la hoja en la carta, no en la mano.
- Un golpe **sin carta** no mueve la hoja: por eso todo clip que usa la Espada tiene entrada en
  `slash_by_clip` (lo vigila `tests/test_slash_by_clip.gd`).

Cuando abre y cierra el hitbox lo sigue declarando el `AttackClip` del paso (`hitbox_open` /
`hitbox_close`); su nombre de clip hoy solo elige la card en `slash_by_clip`. Ver
[[Contrato AttackClip]].

```text
Arma (WeaponBase)
├── Hand/Pivot (Node3D)      <- CardBlade lo mueve por la carta durante la ventana
│   ├── BladeMesh            <- grupo hand_attachment_payload: hueso fuera del golpe, Pivot durante
│   └── BladeHitbox          <- idem
├── CardBlade                <- creado en runtime por WeaponBase
└── AirDiscHitbox            <- NO va al hueso: disco alrededor del player en golpes aereos
```

> [!warning] Contrato de escena
> Un arma sin `Hand/Pivot` no carga: `WeaponBase` resuelve esas rutas con `@onready`. Y el hitbox de la hoja tiene que llevar el grupo del payload — si se lo olvida, vuelve el problema de las dos espadas: una que se ve y otra que golpea.

La **mano orbital** (un nodo `Hand` que rota alrededor del cuerpo llevando una hoja rigida, con angulos como `combo_swing_angle` y `hand_radius`) sigue viva pero solo en los **enemigos**, en `enemies/attacks/melee_attack.gd`. Ahi la card todavia es solo dibujo: su hoja no la sigue.

### Barrido entre frames (anti-tunneling)

*(2026-11-11, pedido de Tutupa: golpes rapidos que pasaban por encima de un enemigo sin registrarlo.)*

`area_entered` solo ve dónde está la hoja en cada tick de física. Si la hoja salta de un lado al
otro de una Hurtbox entre dos ticks, no la ve. Por eso **toda** `Hitbox` con la ventana abierta
(armas del Player, golpes enemigos y proyectiles) prueba también el recorrido:

- Cada tick (`Hitbox._physics_process`, `process_physics_priority = 100`) corre después de lo que
  mueve la hoja (CardBlade, la mano orbital, el cuerpo). Toma la pose del tick anterior y la
  actual, y prueba la shape en poses intermedias con `intersect_shape`.
- **El primer tick también se barre** *(2026-11-19, pedido de Tutupa: golpes aéreos rápidos que no
  registraban)*: el barrido arranca desde la pose de `begin_swing` (la misma del chequeo de solape),
  no desde el primer tick. La carta avanza con curva EXPO, y en el primer tick la hoja ya recorrió
  cerca de la mitad del arco. Antes ese tramo, el más rápido del golpe, no se probaba nunca.
  Pendiente de probar jugando.
- Las poses intermedias siguen el **arco** del giro: el movimiento se descompone en una rotación
  alrededor de un centro fijo más un avance. Una hoja que gira alrededor del Pivot recorre la
  curva, no la cuerda. Un golpe que solo traslada (estocada, proyectil) queda en línea recta.
- Cantidad de poses = recorrido de la punta / (grosor de la shape × `hitbox_sweep_step`), con
  tope en `hitbox_sweep_max_substeps`. Si la hoja se movió menos que eso, no se prueba nada extra.
- Todo lo que encuentra pasa por el mismo `_on_area_entered`. El dedup del swing (`_already_hit`)
  evita cobrar dos veces y se respetan el parry, el choque de hojas y `can_receive_hit`.
- Si el dueño cambia de shape a mitad de ventana (hoja light/heavy), ese tick no barre: arranca
  de la shape nueva.

Knobs en `data/game_tuning.tres`, grupo "Barrido de golpes": `hitbox_sweep_enabled`,
`hitbox_sweep_step` (0.5) y `hitbox_sweep_max_substeps` (8). El `ChargedXDashSweep` del X cargado
de la Espada tiene su propio barrido hacia atrás y sigue igual. Los dos comparten el dedup.

## Loadout X/Y

Overlay para asignar armas a los slots X/Y sin pausar el juego (`ui/action_loadout_menu.tscn` + `.gd`, instanciado dentro del HUD). *(2026-07-07, pendiente de probar)*

- Se abre/cierra con `Tab` (input action `open_loadout_menu`); el juego sigue corriendo, no se toca `get_tree().paused`.
- Al presionar `Slot X` o `Slot Y` se listan las armas disponibles: `PlayerCombat.available_weapons`, que hoy son los nodos hijos del `Player` que hereden de `WeaponBase`.
- Equipar llama `PlayerCombat.set_slot_weapon` (emite `slots_changed`); la misma arma puede ir en ambos slots, y solo se ve en el player lo asignado a slots.
- Un slot sin arma no hace nada al presionarlo: no ataca, no dispara `fire_action_world_switch`, no actualiza `_last_attack_time` ni cuenta como arma afuera.
- No hay persistencia/save de loadout todavia.

## Stun universal

El stun se gana por **poise** (stagger acumulado), no golpe a golpe. La fuente define cuanto poise come y cuanto dura; el receptor se quiebra cuando el acumulado alcanza su reserva. Player y enemigos comparten el mismo medidor (`combat/poise.gd`). El detalle completo — ciclo, degradacion, armadura y tuning — vive en [[Stun]]. *(2026-07-13, reemplaza el umbral instantaneo; pendiente de tunear jugando)*

- `StunSettings` lleva `poise_damage` (cuanto poise come) + `grounded` / `airborne` (cuanto dura si quiebra).
- Entrada normal: `receive_stun` / `try_apply_stun` (comen poise y stunean solo si quiebran). `apply_stun` queda como aplicacion directa, ignorando el poise (ej. parry).
- La armadura no da inmunidad: **suma reserva** (`armor_poise_bonus`), y la pierde al romperse.
- Cada quiebre degrada la reserva del enemigo un escalon (`poise_break_levels`); el player **no degrada**. Sin golpes por 20 s, la reserva vuelve al 100%.
- Cuatro colores de impacto: **rojo** = golpe conectado (fogonazo breve), **blanco** = poise absorbido (no quebro), **amarillo** = stuneado y **celeste** = vulnerable por parry.
- El player puede ser stunned: `PlayerStun` mantiene duracion/modo y emite `stunned_started` / `stunned_ended`. Durante el stun se bloquea input y se cancelan locomotion, wall slide, launcher, dash y el buffer de combate (`PlayerCombat.cancel_input`). Mientras dura, su mesh emite amarillo (`stun_color` / `stun_emission_energy` en `PlayerTuning`).
- Modos del player (`PlayerStun.Mode`): `STILL` (quieto, sin input) y `PUSH` (sin input + empuje horizontal + velocidad vertical; para pinchos, rebotes y golpes que desplazan).
- Tuning en `PlayerTuning` grupo Stun: `default_stun_duration`, `stun_gravity_scale`, `stun_bump_decay`, mas el subgrupo Poise (`poise_max`, `armor_poise_bonus`, `poise_decay_per_second`, `poise_break_levels`, `poise_recovery_time`) y el fogonazo blanco (`poise_chip_color` / `poise_chip_emission_energy` / `poise_chip_time`).

## Momentos de gravedad (regla de correlacion)

Todos los momentos de gravedad del player (launcher float/fall, air stall, whiff, stun, wall slide) son **escalas multiplicativas** de `PlayerTuning.gravity`; las **velocidades verticales** usan su knob propio. Salto y doble salto calculan su propia parabola desde `jump_min_apex_height` / `jump_max_apex_height`, `jump_duration` y un impulso horizontal derivado; hops, rebotes y wall jump conservan sus knobs especificos. *(2026-07-21)*

- Al retunear la gravedad base, conservar el feel de un momento exige re-derivar su escala: `escala_nueva = escala_vieja x (g_vieja / g_nueva)`.
- Al retunear velocidades verticales, la convencion es conservar el tiempo de subida y escalar la altura (si la gravedad se duplica, la velocidad se duplica).
- Alturas/tiempos posicionales (launcher `height`/`hang_time`, `meet_height`) son independientes de la gravedad: no se convierten.
- El arco del push de cada arma lleva su propio impulso (`PushSettings.initial_speed`) y aceleracion vertical (`PushSettings.acceleration`). El angulo admite valores negativos para empujar hacia abajo. `stop_on` ofrece Floor, Wall y Hit; Wall termina el arco si esta marcado. El piso usa `floor_bounce_times` y `floor_bounce_decay_percent`: si hay botes, el arco continua hasta consumirlos todos, y cada bote reinicia el impulso hacia arriba perdiendo ese porcentaje de fuerza. Tras el ultimo contacto, `floor_slide_deceleration` frena el deslizamiento horizontal hasta velocidad 0.
- `EnemyBase.airborne_gravity` (-20) es la gravedad propia de cada enemigo, independiente de la del player; si el mundo entero debe sentirse igual de pesado, se ajusta aparte en los prefabs.

## Trampa de migracion (Godot 4.7)

> [!bug] El ataque dejo de salir tras abrir el proyecto en Godot 4.7
> `PlayerCombat` expone `@export var slot_x/slot_y: WeaponBase` (referencia a nodo **tipada**). En `player.tscn` estaban asignadas como `slot_x = NodePath("../Sword")`, pero **sin** el header `node_paths=PackedStringArray("slot_x", "slot_y")` en el bloque del nodo `Combat`. El loader de 4.7 ya no resuelve un export de nodo tipado desde un `NodePath` plano: lo descarta y deja la propiedad en `null`. Con `slot_x`/`slot_y` en `null`, `PlayerCombat._on_press` cortaba en `if weapon == null: return` antes de tocar la espada (ni swing ni dano). Como la espada nunca recibia `setup()`, tampoco tenia `_player`.

**Fix:** agregar el header al nodo que tenga exports de nodo tipados:

```text
[node name="Combat" type="Node" parent="." node_paths=PackedStringArray("slot_x", "slot_y")]
```

**Regla general:** cualquier `@export var x: <TipoNodo>` asignado por `NodePath` en un `.tscn` viejo necesita ese header para resolver en 4.7. Si no aparece error visible es porque el modulo tiene fallback (ej. `CameraRig.target` cae a `get_first_node_in_group("player")`); el combate no lo tenia, por eso el `null` mataba el ataque en silencio. Al abrir escenas viejas en 4.7, revisar los exports de nodo tipados.

## Pendiente H1

- Probar y tunear espada X/Y en suelo y aire.
- Confirmar si hold debe cancelar tap; si si, usar modo de input de carga exclusiva.
- Probar reset aereo por kill y reduccion de caida al cargar en aire.
- Decidir knockback de golpes normales.
- Rehacer HUD de combate para armas, meter, combo y cooldowns.

## Go/no-go

> [!danger]
> La pregunta de H1 cambio *(2026-08-20)*. Ya no es "cambiar de mundo seguido en combate se siente bien" — el switch dejo de ser un efecto que se dispara varias veces por pelea. Ahora es: **"¿pelear para no caer al mundo muerto, y salir si caigo, genera tension real?"** Diseno completo (por que importa el mundo, entrada forzada vs voluntaria, compensacion de meter, salida via [[Grieta]]) en [[World Switch]] > V3. Si la version minima (una seccion de mundo muerto, un rift enemy, meter boost activo, sombras legibles) no genera esa tension jugando, se rediseña antes de H2.

## Relacionado

- [[Armas]]
- [[Traversal]]
- [[Enemigos]]
- [[hitos]]

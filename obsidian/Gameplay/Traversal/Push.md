---
title: Push
tags:
  - egoist
  - gameplay
  - sistema
  - traversal
status: active
system_status: E2
hito: H1
---

# Push

Empuje en arco balistico para enemigos. Es el unico desplazamiento que usa su propia fisica (no un `Mover`), asi cada ataque puede empujar con trayectoria, botes y slide propios. El gate universal es _`breaks_poise`_: sin reserva quebrada, el enemigo no se mueve. *(2026-07-13)*

## Modelo cinemático

`PushSettings` define todo el arco: angulo inicial, velocidad, aceleracion vertical, condiciones de fin, botes contra el piso y slide posterior. Lo define **QUIEN ataca**, no el enemigo — cada arma/ataque lleva su propio perfil.

| Knob | Default | Que hace |
|---|---|---|
| `angle_degrees` | 25.0 | Inclinacion inicial respecto de la horizontal. Negativo = hacia abajo, positivo = levanta. +/-90 = vertical puro. |
| `initial_speed` | 15.11 | Magnitud del impulso inicial en m/s. El angulo reparte entre horizontal y Y. |
| `acceleration` | -20.0 | Cambio de velocidad vertical en m/s². Negativo curva hacia abajo; positivo hacia arriba. |
| `stop_on` | Floor + Wall + Hit | Condiciones de fin combinables (flags). Por defecto cortan en piso, pared o golpe nuevo. |
| `floor_bounce_times` | 0 | Cuantas veces rebota contra el piso. 0 = desactiva botes. Si > 0, el arco debe aterrizar y consumir todos los botes antes de slide. |
| `floor_bounce_decay_percent` | 25.0 | Porcentaje que pierde cada bote, ya desde el primero. 25 = 75%, 56.25%, 42.2%…; 0 conserva todos iguales. |
| `wall_bounce_times` | 1 | Cuantas veces rebota contra una pared, como contra el piso. 0 = sin rebote (antes del 2026-11-10 no existia). Agotados, decide `Stop On Wall`. |
| `wall_bounce_decay_percent` | 25.0 | Porcentaje que pierde cada rebote de pared, ya desde el primero (mismo modelo que el del piso). |
| `floor_slide_deceleration` | 30.0 | Cuanto pierde velocidad horizontal el slide por segundo (m/s²). Cuando llega a 0, termina. 0 = desactiva slide. |
| `apex_slowmo_seconds` | 0.0 | Segundos de camara lenta en la cuspide del arco, solo para el enemigo. 0 = apagado. Ver [[#Camara lenta en la cuspide]]. |
| `apex_slowmo_time_scale` | 0.25 | Que tan lento va el enemigo durante ese tramo (1 = normal, 0 = clavado). |
| `apex_fall_forward_percent` | 0 | Cuanto del avance de la cuspide conserva al caer, en %. 0 = cae a plomo; mas = caida curva. |

Los valores se resuelven en `initial_velocity() → Vector2(horizontal, vertical)` desde angulo + magnitud. Cada bote escala el impulso inicial: `floor_bounce_scale(index) = pow(retained, index + 1)` donde `retained = 1.0 - decay_percent * 0.01`.

> [!info] El primer bote tambien decae
> El exponente es `index + 1`: todo contacto con el piso cuesta energia, incluido el primero. El rebote **no conserva la velocidad de llegada** —reinicia el arco desde `initial_velocity()` escalado—, asi que sin decay en el primer bote seria un reset al empujon original entero en vez de un rebote. Con `decay = 25`, un push de 30 m/s rebota a 22.5 y despues a 16.9. *(2026-08-04)*

## Gate: solo si poise esta quebrado

Push corre **siempre despues** de que el golpe cobro el poise y el stun. Pasa por `_breaks_poise()` — el mismo gate universal de `launch`, `slam`, `slam_bounce` y `slam_arc`. Un enemigo con poise intacto come el daño pero **no se mueve**.

> [!warning] El orden no es opcional
> `push()` llama a `_breaks_poise()` **sin** el `StunSettings` entrante, o sea que solo ve la reserva que ya esta quebrada: no tiene la consulta predictiva (`would_break`) que si usa `request_mover` para salir antes del daño. Armar un push contra un enemigo cuyo golpe todavia no cobro es pedirselo con la reserva intacta, y el gate lo descarta **en silencio**. Todo push se cobra despues del impacto; el unico desplazamiento que sale antes es el Mover de `BEFORE_DAMAGE`.

La excepcion es el enemigo aereo (`AIRBORNE`): nunca tuvo poise que oponer, asi que `_breaks_poise()` devuelve true y recibe el push completo aunque no este `STUNNED`.

El rebote del jugador (`PlayerEnemyBounce`) NO trae `poise_damage` propio: llamar `push()` sobre un enemigo que no estaba ya stuneado se descarta entero porque `_breaks_poise()` falla. *(2026-07-13)*

## Ejecucion del arco

1. **Entrada:** `EnemyBase.push(direction, settings)` verifica `can_receive_hit() + _breaks_poise() + !ragdolling`.
2. Cancela cualquier `Mover` activo (porque `_update_airborne` prioriza el Mover y pisaria el arco).
3. `_begin_airborne()` — abre estado aereo.
4. `_start_push_arc(direction.normalized())` — calcula velocidades desde `PushSettings`, asigna `_air_gravity = settings.acceleration`, `_cancel_air_hold()`, setea `_push_active = true`.
5. Cada frame en `_update_airborne()`: aplica aceleracion vertical propia (ignora gravedad normal), ejecuta `move_and_slide()`.

**Durante el arco:**
- Pinta al enemigo **acostado** (`_set_lying(true)`) — misma pose que stun aereo.
- Enciende humo (`_start_push_smoke()`) que tambien cubre el slide posterior.
- Desactiva colision con enemy_bounce_hitbox del enemigo itself (evita loop infinito de contacto) mediante `apply_spike_hit` path — el push es auto-contenido.

## Camara lenta en la cuspide

*(2026-11-10, falta probarlo jugando)* Un push que **sube** puede frenar en su cuspide: con
`apex_slowmo_seconds` > 0, cuando la vertical del arco deja de subir el **mismo arco sigue en tiempo
lento**: el enemigo se mueve a `apex_slowmo_time_scale` de su velocidad real y la aceleracion del push
corre a esa escala, asi recorre un poco y curva en vez de clavarse. Al vencer, el push se corta
(`_end_push`) y el enemigo cae a velocidad normal con su `airborne_gravity`, acelerando, conservando
`apex_fall_forward_percent` del avance que traia: la gravedad curva la caida (0 % = a plomo), y aterriza acostado como cualquier caida (`EnemyBase._tick_push_apex_slowmo`). Solo el
enemigo va lento: el jugador sigue a velocidad normal y puede alcanzarlo. Una sola vez por push; un
golpe nuevo con `Stop On Hit` lo corta como a cualquier arco. Es solo del enemigo: `PlayerPusher` no
lo usa.

> [!note] Primera version (descartada el mismo dia)
> La cuspide apagaba el avance hasta 0 y escalaba la caida por el time scale: el enemigo recorria
> ~1 m y se leia **quieto en el aire**, no en camara lenta. Tutupa: "debe recorrer un poco".

Primer uso: el 1er golpe (sin meter) del Y adelante aereo de tipo Dash de la [[Espada]]
(`sword_tap_forward_y_dash_air.tres`): 25 grados, 20 m/s, 1.0 s a 0.25, cae con el 35 % del avance.

**Aviso de entrada:** el push del Y adelante aereo de tipo Dash, sin RT, dispara una estrella fucsia (`VfxBrazoAgarre`, el contacto del Brazo) al comenzar realmente el tramo lento. Sale una en el brazo del Player y otra en el del enemigo. Usa `clavicle_l` si hay esqueleto; cuerpos sin ese hueso usan el offset configurado (por defecto 1 m sobre el origen). No sale al terminar ni si el push se corta antes de la cuspide. Los campos `PushSettings.apex_vfx_*` se configuran solo en ese push. La fuente se enlaza por referencia debil en una copia por aplicacion; el recurso compartido no retiene al atacante.

**Brazo-link (1.0 s):** las estrellas aparecen completas al abrirse la ventana y se mantienen hasta su vencimiento; al consumir el enlace se apagan ambas. La variante `vfx_brazo_link.tscn` sostiene la pose maxima del contacto del Brazo, sin estirar su animacion de entrada/salida. el tramo lento y las estrellas duran 1.0 s, con aberracion cromatica (`apex_aberration_amount`, sin cambio de FOV). La estrella del enemigo tiene multiplicador 2 (3.2); la del Player conserva 1.6. PULSAR el boton del Brazo mientras esta la estrella activa de inmediato la atraccion: veloz/intermedia vienen al Player y, contra la fuerte, el Player va hacia ella. No exige que el puno impacte ni consume un tap normal, pero el antebrazo SALE volando al enemigo a `apex_arm_reach_speed` y el Mover arranca cuando llega; mientras vuela ambos flotan sin caida (ver [[brazo-combate]]). El press usa el target habitual si tiene Brazo-link activo; si quedo fuera del cono busca al enemigo enlazado por este Player. La ventana tiene un reloj propio desde la estrella, aunque el push termine antes por contacto u otro golpe. `consume_brazo_link` corta el push y su slide, interrumpe el ragdoll, sostiene al enemigo y consume la ventana una sola vez. El input de enlace cancela la cuerda/tiron previo del Player antes de pedir el Mover. Al terminar la atraccion, los DOS cuerpos reciben un Floater de 0.2 s con gravedad 0; el cuerpo que espera se sostiene durante el viaje. Fuera de tiempo el press conserva el comportamiento normal del Brazo. La respuesta vive en `EnemyBase.apex_arm_response`; perfil y separacion final en `PushSettings.apex_arm_mover` / `apex_arm_stop_distance`. El Mover usa colisiones, no teletransporte. La atraccion termina por distancia/pared; tocar el suelo no la corta en el primer frame.

### Push especial

*(2026-11-12, falta probarlo jugando)* Hay **un solo** push especial en el juego: `data/weapons/sword/push_especial.tres` (pedido de Tutupa: "que solo exista 1 y se use ese en todos lados"). Solo guarda la parte especial: camara lenta en la cuspide (**0.25 s** a **0.4**, cae con el **100 %** del avance), estrella fucsia (1.0 s), aberracion 0.03 y Brazo-link. No tiene arco propio.

Un golpe lo usa con un `PushSettings` comun (su angulo, velocidad, aceleracion y rebotes) que lo apunta en `especial`. Al aplicarse, `PushSettings.with_especial()` (lo llama `AttackGlue._push_target`) copia el grupo Cuspide entero del especial sobre una copia del push del golpe. Los `apex_*` propios del push se ignoran mientras `especial` este puesto. Tocar `push_especial.tres` cambia la cuspide de todos los golpes especiales a la vez.

Usos (todos con aceleracion -25):

| Golpe | Arco |
|---|---|
| Estocadas de `X X espera X X X` (tierra) y estocada de `X X espera X X` (aire) | 0 grados, v17 |
| Diagonal de `X X X espera X X` | 70 grados, v17 |
| Remate de `X X X espera X X` | -40 grados, v17 |
| Remate de `X X espera X espera X` (aire) | -90 grados, v17, 1 rebote |
| Primera estocada de `Y Y espera Y Y` | 25 grados, v15 |
| Segunda estocada de `Y Y espera Y Y` | 70 grados, v17 |

> [!warning] La cuspide solo arranca si el arco sube
> `EnemyBase.push` la descarta si la vertical inicial es <= 0: un push a 0 grados o hacia abajo no tiene camara lenta, estrella ni Brazo-link. Por eso los especiales "rectos" salen a 20 grados, y los que bajan se dejan como push normal (Tutupa, *2026-11-12*).

## Rebote contra pared

*(2026-11-10, falta probarlo jugando)* El push **rebota contra la pared igual que contra el piso**, en el enemigo (`EnemyBase._tick_push_wall_bounce`) y en el Player (`PlayerPusher._try_wall_bounce`). Cada frame se revisan las colisiones laterales (`absf(normal.y) <= 0.7`):

1. Si quedan rebotes (`wall_bounce_times`, default 1), el arco **reinicia espejado contra la pared** (`PushSettings.wall_bounce_direction`: la horizontal de llegada reflejada sobre la normal) con el impulso inicial escalado por `wall_bounce_scale(index)` — mismo modelo que el piso: todo contacto cuesta `wall_bounce_decay_percent`, ya desde el primero. La direccion sale de la velocidad de **antes** del `move_and_slide`, porque despues el motor ya le saco el tramo contra la pared.
2. Agotados los rebotes, decide `Stop On Wall`: si esta, el arco termina (`_end_push()`, X/Z a cero); si no, sigue deslizando por la pared.

Los contadores de piso y pared son independientes. El tiron del Brazo (pusher `grab`) no rebota: va a un punto fijo. Cuenta como pared cualquier contacto lateral, tambien la capsula de otro enemigo (el Player la atraviesa durante su pusher).

## Rebote contra piso

`\_try_push_floor_bounce()` se llama despues de `is_on_floor()` en `_update_airborne()`. Si quedan botes disponibles:

1. Captura direccion horizontal planar. Si no hay horizontal, no rebota.
2. Calcula escala: `floor_bounce_scale(_push_floor_bounces)` — con el default de 25%, primer bote 75%, segundo 56.25%, tercero 42.2%, etc.
3. Reinicia arco: `_start_push_arc(planar.normalized(), scale)` — direccion horizontal conservada, nueva vertical como `absf(velocity.y)` (el arco siempre sube al rebotar).
4. Incrementa contador `_push_floor_bounces += 1`.

Con `floor_bounce_times > 0` el arco **no corta en el aire**: cada bote reduce impulso pero garantiza al menos ese bote. Solo después de agotarlos entra el slide.

## Slide post-piso

Cuando el arco toca suelo definitivamente (sin más botes), se arma el slide:

```gdscript
func _arm_push_floor_slide():
    if floor_slide_deceleration <= 0.0: return
    var planar := Vector3(velocity.x, 0.0, velocity.z)
    if planar.length_squared() < 0.0001: return
    _push_floor_slide_active = true
    _push_floor_slide_direction = planar.normalized()
    _push_floor_slide_speed = planar.length()
    _push_floor_slide_deceleration = floor_slide_deceleration
```

Captura direccion y velocidad horizontal en el instante de aterrizaje. A partir de aqui, el slide frena por separado hasta llegar a 0.

### Dos variantes segun cuerpo

Al aterrizar, el enemigo cae **acostado** (como todo push). Tiene dos rutas segun si tiene ragdoll fisicamente activo:

**Ragdoll** (`_tick_push_floor_slide`):
- El `RigidBody3D` rueda con `_push_floor_slide_direction * _push_floor_slide_speed`.
- Se sobreescribe X/Z del RigidBody via `move_toward(speed, 0.0, deceleration * delta)`.
- La friccion fisica NO interviene — el knob manda siempre.
- Cuando llega a 0: corta velocidad plana, para humo, deja caer el ragdoll natural.

**CharacterBody** (`_tick_push_floor_slide_character_body`):
- Se sobreescribe `velocity.x/z` directo del cuerpo y se llama `move_and_slide()`.
- El knock puede chocar contra paredes reales (a diferencia del ragdoll, donde el slide es pura fuerza aplicada).
- Cuando llega a 0: endereza con `_set_lying(false)`, aplica `_land()`.

**Sin piso el slide termina y el cuerpo cae** *(2026-11-10, falta probarlo jugando)*: antes el slide del CharacterBody iba con vertical 0 y seguia derecho sobre el vacio. Ahora va pegado al piso (`velocity.y = -1`) y, si tras el move no hay `World.on_solid_floor`, `_drop_off_push_floor_slide` corta el slide y el cuerpo cae acostado con `airborne_gravity`, conservando la horizontal; al tocar piso aterriza como cualquier caida acostada. En el ragdoll el slide se corta cuando el `RigidBody` cae a mas de `PUSH_SLIDE_FALL_SPEED` (2 m/s): deja de imponerle la horizontal y cae solo.

Ambas usan exactamente la misma formula de frenado — diferencia solo en el tipo de cuerpo. A 60 Hz con default 30 m/s², demora ~0.23 s en detenerse desde una velocidad plana de 7 m/s.


## Weapon push windows

Las armas arman push de tres formas:

1. **Directo:** `WeaponBase.arm_push(settings, delay)` — tras `delay` segundos desde el inicio de la ventana, ejecuta `_push_target(hurtbox, settings)` en todos los hurtboxes golpeados. El target recibe `call("push", direction, settings)`. La direccion es el facing del Player.

2. **Pusher del Player:** `WeaponBase.arm_player_pusher(mover_settings, delay)` — programa un `PlayerPusher` para el jugador. Una vez que la ventana conecta, dispara `_player.request_pusher(settings, direction)`. El Pusher es independiente del push del enemigo: maneja su propio arco, wall-bounce y floor-bounce.

3. **Desde un proyectil:** `AttackMovementProfile.rt_projectile_enemy_pusher` viaja hasta el `Projectile`, que lo aplica al cuerpo que impacta con **su propia trayectoria** como direccion. Es **alternativa** a `rt_projectile_enemy_mover`, no acumulativo: si estan los dos, el arco balistico cancela el Mover al entrar. Ver [[Mover y Floater]].

El pusher del Player (`PlayerPusher`) funciona igual que el del enemigo: usa `PushSettings`, tiene wall-bounce y floor-bounce (los dos reinician el arco) y termina al aterrizar. La diferencia clave: activa `collision_mask &= ~LAYER_ENEMY` al iniciar para atravesar cuerpos enemigos, y restaura la colision al terminar.

## Hitstop del push

El push del Player congela el juego **antes** de salir: el congelado arranca `hitstop_push_before_frames` (4) antes del empujon y sigue `hitstop_push_after_frames` (6) despues. Los dos viven en `PlayerTuning` y usan la misma `hitstop_curve` que el golpe (`hitstop_hit_frames`, 2). *(2026-10-15)*

- **Solo se anticipa el push programado** del gesto (`enemy_push_at`): `AttackGlue.arm_push` espera ese tramo final en **tiempo real** —el hitstop congela el reloj del Player, y con ese reloj el push saldria recien al soltarse el congelado— y avisa a `WeaponBase`, que pide el hitstop por cada enemigo golpeado con `EnemyBase.can_be_pushed()`. El push sale adentro del congelado y el enemigo sale despedido al soltarse.
- Un golpe que conecta **adentro** del anticipo arranca el hitstop en ese instante.
- Un golpe que conecta con el push **ya armado** se empuja en el acto: ahi no hay anticipo posible y el hitstop dura antes + despues desde ese frame.
- Los enemigos no tienen anticipo (`_push_hitstop_lead_seconds` = 0): su push no frena el juego.

## Relación con el momentum

Push no interactua con `bump_velocity` del jugador directamente. Pero si el jugador rebota sobre un enemigo que recibe un push, el push cancela el Mover que tenia el enemigo (ej. el plunge compartido) y el enemigo sale volando por su propio arco, lo que a su vez puede afectar la posicion del jugador durante el bounce.

El slide de push del enemigo es independiente del `bump_velocity` del jugador. El enemigo usa su propio `_push_floor_slide_*` mientras el player drena el suyo via `_bleed_momentum()`. Son modelos separados que operan en paralelos sin comunicacion.

## Interacciones conocidas

- **Cancelacion de Mover:** el push corta cualquier `Mover` activo (`ATTACK_RULE`) porque `_update_airborne` prioriza el Mover sobre el arco. Esto permite que un push sobrescriba un launch o plunge en curso.
- **Interrupcion por golpe:** un nuevo golpe que aplique puise rompe el push activo. `_end_push()` se llama, el enemigo queda en el aire, y el nuevo ataque toma control.
- **Ragdoll intermedio:** durante el ragdoll, el `_tick_push_floor_slide` (variante RigidBody) aplica la misma deceleracion de push. Si un `launch` interrumpe el ragdoll, el push anterior se pierde y el nuevo ataque toma control.
- **World switch:** si el enemigo cambia de mundo durante el push, pierde colision activada (`collision_layer = 0`) y el arco simplemente no avanza. Al reactivarse, continua desde donde quedo.

## Verificacion

E3 (2026-11-10): arco, piso, rebote de pared y slide que cae sin piso aprobados jugando por Tutupa.

## Relacionado

- [[Stun]] — gate de poise, direccion del golpe, feedback visual, ragdoll.
- [[Mover y Floater]] — la otra via de desplazamiento, y los slots del perfil que arman push.
- [[Momentum y Bump]] — el modelo de `bump_velocity` del jugador.
- [[Bloques]] — `SpikeWall`, que dispara push como hazard.
- [[Launcher y Aire]] — `slam_bounce` y `slam_arc`.
- [[Rebote en Enemigos]] — la contraparte del lado del jugador.

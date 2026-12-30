---
title: Stun
tags:
  - egoist
  - enemigo
  - combate
status: active
system_status: E2
hito: H1
---

# Stun

Sistema de stun y armadura de `EnemyBase`. Vive separado de [[Estados de Combate Enemigo]] porque tiene su propio criterio de entrada, independiente del resto de `combat_state`. *(2026-07-08)*

## Poise: el gate del stun

> [!important] El stun NO se decide golpe a golpe
> El criterio es universal (igual que el player, ver [[Combate]]): cada ataque trae un `poise_damage` en su `StunSettings`, ese poise **se acumula** en el receptor y el stun entra recien cuando el acumulado **alcanza la reserva** (`poise_max`). El acumulado **decae solo**: presion sostenida quiebra, golpes espaciados no. *(2026-07-13, reemplaza el umbral instantaneo `power >= threshold`)*

El medidor vive en `combat/poise.gd` (`Poise`), compartido por `EnemyBase` y `Player`. No es un `Node`: el decaimiento y la recuperacion se calculan al vuelo contra `World.now()`, asi que no hay trabajo por frame ni nodo que agregar a las escenas.

Ciclo completo:

1. Un golpe suma su `poise_damage` al acumulado (antes drena lo que corresponda al tiempo transcurrido).
2. Si el acumulado **no** llega a la reserva → **no hay stun**, solo daño a vida. El enemigo tira un **fogonazo blanco** (ver *Lenguaje de color*).
3. Si **llega** → entra el stun con la duracion que define la fuente (`grounded`/`airborne`), el acumulado vuelve a 0 y la reserva **baja un escalon**.
4. Ya `STUNNED` **no hay poise que romper** (esta quebrado): los golpes entran directo y extienden el stun. Eso es lo que sostiene el juggle y los combos.
5. Sin recibir golpes por `poise_recovery_time` (20 s), la reserva vuelve al **100%**. Es silencioso: el jugador no lo ve.

> [!important] El reloj de poise se congela en el aire y durante el stun
> `Poise.set_paused()` frena tanto el decaimiento del acumulado como la cuenta de `poise_recovery_time` mientras `EnemyBase.is_airborne()` o `is_stunned()` es true (stun normal o vulnerable cian por parry, ambos son `combat_state == STUNNED`). `EnemyBase._update_combat_state()` sincroniza la pausa todos los frames. Un enemigo lanzado o stuneado **no recupera poise** durante ese lapso; el reloj retoma exactamente donde quedo al tocar el piso o salir del stun. Los golpes que llegan mientras esta pausado igual suman poise con normalidad — la pausa solo afecta lo que pasa **entre** golpes. *(2026-07-15)*

### Degradacion: cada quiebre lo deja mas fragil

`poise_break_levels` es la escalera de multiplicadores de la reserva tras cada quiebre. Default: `[1.0, 0.8, 0.6, 0.4, 0.2, 0.0]` — editable **por enemigo**. En el ultimo escalon (`0.0`) la reserva es nula: **cualquier golpe lo stunea**. Castigar sin pausa es progresivamente mas facil; soltarlo 20 s lo devuelve a cero.

El **player NO degrada**: su escalera es `[1.0]` (un solo escalon), asi que su reserva siempre vuelve al 100%. Mismo componente, sin ninguna rama especial en el codigo.

Un golpe con `poise_damage = 0` **nunca** staggerea, ni con la reserva en cero: hace daño y nada mas.

## Entradas

| Metodo | Que hace |
|---|---|
| `receive_stun(stun: StunSettings)` | Entrada normal: llama `try_apply_stun` con `duration_for(is_airborne())` y el `poise_damage` del `StunSettings`. |
| `try_apply_stun(duration, poise_damage)` | **El gate**: come poise y stunea solo si quiebra la reserva. Si ya esta stuneado, entra directo. |
| `apply_stun(duration, color)` | Aplicacion directa que **ignora el poise** — para casos que ya decidieron que el stun aplica. Lo usa el estado vulnerable del parry (`_enter_parry_vulnerable`), una vez que su poise ya quebro la reserva, para pintar el stun cian. |
| `resolve_parry(player, dir)` | Outcome de un parry en ventana (ver seccion Parry): mete el poise del arma/ataque del player (**solo poise, sin HP**) y, si quiebra, entra al estado vulnerable cian. |

`MeleeAttack` llama `receive_stun` en su target cuando el `StunSettings` del ataque no es null (`_deal_damage`); si el target no tiene `receive_stun` pero es otro `EnemyBase`, usa `take_hit_from_enemy` que aplica stun via `_apply_stun_from_settings`.

## Armadura

La armadura **SUMA reserva de poise**, no es un umbral aparte:

- `armored` (export) define si el enemigo puede nacer armado: en `_ready` tira el dado de puntos (`armor_hits_to_break` + `armor_roll_weights`). Con 0 puntos nace sin armadura.
- **Mientras le queden puntos ningun golpe lo stunea** (Tutupa, *2026-11-04*; antes era "resistencia, nunca inmunidad"): la armadura se come el stun antes de llegar al poise. La excepcion son los golpes con `StunSettings.breaks_madness_armor`. El sweet spot del [[Mazo]] ya no la quiebra de un impacto: abierto en [[Capsulas]].
- Cada golpe le quita `armor_hit_points()` de quien pega (`_damage_armor`, en puntos: veloz 0.75, intermedia 1, fuerte 1.25, Player X 0.75 e Y 1.25). Ya stuneado no cobra.
- Al romperse: `combat_state` vuelve a `NORMAL` y **pierde el `armor_poise_bonus`** y `armor_damage_reduction`. `is_armored()` mira los puntos, no `combat_state`: un stun que entra con armadura pisa el estado, no la armadura.
- `apply_armor(duration)` reactiva la armadura por tiempo limitado (usado por ataques que la re-arman) y la revierte a `NORMAL` sola si nadie la cambio antes.

## Tuning del poise

Exports por escena en `EnemyBase` (excepcion de enemigos); en `PlayerTuning` grupo Stun > Poise para el player.

| Knob | Default | Que hace |
|---|---|---|
| `poise_max` | 6.0 | Reserva a romper. `WorldSwitchEnemy` e `HybridEnemy` usan 12 (cuesta mas), el ultra agresivo 9. |
| `armor_poise_bonus` | 6.0 | Reserva extra mientras esta armado. Se pierde al romperse la armadura. |
| `poise_decay_per_second` | 1.5 | Drenaje lineal del acumulado. Alto = hay que encadenar rapido. |
| `poise_decay_delay` | 0.5 | Segundos sin recibir poise antes de que el acumulado empiece a decaer. Mientras dura, el acumulado queda pisado (solo enemigos por ahora, el Player no lo usa todavia). |
| `poise_break_levels` | `[1.0, 0.8, 0.6, 0.4, 0.2, 0.0]` | Escalera de degradacion. El player usa `[1.0]`. |
| `poise_recovery_time` | 20.0 | Segundos sin golpes tras los que la reserva vuelve al 100%. |

Poise por fuente (primer pase, **pendiente de tunear jugando**):

| Fuente | `poise_damage` | Lectura |
|---|---|---|
| [[Espada]] base | 2.0 | 3 golpes seguidos quiebran a un enemigo comun. No rompe a un armado sola. |
| [[Espada]] dash cargado | 4.0 | — |
| [[Mazo]] base | 6.0 | **Quiebra de un golpe**, siempre. |
| [[Mazo]] freeze (sweet spot cargado) | 12.0 | Quiebra de un golpe **incluso armado**. |
| Dash del player | 2.0 | Suma al stagger como un golpe de espada. |
| Melee / ranged enemigo | 2.0 | Tienen que insistir para quebrar al player (reserva 6, drenaje 1.5/s). |
| `SpikeWall` | 6.0 | Un hazard quiebra rapido: `stun_poise_damage`. |

## Gate universal: _breaks_poise()

Todos los verbos de desplazamiento (`launch`, `push`, `slam`, `slam_bounce`, `slam_arc`) comparten un unico gate en `EnemyBase` (`_breaks_poise`): el movimiento entra **solo** si la reserva ya esta quebrada o el golpe la quiebra ahora. Un enemigo con poise intacto come el dano, tira fogonazo blanco y **no se mueve**. La excepcion es el enemigo aereo (`AIRBORNE`), que nunca tuvo poise que oponer y recibe el impulso completo aunque no este `STUNNED`.

- El **launcher** corre en `about_to_hit` y consulta poise sin consumirla (`Poise.would_break()`), para que el stun posterior vea al enemigo ya `AIRBORNE`. El golpe la consume despues en `on_hurtbox_hit`.
- Los demas verbos corren **despues** del golpe (`landed` o tras `try_apply_stun`), asi que les alcanza con `is_stunned()`.
- El **push** usa su propio arco balistico: ver [[Push]].

### El rebote del jugador no mueve al enemigo

`PlayerEnemyBounce` no trae `poise_damage` propio: rebotar sobre un enemigo **no lo desplaza** salvo que ya este stuneado. El jugador rebota igual —su impulso es suyo—, pero el enemigo aguanta plantado.

## Interaccion con el aire (juggle)

> [!important]
> Un golpe que aplica stun mientras el enemigo esta `AIRBORNE` (por `launch` o `push`) cancela el impulso previo, aplica un retroceso corto propio del stun y extiende `_airborne_until` hasta que termine el stun (`maxf(_airborne_until, _stunned_until)`) — queda suspendido en el aire, no cae hasta que el stun expira. `airborne_max_time` sigue siendo solo el tope de seguridad de caida, no compite con esta extension.

## Autoridad vertical

Un ataque que vaya a desplazar al enemigo pide `request_mover(settings, stun, starts_lying, true)`
en `about_to_hit`. El gate consulta poise sin consumirlo; el dano posterior aplica el stun viendo al
objetivo ya aereo. Cuando llega otro golpe, `EnemyBase.cancel_vertical_control()` corta el Mover y
Floater anteriores. Solo el perfil preparado por el mismo golpe se preserva para no cancelarse a si
mismo. Un `request_float` requiere un enemigo aereo y quebrado/stuneado.

El **push** es independiente de Mover: impone su propio arco balistico desde `EnemyBase.push()`,
cortando cualquier Mover activo (porque `_update_airborne` prioriza el Mover sobre el arco). Por eso
el rebote lateral del jugador saca al enemigo del descenso a la par en el plunge de la [[Espada]]:
el `push` corta ese Mover y el enemigo sale volando por su propio arco (ver [[Push]] para detalle).

## Acostado y ragdoll de aterrizaje

> [!important]
> Un enemigo **empujado** (`push`) o **stuneado en el aire** cae **acostado** (pose horizontal). Es solo la pose: la trayectoria previa no cambia — el hang del stun aereo y el arco del push siguen intactos. El rigid body NO existe en el aire. *(2026-07-10)*

- La pose acostada reusa el mismo eje que la inclinacion del stun (se aleja del atacante), pero al angulo pleno `lie_angle` (90 por default) y **girando sobre la MITAD del modelo** (centro de la capsula), no desde los pies — el cuerpo se tumba sobre su centro. La inclinacion corta del stun en tierra sigue pivotando desde los pies. En el piso (ragdoll) el pivote ya no importa: manda la fisica.
- **Esfera de proximidad (`GroundSense`)**: un `Area3D` esferico (mask `LAYER_WORLD`) siente el suelo un pelo antes que los pies. Cuando un cuerpo acostado la toca (tras haber salido del rango una vez), arranca el ragdoll **justo antes** del contacto real, para que se vea natural. Los pushes bajos que nunca salen del rango caen por `is_on_floor()`.
- **Ragdoll de cuerpo unico**: al aterrizar acostado, el `CharacterBody3D` apaga su colision y su `Visual`, y un `RigidBody3D` (`Ragdoll`, `top_level`, mask `LAYER_WORLD`) toma la posta con la velocidad heredada + un giro (`ragdoll_spin`) para rodar. El cuerpo (Hurtbox/luz) sigue al ragdoll en el plano. El ragdoll es una representacion fisica, no reemplaza `combat_state`: si el enemigo ya estaba stuneado, conserva el brillo y la luz amarillos en el mesh activo.
- **Se para**: tras `ragdoll_getup_delay` (0.5 s, el "se para en X") y solo cuando ya vencio cualquier stun vigente, el ragdoll se congela, el cuerpo se reubica donde rodo y se endereza con un tween de `ragdoll_stand_time`. La reubicacion pasa por `_restore_body_from_ragdoll`: toma X/Z del `RigidBody` y la **Y de un raycast al piso real** (`_floor_y_below`, mask `LAYER_WORLD`), no la altura de despegue. Asi, si el cuerpo rodo por un borde a otro nivel, se para donde quedo y no salta de vuelta a la altura desde la que lo lanzaron. *(2026-07-15, reemplaza el snap a `_airborne_ground_y`)*
- **El ragdoll es un estado quebrado: se lo puede juggle**. Como todo ragdoll viene de un stun o un push (ambos ya quebraron la reserva), el cuerpo caido cuenta como quebrado en todos los gates: `_breaks_poise`, `try_apply_stun` y la pausa del poise tratan `_ragdolling` igual que `is_stunned()`. Un `launch` sobre un ragdoll **lo interrumpe** (`_interrupt_ragdoll`): el `CharacterBody` vuelve a mandar en la posicion donde quedo el `RigidBody`, se marca `STUNNED` y sale volando de nuevo. El stun del mismo golpe (que cae sincronico en `receive_hit`) entra directo y sostiene el juggle. *(2026-07-15)*
- Durante el ragdoll un golpe **sin launcher** extiende el timer, congela el `RigidBody3D` y mantiene el feedback amarillo (no lo levanta: solo el `launch` interrumpe). El **daño siempre entra** por `Hurtbox.receive_hit → Health`.
- **Slam de un paso** (`AttackStep.slam`, *2026-11-11*): un golpe que stunea puede acostar al enemigo a proposito. `AttackGlue.register_step_hit` llama al verbo `knock_down(down_speed, floor_time)` del golpeado DESPUES del Mover ON_HIT del perfil. `EnemyBase.knock_down` lo acuesta (`_set_lying`): si esta en el aire (o flotando por ese Mover) lo baja con `slam` a `slam_down_speed` y aterriza acostado; en el piso entra directo a `_start_ragdoll`. Sin ragdoll, eso es `_land_lying`: queda tirado y stuneado `slam_floor_time` (0.7 s en la Espada, pose acostada procedural; `_lie_on_floor`) y recien ahi `LayToIdle` + `hold_stun_for_getup`. Si lo relanzan en el piso, esa espera se descarta. Si la armadura o el poise frenan el stun, no hay slam.
- Tuning (exports por escena, excepcion de enemigos): `lie_angle`, `ragdoll_getup_delay`, `ragdoll_stand_time`, `ragdoll_gravity_scale`, `ragdoll_spin`, mas el radio/altura de la esfera `GroundSense` en la escena. *(2026-07-10, pendiente de tunear jugando)*

> [!note] Diferidos a H3
> El ragdoll es de **cuerpo unico** (la capsula rueda), no por huesos — el ragdoll por `PhysicalBone` espera al rig de H3 ("cero arte final antes de H3"). La reubicacion al pararse usa la **altura de despegue** (greybox plano); en H3, raycast al piso real para terreno con desnivel.

## Direccion del golpe

`_last_hit_direction` es la direccion que **aleja al enemigo de su atacante**, no la de la hitbox que lo toco. La calcula `_remember_hit_direction()` desde la posicion de quien golpea; la direccion de la hitbox (`hitbox → hurtbox`) solo entra como fallback cuando no hay atacante posicionable.

> [!important]
> La hoja de un arma orbita alrededor del jugador (ver [[Combate]]): a mitad de un swing esta a un costado del enemigo, o mas alla. Su posicion no sirve como origen del golpe.

Tanto el retroceso como la inclinacion del stun leen esta direccion. *(2026-07-09)*

### Excepcion: los golpes que viajan

La regla de arriba resuelve el problema del **melee**, donde la hoja orbita. Un proyectil no orbita: viaja recto, y quien lo tiro puede estar en cualquier lado — mas todavia tras un homing, o tras un deflect, donde el "atacante" pasa a ser el player aunque el tiro venga de enfrente. Ahi la **trayectoria** es la direccion real del golpe.

`EnemyBase.override_next_hit_direction(dir)` la fuerza para UN golpe: `_remember_hit_direction` la usa en vez del atacante y la consume, asi el override no sobrevive al resto de la pelea. Lo prende cada proyectil con `hit_direction_from_trajectory` (`@export` por escena, apagado por default — hoy solo la onda de corte de [[Espada]], en `visual/vfx_sword_slash.tscn`). `apply_spike_hit` hace lo mismo a mano para los hazards. *(2026-08-04)*

> [!warning] No es solo pose
> `_apply_stun_knockback` **mueve el cuerpo** con esta direccion, y corre dentro del mismo `receive_hit` que el daño. Por eso el override se pide ANTES del golpe: pedirlo despues llega tarde, con el retroceso ya escrito.

## Parry

> [!important] El parry hace daño de poise, no de HP — Ofensivo y Defensivo
> Existen **dos parrys**:
> 1. **Parry ofensivo (de ataque):** el player contragolpea a un enemigo a mitad de su swing (dentro de la ventana de `MeleeAttack`). Mete el poise del arma y tipo de ataque (`parry_poise_normal`, `parry_poise_charged_x`, `parry_poise_charged_y`).
> 2. **Parry defensivo (ventana con RT / R2, `meter_button`)** — *se va a quitar (2026-12-29), ver [[Shiryu]]*: presionar RT fuera de un tap direccional abre una ventana de `parry_window_duration = 0.2 s` (`PlayerCombat._try_start_defensive_parry`). Cuesta `meter_parry_cost = 0.3` barras al activarse y emite afterimages del jugador desplazadas a ambos lados con el gradiente rojo y celeste de los movimientos cargados (`MeshAfterimages.Source.PARRY`, `data/mesh_afterimages_parry_tuning.tres`). Si un ataque enemigo te golpea durante esa ventana (`Player.try_defensive_parry`), el golpe no hace daño ni stun, aborta el swing enemigo, **reembolsa las `0.3` barras y otorga `+0.1` barras** (`meter_parry_gain = 0.1`), y aplica al atacante el mismo poise que un parry de ataque normal (`parry_poise_normal`), con su VFX, hitstop, cámara lenta y Meter Boost (`WeaponBase.trigger_defensive_parry_feedback`). *(2026-11-13)*
>
> En ambos casos, si ese poise **quiebra la reserva**, el enemigo entra al estado **vulnerable cian**; si no alcanza (armado / reserva alta), tira el fogonazo blanco y sigue peleando. *(2026-07-14, reemplaza el `apply_parry_stun(1.2)` fijo)*

**Poise que inflige (por arma, en `WeaponTuning`):** tres valores, aéreo y suelo comparten cada uno.

| Knob | Espada | Mazo | Lectura |
|---|---|---|---|
| `parry_poise_normal` | 10.0 | 8.0 | Golpe normal. Quiebra a un enemigo común (reserva 6) de un parry. |
| `parry_poise_charged_x` | 9.0 | 12.0 | Cargado X (dash / vueltas). |
| `parry_poise_charged_y` | 12.0 | 16.0 | Cargado Y (launcher / cargada aérea). Quiebra incluso a un armado (reserva 12). |

El valor lo resuelve `PlayerCombat.current_parry_poise()` según el `AttackKind` del último ataque
iniciado (tap = NORMAL, hold X/Y = cargado). Lo lee el enemigo parriado por duck typing.

**Qué ataques pueden parriar:** el combo normal y la Y cargada aérea siempre pudieron; ahora
además el **X cargado (dash)** y el **Y cargado terrestre (launcher)** son `can_be_parried = true`
(Espada y Mazo). El AOE aéreo del Y del Mazo queda sin parriar a propósito (es multi-target).

**Outcome de un parry correcto (`ParryTuning`, `data/parry_tuning.tres`, compartido):**

- Rompe la reserva (queda `STUNNED`, así el juggle entra directo) y **stun `stun_duration = 1.5s`**.
- Estado **vulnerable**: durante `vulnerable_duration` (1.5s) recibe daño `× damage_multiplier` (2.0).
  El multiplicador lo aplica `Hurtbox.receive_hit` vía `EnemyBase.incoming_damage_multiplier()`.
- Pinta **cian** en vez de amarillo (`cyan_color`) con emisión más alta (`cyan_emission_energy`).

Un enemigo puede sobreescribir el `.tres` compartido con su propio `@export var parry_tuning`.

**Dónde tiene que tocar el golpe:** en el **cuerpo** (Hurtbox) del enemigo **o en su arma**. Mientras
la ventana está abierta, la hoja del `MeleeAttack` se expone en la capa `World.LAYER_PARRY`
(`Hitbox.set_parryable`); una hoja del Player que admite parry y la toca hace el mismo parry que
pegarle al cuerpo (`Hitbox._on_blade_clash`: `try_parry` del enemigo y `parried`). Fuera de ventana,
chocar armas no hace nada. El barrido del dash cargado de la Espada sigue mirando solo cuerpos.

**Un parry nunca viene con daño.** El golpe enemigo y el parry no pueden salir los dos del mismo swing:

- **Choque simultáneo → gana el parry.** Si al golpe enemigo le toca entrar mientras una hoja del
  Player (que admite parry) está prendida, ya toca el Hurtbox del enemigo sin haberle pegado en este
  swing y el enemigo está en su ventana, el golpe enemigo no cuenta (`Player.wins_parry_clash`,
  consultado por `Hitbox` antes del daño); la hoja del Player lo parrea.
- **Golpe enemigo primero → no hay parry.** Un swing enemigo que ya conectó no se puede parriar
  (`MeleeAttack.try_parry` mira `Hitbox.has_landed`): el Player comió el golpe y el suyo pega normal.

**Frenado y pulso del parry:** al parriar a un enemigo el juego entero (Player incluido) se
**frena** durante `parry_hitstop_frames` frames del arma con que se parrió (`WeaponTuning`, grupo
Parry: Espada 30, Mazo 30, a 60 Hz; 0 lo apaga) siguiendo `parry_hitstop_curve`: arranca al **25 %**
de velocidad y vuelve a 1 exponencialmente (sin curva quedaría quieto todo el rato). A la vez
arranca el **pulso de golpe** del sweet spot (`GameManager.punch_pulse`) con knobs propios
`parry_*`: aberración cromática (0.3; subida/bajada 20/80 %) en `parry_pulse_duration` (0.9 s
reales), sin cambio de FOV (`parry_fov_boost` 0; negativo cierra, positivo abre). Con la curva del
FOV (50/50 %, `parry_pulse_falloff` 5) la cámara **gira a centrar el punto del parry** (donde nace
su VFX, `WeaponBase._parry_vfx_point`): en el pico queda en el centro exacto y después vuelve a su
encuadre (foco de `GameManager.punch_pulse`, aplicado en `CameraRig._move_to`). El VFX del choque
sale a `parry_vfx_scale` (Espada 2.1, Mazo 2.25). Lo pide todo `WeaponBase._on_parried`, junto con
el meter. El **deflect** de proyectil tiene exactamente el mismo efecto (VFX, frenado y pulso con
foco en el contacto de la hoja). La cámara lenta de `GameTuning` está apagada para los dos
(`slow_motion_on_parry` y `slow_motion_on_deflect` en false).

Para practicarlo contra un ataque elegido: boton **Parry** de la [[Escena Prueba Enemigos]].

### Parry de proyectil: es un deflect, no el cian

> [!important] Parriar un proyectil NO abre el estado vulnerable
> El parry melee y el parry de proyectil son **dos cosas distintas**. Contragolpear a un `Projectile`
> con el arma no llama `resolve_parry` ni toca `current_parry_poise`: solo **da vuelta el proyectil**
> contra quien lo tiró (`Projectile.try_parry` → `_deflect`). El castigo no lo pone el parry, lo pone
> el **impacto**: cuando el rebote le llega, el tirador come el daño y el stun **de su propio tiro**
> por el pipeline de poise de siempre (`take_hit_from_enemy` → `_apply_stun_from_settings`). O sea que
> se auto-staggerea. *(2026-07-14, pendiente de tunear jugando)*

Cómo se vuelve golpeable: el `Projectile` es un `Area3D` en `collision_layer = 0`, así que el `Hitbox`
del arma (que solo mira `LAYER_HURTBOX`) **no lo veía**. Ahora se arma su propia `Hurtbox` por código
en `_ready` — por código y no en un `.tscn` porque los proyectiles se instancian por código
(`RangedAttack._build_projectile`). Sin esa superficie no hay parry posible.

Al deflectar: el **player pasa a ser el tirador** (y por eso el proyectil lo empieza a ignorar) y el
enemigo que disparó pasa a ser el **objetivo del homing**. Solo el player deflecta (la hoja de un
enemigo que roce el proyectil lo deja pasar) y solo una vez por proyectil.

**Knobs (`DeflectTuning`, `data/deflect_tuning.tres`, compartido):**

| Knob | Default | Lectura |
|---|---|---|
| `speed_multiplier` | 2.0 | Velocidad del rebote respecto del tiro original: vuelve al doble. |
| `damage_multiplier` | 1.0 | Daño del rebote. En 1.0 el parry es defensa pura; subirlo lo vuelve recompensa. |
| `lifetime` | 5.0 | Segundos de vida que se le devuelven al rebotar (un tiro parriado tarde moriría antes de volver). |
| `turn_rate` | 120.0 | Homing del rebote, en grados/s. Reemplaza al `turn_rate` del tiro. 0 = va recto adonde estaba el tirador. |
| `hurtbox_radius` | 0.45 | Radio de la esfera golpeable: la ventana **espacial** del parry. |

Un proyectil puede sobreescribir el `.tres` compartido con su propio `@export var deflect_tuning`, o
apagarse del todo con `parryable = false` (no arma la hurtbox: el arma lo atraviesa).

> [!warning] Un proyectil muy rápido es **imparriable**: atraviesa la hoja entre frames
> La detección de `Area3D` es **discreta** (mira overlaps por frame, no barre la trayectoria). A 60 Hz,
> un proyectil a `projectile_speed = 100` avanza **~1.67 m por frame de física** — mucho más que su
> propia hurtbox (0.45 de radio, 0.9 de diámetro). Puede **teletransportarse de un lado de la hoja al
> otro sin registrar overlap**, y el parry no conecta nunca aunque el timing sea perfecto.
>
> Hoy `ranged_dead.tscn` tira a **100** y `hybrid_enemy.tscn` a **60**: ambos están en zona de riesgo.
> Si al probar jugando el parry de proyectil "no responde", **es esto y no el timing**. Se arregla
> bajando `projectile_speed` o subiendo `hurtbox_radius` (que existe justo para esto) — las dos son
> decisiones de feel, se validan jugando. Si ninguna alcanza, la salida real es detección barrida
> (raycast del recorrido del frame), que hoy no está hecha. *(2026-07-14, sin validar jugando)*

## Golpes al player

Los ataques melee y proyectiles enemigos llevan su propio `StunSettings`. Si su poise **quiebra
la reserva** del player, este entra en stun (modo `STILL` o `PUSH`), se aleja del atacante o pierde
el control segun el modo, y emite amarillo. Si no la quiebra, come el daño, tira el fogonazo blanco
y sigue jugando.

El camino difiere por familia de ataque:

- **Melee** (`MeleeAttack`, sobre `AttackGlue`): pega via `Hitbox`/`Hurtbox` como cualquier arma. El
  stun sale del contrato generico `Player.on_hurtbox_hit` (modo `STILL`, ver mas abajo). El empujon
  extra de un golpe puntual (los dos `Sword_Dash` del combo, ver [[Ataques Enemigos]]; todo golpe
  del combo trae `poise_damage` 100, asi que siempre stunea) es un `AttackMovementProfile.enemy_push` que se
  cobra con `Player.push()` — el mismo contrato que ya usaba `EnemyBase.push()` del lado enemigo — y
  exige `is_stunned() == true`: por eso el stun de `on_hurtbox_hit` tiene que correr primero (y
  corre, porque `Hurtbox.receive_hit` aplica dano+stun ANTES de emitir `landed`, que es lo que arma
  el push).
- **Proyectiles/ranged** (`Projectile`): siguen llamando `player.receive_stun()` directo en modo
  `PUSH` con `player_stun_push_speed`/`player_stun_push_vertical_speed` (exports del ataque), sin
  pasar por `on_hurtbox_hit`.

## Contrato `on_hurtbox_hit`: quien stunea al player

> [!important] El stun NUNCA es automatico — lo decide el dueño golpeado
> `Hurtbox.receive_hit` aplica el daño pero jamas aplica stun por su cuenta: se lo delega entero al
> `owner_node` por duck-typing (`on_hurtbox_hit(from, damage, hit_direction, stun)`), igual que ya
> hacia `EnemyBase.on_hurtbox_hit`. `Player.on_hurtbox_hit` llama `receive_stun(stun,
> PlayerStun.Mode.STILL, hit_direction)`. Sin este metodo, un ataque que pega por `Hurtbox` (todo el
> melee enemigo) hace daño pero no staggerea nunca, y como `Player.push()` exige `is_stunned()`, el
> push tampoco sale.

## Barra de escape (golpes recibidos)

> [!important] No es el poise
> El poise decide si un golpe te **stunea**; la barra de escape mide cuanto llevas **siendo golpeado** y
> es la valvula que te saca del combo. *(2026-10-19, pendiente de probar jugando)*

`PlayerEscape` (`player/player_escape.gd`, hijo `Escape` creado por codigo en `Player._ready`). Cada golpe
que te conecta suma su `StunSettings.escape_fill` (1 = ligero, 2 = pesado, 0 = no llena; default 1) a una
barra de `escape_max_fill` (6). Sin golpes por `escape_decay_delay` empieza a vaciarse a
`escape_decay_per_second`. **Al llenarse**: sale el stun, vuelve el control, se recargan doble salto y
airdash (`escape_restores_air_resources`) y tienes `escape_iframe_duration` de invulnerabilidad. Durante
los i-frames nada te llega: ni daño (`Player.can_receive_hit`) ni stun (`try_apply_stun`) ni barra.

El HUD la dibuja bajo la vida (`ui/hud.gd`, creada por codigo): se ve solo mientras te pegan y se pinta
celeste durante los i-frames.

### Todo golpe recibido se ve
`Player._register_hit` (lo llaman `receive_stun` y `on_hurtbox_hit`):
- **Sangre**: `PlayerBlood` (`GPUParticles3D` one-shot, `top_level`) en el pecho, hacia donde pego el golpe.
- **Fogonazo blanco** en todo golpe, stuneado o no (`play_combat_flash(..., force)`), a diferencia del chip
  que solo sale cuando aguantas.

Knobs en `PlayerTuning`: grupos **Golpe recibido** (`hit_flash_*`, `blood_*`) y **Barra de escape**
(`escape_*`).

### Verbos que un enemigo le hace al player
Contrato duck-typed (se registran en el docstring de `Hurtbox`); si el verbo no existe el ataque corre
en silencio, asi que lo vigila `tools/check_player_hit_verbs.gd` (por MCP, juego entero).

| Verbo | Que hace |
|---|---|
| `push(direction, PushSettings)` | El empujon de siempre (ver [[Push]]): exige estar stuneado. |
| `launch_up(velocity, stun_duration = -1)` | Te lleva al AIRE (stun en modo PUSH con esa velocidad) para seguir el combo arriba. No entra con i-frames de dodge o escape. *(2026-10-19, pendiente de probar jugando)* |
| `pull_toward(point, speed)` | El agarre desde lejos: te jala en linea recta a `speed` m/s hasta `point` y te deja plantado. Es el tiron GRABBED del Pusher: **solo saltar o dashear lo suelta**, asi que escapar es un gesto tuyo. *(2026-10-19, pendiente de probar jugando)* |
| `request_mover(settings)` con el player stuneado | **Juggle aereo** (lanzador de la esfera): el stun NO se cancela; el Mover del atacante sube al player y su Floater lo deja colgado, todo stuneado. Los golpes siguientes re-stunean sin cortar la subida ni el hang; `push` (el remate), el escape o el aterrizaje lo cierran. El stun se alarga lo que dura la subida + el hang. *(2026-10-19, pendiente de probar jugando)* |

## I-frames del dodge

> [!important] El gate vive en `try_apply_stun`, no en el Hurtbox
> El daño (HP) del player pasa por `Hurtbox.can_receive_hit()` — ahí `Player.can_receive_hit()`
> bloquea via duck-typing. El stun de melee (via `on_hurtbox_hit`) y el de proyectil (via
> `receive_stun()` directo) confluyen los dos en `try_apply_stun()`, el embudo real de TODO stun del
> player (tambien lo usa `SpikeWall`). Por eso los i-frames se cortan ahí y no en `can_receive_hit`:
> cortar solo ahí hubiera bloqueado el daño pero dejado pasar el stun. *(2026-07-13)*

Durante el dodge (`PlayerDash.dodge()`, nunca en `force_dash`), `PlayerDash._iframe_timer` corre
en paralelo al timer del dash y expone `is_invulnerable()`. Clampeado a la duracion del dash
(el timer solo tickea mientras `is_dashing`). `Player.try_apply_stun` devuelve `false` de entrada
si `dash.is_invulnerable()`, sin tocar poise. Tuning: `PlayerTuning.dodge_iframe_duration`
(grupo Dodge, default 0.1s) — **pendiente de tunear jugando**.

## Lenguaje de color del impacto

Cuatro colores, cuatro cosas distintas. Se leen sin HUD:

| Color | Que significa | Donde vive |
|---|---|---|
| **Rojo (fogonazo)** | Todo golpe que conecta: acuse breve de dano. Tiene prioridad visual incluso si el mismo golpe entra a stun; al vencer vuelve al amarillo/celeste/normal que corresponda. | `hit_flash_color` / `hit_flash_energy` / `hit_flash_time` (`EnemyBase`). |
| **Blanco** | El golpe **comio poise pero no quebro**: "te di, aguanto". Solo emision, un destello — el albedo no se toca, asi que no cambia el color del cuerpo. | `poise_chip_color` / `poise_chip_energy` / `poise_chip_time` (`EnemyBase`); mismos knobs en `PlayerTuning`. *(2026-07-13)* |
| **Amarillo** | **Stuneado**: la reserva se quebro. Pinta albedo + emision + `StunLight`. | `_stun_feedback_color` (`EnemyBase`), `stun_color` (`PlayerTuning`). |
| **Rojo** | **Hazard** (`SpikeWall`): stun + daño + push. El rojo distingue el peligro del entorno del impacto de combate. | `hazard_stun_color` (`SpikeWall`). *(2026-07-12)* |
| **Celeste** | **Vulnerable por parry**: la reserva se quebró con un parry. Pinta cian + emisión alta + daño multiplicado mientras dura la ventana. | `ParryTuning.cyan_color` / `cyan_emission_energy`. *(2026-07-14)* |

Manda siempre el estado mas fuerte: si el golpe quiebra, el fogonazo blanco no se dispara, y si un
stun entra a mitad de un destello, este se cancela para no pelearle la emision al amarillo.

## Chispas de impacto

`HitSparks` (`GPUParticles3D` one-shot) escupe chispas rojas incandescentes en **todo golpe recibido**, stunee o no. Nacen en la superficie que mira al atacante — `hit_sparks_height` sobre los pies y `hit_sparks_offset` adelantadas hacia el — no en el centro del cuerpo. *(2026-07-09)*

El emisor es `top_level`: las particulas viven en el mundo, asi que el squash, la inclinacion y el giro del enemigo no las deforman ni se las llevan. El halo ya funciona: `test_scene` tiene un `WorldEnvironment` con glow (ver [[Combate]]); la emision alta de las chispas lo aprovecha. Falta tunear el bloom jugando.

## Reaccion visual

Mientras `combat_state == STUNNED`, `EnemyBase` activa cuatro capas de feedback:

- Color amarillo + emision en los meshes bajo el pivote `Visual`.
- `StunLight` (`OmniLight3D`) amarilla, apagada por default y encendida solo durante el stun.
- Inclinacion del pivote `Visual` hacia atras, pivoteando desde los pies: el origen del enemigo esta a ras del piso, asi que `Visual` rota sobre el eje horizontal perpendicular al golpe. Tween de ida y vuelta.
- Squash: el enemigo se encoge a `stun_squash_scale` y rebota hasta su escala normal. Escala el pivote `Visual`, asi que se hunde contra el piso. Cada golpe reinicia el rebote, y un combo se lee como una sucesion de impactos.

El rebote ocupa solo el arranque del stun, no toda su duracion: termina de encogerse a los `stun_squash_in_time` segundos del golpe y ya recupero su tamaño a los `stun_squash_out_time`. El resto del stun el enemigo se queda grande. Los tiempos son **absolutos**, no fracciones: retunear la duracion del stun no deforma el gesto del impacto. Un stun mas corto que el gesto lo recorta. Corre en su propio tween, en paralelo con la inclinacion.

El retroceso desplaza al enemigo alejandolo del atacante, se decae durante el stun, y cualquier push nuevo introduce un arco balistico independiente en vez de acumularse sobre él. El squash solo afecta al pivote `Visual`: la capsula de colision y la `Hurtbox` no cambian de tamaño.

El mesh del arma (`MeleeAttack/Weapon`) no se pinta con el estado del enemigo: queda fuera del pivote `Visual` a proposito para no mezclar el feedback de stun con posibles telegraphs/colores propios del ataque.

Los valores son exports por escena en `EnemyBase`, siguiendo la excepcion actual de enemigos: `stun_knockback_speed`, `stun_knockback_decay`, `stun_tilt_angle`, `stun_tilt_time`, `stun_squash_scale`, `stun_squash_in_time`, `stun_squash_out_time`, `stun_emission_energy`, `stun_light_energy` y `stun_light_range`. *(2026-07-09, pendiente de tunear jugando)*

## Duraciones actuales de fuentes del jugador

La duracion la define la fuente via `StunSettings`; el enemigo solo decide si entra por threshold. En tierra el stun es corto — el enemigo se recupera rapido; en el aire dura mas para sostener el juggle.

- Espada normal y dash cargado: `grounded = 0.35`, `airborne = 1.0`.
- Dash del player: `grounded = 0.35`, `airborne = 1.0`.
- Mazo base: `grounded = 0.35`, `airborne = 0.9`.
- Freezes del sweet spot del Mazo: largos a proposito (`Resource_macefreeze = 1.4`, `Resource_maceairfreeze = 1.2`) para mantener enemigos congelados hasta la ultima vuelta.
- Parry correcto: `ParryTuning.stun_duration = 1.5` (compartido, `data/parry_tuning.tres`). No pasa por `StunSettings`; el parry mete poise por arma/ataque (`WeaponTuning.parry_poise_*`) y, si quiebra, entra por `apply_stun()` pintado cian. Ver sección Parry.

## Meter Boost

Parry y deflect alimentan el [[Meter Boost]] en el mismo escalon que un RT o un cargado
(`boost_gain_parry` / `boost_gain_deflect`). El enganche es la senal `Hitbox.parried`, que solo
escucha `WeaponBase` — o sea, solo cuenta cuando parria el Player. *(2026-08-11)*

## Relacionado

- [[Estados de Combate Enemigo]]
- [[Combate]]
- [[Armored Enemy]]
- [[Meter Boost]]

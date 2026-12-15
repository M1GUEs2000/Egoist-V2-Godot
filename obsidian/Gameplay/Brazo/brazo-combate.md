---
title: Brazo Combate
aliases:
  - brazo-combate
  - Brazo Combate
tags:
  - egoist
  - gameplay
  - combate
  - brazo
status: active
system_status: E2
hito: H2
---

# Brazo Combate

Uso del [[Brazo]] dentro del combate. Su funcion no es hacer de arma nueva, sino aumentar el kit que ya existe: mas control, mas opciones de aire y un boton para recuperar lectura cuando la pelea esta rapida o caotica.

## Brazo-link

Durante la estrella fucsia de 1.0 s del Y adelante aereo Dash sin RT, pulsar el boton del Brazo activa inmediatamente el Brazo-link: las capsulas veloz/intermedia vienen al Player y la fuerte atrae al Player hacia ella. No depende de que el puno impacte, pero el Brazo se VE: el antebrazo sale volando al enemigo (`PushSettings.apex_arm_reach_speed`, 60 m/s en `push_especial.tres`) con la cuerda tendida, y la atraccion recien arranca cuando el puno llega. Mientras vuela, los dos cuerpos quedan sostenidos con un Floater sin caida (gravedad 0) para que ninguno caiga. Durante el tiron el puno sigue enganchado al enemigo y al terminar (o cancelarse) se recoge como latigo (`PlayerArmGrab.start_link_reach` / `end_link_reach`). *(2026-11-12, falta probarlo jugando)* La estrella y la aberracion cromatica anuncian la ventana, que solo puede consumir una vez el Player que genero ese push. La ventana sigue los 1.0 s de la estrella aunque el push termine antes. Al terminar la atraccion ambos cuerpos flotan 0.2 s con gravedad 0. El input procesa Brazo-link antes de los gates del golpe normal (stun, stab, retorno y cadencia), con lectura del flanco tambien en fisica y un solo enlace por press. Al activarse cancela la cuerda/tiron previo del Player y el slide/ragdoll del receptor para que el Mover tenga el cuerpo; fuera de la ventana el Brazo conserva su comportamiento normal. Ver [[Push]].

## Implementado en Godot

`player/player_arm.gd` (`PlayerArm`) + `data/arm_tuning.gd` (`ArmTuning`, instancia
`arm_tuning.tres`). Primera pasada: solo el **brazo normal** (tap por tap); **brazo burst** y
**brazo fuerte** (ver [[Brazo]] > Decisiones abiertas) son diseño a futuro, todavia sin implementar.

El Brazo conserva su propio ciclo de `ArmHitbox`, cargas, cadencia y target pasivo — no es
`WeaponBase` y no usa `AttackSequenceRunner`. Un tap (`arm_attack`) pega al target del lock-on
pasivo: lockeado si hay uno (hard del [[Lock On]]), si no el enemigo mas cercano dentro de un cono
**angosto** frente al cuerpo (`attack_snap_half_angle`, 15 grados por lado, en `PlayerTuning`). El
soft lock-on no le afecta. El cono es angosto a proposito: sin hard lock el Brazo pega solo si
estas MIRANDO al enemigo; si no, el tap sigue de largo al interactuable o al filo, asi que un
enemigo cerca no te roba el ledge grab. Un enemigo tapado por el mundo tampoco cuenta (linea de
vista de [[Lock On]]). Daño y poise bajos
(`damage`, `stun` en `ArmTuning`); genera meter propio al conectar (`meter_gain_on_hit`).

**Secuencia del tap normal** (`arm_tap_sequence.tres`, `tuning.tap_sequence`): un `AttackSequence`
de **3 `AttackStep` sin repeat, sin clip** (el Brazo todavia no tiene animacion; cuando el puño
llega abre/cierra `ArmHitbox` sobre el enemigo durante `AttackSequence.step_time`). Cada press
dispara UN paso, en ronda: `pum, pum, pum` y vuelve al primero, nunca una rafaga de los tres pasos
en un solo press.

**Sin limite de golpes** *(2026-11-10, pendiente de aprobar jugando)*: ya no hay reserva de 3
cargas ni recarga (se borraron `max_taps`, `cooldown_duration` y los iconos "Brazo:" del HUD). Lo
unico que frena es la cadencia (`tap_cadence`), con UN tap de mas en cola
(`tap_buffer_duration`).

**Sin stopframe**: el golpe al enemigo no pausa el juego al terminar la carga
(`hitstop_arm_enemy_frames` = 0 en `player_tuning.tres`). Las otras cuerdas conservan la suya.

**El golpe viaja por la cuerda** *(2026-10-07, pendiente de aprobar jugando)*: el tap ya no
aparece encima del enemigo. Sale la cuerda fucsia con el antebrazo en la punta — la MISMA cuerda en
vuelo de filos e interactuables (`PlayerArmGrab.start_enemy_reach`, rapidez `ledge_reach_speed` /
`ledge_reach_acceleration`) — y el paso de la secuencia corre recien cuando el puño llega
(`PlayerArm.connect_enemy`). La carga se gasta al lanzar. Un segundo tap con la cuerda en vuelo
queda en cola y su vencimiento no corre hasta que conecta. Soltar L1 no corta esta cuerda (si la de
filos). La cuerda queda tendida durante la ventana del golpe y despues se recoge como latigo.

- **Carga antes de salir**: como toda cuerda del Brazo, el brazo carga en el muñon lo que la
  cuerda hubiera tardado en llegar y sale disparado; el golpe conecta en el mismo instante que
  antes. Ver [[Brazo#La cuerda CARGA y sale disparada]]. *(2026-10-15, aprobado jugando)*

- **Alcance**: `enemy_reach_range` (11 m, torso a torso al lanzar, `ArmTuning`). Un enemigo mas
  lejos se sigue marcando y el tap sale (gasta carga), pero la cuerda vuela solo 11 m en su
  direccion, no engancha nada y vuelve como latigo: sin golpe ni tiron.

- **Aceleracion extra en combate** *(2026-12-15, aprobado jugando)*: la cuerda al enemigo
  acelera `enemy_reach_acceleration_scale` (10.0) veces `ledge_reach_acceleration`, con la misma
  rapidez inicial. Filos, interactuables y el tap de empujon no cambian.

- **Flote al lanzar**: si estas en el aire, lanzar la cuerda a un enemigo te suspende
  `enemy_reach_air_float_duration` (0.1 s) con `enemy_reach_air_float_fall_scale` (0.4 de
  gravedad), en `ArmTuning` grupo "Combate: cuerda al enemigo".

**Solo pega, no hay tiron** *(2026-11-10, pendiente de aprobar jugando)*: el puño llega y le pega
al enemigo; ya no te lleva hacia el ni lo trae hacia vos. La secuencia `arm_tap_sequence.tres` ya
no trae `movement` (se borraron el tiron con el Pusher, el GRABBED del enemigo y los knobs
`pull_stop_distance`, `grab_enemy_fall_scale`, `grab_max_duration`).

**Hold al enemigo: el tiron vuelve como hold** *(2026-12-15, aprobado jugando)*: con
un enemigo marcado, L1 ya no pega al apretar, decide al soltar (`PlayerArm._tick_enemy_hold`):

- **Soltar antes de `hold_ready_time`** (0.2 s) es el tap de siempre: el golpe sale (o queda en
  cola) al soltar.
- **Mantener `hold_ready_time`** deja el hold LISTO si el enemigo responde al tiron
  (`apex_arm_response` distinto de NONE), sin limite de distancia. La estrella del agarre sale en el
  PUÑO del Brazo (no en el enemigo) y late ahi, una nueva cada `hold_star_pulse_interval`, mientras
  sigas apretando. El jugador flota `hold_ready_float_duration` (0.2 s) con
  `hold_ready_float_fall_scale` (0.2 de gravedad), solo si esta en el aire. Un enemigo sin respuesta
  no engancha: soltar sigue siendo tap.
- **No hay tiempo maximo**: soltar 10 s despues igual lanza el puño y tira, aunque el enemigo se
  haya alejado.
- **Apretar mientras el antebrazo vuelve** tambien arranca el hold (antes ese press se perdia). Un tap
  rapido con el antebrazo todavia volviendo sigue sin salir.
- **Soltar con el hold listo** lanza el puño (`hold_reach_speed`, 60 m/s) y, al llegar, corre el
  mismo tiron del [[#Brazo-link]]: quien viaja lo decide el enemigo (`apex_arm_response`:
  PULL_PLAYER te lleva a el, PULL_ENEMY lo trae a vos), con `hold_pull_mover` y
  `hold_pull_stop_distance`. El hold no pega: reemplaza al golpe.
- Un stun corta el press sin golpe ni tiron.

| Knob (`ArmTuning`, grupo "Combate: hold al enemigo") | Valor |
|---|---|
| `hold_ready_time` | 0.2 s |
| `hold_ready_float_duration` | 0.2 s |
| `hold_ready_float_fall_scale` | 0.2 |
| `hold_star_pulse_interval` | 0.3 s |
| `hold_reach_speed` | 60 m/s |
| `hold_pull_mover` | rapidez 30, `stop_on` 5, floater al terminar 0.2 s |
| `hold_pull_stop_distance` | 1.2 m |

**Mover al impactar en el aire** *(2026-12-15, aprobado jugando)*: cada cuerpo recibe su
propio `MoverSettings` si ESE cuerpo esta en el aire, sin depender del otro (`PlayerArm._apply_hit_float`).
Vienen marcados `only_floater`, asi que hoy solo cuelgan como los floaters de la [[Espada]]; apagando
`only_floater` en el `.tres` pasan a ser un recorrido real (direccion, distancia, velocidad, stop_on,
Floater al terminar...). FORWARD/BACK se resuelven contra el facing del jugador. `floater_activated_on_hit`
se ignora: el golpe ya conecto.

| Knob (`ArmTuning`) | Valor | A quien |
|---|---|---|
| `air_hit_player_mover` | `only_floater`, 0.1 s, 0.3 de gravedad (`mode` PARTIAL al 25 %, latente mientras sea `only_floater`) | Jugador, si esta en el aire y el hurtbox dispara el air-hit-stall (`Player.request_mover`; en piso o en dash no hace nada) |
| `air_hit_player_float_gravity_growth` | 2.0 | Jugador: cada golpe de Brazo seguido en el aire multiplica el `float_fall_scale` de su mover (0.3, 0.6, 1.0: topa en 1). Aterrizar o cualquier golpe de arma que conecte lo reinicia |
| `air_hit_enemy_mover` | `only_floater`, 0.15 s, gravedad 0 (lo deja quieto) | Enemigo golpeado, si esta en el aire y quebrado (`EnemyBase.request_mover`), estes vos en el piso o en el aire. La racha anti-spam acorta su `float_duration` |
| `air_hit_enemy_float_decay_base` | 1.1 | Anti-spam del hold del enemigo (ver abajo) |

Un cuerpo en el piso no flota. Ver [[Mover y Floater]].

**La gravedad del jugador crece si spameas el Brazo en el aire** *(2026-12-15, aprobado
jugando)*: la racha es del jugador (`PlayerArm._player_float_streak`), no por enemigo. Golpe 1 usa
la gravedad base del floater, cada golpe siguiente la multiplica por `air_hit_player_float_gravity_growth` (2.0). La reinicia cualquier
golpe de arma que conecte (escucha `ComboTracker.hit_registered`; el Brazo no registra ahi) y tambien
aterrizar.

**El hold decae si spameas el Brazo** *(2026-11-10, pendiente de aprobar jugando)*: cada golpe de
Brazo seguido sobre el mismo enemigo lo sostiene `duracion / 1.1^n`, con n = el numero de golpe
de Brazo seguido (1, 2, 3...): 0.136 s, 0.124 s, 0.113 s... Cualquier otro golpe tuyo sobre ese
enemigo ([[Espada]], [[Mazo]]...) resetea la racha y el siguiente Brazo vuelve a sostener entero.
La racha es por enemigo (`PlayerArm._arm_float_streak`).

**Carga mas corta contra enemigos**: la carga en el muñon del golpe al enemigo dura la mitad
(`enemy_reach_charge_scale` 0.5 en `ArmTuning`), asi que conecta antes. Filos, interactuables y
el tap de empujon cargan lo de siempre.

**VFX**: `ArmTuning` trae un aura permanente colgada del hombro izquierdo (`vfx_scene`, hueso
`clavicle_l`) y un zarpazo propio al conectar (`hit_vfx_scene`, el mismo tajo de la Espada pero en
X y en paleta morado/azul, con `hit_vfx_inset` para que se vea metido en el cuerpo golpeado y no
pegado al borde). Tinte de color opcional (`vfx_tint` + `vfx_primary_color`/`vfx_secondary_color`)
sobre efectos que expongan esos parametros (packs Binbun). Implementado, sin nota de feel propia
todavia.

El resto de esta nota (brazo cargado, sostenimiento aereo con agarre del enemigo, golpe a objetos)
es diseño a futuro, todavia no implementado.

## Intencion

El brazo permite mandar un puño remoto hacia el objetivo marcado por un lock-on pasivo. Ese golpe puede mantener enemigos un poco en el aire, reposicionarlos o sostenerlos el tiempo suficiente para que el jugador respire y decida el siguiente movimiento.

Debe apoyar los combos de armas sin robarles identidad:

- La [[Espada]] mantiene el flujo base.
- El [[Mazo]] controla masas y empuja fuerte.
- Las [[Dagas]] seran movilidad/persecucion.
- Los [[Punos]] seran agarre como arma H2.
- El brazo es transversal: siempre esta disponible.

## Lock-on del brazo

Distinto al [[Lock On]] de combos.

| Lock-on | Funcion |
|---|---|
| Lock-on de combos | Ayuda a orientar ataques de arma y alimentar `attack_step` hacia el objetivo. |
| Lock-on del brazo | Marca pasivamente hacia donde mira/apunta el jugador, sin moverlo hacia el objetivo. |

Regla importante: activar el brazo no debe disparar el avance de combo. El jugador puede moverse libremente mientras el objetivo del brazo queda marcado.

## Acciones posibles

| Accion | Idea |
|---|---|
| Tap de brazo | Puño remoto pega al objetivo marcado. Control ligero, poco o ningun costo. |
| Brazo cargado | Atrae o sostiene lo golpeado. Puede costar meter. |
| Golpe a enemigo aereo | Mantiene al enemigo suspendido un poco mas, para continuar combo o reposicionarse. |
| Golpe a objeto | Activa o atrae objetos golpeables si el sistema lo permite. |

## Rol de feel

El brazo existe para dar respiracion:

- Cortar la sensacion de caos sin pausar el combate.
- Dar un micro-momento de control cuando hay varios enemigos.
- Mantener el aire vivo sin convertir todos los ataques en launcher.
- Dar una opcion defensiva/neutral que no sea dodge ni arma.

## Restricciones

- No ocupa slot X/Y.
- No aparece en el loadout como arma.
- No hereda de `WeaponBase`.
- No debe invalidar el rol de [[Punos]] como arma de agarre.
- No debe volver trivial el juggle infinito: necesita cooldown, costo, limite de aire o decay.

## Preguntas de diseno

- Cuanto tiempo sostiene a un enemigo en aire.
- Si el sostenimiento escala con peso/tamano/armadura.
- Si enemigos armored pueden ignorarlo, resistirlo o consumir mas meter.
- Si el brazo rompe, extiende o pausa el combo global.
- Si puede fallar por rango o si siempre llega al target marcado.

## Relacionado

- [[Brazo]]
- [[Combate]]
- [[Lock On]]
- [[Meter]]
- [[Punos]]

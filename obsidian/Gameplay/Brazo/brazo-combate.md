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
system_status: E3
hito: H2
---

# Brazo Combate

Uso del [[Brazo]] dentro del combate. Su funcion no es hacer de arma nueva, sino aumentar el kit que ya existe: mas control, mas opciones de aire y un boton para recuperar lectura cuando la pelea esta rapida o caotica.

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
de **3 `AttackStep` sin repeat, sin clip** (el Brazo todavia no tiene animacion; solo abre/cierra
`ArmHitbox` durante `AttackSequence.step_time`). Cada golpe consume UN slot y dispara UN paso —
`pum, pum, pum` en tres presses, nunca una rafaga de los tres pasos en un solo press. La carga
solo se gasta si el golpe realmente sale (un tap descartado por cadencia no cuesta nada).

**Reserva de cargas** (`max_taps = 3`, `tap_cadence`): a diferencia de otros contadores del juego,
la regeneracion es **todo o nada**. El reloj (`cooldown_duration`) NO arranca al gastar la primera
carga: arranca recien al gastar la ULTIMA (la 3ra), y al cumplirse vuelve la reserva ENTERA de una
sola vez, no de a una. Gastar 1 o 2 cargas y parar deja la reserva parcial indefinidamente, sin
recuperar nada, hasta que se vacia del todo.

**Movimiento y hang por golpe**: cada `AttackStep.movement` es un `AttackMovementProfile` con
`player_travel`/`enemy_travel` (`MoverSettings`), igual que los golpes de la Espada — NO existe un
floater universal aparte (`Player.register_arm_air_hit` se borro). Al conectar, `PlayerArm`
resuelve la direccion contra el facing del jugador y pide `request_mover()` a los dos cuerpos; el
hang de cada golpe sale de `float_duration`/`float_fall_scale` dentro de ese mismo `MoverSettings`
(un Mover con `distance = 0` corre un frame y detona su Floater al terminar, ver
`combat/mover.gd`). Ver [[Mover y Floater]] y [[Plan Autoridad Vertical]].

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

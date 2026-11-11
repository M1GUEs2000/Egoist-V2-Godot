---
title: Comportamientos
tags:
  - egoist
  - gameplay
  - ia
status: active
system_status: E2
hito: H1
---

# Comportamientos

Catalogo general de los 15 estados del enum `AIState` (`GroundedEnemy`), que hacen **en general**. Como cambia la intencion de cada uno segun el nivel de hostilidad vive en [[Hostilidad]] y en las notas por nivel ([[Pasivo]], [[Reactivo]], [[Agresivo]], [[Ultra Agresivo]]). *(2026-07-08)*

> [!warning] No todos estan implementados
> De los 15 estados del enum, 13 tienen comportamiento real. `ATTACK_GROUP` y `CALL_HELP` existen como valor de enum y como flag en `allowed_state_flags`, pero **ninguna hoja del arbol los produce ni los maneja** — hoy son catalogo sin comportamiento, no un stub jugable. Ver tabla abajo.

> [!info] Capa de IA
> Cada estado vive en una de tres capas (game-ai): **decide** (que hacer), **steer** (como moverse — `GroundLocomotion`), **coord** (multi-agente). El spec con la hoja LimboAI de cada estado esta en el codigo, en `enemies/ai_spec/ai_states.yaml`.

## Estados implementados

| Estado | Capa | Que hace | Modulo |
|---|---|---|---|
| `IDLE` | decide | Quieto; fallback final si ningun otro estado es legal. | `_fallback_state` |
| `ROAM` | steer | Patrulla alrededor del punto de spawn, radio y tiempos aleatorios. | `GroundLocomotion.roam` |
| `ACTIVITY` | decide | Actividad idle propia (dormir, comer presas...); en la practica cae a `roam`/`stop` segun el estado previo. | `_process_no_target` |
| `ALERT` | decide | Beat de reaccion: se activa un instante al pasar de no ver a ver al target (`alert_duration`), antes de perseguir. | `Perception.is_alerted` |
| `CHASE` | steer | Persigue al target en linea recta. | `GroundLocomotion.move_toward` |
| `GUARD` | decide | Se queda quieto en su posicion (fallback de [[Reactivo]] sin target). | `_process_no_target` |
| `SEARCH` | steer | Busca de verdad: va a la ultima posicion conocida, revisa `search_points` (3) puntos a `search_radius` (4 m) alrededor y en cada uno se queda mirando `search_pause_min`-`max` (0.6-1.4 s). Al terminar se rinde y vuelve a lo suyo antes de que se acabe la memoria. Llega frenando (`arrive_at`, `search_speed` 2.2): ya no rebota en el punto. Un punto que no alcanza se saltea. Si su target murio no lo busca: lo olvida al instante (`_forget_dead_target`), y un Player muerto no es target. *(2026-10-24)* | `GroundedEnemy._tick_search` → `GroundLocomotion.search_last_known` |
| `ATTACK_MELEE` | decide | Ataque cuerpo a cuerpo: combo de swings con ventana de parry. | `MeleeAttack` |
| `ATTACK_RANGED` | decide | Windup, dispara `Projectile` con homing. | `RangedAttack` |
| `FLEE` | steer | Se aleja del target; tirada unica al cruzar 30% de vida. | `GroundLocomotion.flee_from` |
| `HIDE` | decide | Se esconde quieto; solo puede venir despues de `FLEE` exitoso y con el target fuera de vista. | `_process_flee` |
| `EVADE` | steer | Reposiciona (orbita al target esperando su ventana de ataque) y esquiva reactivamente el telegraph del player. | `_process_engage` · `_on_player_attack_telegraphed` · `GroundLocomotion.strafe` |
| `DEFEND` | decide | Guardia con bloqueo real: se planta encarando y el golpe de frente come menos dano y poise. Ver [[#DEFEND]]. | `_begin_defend` · `limbo_defend_window` · `on_hurtbox_hit` |

## Estados sin implementar (solo catalogo)

Ya no son huecos "a ciegas": cada uno tiene su capa y diseno destino en `enemies/ai_spec/`. *(2026-07-08)*

| Estado | Capa | Intencion | Diseno destino / que falta | Hito |
|---|---|---|---|---|
| `CALL_HELP` | coord | Pide refuerzos. | Coordinacion **ligera**: generaliza `_provoke_nearby` via señal a grupo (`blackboard.coordination`). Godot-native, sin director. | H2 |
| `ATTACK_GROUP` | coord | Ataque coordinado en grupo. | **Cubierto por el director**: la coordinacion vive en `AttackDirector` (tokens de ataque por target), no en un estado por enemigo — ver [[IA#Director de ataques]]. El valor del enum queda sin uso. | H1 |

Mientras no se implementen, dejarlos fuera de `allowed_state_flags` en las escenas no cambia nada — nunca se llegan a producir de todas formas.

## EVADE

El enemigo no se planta enfrente entre golpe y golpe: en rango de ataque **se espacia** y comete el golpe solo en su ventana, y ademas **esquiva reactivamente** el telegraph del player. Estado **E3**: aprobado jugando; faltan juice y edge cases.

**Parte proactiva (engage)** — `GroundedEnemy._process_engage`. El **melee tiene espaciado**:
entra, pega, **sale retrocediendo de cara** al target (`BACKPEDAL`, nunca de espaldas) hasta
`attack_range * melee_ring_fraction` — un ring **fuera** de su alcance —, y ahi **orbita** esperando
la cadencia (`attack_pause_min..max`) o el cooldown. Cuando abre la ventana, filtra ataques por su
banda de distancia y sortea por peso una sola vez: puede volver a entrar al combo cercano o cargar
el lunge declarado en `EnemyMeleeAttackOption`. El lunge fija direccion al terminar el windup; no
persigue al target durante el recorrido: mientras el avance tiene autoridad, la hoja que sostiene
el estado **no reorienta** al enemigo.

> [!warning] El ring manda sobre que gesto sale
> El enemigo pasa la espera parado en el ring, asi que la variante cuya banda cubra esa distancia
> es la que sale **siempre**. Si una banda tapa el ring, el combo cercano deja de salir. Ver
> [[Ataques Enemigos]] > Seleccion por distancia y lunge. *(2026-08-28)* Ya no se queda encima del jugador entre combo y combo.

El **solo-ranged mantiene distancia**: su proyectil declara una banda minima y, si el target invade
su ring, retrocede de frente hasta `attack_range * ranged_ring_fraction`; al recuperarlo orbita y
dispara cuando la banda/cadencia lo permiten. Esta regla mira las familias realmente equipadas, no
el tipo de prefab: un hibrido conserva combo/lunge de cerca y no huye como un tirador puro. El ring
se mide contra el rango de la familia activa, no contra el mayor.

El radio que activa el engage (`_engage_radius`) incluye el ring, no solo el alcance: si no, el melee saldria del engage apenas retrocede y volveria a perseguir, entrando y saliendo. Sin `EVADE` en `allowed_state_flags` no hay reposicionamiento: espera quieto mirando al target. La cadencia se trackea en el tick (`_update_attack_cadence`), fuera de la logica de decision.

**El combo compromete la direccion.** Mientras ataca, el enemigo ya no encara libre cada frame: gira como mucho `combo_turn_speed` (°/s) **entre golpes** y `combo_swing_turn_speed` **durante el swing** (`face_target_committed` → `GroundLocomotion.face_target_clamped`). El golpe sale hacia donde apunto al lanzarlo, asi que esquivarlo de costado sirve.

**Parte reactiva (esquive)** — los cinco principios de esquive humana:

1. **Leer el mundo fisico, no el control.** El sensor NO es un raycast a la hoja: la mano orbita al player y a mitad de swing la hoja esta a un costado del enemigo — su posicion no representa el ataque (misma regla que la direccion del golpe, ver [[Stun]]). El estimulo fisico es `PlayerCombat.attack_telegraphed(origin, direction)`, emitido al press, filtrado por `Perception` (cono + LOS): **solo se esquiva lo que se percibe** — por la espalda o fuera del cono no hay evade. Con `origin`/`direction` se chequea ademas que el enemigo este en rango y en la trayectoria real del golpe.
2. **Retraso humano simulado.** El telegraph escribe `blackboard.combat_incoming_attack_until`; el evade se ejecuta recien pasado `evade_reaction_time` (~0.2 s). Los swings procedurales tardan en llegar, asi que la ventana es real sin tocar el feel del player.
3. **Con dado, sin cooldown.** El 2026-10-22 Tutupa decidio "siempre"; el **2026-10-24** lo cambio a **70 %** (`evade_chance` 0.7, por escena): esquivando siempre no tenia sentido pegarle. El que no esquiva se come el golpe; la locura baja mas la chance (`madness_evade_loss`, ver [[Ecosistema Vivo]]). Con `evade_reactive` prendido (default) y `EVADE` en `allowed_state_flags` tira el dado en **cada** ataque que lo amenaza. `evade_reactive` apagado no esquiva nunca pero conserva el resto de EVADE (reposicionamiento); es el bool que maneja el CheckBox "Esquive" de la [[Escena Prueba Enemigos]]. Lo unico que lo frena es estar ya esquivando: un golpe nuevo no le reinicia el salto a la mitad, pero apenas termina vuelve a esquivar el siguiente. (`evade_cooldown` sigue borrado.)
4. **Ventanas de estado.** Solo puede rolear si: no esta atacando (`combat_attacking`), no esta stuneado/ragdoll, no esta en FLEE/HIDE y `EVADE` esta en sus `allowed_state_flags`. En recovery de su propio ataque tiene prohibido esquivar — ataca en la ventana correcta y el golpe entra.

Tuberia: `GroundedEnemy._on_player_attack_telegraphed` (conectado en `_ready` a `PlayerCombat.attack_telegraphed`) → gates en orden barato→caro (flags, esquive en curso, estado, percepcion, rango/trayectoria) → `_begin_evade(origin)` escribe `combat_incoming_attack_until` y agenda la ventana (es el punto donde se elige COMO esquivar) → pasado `evade_reaction_time`, la hoja `limbo_evade_window` (prioridad alta, despues de FLEE) produce `AIState.EVADE` con intent `STRAFE` sin ring → `GroundLocomotion.strafe()` perpendicular al origen del telegraph durante `evade_duration`.

- El esquive **siempre retrocede**: nunca es un paso de puro costado (contra un arco ancho no sacaba de la trayectoria). Al agendarlo, `GroundLocomotion.begin_evade` sortea una de tres formas — retroceso recto, diagonal atras-izquierda o diagonal atras-derecha — y la sostiene toda la ventana. `evade_diagonal_bias` decide cuanto abre la diagonal; en 0 es siempre retroceso recto.
- **Cuanto se despega es un knob directo**: `evade_distance` (metros). La velocidad no se tunea, sale de `evade_distance / evade_duration` y viaja en el intent. Con la misma distancia, una duracion mas corta lo vuelve mas explosivo.
- Exports por escena (excepcion de enemigos): `evade_reaction_time` (0.2), `evade_distance` (3.0), `evade_duration` (0.45), `evade_range` (3.5) en `GroundedEnemy`; `evade_diagonal_bias` (0.7) en `GroundLocomotion`.
- El cono de trayectoria es una const (`EVADE_TRAJECTORY_DOT` 0.25, generoso porque la mano orbital barre arcos anchos), no un export.
- **I-frames** (*2026-11-04*, Tutupa: "deben ser esquives reales"): desde que arranca el esquive (tras `evade_reaction_time`), `evade_iframe_fraction` de `evade_duration` es intocable — `GroundedEnemy.is_invulnerable()`, que leen `Hurtbox.can_receive_hit` y `EnemyBase.take_hit_from_enemy`. No es `can_receive_hit` del enemigo porque ese tambien gatea sus propios ataques. En el esquive saltando corre la misma cantidad de segundos desde el salto. Valores por capsula en [[Capsulas]].
- **El stun cancela lo agendado** (*2026-11-10*): si el golpe entra durante `evade_reaction_time`, antes de que arranque el esquive o la guardia, se pierden los dos y sus i-frames (`GroundedEnemy._cancel_reaction_on_stun`). Antes los i-frames corrian igual sobre el cuerpo stuneado y el golpe siguiente del combo lo atravesaba.
- **Orbitado contra un muro** (*2026-11-10*): trabado en el strafe, invierte el lado de la orbita en vez de disparar el rodeo lateral (`GroundLocomotion._update_stuck_timer`).
- **`SPACING` no es `EVADE`** (*2026-11-04*): retroceder u orbitar en el ring esperando ventana es el estado `SPACING`; `EVADE` es solo el esquive real. `SPACING` no tiene flag propio: lo habilita el flag de `EVADE`.
- El receptor del telegraph deja servida la condicion `IncomingAttack` que `DEFEND` tambien consume.
- Hojas del arbol: `limbo_engage_target` y `limbo_evade_window` en `EnemyLimboTreeBuilder`.
- Contratos del rol: dado 0 nunca agenda, dado 1 agenda, cooldown bloquea, fuera de trayectoria/percepcion/rango no agenda, en FLEE no rolea, y la ventana activa produce `EVADE` + intent `STRAFE`.

## DEFEND

Guardia con **bloqueo real** (decision de Tutupa, 2026-10-23). Estado **E2**: sin tunear jugando y
sin animacion propia (usa el slot `defend` del `EnemyAnimationSet`, si el set no lo trae no se ve
distinto del idle).

**Cuando bloquea en vez de esquivar** — mismo receptor y mismos gates que el esquive
(`_on_player_attack_telegraphed`: percibido, en rango, en la trayectoria, no atacando ni stuneado):

- No puede esquivar (`evade_reactive` apagado o sin `EVADE` en flags) → bloquea siempre. Con el
  CheckBox "Esquive" de la [[Escena Prueba Enemigos]] apagado, ahora se planta en vez de comerse el golpe.
- Puede esquivar → sortea `_defend_chance`: crece lineal con el ritmo del Player (ver [[IA#Leer al
  Player]]), de 0 si no ataca a `defend_spam_chance` (0.5) si spamea. *(Propuesta de Claude: contra
  el spam, esquivar cada golpe es caro; plantarse, no.)*
- Con la guardia arriba, cada golpe nuevo la extiende (`defend_duration`, 0.6 s) en vez de bajarla.

**Que hace** — la hoja `limbo_defend_window` (despues de la de esquive) produce `DEFEND` e intent
`FACE` al target: no ataca ni se mueve mientras dure. La guardia sube recien pasado
`evade_reaction_time`, como el esquive.

**El bloqueo** — `on_hurtbox_hit` decide si el golpe vino de frente (`defend_front_dot` contra la
posicion del atacante) y marca ese frame; en el mismo frame `incoming_damage_multiplier` escala el
dano por `defend_damage_scale` (0.25) y `try_apply_stun` el poise por `defend_poise_scale` (0.5). Un
golpe bloqueado muestra el fogonazo blanco del poise. Con suficiente poise la guardia se quiebra y
entra el stun normal; por la espalda o de costado entra entero.

Knobs por escena en `GroundedEnemy` > "Defensa".

## Contraataque con armadura

Pedido de Tutupa, *2026-10-28*. Un enemigo con armadura al que le estan pegando (un combo, un
proyectil, lo que sea) devuelve el golpe **por instinto** si la armadura le aguanta y no quedo
stuneado. Estado **E2**.

- **Cuando**: despues del golpe sigue armado (`armored` sin romper) o la armadura de locura se lo
  comio ([[Ecosistema Vivo]]). Si ese golpe le rompe la armadura o lo stunea, no hay contraataque.
- **Que hace**: abre `armor_counter_window` (0.6 s) contra el que le pego. En `_process_engage`
  cuenta como castigo: corta la pausa entre combos, entra aunque el otro siga en su combo
  (`wait_out_combos` no lo frena) y **no pide turno** al [[IA#Director de ataques|AttackDirector]].
  Lanza el ataque legal para la distancia (banda y cooldown igual que siempre). La traza dice "la
  armadura aguanto el golpe de X: se lo devuelve".
- Solo contra su target actual: si le pega alguien que no es su objetivo, no contraataca.
- Knobs por escena en `GroundedEnemy` > "Contraataque con armadura": `armor_counter_enabled`,
  `armor_counter_window`.

## Relacionado

- [[IA]]
- [[Hostilidad]]
- [[Enemigos]]

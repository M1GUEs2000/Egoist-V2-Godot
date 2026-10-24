---
title: IA
tags:
  - egoist
  - gameplay
  - sistema
  - ia
status: active
system_status: E2
hito: H1
---

# IA

IA cubre percepcion, decision, movimiento enemigo y seleccion de ataque.

## Motor de decision: LimboAI

> [!important] Backend unico, sin fallback
> El motor de decision es [[Integraciones|LimboAI]] (BT + HSM), validado en engine el 2026-07-13. **Todo trabajo nuevo de IA se hace sobre el arbol de LimboAI**: hojas `BTAction` / `BTCondition` en `enemies/ai/tasks/`, blackboard en `EnemyAIBlackboard` y forma del arbol en `EnemyLimboTreeBuilder`. `GroundedEnemy` no tiene FSM manual: si el GDExtension de LimboAI no carga, el enemigo no decide nada. *(2026-08-27)*

El arbol corre en un `BTPlayer` en modo manual, tickeado desde `_physics_process`. `GroundedEnemy` sigue siendo el glue: percepcion, target, cadencia de ataque y los gates del evade viven ahi, y el arbol los consume via los metodos `limbo_*`.

## Arquitectura y spec

El plano construible vive **en el codigo**, en `enemies/ai_spec/*.yaml` (no en la boveda: la boveda documenta, el codigo es la fuente).

| Archivo (`enemies/ai_spec/`) | Que define |
|---|---|
| `ai_states.yaml` | Los 15 estados, su capa (decide/steer/coord) y su hoja LimboAI. |
| `fsm_decision_tree.yaml` | La forma del arbol de decision y la frontera decision/ejecucion. |
| `hostility_profiles.yaml` | Los 4 perfiles como UN arbol compartido parametrizado por blackboard. |
| `blackboard.yaml` | Schema del blackboard seccionado (el decouple: percepcion escribe, decision emite intent, locomocion ejecuta). |
| `leaf_tasks.yaml` | Catalogo de hojas reutilizables, target scoring por utility y contrato de locomocion + stuck-check + enganche navmesh. |

**Tres capas** (game-ai): `decide` (que hacer), `steer` (como moverse — `GroundLocomotion`, incluye EVADE), `coord` (multi-agente — CALL_HELP, ATTACK_GROUP). Regla del decouple: la decision **emite intent**, nunca llama locomocion directo. Asi enchufar navmesh no toca la decision.

## Traza de decision

Cada enemigo explica que decidio y por que, para depurar la IA mirando. *(2026-10-23)*

- `ai_reason` (`String`): el porque del estado vigente en una linea humana, reescrito cada tick
  ("ventana abierta a 2.3 m y tiene turno: lanza MeleeAttack", "quiere lanzar X pero no tiene turno
  del director; orbita en su ring de 4.5 m").
- `ai_decision_changed(old_state, new_state, reason)`: se emite solo cuando `ai_state` cambia de verdad.
- `ai_active_task` (`String`): la hoja del arbol que produjo la decision del tick (`engage_target`,
  `chase_target`, `evade_window`...).

Todo cambio de estado pasa por `GroundedEnemy._change_state(state, reason)`; un porque sin cambio de
estado (encarar al ver, esperar quieto sin EVADE) va por `_explain`. Es solo lectura: nadie decide con
estos campos. Los consume la escena de prueba de IA (`world/levels/arena_ia/`, F10).

## Leer al Player

El enemigo decide mirando que **hace** el Player, no solo donde esta. Cada enemigo tiene su propia
lectura (`PlayerRead`, `enemies/ai/player_read.gd`), escrita en el blackboard: `player_gesture_running`,
`player_recovering` y `player_attack_rate`. *(2026-10-23)*

- **Castigar la recuperacion** (`punish_recovery`): al cerrarse un gesto del Player (arma activa,
  `WeaponBase.is_gesture_running` pasa a false) se abre una ventana de `punish_window` (0.4 s). Si en
  ella el enemigo lo ve y esta en engage, corta su pausa entre combos y ataca ya. Igual necesita banda,
  cooldown y turno del director: castiga el que puede, no todos a la vez.
- **Adaptarse a su ritmo** (`adapt_to_player_pace`): cuenta los ataques del Player que vio (telegraph
  con el Player percibido) en los ultimos `pace_window` (3 s). La pausa entre combos se multiplica por
  una escala lineal: `pace_initiative_scale` (0.4) si no ataca, `pace_patient_scale` (1.6) desde
  `pace_spam_rate` (1.5 ataques/s). La escala se aplica en vivo, sobre la pausa ya sorteada
  (`blackboard.combat_pace_scale`). Contra un spammer espera mas y castiga; contra uno pasivo toma la
  iniciativa.
- **No meterse en un combo ajeno** (`wait_out_combos`, pedido de Tutupa *2026-10-24*): mientras su
  target sigue en su gesto (`player_gesture_running` / `foe_gesture_running`; un combo de 4 golpes
  del que esquivo el primero), no entra a pegarle ni lo persigue adentro de `evade_range`. Si tiene
  proyectil y su pausa termino, se lo tira; si no, espera afuera de `evade_range`, de cara.
- **Castigo comprometido** (`punish_commit_time`, 1 s): al ver la apertura la sostiene contra ese
  target aunque `punish_window` se cierre, para alcanzar a entrar desde afuera. Se corta si el target
  arranca otro gesto o al lanzar su ataque.
- Knobs por escena en `GroundedEnemy` > "Leer al Player" (excepcion de enemigos). Primer pase, **sin
  tunear jugando**.

### Entre enemigos

Cuando pelean entre ellos (ecosistema, agresivos contra otros) se leen igual que al Player, con otra
instancia de `PlayerRead` sobre el enemigo que tienen de target (`blackboard.foe_*`). Se rehace al
cambiar de target. Pedido de Tutupa; *(2026-10-24)*

- No hay señal de telegraph enemigo: cada tick se muestrea `GroundedEnemy.is_attacking()` del target.
  **El arranque del ataque es su telegraph**: pasa por los mismos gates que el del Player (rango,
  trayectoria con `forward()` del atacante, que lo vea) y agenda el esquive o la guardia.
- El final del ataque abre la ventana de castigo; cada arranque visto cuenta para su ritmo (pausa entre
  combos y chance de DEFEND).
- Contra un enemigo el esquive es siempre por el piso: el esquive saltando persigue al Player.
- La locura de su ficha le quita esquive y le da armadura: ver [[Ecosistema Vivo]] > "Locura en combate".

## Telegraph del ataque del player

`PlayerCombat.attack_telegraphed(origin, direction)` se emite al arrancar un ataque (en el press). **Emisor implementado** (2026-07-08); no agrega delay al ataque (los swings son procedurales, la hoja tarda en barrer). **Receptor implementado** (2026-07-13): `GroundedEnemy._on_player_attack_telegraphed` corre los gates de EVADE, escribe `combat.incoming_attack_until` y agenda el esquive — ver [[Comportamientos]]. El estado DEFEND que reusa esa condicion sigue pendiente. Ver `enemies/ai_spec/leaf_tasks.yaml` (condicion `IncomingAttack`).

## Estados

El enum `AIState` de `GroundedEnemy` es un catalogo comun a todos los enemigos. Cada enemigo activa o desactiva estados con `allowed_state_flags`; si un estado no esta permitido, se cae al fallback mas cercano (`_fallback_state`). La intencion de cada estado cambia segun [[Hostilidad]].

Catalogo completo, que hace cada uno en general y cuales tienen logica real implementada: [[Comportamientos]]. *(2026-07-08)*

> [!warning]
> `CALL_HELP` es solo enum/flag hoy (`DEFEND` ya bloquea, ver [[Comportamientos#DEFEND]]) — ninguna hoja del arbol los produce ni los maneja. `ATTACK_GROUP` tampoco es un estado: la coordinacion de grupo la resuelve el [[#Director de ataques]], no el arbol. Ver detalle en [[Comportamientos]].

## Director de ataques

`AttackDirector` (autoload, `autoload/attack_director.gd`) reparte **tokens de ataque**: cuantos enemigos pueden pegarle a la vez a un mismo target. Antes cada enemigo atacaba cuando su propia cadencia lo dejaba, y con varios cerca salian rafagas aleatorias. *(2026-10-12)*

- **Pedir**: `GroundedEnemy._process_engage` pide token antes de comprometerse — tanto para lanzar el ataque como para **entrar a buscarlo** (si el acercamiento no pidiera, todos entrarian juntos y se apilarian en el alcance). Sin token cae al orbitado de siempre y vuelve a pedir el proximo tick.
- **Soltar**: al cerrar el ataque (`_update_attack_cadence`, transicion atacando→no), al stunearse, al morir o al salir del arbol. Un token de acercamiento que no se convierte en ataque en `approach_timeout` se suelta solo.
- **Pools** por target y por familia (melee / ranged): un tirador no le roba el turno a un espadachin, y una pelea entre enemigos no afecta la del jugador.
- **Fila por antiguedad**: entra el que mas tiempo lleva esperando. Sin eso ganaria siempre el primero del arbol de escena, porque todos piden en el mismo frame.
- **Respiro tras golpe**: despues de que el target recibe dano no se conceden tokens nuevos por `quiet_after_target_hit` — evita que el siguiente enemigo remate en cadena al jugador recien golpeado. Los ataques ya lanzados siguen.
- **Espera visible**: el que espera turno orbita con el ring abierto (`waiting_ring_scale`), y `_engage_radius` lo acompana para no salir del engage y volver persiguiendo.
- Knobs en `data/attack_director_tuning.tres` (`AttackDirectorTuning`): `enabled` (apagado = comportamiento previo, para comparar jugando), `melee_tokens` (2), `ranged_tokens` (1), `ranged_gap` (0.8 s), `quiet_after_target_hit` (0.6 s), `approach_timeout` (1.5 s), `waiting_ring_scale` (1.3). Primer pase, **pendiente de tunear jugando**.
- Por enemigo: `GroundedEnemy.uses_attack_director` (default true). Apagado = lobo solitario, ataca por su cuenta.
- Contratos: `tests/test_attack_director.gd`.

## Fuera del mundo del jugador

Un enemigo que no comparte mundo con el jugador **no se congela**: sigue simulando. Cae por
gravedad, corre su arbol y sigue en lo suyo — el agresivo vaga, el reactivo monta guardia, el
volador patrulla. Es lo que se ve moverse detras de la cascara y el humo (ver [[Afiliacion de Mundo]]).

Lo que si se apaga es el **combate**: fuera de mundo `_acquire_target` devuelve `null`, asi que no
persigue ni ataca al jugador. No es una regla suelta, es la unica coherente: inactivo, su hurtbox
deja de ser monitorable y su `collision_layer` queda en 0, o sea que ni el conecta un golpe ni se
lo conectan. Perseguir a un intocable seria teatro. *(2026-07-13)*

> [!warning] Los enemigos tampoco pelean ENTRE ellos en el otro mundo
> Por lo mismo: todos los `Hitbox` comparten mascara, asi que dos enemigos fuera de mundo se
> perseguirian sin poder danarse. Que el ecosistema siga vivo del otro lado (ver [[Ecosistema Vivo]])
> pide separar las capas de hurtbox por mundo — no esta hecho.

## Percepcion y memoria

Ningun enemigo es omnisciente (los agresivos y ultra agresivos ya no detectan por magia). Toda deteccion pasa por `Perception`: rango de vision + angulo de vision + raycast contra el mundo. Guarda la ultima posicion conocida; la persecucion se corta cuando pierde linea de vision y se agota la memoria. *(2026-07-07)*

Memoria por hostilidad (default): pasivo `10s`, reactivo `20s`, agresivo `40s`, ultra agresivo `60s`.

## FLEE / HIDE

- `FLEE` se evalua **una sola vez** al cruzar `current / max_health <= 0.30`; si la tirada falla, no se reintenta para esa bajada de vida.
- Chance por hostilidad: pasivo `0.50`, reactivo `0.25`, agresivo `0.05`, ultra agresivo `0.0`.
- `HIDE` nunca se activa solo: solo puede venir despues de `FLEE`.
- El movimiento de huida vive en `GroundLocomotion.flee_from`.

## Bloques

| Bloque | Responsabilidad |
|---|---|
| `Perception` | Rango, angulo, raycast, ultima posicion conocida y memoria por hostilidad. |
| `GroundLocomotion` | Chase (con parada por distancia), roam, search, huida (`flee_from`), espaciado (`backpedal` + `strafe`), esquive (`evade`), lunge comprometido y `stop`. |
| `MeleeAttack` | Combo cercano + opciones por banda (`EnemyMeleeAttackOption`), windup, lunge y parry. |
| `RangedAttack` | Windup, proyectil y homing. |

## Hostilidad

La intencion por nivel (`PASSIVE`, `REACTIVE`, `AGGRESSIVE`, `ULTRA_AGGRESSIVE`) vive en [[Hostilidad]]: quien inicia combate, que significa SEARCH para cada uno, chances de huida y estados vetados.

## Escena de prueba

Para ver a la IA decidir (etiqueta con estado y porque, log de transiciones, escenarios): [[Escena Prueba IA]] (F10).

`test_scene` es un greybox amplio (piso, muros y plataformas de prueba) con grupos por hostilidad: 4 pasivos en circulo, 2 reactivos mas lejos, 2 agresivos todavia mas lejos y 1 ultra agresivo (con `FLEE`, `HIDE`, `GUARD` y `ATTACK_GROUP` desactivados via `allowed_state_flags`). Todos, incluido el ultra agresivo, heredan afiliacion Dead: `grounded_enemy.tscn` trae `WorldMembership.affiliation = DEAD` por defecto y ninguna instancia en `test_scene` la overridea — ver [[Afiliacion de Mundo]]. *(2026-07-07, corregido 2026-07-09)*

## Pendiente H1

- Tuning por escena de rangos, cooldowns, vision y homing (los valores son de primer pase).
- Tunear jugando las bandas/pesos de ataque y el lunge cargado (implementacion E2, 2026-08-28).
- Tunear jugando el [[#Director de ataques]] (tokens, respiro, ring de espera).
- Decidir que hacer con el valor `ATTACK_GROUP` del enum ahora que lo cubre el director. Borrarlo corre los bits de `allowed_state_flags` en todas las escenas (es un `@export_flags` guardado como entero), asi que no se hace al pasar.
- Implementar (o borrar del enum si se descarta) `CALL_HELP` (coord ligera, H2). Ver [[Comportamientos]].
- Tunear jugando [[Comportamientos#DEFEND]] y la lectura del Player (castigo, ritmo).

## Pendiente diferido

- **Navmesh** (`NavigationAgent3D` / `NavigationRegion3D`): diferido. El enganche esta disenado en `leaf_tasks.yaml#locomotion_contract` para que enchufarlo no toque la decision. Decidir sí/no segun la geometria real de Playa. *(2026-07-08)*

## Relacionado

- [[Enemigos]]
- [[Hostilidad]]
- [[Comportamientos]]
- [[hitos]]

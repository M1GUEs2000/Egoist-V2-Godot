---
title: Escena Prueba Enemigos
aliases:
  - Arena de Combos
tags:
  - egoist
  - enemigo
  - herramienta
  - sistema
status: active
system_status: E2
hito: H1
---

# Escena Prueba Enemigos

Escena de depuracion para ver un ataque enemigo concreto, a una distancia concreta, las veces que
haga falta. Existe porque con la IA normal un especial sale solo si el sorteo lo elige y si el
Player esta en su banda, y eso no se puede repetir igual dos veces.

| Cosa | Valor |
|---|---|
| Escena | `world/levels/arena_combos/arena_combos.tscn` (+ `arena_combos.gd`) |
| Entrar | Correr esa escena directo (excepcion explicita de Tutupa a "el juego se corre entero"), o **F9** desde cualquier escena del juego. F9 adentro vuelve a la main scene. F9 vive en `GameManager._unhandled_key_input`. |
| Enemigos | `enemy_scenes` del nodo raiz: capsula veloz, intermedia, fuerte, esfera y el `grounded_enemy` comun |

## El dummy es el Player

El dummy es el **Player de verdad**, no un muñeco: los ataques fuertes (stun, juggle del lanzador,
push, jalon del agarre) son verbos del Player, y un muñeco propio solo recibiria daño.

- **Sin control**: la arena le apaga `_input`/`_unhandled_input` a todo el arbol del Player (ni
  ataques salvo el de Parry, ni dodge, ni los botones de debug). El **salto** si pasa (`jump`:
  Espacio, A del joypad), para probar ataques que te alcanzan en el aire (dash aereo de la
  [[Capsulas|capsula veloz]]). *(2026-10-22)* La locomocion lee el stick por polling, asi
  que W/S y el stick todavia lo mueven (A/D son de la camara).
- **Vida infinita** (`Health.set_max(100000)`).
- **Zona**: un disco celeste de `zone_radius` (3 m) alrededor de su punto. Si sale de la zona sin un
  ataque en curso (y sin estar stuneado ni en el aire), vuelve a su punto con `return_to_spawn`. Si
  cae 5 m bajo su punto, vuelve siempre.
- **Camara fija**: no hay `CameraRig`; una `Camera3D` de costado ve al Player y hasta 16 m de
  distancia. Aplica igual el pulso de golpe (parry, sweet spot): su FOV y el giro hacia su foco (`GameManager.punch_pulse_look`), y despues vuelve a su orientacion fija. **A/D** la desplazan a izquierda y derecha (`camera_pan_speed`, 10 m/s en tiempo
  real). Mientras la escena vive, A/D se sacan de `move_left`/`move_right` en el InputMap (solo en
  runtime, se devuelven al salir) para que no muevan al Player; el stick sigue mapeado.

## HUD

El panel se pliega con la flecha del titulo (▼ abierto, ▶ cerrado): cerrado deja solo esa linea.

| Control | Que hace |
|---|---|
| Enemigo | Reinstancia el enemigo elegido frente al Player. |
| Ataque | Lista los ataques de **esa instancia**: el combo de cada `MeleeAttack`, cada `EnemyMeleeAttackOption` de su `attack_options` (por nombre de archivo, sin `_option`) cada `RangedAttack` y cada `SlamAttack`. "Todos en orden" los corre uno tras otro. |
| Distancia | Distancia del enemigo al Player (1..16 m), en el eje X. |
| Modo | **Una vez**, **Repetir** (hasta Detener) o **Libre (IA)**: el enemigo con su arbol de LimboAI, sin forzar nada. |
| Dummy | **Quieto**, **Moviendose** (camina de costado ±`walk_extent`, 2 m, con `Input.action_press`) o **Saltando**: salta apenas toca el piso (salto alto: sostiene `jump_hold_time`), cae y vuelve a saltar; stuneado no salta. En Saltando su aire no cuenta para el fin del ataque. *(2026-10-22)* |
| Tiempo | x1 / x0.5 / x0.25 (`Engine.time_scale`). |
| Ver hitboxes | Apagado por defecto. Muestra **todas** las areas de la escena con un mesh translucido de su shape: cada `Hitbox` (golpes del enemigo y armas del Player) en naranja, siempre; encima, su gizmo propio en rojo mientras el golpe esta activo (`set_debug_enabled`); cada `Projectile` en rojo y cada `Hurtbox` en verde. Mientras esta prendido repasa la escena cada 0.2 s para tomar lo que nace en runtime (proyectiles). |
| Esquive | Apagado por defecto. Prendido, el enemigo esquiva **cada** ataque del Player (`GroundedEnemy.evade_reactive`, se aplica a cada instancia que nace); apagado no esquiva nunca. Vale en todos los modos: con la IA apagada (Una vez / Repetir) la arena corre la ventana del esquive (`limbo_evade_window`) cada frame de fisica, igual que hace con el lunge, y despues de cada esquive lo hace **volver caminando a su punto** (el de Distancia) y encarar al Player (`_tick_enemy_return`; nunca durante un ataque forzado ni stuneado). En Libre lo mueve su IA. Sigue sin esquivar si esta atacando, stuneado o no te ve. |
| Tipo de esquive (selector "Esquive") | Que esquive hace el enemigo elegido, recordado **por enemigo** del selector. *Su escena* (sus `evade_leap_*` tal cual; el item muestra cuanto salta), *Normal* (salto corto atras, nunca salta), *Salta: ruta y ataque al azar* (siempre salta, rutas y ataque con los pesos de su escena) y cada combinacion fija del salto (ver [[Capsulas]]): *Salta y ataca* proyectil / dash, *Salta, empujon y ataca* proyectil / dash, *Salta, empujon y cae*. Pisa en la instancia `evade_leap_chance`, los tres pesos de ruta y `evade_leap_projectile_chance`; nunca la escena. Los items cuyo ataque el enemigo no tiene (sin `RangedAttack`, o sin `evade_leap_dash_option`/`MeleeAttack`) salen apagados. |
| Parry | Boton que hace atacar al Player (el tap de X de siempre, encarado al enemigo); tambien vale `attack_x` fuera del HUD (clic izquierdo, X del joypad). Es un golpe de verdad: parrea solo si conecta dentro de la ventana del golpe enemigo, y el timing lo pone quien aprieta. Un parry sale con todo lo del parry real (stun y cian, frenado `parry_hitstop_frames` del arma, pulso con la camara centrada en el choque, VFX, meter) y queda en el log. Solo el melee tiene ventana: proyectiles, slam y el hold del agarre no se parrean. |
| Hitstop del parry | Frames de hitstop del parry (0..60) del **arma activa** (la que usa Parry). Escribe `parry_hitstop_frames` de su `WeaponTuning` cargado: vale para toda la corrida pero no se guarda; el valor fijo vive en el `.tres` del arma. |
| Log | Por ataque: cuantos golpes le entraron al Player y cuanto daño. |

**Reset**: antes de cada ataque el enemigo se **reinstancia** (no arrastra poise, stun, cooldown ni
la reserva degradada) y el Player vuelve a su punto. El ataque termina cuando el arma deja de atacar
y ninguno de los dos esta en el aire ni el Player stuneado ni queda un `Projectile` en vuelo (un
`RangedAttack` deja de atacar al disparar; el tiro y su hold siguen) (tope `attack_timeout`, 8 s); despues
espera `settle_time` (0.8 s reales) para que se vea como quedo todo.

## Como fuerza un ataque sin tocar al enemigo

Nada de esto toca `melee_attack.gd` ni `grounded_enemy.gd`: la arena reconfigura la **instancia**.

- **Sin IA**: tras `add_child`, `_limbo_ready = false` (el arbol se arma en `_ready`; sin esa bandera
  `_tick_limbo` no corre). El resto del `_physics_process` sigue: percepcion, gravedad, stun.
- **Movimiento del ataque**: el lunge de las opciones lo avanza el arbol en `ATTACK_MELEE`
  (`GroundedEnemy.limbo_keep_attack_state`, que tambien encara entre golpes). Con el arbol apagado,
  la escena llama ese mismo metodo cada frame de fisica mientras dura el ataque.
- **Combo**: `attack_options` vacio y rango del combo abierto (`0..9999`).
- **Una opcion**: una **copia** de esa opcion (el `.tres` no se toca) con banda `0..9999` como unica
  opcion, y el peso del combo base en 0.
- **Proyectil y slam**: `min_attack_range` 0 y `attack_range` abierto.
- Despues llama `try_attack(player)` igual que la IA (`GroundedEnemy._start_attack_node`), sin el
  windup del primer ataque reactivo.

> [!warning] Lo que la arena NO prueba
> La eleccion por distancia, los pesos, la cadencia ni el token de ataque (`AttackDirector`): para
> eso esta el modo Libre.

## Relacionado

- [[Capsulas]]
- [[Esfera]]
- [[Ataques Enemigos]]
- [[IA]]

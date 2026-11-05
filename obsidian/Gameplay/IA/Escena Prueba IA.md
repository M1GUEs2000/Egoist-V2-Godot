---
title: Escena Prueba IA
aliases:
  - Arena de IA
tags:
  - egoist
  - ia
  - herramienta
  - sistema
status: active
system_status: E2
hito: H1
---

# Escena Prueba IA

Escena para ver a la [[IA]] de los enemigos **decidir**, jugando. Complementa a la
[[Escena Prueba Enemigos]] (F9), que fuerza un ataque concreto con el Player sin control: aca no se
fuerza nada, el Player se juega con su control y su camara de siempre y los enemigos corren su arbol
de LimboAI tal cual. *(2026-10-23)*

| Cosa | Valor |
|---|---|
| Escena | `world/levels/arena_ia/arena_ia.tscn` (+ `arena_ia.gd`, `ai_debug_label.gd`, `level_number_label.gd`, `ecosystem_seed.gd`) |
| Entrar | **F10** desde cualquier escena del juego; F10 adentro vuelve a la main scene. Vive en `GameManager._unhandled_key_input` (`DEBUG_SCENE_KEYS`, junto con F9). |
| Enemigos | `enemy_scenes` del nodo raiz: capsula veloz, intermedia, fuerte y esfera (el `grounded_enemy` viejo ya no esta) |
| Geometria | **Solo el piso**, de 1000 x 1200 m (10 veces el de antes por lado). Se saco la cobertura (pared del fondo, pilares, pared lateral y cobertura baja) *(Tutupa, 2026-10-28)*: ya no hay nada que corte la linea de vision de `Perception`. |

## HUD

Panel plegable arriba a la izquierda. Los controles no toman foco: teclado y joypad siguen siendo
del Player.

| Control | Que hace |
|---|---|
| Escenario | Reinicia con el escenario elegido (ver abajo). |
| Enemigo | Tipo de enemigo de los escenarios de un tipo (todos menos Mixto). |
| Hostilidad | *Su escena* o pisa la `hostility` de cada instancia (pasivo, reactivo, agresivo, ultra). Se pisa antes de entrar al arbol, asi `_base_hostility` la toma. |
| Tiempo | x1 / x0.5 / x0.25 (`Engine.time_scale`). |
| Etiquetas de IA | Prende/apaga la etiqueta de cada enemigo. |
| Pausa (P) | Congela a los enemigos (cuerpo, IA, ataques, etiquetas) y a `EcosystemPopulation` (fusiones en vivo, lideres) con `process_mode`. El dron, el Player y el HUD siguen: se los recorre quietos. Reiniciar o cambiar de escenario en pausa los deja pausados. Los proyectiles ya disparados no se congelan. |
| Player activo | Prendido por defecto. Apagado, el Player queda congelado, invisible y estacionado bajo el piso (`PLAYER_PARKED_AT`): los enemigos no lo ven ni lo alcanzan y se los mira pelear entre ellos. La camara pasa a un **dron** (`DroneCamera`) que arranca donde estaba la del Player: WASD / stick izquierdo vuela hacia donde mira, E o Espacio sube, Q o Ctrl baja (gatillos en el joypad), Shift rapido, boton derecho + mouse o stick derecho mira, la rueda cambia la velocidad. Vuela en tiempo real (la camara lenta no lo frena). Knobs `drone_*` en el nodo raiz. Al prenderlo, el Player vuelve a su punto con su CameraRig. |
| Player inmortal | Prendido por defecto (`Health.set_max(100000)`); apagado vuelve a su vida real. |
| Reiniciar escenario | Boton o **Retroceso**: reinstancia los enemigos y devuelve al Player a su punto. |
| Log | Ultimos cambios de estado de cada enemigo, con el tiempo de juego: `veloz#1: CHASE → ATTACK_MELEE (por que)`. |

## Escenarios

| Escenario | Que se ve |
|---|---|
| Duelo | Un enemigo a `duel_distance` (8 m), mirandote. |
| Grupo | `group_size` (4) del mismo tipo en arco a `group_radius` (9 m): turnos del [[IA#Director de ataques|AttackDirector]], ring de espera. |
| Mixto | Uno de cada tipo en arco: melee y tiradores mezclados (pools separados del director). |
| Escondido | Un enemigo a 18 m, de espaldas (donde estaba la pared del fondo): no te ve hasta que entras en su cono. Despues, alejarte para ver memoria y SEARCH. Sin cobertura ya no se le puede cortar la vision tapandote. |
| Huida | Un enemigo con la vida justo arriba del 30 %: el proximo golpe cruza el umbral y tira el dado de FLEE (chance segun hostilidad). |
| Patrulla | `group_size` enemigos a `patrol_radius` (22 m) en circulo, sin verte: IDLE/ROAM hasta que te acercas. |
| Defensa | Duelo con `evade_reactive` apagado en la instancia: atacarlo de frente lo hace bloquear (DEFEND, `GUARDIA` en la etiqueta). |

## Ecosistema

Escenarios `Eco:` para probar la fusion por niveles, la cordura, la jerarquia y las zonas
(reglas en [[Ecosistema Vivo]]; ideas fuente: "Fusion por niveles…" en [[ideas]]). Las reglas son
de `EcosystemPopulation` y la ficha `Creature` (`enemies/ecology/`); la escena solo siembra, mata,
avanza el ciclo y muestra. *(2026-10-23)*

- **El nivel es un numero grande** sobre cada enemigo (`LevelNumberLabel`), blanco cuerdo, rojo
  loco. El nivel no cambia el cuerpo. El cuerpo es la **capsula** (o la esfera) elegida en
  "Enemigo" al sembrar (`Creature.scene`): la ficha lo recuerda al revivir, y el fusionado hereda el
  del primero. En la simulacion libre cambiar "Enemigo" no reinicia, asi se siembran tipos
  mezclados. Sin `scene`, la poblacion usa `default_scene` (capsula veloz). *(2026-10-24: antes era
  el `grounded_enemy` viejo, que salio de la escena.)*
- **Zonas**: dieciocho `EcosystemZone`: A y B de 36 x 36 m al fondo, C de 48 x 24 m detras del
  Player, y D-R de 36 x 36 m alrededor (D/E a los costados de A/B, F/G a los de C, H/I detras de A/B, J-R
  mas afuera), agregadas para correr peleas a la vez (*2026-11-04*). Con las 18 llenas el juego cae a 9-20
  FPS: las pruebas usan 10 (`run_flow(peleas, ruta, 10)`). Cada una con su letra flotando y **dos bordes** en el piso: el verdadero (opaco, el contorno de
  la caja: no se cruza) y, adentro, el de aviso (traslucido y mas bajo: "cerca del limite,
  volver"). El de aviso esta a `zone_return_margin` de `EcologyTuning` si existe, si no a
  `eco_warning_margin` (4 m) del nodo raiz. Los 1-3 no salen de la suya: si pisan la franja de
  aviso sueltan target o roam, se dan vuelta y caminan hacia el otro lado de la zona sin soltar la
  vuelta hasta llegar (la etiqueta muestra `return_to_zone`); no persiguen a un target que esta
  afuera de su limite de aviso, y su roam queda adentro de el. La simulacion libre siembra adentro
  del borde de aviso. Regla en [[Ecosistema Vivo]]. *(2026-10-24)*
- **Un ciclo = una muerte del Player.** Con "Player inmortal" no hay ciclos solos: se avanzan con
  el boton.

| Escenario | Que se prueba |
|---|---|
| Eco: N1 loco vs N1 cuerdo | En la zona A, a 6 m: el loco caza al cuerdo hasta matarlo (y el ciclo siguiente vuelven fusionados en un 2). El Player arranca 12 m afuera para no distraer al loco. |
| Eco: N1 loco vs N2 cuerdo | Igual, pero el cuerdo es nivel 2: el N1 no lo ataca nunca (`Creature.can_attack`). |
| Eco: pegados al borde | Locos de nivel 1, 2 y 3 a 1 m del borde de la zona C, el Player 7 m afuera: lo ven y lo quieren perseguir, no cruzan. |
| Eco: simulacion libre | Vacio: se siembra desde el HUD. |

| Control (solo en `Eco:`) | Que hace |
|---|---|
| Ciclo N | Ciclo actual (`cycle_started`). |
| Nuevo ciclo (muere el Player) | `start_cycle()`: los muertos pierden cordura y vuelven; los que tocan, fusionados. Los vivos recuperan el 80 % de la vida perdida (`cycle_heal_fraction`). |
| Zona | Zona sobre la que actuan los botones de abajo. |
| Matar uno al azar / Matar todos | `Health.kill()` a los vivos de la zona, como si los mataran (cuenta para la fusion). |
| N1..N5, % locos, Sembrar en la zona | Siembra esa cantidad por nivel en puntos al azar de la zona; cada uno loco (cordura 0) con esa chance, si no cordura 50-100 %. Personalidad al azar. Los numeros se cambian con las flechas o la rueda (no toman foco: no se escriben, WASD sigue siendo del Player). |
| Tipo | Que se siembra (pisa a "Enemigo"): `veloz`, `intermedia`, `fuerte` puras, `intermedia+fuerte`, `veloz+intermedia` (cuerpo por moneda), `veloz+fuerte` (cuerpo veloz con lo de la fuerte) y `fuerte+veloz` (cuerpo fuerte con lo de la veloz). Nace con la fila de su pareja de [[Sinergia de Combinacion]] una vez por cada nivel arriba del 1, como si viniera de esas fusiones: veloz N2 = una vez veloz+veloz, N3 = dos veces; N1 sin mejoras. `veloz+fuerte` y `fuerte+veloz` nacen ademas con su linaje fijo. Las opciones salen de las capsulas de `enemy_scenes` y de `fusion_synergies`. *(2026-10-28)* |
| Resumen por zona | Cuantos hay de cada nivel (vivos y muertos), locos, muertos, valor (1/2/4/8/16) y techo. |

El log suma las muertes (con su cuenta), las fusiones (`N1#3 + N1#4 → N2#7`) y los cambios de
cordura. Reiniciar llama `EcosystemPopulation.reset()` y libera los cuerpos.

## Etiqueta sobre cada enemigo

`AIDebugLabel` (Label3D, siempre encima de todo) solo **lee** al enemigo, nunca decide nada:

1. Nombre corto y hostilidad. En el ecosistema, debajo: `N2 · cordura 60% (o LOCO) · muertes 1 ·
   S/E/V` (simpatia, energia, valentia) `· locura NN%` (`Creature.madness()`: da armadura y quita
   esquive) `· lider: nombre` (`enemy.creature`, `enemy.ai_leader`).
2. `AIState`, coloreado por familia (gris reposo, naranja persecucion, amarillo busqueda, rojo
   ataque, cian esquive, cian apagado `SPACING`, violeta huida), y la hoja del arbol que corrio (`ai_active_task`).
3. Percepcion: `ve` / `recuerda` / `sin target`, alerta, busca, `objetivo X` si su target es otro
   enemigo, y el intent de navegacion del blackboard.
4. Lectura del Player (blackboard): `lo ve atacar` (`player_gesture_running`), `CASTIGO` si la
   ventana de recuperacion del Player esta abierta (`player_recovering`), ataques por segundo que
   le vio (`player_attack_rate`) y su ritmo (`combat_pace_scale`: < 1 toma la iniciativa, > 1
   paciente) y cuanto le falta para poder atacar (`combat_next_attack_in`: `ataca en N s` o
   `listo`). Si su objetivo es otro enemigo, la misma linea lee a ese enemigo
   (`foe_gesture_running`, `foe_recovering`, `foe_attack_rate`); ritmo y espera siguen siendo los
   suyos. Sin esos campos, la linea no aparece.
5. Token del director (`token` / `espera turno`), `GUARDIA` (`is_defending()`), stun y vida.
6. El porque de la decision (`ai_reason`).

> [!note] Contrato con la IA
> `ai_reason`, `ai_active_task` y la señal `ai_decision_changed(old_state, new_state, reason)` los
> expone el enemigo (los define el trabajo de [[IA]]); la escena los lee por duck typing. Sin ellos
> la etiqueta no muestra el porque ni la hoja, y el log detecta los cambios comparando `ai_state`
> cada frame de fisica.

## Relacionado

- [[Pruebas de Pelea del Ecosistema]] (resultados medidos de duelos loco vs cuerdo, `tools/eco_combat_probe.gd`)
- [[IA]]
- [[Comportamientos]]
- [[Escena Prueba Enemigos]]
- [[Hostilidad]]

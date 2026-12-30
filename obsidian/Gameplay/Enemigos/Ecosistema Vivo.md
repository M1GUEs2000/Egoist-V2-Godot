---
title: Ecosistema Vivo
tags:
  - egoist
  - enemigo
  - ia
  - sistema
status: active
system_status: E2
hito: H2
---

# Ecosistema Vivo

Inspiracion: enemigos con agenda propia, no solo oleadas para el jugador. El jugador es una criatura
mas ([[ideas]] > "Fusion por niveles, cordura por muerte y jerarquia").

## Ecosistema de niveles (implementado, E2)

Codigo en `enemies/ecology/`, tuning en `data/ecology_tuning.tres` (`EcologyTuning`). Se prueba en
la [[Escena Prueba IA]], escenario "Ecosistema". *(2026-10-23)*

| Pieza | Que es |
|---|---|
| `Creature` (Resource) | La ficha que **sobrevive a la muerte**: nivel 1-5, cordura 0-1, simpatia/energia/valentia, muertes, vida propia, mutaciones, zona, punto de reaparicion. El cuerpo se libera al morir; la ficha no. |
| `EcosystemZone` (Area3D) | Zona aislada: el BoxShape3D hijo es su limite. |
| `EcosystemPopulation` (Node, uno por escena) | Las reglas: ciclo, cordura, fusion, jerarquia, valor y techo de zona. |
| `EnemyBase.creature` | La ficha del cuerpo. Null = enemigo de siempre (tabla de [[Hostilidad]]). |

### Decisiones de Tutupa (2026-10-23)

- **Un ciclo es una muerte del Player** (`Player.health.died` → `start_cycle`).
- **Cordura solo en niveles 1-3**: cada muerte del individuo le cuesta cordura y lo vuelve mas hostil. Del **4 para arriba no hay cordura**: estan todos locos. La cordura inicial tambien se pone a mano.
- **Hostilidad hacia el Player** (`Creature.hostility`): nivel 1-3 por cordura (alta `PASSIVE`, media `REACTIVE`, baja `AGGRESSIVE`, 0 `ULTRA`); nivel 4 `AGGRESSIVE` (manada); nivel 5 `ULTRA` (solitario).
- **Quien ataca a quien** (`Creature.can_attack`, manda sobre la tabla de alianzas entre criaturas): nadie ataca a uno de nivel mas alto, **salvo que ese lo haya atacado** (*2026-10-24*: el que recibe un golpe de un 4 le puede pegar de vuelta; `Creature.grudges`, se anota en `GroundedEnemy.on_hurtbox_hit` y se vacia al volver a nacer); del 4 para arriba atacan todo lo de abajo; del 1 al 3 solo a su nivel; entre iguales solo loco contra cuerdo (el loco caza, el cuerdo se defiende).
- **Fusion 4+4 tambien**: dos nivel 4 que se cruzan forman un 5.
- **El cuerpo no cambia con el nivel**: el nivel se lee como un numero encima del enemigo.
- **Loco que mata a un cuerdo de su nivel**: se fusionan cuando el loco revive (el ciclo siguiente). El fusionado ya no sigue loco: nace con el 50 % como todos (ver abajo, *2026-10-28*).
- **Un nivel 4 puede matar a todos los de su zona** (*2026-10-24*): es el ecosistema. Nada de cansancio, limite de presas por ciclo ni turba extra para frenarlo.

### Decisiones de Tutupa (2026-12-29, sin implementar)

- **El ciclo tambien avanza con la historia**: llegar a ciertas partes cuenta como un ciclo aunque el
  Player no muera. Asi el que juega bien tambien ve cambiar el ecosistema.
- **Matar da puntos para mejorar las armas; dejar inconsciente no da nada.** Matar los enloquece.
  La idea de "rematar o dejar inconsciente" ([[ideas]]) va encaminada a entrar.
- **Los individuos tienen que ser reconocibles**, para notar a quien ya mataste. Falta definir como.

### Las tres puertas de la fusion

1. Dos del mismo nivel murieron a menos de `fusion_radius` (4 m): vuelven fusionados el ciclo siguiente, en el punto medio.
2. Un loco mato a un cuerdo de su nivel: el ciclo siguiente se fusionan si el loco sigue loco.
3. Dos totalmente locos del mismo nivel (1-4) se cruzan vivos: se fusionan ahi mismo, sin morir.

El fusionado es nivel +1 con la **vida sumada** y las mutaciones de los dos. Su cuerpo y lo que gana
(vida, velocidad, armadura, dano) segun las capsulas que se juntan: [[Sinergia de Combinacion]].

- **Cordura del fusionado** (decision de Tutupa, *2026-10-28*): un 2 o un 3 recien fusionado nace con
  el **50 %** (`fusion_sanity` en `data/ecology_tuning.tres`), sean como sean los padres: dos locos
  no dan un loco. Con 50 % su hostilidad hacia el Player es `REACTIVE`, y ya no entra a la fusion en
  vivo (puerta 3) hasta volver a enloquecer muriendo. Del 4 para arriba sigue en 0. Antes heredaba la
  peor de los padres (propuesta de Claude).
- **Vida por nivel** (decision de Tutupa, *2026-11-05*): las tres capsulas tienen la vida de su nivel
  ([[Capsulas]] > "Valores por nivel"), **no la suma** de los padres. Solo los cuerpos sin fila en
  `capsule_levels` (la esfera) siguen sumando.

### Ciclo (`start_cycle`)

Cada muerto suma una muerte y pierde `sanity_loss_per_death` (0.25) de cordura, multiplicado por
`1 + nervios * nerves_loss_weight - valentia * courage_protection` (la valentia protege, los nervios
aceleran). Despues se resuelven las puertas 2 y 1, y todos los muertos y fusionados reaparecen (el
muerto en su spawn, el fusionado en el punto medio) con la hostilidad recalculada y la vida llena.
Los vivos se quedan donde estan y recuperan `cycle_heal_fraction` (0.8) de la vida que les falta:
vida += (maxima − vida) × 0.8 (pedido de Tutupa, *2026-10-24*).

### Zonas, valor y techo

- Un nivel 1-3 **no sale nunca** de su zona: si la locomocion lo saca, `GroundedEnemy._keep_inside_zone` lo devuelve al borde (`zone_margin`). Los de 4+ cruzan.
- Dos limites por zona (pedido de Tutupa, *2026-10-24*): el **borde verdadero** (el de arriba, no se cruza) y, `zone_return_margin` (4 m) mas adentro, el **limite de aviso**. Si un nivel 1-3 pisa esa franja deja target y roam, se da vuelta hacia un punto del **otro lado** de la zona (`_far_side_point`, entre `ZONE_RETURN_FAR_MIN` y `ZONE_RETURN_FAR_MAX`) y no suelta la vuelta hasta llegar (`ZONE_RETURN_ARRIVE`, 1 m) o hasta `ZONE_RETURN_TIMEOUT` (8 s). Antes volvia solo hasta `ZONE_RETURN_DEPTH` (1.5 m) adentro del limite y se quedaba yendo y viniendo contra el; lo rehizo egoist-v-2-e2 a pedido de Tutupa (*2026-10-24*). Ademas un 1-3 **no persigue** a un target que esta afuera de su limite de aviso, y su casa de roam se clampea adentro del limite (helper `_zoned`). Es la hoja `limbo_return_to_zone`, despues del ataque, la huida, el esquive y la guardia: no corta un gesto. La arena dibuja el segundo borde traslucido.
- Valor de la zona: 1, 2, 4, 8, 16 por nivel, vivos y muertos (`zone_value`). Se conserva con la fusion, asi que fija el techo (`zone_ceiling`: el N con 2^(N-1) <= valor).

### Jerarquia

Cada `leader_interval` (0.5 s) se elige lider por zona: el de mas nivel, entre iguales el de mas
dominancia. El nivel 5 anda solo y no lidera.

**Manada** (pedido de Tutupa, *2026-10-24*): sin target, los demas (niveles 1-4) van con el lider en
vez de vagar cada uno por su lado. Cada seguidor tiene un lugar fijo (`pack_slot`, en orden de
llegada) en espiral alrededor del lider: el anillo k a `pack_spacing` (2 m) × raiz(k). Pasea hasta su
lugar; si quedo a mas de `pack_catchup_distance` (6 m), corre. El lider pasea como siempre y la manada
lo sigue. Intent `FOLLOW`, que llega frenando. Los lugares caen adentro del limite de aviso de la zona.
Al ver un target, cada uno pelea por su cuenta.

**El lider mira la pelea** (pedido de Tutupa, *2026-10-24*): si algun seguidor de su zona esta
peleando (`is_fighting`: tiene target a la vista), el lider no se mete ni se busca target. Se queda a
`leader_watch_distance` (7 m) del centro de los que pelean, retrocede de cara si esta mas cerca y si
no, mira quieto (estado `GUARD`). La manada que no pelea lo sigue, asi que tambien mira. Solo pelea si
lo atacan a el (`_forced_target`). Lo arma `EcosystemPopulation._assign_watched_fights` cada
`leader_interval`.

**Turno por jerarquia** (pedido de Tutupa, *2026-10-28*): si en la zona estan peleando los de mas
nivel, los de menos nivel **no pelean**: sueltan su target (sin buscarlo) y miran el centro de esas
peleas desde `leader_watch_distance`, igual que el lider (estado `GUARD`, la etiqueta dice
"jerarquia: ... espera su turno"). Cuando la pelea de arriba termina, le toca al nivel siguiente.
Ej.: con 5 N1, 5 N2 y 2 N3 en la zona, si los N3 se pegan, los N1 y N2 miran; si no, pelean los N2
y miran los N1.

- Cuenta **cualquier pelea**, contra otro enemigo **o contra el Player** (decision de Tutupa).
- "Pelear" es `is_fighting()`: tener un target a la vista.
- Entre iguales no hay espera: dos peleas del mismo nivel corren a la vez.
- Al que mira, si lo atacan, se defiende (`_forced_target` manda).
- La pelea de un 4+ cuenta para su zona y para la zona que pisa (los 4+ cruzan).
- La **turba** queda afuera de la regla: sus locos van contra el grande aunque sea de mas nivel, y
  esa pelea (de los dos lados) no hace mirar a nadie. Los que huyen de la turba tampoco miran.
  *(Lectura de Claude, sin confirmar.)*

**Turba contra el grande** (pedido de Tutupa, *2026-10-24*): si en la zona de un nivel 1 hay un 4 o
un 5, los **locos** de nivel 1 dejan de pelearse entre ellos y van todos contra el; los locos de
nivel 2 y 3 hacen lo mismo, pero **solo contra un 5** (con un 4 siguen como siempre). Si muere el
**mas valiente** de la turba (`courage` mas alto), los demas de ese nivel **huyen** del grande hasta
`mob_flee_distance` (12 m) y desde ahi lo vigilan de cara, sin pelear con nadie; la huida dura
hasta que el grande se vaya de la zona, muera o empiece otro ciclo.

- `EcosystemPopulation._assign_mobs` cada `leader_interval`, por "zona|nivel". El grande cuenta si su cuerpo pisa la zona (los 4+ cruzan zonas). Pone `Creature.mob_target_id`/`mob_flee_id` y `GroundedEnemy.mob_target`/`mob_flee_from`.
- `Creature.can_attack`: el de la turba puede pegarle a su grande y a nadie de su nivel; el que huye no le pega al grande ni aunque le guarde rencor.
- Mientras estan en turba o huyendo, dos locos iguales no se fusionan en vivo (puerta 3): estan ocupados. *(Decision de Claude, sin confirmar.)* La fusion pregunta por el grande en el momento (`_in_mob`), no espera a que `_assign_mobs` arme la turba: si no, dos locos se fusionaban en el medio segundo antes de que arrancara.
- La pelea de la turba no la "mira" el lider (`_assign_watched_fights`): el grande puede ser el lider de la zona. Si lo es, los de la turba (y los que huyen) **no lo siguen** como manada: sin target volvian a su lugar pegado al grande. `_assign_mobs` corre antes que `_assign_leaders` para que el lider ya sepa quien va contra quien.
- **La huida va a un punto de la zona, no en linea recta** (`GroundedEnemy._mob_flee_point`): de 8 rumbos a `mob_flee_distance`, llevados adentro del limite de aviso, el mas lejos del grande, descartando los que pasan por el (salvo acorralado). Se rehace cada 0.5 s. Si igual pisa la franja de aviso, la vuelta a la zona usa ese mismo punto en vez del "otro lado", que podia cruzar por el grande. *(2026-10-24, egoist-v-2-e2)*
- Los cuerdos de nivel 1-3 no entran a la turba (lo pedido fue "locos"). *(Lectura de Claude, sin confirmar.)*

### Locura en combate

Decision de Tutupa: **mas loco, mas armadura pero esquiva menos**. *(2026-10-24)*

- Locura 0-1 (`Creature.madness`): 1 − cordura en niveles 1-3; del 4 para arriba, 1.
- Armadura de daño: el daño entra × `1 − locura × madness_damage_armor` (0.3333: la loca total recibe el 67 %, vida efectiva x1.5, Tutupa *2026-11-05*). Se suma al bloqueo de DEFEND.
- Armadura de stun, **por puntos** (Tutupa, *2026-11-04*; antes contaba golpes enteros): mientras le queden puntos, ningun golpe lo stunea. Tiene `locura × madness_armor_points`: veloz **2**, intermedia **3**, fuerte **4** (`GroundedEnemy`, en la escena de cada capsula). Cada golpe le quita los puntos de quien pega (`armor_hit_points`): veloz **0.75**, intermedia **1**, fuerte **1.25**; Player X **0.75**, Y **1.25**. El golpe que la deja en 0 tambien aguanta: una fuerte loca aguanta 6 golpes de veloz o 4 de fuerte, y el siguiente la stunea (comprobado en vivo, ver [[Pruebas de Pelea del Ecosistema]]). Se recarga entera tras `madness_armor_reset` sin que le peguen: **4 / 5 / 7 s**. El melee de las capsulas mete 100 de poise, asi que sin armadura cada golpe stunea.
  - **Se suma a la de nacimiento** ([[Capsulas]] > "Armadura de nacimiento"): primero gasta la de nacimiento y despues la de locura.
  - **Golpes especiales** (*2026-10-28*, Tutupa: "van a haber golpes especificos por enemigo que rompan esa armadura"): un stun con `StunSettings.breaks_madness_armor` stunea aunque le queden puntos, y todo su combo cobra **una sola vez** (el resto entra ya stuneado): no la rompe entera. Hoy: el golpe que eleva del dash lanzador de la veloz (`capsula_veloz_dash_launcher_sequence.tres`, paso 1) y el uppercut de la fuerte (`capsula_fuerte_uppercut_sequence.tres`).
  - *Propuesta de Claude, sin confirmar por Tutupa:* un stun ya no rellena la armadura de locura (antes si): solo vuelve por tiempo, y cualquier golpe atrasa la recarga, tambien los que entran ya stuneado. Es un cambio de balance.
  - *Propuesta de Claude, sin confirmar por Tutupa:* el 50 % de dano de la locura no depende de los puntos: sigue entero con la armadura de locura en 0. Lo que se rompe es la armadura de stun.
- **El loco gana el 1v1, y está bien** (Tutupa, *2026-11-04*): "los cuerdos tienen la ventaja en números
  mientras que los locos en fuerza". Medido en [[Pruebas de Pelea del Ecosistema]]: 90 de 91 duelos con la
  armadura por puntos. El 2v1 queda parejo para la veloz y la intermedia; desde 3v1 solo la fuerte gana alguna.
- Esquive: ante un golpe que vio venir esquiva con una chance que va de `evade_chance` (cuerda) a la de su nivel con locura total ([[Capsulas]] > "Valores por nivel"). Si no esquiva se come el golpe con su armadura: no bloquea en su lugar.
- **Velocidad de ataque**: el loco ataca **25 %** mas rapido, las tres capsulas (`madness_attack_speed_bonus`, Tutupa *2026-11-04*): `1 + locura × 0.25`, multiplicado sobre la de su nivel (N1 loco: 0.625 en vez de 0.5). Se fija al nacer: la cordura solo cambia entre ciclos, y ahi el cuerpo renace.
- Knobs: el daño y la velocidad en `data/ecology_tuning.tres` > "Locura en combate" (`EcosystemPopulation.spawn` los copia al cuerpo); puntos, recarga y esquive perdido en la escena de cada capsula. La armadura se lee en vivo: si la cordura cambia, la armadura cambia. Sin ficha (enemigos sueltos) no aplica. Valores: propuesta de Claude.
- Entre enemigos se leen el telegraph, la recuperacion y el ritmo como al Player ([[IA]] > "Entre enemigos").
- **Pelea que el jugador no ve: se resuelve con una formula** (pedido de Tutupa, *2026-11-04*: "si el
  jugador no ve la pelea, se delega a la formula o porcentaje que dice quien va a ganar"). La formula y
  sus numeros, ajustados con 1340 peleas medidas con la tabla de [[Capsulas]], estan en
  [[Pruebas de Pelea del Ecosistema#La formula]].
  Todavia no esta en el codigo.

### Velocidad de ataque por nivel

Cada capsula tiene la suya por nivel ([[Capsulas]] > "Valores por nivel", Tutupa *2026-11-05*). Todas parten
de x0.5 en N1, pero el multiplicador es **por capsula**, no absoluto: cada una parte de sus propios tiempos,
asi que una veloz de nivel 1 sigue siendo mas rapida que una fuerte de nivel 1.

- Tabla en `data/ecology_tuning.tres` > `capsule_levels`. `EcosystemPopulation.spawn` pone `EnemyBase.attack_speed` segun capsula y nivel; un cuerpo sin fila usa `level_attack_speed` y sin ficha queda en 1.
- `EnemyBase.charge_time(s)` = s / charge_speed. Divide las cargas: el windup de cada opcion (y el `reactive_opening_attack_windup`), la del tiro y la del slam. Cuerda es igual a `attack_speed`; con locura va hacia `madness_charge`.
- `EnemyBase.attack_time(s)` = s / attack_speed. Divide: la duracion de cada paso del combo, el `hold_after`, el recovery, la ventana de encadene, el cooldown, el lunge (duracion y colgada aerea), el giro visual de la mano, la colgada del tiro (`RangedAttack`), la colgada del slam (`SlamAttack`) y la pausa entre combos.
- El runner lo lee por `AttackGlue.attack_speed()` (1 para el Player: no lo toca).
- No escala las velocidades de los Mover (el empujon, el levantar al target, la subida del tiro): son distancias a una velocidad, no tiempos del gesto.

### Propuestas de Claude, sin confirmar

- Derivados de la personalidad: nervios = energia × (1 − valentia); agresion = energia × (1 − simpatia); dominancia = (valentia + energia) / 2 × (1 − simpatia / 2).
- La personalidad mueve los knobs del cuerpo (`apply_personality`, `personality_strength`): valentia → menos huida y mas guardia; nervios → reacciona antes; agresion → menos pausa entre combos. Un rasgo en 0.5 deja el knob como en la escena.
- Fusionado: personalidad = promedio con una mutacion de un rasgo (`fusion_trait_mutation`).
- Dos nivel 5 se pelean entre si.

### Pendiente

- Daño sumado en la fusion (hoy solo se suma la vida).
- Que es exactamente una mutacion (hoy la lista existe pero nadie la llena).
- Unir con `EcosystemWorld`/`SimulatedEnemy` (la simulacion lejos del jugador, en `world/ecosystem/`) cuando haya que llevarlo a un nivel real.

## Ya existia como base

- `ULTRA_AGGRESSIVE` puede targetear jugador o enemigo, con prefab propio (`ultra_aggressive_enemy.tscn`).
- Enemigos pueden danarse entre si sin regalar meter al jugador.
- Matarse entre ellos puede disparar efectos de muerte, incluido world switch.
- **Histeresis de target**: resuelta con score de utility (proximidad + compromiso). Ver [[Ultra Agresivo]]. *(2026-07-13)*

## Relacionado

- [[Hostilidad]]
- [[Mascaras y Cordura]]
- [[IA]]
- [[Escena Prueba IA]]

---
title: Capsulas
tags:
  - egoist
  - enemigo
  - combate
  - sistema
status: active
system_status: E2
hito: H1
---

# Capsulas

Tres enemigos **sin animaciones ni clips**, del porte del Player (capsula de 1.95 m), que reparten
entre si los ataques de la [[Esfera]]: veloz, intermedio y fuerte. Igual que la esfera, son
**composicion** sobre `GroundedEnemy` (sin subclase, sin rig, sin ragdoll) y pegan con slash cards
y el aro de carga. Ningun `.gd` nuevo: todo es escena + `.tres`.

## Los tres tipos

> [!important] Fuertes y peleles *(Tutupa, 2026-11-09)*
> Las fuertes del juego son la **veloz**, la **fuerte** y las **híbridas**. La **intermedia se queda
> como pelele**: el juego necesita enemigos débiles. A todas les falta más moveset, más armas, más
> individualidad y cosas especiales. Ver [[Vision y Scope]].

La velocidad del **combo normal** (el de cerca, 3 golpes) se mide contra el combo de la esfera
(0.22 s por golpe = 100) y cambia por `step_time` de su secuencia; la de movimiento, contra el
intermedio = 100, en N1. El
movimiento por `chase_speed`/`strafe_speed`/`backpedal_speed` de `GroundLocomotion` (9 / 9 / 8 = 100).

| Tipo | Escena | Ancho (radio) | Combo | Movimiento | Especiales |
|---|---|---|---|---|---|
| Veloz | `enemies/capsulas/capsula_veloz.tscn` | 0.28 (flaca) | 120 % (`capsula_veloz_combo_sequence.tres`, 0.183 s) | 111 % (10 / 10 / 8.9) | Dash rapidisimo → combo aereo del lanzador; sube y dispara |
| Intermedio | `enemies/capsulas/capsula_intermedia.tscn` | 0.4 (= Player) | 80 % (`capsula_intermedia_combo_sequence.tres`, 0.275 s) | 100 % (9 / 9 / 8) | Dash normal (el "ataque fuerte" amarillo de la esfera); proyectil |
| Fuerte | `enemies/capsulas/capsula_fuerte.tscn` | 0.6 (gordo) | 50 % (`capsula_fuerte_combo_sequence.tres`, 0.44 s) | 89 % (8 / 8 / 7.1) | Agarre con hold (desde el piso o saltando), pusher, uppercut y slam |

**Alcance del golpe**: la hoja (`MeleeAttack/Hand/Pivot/BladeHitbox`) mide 1.4 m de largo en el eje
radial (hacia afuera del cuerpo) en la veloz (esfera de radio 0.875 a `hand_radius` 1.0: un 25 % mas larga que la de la esfera, pedido de Tutupa *2026-10-24*). En la intermedia
(x2, 2.8 m) y la fuerte (3.675 m: era x3.5, 4.9 m, y Tutupa la acorto un 25 % *2026-10-28* porque le pegaba a la veloz aunque esquivara) es una capsula de radio 0.7 acostada en ese eje, con el borde
interior en el mismo lugar y estirada hacia afuera. Vale para todos los golpes melee de la capsula:
combo y especiales.

**La slash mide lo mismo que la hoja**: las tres tienen `slash_fits_blade` en su `MeleeAttack`, asi
que cada slash card llega exactamente al borde exterior del hitbox (veloz ~1.9 m, intermedia ~3 m,
fuerte ~4.1 m desde el eje) sin importar la `scale` que traiga el paso en su `.tres`. Si el arco
promete mas alcance que el golpe, uno se lo come creyendo que esquivo.

Color de cuerpo para distinguirlos en greybox: veloz celeste, intermedio amarillo, fuerte rojo.
La IA y la percepcion son las de la esfera.

## Stats base

Valores de Tutupa, *2026-10-28*. Viven como `@export` de la escena de cada capsula (la excepcion
documentada de "enemigos por escena"). Son los de N1 y los que usan las arenas sin ecosistema: en el ecosistema manda
la tabla de "Valores por nivel".

| Stat | Veloz | Intermedia | Fuerte |
|---|---|---|---|
| Vida (`Health.max_health`) | 85 (Tutupa, 2026-11-05; antes 75) | 100 | 125 (Tutupa, 2026-11-05) |
| Poise (`poise_max`) | 3 | 6 | 9 |
| Chance de nacer con armadura (`armor_spawn_chance`) | 33 % | 45 % | 75 % |
| Armadura de nacimiento: puntos (`armor_hits_to_break` + `armor_roll_weights`) | 1 a 2 | 2 a 3 | 4 a 6 |
| Reduccion de dano de esa armadura (`armor_damage_reduction`) | 10 % | 20 % | 30 % |
| Puntos que le quita a una armadura cada golpe suyo (`armor_break_points`) | 0.75 | 1 | 1.5 |
| Dano por golpe (`MeleeAttack.attack_damage`) | 6 (Tutupa, 2026-11-05) | 8 | 14 (Tutupa, 2026-11-06) |
| Dano del proyectil (`projectile_damage`) | 6 | 8 | 14 (el impacto del agarre; los ticks siguen en 2) — el mismo contra otro enemigo (Tutupa, 2026-11-04; antes 1 fijo) |
| Esquive (`evade_chance`) | 75 % (Tutupa, 2026-11-05) | 33 % | 15 % (Tutupa, 2026-11-04) |
| I-frames del esquive (`evade_iframe_fraction`, desde que arranca) | 90 % (Tutupa, 2026-11-05) | 40 % | 25 % (Tutupa, 2026-11-04) |
| Armadura de locura: puntos (`madness_armor_points`, ver [[Ecosistema Vivo]] > "Locura en combate") | 2 | 3 | 4 (Tutupa, 2026-11-04) |
| Recarga de esa armadura (`madness_armor_reset`) | 4 s | 5 s | 7 s |
| Tiro desde el aire (`rise_chance`) | 50 % | no sube | no sube: el agarre sale solo desde el piso (`GrabAttack`); sube unicamente para el slam |

- **El dano por golpe es la base**: los especiales lo multiplican con su `damage_scale` (uppercut
  y pusher x1.5, heavy x2, dash lanzador 1.5 / 0.8 / 0.8 / 1.5). El slam de la fuerte (16) no se
  toco.
- **Armadura de nacimiento** (Tutupa, 2026-11-04; la de `EnemyBase.armored`): se tira el dado al nacer
  y son **puntos**. Mientras queden, ningun golpe lo stunea (salvo los especiales, ver [[Ecosistema Vivo]]
  > "Locura en combate") y recibe menos dano; cada golpe le quita los puntos de quien pega. Rota no vuelve
  y pierde su reduccion. Con 0 puntos nace sin armadura. Si tiene las dos, primero gasta esta, y las
  reducciones se multiplican: una fuerte loca con las dos recibe el 47 % (x0.67 de locura, x0.7 de nacimiento).
  - **Cuando se tira el dado**: al nacer; al revivir en otro ciclo, solo si no esta loca; al fusionarse,
    solo si el Player no esta presente (con el Player presente nace sin armadura).
  - *Propuesta de Claude, sin confirmar por Tutupa:* "Player presente" = el Player esta dentro de la zona
    de la fusion. El dado tambien aplica a los locos sembrados de cero.
  - **Tambien contra el Player**: la armadura bloquea su stun, y no hay ataque del Player con
    `breaks_madness_armor`. Antes la armadura era "resistencia, nunca inmunidad" (el sweet spot del
    [[Mazo]] la quebraba de un golpe); ahora eso no pasa. **Abierto: decidir si algun golpe del Player
    stunea con armadura.** El parry sigue entrando (`resolve_parry` no pasa por los puntos).
- **El esquive** ya no esquiva a mitad de su propio combo: `_any_attacking()` lo corta antes del
  dado, esa regla no se toco. `evade_leap_chance` (el salto de la veloz) es aparte.
- **El tiro de la veloz** sube `rise_height` (5 m) solo cuando gana el dado `rise_chance`; si no,
  carga y dispara desde el piso.

## Rangos de la veloz (al azar)

Pedido de Tutupa *2026-10-24*: el proyectil no queda solo para cuando esta lejisimos; a media
distancia sortea entre proyectil, dash y combo normal.

| Ataque | Banda | Peso |
|---|---|---|
| Combo normal (base de `MeleeAttack`) | 0..2 m | 1 |
| Combo normal con avance (`capsula_veloz_lunge_option.tres`: carga 0.2 s, lunge hasta 7.5 m en 0.2 s, frena a 1.2 m) | 2.5..8 m | 1 |
| Dash → lanzador | 4..12 m | 1 |
| Dash profundo (`capsula_veloz_deep_dash_option.tres`) | 3..10 m | 1 |
| Proyectil (`RiseShotAttack`) | 4..14 m | 1 |

De 4 a 8 m sale cada uno 1/4 de las veces (el MeleeAttack pesa 3, el proyectil 1); de 8 a 10, los
dos dashes o proyectil; de 10 a 12, dash o proyectil; de 12 a 14, solo proyectil. Cada uno igual respeta su cooldown (el proyectil, 3 s).

## Dashes que siguen al blanco (veloz, vs enemigos)

Pedido de Tutupa, *2026-10-28*: los tres dashes de la veloz (lunge, dash profundo y dash lanzador)
pegan mas seguido **contra otros enemigos**. Contra el Player quedan como siempre: la direccion se
fija al terminar la carga, asi se pueden esquivar. Estado **E2**.

- **Sale adelantado**: apunta a donde va a estar el blanco al final del recorrido (su velocidad
  horizontal por `lunge_duration`, `lunge_track_lead` 1.0).
- **Corrige en vuelo**: gira hacia el blanco hasta `lunge_track_turn_rate` (540 °/s). El lunge y el
  lanzador ademas recalculan donde frenar (a `lunge_stop_distance`), con el tope de su
  `lunge_max_distance`. El dash profundo deja de seguirlo cuando ya lo paso y sigue derecho.
- Knobs en cada opcion (`EnemyMeleeAttackOption` > "Seguir al blanco (vs enemigos)"), en 0 por
  defecto: solo los tres `.tres` de la veloz los prenden. El lunge **aereo** del lanzador (blanco
  en el aire, sale por el Mover) no sigue al blanco.

## Dash profundo (veloz)

Pedido de Tutupa *2026-10-28*: un dash que **no se detiene en el enemigo, pasa de el**, y mientras
dura va pegando. `capsula_veloz_deep_dash_option.tres`: carga 0.45 s (aro celeste), el lunge sigue
`lunge_pass_distance` 3 m pasado donde estaba el objetivo al salir (tope `lunge_max_distance` 14 m,
en 0.32 s) y `capsula_veloz_deep_dash_sequence.tres` corre dos golpes con el hitbox abierto todo el
paso (0.18 s cada uno), asi que lo corta al pasar. Mientras dura, el cuerpo de la veloz atraviesa al
Player y a los enemigos (`GroundLocomotion` le saca esas capas de la mascara y la devuelve al
terminar). Los valores son propuesta de Claude, sin confirmar. Knobs nuevos de
`EnemyMeleeAttackOption`, grupo "Dash profundo": `lunge_pass_through`, `lunge_pass_distance`.

## Dash rapidisimo → lanzador (veloz)

`capsula_veloz_dash_launcher_option.tres` tiene la banda, la carga (aro verde, 0.45 s) y el lunge del
dash lejos de la esfera (4..12 m, 11 m en 0.12 s, frena a 1 m). Su secuencia,
`capsula_veloz_dash_launcher_sequence.tres` es un gesto `auto_chain` de 4 pasos:

1. **Dash** (`damage_scale` 1.5, slash card larga, stun 1.5 s). Si conecta, su perfil sube **al
   Player** 5 m en el acto (`enemy_travel` con `ON_HIT`) y el paso se corta ahi mismo
   (`advance_on_hit`) y espera `hold_after` **0.2 s** antes del paso 2 (pedido de Tutupa *2026-10-24*:
   saliendo en el mismo instante, el primer golpe casi nunca alcanzaba al Player que todavia subia).
2. **Subida de la capsula** (`requires_previous_hit`): `player_travel` sube a la capsula 5 m desde
   el inicio del paso, y su hitbox abre recien al final (`hitbox_open` 0.85), cuando ya llego arriba.
3. Un golpe aereo. 4. Remate (`requires_previous_hit`): `enemy_push` a **-60°**, hacia adelante y abajo (30 m/s), que clava al Player contra el piso.

Si el dash falla, el paso 2 no sale y la capsula no sube: cada paso exige que el anterior conecte.

**Hoja de los remates** (*2026-11-04*, Tutupa: "el hitbox de elevarle es grande y arriba el de los golpes no
conecta, deben ser el mismo"): el dash barre metros con la hoja y no falla; arriba la hoja queda quieta
y el elevado quedaba a ~2 m. `MeleeAttack.follow_up_blade_scale` (2.0 en la veloz) agranda el radio de
la `BladeHitbox` en los pasos con `requires_previous_hit`. Va en el nodo y no en `AttackStep` porque
ese script es `@tool` (ver la nota de exports nuevos).

> [!important] Por que cada subida va donde va
> - La del **Player** cuelga del golpe del dash (`ON_HIT`) y no de un golpe posterior: `WINDOW_END`
>   solo mueve a quien conecta en ESA ventana, y tras un dash de ~90 m/s el Player queda fuera del
>   alcance de un segundo golpe.
> - La de la **capsula** va en su propio paso: `player_travel` (y `player_travel_at_window_end`) sale
>   conecte o no el golpe; el unico gate por impacto en datos es `requires_previous_hit` del paso.

### Dash aereo (veloz)

Si al terminar la carga el Player **salto** (sin piso bajo los pies y al menos 1 m por encima de
los pies de la capsula), el dash sale en **diagonal recto** hacia donde esta en ese instante y lo
alcanza alla arriba. Al llegar, la capsula queda colgada 1.4 s y el combo **sigue a esa altura, sin
subir**: corre `capsula_veloz_dash_launcher_air_sequence.tres` (dash → golpe aereo → remate a -60°).
El dash aereo no sube al Player: solo lo deja colgado 1.4 s (`only_floater`) para que entren los dos
golpes siguientes. Si falla, la capsula cae al vencer el cuelgue.

Knobs en el grupo "Lunge aereo" de `EnemyMeleeAttackOption` (aca, en
`capsula_veloz_dash_launcher_option.tres`): `lunge_air_enabled`, `lunge_air_min_height`,
`lunge_air_hang`, `lunge_air_sequence`. Lo ejecuta `GroundedEnemy.begin_air_attack_lunge` con el
Mover de la capsula; el resto de los enemigos no lo tiene prendido. *(2026-10-22, pendiente de
tunear jugando)*

### Esquive saltando (veloz)

Cada esquive de la veloz sortea (`evade_leap_chance`, 50 %) entre el **de siempre** (salto corto
hacia atras o en diagonal atras) y el **salto**, que es su counter. Todo el salto es balistico,
impulso y gravedad (`airborne_gravity`), como el del Player: nada de recorridos a velocidad fija.

1. **Salto hacia atras y alto**: sale alejandose del Player (5 m/s en horizontal) con la vertical
   justa para llegar a **5 m** de altura (`evade_leap_height`).
2. En la **cima** sortea la ruta por peso (1 / 1 / 1):
   - **A) Ataca**: se frena en seco, queda quieta `evade_leap_hang` (0.15 s) y ataca.
   - **B) Empujon y ataca**: un empujon aereo **plano y de costado** (25.5 m/s, la fuerza del
     airdash del Player, sin subir), a la izquierda o a la derecha al azar
     (`evade_leap_airdash_yaw` 90° desde "atras"). Vuela 0.25 s con gravedad y momentum, se frena
     en seco, pausa y ataca.
   - **C) Empujon y cae**: el mismo empujon y se deja caer, sin atacar.

El ataque aereo se sortea (`evade_leap_projectile_chance`, 50 %):

- **Proyectil**: el tiro del `RiseShotAttack`, sin subida: carga 0.3 s arriba y dispara.
- **Dash**: el lunge aereo de `capsula_veloz_dash_launcher_option.tres` hacia el Player y su
  `lunge_air_sequence` (golpe aereo y remate a -60°).

Si lo stunean en el salto, el esquive se corta y cae. El esquive dura hasta que termina el ataque
y toca el piso (`is_evading()`): la arena lo devuelve a su punto recien despues. Corre igual con la
IA prendida o apagada (arena, CheckBox "Esquive").

Knobs en el grupo "Esquive saltando" de `GroundedEnemy` (solo la veloz tiene `evade_leap_chance` >
0): `evade_leap_chance`, `_height`, `_back_speed`, `_hang`, `_attack_weight`,
`_airdash_attack_weight`, `_airdash_fall_weight`, `_airdash_speed`, `_airdash_angle`,
`_airdash_yaw`, `_airdash_spread`, `_airdash_time`, `_projectile_chance`, `_dash_option`, `_projectile_windup`. El
ataque sale por `RangedAttack.try_air_shot` y `MeleeAttack.try_air_dash`, que se saltean el gate
de `can_attack()` (falso en el aire). *(2026-10-22, pendiente de probar jugando)*

## Proyectiles (veloz e intermedia)

Las dos tienen un `RangedAttack` con el proyectil comun (esfera de 0.25 sin escena propia, 8 de
daño, sin stun, 3 s de vida):

| Capsula | Nodo | Banda | Carga | Tiro |
|---|---|---|---|---|
| Veloz | `RiseShotAttack` | 4..14 m | 0.45 s, aro celeste claro, **ya arriba** | Primero **sube 5 m** (20 m/s), carga arriba, dispara (18 m/s, homing 60°/s), queda 0.4 s quieta y cae |
| Intermedia | `ProjectileAttack` | 7..15 m | 0.6 s, aro blanco | Desde el piso (14 m/s, homing 90°/s) |

La subida es el grupo "Subida antes del tiro" del `RangedAttack`: `rise_height` (0 = tira desde el
piso), `rise_speed`, `rise_hang`. Usa el Mover del tirador (`request_attack_mover`). El orden de
todo `RangedAttack` con subida es **subir → cargar arriba → disparar**: el aro se ve donde va a
salir el tiro. El Floater lo sostiene la carga entera mas `rise_hang`. Si lo stunean subiendo o
cargando, no dispara. *(2026-10-22, aprobado jugando)*

## Ataques de la fuerte

Son cinco ataques independientes, cada uno con su banda (ver [[Esfera]] para el pusher):

- **Agarre con hold** (`GrabAttack`, aro morado, 8..16 m): tira siempre desde el piso. Hubo una
  variante `JumpGrabAttack` que saltaba 4 m antes de tirar; se borro *(2026-10-28, pedido de Tutupa)*:
  la fuerte solo se eleva para el slam.

  El proyectil de la esfera te jala hasta 1.2 m del tirador y, al terminar el tiron, **te sostiene
  1 s** pegandote un tick cada 0.33 s (3 ticks de 2 de daño, stun 0.5 s, `escape_fill` 0). Al
  soltarte te **empuja a 60°** (`grab_release_push`, 12 m/s) y quedas stuneado 0.8 s mas
  (`grab_release_stun`) mientras volas.

  **No se suelta** (`grab_locks_player`): desde que el proyectil conecta hasta el final del empujon
  el Player no tiene input. El tiron va con stun (ni salto ni dash lo cortan, `Player.pull_toward`
  con `locked`) y el hold usa `Player.seize`, que stunea sin pasar por el poise; los ticks no llenan
  la barra de escape. La esfera tiene `grab_locks_player` apagado: ahi saltar o dashear te suelta.

  Knobs en el grupo "Hold del agarre" del `RangedAttack`: `grab_hold_duration` (0 = sin hold, la
  esfera lo tiene en 0), `grab_hold_tick_interval`, `grab_hold_tick_damage`, `grab_hold_tick_stun`,
  `grab_locks_player`, `grab_release_push`, `grab_release_stun`. Mientras sostiene cuenta como
  ataque en curso; se corta si la capsula queda stuneada o muere.

  **Agarra siempre** *(Tutupa, 2026-11-06)*: con `grab_locks_player`, a otro enemigo tambien lo agarra al conectar, sin pasar por
  su poise ni su armadura (`EnemyBase.seize`). Lo jala, lo sostiene con los mismos ticks y lo suelta con el mismo empujon
  (`RangedAttack._hold_enemy`). Solo la super armor lo resiste. El proyectil viaja a 45 m/s.

  **Super armor** *(Tutupa, 2026-11-06)*: `grab_super_armor` prende `EnemyBase.super_armor` mientras carga y mientras sostiene. Tiene
  armadura y poise infinitos: ningun golpe lo stunea ni lo mueve, no gasta puntos ni poise, y saca su `armor_damage_reduction` aunque
  la armadura este rota. El dano igual entra. *Lectura de Claude, sin confirmar:* el vuelo del proyectil no cuenta.
- **Pusher** (`esfera_pusher_option.tres`, 3.2..5.5 m, aro naranja): empuja a 20°.
- **Uppercut** (`capsula_fuerte_uppercut_option.tres`, 3.2..5.5 m, aro rosa): el pusher con el
  empujon a **45°** (`capsula_fuerte_uppercut_sequence.tres`). Comparte banda y peso con el pusher.
- **Avance** (`capsula_fuerte_avance_option.tres`, 1.5..6.5 m, aro amarillo, carga 0.8 s; Tutupa, 2026-11-06): dos cortes horizontales
  y una vuelta entera (`choreography = &"vuelta"`, `MeleeAttack._play_spin`), avanzando hacia el blanco mientras pega: el lunge recorre hasta 6 m en 0.7 s,
  sin llegar a la vuelta. Recovery 0.6 s. Contra otro enemigo el avance lo sigue (360 °/s). *Lectura de Claude, sin
  confirmar:* banda, carga, recorrido y dano de cada golpe (x1). Carga, pasos y recovery se escalan con `attack_speed`.
- **Slam** (`SlamAttack`, 6..11 m, aro azul, carga 0.9 s): sube en diagonal hacia el Player a
  **45°** hasta quedar **5 m** arriba (18 m/s), espera 0.2 s y cae en linea recta sobre donde esta
  el Player en ese instante (28 m/s, corta al tocar piso o pared). Desde que despega hasta que
  aterriza es **intangible para el Player** (lo atraviesa, no lo choca). Al aterrizar pega una vez a
  quien este a menos de 2.5 m: 16 de daño, stun 0.8 s. Si lo stunean en el aire, el ataque se corta.
  Knobs en `slam_attack.gd` (grupos Subida, Caida, Impacto); el stun es un subrecurso de la escena.

## Reusa sin tocar

Las capsulas referencian `esfera_heavy_option`, `esfera_pusher_option`,
`esfera_charge_telegraph` y `esfera_grab_projectile.tscn` tal cual: tunear esos `.tres` cambia
tambien a la esfera. Si una capsula necesita su propio valor, se duplica el `.tres` con prefijo
`capsula_`.

## Pendiente

- No estan en ningun nivel: hay que instanciarlas a mano.

## Valores por nivel

Tabla de Tutupa (*2026-11-06*). Las puras viven en `data/ecology_tuning.tres` > `capsule_levels`; los hibridos y las
fusiones con intermedia, en la fila `stats` de su `FusionSynergy`. Todas son `CapsuleLevelStats` y las aplica
`EcosystemPopulation.spawn`. La columna N1 de las puras tiene que coincidir con la escena.

| Nivel | Capsula | Tipo | Vida | Dano | Movimiento (m/s) | Vel. ataque | Recibe con armadura | Prob. de armadura | Puntos | Golpes de veloz o X | Golpes de intermedia | Golpes de Y | Golpes de fuerte |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| N1 | Veloz | Pura | 85 | 6 a 8 | 10 | x0.5 | 90 % | 33 % | 1 a 2 | 2 a 3 | 1 a 2 | 1 a 2 | 1 a 2 |
|  | Intermedia | Pura | 100 | 8 a 10 | 9 | x0.5 | 80 % | 45 % | 2 a 3 | 3 a 4 | 2 a 3 | 2 a 3 | 2 |
|  | Fuerte | Pura | 125 | 13 a 15 | 8 | x0.5 | 70 % | 75 % | 4 a 6 | 6 a 8 | 4 a 6 | 4 a 5 | 3 a 4 |
| N2 | Veloz con intermedia | -25 % | 100 | 8 a 10 | 12 | x0.88 | 90 % | 33 % | 1 a 2 | 2 a 3 | 1 a 2 | 1 a 2 | 1 a 2 |
|  | Veloz | Pura | 105 | 8 a 10 | 13 | x1 | 90 % | 33 % | 1 a 2 | 2 a 3 | 1 a 2 | 1 a 2 | 1 a 2 |
|  | Veloz + fuerte | Hibrida | 130 | 11 a 13 | 10 | x0.75 | 75 % | 44 % | 2 a 4 | 3 a 6 | 2 a 4 | 2 a 4 | 2 a 3 |
|  | Intermedia | Pura | 130 | 10 a 12 | 10 | x0.75 | 80 % | 45 % | 2 a 3 | 3 a 4 | 2 a 3 | 2 a 3 | 2 |
|  | Fuerte con intermedia | -25 % | 160 | 13 a 15 | 8 | x0.61 | 80 % | 60 % | 2 a 5 | 3 a 7 | 2 a 5 | 2 a 4 | 2 a 4 |
|  | Fuerte | Pura | 185 | 15 a 17 | 10 | x0.65 | 70 % | 75 % | 4 a 6 | 6 a 8 | 4 a 6 | 4 a 5 | 3 a 4 |
|  | Fuerte + veloz | Hibrida | 120 | 10 a 12 | 12 | x1 | 85 % | 50 % | 3 a 5 | 4 a 7 | 3 a 5 | 3 a 4 | 2 a 4 |
| N3 | Veloz con intermedia | -25 % | 110 | 10 a 12 | 14 | x1.12 | 90 % | 33 % | 1 a 2 | 2 a 3 | 1 a 2 | 1 a 2 | 1 a 2 |
|  | Veloz | Pura | 125 | 10 a 12 | 16 | x1.5 | 90 % | 33 % | 1 a 2 | 2 a 3 | 1 a 2 | 1 a 2 | 1 a 2 |
|  | Veloz + fuerte | Hibrida | 160 | 13 a 15 | 11 | x1 | 75 % | 44 % | 2 a 4 | 3 a 6 | 2 a 4 | 2 a 4 | 2 a 3 |
|  | Intermedia | Pura | 160 | 12 a 14 | 11 | x1 | 80 % | 45 % | 2 a 3 | 3 a 4 | 2 a 3 | 2 a 3 | 2 |
|  | Fuerte con intermedia | -25 % | 175 | 15 a 17 | 9 | x0.8 | 80 % | 60 % | 2 a 5 | 3 a 7 | 2 a 5 | 2 a 4 | 2 a 4 |
|  | Fuerte | Pura | 225 | 17 a 19 | 11 | x0.8 | 70 % | 75 % | 4 a 6 | 6 a 8 | 4 a 6 | 4 a 5 | 3 a 4 |
|  | Fuerte + veloz | Hibrida | 145 | 12 a 14 | 13 | x1.2 | 85 % | 60 % | 3 a 5 | 4 a 7 | 3 a 5 | 3 a 4 | 2 a 4 |

Lo que la tabla no da sale de la pura de su cuerpo; las fusiones con intermedia suben 33 % menos en estas tres filas:

| Dato | Veloz N1 | N2 | N3 | Inter. N1 | N2 | N3 | Fuerte N1 | N2 | N3 |
|---|---|---|---|---|---|---|---|---|---|
| Carga promedio, loca | 0.6 s | 0.4 s | 0.2 s | 0.9 s | 0.75 s | 0.6 s | 0.9 s | 0.8 s | 0.7 s |
| Velocidad de esquive (m/s) | 20 | 25 | 30 | 15 | 19 | 23 | 10 | 14 | 18 |
| Esquive, loca | 50 % | 55 % | 60 % | 16.5 % | 18 % | 25 % | 7.5 % | 12 % | 17 % |

- **Vida**: el fusionado tiene la de su nivel, no la suma de los padres.
- **Dano**: escala todos sus golpes, incluidos slam y agarre, por dano / `damage_base` (el `attack_damage` de la escena).
  *Lectura de Claude, sin confirmar:* cada golpe sale al azar entre el minimo y el maximo.
- **Recibe con armadura**: % del dano que le entra mientras la armadura de nacimiento sigue viva. Rota, recibe 100 %.
- **Puntos**: la resistencia de esa armadura. Se tiran al nacer; cada golpe resta los puntos de quien pega (`armor_break_points`):
  veloz y X 0.75, intermedia 1, Y 1.25, fuerte 1.5. *Lectura de Claude, sin confirmar:* todos los valores del rango salen con
  la misma chance.
- **Cuerpo fuerte**: las fusiones de cuerpo fuerte comparten la escena: agarre, super armor, avance y `armor_break_points` tambien son suyos.
- **Golpes**: cuantos aguanta sin stunearse, puntos / lo que resta cada golpe, redondeado para arriba. El siguiente lo stunea.
- **Regla de los hibridos** (Tutupa): la veloz que se hace fuerte no gana tanta velocidad, pero tiene mas vida y dano; la
  fuerte que se hace veloz no gana tanta vida ni dano, pero se mueve y ataca mas rapido.
- **Velocidad de ataque**: divide todos los tiempos; la locura le suma 25 %. Las cargas locas no siguen ese bono: tienen
  su propia fila (`madness_charge`, con `EnemyBase.charge_time`). Con locura parcial se interpola.
- **Esquive**: `evade_distance` = velocidad x `evade_duration` (0.2 s), asi que los i-frames no cambian: 0.18 / 0.08 /
  0.05 s en todos los niveles. La chance cuerda sigue siendo `evade_chance` de la escena en todos los niveles.
- **Niveles 4 y 5**: *propuesta de Claude, sin confirmar*: siguen el paso de N2 a N3.
- Si cambia un `windup`, actualizar `charge_base` (promedio de las cargas a velocidad 1: 0.3875 / 0.75 / 0.8).

**Abierto, a decidir por Tutupa:**

- Fusion con intermedia: la tabla dice -25 %, sus numeros no siguen exacto ningun % y las filas de arriba usan -33 %.
- Armadura con intermedia: la fuerte pierde armadura y la veloz no.
- Fuerte + veloz: su chance de armadura sube de 50 % a 60 % en N3; ninguna otra cambia por nivel.
- Fusiones de cuerpo fuerte: con que ataques se quedan; hoy tienen los de la fuerte pura, agarre real, super armor y avance incluidos.
- *Lectura de Claude, sin medir en peleas:* la fuerte pura queda bien arriba de fuerte + veloz en N2 y N3, sin contar
  movimiento. Fusionar una fuerte con una veloz sale peor que con otra fuerte.

## Relacionado

- [[Escena Prueba Enemigos]] (para probar cada ataque a mano)
- [[Esfera]]
- [[Ataques Enemigos]]
- [[Enemigos]]

---
title: Ataques Enemigos
tags:
  - egoist
  - enemigo
  - combate
status: active
system_status: E2
hito: H1
---

# Ataques Enemigos

Los ataques son componentes. Un enemigo puede no tener ataques, tener melee, ranged o ambos.

| Componente | Funcion |
|---|---|
| `MeleeAttack` | Combo cercano + variantes por banda de distancia, dano, cooldown y parry. |
| `RangedAttack` | Windup, proyectil, homing, cadencia y dano. **Tiro predictivo** (`lead_target`, 1 por defecto): apunta a donde VA a estar el Player, no a donde esta (intercepcion con su velocidad horizontal y la del tiro, `Projectile.lead_point`), en la salida y en el homing. 0 = el tiro viejo. **Solo contra el Player** (`_lead_for_target`, grupo `player`): enemigo contra enemigo apunta a donde esta el otro, sin adelantar *(Tutupa, 2026-10-28)*. |
| `Projectile` | Viaja, gira hacia objetivo si hay homing, impacta y expira. **Parryable**: el arma del player lo deflecta contra el tirador (ver abajo). Export `world_switch_on_player_hit` opcional: si pega al jugador, ademas de dano voltea el mundo. |
| `AttackLoadout` | **Que familias tiene equipadas**: solo melee, solo ranged o ambas. |

## AttackLoadout — el modulo inyectable

`AttackLoadout` es un nodo hijo **opcional** que decide que familias de ataque puede usar su dueño (`@export_flags` Melee / Ranged). Se le enchufa a **cualquier** enemigo que componga ataques; sin el, el enemigo usa todos los suyos (comportamiento historico, retrocompatible). *(2026-07-13)*

Antes, "este enemigo no pega de cerca" pedia **escribir una subclase por enemigo** que vaciara `_attacks` a mano — asi funcionaba el viejo `RangedDead`. Esa subclase ya no existe: hoy es una casilla en el inspector.

> [!info] Un ataque no equipado queda INERTE, no invisible-pero-peligroso
> `GroundedEnemy._collect_attacks` no lo registra, asi que nunca recibe `try_attack`; sin `try_attack` no hay `begin_swing`, y sin `begin_swing` su `Hitbox` jamas prende el `monitoring` (arranca en `false`, ver `Hitbox._ready`). Ademas el dueño le apaga la malla: un solo-ranged no pasea con una espada colgando.

`AttackLoadout` es **politica pura**: solo contesta `allows(attack)`. Quien recorre los hijos, los registra y les apaga la malla es el dueño — el modulo no toca a sus hermanos.

## Melee fisico

`MeleeAttack extends AttackGlue` (`combat/attack_glue.gd`): el mismo motor de golpes que usa
la Espada del player, no una version reducida. `AttackGlue` es la base compartida que le habla
al `AttackSequenceRunner`/`AttackMovement` (encadenado y movimiento del golpe); `WeaponBase`
(armas del player) y `MeleeAttack` (enemigos) son sus dos glue concretos — "cada enemigo tiene
un jugador ahi". Lo que es exclusivo del player (meter, lock-on, reloj de sweet spot, progresion por
kills) se queda en `WeaponBase`; `MeleeAttack` solo trae lo suyo: banda del combo base
(`min_attack_range..attack_range`), `attack_cooldown`, variantes adicionales, ventana de parry y
la coreografia de mano orbital heredada del swing procedural. El rango solo decide si la IA puede
iniciar el gesto; el dano sigue existiendo exclusivamente por contacto fisico. Ver [[Armas]] >
Donde vive que cosa.

El combo (`data/enemies/attacks/melee_ground_combo.tres`, un `AttackSequence`) es dato, no codigo:
un `AttackStep` por golpe con su `AttackClip`, `damage_scale` y `stun` propios, igual que un combo
de arma. *(2026-10-12)* El combo base de `GroundedEnemy` es una **copia del combo terrestre de la
Espada** (`sword_ground_combo.tres`, rama principal, valores de Tutupa): `Sword_Regular_A` →
`Sword_Dash` → `Sword_Regular_C` → `Sword_Dash`, con sus mismos clips, tiempos y Movers. Diferencias
con el del player, todas a proposito:

- `auto_chain = true`: el enemigo no aprieta botones; sin esto el runner espera un tap entre pasos.
- Sin `wait_steps` (la rama por espera del giro es del player).
- `poise_damage` 100 en los cuatro golpes: **todo golpe enemigo stunea al player** (reserva 6).
  Duraciones las del player (0.7 s piso / 0.5 s aire).
- Los dos `Sword_Dash` traen `enemy_push` (`PushSettings` por defecto, `enemy_push_at` 0.65): el
  mismo empujon que el giro del player les mete a ellos, cobrado con `Player.push()`.
- Cada paso trae su `AttackStep.slash` con la card `vfx_slash_blanco.tscn` (ver Efectos).

El combo viejo (`Sword_Dash` → `Sword_Regular_A` → `Sword_Launcher`, con el launcher que lanzaba al
player por el aire y un primer golpe a `speed_bonus` -90 que se sentia en camara lenta) se reemplazo
entero.

### Efectos del golpe enemigo

`MeleeAttack` dibuja los mismos efectos que `WeaponBase` (grupo de exports "Efectos"):

- **Slash card** al abrir la hoja: la del paso (`AttackStep.slash`, hoy la Blanca) o, si el paso no
  trae, la que `vfx_tuning.slash_by_clip` le da a su animacion (por defecto `sword_tuning.tres`).
  La prestada del player sale atenuada a `slash_opacity` (0.5); una propia conserva la `opacity` de
  su escena. Ver [[Slash Card]].
  Con `slash_fits_blade` prendido, la card ignora la `scale` de su `SlashPlacement` y se escala para
  que su borde exterior llegue justo al de la hoja (`BladeHitbox` con la mano en reposo): el corte
  que se ve es el alcance real. Lo usan las [[Capsulas]].
- **Impacto** al conectar: el `hit_vfx_scene` de `vfx_tuning`, sobre el golpeado, recortado contra
  su cuerpo y hundido `hit_vfx_inset`, cruzado perpendicular a la card como en el player.

**Arma e hitbox reparentados al hueso real**, mismo patron que el player: `EnemyAnimationController`
reparenta (no copia) los nodos `BladeMesh`/`BladeHitbox` del grupo `hand_attachment_payload` a un
`BoneAttachment3D` sobre `hand_r`. Lo que se ve es lo que golpea. Cada paso del combo reproduce su
clip real via `AttackClipPlayer`, exactamente como un golpe de arma del player — ver [[Animacion]].
Dano, stun y empuje solo ocurren cuando el `BladeHitbox` (ya sobre el hueso) toca la `Hurtbox` del
player.

Para que el golpe alimente el motor generico (push armado, Mover `ON_HIT` del perfil,
`advance_on_hit`), `MeleeAttack` conecta `_blade_hitbox.landed` a `AttackGlue.register_step_hit` —
el mismo gancho que usa `WeaponBase._on_hit`. Y para que el player reciba stun/push de un golpe que
llega por `Hurtbox` (todo el melee enemigo), `Player` implementa `on_hurtbox_hit`/`push` con el mismo
contrato duck-typed que `EnemyBase`: sin eso `Hurtbox.receive_hit` aplica el dano pero nunca staggerea
ni empuja, porque el stun **no** es automatico — lo decide siempre el dueño golpeado. Ver [[Stun]] >
Golpes al player.

## Seleccion por distancia y lunge

Cada modulo de ataque expone una **banda legal** y un `selection_weight`. `GroundedEnemy` primero
descarta ataques fuera de banda, en cooldown o prohibidos por `allowed_state_flags`; despues sortea
por peso entre los que quedaron. El sorteo ocurre solamente cuando abre la ventana de ataque, no
cada tick, por lo que dos bandas solapadas dan variedad sin producir flip-flop en el movimiento.

El combo cercano sigue siendo el `combo_sequence` de `MeleeAttack`. Las alternativas viven como
Resources `EnemyMeleeAttackOption` dentro de `attack_options`: cada una declara banda, peso,
`AttackSequence`, windup y movimiento de entrada opcional. Agregar otro ataque lejano en el futuro
es agregar otro Resource, no otra rama al arbol de LimboAI. *(2026-08-28)*

Primer caso: `melee_lunge_option.tres`.

- Banda: `3.0..7.0 m`. El minimo NO es arbitrario: tiene que quedar por encima del ring de espera
  (ver el aviso de abajo).
- Carga visible: `0.65 s`; `EnemyAnimationController` sostiene la pose inicial del clip.
- Recorrido comprometido: hasta `6 m` en `0.25 s`, frenando a `1.2 m` del punto donde estaba el
  objetivo al terminar la carga.
- La direccion se fija al arrancar: el objetivo puede esquivarlo lateralmente y el lunge no curva
  para perseguirlo.
- Secuencia propia de un golpe: `melee_lunge_sequence.tres` (`Sword_Dash`, choreography `lunge`).

`GroundLocomotion` ejecuta ese recorrido mientras el ataque conserva la autoridad; stun, muerte o
una rutina nueva lo cancelan y limpian la velocidad. El lunge sigue siendo `ATTACK_MELEE`, no un
estado nuevo: el arbol decide **cual ataque**, y el componente ejecuta carga, recorrido y golpe.

`MeleeAttack` pide el avance por duck typing a su **dueno**, no a la locomocion: `GroundedEnemy`
expone `begin_attack_lunge` / `cancel_attack_lunge` y los delega hacia abajo. Un ataque no conoce
la estructura interna del enemigo, igual que `AttackSequenceRunner` le pide `attack_step` al cuerpo.
Ese contrato falla en **silencio** si el verbo no existe (`has_method` da false y el gesto corre sin
moverse), asi que lo vigila `tests/test_enemy_attack_distance`. *(2026-08-28)*

> [!warning] La banda de una variante no puede tapar el ring de espera
> El enemigo **no espera pegado al target**: sale del combo, retrocede de cara y orbita a
> `attack_range * melee_ring_fraction` — con los valores base, `1.8 * 1.5 = 2.7 m`. Cuando abre la
> ventana esta parado **ahi**, asi que el gesto cuya banda cubra esa distancia es el que sale
> siempre.
>
> Con la banda inicial del lunge (`2.2..5.5`) el ring caia adentro: a `2.7 m` el combo cercano ya no
> alcanzaba y el lunge si, de modo que el enemigo **dejo de hacer el combo por completo** — no por un
> bug de codigo, sino porque nunca volvia a estar a distancia de combo. Al terminar el lunge quedaba
> a `1.2 m`, pero la pausa entre combos lo devolvia al ring antes de la proxima ventana.
>
> Regla: **el minimo de toda variante va por encima del ring**, y el hueco entre el alcance del combo
> y ese minimo es la zona donde el enemigo *entra a pegar*. Lo vigila el test
> `test_lunge_band_starts_beyond_the_melee_ring`, que lee `melee_ring_fraction` y `attack_range`
> reales en vez de numeros copiados. *(2026-08-28)*

## Hibridos

Un hibrido es un enemigo con **las dos familias equipadas** (`AttackLoadout` con Melee + Ranged). No
es un tipo especial ni una subclase: es la misma pieza con otra casilla marcada. La seleccion usa
las mismas bandas y pesos que cualquier otro loadout. El prefab `hybrid_enemy.tscn` deja el
proyectil desde `4 m`; por eso su lectura inicial queda:

- Cerca (`0..1.8 m`): combo melee.
- Hueco (`1.8..3.0 m`): ningun gesto es legal, y es a proposito — es donde el enemigo **entra** a
  distancia de combo en vez de quedarse orbitando. Contiene el ring de espera (`2.7 m`).
- Media (`3.0..4 m`): lunge.
- Solape (`4..7 m`): lunge o proyectil, sorteados por peso.
- Lejos (`7..13 m`): proyectil.

Un enemigo **solo-ranged** no usa esa zona cercana como un hibrido: su `RangedAttack` declara una
distancia minima y, si el target invade su ring, retrocede de frente hasta recuperar una posicion
de disparo. El `RangedDead` usa `4 m` como minimo y orbita alrededor del ring configurado por
`attack_range * ranged_ring_fraction`. Cuando vuelve a tener una banda legal puede disparar; durante
la cadencia sigue abriendo espacio. Un hibrido no activa esta retirada porque conserva combo/lunge
para responder a corta distancia. *(2026-08-28)*

Prefab de ejemplo: `enemies/hybrid_enemy.tscn` — melee + ranged + un `WorldSwitchTrigger` en `ON_DEATH`, o sea que **matarlo voltea el mundo de todos**. Los dos ejes son ortogonales: el loadout dice con que pega, el trigger dice que le hace al mundo (ver [[Afiliacion de Mundo]]).

> [!warning] Un enemigo de world switch NO usa su `normal_color`
> `EnemyBase._refresh_visual_state` se lo pisa con el color del mundo OPUESTO (mas el latido): anuncia a donde te manda. Setear `normal_color` en un enemigo con `WorldSwitchTrigger` es letra muerta — su identidad visual tiene que salir de la silueta (mallas propias), no del color.

## Proyectil de world switch

`Projectile` trae un export `world_switch_on_player_hit` (default `false`): si el proyectil impacta
al `Player` (no a otro enemigo ni al mundo), llama `WorldManager.switch_world(global_position)`
ademas del dano normal. Es un flag por **escena de proyectil**, no un modulo nuevo ni una subclase de
`RangedAttack`: se activa marcando el `projectile_scene` de ese enemigo con el flag en `true`. Cada
enemigo ranged decide por su cuenta si su variante de proyectil cambia de mundo o no — el resto del
ataque (windup, homing, cadencia, dano) es identico. Ver [[World Switch]].

## Proyectil parryable (deflect)

El arma del player puede **deflectar un proyectil mid-flight**: el proyectil se da vuelta y vuelve
homing contra el enemigo que lo tiro, que come el dano y el stun **de su propio tiro**. Es un
**deflect puro** — no abre el estado vulnerable cian del parry melee. *(2026-07-14)*

Para que el arma lo pueda tocar, el `Projectile` arma **su propia `Hurtbox` por codigo** en `_ready`:
vive en `collision_layer = 0`, asi que el `Hitbox` del arma (mask `LAYER_HURTBOX`) no lo veia. Se arma
por codigo y no en un `.tscn` porque los proyectiles se instancian por codigo (`_build_projectile`).

Knobs en `DeflectTuning` (`data/deflect_tuning.tres`, compartido). Se puede apagar por proyectil con
`parryable = false`. Detalle completo en [[Stun]] > Parry de proyectil.

## Pendiente

- Tunear jugando el deflect: hoy el rebote pega **igual** que el tiro original (`damage_multiplier = 1.0`)
  y la ventana espacial del parry (`hurtbox_radius`) es de primer pase. Decidir si el parry de proyectil
  debe ser recompensa (daño extra) o solo defensa.
- Tuning por enemigo (los knobs del hibrido son de primer pase).
- Tunear jugando bandas, pesos, carga, recorrido y recovery del lunge; el contrato tecnico esta en E2.
- Feedback de windup/proyectil.
- Decidir si H1 necesita evasiones o lanzamientos de objetos.

## Relacionado

- [[IA]]
- [[Melee Living]]
- [[Ranged Dead]]

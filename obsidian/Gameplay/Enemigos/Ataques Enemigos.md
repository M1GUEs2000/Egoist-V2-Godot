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
| `MeleeAttack` | Combo de swings, dano, cooldown, ventana de parry. |
| `RangedAttack` | Windup, proyectil, homing, cadencia y dano. |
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
un jugador ahi". Lo que es exclusivo del player (meter, lock-on, glow de carga, progresion por
kills) se queda en `WeaponBase`; `MeleeAttack` solo trae lo suyo: `attack_range` (decide cuando
la IA inicia el ataque, nunca aplica dano a distancia), `attack_cooldown`, ventana de parry y la
coreografia de mano orbital heredada del swing procedural. Ver [[Armas]] > Donde vive que cosa.

El combo (`data/enemies/attacks/melee_ground_combo.tres`, un `AttackSequence`) es dato, no codigo:
un `AttackStep` por golpe con su `AttackClip`, `damage_scale` y `stun` propios, igual que un combo
de arma. El combo base de `GroundedEnemy` es `Sword_Dash` → `Sword_Regular_A` → `Sword_Launcher`; el
launcher trae ademas un `AttackMovementProfile.enemy_push` (`PushSettings`) que lanza al player por
el aire al conectar.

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

## Hibridos

Un hibrido es un enemigo con **las dos familias equipadas** (`AttackLoadout` con Melee + Ranged). No es un tipo especial ni una subclase: es la misma pieza con otra casilla marcada. `GroundedEnemy._best_attack_state_for_range` elige por distancia:

- Melee si el objetivo esta dentro del `attack_range` del `MeleeAttack`.
- Ranged si esta mas lejos pero dentro del `attack_range` del `RangedAttack`.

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
- Validar jugando que la transicion melee↔ranged del hibrido no se sienta nerviosa en el borde entre ambos rangos (hoy no hay histeresis en la eleccion de ataque, a diferencia de la de target).
- Feedback de windup/proyectil.
- Decidir si H1 necesita evasiones o lanzamientos de objetos.

## Relacionado

- [[IA]]
- [[Melee Living]]
- [[Ranged Dead]]

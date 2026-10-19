---
title: Animacion
tags:
  - egoist
  - gameplay
  - animacion
  - sistema
status: active
system_status: E2
hito: H1
---

# Animacion

> [!note] Resueltos (pendientes de re-validar jugando)
> 1. **El maniqui miraba 180° al reves**: mismo fix que el player (ver [[Player]]) — `UAL2_Standard` con 180° en Y dentro de `Visual` en `grounded_enemy.tscn`. El `UAL2_Ragdoll` no se roto (pose aprobada jugando).
> 2. **El arma y el hitbox estan anclados al hueso de verdad, no una copia**: `EnemyAnimationController._setup_hand_attachment` arma un `BoneAttachment3D` en `hand_r` y **reparenta** (no duplica) los nodos del grupo `hand_attachment_payload` de cada `MeleeAttack` — el `BladeMesh` y el `BladeHitbox` juntos, mismo patron que `PlayerAnimationController`. Lo que se ve es lo que golpea; `Hand/Pivot` queda vacio como percha del swing procedural (que ya no mueve nada visible). Por codigo, asi lo heredan todos los prefabs (ultra agresivo, hibrido, rift, world switch). Efecto lateral bueno: durante el ragdoll el arma se oculta con el `Visual` en vez de quedar flotando suelta. Grip tuneable: `hand_bone_name`, `hand_attach_offset`, `hand_attach_rotation_degrees`.

## Regla de oro: como tiene que quedar un clip para Godot

> [!danger] Antes que nada: `remove_immutable_tracks=false` en el `.import`
> Con `animation/remove_immutable_tracks=true` (el default de Godot) el import **borra toda pista que no cambia**: justo el root quieto y la pelvis clavada. Un hueso sin pista queda en la pose del clip ANTERIOR, asi que un clip perfecto se ve acostado o chueco, y al soltarlo el siguiente hereda el desastre (fue la causa real del `Hanging` acostado y de quedar torcido despues del `Corkscrew_Evade`). Todo `.glb` de clip va con `false`, y despues del cambio se reimporta. Si un clip limpio se ve mal en el juego, mirar esto primero.

> [!important] Root quieto y pelvis clavada
> En el juego el nodo `Armature` y el hueso `root` quedan pegados al player. Lo que se ve en Blender **respecto del origen del mundo** es exactamente lo que se ve en Godot respecto del player:
>
> | Blender | Godot |
> |---|---|
> | Origen del mundo (0,0,0) | Los pies del player |
> | Eje **-Y** | El frente del player |
> | Eje **Z** | Arriba |
>
> 1. **Root quieto**: en su pose de reposo todo el clip, sin location ni rotacion. Si un clip anima el root y el siguiente no lo keyea, Godot lo deja donde quedo y el player sigue chueco (paso con `Corkscrew_Evade`: al aterrizar quedaba torcido).
> 2. **Pelvis clavada**: la base del hueso `pelvis` en X=0, Y=0 en **todos** los frames, a una altura fija (≈0.87 m en el aire, 1.03-1.11 m colgado). El cuerpo gira, se acuesta o da vueltas **alrededor de ella**, como en los flips del salto. Si la pelvis se pasea, en el juego el cuerpo se ve corrido o diagonal (paso con `Rope_Climb`).
> 3. **Frente a -Y y torso derecho**, salvo que el clip tenga que inclinarse a proposito.
> 4. **La bola del root no sirve de referencia**: en los clips Mixamo se pasea casi 2 m y no importa. Lo que se mira es la pelvis contra el cruce de los ejes del piso, desde arriba (numpad 7).
>
> 5. **Clips colgados: las manos encima de la pelvis**. La cuerda baja vertical sobre el player, asi que el agarre tiene que quedar sobre la pelvis (X≈0, Y≈0 tambien para las manos). `Hanging` traia las manos 30 cm adelante: el cuerpo colgaba ~21° inclinado contra la cuerda y se veia chueco justo al frenar el swing, que es cuando entra ese clip.
>
> Referencia de clips que estan bien: `Running_Forward_Flip`, `Front_Twist_Flip`, `Quick_Roll_To_Run`.

**Export de los clips Mixamo del Llucho** (`Llucho_Animaciones_Mixamo.blend` → `animaciones/llucho/`): esas acciones traen el movimiento en el **objeto** del armature, no en los huesos. El export directo lo deja en el nodo raiz y se pierde. Hay que hornearlo en la pelvis (root en reposo, objeto en identidad), exportar con el objeto llamado `Armature` y las mallas `SK_Egoista_Llucho` + `Poncho` visibles, y dejar la animacion del `.glb` con el nombre del archivo (`Corkscrew_Evade`, no `Animation`). Sin pistas sobre el nodo `Armature`.

`EnemyAnimationController` es una capa visual de `GroundedEnemy`. Traduce estados ya resueltos de IA y combate a clips UAL sin mover el `CharacterBody3D`, abrir hitboxes ni decidir impactos. El piloto es `ReactiveEnemyA` en `lvl_1_v_0_1`.

Ver [[Player]] para las animaciones del player (implementadas en `player/player_animation_controller.gd` sobre el mismo maniqui UAL, con el swing procedural como motor mecanico): locomoción por velocidad, ninja jump y el slide de pared. Los combos de arma tienen nota propia: [[Animacion Espada]] y [[Animacion Mazo]].

UAL2 aporta combate, reacciones y recuperacion; UAL1 completa locomocion, esquive y muerte. Ambos comparten el esqueleto de 65 huesos, asi que el controlador copia en runtime los clips necesarios de UAL1 al `AnimationPlayer` de UAL2.

## Enemigo animado

> [!tip] Los tramos son datos: `EnemyAnimationSet`
> Que clip se ve en cada estado ya no vive en el codigo: `data/enemies/grounded_enemy_animations.tres` (`EnemyAnimationSet`) tiene un `AnimationSegment` por estado — `clip` (desplegable), `start_time`/`end_time` en segundos, `play_backwards` y `speed_bonus` en %. Es el equivalente de `AttackSequence` para lo que no es golpe; los golpes siguen en los `AttackClip` del `MeleeAttack`. El controlador solo decide **cuando** entra cada estado y si va **en loop** (idle, roam, chase, flee, evade, defend) o **sostiene la pose final** (stuns, push, levantarse, muerte).
>
> **Preview en el editor**: en `grounded_enemy.tscn` > `AnimationController` > grupo *Preview en el editor*, elegir en `preview_target` un estado o un paso de golpe (combo y opciones del `MeleeAttack`) y apretar **Play**: el maniqui lo reproduce en loop en el viewport. **Stop** (o guardar la escena) lo devuelve a su pose. Un cambio en el `.tres` se ve al volver a apretar Play. Los golpes se previsualizan a su velocidad natural con su `speed_bonus`; en juego los estira el `step_time` de la cadena. `air_stun` y `push` se previsualizan **acostados** (`preview_lying`), con el mismo `lie_angle` del enemigo que se les suma en juego: el clip y el giro de 90° se componen, y un clip que ya tira el cuerpo hacia atras (`Hit_Knockback`) queda de cabeza.

> [!note] Maniqui, colision y Hurtbox son un solo bloque centrado
> - **Maniqui centrado**: los clips que corren la cadera (`Hit_Knockback`, `Death01`, `Roll`...) ya no sacan el mesh de la capsula. `EnemyAnimationController` cancela cada frame el corrimiento X/Z del hueso `pelvis` (`center_bone_name`) en espacio del modelo; la altura se respeta. Tambien en el preview.
> - **Torso alineado acostado**: con el cuerpo inclinado, el eje `pelvis` → `neck_01` (`spine_end_bone_name`) se alinea con la capsula, mezclado por cuanto esta inclinado el `Visual` respecto de `lie_angle`. Un clip que tira el torso hacia atras (`Hit_Knockback`) ya no se suma a los 90° de la pose acostada: el maniqui queda horizontal. Corre en cada frame de fisica, no solo en `skeleton_updated`: con el clip congelado el esqueleto no se actualiza pero el `Visual` sigue girando.
> - **Capsula del cuerpo y Hurtbox**: giran con el `Visual` sobre el mismo pivote (`EnemyBase.body_collision_follows_pose`). Acostado, el bloque baja hasta apoyarse en los pies (`EnemyBase._lie_drop`): girar sobre el centro dejaba los pies medio metro bajo el piso al aterrizar y el enemigo se paraba hundido.
>
> **Aterrizar acostado** (sin ragdoll, `_land_lying`): el `Visual` vuelve neutro y se juega `ragdoll_recovery` (`LayToIdle`, `speed_bonus` 50%) **entero**; mientras dura el enemigo esta stuneado (`hold_stun_for_getup`): no camina ni ataca, y un golpe lo interrumpe con el stun normal. El `push` en el aire usa el mismo tramo que `air_stun` (`Hit_Knockback` 0.15-0.25 sostenido): el clip completo terminaba tirado de espaldas y con la pose acostada quedaba dado vuelta.

| Momento | Condicion | Clip | Biblioteca |
|---|---|---|---|
| Guardia, idle, actividad | Sin desplazamiento | `Idle` | UAL1 |
| Roam | `ROAM` con velocidad | `Walk` | UAL1 |
| Persecucion y busqueda | `CHASE` o `SEARCH` con velocidad | `Jog_Fwd` | UAL1 |
| Huida | `FLEE` | `Sprint` | UAL1 |
| Esquive | `EVADE` | `Roll` | UAL1 |
| Defensa | `DEFEND` | `Sword_Block` | UAL2 |
| Ataque melee | Cada paso del combo (`AttackSequence` del `MeleeAttack`) | Un `AttackClipPlayer` propio reproduce el clip real de ese paso — mismo mecanismo que el player, ver [[Armas]] > Los combos tambien son datos. Combo base de `GroundedEnemy`: `Sword_Regular_A` → `Sword_Dash` → `Sword_Regular_C` → `Sword_Dash` (copia del combo terrestre del player, ver [[Ataques Enemigos]]) | UAL2 |
| Primer ataque reactivo | Windup activo (`MeleeAttack.is_in_opening_windup`) | Se muestra la pose inicial del primer clip del combo y se congela a los 0.10 s hasta que el windup termine | UAL2 |
| Dano sin romper poise | `Health.damaged`, pero sigue estable o armado | Sin animacion; solo feedback de impacto | - |
| Stun en suelo | Entra o se extiende `STUNNED` en suelo | `Zombie_Scratch`, de 0.00 a 0.40 s; sostiene la pose final hasta terminar el stun | UAL2 |
| Stun en aire | Entra o se extiende `STUNNED` en el aire | `Hit_Knockback`, de 0.15 a 0.25 s; sostiene la pose final hasta terminar el stun | UAL2 |
| Push | Empujon valido sobre enemigo stuneado | `Hit_Knockback` completo; sostiene la pose final mientras persista el stun | UAL2 |
| Ragdoll | Capsula fisica rodando | `Hit_Knockback` congelado | UAL2 |
| Recuperacion de ragdoll | La capsula devuelve el control al enemigo | `LayToIdle` completo (1.53 s), antes de volver a locomocion | UAL2 |
| Muerte | Senal `Health.died` | `Death01` | UAL1 |

## Reacciones de combate

El dano por si solo no reproduce una animacion. `EnemyBase` emite `stun_started` solo cuando el poise se quiebra o se extiende un stun, y `push_started` cuando comienza un empujon valido. El controlador sostiene la pose final del tramo elegido mientras dure `STUNNED`.

El ragdoll fisico sigue siendo una capsula `RigidBody3D`, pero lleva `UAL2_Ragdoll` como visual. La capsula no se muestra: el maniqui queda congelado en `Hit_Knockback` mientras el rigidbody rueda. Al terminar, `EnemyBase.ragdoll_recovered` dispara `LayToIdle` sobre el maniqui principal antes de devolverlo a locomocion. Un ragdoll esqueletico con `PhysicalBone3D` es una mejora futura, no parte de este piloto.

## H1

- El piloto enemigo usa UAL para locomocion, combate, stun, push, ragdoll y muerte.
- El combo melee corre sobre `AttackSequence`/`AttackClip` con el arma y el hitbox anclados al
  hueso real, igual que el player — ya no hay hitbox procedural aparte del clip.
- La animacion sigue siendo visual: el feel mecanico conserva autoridad sobre desplazamiento e impactos.

## H3

- Personaje final.
- Locomotion Mixamo retarget.
- Ataques de Espada hechos en Blender.

## Relacionado

- [[Player]]
- [[Animacion Espada]]
- [[Animacion Mazo]]
- [[Combate]]
- [[Enemigos]]
- [[Blender Pipeline]]

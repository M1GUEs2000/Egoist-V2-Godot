---
title: Player (Animacion)
tags:
  - egoist
  - gameplay
  - animacion
  - sistema
status: active
system_status: E2
hito: H1
---

# Player (Animacion)

Animaciones reales del player sobre el maniqui UAL. Implementado en `player/player_animation_controller.gd` (`AnimationController`, hijo de `Player` en `player.tscn`, con el maniqui `UAL2_Standard` bajo `Visual/`): capa SOLO visual, mismo patron que `EnemyAnimationController` — traduce estados ya resueltos a clips, sin mover el `CharacterBody3D` ni decidir impactos. El hitbox de cada arma esta reparentado al hueso real (ver "Arma en mano" abajo): la animacion ya no es solo cosmetica, es lo que mueve el volumen que golpea. El resguardo previo vive en `player_legacy/` (scripts y `player_legacy.tscn`, con todos los `class_name` renombrados para no chocar con `player/`).

Capas por prioridad en cada physics frame: golpe de arma (via `WeaponBase.visual_clip_started`) → slide (pared y suelo) → aire (ninja jump) → locomocion por velocidad. La capsula `Mesh` quedo `visible = false` (como en el enemigo): el feedback de stun/poise-chip/glow que pintaba la capsula quedo sin hogar visual — pendiente de re-ubicar (juice).

Probe automatizado: `res://world/probe_animaciones_player.tscn` (mismo patron que `probe_animaciones_ia`: estados forzados a mano + tick manual del controlador + prints `PROBE animaciones_player=...`, termina en `=OK`). Cubre locomocion, salto/doble salto/aterrizaje, wall slide (rotacion del maniqui incluida), los tramos de Espada y Mazo con su speed_scale, el corte por `end_visual_clip`, el stun (suelo/aire, pose congelada, vuelta a idle) y las interrupciones por stun/dash (con regresion de que el aire recupera su loop tras un override).

La malla que viste ese esqueleto es el Egoista, con articulaciones propias y rotaciones de UAL (ver [[Personaje y Mascara]]).

Este nodo cubre locomoción, salto y slide. Los combos de arma tienen nota propia: [[Animacion Espada]] y [[Animacion Mazo]].

Los clips salen del mismo esqueleto UAL de 65 huesos que ya usa [[Animacion|el piloto de enemigos]]: **UAL2** (`assets/animations/Universal Animation Library 2[Standard]/.../Unreal-Godot/UAL2_Standard.glb`) aporta ninja jump y slide; **UAL1** (`.../Universal Animation Library[Standard]/.../UAL1_Standard.glb`) aporta la locomoción base (idle/walk/sprint).

> [!warning] Nombres verificados contra el IMPORT de Godot, no contra el JSON del .glb
> El plan original usaba sufijos `_Loop` (`Walk_Loop`, `NinjaJump_Idle_Loop`…) que NO existen en las animaciones importadas — el probe explotó ahí en la primera corrida. Los nombres de abajo salen de `AnimationPlayer.get_animation_list()` sobre los `.glb` reales (Godot 4.7.1 headless, 2026-07-16). `Idle_No_Loop` tampoco existía: se usa `Idle` de UAL1, el mismo del enemigo.

## Clips usados (nombre técnico + duración real)

| Clip | Biblioteca | Duración |
|---|---|---|
| `Idle` | UAL1 | 2.50 s |
| `Walk` | UAL1 | 1.333 s |
| `Sprint` | UAL1 | 0.667 s |
| `NinjaJump_Start` | UAL2 | 0.967 s |
| `NinjaJump_Idle` | UAL2 | 2.00 s |
| `NinjaJump_Land` | UAL2 | 1.267 s |
| `Slide_Start` | UAL2 | 0.833 s |
| `Slide_Exit` | UAL2 | 0.50 s |

## Locomoción (blend por velocidad)

Igual patrón que `EnemyAnimationController._update_locomotion_animation`: clips por umbral de velocidad horizontal con crossfade (`blend_time` del controlador), no un corte seco. Se eligió `AnimationPlayer` + crossfade (patrón ya probado del enemigo) en vez de un `AnimationTree` con BlendSpace; si el blend por crossfade no alcanza jugando, migrar a BlendSpace1D es la mejora siguiente. Umbrales (`moving_speed_threshold`, `sprint_speed_threshold`) como exports del controlador, igual que en el enemigo.

| Velocidad horizontal | Clip |
|---|---|
| ~0 | `Idle` |
| Caminando | `Walk` |
| Corriendo (por encima del umbral de sprint) | `Fast_Run` |

**F3 → Velocidad animación de correr** ajusta la cadencia de `Fast_Run` de 0 a 200 %.
100 % es la cadencia original del clip. El tuning del jugador parte de 185 % y el
bonus de sprint se multiplica por ese valor. El menú aplica el cambio al arrastrar y lo
guarda para la siguiente sesión al soltar el deslizador.

## Salto (Ninja Jump)

Blend con la locomoción, no un one-shot aislado: sale del suelo, sostiene en el aire y aterriza.

| Momento | Clip |
|---|---|
| Despegue | `NinjaJump_Start` |
| Sostenido en el aire | `NinjaJump_Idle` |
| Aterrizaje | `NinjaJump_Land` |

> [!important] El aterrizaje se ve SIEMPRE que se toque el piso
> No importa si se cayo en el lugar o llegando corriendo: `NinjaJump_Land` se sostiene `land_hold_time` y recien despues entra la locomocion (Walk/Sprint). Antes la velocidad horizontal lo cortaba en el mismo frame, asi que solo se veia saltando hacia arriba. Lo unico que lo invalida es un override de arma que le pise el clip. Si traba el feel de correr, se baja `land_hold_time` — no se vuelve a cortar por velocidad.

> [!success] Wall slide visual aprobado jugando
> Los clips de piso de UAL2 (`Slide_Start`/`Slide`/`Slide_Exit`) se reorientan visualmente contra la normal del muro. La entrada mezcla el giro durante `wall_slide_orientation_blend_time`; la pose sigue la velocidad proyectada sobre la pared y termina con los pies hacia abajo al dominar la caida. Knobs: `wall_slide_tilt_degrees`, `wall_slide_orientation_blend_time` y `wall_slide_orientation_min_speed`.

> [!note] Resuelto: el maniqui miraba 180° al reves
> El esqueleto UAL (estilo Unreal) mira **+Z** y el forward del Player es **-Z**. Fix: el `UAL2_Standard` lleva 180° en Y **dentro** de `Visual` (en `player.tscn`, y lo mismo en `grounded_enemy.tscn` para el enemigo) — en el hijo y no en `Visual` porque el controlador rota/resetea `Visual` durante el wall slide. Consecuencia: el `look_at` de `_face_wall_normal` apunta al reves de lo que el maniqui encara (documentado en el codigo). El `UAL2_Ragdoll` NO se roto: su pose acostada esta aprobada jugando — si al transicionar se ve espejado, aplicarle el mismo giro. Pendiente de re-validar jugando.

## Golpes por mitades de cuerpo (aire y pared)

Un golpe de arma no reemplaza el cuerpo entero cuando el personaje está sosteniendo otro estado: el
controlador arma en runtime una variante del clip de ataque donde **el tren inferior sigue el loop
del estado y solo torso/brazos ejecutan el golpe**. Es un clip compuesto que se cachea en la
librería (`_lower_body_composite_for`), no un `AnimationTree` con máscara: conserva la longitud del
clip original, así el tramo y el escalado del `AttackClip` valen igual que siempre.

| Estado al golpear | Abajo sigue | Sufijo del compuesto | Knob |
|---|---|---|---|
| En el aire | `NinjaJump_Idle` | `_AirUpper` | `air_upper_body_blend` |
| Contra la pared | el loop del slide (`Sprint`) | `_WallUpper` | `wall_slide_upper_body_blend` |
| Cargando en tierra | Idle/Walk (es al revés: abajo el loop, arriba la pose fija) | `_ChargeUpper` | `ground_charge_blend` |

El corte de cintura es el mismo en aire y pared (`air_lower_body_bones`): root y pelvis quedan del
lado del golpe para que torso, brazo y espada mantengan su orientación.

**La pared le gana al aire**: deslizar ya es estar en el aire, y la pose que se ve antes del golpe es
la del slide. Además, mientras el golpe manda, el maniquí **no se endereza** — la capa del slide no
corre durante el override, así que la orientación contra el muro se sostiene aparte
(`_hold_wall_slide_orientation`). Sin eso el personaje se despegaba visualmente de la pared al pegar.

La condición es la misma que enciende la pose contra la pared (contacto, no slide), y es la misma que
recorta el combo aéreo desde el muro — ver [[Wall Slide y Wall Jump]].

## Arma en mano: reparentada al hueso real

El maniqui empuña el arma **de verdad**, no una copia: `PlayerAnimationController` crea en runtime un `BoneAttachment3D` sobre el hueso `hand_r` del esqueleto UAL y **reparenta** (no duplica) los nodos del grupo `hand_attachment_payload` de cada arma — el mesh (`BladeMesh` de la Espada; `HandleMesh`+`HeadMesh` del Mazo), su `BladeHitbox` y el `SweetSpotIndicator`, juntos. `Hand/Pivot` (el swing procedural) queda vacío como percha: sigue corriendo pero ya no mueve nada visible ni el hitbox, que ahora vive colgado del hueso y sigue la animación real. Lo que se ve es lo que golpea — sin desincronía entre el arma visible y el volumen que hace daño. Los aros del sweet spot viajan con el mismo payload y este sigue la visibilidad del arma activa (slot X/Y).

Mismo mecanismo en el enemigo (ver [[Animacion|el piloto de enemigos]]): `EnemyAnimationController` reparenta el `hand_attachment_payload` de cada `MeleeAttack` a su propio `BoneAttachment3D`. Knobs para acomodar el grip: `hand_bone_name`, `hand_attach_offset`, `hand_attach_rotation_degrees` (exports del controlador), pendientes de tunear mirando el juego.

## Stun (agregado post-plan)

No estaba en el plan original; espeja al [[Animacion|piloto de enemigos]]: al entrar (o extenderse) el stun se reproduce un tramo del clip y la pose final queda congelada hasta que el stun termina. Capa de prioridad máxima del controlador (gana al golpe de arma, al slide y al aire). Tramos como exports (`ground_stun_start/end`, `air_stun_start/end`), pendientes de tunear jugando.

| Momento | Clip | Tramo |
|---|---|---|
| Stun en suelo | `Zombie_Scratch` (UAL2) | 0.00–0.40 s |
| Stun en aire | `Hit_Knockback` (UAL2) | 0.15–0.25 s |

> [!important] Mismo stun que el enemigo, no el push
> El player usa exactamente los tramos del stun del enemigo (`ground_stun` / `air_stun` de `grounded_enemy_animations.tres`), no el del push. Hasta 2026-10-19 la escena pisaba `ground_stun_animation` con `Hit_Knockback` (el clip de la caida), y por eso el player se veia derribado; se quito el override. *(2026-10-19, pendiente de probar jugando)*

## Slide (pared y suelo)

Una sola capa del controlador cubre los dos slides con los mismos tres clips. La unica diferencia es la orientacion del maniqui; la pared tiene prioridad si se dan las dos condiciones.

| Momento | Clip |
|---|---|
| Entrada al slide | `Slide_Start` |
| Sostenido deslizando | `Sprint` |
| Salida del slide | `Slide_Exit` |

El loop es el **mismo `Sprint` del suelo**: contra la pared se lee como slide porque va acostado por `wall_slide_tilt_degrees`. Hubo un clip propio (`Wall_Run`, de Mixamo) y se descarto.

- **Contra la pared** ([[Wall Slide y Wall Jump]]): el maniqui rota según la dirección de la pared, no queda fijo al forward del player. Se dispara por CONTACTO (`wall_slide.can_attach`), no por el slide: la pose avisa que engancharse esta disponible antes de apretar el boton.
- **Wall run** (enganchado y corriendo mas de lo que cae, `wall_run_vertical_ratio`): suena `WallRun_During` (`animaciones/llucho/`, ciclo de 16 frames en loop) con el maniqui derecho, inclinado `wall_run_lean_degrees` y corrido `wall_run_wall_distance` hacia el muro. Inclinacion y corrimiento entran en rampa en `wall_run_enter_blend_time` (0.3 s); el crossfade del clip sigue en `blend_time` (0.15 s); el espejo del lado derecho sigue siendo instantaneo. *(2026-11-24, aprobado jugando a 0.15 s; 0.3 s pedido por Tutupa, pendiente de verlo)*
- **En el suelo** ([[Floor Slide]]): se dispara con `floor_slide.is_sliding` y el maniqui queda derecho, sin tilt ni `look_at`. Como el loop es `Sprint`, el tramo del medio se lee igual que correr: lo que distingue al slide de suelo son la entrada, la salida y la velocidad.

## Colgado del filo (agregado post-plan)

Agarrado al filo ([[Ledge Grab]], `LEDGE_HOLD`) hay capa propia, por encima del slide y debajo del
golpe. Los clips son de Blender sobre el Llucho: `animaciones/Hanging_Idle.glb` y
`animaciones/Hanging_Moving.glb`.

| Momento | Clip |
|---|---|
| Agarrado y quieto | `Hanging_Idle` en loop |
| Shimmy hacia la derecha del personaje | `Hanging_Moving` |
| Shimmy hacia la izquierda | `Hanging_Moving_Mirror`, el espejo que se arma en runtime |

- **Encara la pared.** Solo gira el `Visual`, igual que el wall slide: el encare de gameplay no se toca.
- **El espejo** no intercambia los tracks `_l`/`_r`: refleja la pose entera en el plano X = 0 del
  esqueleto y la vuelve a pasar a local (`_mirrored_animation`). Se arma al cargar.
- **El shimmy repite un tramo**, no el clip entero: lo de antes de `ledge_shimmy_loop_start` es la
  entrada desde el cuelgue quieto y se ve una vez. Cambiar de lado salta al mismo segundo del otro clip.
- **Manos al filo, pies a la pared** *(pendiente de probar)*: `LedgeHangLimbIK` (`player/ledge_hang_limb_ik.gd`) es un IK de
  dos huesos por extremidad que corre despues del clip. Cada mano va al punto del filo mas cercano a
  donde la puso el clip, y cada pie a la pared que tiene enfrente; codo y rodilla doblan como en el
  clip. Un golpe o un stun colgado lo apagan.
- **Posicion del cuerpo**: `ledge_hang_visual_drop` lo baja (quieto y shimmy) y
  `ledge_hang_visual_wall_offset` lo acerca a la pared solo quieto. Son visuales: la capsula sigue en
  la pose de agarre.

Como se exportan estos clips desde Blender: [[Blender Pipeline#Clips del player]].

Knobs en el `AnimationController`: `ledge_shimmy_clip_goes_right`, `ledge_shimmy_loop_start/end`,
`ledge_shimmy_min_speed`, `ledge_hang_orientation_blend_time`, `ledge_hang_visual_drop`,
`ledge_hang_visual_wall_offset`, `ledge_hang_limb_ik`, `ledge_hand_offset`, `ledge_foot_wall_gap`.

## Relacionado

- [[Animacion]]
- [[Animacion Espada]]
- [[Animacion Mazo]]
- [[Combate]]
- [[Traversal]]
- [[Ledge Grab]]

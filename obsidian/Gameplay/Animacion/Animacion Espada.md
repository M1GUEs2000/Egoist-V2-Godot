---
title: Animacion Espada
tags:
  - egoist
  - gameplay
  - animacion
  - combate
status: active
system_status: E2
hito: H1
---

# Animacion Espada

> [!warning] Solo suenan los clips de `combat_clips` (2026-12-15)
> Los clips placeholder de UAL siguen apagados desde 2026-10-28: ese golpe lo dibuja la
> [[Slash Card]], con la hoja recorriendola (ver [[Combate#De donde sale el arco de un golpe]]).
> `PlayerAnimationController` volvio a conectar `visual_clip_started`, pero solo reproduce los clips
> listados en su export `combat_clips` (en `player.tscn`, nodo `AnimationController`). Hoy es solo
> `Sword_Ground_Combo`; una animacion nueva entra sumando su nombre ahi.
> - Mientras suena uno de esos clips la espada **se queda en la mano** (no se presta a la carta), asi
>   que la hoja y su hitbox siguen a la animacion. La carta se sigue dibujando.
> - Al terminar el tramo, si la cadena sigue viva (ventana de encadene), la pose queda en el ultimo
>   frame; si la cadena se cierra vuelve la locomocion. Un paso con clip fuera de la lista suelta la pose.
> - Mientras suena un clip de `combat_clips` la espada cuelga del hueso `weapon_r`, igual que en
>   Blender (`animaciones combos.blend`: la espada es hija de `weapon_r`, hijo de `root`, y la mano lo
>   sigue por IK + Copy Rotation). El hueso esta agregado a mano al `Skeleton3D` de `player.tscn` y el
>   clip lo trae animado. Su agarre es `weapon_bone_attach_offset` / `_rotation_degrees` del
>   `AnimationController`. Fuera de esos clips vuelve a `hand_r` con `hand_attach_*`, copiado del
>   mismo `.blend` (con el viejo (0, 180, 0) la hoja salia girada 180° sobre su eje).
> - *(2026-12-16)* Los dos agarres se sacan de Blender como la matriz de `EspadaVerde` relativa a la
>   cabeza del hueso (`weapon_r` u `hand_r`, el `parent_bone` cuelga de la COLA), pasada por la
>   conversion Z-up -> Y-up y por `BladeMesh` + `EspadaVerde` de `sword.tscn`. Los `Transform3D` del
>   `.tscn` estan escritos por **filas**: leidos por columnas la hoja salia girada (fue el bug del
>   primer X X X). Valores vigentes: `weapon_r` (0.00247, 0.06543, 0.05649) / (-24.561, 67.278,
>   -8.099); `hand_r` rotacion (-21.8, -13.51, -3.27).
> - *(2026-12-16)* Mientras la espada cuelga de `weapon_r`, la mano derecha la **sigue por IK**
>   (`WeaponGripHandIK`, mismo solver que el cuelgue al filo), como el IK + Copy Rotation del rig de
>   Blender. En los keys el clip ya los trae juntos, pero el X X X tiene giros de hasta 130° en un
>   frame y entre keys Godot interpola el brazo y el hueso suelto por separado: sin el IK la mano se
>   despegaba hasta 110° de la hoja. Knobs `weapon_grip_hand_ik` / `_blend_time` del
>   `AnimationController`.
> - **Exportar un clip de combate desde Blender:** la accion de trabajo (la que tiene `weapon_r`), no
>   una horneada solo con los huesos que deforman. El `.glb` lleva la raiz renombrada a `Armature`, la
>   animacion con el nombre del clip y SOLO los huesos del cuerpo mas `weapon_r`: sin pistas de
>   `poncho_*` ni `brazo_rojo_*`, que los mueven el overlay de ropa y la capa del Brazo.
> - `begin_maintain_animation` sigue sin congelar nada.
> Los nombres de clip de los demas `AttackClip` siguen en los `.tres` porque eligen la card
> (`slash_by_clip`).

Clips UAL para el combate de [[Espada]] sobre el player. Implementado: `sword.gd` emite `visual_clip_started` (señal de `WeaponBase.play_visual_clip`) al arrancar cada golpe y `PlayerAnimationController` reproduce el tramo en el maniqui, escalado a la duracion mecanica del golpe (`swing_time` / `charged_dash_duration`). Los swings por quaternion en `Hand` siguen siendo el motor de hitboxes: la animacion es solo visual. Ver [[Player]] para locomocion/salto/slide.

Clips en `assets/animations/Universal Animation Library 2[Standard]/.../Unreal-Godot/UAL2_Standard.glb`, nombres verificados contra el JSON del `.glb` (no inventados).

## Clips usados

| Clip | Duración |
|---|---|
| `Sword_Regular_A` | 0.433 s |
| `Sword_Regular_B` | 0.533 s |
| `Sword_Regular_C` | 2.00 s |
| `Sword_Dash` | 1.567 s |
| `Sword_Heavy_Combo` | 4.333 s (se usa por tramos) |
| `Sword_Lunge` | 0.30 s — hecho por Tutupa en Blender, ver abajo |
| `Sword_Stab_Idle` | 1.50 s, loop — idle con espada hecho por Tutupa; importado (`animaciones/Sword_Stab_Idle.glb`, loop por `_subresources` del `.import`), **todavía sin asignar** |

> [!note] `Sword_Lunge` (2026-10-09)
> Animado sobre el Llucho en `Documents/Blender/Arbol_Anime/Tipejo llucho pruebas.blend` (acción `Sword_Lunge`, 30 fps) y exportado a `animaciones/Sword_Lunge.glb`. `PlayerAnimationController` lo copia a la librería del maniquí por `CUSTOM_ANIMATION_SOURCES`, igual que `Sword_Launcher`.
> Para que la copia funcione, el export lleva el armature renombrado a `Armature` (las rutas de track tienen que ser `Armature/Skeleton3D:<hueso>`) y **solo los 65 huesos UAL**: se le quitan del `.glb` los canales `poncho_*` y `brazo_rojo_*`, para que la ropa siga con sus overlays y el brazo rojo con `BrazoIdlePlayer`.
> Todavía no tiene slash card: `slash_by_clip` no la mapea.

> [!warning]
> `Sword_Regular_A_Rec` / `Sword_Regular_B_Rec` (clips de recuperación) existen en UAL2 pero no están pedidos en este plan — quedan disponibles si el combo terrestre necesita un respiro entre golpes mas adelante.

## Combo terrestre (tap)

Cuatro pasos con rama de espera que reemplaza los pasos 3-4, declarados en `sword_ground_combo.tres` (ver [[Espada]] para la descripción de diseño: swing, swing, estocada/vuelta).

| Input | Secuencia de clips |
|---|---|
| X X X (sin espera) | `Sword_Ground_Combo` — frames 4-11, 11-20, y el tercer press son dos golpes: 20-25 y 25-31 (`auto_advance`) |
| X X X X | Lo de arriba y el cuarto golpe sigue con `Sword_Dash` (estocada) |
| Tap tap (espera) tap tap | Los dos primeros con `Sword_Ground_Combo`; la rama de espera sigue con `Sword_Regular_A` / `Sword_Dash` |

`Sword_Ground_Combo` *(2026-12-15)* lo animó Tutupa en Blender (`animaciones combos.blend`, acción
`Sword_Ground_Combo`, 30 fps) y se exporta según [[Blender Pipeline#Clips del player]]. Cada paso
incluye su respiro (10-11 y 18-20): el clip se pausa en el último frame del respiro mientras espera
el siguiente input dentro de `chain_window`, y si no llega vuelve a idle. Los `speed_bonus` de esos
tramos están puestos para que se reproduzcan a la velocidad animada.

## Combo aereo (tap)

Espejo del terrestre: diagonales con A/B, vueltas de la rama espera con C y el hachazo vertical con el mismo tramo aereo de `Sword_Heavy_Combo` que la Y cargada.

| Input | Secuencia de clips |
|---|---|
| X X X (sin espera) | `Sword_Regular_A`, `Sword_Regular_B`, `Sword_Heavy_Combo` 2.40-2.70 s |
| X (espera) X X | `Sword_Regular_A`, `Sword_Regular_C`, `Sword_Regular_C` |
| X X (espera) X (plunge) | Mismos clips que X X X: el plunge reusa el hachazo (`Sword_Heavy_Combo` 2.40-2.70 s), sin clip propio. |

## Cargados

| Move | Clip / tramo |
|---|---|
| X cargado (piso, aire y aire sweet — dash ofensivo) | `Sword_Lunge` completo (antes `Sword_Dash` de 0.30 a 0.50 s) |
| Y cargado en piso (launcher) | `Sword_Heavy_Combo` de 0.90 a 1.30 s |
| Y cargado en aire | `Sword_Heavy_Combo` de 2.40 a 2.70 s |

## Estela de la hoja

El arco que deja la hoja al golpear tiene nodo propio: [[Trail]]. Lo que importa desde acá es que la
estela **sale del hueso `hand_r`**, o sea del mismo clip que reproduce este documento, y que la
prende y apaga la ventana de daño del golpe — no hay un segundo lugar donde el arco pueda
desincronizarse de la animación.

## H3

> [!note] Adelantado en parte (2026-10-08)
> Tutupa pidio probar la card antes de H3: ver [[Slash Card]]. El coste de "alinear a mano golpe por
> golpe" se bajo asignando la card por **animacion** (`slash_by_clip`), no por golpe.

Cambiar la estela procedural por una **slash card**: mesh de arco autorado con UV espejada y textura
channel-packed, compuesta en capas base / highlight / support.

Es el intercambio inverso al de hoy, y ninguno de los dos es mejor en abstracto:

| | Estela procedural (hoy, H1) | Slash card (H3) |
|---|---|---|
| De donde sale la forma | El recorrido real del hueso | Un mesh autorado |
| Alineacion con la animacion | Gratis, es la animacion misma | **A mano**, golpe por golpe |
| Libertad para dirigir el corte | Ninguna: si la animacion es fea, la estela es fea | Total, no queda atada al arma |
| Coste de un gesto nuevo | Cero | Autorar y alinear |

Espera a H3 a proposito: la card recien se paga cuando existan los ataques de Espada hechos en
Blender y haya animacion final que valga la pena alinear. Antes de eso la sincronia vale mas que el
control, con cuatro gestos por dos tramos y el dano ya saliendo del `AttackClip`.

De las capas del marco, la que mas se nota y hoy **no existe** es el **highlight**: mas chico que la
base, mas brillante y con el taper agresivo que corresponde a una espada (el Mazo pediria uno romo).
Sobre lo que ya esta es una segunda tira mas delgada con su propio gradiente. El `base_fade` del
tuning de hoy es un sustituto pobre de esa capa. La capa de **impacto** ya tiene donde vivir:
`VfxInjector.spawn_impact`, que `WeaponBase` llama al conectar.

## Relacionado

- [[Player]]
- [[Animacion]]
- [[Espada]]
- [[Combate]]
- [[Animacion Mazo]]

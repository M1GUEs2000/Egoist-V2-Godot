---
title: Personaje y Mascara
tags:
  - egoist
  - arte
  - personaje
status: planned
hito: H3
---

# Personaje y Mascara

La mascara es el primer modelo final del proyecto: logo, mecanica y narrativa.

## Mascara

- 1k-2k tris.
- Textura 512.
- Material propio con grietas progresivas.
- Grietas ligadas a flags de decisiones en H5.

## Jugador

Target: 8k-15k tris, textura 2048, pelo en mechones rigidos, rig compatible con retarget.

### El Egoista en el juego *(2026-09-30, "Llucho")*

Exportado de `Documents/Blender/Arbol_Anime/Tipejo llucho pruebas.blend` (coleccion `Rig_Llucho`,
fuera del repo) a `assets/models/characters/SK_Egoista_Llucho.glb`. Todo skineado al mismo esqueleto:

| Pieza | Archivo en Godot | Material |
|---|---|---|
| Cuerpo (`Mannequin`) | `SK_Egoista_Llucho_mesh.res` | `M_SK_Egoista_Llucho.tres`; normales toon horneadas en Blender (modifier "Toon Normales", mascara `toon_lit`) |
| Poncho | `SK_Egoista_Llucho_Poncho_mesh.res` | `M_SK_Egoista_Llucho_Ropa.tres` |
| Hombrera | `SK_Egoista_Llucho_Hombrera_mesh.res` | `M_SK_Egoista_Llucho_Ropa.tres` |
| Brazo rojo (muñon + antebrazo) | `SK_Egoista_Llucho_Brazo_mesh.res` | `M_SK_Egoista_Llucho_Brazo.tres`, emision magenta propia (grupo `emision_propia`) |

Skin compartido: `SK_Egoista_Llucho_skin.tres` (binds por nombre).

**Huesos propios, al final del esqueleto** (los 65 de UAL conservan indice y rotacion de reposo):

- `brazo_rojo_hombro` (hijo de `spine_03`, sale del omoplato izquierdo) → `brazo_rojo_codo` →
  `brazo_rojo_puno`. El muñon va 100% al hombro; el antebrazo al codo, mezclando con el puño en la muñeca.
- `poncho_back_{1..4}_{1,2}`: cadenas de los flecos de atras, hijas de `spine_01`. Su movimiento es
  fisica **horneada** en Blender (accion `Sprint_Poncho`: el `Sprint` de UAL1 corriendo a 10 m/s con
  gravedad, arrastre del aire y aleteo), guardada en `animaciones/Poncho_Sprint.tres`.
  `PlayerAnimationController.cloth_overlays` suma esos tracks al clip `Sprint` al importarlo; en los
  clips sin overlay los flecos vuelven a reposo (`_rest_cloth_bones`). Aprobado jugando *(2026-09-30)*.

**Brazo: idle y agarre.** `BrazoIdlePlayer` (segundo AnimationPlayer bajo `UAL2_Standard`, despues del
principal) loopea `BrazoRojo_Idle`. `ArmShoulder` cuelga de `BrazoAttachment` (hueso `spine_03`) con el
rest de `brazo_rojo_hombro`, y `%ArmForearm` con el rest de `brazo_rojo_codo`; `PlayerArmForearm` los
mueve igual que antes y `PlayerArmBoneDriver` (SkeletonModifier3D) copia esos nodos a los huesos
mientras el brazo esta fuera de su pose (`is_driving()`). Pegado y quieto, manda el idle.
`fist_reach` = 0.3515 (codo → punta del puño).

**Para reexportar:** armature y meshes a origen, `pose_position = REST`, glTF con skins y modifiers
aplicados, sin animaciones. Despues copiar rests al `Skeleton3D` de `player.tscn` (orden viejo + nuevos
al final) y regrabar las mallas y el skin desde el `.glb`.

Los archivos del modelo anterior (`SK_Egoista.glb`, `SK_Egoista_mesh.res`, `SM_Brazo*`,
`SM_Antebrazo_mesh.res`, `M_SK_Egoista.tres`, `M_SM_Brazo.tres`) ya no los usa `player.tscn`.

**El rig es el de UAL con articulaciones propias.** Los 65 huesos tienen el mismo orden y la misma
rotacion de reposo que `UAL2_Standard`, asi que todas las animaciones de [[Player]] corren sin
retarget (son de rotacion, salvo la posicion de `pelvis`). Lo que cambia es la POSICION de cada
articulacion, que sigue las proporciones del modelo. Por eso el `Skeleton3D` y el `Skin` embebidos
en `player.tscn` llevan los rests y bind poses de este modelo, no los de UAL. Dedos fusionados en
`hand_l`/`hand_r`: las manos son rigidas.

**Para reexportar** (Blender, sobre `Egoista_v2.blend`):

1. Los pesos que trae Tripo no sirven: el cuerpo se pesa automatico contra su propio esqueleto, sin
   deformar `root`, twists ni dedos.
2. Se lleva a la T-pose de UAL alineando la direccion de cada hueso, y se hornea la pose.
3. El esqueleto de export es una copia del de UAL con cada hueso trasladado a la articulacion del
   modelo, sin tocar orientacion ni roll. `head` del modelo se llama `Head` en UAL.
4. En Godot: extraer malla y skin del `.glb` y copiar rests y bind poses al `Skeleton3D`/`Skin` de
   `player.tscn`, sin tocar las rotaciones.

## Relacionado

- [[Historia]]
- [[Blender Pipeline]]
- [[Player]]
- [[Brazo]]


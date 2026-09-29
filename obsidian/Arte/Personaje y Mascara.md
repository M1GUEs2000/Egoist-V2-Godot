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

### El Egoista en el juego *(2026-09-29)*

Modelo de Tripo en `assets/models/characters/SK_Egoista.glb`. Fuente editable:
`Documents/Blender/Arbol_Anime/Egoista_v2.blend` (fuera del repo).

| Pieza | Archivo en Godot | Detalle |
|---|---|---|
| Cuerpo | `SK_Egoista_mesh.res` + `M_SK_Egoista.tres` | 7.9k tris, atlas 512 (basecolor/normal/rm); el `pixel_toon` solo usa el albedo |
| Muñon del brazo rojo | `SM_Brazo_mesh.res` | Del hombro al codo |
| Antebrazo del brazo rojo | `SM_Antebrazo_mesh.res` | Del codo al puño; es la punta de la cuerda (ver [[Brazo#Como se ve: muñon, antebrazo y cuerda]]) |

Las dos piezas del brazo usan `M_SM_Brazo.tres`: el mismo atlas del cuerpo con emision magenta propia
(grupo `emision_propia`). Cuelgan de `BrazoAttachment` (hueso `clavicle_l`) → `ArmShoulder`.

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


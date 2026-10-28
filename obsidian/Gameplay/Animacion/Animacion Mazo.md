---
title: Animacion Mazo
tags:
  - egoist
  - gameplay
  - animacion
  - combate
  - legacy
status: legacy
system_status: E1
hito: H1
---

> [!warning] Legacy *(2026-10-28)*
> El [[Mazo]] salio del juego. Nota historica.

# Animacion Mazo

Clips UAL para el combate de [[Mazo]] sobre el player. Ver [[Player]] para locomocion/salto/slide.

El Mazo no tiene clips propios: todo sale de tramos de `Sword_Heavy_Combo` (la misma clip que usa
[[Animacion Espada]] para los cargados), duracion total 4.333 s.

**Los tramos son datos, no constantes del script.** Cada golpe declara el suyo en el `AttackClip` de
su paso, dentro de los `AttackSequence` de `data/weapons/mace/attacks/`; `PlayerAnimationController`
los reproduce escalados a la duracion mecanica que resuelve el runner. Cambiar un recorte es abrir
el `.tres`, no tocar `mace.gd`. Ver [[Contrato AttackClip]].

## Combo terrestre (tap)

Tres pasos, y una rama por espera que cuelga del paso 2 y lo lleva a cinco. Ver [[Mazo]] para la
descripcion de diseño (swing, swing, smash AOE).

| Input | Tramos de `Sword_Heavy_Combo` |
|---|---|
| Tap tap tap (sin espera) | 0.00–0.70 s → 1.50–2.10 s → 2.10 s hasta el final |
| Tap tap (espera) tap tap | 0.00–0.70 s → 1.50–2.10 s → 2.10–3.10 s → 2.10–3.10 s → 2.10 s hasta el final |

Los dos smashes intermedios de la rama comparten el tramo corto 2.10–3.10 y el finisher remata con
2.10–final: son dos `AttackStep` distintos con el mismo recorte, no un paso repetido, porque cada uno
se gana con su propio tap.

## Cargados

| Move | Tramo de `Sword_Heavy_Combo` |
|---|---|
| X cargado en piso (vueltas por nivel) | 1.30–2.00 s, un paso por vuelta |
| X cargado en aire | 2.40–2.70 s; la vuelta congelante del sweet spot reusa 1.30–2.00 |
| Y cargado en piso | 0.90–1.30 s; el shockwave del sweet spot reusa 2.10–3.10 |
| Y cargado en aire | 2.40–2.70 s la caida; 1.30–2.00 el rebote |

## Pendiente

- **El combo aereo X no tiene set propio**: reusa los dos tramos del combo terrestre (0.00–0.70 y
  1.50–2.10), asi que se ve como un combo terrestre en el aire.

## Relacionado

- [[Player]]
- [[Animacion]]
- [[Mazo]]
- [[Combate]]
- [[Animacion Espada]]

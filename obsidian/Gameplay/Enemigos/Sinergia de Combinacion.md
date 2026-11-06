---
title: Sinergia de Combinacion
aliases:
  - Sinergia
  - Mejoras por fusion
tags:
  - egoist
  - enemigo
  - ia
  - sistema
status: active
system_status: E2
hito: H2
---

# Sinergia de Combinacion

Cuando dos criaturas se fusionan ([[Ecosistema Vivo]] > las tres puertas de la fusion), el
fusionado gana mejoras segun **el cuerpo de los padres**: no es lo mismo juntar dos veloces que una
veloz con una fuerte. Diseño de Tutupa, *2026-10-28*.

## Mejoras

| Mejora | Que hace | Estado |
|---|---|---|
| Vida | % mas de vida maxima | Implementada |
| Velocidad | % mas de velocidad de ataque (los mismos tiempos que escala el nivel: windup, pasos, recovery, cooldown, lunge, tiro, slam) | Implementada |
| Armadura | % menos de dano recibido | Implementada |
| Dano | % mas de dano en todos sus golpes (espada, proyectil, slam, agarre) | Implementada |
| Convertirse en enemigo especial | — | Pendiente, sin foco |
| Brazo o pierna extra | — | Pendiente, sin foco |

Que tipo aporta que (idea de partida): **vida** todas, la veloz menos que la intermedia y la
intermedia menos que la fuerte; **velocidad** solo la veloz y la intermedia; **armadura** y **dano**
solo la fuerte y la intermedia.

## Filas

Lo que gana cada pareja esta en [[Capsulas]] > "Valores por nivel": cada fusion tiene su fila ahi. Los cuatro % de
`FusionSynergy` estan en 0 y multiplicarian encima de esa tabla.

| Combinacion | Sale | Fila en la tabla |
|---|---|---|
| Fuerte + Fuerte | Fuerte | Fuerte |
| Intermedia + Fuerte | Fuerte | Fuerte con intermedia |
| Veloz + Fuerte, moneda | Veloz | Veloz + fuerte (hibrida) |
| Veloz + Fuerte, moneda | Fuerte | Fuerte + veloz (hibrida) |
| Veloz + Veloz | Veloz | Veloz |
| Veloz + Intermedia | Veloz | Veloz con intermedia |
| Intermedia + Intermedia | Intermedia | Intermedia |

## Reglas

- **El unico hibrido es veloz + fuerte** (Tutupa, 2026-11-05). La intermedia es un comodin: con una veloz sale
  veloz, con una fuerte sale fuerte, y con otra intermedia sale intermedia. Sale sin linaje.
- **Fusion imperfecta** (Tutupa): la pareja con una intermedia de otro tipo usa su fila "con intermedia", mas debil que la
  pura. *Lectura de Claude, sin confirmar:* basta una fusion con intermedia para quedar en esa fila en las fusiones siguientes
  de ese cuerpo (`Creature.level_stats`).
- **Cuerpo del fusionado**: Veloz + Fuerte tiene dos filas, y la moneda elige la fila: o sale una veloz que gana lo de
  la fuerte (dano, vida) o una fuerte que gana lo de la veloz (velocidad).
- **El linaje queda fijo** (Tutupa, 2026-10-28): cuando la moneda decide veloz+fuerte o
  fuerte+veloz, la ficha lo guarda (`Creature.synergy_lineage`). En las fusiones siguientes ya no
  hay moneda por el cuerpo ni por la fila: sale con el cuerpo y la fila de su linaje, con quien sea que se junte. Si los dos
  padres traen linajes distintos, moneda entre los dos (*lectura de Claude, sin confirmar*).
- **El nivel cuenta las fusiones**: un N2 viene de una fusion, un N3 de dos.
- **La esfera queda afuera**: no tiene filas, su pareja no gana nada y su cuerpo sale por moneda.
- Fila y linaje viven en la ficha: sobreviven a la muerte y vuelven con el cuerpo al empezar el ciclo.

## Implementacion

| Pieza | Que hace |
|---|---|
| `data/fusion_synergy.gd` (`FusionSynergy`) | Una fila: los dos cuerpos padres, el cuerpo que sale (vacio = moneda), si es `hybrid`, su `stats` y los cuatro %. |
| `data/ecology_tuning.tres` > "Sinergia de combinacion" | `fusion_synergies`: las 7 filas y las 4 tablas de `stats` (`CapsuleLevelStats`). Se tunea ahi. |
| `EcosystemPopulation._apply_synergy` | En `_fuse`: sortea la fila, elige el cuerpo, acumula los multiplicadores y deja `Creature.level_stats`. |
| `EcosystemPopulation.spawn` | Al nacer: vida × `synergy_health`, `attack_speed` × `synergy_speed`, `EnemyBase.damage_scale` y `EnemyBase.damage_reduction`. |
| `Hurtbox.receive_hit` | Multiplica el dano por `outgoing_damage_multiplier()` del atacante (y por `incoming_damage_multiplier()` del que recibe, como antes). |

La vida guardada en la ficha es la base sin sinergia: la de su nivel en las capsulas, la suma de los
padres en cuerpos sin tabla. El multiplicador se aplica al nacer. La `damage_reduction` no es la armadura de golpes de
`EnemyBase.armored` (esa corta el stun) ni la de locura (`madness_damage_armor`): se multiplican.

## Pendiente

- Enemigo especial y brazo/pierna extra.
- Mostrar las mejoras en la etiqueta de la [[Escena Prueba IA]] (hoy solo se ven la vida y el efecto).

## Relacionado

- [[Ecosistema Vivo]]
- [[Capsulas]]
- [[Escena Prueba IA]]

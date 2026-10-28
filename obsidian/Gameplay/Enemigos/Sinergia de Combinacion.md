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
system_status: E3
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

## Tabla (valores de Tutupa, 2026-10-28)

| Combinacion | Vida | Velocidad | Armadura | Dano | Total |
|---|---|---|---|---|---|
| Fuerte + Fuerte | 20 | 0 | 15 | 20 | 55 |
| Intermedia + Fuerte | 15 | 5 | 10 | 15 | 45 |
| Veloz + Fuerte → sale veloz | 10 | 10 | 5 | 15 | 40 |
| Veloz + Fuerte → sale fuerte | 5 | 20 | 5 | 10 | 40 |
| Veloz + Veloz | 5 | 25 | 0 | 5 | 35 |
| Veloz + Intermedia | 7.5 | 17.5 | 5 | 5 | 35 |
| Intermedia + Intermedia | 10 | 5 | 5 | 10 | 30 |

Los numeros se armaron en Excel partiendo de promediar el aporte de cada tipo y despues se
ajustaron a mano para balancear: la tabla manda, no el promedio.

## Reglas

- **Cuerpo del fusionado**: moneda 50/50 entre los cuerpos de los padres. Veloz + Fuerte tiene dos
  filas, y la moneda elige la fila: o sale una veloz que gana lo de la fuerte (dano, vida) o una
  fuerte que gana lo de la veloz (velocidad). En las demas parejas el resultado es el mismo salga el
  cuerpo que salga.
- **El linaje queda fijo** (Tutupa, 2026-10-28): cuando la moneda decide veloz+fuerte o
  fuerte+veloz, la ficha lo guarda (`Creature.synergy_lineage`). En las fusiones siguientes ya no
  hay moneda por el cuerpo: sale con el de su linaje. **La fila que suma sale de con quien se
  junta**: un veloz+fuerte (cuerpo veloz) con una veloz suma la fila Veloz + Veloz; con una fuerte,
  la de Veloz + Fuerte que sale veloz; con una intermedia, Veloz + Intermedia. Un fuerte+veloz con
  una fuerte suma Fuerte + Fuerte. Si los dos padres traen linajes distintos, moneda entre los dos
  (*lectura de Claude, sin confirmar*).
- **El nivel cuenta las fusiones**: un N2 viene de una fusion, un N3 de dos. Por eso en la
  [[Escena Prueba IA]] un veloz sembrado en N2 ya trae una vez la fila veloz+veloz y uno en N3 la
  trae dos veces acumulada; un N1 nace sin mejoras.
- **Se suma con el nivel**: el nivel sigue dando lo suyo ([[Ecosistema Vivo]] > velocidad de ataque
  por nivel y vida por nivel de la veloz); la sinergia multiplica encima.
- **Se acumula entre fusiones**: el fusionado hereda el promedio de lo que traian los padres y le
  suma la fila de su pareja. Dos N2 que ya tenian +25 % de velocidad dan un N3 con
  1.25 × 1.25 = +56 %. La armadura se compone sobre el golpe que queda (15 % y 15 % = 27.75 %), asi
  que nunca llega a 100 %.
- **La esfera queda afuera**: no tiene filas, su pareja no gana nada y su cuerpo sale por moneda.
- Las mejoras viven en la ficha (`Creature.synergy_*`): sobreviven a la muerte y vuelven con el
  cuerpo al empezar el ciclo.

## Implementacion

| Pieza | Que hace |
|---|---|
| `data/fusion_synergy.gd` (`FusionSynergy`) | Una fila: los dos cuerpos padres, el cuerpo que sale (vacio = moneda) y los cuatro %. |
| `data/ecology_tuning.tres` > "Sinergia de combinacion" | `fusion_synergies`: las 7 filas de la tabla. Se tunea ahi. |
| `EcosystemPopulation._apply_synergy` | En `_fuse`: sortea la fila, elige el cuerpo y acumula los multiplicadores. |
| `EcosystemPopulation.spawn` | Al nacer: vida × `synergy_health`, `attack_speed` × `synergy_speed`, `EnemyBase.damage_scale` y `EnemyBase.damage_reduction`. |
| `Hurtbox.receive_hit` | Multiplica el dano por `outgoing_damage_multiplier()` del atacante (y por `incoming_damage_multiplier()` del que recibe, como antes). |

La vida guardada en la ficha es la base sin sinergia: la fusion suma bases (en cuerpos sin vida por
nivel) y el multiplicador se aplica al nacer. La `damage_reduction` no es la armadura de golpes de
`EnemyBase.armored` (esa corta el stun) ni la de locura (`madness_damage_armor`): se multiplican.

## Pendiente

- Enemigo especial y brazo/pierna extra.
- Mostrar las mejoras en la etiqueta de la [[Escena Prueba IA]] (hoy solo se ven la vida y el efecto).

## Relacionado

- [[Ecosistema Vivo]]
- [[Capsulas]]
- [[Escena Prueba IA]]

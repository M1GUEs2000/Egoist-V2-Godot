---
title: Brazo
tags:
  - egoist
  - gameplay
  - sistema
  - brazo
status: active
system_status: E3
hito: H2
---

# Brazo

Habilidad permanente del jugador. No es un arma nueva, no ocupa los slots X/Y y no compite con [[Espada]], [[Mazo]], [[Dagas]] ni [[Punos]]. Vive encima del loadout: el jugador siempre puede usar el brazo tenga el arma que tenga.

El brazo aumenta las opciones de [[Combate]] y [[Traversal]]: en combate da control, aire y respiro; en plataformeo permite agarrarse a puntos o cosas para estabilizar rutas rapidas.

## Fantasia

El jugador tiene un brazo/puño remoto. Al activarlo, el puño se proyecta o se teletransporta hacia el objetivo pasivo marcado, pega o se engancha, y vuelve.

No es un disparo de arma tradicional. La palabra "disparo" describe la accion de mandar el puño a distancia.

## Reglas base

- Siempre disponible como habilidad del personaje.
- Input propuesto: gatillo izquierdo.
- Usa su propio lock-on pasivo, separado del lock-on de combos.
- El lock-on del brazo marca hacia donde el jugador mira/apunta, pero no arrastra al jugador ni altera su movimiento base.
- No reemplaza el lock-on actual de combate: lo complementa.
- Puede costar meter en usos cargados, extensiones o efectos fuertes.
- Debe sentirse como una herramienta de control y respiracion, no como otra arma del roster.

## Subnodos

| Nota | Cubre |
|---|---|
| [[brazo-combate|Brazo Combate]] | Uso para mantener enemigos en aire, extender ventanas y controlar caos. |
| [[brazo-traversal|Brazo Traversal]] | Uso para agarres, estabilizacion y pseudo checkpoints en plataformeo. |

## Decisiones abiertas

- Si el uso basico de combate es gratis y solo el cargado cuesta meter (hoy: gratis, sin
  cargado implementado todavia).
- Si el brazo puede agarrar objetos golpeables genericos o puntos de agarre puros ademas de
  los bloques de dash (hoy: solo bloques verdes de [[Bloques|traversal]]).

## Pendiente: tres tipos de brazo

Diseño nuevo (2026-08-04): el Brazo va a tener tres variantes de golpe, cada una con su propio
`AttackSequence` y su propio tuning (usos/cargas, cadencia, daño, todo independiente):

- **Brazo normal** — IMPLEMENTADO. Tap por tap, ver [[brazo-combate|Brazo Combate]].
- **Brazo burst** — pendiente de especificar.
- **Brazo fuerte** — pendiente de especificar. Empuja hacia arriba (launcher).

## Estado Godot

- Implementado: combate (tap sobre el target del lock-on pasivo) y traversal (teletransporte +
  activacion de bloques de dash verdes). Ver [[brazo-combate|Brazo Combate]] y
  [[brazo-traversal|Brazo Traversal]].
- Entro en H1, adelantado respecto al roadmap original que lo preveia para H2.
- Nace como sistema propio del player (`PlayerArm` + `ArmTuning`), no como `WeaponBase`.
- El objetivo pasivo prioriza combate: si hay un enemigo en el cono de mira/lock, el tap le
  pega; si no, marca el bloque de dash mas cercano en su propio cono/rango de traversal. El
  lock-on pasivo del brazo (punto morado, `ArmMarker`) es el mismo para ambos casos.
- Golpe con reaccion propia sobre el movimiento de los dos cuerpos: cada paso del `AttackSequence`
  del tap declara su propio `Mover` (`AttackStep.movement`, mismo modelo que la Espada), que
  resuelve tanto el recorrido como el hang (`float_duration`/`float_fall_scale`). Ya NO existe un
  floater universal aparte del Brazo (`Player.register_arm_air_hit` se borro). Ver
  [[brazo-combate|Brazo Combate]] y [[Plan Autoridad Vertical]].
- Solo esta implementado el **brazo normal** (tap por tap). **Brazo burst** y **brazo fuerte**
  (launcher) estan pendientes de especificar — ver mas abajo.

## Relacionado

- [[brazo-combate|Brazo Combate]]
- [[brazo-traversal|Brazo Traversal]]
- [[Combate]]
- [[Traversal]]
- [[Lock On]]
- [[Meter]]
- [[hitos]]

---
title: Input Feel
tags:
  - egoist
  - gameplay
  - sistema
  - combate
status: active
system_status: E3
hito: H1
---

# Input Feel

Reglas que definen la respuesta del combate.

## Reglas

- Buffer: 0.15s.
- Hold threshold: 0.18s.
- Tap al presionar, salvo que una accion use carga exclusiva.
- Dodge cancela casi todo.
- Ataques se encadenan por ventanas definidas.
- **El buffer tambien vale para el combo**: un tap que llega en los ultimos `input_buffer_time`
  (0.15s, `PlayerTuning`) del golpe en curso ya encola el siguiente, sin esperar a que abra la
  `chain_window`. Machacar X saca el combo entero (3 o 4 golpes) sin huecos. Un tap mas temprano,
  al principio del swing, se sigue ignorando. El tap bufferizado cuenta como espera 0: la rama
  "espera" solo sale pausando de verdad. *(2026-10-20, aprobado jugando)*

## Niveles de carga

Cruzar el hold threshold ya es carga nivel 1. Cada arma decide si hay mas niveles
sostiendo: el Mazo suma uno por cada `charge_level_step` extra (hasta
`max_charge_level`), la Espada ignora el nivel y solo distingue tap/cargado.

El nivel se resuelve **al disparar el hold**, no al presionar: `InputBuffer.held_duration()`
deja de contar en ese instante. Si el cargado sale bufferizado (soltar mid-swing, regla del
buffer), el arma lee lo que el jugador sostuvo de verdad y no los hasta 0.15s extra que
tardo en ejecutarse — si no, soltar al ras de un umbral regalaba un nivel segun que tan
ocupado estuviera el player.

## Verificacion

Estado **E4**: feel aprobado por Tutupa jugando (2026-08-27). Buffer, hold threshold y ventanas
de encadenado quedaron validados en el motor, no solo en teoria.

Baja a **E2** el 2026-10-20 por el buffer de taps del combo (`AttackSequenceRunner.try_queue_combo`):
antes un tap a mitad del swing se tragaba en silencio y el combo solo avanzaba con un tap dentro de
la ventana, lo que con machaque se sentia lento. Tutupa aprobo el buffer jugando el 2026-10-20:
sube a **E3**.

## Decidido

- Los cargados usan `press_then_charge`: el tap sale en el press y el cargado al soltar,
  sin tap+hold doble. Ya en uso en `PlayerCombat._on_press`.

## Relacionado

- [[Combate]]
- [[Espada]]
- [[Mazo]]


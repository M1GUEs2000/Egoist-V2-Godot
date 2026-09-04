---
title: Plataformas Moviles
tags:
  - egoist
  - gameplay
  - sistema
  - traversal
status: active
system_status: E1
hito: H1
---

# Plataformas Moviles

Las dos capas de movimiento de [[Plataformas]]: el **viaje** (`enable_move`) y el **giro** (`enable_spin`). Se prenden por separado y se combinan. `MovingPlatform` (`world/moving_platform.tscn`) es el preset con el viaje ya encendido.

Lo compartido —tamaño, activación por el Brazo, mundo, brillo y partículas— vive en [[Plataformas]].

## Se tunea en tiempo, no en velocidad

Las dos capas se escriben en **segundos** y la velocidad sale sola. Alargar la distancia no acelera la plataforma: la hace ir más rápido para llegar igual de tarde, y cambiar el ángulo no cambia cuánto dura el gesto.

Esa es la gracia de que compartan unidad: se sincronizan mirando dos números. Con `trip_duration` y `spin_duration` en 5, la plataforma cruza su tramo y completa su vuelta en el mismo lapso, sin importar cuántos metros ni cuántos grados haya elegido cada uno.

Los seis knobs son los mismos, en el mismo orden, y significan lo mismo:

| Viaje | Giro | Qué es |
|---|---|---|
| `trip_duration` | `spin_duration` | Segundos que dura el tramo. |
| `pause_between_trips` | `spin_pause_between_turns` | Espera al terminarlo. |
| `trip_count` | `spin_turn_count` | Tramos antes de detenerse. |
| `moves_forever` | `spins_forever` | Repite indefinidamente. |
| `direction` | `spin_axis` | Eje, **local**. |
| `distance` | `spin_angle` | Tamaño del tramo. |

La duración del viaje vale sobre el recorrido **real**, con la escala del nodo incluida: una plataforma agrandada al doble recorre el doble de metros en los mismos segundos.

## Cada tramo cuenta uno

`trip_count` y `spin_turn_count` cuentan **tramos, no ciclos**: el de ida y el de vuelta por igual. En 1 la plataforma cruza y se queda en la otra punta; en 2 va y vuelve; en 3 va, vuelve y se va de nuevo. Un número impar la deja del otro lado, uno par en su origen. Lo mismo con las vueltas del giro.

## Viaje

`direction` es el eje **local** del recorrido y su magnitud no altera la distancia; `distance` son los metros hasta el extremo. La línea turquesa y las cruces de sus extremos se dibujan solo en el editor (`show_trajectory`).

## Giro

`spin_axis` es el eje **local**, medido desde la orientación de nacimiento: `(0,1,0)` es el tornamesa horizontal y `(1,0,0)` la vuelca como una rueda. En una plataforma ya rotada en el nivel, el eje que hace de tornamesa no es el mismo que en una sin rotar.

`spin_angle` son los **cuatro cuartos de vuelta** (90, 180, 270, 360) y nada más: una plataforma detenida en un ángulo arbitrario no se lee como nada, y los cuartos son las poses que el jugador reconoce sin pensarlas. Con la vuelta entera y sin pausa el corte no se ve, y la plataforma es un tornamesa continuo.

| Export | Función |
|---|---|
| `spin_reversed` | Invierte el sentido. La duración nunca es negativa, así que el lado es un interruptor aparte. |
| `spin_returns` | Deshace la vuelta en sentido contrario, como el viaje que vuelve por donde vino. Apagado sigue siempre para el mismo lado. |
| `spin_carries_rider` | El pasajero hereda la tangencial del giro al saltar. |

## Momentum de salto

Mientras el jugador está apoyado, `Player` guarda la velocidad de la plataforma y un salto de suelo la conserva como componente aéreo, sumada al impulso propio.

Se pide **por punto** (`velocity_at`): un tornamesa lanza distinto en el borde que en el eje, y esa diferencia es lo que lo hace valer como plataforma en vez de como decorado que gira. La velocidad heredada no pasa por `Player.clamp_max_speed()` — una plataforma puede lanzar al jugador a su velocidad real.

La transferencia la controla `Player` y se aplica una sola vez; `CharacterBody3D` no agrega velocidad automáticamente al abandonar la plataforma.

## Viajar colgado

Un `ArmGrabPoint` montado sobre la plataforma —el mismo que puede hacerle de interruptor pegado— te lleva **colgando**: el cuelgue sigue al nodo, así que el cuerpo viaja rezagado y meciéndose. El motor y sus knobs viven en [[brazo-interactuables|Interactuables del Brazo]].

Mientras te lleva, la cámara encuadra el viaje: el yaw se planta a 30 grados en diagonal contra el rumbo de la plataforma. El stick sigue vivo — tocarlo mueve la cámara y reinicia una espera de 1 segundo, y recién pasada esa espera vuelve sola al encuadre. Con la plataforma pausada el encuadre no aplica nada. Ver [[Camara]].

## Relacionado

- [[Plataformas]]
- [[Plataformas Caedizas]]
- [[Ledge Grab]] — sus filos no son agarrables: el agarre congela un punto y esto se mueve
- [[Movimiento Base]]
- [[Momentum y Bump]]
- [[brazo-interactuables|Interactuables del Brazo]]
- [[Camara]]
- [[Traversal]]

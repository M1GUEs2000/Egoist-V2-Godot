---
title: Plataformas Caedizas
tags:
  - egoist
  - gameplay
  - sistema
  - traversal
status: active
system_status: E1
hito: H1
---

# Plataformas Caedizas

`FallingPlatform` es un `AnimatableBody3D` reutilizable para greybox: suelo que se cae bajo los pies. Nace quieta, colisiona como `World.LAYER_WORLD` y no hace nada hasta que el jugador la pisa. Ahi **tiembla** durante `shake_duration` y recien entonces se suelta y cae.

Es la hermana de [[Plataformas Moviles]] en el mismo lugar del vocabulario —plataforma de greybox, escena propia, todo el tuning en el Inspector— pero resuelve la fantasia contraria: la movil te lleva, la caediza te apura.

## El temblor es el contrato

La ventana entre pisar y caer es lo unico que separa una trampa legible de una injusta. `shake_duration` es tiempo de reaccion, no decoracion: en 0 la plataforma se suelta en el mismo frame que la pisas y no hay nada que leer.

El temblor lo hace la **mesh, no el cuerpo**. El jugador parado encima no se sacude ni se despega del suelo mientras dura el aviso; la colision se queda quieta en su lugar. Lo que cae despues si es el cuerpo entero. Por eso subir `shake_amplitude` no empuja a nadie: es amplitud visual pura.

La amplitud **crece** durante la espera: arranca en `shake_ramp_start` de su valor y llega al maximo justo antes de soltarse. Ese crecimiento es lo que dice cuanto falta. En paralelo sube la emision de la mesh hacia `warning_color`, el amarillo de **maldicion** (`World.COLOR_TRAVERSAL_CURSE`) — la plataforma que se cae pertenece al vocabulario de lo que castiga si te quedas, no al verde del dash. El tono sale de `World`, no del `.tscn`, como toda pieza de la convencion de color.

## Volver o no volver

| Export | Funcion |
|---|---|
| `returns` | Encendido vuelve sola a su lugar; apagado se cae una sola vez y no vuelve nunca. |
| `return_delay` | Segundos entre desaparecer y volver a estar. Se ignora con `returns` apagado. |
| `return_fade` | Fundido con el que reaparece. |

Son dos piezas de nivel distintas. Con `returns` la plataforma es **ritmo**: el circuito se puede reintentar y el castigo es el tiempo de espera. Sin `returns` es un **camino que se gasta al usarlo** — el puente de un solo uso, la ruta que deja de existir detras tuyo.

**Reaparecer nunca atrapa.** Si al cumplirse `return_delay` el sitio sigue ocupado, el regreso se demora hasta que se despeje: volver encima de alguien lo dejaria incrustado en la plataforma. Durante el fundido ya es suelo solido — la transparencia es cortesia visual, no una ventana por la que se pueda atravesar.

Al desaparecer, el cuerpo **regresa a su lugar escondido** en vez de quedarse hundido abajo. Es lo que deja la zona de pisada —que viaja con el— donde tiene que estar para saber si el sitio quedo libre.

## Configuracion

| Export | Funcion |
|---|---|
| `shake_duration` | Segundos entre la pisada y la caida. |
| `fall_gravity` | Aceleracion de la caida, en m/s2. |
| `fall_depth` | Metros que cae antes de desaparecer. |
| `shake_amplitude` | Metros de desplazamiento de la mesh en el pico del temblor. |
| `shake_frequency` | Sacudidas por segundo. |
| `shake_ramp_start` | Fraccion de la amplitud con la que arranca el temblor. |
| `warning_color` | Color del aviso. Default `World.COLOR_TRAVERSAL_CURSE`. |
| `warning_energy` | Emision de la mesh en el pico del temblor. |
| `trigger_height` | Cuanto sobresale la zona de pisada por encima de la cara superior. |

`fall_gravity` es **independiente de la gravedad del jugador a proposito**: una plataforma que cae mas lento que el se le escapa hacia arriba y se puede seguir pisando un rato. Mientras cae sigue siendo un cuerpo solido, asi que `fall_depth` no es solo cuanto se ve caer — tambien es cuanto estorba abajo.

## Como se dispara

La zona de pisada es un `Area3D` armado **por codigo**, con la mascara en `World.LAYER_PLAYER`: su caja sale del mesh de la instancia, asi que una plataforma mas grande se dispara en toda su cara sin tocar nada. No se guarda en la escena (no tiene owner), igual que la guia de trayectoria de la movil.

`trigger_height` cubre el margen del snap al suelo del jugador. Muy chica y correr rapido por encima puede no dispararla.

Ademas del contacto, el nodo expone `trigger()` para que otra cosa la suelte —un interruptor, una plataforma vecina— y `restore()` para devolverla ahora mismo, aunque `returns` este apagado. El estado sale como senales: `shake_started`, `fell` y `restored`.

## Relacionado

- [[Plataformas Moviles]]
- [[Movimiento Base]]
- [[Bloques]]
- [[Colores de mundo]]
- [[Traversal]]

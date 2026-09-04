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

La capa de caída de [[Plataformas]] (`enable_fall`): suelo que se cae bajo los pies. `FallingPlatform` (`world/falling_platform.tscn`) es el preset con la caída ya encendida, y además apaga el chorro y el latido — la caediza no habla del vocabulario del dash, su única voz es el aviso amarillo.

Resuelve la fantasía contraria a [[Plataformas Moviles]]: el viaje te lleva, la caída te apura. Se pueden combinar, y ahí la caída es un hundimiento sobre el tramo que la plataforma estaba haciendo.

Lo compartido —tamaño, activación por el Brazo, mundo, brillo y partículas— vive en [[Plataformas]].

## Activación: quién la suelta

`activation` decide qué dispara la caída. Son dos piezas de nivel distintas, no dos ajustes del mismo:

| Valor | Qué es |
|---|---|
| `TOUCH` (default) | Se cae porque la pisaste. Es una **trampa**: existe por tu culpa, y no pasa nada si no vas. |
| `ALWAYS` | Se cae sola, la toques o no. Es un **reloj**. |

`ALWAYS` con `returns` la convierte en un **ciclo que late solo**: tiembla, cae, vuelve, y otra vez. El jugador lee el ritmo desde lejos y cruza cuando toca — la tensión pasa de reaccionar a esperar el momento. Con `returns` apagado es un puente que se derrumba al llegar.

El modo se resuelve en cada frame `IDLE`, no al restaurar, para que valga igual en el primer frame de la partida que después de cada regreso. Una plataforma apagada no se cae: la activación gobierna esta capa como a las demás.

## El temblor es el contrato

La ventana entre pisar y caer es lo único que separa una trampa legible de una injusta. `fall_delay` es tiempo de reacción, no decoración: en 0 la plataforma se suelta en el mismo frame que la pisas.

El temblor lo hace la **mesh, no el cuerpo**. El jugador parado encima no se sacude ni se despega del suelo mientras dura el aviso; la colisión se queda quieta. Lo que cae después sí es el cuerpo entero. Por eso subir `shake_amplitude` no empuja a nadie: es amplitud visual pura.

La amplitud **crece** durante la espera: arranca en `shake_ramp_start` de su valor y llega al máximo justo antes de soltarse. Ese crecimiento es lo que dice cuánto falta. En paralelo sube la emisión hacia `warning_color`, el amarillo de **maldición** (`World.COLOR_TRAVERSAL_CURSE`) — la plataforma que se cae pertenece al vocabulario de lo que castiga si te quedás, no al verde del dash. El tono sale de `World` (ver [[Colores de mundo]]).

Mientras hay aviso, ese color **pisa** al latido de encendida en vez de sumarse.

## Volver o no volver

| Export | Función |
|---|---|
| `returns` | Encendido vuelve sola; apagado se cae una sola vez y no vuelve nunca. |
| `return_delay` | Segundos entre desaparecer y volver a estar. |
| `return_fade` | Segundos del destello con el que reaparece. |

Con `returns` la plataforma es **ritmo**: el circuito se reintenta y el castigo es la espera. Sin él es un **camino que se gasta al usarlo** — el puente de un solo uso, la ruta que deja de existir detrás tuyo.

**Reaparecer nunca atrapa.** Si al cumplirse `return_delay` el sitio sigue ocupado, el regreso se demora hasta que se despeje.

Vuelve con un **destello** de `warning_color` que se apaga en `return_fade` segundos: dice "estoy de vuelta, ya se puede pisar". No es un fundido de transparencia — desde el primer frame ya es suelo sólido.

Al desaparecer el cuerpo **regresa a su lugar escondido** en vez de quedarse hundido abajo. Es lo que deja la zona de pisada —que viaja con él— donde tiene que estar para saber si el sitio quedó libre.

## Configuración

| Export | Función |
|---|---|
| `activation` | `TOUCH` espera la pisada; `ALWAYS` se cae sola. |
| `fall_delay` | Segundos entre el disparo y la caída. |
| `fall_gravity` | Aceleración de la caída, en m/s2. |
| `fall_depth` | Metros que cae antes de desaparecer. |
| `shake_amplitude` | Metros de desplazamiento de la mesh en el pico del temblor. |
| `shake_frequency` | Sacudidas por segundo. |
| `shake_ramp_start` | Fracción de la amplitud con la que arranca el temblor. |
| `warning_color` | Color del aviso. Default `World.COLOR_TRAVERSAL_CURSE`. |
| `warning_energy` | Emisión de la mesh en el pico del temblor. |
| `trigger_height` | Cuánto sobresale la zona de pisada por encima de la cara superior. |

`fall_gravity` es **independiente de la gravedad del jugador a propósito**: una plataforma que cae más lento que él se le escapa hacia arriba y se puede seguir pisando un rato. Mientras cae sigue siendo un cuerpo sólido, así que `fall_depth` no es solo cuánto se ve caer — también es cuánto estorba abajo.

## Cómo se dispara

La zona de pisada es un `Area3D` armado **por código**, con la máscara en `World.LAYER_PLAYER`: su caja sale del mesh de la instancia, así que una plataforma más grande se dispara en toda su cara. No se guarda en la escena, y solo existe si la plataforma se cae.

Con `ALWAYS` la pisada no dispara nada, pero la zona sigue viva: es la misma que decide si el sitio está despejado para reaparecer. `trigger_height` cubre el margen del snap al suelo del jugador — muy chica y correr rápido por encima puede no dispararla.

Además del contacto, el nodo expone `trigger()` para que otra cosa la suelte y `restore()` para devolverla ahora mismo, aunque `returns` esté apagado. El estado sale como señales: `shake_started`, `fell` y `restored`.

## Mundo

Vale la tabla de [[Plataformas]]. Una caediza **intermitente y con `returns`** tiene dos relojes encima —el del mundo y el del regreso— y eso se pone ilegible rápido: conviene que uno sea claramente más lento que el otro.

**Se esconde la mesh, no el cuerpo.** `WorldMembership` es dueño de la visibilidad del nodo raíz, así que la plataforma que desapareció apaga su `MeshInstance3D`: apagar el raíz se pelearía con el módulo y un switch de mundo la haría reaparecer flotando y hueca.

## Relacionado

- [[Plataformas]]
- [[Plataformas Moviles]]
- [[Ledge Grab]] — sus filos no son agarrables: el agarre congela un punto y esto se mueve
- [[World Switch]]
- [[Bloques]]
- [[Colores de mundo]]
- [[Traversal]]

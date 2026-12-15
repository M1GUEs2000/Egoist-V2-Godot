---
title: Plataformas
tags:
  - egoist
  - gameplay
  - sistema
  - traversal
status: active
system_status: E1
hito: H1
---

# Plataformas

`Platform` (`world/platform.gd`) es la plataforma de greybox del proyecto: un `AnimatableBody3D` al que se le **prenden por Inspector** las capacidades que el nivel pida. Es la misma idea que [[Bloques|TraversalBlock]] — una pieza componible en vez de una escena por comportamiento.

| Toggle | Qué le suma | Detalle |
|---|---|---|
| `enable_move` | Viaja entre su origen y `direction` * `distance`. | [[Plataformas Moviles]] |
| `enable_spin` | Gira sobre `spin_axis`. | [[Plataformas Moviles]] |
| `enable_fall` | Se cae bajo los pies después de temblar. | [[Plataformas Caedizas]] |

Las tres se combinan. `world/platform.tscn` es la pieza en blanco, con todo apagado.

## Cómo se componen

Las capas se apilan sobre **una misma posición lógica**, no se pelean por el transform:

- El **viaje** mueve el ancla.
- La **caída** es un hundimiento vertical sobre esa ancla, así que una plataforma que viaja y se cae vuelve al tramo que estaba haciendo, no al origen del recorrido.
- El **giro** solo toca la orientación.

El recorrido y el eje de giro se miden contra la orientación de nacimiento: una plataforma que gira no se arrastra su propia trayectoria consigo.

Cuando hay giro, posición y orientación se escriben **juntas**, en un solo `global_transform`. Con `sync_to_physics` activo, dos escrituras por frame se pisan entre sí.

## Tamaño

`size` (ancho X, alto Y, fondo Z) redimensiona mesh y colisión **duplicando los recursos**, de modo que el cambio es de esa instancia y no de todas las plataformas del nivel. **Cada eje en 0 conserva el suyo**: el default `(0,0,0)` deja la plataforma como viene de su escena, y se puede cambiar solo el ancho.

Todo lo que se deriva del cuerpo se recalcula solo: la zona de pisada, la caja de emisión del chorro y la altura donde nace.

## Activación por el Brazo

Por default la plataforma hace lo suyo desde el primer frame. Con un interruptor configurado nace quieta y espera: la prende cualquier [[brazo-interactuables|interactuable del Brazo]], porque lo único que escucha es su señal `interacted`.

**Configurar un interruptor ES pedir activación**: alcanza con `has_self_activation` o con un `activator` elegido; `needs_activation` es la forma explícita de pedir lo mismo. El interruptor puede viajar con ella (`has_self_activation`, el `ArmInteractable` hijo) o quedarse en el nivel (`activator`) — nunca los dos a la vez. El hijo se busca **por tipo, no por nombre**, y cuando no es el que manda se esconde; escondido tampoco se puede usar, porque `ArmInteractable.can_interact()` descarta lo invisible.

Apagada no viaja, no gira y no se cae, y **congela donde quedó**: al volver a prenderse sigue el tramo que estaba haciendo. `travel_velocity()` devuelve cero, así que no regala momentum de salto.

| Export | Función |
|---|---|
| `needs_activation` | Pide activación explícitamente. Redundante si ya hay interruptor. |
| `has_self_activation` | Manda el interactuable hijo, que viaja con ella. |
| `activator` | El `ArmInteractable` externo que la prende. |
| `interaction_toggles` | Cada uso alterna prendido/apagado. Apagado, el primer tap la prende para siempre. |
| `starts_active` | Nace prendida. |
| `time_till_start` | Segundos entre prenderse y arrancar. |
| `camera_focus_on_activate` | La cámara gira a mirarla y vuelve sola. |
| `camera_focus_travel` | Segundos de ese giro. |

`time_till_start` **congela el cuerpo entero**: no viaja, no gira y no se cae. La plataforma ya está encendida durante esa espera —brilla y echa partículas—, y ese respiro es lo que deja ver que el tap hizo efecto antes de que pase nada. Corre también cuando nace prendida por `starts_active`.

Al prenderse aparece sobre el jugador una flecha temporal (`show_activation_pointer`, `activation_pointer_duration`) que apunta a la plataforma y lo sigue: es legible aunque el objetivo esté fuera de pantalla y no secuestra la cámara. El foco de cámara queda como opción puntual, no como feedback normal.

El estado sale como señal (`activation_changed(active)`).

## Cómo se ve encendida

Encendida, la plataforma **late**: la emisión va y viene entre `glow_min_energy` y `glow_max_energy` a `glow_pulse_speed` latidos por segundo. Es una **senoide sobre `World.now()`**, el mismo reloj y la misma forma que el borde del cuerpo fuera de mundo (`WorldMembership._smoke_pulse`), así que dos plataformas prendidas laten juntas. Los dos extremos en el mismo valor dan brillo constante; **los dos en cero la dejan sin brillo**.

Prenderse y apagarse es un fundido de `glow_fade_duration` que multiplica ese latido. El brillo cuenta la ACTIVACIÓN, no el movimiento: sigue encendida durante `time_till_start` y durante las pausas.

Cuando la plataforma avisa que se cae, el aviso **pisa** al latido en vez de sumarse (ver [[Plataformas Caedizas]]): un color intermedio no significaría ninguna de las dos cosas.

Encendida echa además un chorro de partículas hacia arriba, que es cómo se lee de lejos que está viva. El emisor se arma por código y su caja de emisión sale del mesh, así que una plataforma más grande cubre toda su cara. Las motas viven en coordenadas de mundo: quedan atrás mientras viaja, y el chorro es una estela y no una columna pegada al cuerpo. En el editor emite siempre, para tunearlo sin entrar a jugar. Knobs: `emits_particles`, `particle_color`, `particle_amount`, `particle_lifetime`, `particle_speed`, `particle_size`.

`particle_color` es el **color de encendida**: lo hablan las partículas y el brillo de la mesh. El default es el verde de traversal (`World.COLOR_TRAVERSAL_DASH`), el mismo del dash, el bloque verde y la estela del sprint. Sale de `World`, no del `.tscn` (ver [[Colores de mundo]]).

Los materiales son propios de cada instancia y se arman **solo en juego**: en el editor habría que pisarle los materiales a la instancia y eso ensucia la escena guardada. El preview del editor son las partículas.

## Mundo

La escena trae un `WorldMembership` hijo, y el nodo raíz elige el mundo con la **misma tabla que la pared de pinchos** (ver `SpikeWall.world`).

| `world` | Qué hace |
|---|---|
| Ambos (default) | Existe en los dos mundos. No se quema ni cambia de colisión. |
| Vivo / Muerto | Solo es suelo en ese mundo. En el otro se vacía en cáscara y sus shapes se apagan. |
| Intermitente | Alterna vivo/muerto sola cada `blink_interval`, sin tocar el mundo de nadie. |

Intermitente se barre con **su propia onda** de world burn a `blink_burn_speed` m/s, porque la onda global del switch no la cruza nunca. `blink_start_world` elige en cuál arranca.

**La plataforma sigue funcionando fuera de mundo.** No se detiene: viaja y gira igual, apagada, y está donde tiene que estar cuando el mundo vuelve. Una móvil intermitente es un vehículo que existe a intervalos.

### El latido convive con el fuego

La mesh se viste con `world_burn.gdshader` (vía `WorldBurnPaint`), así que el brillo no vive en un `StandardMaterial3D`: va por el `extra_emission` del shader. Es lo que le permite **latir y quemarse a la vez**.

El color de la plataforma sale del material que ya tenía en su escena: el mundo decide dónde existe y cómo la cruza el fuego, no de qué color es. Lo único que se repinta al color del mundo es la **intermitente**, cada vez que voltea.

`WorldBurnPaint` **no viste lo que ya decide su propio color**: las meshes que cuelgan de un `ArmInteractable` quedan afuera. El fucsia es vocabulario del proyecto —así se reconoce lo que el Brazo puede agarrar— y no decoración de la pieza que lo lleva, así que un interruptor pegado a una plataforma se ve igual que uno en el suelo.

## Respawn de depuración

El botón de respawn (`return_to_spawn`) también resetea **todas** las plataformas: cada `Platform` lo escucha sola y llama a `reset_to_start()`, que la devuelve a su origen y orientación de nacimiento, con el tramo y el giro desde cero, de pie si se había caído y prendida o apagada según `starts_active` (con su `time_till_start`). Es el par de `EnemyRespawn` para los enemigos. Caer en una RespawnZone no las resetea.

## Relacionado

- [[Plataformas Moviles]]
- [[Plataformas Caedizas]]
- [[World Switch]]
- [[Colores de mundo]]
- [[brazo-interactuables|Interactuables del Brazo]]
- [[Traversal]]

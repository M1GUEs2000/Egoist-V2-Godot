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

`MovingPlatform` es un `AnimatableBody3D` reutilizable para greybox. Recorre una linea entre su origen y un extremo, colisiona como `World.LAYER_WORLD` y transporta al jugador como suelo movil.

## Configuracion

Cada instancia expone en el Inspector:

| Export | Funcion |
|---|---|
| `speed` | Velocidad de cada tramo, en m/s. |
| `pause_between_trips` | Espera al llegar a cada extremo, en segundos. |
| `trip_count` | Ciclos completos ida-vuelta cuando no repite. |
| `moves_forever` | Repite ida-vuelta indefinidamente. |
| `direction` | Eje local del recorrido; su magnitud no altera la distancia. |
| `distance` | Metros desde el origen hasta el extremo. |
| `show_trajectory` | Muestra u oculta la guia en el editor. |

La linea turquesa y las cruces de sus extremos se dibujan solo en el editor. En juego no se renderiza la guia.

## Interruptor del Brazo

Por default la plataforma se mueve sola desde el primer frame. Con `needs_activation` encendido nace
quieta y espera: se prende cuando el jugador usa su interruptor, que es cualquier
[[brazo-interactuables|interactuable del Brazo]] — un `ArmGrabPoint`, el bloque fucsia generico, lo
que el nivel pida. No hay nodo nuevo: la plataforma es un **consumidor de `interacted`**, tal como lo
anticipa el contrato de `ArmInteractable`.

**El interruptor puede viajar con ella o quedarse en el nivel.** Con `has_self_activation` la
plataforma usa el interactuable que trae PEGADO como hijo, que se mueve con ella; sin el, usa el
`activator` externo que se le asigne. Son dos fantasias distintas — el interruptor que te llevas
puesto y el que quedo en la otra punta — y la plataforma soporta las dos, pero una a la vez.

El hijo se busca **por tipo, no por nombre**: sirve cualquier `ArmInteractable` colgado de la
plataforma, y se puede cambiar por otro sin tocar codigo. Cuando no es el que manda **se esconde**, y
esconderlo lo apaga de verdad: `ArmInteractable.can_interact()` descarta lo invisible, asi que ni lo
marca el punto morado ni se puede usar. Si `needs_activation` esta apagado tampoco se ve — no hay
nada que prender.

| Export | Funcion |
|---|---|
| `needs_activation` | Apagado (default) se mueve sola; encendido espera el tap del Brazo. |
| `has_self_activation` | Encendido manda el interactuable hijo (viaja con ella) e ignora `activator`. |
| `activator` | El `ArmInteractable` externo que la prende. Se elige en el Inspector. |
| `interaction_toggles` | Cada uso alterna prendido/apagado. Apagado, el primer tap la prende para siempre. |
| `starts_active` | Estado inicial cuando `needs_activation` esta encendido. |
| `time_till_start` | Segundos entre prenderse y empezar a moverse. |
| `show_activation_pointer` | Al prenderse, muestra sobre el jugador una flecha temporal hacia la plataforma. |
| `activation_pointer_duration` | Cuanto dura esa flecha, en segundos. |
| `camera_focus_on_activate` | Opcional: al prenderse, la camara gira a mirarla y vuelve sola. Apagado por default. |
| `camera_focus_travel` | Segundos del giro de la camara, este la plataforma donde este. |

Prenderla **no la larga de una**: primero corre su `time_till_start`. Durante esa espera la plataforma
ya esta encendida —brilla y echa particulas—, solo no viaja todavia. Ese respiro es lo que deja ver
que el interruptor hizo efecto: sin el, el tap y el arranque caen en el mismo frame y no se lee
ninguno de los dos. Es tiempo propio, no el `pause_between_trips` de los extremos.

**La flecha confirma que se activo.** Al prenderse, aparece sobre el jugador una flecha temporal del
verde de traversal que apunta a la plataforma y sigue la posicion del jugador durante
`activation_pointer_duration`. Es legible incluso cuando el objetivo esta fuera de pantalla, pero no
secuestra la camara ni interrumpe la ejecucion. El foco de camara queda como opcion puntual para una
activacion que necesite mostrar una consecuencia especial; no es el feedback normal.

Apagarla **congela donde quedo**: al volver a prenderse sigue el tramo que estaba haciendo, no
regresa al origen. Apagada, `travel_velocity()` devuelve cero, asi que no regala momentum de salto.
Con `needs_activation` y ningun interruptor —sin `activator` externo, o con `has_self_activation` sin
hijo que sirva— el nodo avisa en el editor: nadie podria prenderla.

El estado tambien sale como senal (`activation_changed(active)`) para quien quiera colgarse de el.

## Como se ve encendida

Encendida, la plataforma **late**: la emision de la mesh va y viene entre `glow_min_energy` y
`glow_max_energy` a `glow_pulse_speed` latidos por segundo. No es un brillo fijo — un cuerpo que
pulsa se lee vivo, uno iluminado y quieto se lee decorado. La curva es una **senoide sobre
`World.now()`**, el mismo reloj y la misma forma que el latido del borde del cuerpo fuera de mundo
(ver `WorldMembership._smoke_pulse`): las cosas que laten en este juego laten todas igual, y dos
plataformas prendidas laten juntas en vez de cada una por su lado. Los dos extremos en el mismo valor
dan brillo constante.

Prenderse y apagarse es un **fundido** de `glow_fade_duration` sobre ese latido (no lo reemplaza: lo
multiplica), asi que encender es un gesto que se ve y apagar baja el pulso a cero en vez de cortarlo
en seco. El brillo
cuenta la ACTIVACION, no el movimiento: sigue encendida durante el `time_till_start` y durante las
pausas de los extremos, y solo se apaga cuando la plataforma se apaga.

Los materiales son propios de cada instancia (dos plataformas comparten el de la escena: encender una
encenderia las dos) y se arman **solo en juego** — en el editor habria que pisarle los materiales a
la instancia y eso ensucia la escena guardada; el preview del editor son las particulas. Desde que la
plataforma tiene afiliacion de mundo esos materiales son de world burn y el brillo va por su
`extra_emission` (ver Mundo, abajo).

## Particulas

Encendida echa un chorro de particulas hacia arriba: es como se lee de lejos que la plataforma esta
viva. El emisor se arma por codigo y su caja de emision sale del mesh de la instancia, asi que una
plataforma mas grande cubre toda su cara sin tocar nada. Las motas viven en coordenadas de mundo, de
modo que quedan atras mientras la plataforma viaja — el chorro es una estela, no una columna pegada
al cuerpo.

En el editor emite siempre (con `emits_particles` activo), para tunear el chorro viendolo sin entrar
a jugar. Knobs: `emits_particles`, `particle_color`, `particle_amount`, `particle_lifetime`,
`particle_speed` y `particle_size`.

`particle_color` es el **color de encendida**: lo hablan las particulas y el brillo de la mesh, un
solo tono para todo el estado. El default es el **verde de traversal** (`World.COLOR_TRAVERSAL_DASH`),
el mismo que el dash, el bloque verde y la estela del sprint: una plataforma encendida pertenece a
ese vocabulario. Sale de `World`, no del `.tscn` — misma regla que toda pieza de la convencion de
color.

## Momentum de salto

Mientras el jugador esta apoyado, `Player` guarda la velocidad horizontal de la `MovingPlatform`. Un salto de suelo conserva esa velocidad como componente aereo durante el arco, sumada al impulso propio de salto.

La velocidad heredada no pasa por `Player.clamp_max_speed()`: una plataforma puede lanzar al jugador a su velocidad real. `CharacterBody3D` no agrega velocidad automaticamente al abandonar la plataforma, porque la transferencia la controla `Player` y se aplica una sola vez.

## Viajar colgado

Un `ArmGrabPoint` montado sobre la plataforma —el mismo que puede hacerle de interruptor pegado— te lleva **colgando**: el cuelgue sigue al nodo, asi que el cuerpo viaja con la plataforma, rezagado y meciendose. El motor y sus knobs viven en [[brazo-interactuables|Interactuables del Brazo]].

Mientras te lleva, la camara encuadra el viaje: el yaw se planta a 30 grados en diagonal contra el rumbo de la plataforma, vaya a donde vaya. El stick sigue vivo — tocarlo mueve la camara y reinicia una espera de 1 segundo; recien pasada esa espera sin tocar el stick la camara vuelve sola al encuadre. Con la plataforma pausada (en una espera de extremo, por ejemplo) el encuadre no aplica nada y la camara queda del todo libre. Ver [[Camara]].

## Mundo

La escena trae un `WorldMembership` hijo, y el nodo raiz elige el mundo con la **misma tabla que la pared de pinchos** (ver `SpikeWall.world`): que el hazard y la plataforma se configuren igual es parte de que el nivel se lea igual.

| `world` | Que hace |
|---|---|
| Ambos (default) | Existe en los dos mundos. No se quema ni cambia de colision. |
| Vivo / Muerto | Solo es suelo en ese mundo. En el otro se vacia en cascara y sus shapes se apagan. |
| Intermitente | Alterna vivo/muerto sola cada `blink_interval`, sin tocar el mundo de nadie. |

Intermitente se barre con **su propia onda** de world burn a `blink_burn_speed` m/s, porque la onda global del switch no la cruza nunca: sin eso apareceria y desapareceria de golpe. `blink_start_world` elige en cual arranca.

**La plataforma sigue viajando fuera de mundo.** No se detiene ni se congela: cruza igual, apagada, y esta donde tiene que estar cuando el mundo vuelve. Una movil intermitente es un vehiculo que existe a intervalos — hay que subirse en la ventana correcta.

### El latido convive con el fuego

La mesh se viste con `world_burn.gdshader` (via `WorldBurnPaint`), asi que el brillo de encendida ya no vive en un `StandardMaterial3D`: va por el `extra_emission` del shader, un uniform que existe justo para esto. Es lo que le permite **latir y quemarse a la vez** — sin eso, vestirla de burn le hubiera costado la unica capa que dice que esta prendida.

El color de la plataforma sale del material que ya tenia en su escena, no del mundo: el mundo decide donde existe y como la cruza el fuego, no de que color es. Lo unico que se repinta al color del mundo es la **intermitente**, cada vez que voltea.

## Relacionado

- [[Movimiento Base]]
- [[World Switch]]
- [[Momentum y Bump]]
- [[Floor Slide]]
- [[brazo-interactuables|Interactuables del Brazo]]
- [[Camara]]
- [[Traversal]]

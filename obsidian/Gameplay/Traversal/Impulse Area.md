---
title: Impulse Area
tags:
  - egoist
  - gameplay
  - sistema
  - traversal
aliases:
  - impulse_area
  - Zona Verde
  - GreenJumpZone
status: active
system_status: E2
hito: H1
---

# Impulse Area (Zona Verde)

Volumen interactivo de traversal (`GreenJumpZone`, `world/green_jump_zone.tscn`) que empuja al jugador con un impulso de **wall jump** al **120%** (o el porcentaje configurado en tuning) al atravesarlo. Su diseño es bidireccional sobre su eje principal y orienta el lanzamiento según por dónde entra el jugador.

## Concepto y función de diseño

La **Impulse Area** funciona como un acelerador y corrector de trayectoria de traversal en el aire o a ras de suelo:

- **Impulso de Wall Jump:** Utiliza la misma física y matemática que el salto de pared del jugador (`PlayerWallSlide.launch_from_support`), entregando una fuerza calculada sobre los máximos del tuning del player con sprint (`wall_slide_wall_jump_h_max` y `_v_max`).
- **Potencia al 120%:** Por defecto entrega un 120% de potencia (`jump_power_percent = 120.0`), superando el salto regular de pared para permitir saltos largos y secuencias fluidas entre plataformas.
- **Ángulo configurable:** La fuerza se distribuye en un ángulo de elevación respecto a la horizontal (`jump_angle_deg`, default 45°).
- **Recarga de recursos:** Al impulsarse, recarga el doble salto y el airdash (`restore_air_resources = true`), tratando la zona como un punto de apoyo legítimo de la cadena de traversal.
- **Cancelación limpia de estados:** Interrumpe dash, floor slide y landing roll en curso para entregar autoridad total al arco de salto.
- **Cámara orientada a la salida (`snap_behind`):** Al salir impulsado (tanto por cruce directo como tras el arrastre del tether), la cámara se orienta de inmediato justo detrás del jugador siguiendo la dirección de salida (`CameraRig.snap_behind`), idéntico al comportamiento de los [[Bloques|bloques de traversal]] para que el jugador encare la trayectoria sin perder visibilidad ni tener que reorientar la vista manualmente (`snap_camera_on_launch = true`, `camera_snap_seconds = 0.0s`).

## Lógica bidireccional ("Solo a dos direcciones")

La zona se alinea sobre su eje forward local (`-Z` en Godot, proyectado horizontalmente). Al entrar el jugador:

1. Se evalúa el vector de llegada a través de `player.velocity`, `player.approach_velocity`, `player.locomotion.last_move_dir` o su posición relativa al centro de la zona.
2. Se compara el producto punto contra el eje principal.

### Modos de resolución (`mode`)

| Modo | Comportamiento | Uso típico |
|---|---|---|
| `PUSH_ALONG_MOTION` *(default)* | Continúa el sentido del jugador: si venís hacia adelante empuja hacia adelante, si venís hacia atrás empuja hacia atrás. | Pasillos, corredores de velocidad y transiciones fluidas entre plataformas. |
| `BOUNCE_OPPOSITE` | Rebote elástico contra la dirección de llegada (invierte el sentido). | Paredes trampolín o trampas de rebote. |
| `ALWAYS_FORWARD` | Fuerza siempre la salida en el sentido de la flecha principal, sin importar de dónde venga el jugador. | Cañones de lanzamiento unidireccionales. |

## Visual y Flecha Guía

- **Color de Traversal:** Utiliza el verde lima `#C1FE1A` oficial del proyecto (`World.COLOR_TRAVERSAL_DASH`) con emisión glow (`World.COLOR_TRAVERSAL_DASH_EMISSION`), respetando la regla madre de no hardcodear colores ajenos al vocabulario de mundo.
- **Flecha 3D:** Una flecha con vara (`CylinderMesh`) y cono frontal visible en el editor y opcionalmente en juego para marcar de inmediato el eje de propulsión.
- **Punta doble bidireccional:** El toggle `double_headed_arrow` (activo por defecto) dibuja puntas en ambos extremos para indicar claramente que la zona funciona y proyecta threads en ambos sentidos.
- **Previsualización `@tool`:** Al editar en el inspector, las dimensiones (`width`, `length`, `height`), la flecha y los frustums wireframe de ambos lados se regeneran en vivo en el viewport de Godot.
- **Feedback al activar:** Dispara las partículas de impacto de traversal (`_body.spawn_traversal_bounce_vfx`), la estela térmica de las manos (`hand_heat_trail.burst()`) y bloquea temporalmente el input de movimiento (`wall_slide_wall_jump_lock_time`) mientras reorienta el encare del maniquí.

## Helping Hand: Asistencia Remota y Frustum 3D Bidireccional (~30 m)

La zona integra la primera variante del sistema [[Helping Hand]] ("Mano Amiga"), proyectando zarcillos reactivos de asistencia en **ambas direcciones** con hitboxes dedicadas para enlazar plataformas distantes con el [[Brazo]]:

- **Dos Hitboxes / Áreas de Detección (`SearchAreaFront` y `SearchAreaBack`):** La zona genera dos `Area3D` hijas con formas convexas (`ConvexPolygonShape3D`) que cubren sendos troncos de pirámide extendiéndose hasta **30 metros** (`search_distance`) hacia adelante (`-Z`) y hacia atrás (`+Z`).
- **Frustums 3D con Guía Wireframe:** En el editor se previsualizan las pirámides de búsqueda verde fosforescente brotando de la cara frontal (`FrontAnchor`, `z = -half_len`) y de la cara trasera (`BackAnchor`, `z = +half_len`).
- **Tether siempre activo con Idle Orgánico Aleatorio:** El tether no desaparece cuando no hay jugador; se mantiene siempre visible realizando serpenteos y oscilaciones orgánicas procedurales en reposo (`idle_wander_speed = 1.6`, `idle_wander_amplitude = 1.2m`, `idle_tether_length = 4.5m`).
- **Transición a búsqueda en 0.2 segundos:** En cuanto el jugador entra en el frustum de búsqueda de un lado, el tether de esa cara realiza una transición suave e interpolada en exactamente **0.2 segundos** (`seek_transition_time = 0.2s`) para orientarse directamente hacia el jugador y rastrear su posición. Si el jugador abandona el área, regresa fluidamente a su estado de reposo aleatorio (`return_transition_time = 0.35s`).
- **Punta interactuable del Brazo (`GreenJumpZoneTetherTip`):** En el extremo del tether vive un anclaje que responde al lock-on del Brazo (`ArmInteractable`). Al presionar **L1**, la cuerda del jugador conecta con la punta.
- **Arrastre al núcleo y lanzamiento:** En cuanto el brazo engancha la punta, `PlayerArmGrab` toma autoridad del cuerpo y el jugador es jalado en línea recta a través de la cara de entrada directo al centro de la zona a velocidad configurable (`pull_speed = 35 m/s`). Al llegar al núcleo, el agarre se libera y la zona detona inmediatamente su impulso de **wall jump** con todas sus bonificaciones.

## Datos tuneables (`GreenJumpZoneTuning`)

Vive en `data/green_jump_zone_tuning.gd` y su instancia por defecto en `data/green_jump_zone_default.tres`:

| Knob | Tipo | Default | Qué hace |
|---|---|---|---|
| `jump_power_percent` | `float` | `120.0%` | Porcentaje de potencia sobre el wall jump pleno. |
| `jump_angle_deg` | `float` | `45.0°` (o `25.0°` en tuning activo) | Ángulo de elevación de salida sobre el plano horizontal. |
| `trigger_cooldown` | `float` | `0.3s` | Tiempo mínimo antes de volver a activarse. |
| `restore_air_resources` | `bool` | `true` | Recarga doble salto y airdash al activar. |
| `snap_camera_on_launch` | `bool` | `true` | Posiciona la cámara justo detrás del jugador (`CameraRig.snap_behind`) al salir impulsado. |
| `camera_snap_seconds` | `float` | `0.0s` | Duración del giro de cámara (0.0 = instantáneo al salir, >0 = giro gradual). |
| `zone_color` | `Color` | `#C1FE1A` | Color base del volumen de la zona. |
| `zone_emission` | `Color` | `#93C114` | Emisión HDR de la zona. |
| `zone_alpha` | `float` | `0.3` | Opacidad del volumen semitransparente. |
| `show_arrow_in_editor` | `bool` | `true` | Muestra la flecha directriz en el editor. |
| `show_arrow_in_game` | `bool` | `true` | Muestra la flecha directriz en partida. |
| `search_enabled` | `bool` | `true` | Habilita el frustum de búsqueda y el tether dinámico. |
| `search_distance` | `float` | `30.0m` | Alcance máximo del frustum de búsqueda en cada dirección. |
| `search_start_width` | `float` | `4.0m` | Ancho del frustum en la base de la zona (0 = auto por ancho de zona). |
| `search_end_width` | `float` | `16.0m` | Ancho del frustum en el extremo distante (30 m). |
| `search_start_height` | `float` | `4.0m` | Alto del frustum en la base de la zona (0 = auto por alto de zona). |
| `search_end_height` | `float` | `12.0m` | Alto del frustum en el extremo distante (30 m). |
| `search_bidirectional` | `bool` | `true` | Búsqueda bidireccional (activa áreas frontales y traseras simultáneamente). |
| `show_frustum_in_editor` | `bool` | `true` | Muestra los frustums de búsqueda en wireframe en el editor. |
| `tether_max_length` | `float` | `10.0m` (o `15.0m` activo) | Largo máximo del thread extendido hacia el jugador. |
| `tether_width` | `float` | `0.15m` | Ancho de la cinta visual del tether. |
| `tether_brightness` | `float` | `2.0` | Brillo HDR de la cinta. |
| `idle_tether_always_active` | `bool` | `true` | Si el tether permanece visible siempre realizando movimientos aleatorios en reposo. |
| `idle_tether_length` | `float` | `4.5m` | Longitud del tether en movimiento de reposo aleatorio. |
| `idle_wander_speed` | `float` | `1.6` | Velocidad del serpenteo aleatorio en reposo. |
| `idle_wander_amplitude` | `float` | `1.2m` | Amplitud lateral del serpenteo en reposo. |
| `seek_transition_time` | `float` | `0.2s` | Tiempo en segundos para pasar de reposo aleatorio a orientarse al jugador. |
| `return_transition_time` | `float` | `0.35s` | Tiempo en segundos para regresar al reposo aleatorio al salir del frustum. |
| `pull_speed` | `float` | `35.0m/s` | Velocidad de arrastre hacia el centro al enganchar con L1. |
| `pull_min_duration` | `float` | `0.12s` | Tiempo mínimo del viaje al centro a corta distancia. |
| `pull_max_duration` | `float` | `0.35s` | Tope máximo de duración del viaje. |

## Verificación

- Chequeo automatizado:
  - `tools/check_green_jump_zone.gd`: valida la carga de tuning, instanciación de escena, armado de flecha, generación de nodos auxiliares y resolución bidireccional.
  - `tools/check_green_jump_zone_tether.gd`: valida matemática del frustum 3D en esquinas y distancias, activación del tether, ciclo de arrastre al centro y disparo del impulso.
- Integración en nivel: arrastrar `world/green_jump_zone.tscn` a cualquier nivel, orientar la flecha y ajustar las dimensiones del volumen y del frustum de búsqueda.

## Relacionado

- [[Wall Slide y Wall Jump]]
- [[Bloques]]
- [[Dash y Airdash]]
- [[Brazo]]
- [[brazo-interactuables|Interactuables del Brazo]]
- [[Helping Hand]]
- [[Colores de mundo]]
- [[Valores Traversal]]
- [[Traversal]]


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
- **Punta doble opcional:** El toggle `double_headed_arrow` permite dibujar puntas en ambos extremos para indicar claramente que la zona funciona en ambos sentidos.
- **Previsualización `@tool`:** Al editar en el inspector, las dimensiones (`width`, `length`, `height`) y la flecha se regeneran en vivo en el viewport de Godot.
- **Feedback al activar:** Dispara las partículas de impacto de traversal (`_body.spawn_traversal_bounce_vfx`), la estela térmica de las manos (`hand_heat_trail.burst()`) y bloquea temporalmente el input de movimiento (`wall_slide_wall_jump_lock_time`) mientras reorienta el encare del maniquí.

## Datos tuneables (`GreenJumpZoneTuning`)

Vive en `data/green_jump_zone_tuning.gd` y su instancia por defecto en `data/green_jump_zone_default.tres`:

| Knob | Tipo | Default | Qué hace |
|---|---|---|---|
| `jump_power_percent` | `float` | `120.0%` | Porcentaje de potencia sobre el wall jump pleno. |
| `jump_angle_deg` | `float` | `45.0°` | Ángulo de elevación sobre el plano horizontal (0° a 89°). |
| `trigger_cooldown` | `float` | `0.3s` | Tiempo mínimo antes de volver a activarse con el mismo cuerpo. |
| `restore_air_resources` | `bool` | `true` | Recarga doble salto y airdash al activar. |
| `zone_color` | `Color` | `#C1FE1A` | Color base del volumen de la zona. |
| `zone_emission` | `Color` | `#93C114` | Emisión HDR de la zona. |
| `zone_alpha` | `float` | `0.3` | Opacidad del volumen semitransparente. |
| `show_arrow_in_editor` | `bool` | `true` | Muestra la flecha directriz en el editor. |
| `show_arrow_in_game` | `bool` | `true` | Muestra la flecha directriz en partida. |
| `arrow_shaft_length` | `float` | `1.2m` | Largo de la vara de la flecha. |
| `arrow_shaft_radius` | `float` | `0.06m` | Grosor de la vara. |
| `arrow_head_length` | `float` | `0.45m` | Largo del cono de la flecha. |
| `arrow_head_radius` | `float` | `0.18m` | Radio de la base del cono. |

## Verificación

- Chequeo automatizado: `tools/check_green_jump_zone.gd` valida la carga del recurso, instanciación de escena, armado de la flecha en `ArrowPivot` y resolución matemática exacta de direcciones para cada modo.
- Integración en nivel: arrastrar `world/green_jump_zone.tscn` a cualquier nivel, orientar la flecha y ajustar las dimensiones del volumen.

## Relacionado

- [[Wall Slide y Wall Jump]]
- [[Bloques]]
- [[Dash y Airdash]]
- [[Colores de mundo]]
- [[Valores Traversal]]
- [[Traversal]]

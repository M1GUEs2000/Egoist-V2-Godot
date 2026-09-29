---
title: Brazo
tags:
  - egoist
  - gameplay
  - sistema
  - brazo
status: active
system_status: E2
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
| [[brazo-interactuables|Interactuables del Brazo]] | Objetos fucsia con area propia: agarre de pared, tubos y mecanismos. |

## Como se ve: muñon, antebrazo y cuerda

El brazo rojo del [[Personaje y Mascara|Egoista]] esta partido en el codo. Todo lo que tira la cuerda
fucsia (`VfxTether`) —[[Ledge Grab|filos]], columpio desde wall slide e
[[brazo-interactuables|interactuables]]— lo dibuja igual, desde `PlayerArmGrab._draw_tether`:

- **El antebrazo es la punta.** `PlayerArmForearm` (`player/player_arm_forearm.gd`, nodo `%ArmForearm`)
  pone el puño donde esta la punta de la cuerda, apuntando al objetivo; la cinta termina en su corte.
  Con la punta mas cerca que el largo del antebrazo (`fist_reach`, 0.213 m) el corte se queda en el
  muñon y el puño asoma por delante.
- **La cuerda nace del muñon**, en el corte del codo (`split_point`), no del torso.
- **El muñon apunta al hilo.** Cuelga de `ArmShoulder`, un pivote en la base del brazo que gira para
  que el muñon mire al tramo de cuerda que sale de el: el objetivo, o el ultimo quiebre. Con la
  cuerda en vuelo mira al objetivo real. El giro se calcula siempre desde la pose de reposo.
- **Vuelve como latigo.** Al apagarse la cuerda (soltar, agarrarse al filo, terminar un prisma,
  stun) el antebrazo no se teletransporta: recoge la cuerda con la velocidad y aceleracion de ida
  (`ledge_reach_speed` / `ledge_reach_acceleration`) por `retract_speed_scale`, el muñon lo sigue y la
  cinta serpentea con una amplitud que se achica con lo que queda por recoger. Una cuerda nueva corta
  la vuelta en curso.
- **Encaja con un estallido**: el mismo `traversal_bounce_vfx` del wall bounce, recoloreado al fucsia
  del Brazo (`World.COLOR_ARM_INTERACT`) y orientado hacia donde venia el antebrazo (senal
  `PlayerArmForearm.retracted`).

> [!important] Es solo visual
> Alcance, linea de vista, vuelo y distancias se siguen midiendo desde el torso
> (`grab_tether_player_offset_y`). Mover el muñon o el antebrazo no cambia el feel del agarre.

Knobs de la vuelta (`ArmTuning`, grupo "Vuelta del antebrazo"):

| Knob | Valor | Que hace |
|---|---|---|
| `retract_speed_scale` | 0.78 | Multiplica velocidad y aceleracion de la cuerda de ida |
| `retract_wave_amplitude` | 0.45 | Amplitud del latigazo con la cuerda entera, m |
| `retract_wave_frequency` | 3.5 | Ondas a lo largo de la cinta |
| `retract_wave_speed` | 45 | Velocidad de la onda, rad/s: alta = tiron seco |
| `retract_segments` | 24 | Tramos de la cinta durante la vuelta |
| `retract_snap_vfx_scale` | 0.6 | Tamaño del estallido al encajar |
| `retract_snap_vfx_brightness` | 5.0 | Brillo del estallido |

*(2026-09-29, pendiente de aprobar jugando)*

## Decisiones abiertas

- Si el uso basico de combate es gratis y solo el cargado cuesta meter (hoy: gratis, sin
  cargado implementado todavia).
- La quinta idea de interactuable, sin definir todavia (ver [[brazo-interactuables|Interactuables del Brazo]]).

## Pendiente: tres tipos de brazo

Diseño nuevo (2026-08-04): el Brazo va a tener tres variantes de golpe, cada una con su propio
`AttackSequence` y su propio tuning (usos/cargas, cadencia, daño, todo independiente):

- **Brazo normal** — IMPLEMENTADO. Tap por tap, ver [[brazo-combate|Brazo Combate]].
- **Brazo burst** — pendiente de especificar.
- **Brazo fuerte** — pendiente de especificar. Empuja hacia arriba (launcher).

## Estado Godot

- Implementado: combate (tap sobre el target del lock-on pasivo), traversal (teletransporte +
  activacion de bloques de dash verdes) e interactuables fucsia con area propia. Ver
  [[brazo-combate|Brazo Combate]], [[brazo-traversal|Brazo Traversal]] y
  [[brazo-interactuables|Interactuables del Brazo]].
- Entro en H1, adelantado respecto al roadmap original que lo preveia para H2.
- Nace como sistema propio del player (`PlayerArm` + `ArmTuning`), no como `WeaponBase`.
- El objetivo pasivo prioriza combate: si hay un enemigo en el cono de mira/lock, el tap le
  pega; si no, el interactuable fucsia cuya area contenga al jugador; si no, un [[Ledge Grab|borde]]
  hacia donde mira, detectado en la geometria del nivel (a 3 m, o en el volumen mas abierto de la
  pared si venis deslizando); si no, el bloque de dash mas cercano
  en su cono/rango de traversal. En bordes el marcador es un circulo fucsia; los otros casos
  conservan `ArmMarker`.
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
- [[brazo-interactuables|Interactuables del Brazo]]
- [[Personaje y Mascara]]
- [[Combate]]
- [[Traversal]]
- [[Lock On]]
- [[Meter]]
- [[hitos]]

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
| [[brazo-interactuables|Interactuables del Brazo]] | Objetos fucsia con area propia: agarre de pared, tubos y mecanismos. |

## Como se ve: muñon, antebrazo y cuerda

El brazo rojo del [[Personaje y Mascara|Egoista]] esta partido en el codo. Todo lo que tira la cuerda
fucsia (`VfxTether`) —[[Ledge Grab|filos]], columpio desde wall slide e
[[brazo-interactuables|interactuables]]— lo dibuja igual, desde `PlayerArmGrab._draw_tether`:

- **El antebrazo es la punta.** `PlayerArmForearm` (`player/player_arm_forearm.gd`, nodo `%ArmForearm`)
  pone los nudillos **exactamente** en la punta de la cuerda, con el antebrazo atras sobre el ultimo
  tramo; la cinta termina en su corte. No se proyecta desde el muñon: con la cuerda ondulada de la
  correa el ultimo tramo no apunta al muñon y la proyeccion dejaba el puño pasado del filo. Con la
  punta mas cerca que el largo del antebrazo (`fist_reach`) el corte se queda en el muñon.
- **La cuerda nace del muñon**, en el corte del codo (`split_point`), no del torso.
- **El muñon apunta al hilo.** Cuelga de `ArmShoulder`, un pivote en la base del brazo que gira para
  que el muñon mire al tramo de cuerda que sale de el: el objetivo, o el ultimo quiebre. Con la
  cuerda en vuelo mira al objetivo real. El giro se calcula siempre desde la pose de reposo.
- **Agarrado al filo el puño vuelve.** En `LEDGE_HOLD` (shimmy) y `LEDGE_CLIMB` la cuerda se apaga y
  el antebrazo se recoge al muñon; solo colgado de la cuerda del filo (`LEDGE_ROPE`) sigue en el borde
  (ver [[Ledge Grab]]).
- **Vuelve como latigo.** Al apagarse la cuerda (soltar, terminar de subir un filo, terminar un prisma,
  stun) el antebrazo no se teletransporta: recoge la cuerda con la velocidad y aceleracion de ida
  (`ledge_reach_speed` / `ledge_reach_acceleration`) por `retract_speed_scale`, el muñon lo sigue y la
  cinta serpentea con una amplitud que se achica con lo que queda por recoger. **El Brazo no se puede
  usar mientras vuelve**: el apreton de L1 se pierde (sin buffer) hasta que el antebrazo encaja
  (`PlayerArmGrab.is_arm_returning`, gate en `PlayerArm._input`). *(2026-10-19, aprobado jugando)*
- **Sale y encaja con un estallido**: lenguas en anillo + chispas + estrella (`VfxBrazoBurst`,
  `visual/vfx_brazo_salida.tscn`, autorado en Blender). Sale en el muñon al lanzar la cuerda y cuando
  el antebrazo encaja de vuelta (senal `PlayerArmForearm.retracted`). El de la vuelta **cuelga del
  Player**, asi te acompaña en vez de quedar flotando donde encajo.
- **Agarra con una estrella**: cuando el puño llega a algo que no es un enemigo —un filo, un punto de
  agarre, un tubo, el punto del tap o un objeto que se usa— sale la estrella sola
  (`visual/vfx_brazo_agarre.tscn`). El zarpazo en X queda **solo** para el golpe a un enemigo
  (`PlayerArm._spawn_reach_vfx_at` vs `_spawn_hit_vfx_at`).
- **La cuerda es una linea brillante con un contorno trenzado.** `VfxTether.configure_arm` cambia la
  cinta del Brazo a `visual/vfx_arm_rope.gdshader`: linea fucsia saturada en el centro y tres hebras
  rojas finas que la envuelven, tramadas con dither Bayer de 0 en el medio a 80 % en las puntas. Los
  bloques de traversal siguen con `vfx_tether.gdshader`. Grosores en el material (`core_half`,
  `braid_radius`, `strand_half`).

> [!important] Es solo visual
> Alcance, linea de vista, vuelo y distancias se siguen midiendo desde el torso
> (`grab_tether_player_offset_y`). Mover el muñon o el antebrazo no cambia el feel del agarre.

Knobs de la vuelta (`ArmTuning`, grupo "Vuelta del antebrazo"):

| Knob | Valor | Que hace |
|---|---|---|
| `retract_speed_scale` | 1.0 | Multiplica velocidad y aceleracion de la cuerda de ida |
| `retract_wave_amplitude` | 1.0 | Amplitud del latigazo con la cuerda entera, m |
| `retract_wave_frequency` | 1.3 | Ondas a lo largo de la cinta |
| `retract_wave_speed` | 17 | Velocidad de la onda, rad/s: alta = tiron seco |
| `retract_segments` | 9 | Tramos de la cinta durante la vuelta |
| `retract_snap_vfx_scale` | 0.6 | Tamaño del estallido al encajar |
| `retract_snap_vfx_brightness` | 5.0 | Brillo del estallido (calibrado para el estallido viejo; bajarlo si quema en blanco) |

Knobs del look (`ArmTuning`):

| Knob | Valor | Que hace |
|---|---|---|
| `grab_tether_core_color` | (1, 0, 0.45) | Linea brillante de la cuerda |
| `grab_tether_braid_color` | (1, 0.02, 0.06) | Trenza que la envuelve |
| `burst_vfx_scene` | `vfx_brazo_salida.tscn` | Estallido de salida y vuelta. Vacio = la vuelta cae al `traversal_bounce_vfx` |
| `burst_core_color` / `burst_edge_color` | (1, 0.3, 0.62) / (0.93, 0, 0.35) | Colores del estallido y de la estrella |
| `reach_burst_scale` / `reach_burst_brightness` | 0.5 / 1.0 | Estallido al lanzar la cuerda |
| `grab_star_vfx_scene` | `vfx_brazo_agarre.tscn` | Estrella del agarre. Vacio = cae al zarpazo |
| `grab_star_scale` / `grab_star_brightness` | 1.6 / 3.0 | Tamaño y brillo de la estrella |

*(vuelta 2026-09-29; look nuevo, estallidos y estrella 2026-10-12, aprobados por Tutupa jugando)*

## La cuerda CARGA y sale disparada

**Toda** cuerda del Brazo carga antes de salir: [[Ledge Grab|filos]], el columpio de
[[Wall Slide y Wall Jump|wall slide]], [[brazo-interactuables|interactuables]] (bloques de traversal
incluidos), el [[brazo-traversal#Tap de empujon (caja naranja)|tap de empujon]] y el golpe a un
enemigo ([[brazo-combate|Brazo Combate]]). En el piso y en el aire. *(2026-10-15, aprobado por
Tutupa jugando)*

1. **Apretas L1**: el antebrazo queda pegado al muñon apuntando al objetivo; todavia no hay cuerda.
2. **Carga**: el reloj del [[Sweet Spots|sweet spot]] (`sweet_spot_indicator.tscn`, en fucsia) se
   contrae en el muñon y coincide justo cuando sale el tiro.
3. **Disparo**: sale el estallido de salida y la punta viaja a `reach_charge_shot_speed` constante.
4. **Llega**: lo de siempre — agarre, columpio, activacion del objeto, jalon o golpe.

**La carga no agrega tiempo: cambia lo que se ve.** Dura lo que hubiera tardado la cuerda normal
(`ledge_reach_speed` / `ledge_reach_acceleration`, con los bonos de cada cuerda) **menos** lo que
tarda el disparo: mas lejos carga mas, y el total es el de siempre. Por eso cada cuerda carga
distinto sin knobs propios:

- La del **tap de empujon** vuela a `tap_push_reach_speed_percent` (150 %), asi que carga menos.
- Con el **muro empujando** el bono de `wall_boost_bonus_percent` acorta la cuerda y con ella la
  carga (ver [[Ledge Grab#Con el muro empujando, el brazo rinde mas]]).

La distancia se congela al apretar; el destino se sigue recalculando (un interactuable montado sobre
una plataforma se mueve).

**La carga no flota.** El agarre (filos, columpio, interactuables) no tiene flote: mientras carga
seguis cayendo o subiendo como si nada. Los **taps** conservan el suyo tal cual: el del empujon
(`ledge_reach_air_float_*`) y el de la cuerda al enemigo (`enemy_reach_air_float_*`), contados
desde el apreton.

- **Soltar L1** a mitad de una carga de agarre la corta, igual que a la cuerda en vuelo. La del
  enemigo y la del empujon no se cortan soltando: son taps, soltar ES el gesto.
- **El tap de L1** reemplaza a la carga del agarre por la suya, que arranca de nuevo al soltar.
- **Con el columpio de wall slide ya armado no se recarga**: la cuerda esta tendida.
- El reloj arranca visible desde el primer frame (`reveal_delay = 0`): un filo cercano carga menos
  que el delay de 0,15 s del reloj del arma.
- **Pausa al soltar**: justo cuando termina **cualquier** carga el juego entero queda quieto (corte
  seco, sin curva) y recien despues sale el disparo. Cada cuerda tiene la suya en `PlayerTuning`,
  grupo **Hitstop**: columpio de wall slide `hitstop_arm_swing_frames` (2), agarre holdeando —filo
  e interactuables— `hitstop_arm_hold_frames` (6), tap de empujon `hitstop_arm_tap_frames` (4) y
  golpe al enemigo `hitstop_arm_enemy_frames` (0 desde 2026-11-10: el golpe al enemigo no pausa). *(2026-10-16, pendiente de feel)*

| Knob (`ArmTuning`, grupo **Carga de la cuerda**) | Default | Que es |
|---|---|---|
| `reach_charge_enabled` | true | Apaga la carga entera: vuelve la cuerda que vuela (y el flote del agarre) |
| `reach_charge_shot_speed` | 150 m/s | Rapidez del disparo; su vuelo se descuenta de la carga |
| `reach_charge_indicator_scene` | `sweet_spot_indicator.tscn` | El reloj. Vacio = sin reloj |
| `reach_charge_indicator_scale` | 0,6 | Tamaño del reloj respecto del del arma |
| `reach_charge_indicator_color` | (1, 0.3, 0.62) | Color del reloj |

Vive en `PlayerArmGrab._begin_reach` / `_begin_charge`: es el unico arranque de todas las cuerdas,
asi que una cuerda nueva carga sola. Verificacion: `tools/check_arm_reach_charge.gd` (aire, wall
slide armando el columpio, piso, tap de empujon con su cuerda mas rapida y su flote, soltar a mitad).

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

### Que cambia cada brazo

*(Tutupa, 2026-12-29. Sin implementar.)* Los dos cambian los combos y el traversal:

- **Rapido** (burst): son **dos brazos**. **Mas alcance** para agarrarse de los filos.
- **Fuerte**: **menos alcance**, y otra forma de hacer combos.

Puede haber cosas en el nivel que solo se abran con un brazo.

### Idea: cambiar de brazo jugando

*(Tutupa, 2026-12-29. No es final: falta probarla jugando.)*

El D-pad cambia de arma; **mientras L1 esta apretado, cambia de brazo**.

| Gesto | Que pasa |
|---|---|
| L1 solo | Lo de hoy: golpe al soltar rapido, tiron si se mantiene. |
| L1 + flecha | Cambia de brazo y cancela el golpe o tiron de ese L1. |
| Soltar L1 despues de cambiar | Sale el golpe del brazo nuevo. |

Por definir: que flecha es cada brazo, y que pasa al soltar sin enemigo marcado (propuesta: solo cambia).

## Estado Godot

- Implementado: combate (tap sobre el target del lock-on pasivo), traversal (los bloques de
  traversal son interactuables: la cuerda te cuelga de su cintura como de un filo, sin activarlos) e
  interactuables fucsia. Ver
  [[brazo-combate|Brazo Combate]], [[brazo-traversal|Brazo Traversal]] y
  [[brazo-interactuables|Interactuables del Brazo]].
- Entro en H1, adelantado respecto al roadmap original que lo preveia para H2.
- Nace como sistema propio del player (`PlayerArm` + `ArmTuning`), no como `WeaponBase`.
- El objetivo pasivo prioriza combate: si hay un enemigo en el cono de mira/lock, el tap le
  pega; si no, el interactuable fucsia mas centrado en el lock-on del brazo (bloques de traversal
  incluidos); si no, un [[Ledge Grab|borde]] hacia donde mira, detectado en la geometria del nivel
  (dentro de la caja `ledge_lock_box_*` plantada delante del jugador, o en el volumen mas abierto de
  la pared si venis deslizando). En bordes el marcador es un circulo fucsia; los otros casos
  conservan `ArmMarker`.
- El golpe a un enemigo viaja por la cuerda (ya no se teletransporta) y al conectar te TIRA a vos
  hacia el (siempre vos, nunca el enemigo hacia vos) y te deja frenado enfrente, a 1.5 m.
  Lanzarla en el aire te deja flotando 0.2 s al 20% de gravedad. Ver
  [[brazo-combate|Brazo Combate]].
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

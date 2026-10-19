---
title: Brazo Traversal
aliases:
  - brazo-traversal
  - Brazo Traversal
tags:
  - egoist
  - gameplay
  - traversal
  - brazo
status: active
system_status: E2
hito: H2
---

# Brazo Traversal

Uso del [[Brazo]] fuera del combate o durante plataformeo. Es una herramienta para agarrar cosas, estabilizar rutas rapidas y dar pseudo checkpoints momentaneos cuando el jugador necesita respirar.

## Implementado en Godot

El agarre remoto a bordes se documenta en [[Ledge Grab]]. Entra despues de los interactuables en
la prioridad del tap. Busca dentro de una caja plantada delante del jugador (`ledge_lock_box_*`), y **deslizando una pared** dentro de
un volumen aparte, mas abierto y con su propio alcance.

### Tap de empujon (caja naranja)

**Mantener L1** es el agarre de siempre. **Tap de L1** (soltar antes de `tap_push_max_press`, 0,15 s)
no cuelga: la cuerda va al punto de superficie **mas lejano** dentro de un volumen propio, en naranja,
y al llegar te tira hacia el con un jalon balistico (`PlayerArmGrab.push_toward`). Mantener sobre un
filo de abajo ya no empuja: es la [[Ledge Grab#Al filo que esta ABAJO: la correa|correa]]. *(2026-10-08, pendiente de probar jugando)*

- **Como se decide tap o mantener**: la cuerda sale al apretar, como siempre. Si soltas dentro de la
  ventana, la cuerda al filo se reemplaza por la del empujon. Una cuerda que llega al filo antes de
  que la ventana se cierre **espera** a saber que era antes de agarrar.
- **Adonde va**: **solo** al volumen naranja. El filo fucsia es de mantener; el tap ya no lo mira.
  *(2026-10-15)*
- **Forma del volumen**: una **piramide truncada** plantada en los pies y girada con el frente del
  cuerpo. Cara chica pegada al jugador (`tap_push_near_width/height/bottom`) que se abre hasta una
  cara grande al fondo (`tap_push_far_*`), a `tap_push_box_length`. Entre las dos, ancho, base y
  alto se interpolan en linea recta. *(2026-10-15)*
- **Que punto de la naranja**: el **mas lejano**, sea piso o pared. *(2026-10-15)*
  - Pisos: rayos verticales que bajan desde el techo del volumen en una grilla
    (`tap_push_scan_lanes` x `tap_push_scan_rows`); cada fila usa el corte del volumen a su
    distancia. Gana la fila mas lejana que toca algo y, en ella, el carril mas centrado.
  - Paredes: un rayo vertical nunca toca la cara de un muro, asi que ademas hay rayos que cruzan la
    piramide a lo largo, de la cara cercana a la lejana (`tap_push_scan_lanes` x
    `tap_push_scan_levels`).
  - Entre el mejor piso y la mejor pared gana el que esta mas adelante; a igual distancia, el mas
    centrado. La cuerda tiene que poder llegar (linea de vista).
- **Carga**: su cuerda tambien carga en el muñon antes de salir (ver
  [[Brazo#La cuerda CARGA y sale disparada]]), y como vuela al 150 % carga menos. Conserva su flote
  en el aire. La carga del tap arranca al soltar, reemplazando la del agarre.
- **La caida no se come el jalon**: al salir, se descarta `tap_push_vertical_ignore_percent` (50%) de
  la velocidad vertical que traias; el resto se suma al jalon. Cayendo rapido el empujon antes no te
  llevaba hacia adelante. *(2026-10-19, pendiente de probar jugando)*
- **Piso vs aire**: en el piso solo valen superficies por encima de los pies
  (`tap_push_ground_min_rise`); en el aire, cualquier altura dentro de la caja.
- **Animacion**: el jalon sale con `Corkscrew_Evade` (el clip del dash aereo). `PlayerArm` emite
  `tap_push_fired` al conectar y `PlayerAnimationController._on_tap_push_fired` lo pone como one-shot
  aereo, tambien saliendo del piso. Falta que Tutupa lo vea jugando. *(2026-10-19)*
- **Prioridad**: combate e interactuables mandan antes; el tap a ellos no cambia. El empujon solo
  sale cuando el apreton iba a un filo o a nada.
- Knobs en `ArmTuning`, grupo **Tap de empujon (caja naranja)**: medidas del volumen
  (`tap_push_box_length`, `tap_push_near_*`, `tap_push_far_*`), `tap_push_angle`,
  `tap_push_overshoot_percent`, `tap_push_max_speed`, `tap_push_reach_speed_percent` (velocidad de
  la cuerda del tap respecto de la normal). `tap_push_enabled` apaga el tap entero.
  `debug_tap_push_box` dibuja el volumen con una cruz en el punto elegido.

Los puntos de agarre, tubos y mecanismos fucsia tienen su propio nodo:
[[brazo-interactuables|Interactuables del Brazo]].

### Bloques de traversal

Los [[Bloques|bloques de traversal]] **son interactuables del brazo**: mismo lock-on y alcance que
los filos. La cuerda **no los activa**: te cuelga de su cintura como de un filo, de cualquier color.
Subis por la cuerda, te agarras, haces shimmy alrededor del bloque y le pegas para activarlo; si el
bloque te mueve, el golpe te suelta y te empuja con sus reglas.

El detalle vive en [[brazo-interactuables#Bloques de traversal|Interactuables del Brazo]] y en
[[Ledge Grab#Bloques de traversal]].

> [!warning] Lo que se borro
> Hasta 2026-10-01 el brazo **teletransportaba** al jugador encima del bloque de dash verde (dash
> forzado de largo alcance, con su propio cono `traversal_lock_*`, el punto morado como marcador y
> `traversal_cooldown_duration`) y lo activaba al llegar. Se elimino entero: el brazo ya no activa
> ningun bloque, y los knobs `traversal_lock_*`, `teleport_*`, `traversal_marker_height` y
> `traversal_cooldown_duration` ya no existen en `ArmTuning`.

*(2026-10-01, pendiente de probar jugando)*

## Intencion

En traversal, el brazo funciona como un agarre remoto. Puede engancharse a puntos, objetos o superficies validas para cortar una caida, corregir trayectoria o sostener al jugador por un instante. El agarre real a puntos, tubos y bloques de traversal vive en [[brazo-interactuables|Interactuables del Brazo]].

No reemplaza dash, airdash, salto, wall slide ni [[Cadenas]]. Los aumenta.

## Pseudo checkpoints

La idea clave: en secciones rapidas y caoticas, el brazo puede dar un punto de apoyo temporal.

Ejemplos de uso:

- Agarrarse a un punto antes de caer.
- Pausar un instante la trayectoria para leer la siguiente plataforma.
- Tirar de un objeto o interruptor sin aterrizar.
- Crear una respiracion corta entre dos acciones de alta velocidad.

## Diferencia con cadenas

| Sistema | Funcion |
|---|---|
| [[Cadenas]] | Swing/pendulo como ruta de traversal dedicada. |
| [[brazo-traversal|Brazo Traversal]] | Agarre corto, correctivo o de respiro, disponible como habilidad base. |

El brazo debe sentirse mas inmediato y tactico que las cadenas. Las cadenas pueden ser setpieces; el brazo es herramienta del jugador.

## Lock-on/targeting de traversal

Ya no hay filtro propio de traversal: filos, interactuables y bloques comparten el lock-on de los
filos (ver [[brazo-interactuables|Interactuables del Brazo]]). Pendiente: marcar direccion pura
cuando no hay ningun target claro.

Regla: marcar un punto con el brazo no debe forzar movimiento automatico hacia enemigos como el lock-on de combos (los bloques de traversal no son enemigos, no aplica ahi).

## Costos y limites

- Sin cooldown del brazo: colgarse de un bloque no gasta nada, y cada interactuable fucsia responde
  segun su propio cooldown (ver [[brazo-interactuables|Interactuables del Brazo]]).
- No consume meter ni ningun otro recurso.
- Sin limite de usos en el aire.
- Los bloques no filtran por mundo (no tienen `WorldMembership`) — el brazo no puede fallar por
  mundo equivocado hoy.
- Pide linea de vista, como todo interactuable.

## Relacion con mundos

El brazo puede conectar con [[World Switch]] mas adelante, pero no debe entrar antes de que H1 estabilice el feel base. Posibles direcciones:

- Puntos agarrables solo en Living o Dead.
- Objetos que se traen desde un mundo al otro.
- Uso cargado que active una interaccion de mundo.

## Relacionado

- [[Brazo]]
- [[Traversal]]
- [[Cadenas]]
- [[World Switch]]
- [[Bloques]]

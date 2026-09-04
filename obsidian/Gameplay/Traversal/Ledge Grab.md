---
title: Ledge Grab
tags:
  - egoist
  - gameplay
  - sistema
  - traversal
  - brazo
status: active
system_status: E2
hito: H1
---

# Ledge Grab

Agarre remoto de bordes con el [[Brazo]]. **Los bordes no se colocan**: se detectan en la geometria
del nivel, asi que cualquier filo del mundo es agarrable sin declarar nada. Un nivel nuevo trae
ledges por el solo hecho de tener paredes.

## Que cuenta como borde

`LedgeProbe` (`world/ledge_probe.gd`) lee el mundo con dos rayos contra `LAYER_WORLD`:

1. **El rayo de pared**, horizontal: da la cara y su normal (`outward`). Sin pared vertical no hay
   borde — el mismo filtro de "pared" que usa el [[Wall Slide y Wall Jump|wall slide]].
2. **El rayo del filo**, hacia abajo desde encima de la banda de altura y corrido `ledge_lip_depth`
   adentro de la pared: lo primero que golpea es el tope. Un muro mas alto que la banda arranca el
   rayo dentro del solido y no devuelve nada, asi que se descarta solo: eso es pared, no cornisa.

Ademas el candidato tiene que tener **cara donde colgarse** bajo el filo y **hueco libre** para el
cuerpo en la pose colgada (esfera de `ledge_clearance_radius`); el agarre mueve el cuerpo a mano y
no colisiona, asi que sin ese chequeo el jugador entraria en la geometria.

El tope tiene que ser plano (`ledge_top_min_flatness`): una rampa no es un borde.

## Flujo jugable

1. `PlayerArm` barre el cono de mira con un abanico de `ledge_scan_rays` rayos, a un maximo 3D de
   3 m, y se queda con el filo mas centrado.
2. Un circulo fucsia procedural marca el punto de agarre.
3. Al pulsar `arm_attack` (L1), `PlayerArmGrab` toma autoridad total y te lleva hasta la pose
   colgada. El `VfxTether` del Brazo une el borde con el torso durante todo el agarre.
4. El stick se proyecta sobre la tangente para recorrer el borde.
5. Salto + stick contra la pared trepa, **desde cualquier punto del borde**.
6. Saltar en otra direccion suelta con `PlayerWallSlide.launch_from_support` al 80% de potencia.

La prioridad del tap queda: enemigo -> `ArmInteractable` en area -> borde en cono/rango ->
bloque verde de traversal.

## El viaje al filo, y como se corta

El viaje se mide por **velocidad**, no por tiempo: arranca a `ledge_snap_speed` y acelera con
`ledge_snap_acceleration` hasta que el paso del frame se pasaria del destino. Por eso un filo lejano
tarda mas que uno cercano en vez de llegar todo en el mismo tiempo, y la rapidez con la que llegas
es la misma sin importar de donde saliste.

Mientras el viaje dura se puede **cortar** con salto, dodge o `arm_attack` de nuevo. Cortar no es
frenar: ya no vas al filo, pero la velocidad y la direccion con las que ibas hacia el pasan a ser tu
impulso (`cancel_ledge_snap`). Saltar y dodgear salen **hacia donde ibas** y no hacia donde apunta el
stick, y por `ledge_snap_cancel_lock_time` el stick no redirige: la direccion ya la eligio el
trayecto. El salto suma su empuje frontal encima; `ledge_snap_cancel_speed_percent` decide cuanto del
viaje te llevas.

Es la unica ventana de cancelacion. Una vez colgado manda el borde: saltar es trepar o rebotar.

## El recorrido no tiene largo

Cada paso lateral vuelve a sondear el filo un poco mas alla (`LedgeProbe.step_along`). Por eso el
recorrido **sigue la geometria real**: dobla esquinas mientras el giro entre en
`ledge_shimmy_max_turn_degrees` y sube o baja escalones dentro de `ledge_shimmy_height_tolerance`.

El **extremo** es simplemente el primer paso donde el sondeo no encuentra borde: el cuerpo no
avanza mas. No hay margen de punta que configurar porque no hay puntas declaradas.

Esa misma ausencia de puntas es lo que mueve la trepada al stick: sin "final del recorrido" al que
apuntar, lo que decide trepar es empujar contra la pared (`ledge_climb_input_threshold`), que es lo
que el jugador ya hace.

## Autoridad y salida

`PlayerArmGrab` incorpora `LEDGE` y `LEDGE_CLIMB`; no existe un segundo motor de agarre. Mientras
uno de esos modos corre, `Player._physics_process` suspende locomocion, gravedad, dash y wall slide
por el mismo gate que ya usan cuelgue y orbita. El nodo del que se cuelga es el **collider de la
pared**: si desaparece, el agarre se suelta. Stun y respawn llaman `release()` y cortan el tether.

El climb no comprueba espacio libre en su destino: es el mismo contrato de recorrido libre que
tienen `Mover` y los otros agarres del Brazo.

## Tuning

Todo vive en `ArmTuning`, en cuatro grupos:

| Grupo | Que decide |
|---|---|
| Ledges: lock-on | Rango de 3 m, conos, rayos del abanico, tamaño/brillo/offset del circulo. |
| Ledges: que cuenta como borde | Banda de altura del filo sobre los pies, muestras de altura, profundidad y margen del rayo del filo, planitud del tope, hueco para el cuerpo. |
| Ledges: cuelgue y recorrido | Caida, separacion de la pared, velocidad lateral, velocidad y aceleracion del viaje, tolerancias de giro y altura del shimmy, 80% del wall jump. |
| Ledges: cancelar el viaje | Cuanto del trayecto te llevas al cortarlo y cuanto tarda el stick en volver a mandar. |
| Ledges: trepada | Umbral del stick, destino (adentro y arriba) y duracion. |

## VFX

El circulo usa `visual/ledge_lock_marker.gdshader`: base ancha + highlight pulsante en un solo quad
billboard, `blend_mix`, sin samplers ni luces. Durante el agarre se reutiliza `VfxTether.configure_arm`
con `World.COLOR_ARM_INTERACT`; no hay un efecto paralelo.

## Verificacion

`tools/check_arm_ledge.gd` vigila la geometria que el agarre deriva del filo (pose colgada, circulo,
trepada, tangente), el rango de 3 m, la salida al 80% y que el shimmy siga re-sondeando. La
deteccion contra el mundo real pide fisica y nivel cargado: se aprueba jugando. El sistema queda E2
hasta validar el viaje y su cancelacion, el recorrido lateral, las esquinas y la trepada.

## Relacionado

- [[Traversal]]
- [[brazo-traversal|Brazo Traversal]]
- [[Wall Slide y Wall Jump]]
- [[VFX]]

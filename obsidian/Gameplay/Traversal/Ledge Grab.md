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

Agarre remoto de bordes con el [[Brazo]]. Cada borde valido es una instancia de `ArmLedge`: su eje
X local define el recorrido y su cara -Z define hacia afuera de la pared. La pieza no lleva area;
el alcance y la mirada pertenecen al Brazo.

## Flujo jugable

1. `PlayerArm` escoge el ledge mas centrado hacia donde mira el jugador, a un maximo 3D de 3 m.
2. Un circulo fucsia procedural marca el punto mas cercano del recorrido.
3. Al pulsar `arm_attack` (L1), `PlayerArmGrab` toma autoridad total y hace un snap corto a la pose
   colgada. El `VfxTether` del Brazo une el borde con el torso durante todo el agarre.
4. El stick se proyecta sobre la tangente para recorrer el borde de punta a punta.
5. En cualquiera de los extremos, salto + stick hacia la pared trepa con un recorrido corto.
6. Saltar en otra direccion suelta con `PlayerWallSlide.launch_from_support` al 80% de potencia.

La prioridad del tap queda: enemigo -> `ArmInteractable` en area -> `ArmLedge` en cono/rango ->
bloque verde de traversal.

## Autoridad y salida

`PlayerArmGrab` incorpora `LEDGE` y `LEDGE_CLIMB`; no existe un segundo motor de agarre. Mientras
uno de esos modos corre, `Player._physics_process` suspende locomocion, gravedad, dash y wall slide
por el mismo gate que ya usan cuelgue y orbita. Stun y respawn llaman `release()` y cortan tambien
el tether.

El climb no comprueba espacio libre: `ArmLedge.climb_offset` debe colocarse sobre una superficie
despejada. Es el mismo contrato de recorrido libre que tienen `Mover` y los otros agarres del Brazo.

## Tuning

Los valores globales viven en `ArmTuning`: rango y conos de lock, tamano/brillo del circulo y el
80% de wall jump. Cada `ArmLedge` declara largo, pose colgada, velocidad lateral, snap, margen de
extremo, umbral del input hacia la pared, destino y duracion de trepada.

La escena reusable es `world/interactables/arm_ledge.tscn`. Su barra fucsia solo aparece en el
editor como preview del tramo; el juego muestra el borde real del nivel y el circulo de lock-on.

## VFX

El circulo usa `visual/ledge_lock_marker.gdshader`: base ancha + highlight pulsante en un solo quad
billboard, `blend_mix`, sin samplers ni luces. Durante el agarre se reutiliza `VfxTether.configure_arm`
con `World.COLOR_ARM_INTERACT`; no hay un efecto paralelo.

## Verificacion

`tools/check_arm_ledge.gd` vigila la orientacion, el clamp a las puntas, el rango de 3 m, la salida
al 80%, el aro procedural y la conexion con el tether. El sistema queda E2 hasta aprobar jugando
el snap, el recorrido lateral, la lectura de extremos y la trepada.

## Relacionado

- [[Traversal]]
- [[brazo-traversal|Brazo Traversal]]
- [[Wall Slide y Wall Jump]]
- [[VFX]]

---
title: Dummy de Combos
tags:
  - egoist
  - enemigo
  - combate
  - sistema
status: active
system_status: E2
hito: H1
---

# Dummy de Combos

Blanco para practicar combos. Es el `GroundedEnemy` animado de siempre (el maniqui UAL2), asi que
recibe stun, launch, juggle, knockback y **se levanta con el mismo clip que los enemigos**
(`ragdoll_recovery` del [[Stun]]). Le quita tres cosas y le agrega una:

- **Sin IA ni ataques**: no arma el arbol de LimboAI (`_setup_limbo_backend` vacio), PASSIVE, sin
  esquive, sin castigo de recuperacion, sin contraataque con armadura y sin armadura. La espada del
  `MeleeAttack` heredado queda oculta.
- **Vida infinita**: cada golpe se descuenta y `Health.refill()` la rellena en la misma senal
  `damaged`, antes de que Health mire si llego a 0. Nunca emite `died` y el stun del golpe entra igual.
- **Brazo-link**: habilitado como veloz/intermedia (`apex_arm_response = PULL_ENEMY`). Pulsar el
  Brazo durante la estrella fucsia de 0.25 s del push Dash aereo lo atrae al Player, sin exigir impacto.
  En el Inspector se puede elegir `PULL_PLAYER` para practicar la respuesta de la capsula fuerte.
- **Vuelve a su lugar**: `return_delay` segundos despues del ultimo golpe, ya en el piso, fuera de
  stun y levantado, camina a donde lo pusieron en el nivel (`GroundLocomotion.home_position()`), se
  planta en seco a `home_tolerance` m y encara al Player.

## Donde vive

- `enemies/dummy/training_dummy.tscn`: escena heredada de `enemies/grounded_enemy.tscn`.
- `enemies/dummy/training_dummy.gd`: `TrainingDummy extends GroundedEnemy`.
- Para usarlo se instancia la escena en un nivel. El punto donde queda es su lugar.

## Knobs (`@export` en la escena, como el resto de los enemigos)

| Knob | Valor | Que hace |
|---|---|---|
| `return_delay` | 1.0 s | Tiempo sin recibir golpes antes de volver. |
| `home_tolerance` | 0.3 m | Distancia a su lugar a la que se planta. |

## Relacionado

- [[Enemigos]]
- [[Stun]]
- [[Escena Prueba Enemigos]]

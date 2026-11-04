---
title: Pruebas de Pelea del Ecosistema
tags:
  - egoist
  - ia
  - enemigo
  - herramienta
status: active
---

# Pruebas de Pelea del Ecosistema

Resultados medidos de enemigos peleando **entre ellos** en la [[Escena Prueba IA]] (F10), escenario
"Eco: simulación libre", con el Player apagado. Pedido de Tutupa (*2026-11-04*): probar la pelea y las
armaduras, ver qué ataques conectan, dónde y por qué fallan, y qué proyectiles no rompen armadura.
Es la lista de qué mejorar de la [[IA]], los [[Ataques Enemigos]] y el [[Ecosistema Vivo]].

> [!info] Cómo se midió
> `tools/eco_combat_probe.gd`: sonda que se cuelga de la arena con `game_eval` y anota cada golpe
> (daño crudo y real, armadura de locura, stun, guardia), cada ventana de la hoja (conecta o no, a qué
> distancia arrancó) y cada proyectil. Corre rondas de hasta 3 duelos a la vez (zonas A, B, C) hasta que
> muere uno por zona (timeout 150-180 s) y escribe `user://eco_probe_N.json`. Siempre **loco (cordura 0)
> contra cuerdo (cordura 100 %)**: es el único par del mismo nivel que pelea (dos cuerdos no se atacan; dos
> locos se fusionan en vivo).

## Resultados

| Iteración | Combates | Ganó el loco | Duración | Nota |
|---|---|---|---|---|
| 1 · veloz vs veloz N1 | 2 | 2/2 | 32-59 s | el loco termina con 60-67/75 |
| 2 · intermedia vs intermedia N1 | 6 | 2/2 que terminaron | 50-64 s | **4 timeouts** de 150 s sin muerte |
| 3 · fuerte vs fuerte N1 | 6 | 6/6 | 60-114 s | el loco casi sin daño (127/130) |
| 4 · mezclados N1 | 6 | 5/6 | 48-128 s | solo ganó una fuerte cuerda (130 vida) a una veloz loca (75) |
| 5 · mezclados N3 | 6 | 6/6 | 14-47 s | casi todo conecta |

### Qué conecta (ventanas de la hoja que pegan / total)

| Ataque | N1 | N3 | Por qué falla |
|---|---|---|---|
| Veloz combo | 25-40 % | 96 % | tira los 3 golpes enteros aunque el rival ya se fue de rango |
| Veloz deep dash | 58-90 % | 96 % | el más fiable |
| Veloz dash launcher | 0-33 % | 91 % | a veces arranca con el target a 12 m |
| Intermedia combo | 49-75 % | 80 % | el rival retrocede a "esperar afuera" |
| Intermedia heavy (`esfera_heavy_sequence`) | **4-22 %** | 53 % | arranca con el rival a 5-9 m: queda corto |
| Fuerte combo | 49-50 % | 45 % | arrancó con el target a 10-13 m |
| Fuerte uppercut | 20-28 % | 57 % | sale a ~5.4 m y queda corto |
| Fuerte pusher (`esfera_pusher_sequence`) | 17-37 % | 40 % | idem, ~5.4 m |

**Lectura:** en N1 la velocidad de ataque al 50 % ([[Ecosistema Vivo]] > "Velocidad de ataque por
nivel") hace que el rival salga del alcance durante el windup; en N3 (90 %) el mismo ataque conecta casi
siempre. Los heavy/uppercut/pusher además se eligen desde más lejos de lo que llegan.

### Armadura de locura

- El loco N1-3 aguanta 3 golpes sin stun y come la mitad del daño. El cuerdo no tiene nada: casi cada golpe
  del loco lo stunea. Resultado: **el loco gana ~95 % de los duelos**, sea cual sea la cápsula.
- **Rompen la armadura** solo el dash launcher de la veloz (7 de 7 en N1 mezclado, 17 en N3) y el uppercut
  de la fuerte (por diseño, `breaks_madness_armor`). Rara vez el combo fuerte (cuando ya estaba agotada).
- **Ningún proyectil la rompe**: de los proyectiles del cuerdo al loco, todos los que conectan los absorbe
  (24/24 intermedia N1, 17 de la fuerte, 6 en N3).

### Proyectiles contra enemigos

- Hacen **1 de daño** (`Projectile._enemy_hits` = 1) contra 5-15 del melee: 65 impactos de intermedia = 53
  de daño. Conectan 50-60 %, stunean poco (7 de 65).
- El "proyectil" de la fuerte es el del `GrabAttack` (13 al Player, 1 a enemigos).
- El golpe de 15 de la fuerte es el `SlamAttack` (`impact_damage`): el que más daño hace, stunea 8 de 10.

### IA

- El estado `EVADE` se usa también para espaciar ("pausa entre combos", "ningún ataque listo: retrocede",
  "espera afuera a que termine su combo"): 74-165 entradas por iteración, la mayoría no son esquives. Los
  esquives reales ("le tiraron un golpe de frente y lo vio venir") son 2-7 por iteración.
- Parpadeo de estado: el mismo `EVADE` se reingresa cada ~0.03 s ("ningún ataque listo a 1.9 m … retrocede").
- Huecos largos deambulando a 10-15 m con "ningún ataque listo" (sobre todo la intermedia): de ahí los timeouts.
- **Azar idéntico entre individuos**: en las zonas A y C dos duelos iguales hicieron exactamente los mismos
  eventos en el mismo instante. La IA no varía entre enemigos con la misma escena y el mismo setup.

## Bugs encontrados

- **Arreglado** (*2026-11-04*): `Projectile._on_area_entered` casteaba `_shooter` ya liberado (el tirador
  murió con el tiro en vuelo, o la arena lo reinició) → el juego se frenaba en el debugger. Guarda
  `is_instance_valid(_shooter)` al entrar a `_on_body_entered` / `_on_area_entered`.
- **Abierto**: `enemy_base.gd:1940` (`_die`) cambia `monitorable` dentro de una señal de física: error en el
  log en cada muerte ("usar set_deferred").

## Para mejorar (propuestas de Claude, sin confirmar)

- Que el cuerdo tenga alguna respuesta a la locura (o que la locura dé menos), si no el loco gana siempre.
- Cortar un combo cuando el target salió de rango, en vez de tirar los 3 golpes al aire.
- Alinear la banda de selección del heavy / uppercut / pusher con su alcance real.
- Decidir si los proyectiles entre enemigos deben hacer más que 1 y si alguno rompe locura.
- Separar el espaciado del estado `EVADE` (o no reingresarlo cada tick).
- Variar el azar por individuo.

## Relacionado

- [[Escena Prueba IA]]
- [[Ecosistema Vivo]]
- [[Ataques Enemigos]]
- [[IA]]
- [[Stun]]

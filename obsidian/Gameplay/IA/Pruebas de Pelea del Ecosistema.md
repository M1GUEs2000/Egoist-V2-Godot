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
> distancia arrancó) y cada proyectil. Las primeras tandas corrían rondas de hasta 3 duelos a la vez (zonas A, B,
> C; timeout 150-180 s); desde la quinta, una cola que arranca la pelea siguiente apenas se libera una zona
> (`run_flow`). Escribe `user://eco_probe_N.json` y un latido a disco que dice si la física aguanta. Siempre **loco (cordura 0)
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

## Segunda tanda (tras los cambios del 2026-11-04)

Cambios pedidos por Tutupa: el loco **debe** ganar el 1v1 (los cuerdos ganan por número, los locos por
fuerza); hoja más grande en los remates del launcher (`follow_up_blade_scale` 2.0); esquive veloz 50 % /
intermedia 33 % / fuerte 15 % con i-frames desde el arranque en el 75 / 40 / 25 % del esquive; espaciado
en su propio estado `SPACING`; proyectiles contra enemigos con el daño de su cápsula (5 / 8 / 13).
18 combates: iguales N1 (con el loco de cada lado), mezclados N1 y N3 (`user://eco_probe_6.json`).

- **Gana el loco 17 de 17** que terminaron; 1 timeout (intermedia vs intermedia, el cuerdo a 4 de vida).
  Peleas más cortas: veloz vs veloz 20 s (antes 32-59), N3 10-53 s.
- **Remates del launcher arreglados**: en N1 conectan 29 golpes en el aire y falla 1 ventana (antes 3 de 8
  combos completos). En total 52/53 ventanas.

| Ataque | Sale | Conecta (ventanas) |
|---|---|---|
| Veloz combo | 51 | 67 % (antes 25-40 % en N1) |
| Veloz dash launcher | 20 | 98 % |
| Veloz deep dash | 16 | 82 % |
| Veloz tiro (`RiseShotAttack`) | 41 | 22/38 proyectiles |
| Intermedia heavy | **71** (lo que más saca) | 36 % |
| Intermedia combo | 19 | 54 % |
| Intermedia proyectil | 71 | 36/68 |
| Fuerte agarre (`GrabAttack`) | 35 | 19/32 proyectiles |
| Fuerte uppercut | 28 | **32 %** |
| Fuerte pusher | 20 | 40 % |
| Fuerte slam | 17 | 13 golpes de 15, stunean 11 |
| Fuerte combo | 15 | 49 % |

- **Esquives reales**: 17 en 18 peleas (veloz 7, intermedia 7, fuerte 3). Golpes de hoja perdidos por
  i-frames: 2. Con la locura bajando la chance (×0.2 al loco) casi solo esquiva el cuerdo.
- **Proyectiles**: ahora pesan — intermedia 258 de daño real, fuerte 193, veloz 84.
- **Sigue**: `SPACING` entra 145-264 veces por tipo (alterna con otros estados); el heavy de la intermedia
  es lo que más sale y conecta solo 36 %; uppercut y pusher siguen cortos (~5.4 m).

## Tercera tanda: un loco contra el grupo (*2026-11-04*)

Pedido de Tutupa: probar que "los cuerdos tienen la ventaja en números y los locos en fuerza". 12 tandas en
N1, cada una con 2v1, 3v1 y 4v1 a la vez (zonas A, B, C). El loco va solo; los cuerdos son: de su tipo,
fuertes, intermedias y variados al azar. `user://eco_probe_7_rondas1-5.json`, `eco_probe_8_rondas6-9.json`,
`eco_probe_9.json`.

| Loco | 2v1 gana el loco | 3v1 | 4v1 |
|---|---|---|---|
| veloz | 3/4 (pierde solo contra 2 fuertes) | 0/4 | 0/4 |
| intermedia | 0/4 | 0/4 | 0/4 |
| fuerte | 3/4 (pierde contra 2 fuertes) | 0/4 | 1/4 (mató a 4 intermedias) |

- **La regla se cumple desde 3v1**: el loco muere casi siempre (1 de 24). En 2v1 la veloz y la fuerte locas
  suelen ganar; la intermedia loca no gana nunca, ni 2v1.
- **La intermedia es la más floja** de las tres: pierde todos sus duelos de grupo y en 1v1 fue la de los timeouts.
- Las peleas de grupo duran 18-150 s; el 4v1 termina antes (18-52 s salvo la fuerte loca).

## Cuarta tanda: 540 peleas y la formula (*2026-11-04*)

Pedido de Tutupa: datos suficientes para sacar una probabilidad y "dejarlo a la chance": si el jugador no
ve la pelea, la resuelve una formula. Antes de correr cambio la armadura de locura: golpes sin stun por
capsula (veloz 1, intermedia 2, fuerte 3), recarga 4 s, el loco pierde el 50 % del esquive (antes 80 %)
— ver [[Ecosistema Vivo]] > "Locura en combate".

Se agregaron 6 zonas a la arena (D-I, 9 en total): 9 peleas a la vez, 60 rondas, ~1 h 35 min.
Cuerdos de tipo al azar. `user://eco_probe_formula.json` (campo `data`: una fila por pelea con
tipos, nivel, ganador, duracion y vida que le queda a cada uno).

| Loco | 1v1 | 2v1 | 3v1 | 4v1 |
|---|---|---|---|---|
| N1 veloz | 30/30 | 8/30 (27 %) | 0/30 | 0/30 |
| N1 intermedia | 24/27 (89 %) | 3/28 (11 %) | 1/30 | 0/30 |
| N1 fuerte | 30/30 | 24/30 (80 %) | 4/30 (13 %) | 0/30 |
| N2 veloz / intermedia / fuerte | 15/15 cada una | 6/15 · 10/15 · 15/15 | — | — |
| N3 veloz / intermedia / fuerte | 15/15 cada una | 6/15 · 4/15 · 14/15 | — | — |

5 timeouts (de 150 s) en 540. Con 30 por casilla el margen es ±15-18 puntos; con 15, ±25 (las N2/N3
de la intermedia 67 % y 27 % son el mismo numero con ruido).

- **El 1v1 lo gana el loco siempre** (salvo 3 intermedias N1). **Desde 3v1 pierde siempre**. El 2v1 depende del
  tipo: la fuerte loca lo gana (80-100 %), la veloz 27-40 %, la intermedia 11-27 %.
- **Azar entre individuos, sin probar**: todos usan el `randf()` global y la personalidad sale al azar por
  ficha, asi que deberia ser independiente. Pero el "24 a 6" de la casilla N1 fuerte 2v1 no lo prueba: los
  cuerdos eran de tipo al azar, no era el mismo setup.
- **4 de las 540 no valen**: al final habia un cuerpo de mas, con la vida llena (una veloz de 94.5, la vida
  exacta de una veloz N2). El loco se **fusiono** en plena pelea y la sonda lo anoto como "MUERE EL LOCO", porque
  el fusionado nace con cordura 0.5 y cuenta como cuerdo. Con quien se fusiono no se sabe: habia un solo loco
  por zona. Desde la quinta tanda la sonda lo detecta y repite la pelea (0 fusiones en 270).
- Duracion media: 1v1 34-65 s; 2v1 48-65 s; 4v1 31-52 s (mas cuerdos, mas corta).

| Ataque | Sale | Conecta (ventanas) |
|---|---|---|
| Veloz combo | 2078 | 60 % |
| Veloz dash launcher | 1043 | 89 % |
| Veloz deep dash | 1118 | 74 % |
| Intermedia combo | 1091 | 67 % |
| Intermedia heavy | 2547 (lo que mas saca) | **37 %** |
| Fuerte combo | 739 | 59 % |
| Fuerte uppercut | 1132 | 44 % |
| Fuerte pusher | 881 | 46 % |
| Proyectiles (veloz / intermedia / fuerte) | 1859 / 2430 / 1773 | 57 / 53 / 47 % |

### La formula de la armadura vieja

> [!warning] Ya no vale
> Se ajusto con la armadura por golpes. La vigente esta en la quinta tanda: [[#La formula]].

*Modelo de Claude ajustado a los datos (sin confirmar por Tutupa).* Es la ley cuadratica de Lanchester:
un bando pesa su vida total por su fuerza total, asi que los numeros cuentan al cuadrado.

```
poder de un bando = (suma de vida) × (suma de fuerza)
  vida:   la de su capsula por nivel (75 / 100 / 130 × 1.2^(nivel-1))
  fuerza: veloz 1.00 · intermedia 0.41 · fuerte 0.85
  loco:   su poder × locura (veloz 2.77 · intermedia 5.04 · fuerte 3.96) × 1.16^(nivel-1)
P(gana el bando A) = poderA^k / (poderA^k + poderB^k),   k = 4.4
```

- Acierta el ganador en **487 de 535** peleas (91 %), pero medido sobre las mismas peleas del ajuste, y una
  regla simple acierta ~90 % (conteo a mano): **no es una validacion**. El error medio por casilla es de 4 puntos.
- Ejemplo: veloz loca N1 (75 × 1 × 2.77 = 208) contra 1 veloz cuerda (75 × 1 = 75) → 99 %; contra 2
  veloces (150 × 2 = 300) → 16 %; contra 2 fuertes (260 × 1.7 = 442) → 4 %.
- La **fuerza** sale de los datos, no de un DPS calculado. La intermedia (0.41) es la mas floja: su heavy es
  lo que mas tira y conecta solo 37 %.
- El **multiplicador de locura** junta todo lo que da la locura (mitad de daño, golpes sin stun, menos
  esquive). La intermedia lo tiene mas alto (5.04) porque compensa su fuerza baja en el 1v1.
- Ajuste: `python tools/eco_formula_fit.py tools/eco_formula_data.json` (maxima verosimilitud; las 540 filas
  quedan en el repo). Un modelo con una sola locura para las tres
  ajusta peor (AIC 232 contra 220).
## Quinta tanda: armadura por puntos, primera mitad (*2026-11-04*)

Pedido de Tutupa: repetir la prueba con la armadura nueva ([[Ecosistema Vivo]] > "Locura en combate",
[[Capsulas]] > "Armadura de nacimiento"). **270 peleas, la mitad del plan de 540**: 15 por casilla en N1 y
7-8 en N2/N3, cuerdos de tipo al azar, limite 120 s, cola sin rondas (`run_flow`). Los numeros de la cuarta
tanda ya no valen: cambio la armadura.

- **10 zonas, no 18**: con 18 el juego cayo a 9-20 FPS; Tutupa lo bajo a 10. Con 10 la fisica se mantuvo en
  59.8-60 ticks por segundo toda la corrida (37-145 FPS), asi que los resultados valen: `World.now()` corre con
  reloj real, y si la fisica se atrasa, cooldowns y recargas van mas rapido que los cuerpos.
- Duro **20 min**, sin paradas. 3 timeouts, 0 fusiones. Filas en `tools/eco_formula_data_armadura.json`.
- **Antes de correr** se comprobo la armadura con golpes directos a capsulas reales, y todo dio lo esperado: la
  loca aguanta veloz 3/2/2, intermedia 4/3/3, fuerte 6/4/4 golpes (de veloz / intermedia / fuerte) y el
  siguiente la stunea; el golpe especial stunea, cobra 0.75 y los remates no cobran mas; con las dos armaduras
  recibe el 40 %; velocidad N1 0.625; dado 70/30 y 60/30/10.

| Loco | 1v1 | 2v1 | 3v1 | 4v1 |
|---|---|---|---|---|
| N1 veloz | 15/15 | 9/15 (60 %; antes 27 %) | 0/15 | 0/15 |
| N1 intermedia | 14/14 | 8/14 (57 %; antes 11 %) | 1/15 (7 %) | 0/15 |
| N1 fuerte | 15/15 | 13/15 (87 %; antes 80 %) | 5/15 (33 %; antes 13 %) | 0/15 |
| N2 veloz / intermedia / fuerte | 8/8 · 7/7 · 8/8 | 3/7 · 3/7 · 7/7 | — | — |
| N3 veloz / intermedia / fuerte | 8/8 · 7/8 · 8/8 | 1/7 · 2/7 · 6/7 | — | — |

Con 15 por casilla el margen es de unos ±25 puntos; con 7-8, mas de ±30. Las N2/N3 son orientativas.

- **El 1v1 lo sigue ganando el loco** (90 de 91). **El 4v1 lo pierde siempre** (0 de 45).
- **El 2v1 de N1 se volvio pareja** para la veloz y la intermedia. La intermedia loca, que no ganaba nunca,
  ahora gana la mitad: es lo que mas cambio. El salto es grande aun con el margen.
- **La fuerte loca empieza a ganar 3v1** (33 %). Las otras dos no.
- **Las peleas no se alargaron**: se acortaron. 1v1 26-48 s (antes 34-65), 2v1 39-58 s (antes 48-65), 4v1
  24-52 s. Lectura de Claude: el +25 % de velocidad del loco pesa mas que la armadura de los cuerdos.
- **Los 3 timeouts son de la intermedia** loca contra intermedias cuerdas: el mismo hueco de siempre.
- La armadura trabaja mucho: se comio 1515 stuns la de nacimiento y 1185 la de locura. Los golpes especiales
  la pasaron unas 620 veces; casi todos los de la veloz (542), que tiene un launcher que conecta 90 %. El
  uppercut de la fuerte, 78.

| Ataque | Sale | Conecta (ventanas) |
|---|---|---|
| Veloz combo | 987 | 63 % |
| Veloz dash launcher | 455 | 90 % |
| Veloz deep dash | 522 | 78 % |
| Intermedia combo | 521 | 78 % |
| Intermedia heavy | 1235 (lo que mas saca) | **40 %** |
| Fuerte combo | 408 | 73 % |
| Fuerte uppercut | 445 | 52 % |
| Fuerte pusher | 364 | 50 % |
| Proyectiles (veloz / intermedia / fuerte) | 809 / 1143 / 815 | 52 / 53 / 47 % |

### La formula

*Modelo de Claude ajustado a los datos (sin confirmar por Tutupa). Con 267 peleas: se reajusta al sumar la otra
mitad.* Reemplaza a la de la cuarta tanda. Sigue siendo la ley cuadratica de Lanchester:

```
poder de un bando = (suma de vida efectiva) × (suma de fuerza)
  vida efectiva: la real de su tipo y nivel × (1 + 0.062 × puntos de armadura de nacimiento)
  fuerza: veloz 1.00 · intermedia 0.66 · fuerte 0.92
  loco:   su poder × 4.84 (el mismo para las tres)
P(gana el bando A) = poderA^k / (poderA^k + poderB^k),   k = 4.62
```

| Vida | N1 | N2 | N3 |
|---|---|---|---|
| Veloz | 75 | 94.5 | 119 |
| Intermedia | 100 | 110 | 121 |
| Fuerte | 130 | 156 | 187 |

- **Sobre peleas que no vio** (validacion cruzada de 5 partes): acierta **240 de 267 (90 %)**. Una regla simple
  ("gana lo que mas gano en esa casilla de tipo de loco y cantidad") acierta 223 (84 %). La formula aporta 6
  puntos, y casi todos en el 2v1 y 3v1: el resto se adivina solo. Error medio por casilla: 5 puntos.
- Ejemplo: veloz loca N1 sin armadura (75 × 1 × 4.84 = 363) contra 1 veloz cuerda (75) → 99.9 %; contra 2
  veloces (150 × 2 = 300) → 71 %; contra 2 fuertes con 3 puntos (308 × 1.84 = 567) → 11 %.
- **Una sola locura para las tres** alcanza ahora (AIC 124 contra 126 del modelo con una por tipo). Antes la
  intermedia necesitaba la suya: la armadura por puntos la emparejo. Su fuerza subio de 0.41 a 0.66.
- **La armadura de nacimiento pesa poco**: cada punto vale +6 % de vida. Lo que decide es la locura.
- La vida sale de los datos: la intermedia crece ×1.10 por nivel y la fuerte ×1.20. La veloz, ×1.26 (el ×1.2 de
  `level_health_growth` y su sinergia encima). `tools/eco_formula_fit.py` ya no asume un factor.
- Ajuste: `python tools/eco_formula_fit.py tools/eco_formula_data_armadura.json` (acepta varios archivos: la otra
  mitad se suma como segundo argumento).
- **Falta**: la otra mitad (ver abajo), llevarla al codigo (una funcion en `EcologyTuning` con estos
  numeros como knobs) y que `EcosystemPopulation` la use para las peleas lejos del jugador. Solo cubre loco
  contra cuerdos del mismo nivel; los locos de nivel 4-5 y las peleas con sinergia no se midieron.

> [!todo] La otra mitad
> Mismas 270: 15 por casilla en N1 y 7-8 en N2/N3 con los 7 y los 8 cambiados, para llegar a 15 en cada una.
> F10, sonda con `CACHE_MODE_REPLACE`, `run_flow(peleas, "user://eco_probe_armadura_2.json", 10)`. Ojo: un
> `game_eval` no puede esperar mas de 8 s; si se pasa, su continuacion frena el juego.

## Bugs encontrados

- **Arreglado** (*2026-11-04*): `Projectile._on_area_entered` casteaba `_shooter` ya liberado (el tirador
  murió con el tiro en vuelo, o la arena lo reinició) → el juego se frenaba en el debugger. Guarda
  `is_instance_valid(_shooter)` al entrar a `_on_body_entered` / `_on_area_entered`.
- **Arreglado** (*2026-11-04*): `RangedAttack._drop_freed_target` chequeaba `_target != null and not
  is_instance_valid(_target)`, pero un objeto liberado compara igual a null: nunca lo limpiaba y `launch`
  frenaba el juego cuando el target moría en la carga. Ahora solo `is_instance_valid`.
- **Arreglado** (*2026-11-04*): `SlamAttack._pass_through_target` casteaba el target liberado; y
  `MeleeAttack._target_is_airborne` lo leía sin guarda.
- **Arreglado** (*2026-11-04*): `player_arm_grab.gd` (`_reach_interactable` y `_reach_enemy`) usaba el
  mismo `!= null and not is_instance_valid`: liberado nunca se limpiaba. Ahora `typeof(x) == TYPE_OBJECT`
  (sigue en TYPE_OBJECT liberado; TYPE_NIL solo si no hay nada). Comprobado en vivo: liberado `== null` da true.
- **Arreglado** (*2026-11-04*): `EnemyBase._die` cambiaba `monitorable`/`monitoring` dentro de una señal
  de fisica: ahora `set_deferred`.
- **Arreglado** (*2026-11-04*): si el target del `SlamAttack` (o el enemigo clavado por `SwordStab`) se
  liberaba durante el ataque, la excepcion de colision quedaba en el otro cuerpo con un RID muerto
  (`enemy_base.gd:621` "Parameter body is null" al listar excepciones). Ahora se guarda el RID y se quita
  con `PhysicsServer3D.body_remove_collision_exception`.
- **Arreglado** (*2026-11-04*): si el **dueño** del `SlamAttack` se liberaba a mitad del slam, la excepcion
  quedaba en el target con un RID muerto: ~170 errores "Parameter body is null" en
  `_sync_player_air_pass` (`get_collision_exceptions`) en 270 peleas, cada vez que el sobreviviente saltaba. El
  arreglo anterior solo cubria al target liberado. Ahora `SlamAttack._exit_tree` la quita. No cambia ningun
  resultado: era ruido del log. Comprobado en vivo: 1 excepcion, liberado el dueño, 0.
- **Arreglado** (*2026-11-04*): lo mismo con el Player: un enemigo liberado en el aire le dejaba su excepcion
  (`_sync_player_air_pass`), y reventaria en `PlayerWallSlide.assist_snap`. Ahora `EnemyBase._exit_tree`.
- **Arreglado** (*2026-11-04*, sonda): `_zone_bodies` contaba los cuerpos por liberar, y la pelea siguiente en
  esa zona se anotaba la armadura de los viejos. Se corrigio antes de correr.
- **Abierto (motor)**: `jolt_area_3d.cpp:151` "ref_count <= 0", varias veces en 20 min de peleas; y
  `LimboDebugger::unregister_bt_instance` en cada reinicio de escenario (es el debugger del editor, no el juego).

## Para mejorar (propuestas de Claude, sin confirmar)

- ~~Que el cuerdo tenga respuesta a la locura~~: descartado, Tutupa (*2026-11-04*): está bien que el loco
  gane el 1v1; los cuerdos tienen la ventaja en números.
- Cortar un combo cuando el target salió de rango, en vez de tirar los 3 golpes al aire.
- Alinear la banda de selección del heavy / uppercut / pusher con su alcance real.
- Decidir si los proyectiles entre enemigos deben hacer más que 1 y si alguno rompe locura.
- Separar el espaciado del estado `EVADE` (o no reingresarlo cada tick).
- ~~Variar el azar por individuo~~: no hacia falta, ya es independiente (ver cuarta tanda).

## Relacionado

- [[Escena Prueba IA]]
- [[Ecosistema Vivo]]
- [[Ataques Enemigos]]
- [[IA]]
- [[Stun]]

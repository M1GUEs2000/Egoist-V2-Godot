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
  por zona, asi que seria con el de otra (en la quinta tanda se vio una entera, zonas H y A). Desde la quinta tanda la sonda lo detecta y repite la pelea (0 fusiones en 270).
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
> Se ajusto con la armadura por golpes. La vigente esta en la undecima tanda: [[#La formula]].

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
- Un modelo con una sola locura para las tres
  ajusta peor (AIC 232 contra 220).
## Quinta tanda: armadura por puntos (*2026-11-04 y 05*)

Pedido de Tutupa: repetir la prueba con la armadura nueva ([[Ecosistema Vivo]] > "Locura en combate",
[[Capsulas]] > "Armadura de nacimiento"). **540 peleas en dos corridas de 270**: 30 por casilla en N1 y 15 en
N2/N3, cuerdos de tipo al azar, limite 120 s, cola sin rondas (`run_flow`). Los numeros de la cuarta tanda ya no
valen: cambio la armadura.

- **10 zonas, no 18**: con 18 el juego cayo a 9-20 FPS; Tutupa lo bajo a 10. Con 10 la fisica se mantuvo en
  58-60 ticks por segundo las dos corridas (33-145 FPS), asi que los resultados valen: `World.now()` corre con
  reloj real, y si la fisica se atrasa, cooldowns y recargas van mas rapido que los cuerpos.
- Duraron **20-21 min** cada una, sin paradas. 5 timeouts y 1 fusion, que toco 2 peleas (se repitieron). Filas en
  `tools/eco_formula_data_armadura.json` y `tools/eco_formula_data_armadura_2.json`.
- **Antes de correr** se comprobo la armadura con golpes directos a capsulas reales, y todo dio lo esperado: la
  loca aguanta veloz 3/2/2, intermedia 4/3/3, fuerte 6/4/4 golpes (de veloz / intermedia / fuerte) y el
  siguiente la stunea; el golpe especial stunea, cobra 0.75 y los remates no cobran mas; con las dos armaduras
  recibe el 40 %; velocidad N1 0.625; dado 70/30 y 60/30/10.

| Loco | 1v1 | 2v1 | 3v1 | 4v1 |
|---|---|---|---|---|
| N1 veloz | 30/30 | 15/30 (50 %; antes 27 %) | 0/30 | 0/30 |
| N1 intermedia | 28/29 | 15/27 (56 %; antes 11 %) | 1/30 (3 %) | 0/30 |
| N1 fuerte | 30/30 | 24/30 (80 %; antes 80 %) | 7/30 (23 %; antes 13 %) | 0/30 |
| N2 veloz / intermedia / fuerte | 15/15 · 14/14 · 15/15 | 6/15 · 5/15 · 14/15 | — | — |
| N3 veloz / intermedia / fuerte | 15/15 · 14/15 · 15/15 | 5/15 · 3/15 · 11/15 | — | — |

Con 30 por casilla el margen es de unos ±18 puntos; con 15, unos ±25. Sin contar timeouts.

- **El 1v1 lo sigue ganando el loco** (176 de 178). **El 4v1 lo pierde siempre** (0 de 90).
- **El 2v1 de N1 se volvio pareja** para la veloz y la intermedia. La intermedia loca, que no ganaba nunca,
  ahora gana la mitad: es lo que mas cambio, y el salto supera el margen. La fuerte loca no cambio: 80 %.
- **La fuerte es la unica que gana 3v1 con algo de frecuencia** (23 %). La primera mitad decia 33 %; la segunda,
  13 %: entre mitades las casillas de 15 se movieron hasta 20 puntos, por azar.
- **El 2v1 depende de contra quien.** La fuerte loca gana 100 % contra dos veloces o dos intermedias, 50 % contra
  dos fuertes. La veloz loca: 7 de 7 contra dos intermedias, 0 de 8 contra dos fuertes. Son casillas de 2 a 20
  peleas.
- **Las peleas no se alargaron**: se acortaron. 1v1 27-46 s (antes 34-65), 2v1 41-54 s (antes 48-65), 4v1
  28-51 s. Lectura de Claude: el +25 % de velocidad del loco pesa mas que la armadura de los cuerdos.
- **Los 5 timeouts son de la intermedia** loca, contra grupos con otra intermedia: el mismo hueco de siempre.
- **La fusion se vio entera**: dos locos de las zonas H y A se fusionaron en plena pelea. Apoya que los "cuerpos
  de mas" de la cuarta tanda eran fusiones entre locos de zonas vecinas. La sonda repitio las dos peleas.
- La armadura trabaja mucho: se comio 3040 stuns la de nacimiento y 2452 la de locura. Los golpes especiales
  la pasaron unas 1260 veces; casi todos los de la veloz (1060), que tiene un launcher que conecta 89 %. La
  fuerte, 192.

| Ataque | Sale | Conecta (ventanas) |
|---|---|---|
| Veloz combo | 2016 | 63 % |
| Veloz dash launcher | 967 | 89 % |
| Veloz deep dash | 1150 | 75 % |
| Intermedia combo | 1064 | 78 % |
| Intermedia heavy | 2380 (lo que mas saca) | **40 %** |
| Fuerte combo | 853 | 72 % |
| Fuerte uppercut | 963 | 51 % |
| Fuerte pusher | 756 | 50 % |
| Proyectiles (veloz / intermedia / fuerte) | 1694 / 2148 / 1605 | 54 / 52 / 48 % |

### La formula de la quinta tanda

> [!warning] Ya no vale
> Se ajusto con otra vida, otro dano y otra armadura de locura. La vigente esta en la undecima tanda: [[#La formula]].

*Modelo de Claude ajustado a los datos (sin confirmar por Tutupa). Con las 535 peleas que tuvieron ganador.*
Reemplaza a la de la cuarta tanda y a la de la primera mitad. Sigue siendo la ley cuadratica de Lanchester:

```
poder de un bando = (suma de vida efectiva) × (suma de fuerza)
  vida efectiva: la real de su tipo y nivel × (1 + 0.029 × puntos de armadura de nacimiento)
  fuerza: veloz 1.00 · intermedia 0.58 · fuerte 0.87
  loco:   su poder × locura × 0.89^(nivel - 1)
          locura: veloz 4.44 · intermedia 5.53 · fuerte 4.56
P(gana el bando A) = poderA^k / (poderA^k + poderB^k),   k = 4.58
```

| Vida | N1 | N2 | N3 |
|---|---|---|---|
| Veloz | 75 | 94.5 | 119 |
| Intermedia | 100 | 110 | 121 |
| Fuerte | 130 | 156 | 187 |

| Sobre peleas que no vio | Formula | Una sola locura | Regla simple |
|---|---|---|---|
| Validacion cruzada, 5 partes | **479/535 (90 %)** | 460 (86 %) | 465 (87 %) |
| Ajusta la 1.ª corrida, predice la 2.ª | 235/268 (88 %) | 236 (88 %) | 234 (87 %) |
| Ajusta la 2.ª corrida, predice la 1.ª | 242/267 (91 %) | 239 (90 %) | 231 (87 %) |

- **Aporta menos de lo que parecia.** Con la primera mitad daba 6 puntos sobre la regla simple ("gana lo que mas
  gano en esa casilla de tipo de loco y cantidad"); con las 535 son **3**. Esa regla ya acierta 87 %, porque el
  1v1 y el 4v1 se adivinan solos. Error medio por casilla: 3 puntos.
- **Cambio el modelo**: con la primera mitad alcanzaba una sola locura; con todas gana el de una por tipo y un
  factor por nivel (AIC 255 contra 257, y 19 peleas mas en la validacion). La intermedia vuelve a necesitar la
  suya. El factor 0.89 dice que el loco pierde ventaja al subir de nivel.
- **La armadura de nacimiento no se distingue de cero**: con remuestreo, cada punto vale entre 0 y +24 % de
  vida (modelo de una locura). El 2v1 tampoco muestra escalera: fuerte loca con 3 / 4 / 5 puntos gana 78 / 95 /
  60 %. El 0.029 es el mejor numero que hay, no uno firme. Lo que decide es la locura.
- Ejemplo: veloz loca N1 sin armadura (75 × 1 × 4.44 = 333) contra 2 veloces (150 × 2 = 300) → 62 %; contra 2
  fuertes con 3 puntos (283 × 1.74 = 492) → 14 %.
- La vida sale de los datos: la intermedia crece ×1.10 por nivel y la fuerte ×1.20. La veloz, ×1.26 (el ×1.2 de
  `level_health_growth` y su sinergia encima). `tools/eco_formula_fit.py` ya no asume un factor.
- **Falta**: llevarla al codigo (una funcion en `EcologyTuning` con estos numeros como knobs) y que
  `EcosystemPopulation` la use para las peleas lejos del jugador. Solo cubre loco contra cuerdos del mismo nivel;
  los locos de nivel 4-5 y las peleas con sinergia no se midieron.

## Sexta tanda: esquive de la veloz (*2026-11-05*)

Pedido de Tutupa: subir el esquive de la veloz a **75 % cuerda, 50 % loca** y los i-frames a **90 %** (antes 50 %,
33 % y 75 %), y correr solo la veloz. **180 peleas**, las mismas casillas de la veloz loca que en la quinta tanda:
30 en N1 y 15 en N2/N3, cuerdos al azar, 10 zonas, 60 ticks. Sin timeouts; 1 fusion que toco 2 peleas (se
repitieron). Filas en `tools/eco_formula_data_veloz_esquive.json`.

| Veloz loca | Antes | Ahora |
|---|---|---|
| N1 1v1 | 30/30 | 30/30 |
| N1 2v1 | 15/30 (50 %) | 16/30 (53 %) |
| N1 3v1 | 0/30 | 0/30 |
| N1 4v1 | 0/30 | 0/30 |
| N2 1v1 / 2v1 | 15/15 · 6/15 (40 %) | 15/15 · 7/15 (47 %) |
| N3 1v1 / 2v1 | 15/15 · 5/15 (33 %) | 15/15 · 5/15 (33 %) |
| **Total** | **86/180 (48 %)** | **88/180 (49 %)** |

| Veloz, golpes evitados como maximo | Antes | Ahora |
|---|---|---|
| Loca | 6.5 % (vida efectiva 80) | 8.8 % (82) |
| Cuerda | 14.3 % (87) | 17.2 % (91) |
| I-frames que salvan, por 100 golpes (loca / cuerda) | 1.0 / 1.3 | 1.9 / 3.1 |

- **No se ve cambio en las victorias**: 2v1 de 43 a 47 %, dentro del azar (p = 0.86). Con 60 peleas de 2v1 solo se
  detectaria un cambio de unos 20 puntos o mas: un efecto chico no se descarta.
- **El dado funciona; "golpes evitados" engaña**, porque cuenta golpes que no se pueden esquivar. El dado se tira una vez
  por ataque y solo sin stun ni ataque propio. De los ataques que podia esquivar, esquivo: cuerda 64 % con dado 50 y
  80 % con dado 75; loca 31 % con dado 33 y 40 % con dado 50 (estimado con eventos: separa ataques por 1.2 s). Lo
  que limita es el stun: **83-87 % de los golpes a la cuerda y 57 % a la loca le entran ya stuneada**. Un ataque de
  alguien que no es su objetivo tampoco se esquiva (no medido).
- Tras esquivar, 62-72 % de las veces no le pegan en 1 s.
- Las duraciones y la vida del ganador tampoco cambiaron.
- La veloz **cuerda** no se midio aparte: esta en los grupos de cuerdos, pero no alcanza para separarla.
- La formula de la quinta tanda se ajusto con el esquive viejo. Para la veloz los numeros no se movieron, pero no
  se reajusto.

## Septima tanda: veloz con 85 de vida (*2026-11-05*)

Pedido de Tutupa: subirle la vida a **85** (antes 75), con el esquive de la sexta tanda. **180 peleas**, las mismas
casillas. 60 ticks, 1 timeout, 0 fusiones. Vida medida: 85 / 107 / 135 en N1 / N2 / N3. Filas en
`tools/eco_formula_data_veloz_vida85.json`.

| Veloz loca | Base (75, esquive 50/33) | Esquive 75/50 | Esquive 75/50 y vida 85 |
|---|---|---|---|
| N1 1v1 | 30/30 | 30/30 | 30/30 |
| N1 2v1 | 15/30 (50 %) | 16/30 (53 %) | 16/29 (55 %) |
| N1 3v1 | 0/30 | 0/30 | **3/30 (10 %)** |
| N1 4v1 | 0/30 | 0/30 | 0/30 |
| N2 2v1 | 6/15 (40 %) | 7/15 (47 %) | 8/15 (53 %) |
| N3 2v1 | 5/15 (33 %) | 5/15 (33 %) | 7/15 (47 %) |
| Total | 86/180 (48 %) | 88/180 (49 %) | 94/179 (53 %) |
| Duracion media | 33 s | 33 s | 38 s |

- **Todo sube un poco, pero nada se separa del azar**: 2v1 de 43 a 53 % (p = 0.36), total de 48 a 53 % (p = 0.40). La
  tendencia va en la direccion esperada en las tres columnas.
- **Por primera vez gana un 3v1**: 3 de 30, las tres contra grupos sin fuertes (3 de 8).
- **Las peleas se alargan 5 s**. El loco termina con algo menos de vida relativa (2v1 de 43 a 38 %).
- Los grupos de cuerdos tambien llevan veloces con 85: mide a la capsula entera, no solo a la loca.
- La formula de la quinta tanda se ajusto con la veloz vieja: su fila de vida quedo desactualizada.

## Octava tanda: N3 contra niveles menores (*2026-11-05*)

Pedido de Tutupa: medir las cinco N3 (veloz, intermedia, fuerte, veloz+fuerte, fuerte+veloz) locas contra grupos de
cuerdos N1 o N2 de tipo al azar, con **vida real de fusion**. Fase 1: 180 peleas, 6 por casilla en 2v1 y 3v1, 3 en
4v1 y 5v1. Fase 2: 20 peleas 5v1 de la mas fuerte. Limite 180 s, 10 zonas, 60 ticks, veloz con cargas de 0.45 s. Filas
en `tools/eco_formula_data_n3_fase1.json` y `_fase2.json`.

En el juego esta pelea **no existe**: una N3 no ataca hacia abajo y los menores no la atacan. La sonda lo habilita con
`Creature.probe_ignore_levels` (loco contra cuerdo, sin mirar nivel y sin lider que mira). Se apaga al terminar.
La cordura no baja durante la prueba: solo baja en `start_cycle`, y la sonda no corre ciclos.

| N3 | Vida real | Contra N1 (2/3/4/5v1) | Contra N2 (2/3/4/5v1) | Total fase 1 |
|---|---|---|---|---|
| Fuerte | 749 | 6/6 · 6/6 · 3/3 · 3/3 | 6/6 · 6/6 · 3/3 · 2/3 | 35/36 (97 %) |
| Fuerte+veloz | 474 | 6/6 · 6/6 · 3/3 · 3/3 | 6/6 · 6/6 · 3/3 · 0/3 | 33/36 (92 %) |
| Intermedia | 484 | 6/6 · 6/6 · 3/3 · 3/3 | 6/6 · 3/6 · 1/3 · 0/3 | 28/36 (78 %) |
| Veloz+fuerte | 148 | 6/6 · 4/6 · 0/3 · 0/3 | 4/6 · 1/6 · 0/3 · 0/3 | 15/36 (42 %) |
| Veloz | 135 | 6/6 · 5/6 · 1/3 · 0/3 | 1/6 · 0/6 · 0/3 · 0/3 | 13/36 (36 %) |

Fase 2, fuerte 5v1: contra N1 **10/10** (80 s, termina con 81 % de vida); contra N2 **7/10** y 3 timeouts (156 s, 48 %
de vida). Sumando las dos fases: 13/13 y 9/13.

- **La vida sumada decide**: los tres cuerpos que suman vida ganan casi todo contra N1. Los dos cuerpos veloces no suman
  (`level_health_scenes`) y son las unicas N3 que pierden contra N1.
- **La N3 veloz casi no le gana a dos N2** (1/6): tiene 135 de vida, y una fuerte N2 tiene 312.
- Las duraciones van de 21 a 162 s de media; la intermedia es la mas lenta (99 s en fase 1).
- 8 fusiones en fase 1 (N3 locas de zonas vecinas): 16 peleas descartadas y repetidas. Los N4 solo pegaron en esas zonas.
- Con 3 a 6 peleas por casilla, cada casilla sola dice poco; el total de 36 tiene margen de ±16 puntos.

## Novena tanda: tabla de valores por nivel (*2026-11-05*)

Pedido de Tutupa: medir la evolucion nueva de las capsulas ([[Capsulas]] > "Valores por nivel"), loco contra cuerdos
del mismo nivel. **540 peleas** en dos corridas de 270, las mismas casillas de la quinta tanda, 10 zonas, limite 120 s.
Fisica en 59.8 ticks durante las peleas, sin paradas. 6 timeouts y 2 fusiones (4 filas repetidas). Filas en
`tools/eco_formula_data_niveles.json` y `_niveles_2.json`.

**Antes de correr** se comparo cada capsula sembrada contra la tabla, en N1-N3, cuerda y loca, y todo coincidio. Con
golpes reales la loca recibe 66.7 % (veloz), 60 % (intermedia con nacimiento) y 53.3 % (fuerte con nacimiento); las
mixtas suman su bono de ida y vuelta (veloz+fuerte N2 pega x1.34 y recibe 63.3 %).

Cambiaron varias cosas a la vez (vida, dano, velocidad, cargas, esquive, armadura de locura), asi que estas tablas
**no aislan la causa** de ninguna diferencia. "Antes" es la septima tanda para la veloz y la quinta para las otras.

| Loco | 1v1 | 2v1 | 3v1 | 4v1 |
|---|---|---|---|---|
| N1 veloz | 30/30 (antes 30/30) | 8/30 (16/30) | 3/30 (3/30) | 0/30 (0/30) |
| N1 intermedia | 25/30 (28/30) | 7/30 (15/30) | 0/30 (1/30) | 0/30 (0/30) |
| N1 fuerte | 30/30 (30/30) | 13/30 (24/30) | 1/30 (7/30) | 0/30 (0/30) |
| N2 veloz / intermedia / fuerte | 15/15 · 9/15 · 15/15 (15 · 14 · 15) | 6/15 · 3/15 · 8/15 (8 · 5 · 14) | — | — |
| N3 veloz / intermedia / fuerte | 14/15 · 10/15 · 15/15 (15 · 14 · 15) | 8/15 · 3/15 · 9/15 (7 · 3 · 11) | — | — |

| Medida | Quinta tanda | Novena |
|---|---|---|
| Gano el loco | 282/540 (52 %) | 232/540 (43 %) |
| Timeouts | 5 | 6 (5 de la intermedia loca) |
| Duracion N1: 1v1 / 2v1 / 3v1 / 4v1 | 32-56 / 52-72 / 36-57 / 28-51 s | 22-58 / 38-54 / 31-36 / 21-27 s |
| Vida del loco ganador: 1v1 / 2v1 | 72-91 % / 20-57 % | 65-82 % / 17-60 % |

- **El 2v1 bajo en casi todas las casillas**: en N1 la fuerte paso de 80 a 43 %, la intermedia de 50 a 23 % y la veloz
  de 53 a 27 %. Encaja con que la loca recibe 67 % y no 50 %, pero no esta aislado.
- **La intermedia loca dejo de ganar siempre el 1v1, y es contra un solo rival**: contra la veloz cuerda gana 10/23 (6/8
  en N1, 2/8 en N2, 2/7 en N3). Contra las otras dos gana 34/37, y las 3 restantes son timeouts contra otra intermedia.
- **Lo que conecta casi no cambio**: veloz combo 64 %, dash lanzador 89 %, deep dash 75 %; intermedia combo 75 %, heavy
  38 %; fuerte combo 73 %, uppercut 52 %, pusher 48 %; proyectiles 54 / 50 / 47 %.
- La armadura se comio 2905 stuns la de nacimiento y 2075 la de locura.
- Con 30 por casilla el margen es de unos ±18 puntos; con 15, unos ±25.
- La formula de la quinta tanda quedo vieja: se ajusto con otra vida, otro dano y otra armadura de locura.

### Golpes, vida que quita y vida que recibe

Promedio **por cuerpo y por pelea**, solo en 1v1 y 2v1: N1 tambien tiene 3v1 y 4v1, y con ellos el aumento N1→N2 salia
inflado (hasta +174 %). Entre parentesis, el aumento sobre el nivel anterior. Sale de los eventos de las dos corridas.
"Vida que recibe" tiene techo: la vida maxima del cuerpo, si muere.

| Capsula | Dato | N1 | N2 | N3 |
|---|---|---|---|---|
| Veloz | Golpes | 14.3 | 17.3 (+21 %) | 19.5 (+13 %) |
| | Vida que quita | 74 | 100 (+36 %) | 131 (+31 %) |
| | Vida que recibe | 57 | 67 (+16 %) | 78 (+17 %) |
| Intermedia | Golpes | 8.3 | 8.5 (+2 %) | 8.3 (-2 %) |
| | Vida que quita | 63 | 84 (+33 %) | 98 (+16 %) |
| | Vida que recibe | 78 | 103 (+31 %) | 126 (+23 %) |
| Fuerte | Golpes | 6.7 | 7.0 (+4 %) | 7.8 (+11 %) |
| | Vida que quita | 81 | 96 (+18 %) | 123 (+29 %) |
| | Vida que recibe | 81 | 114 (+42 %) | 142 (+25 %) |

| Separado (golpes / quita / recibe) | N1 | N2 | N3 |
|---|---|---|---|
| Veloz loca | 19.3 / 114 / 44 | 22.8 / 157 / 51 | 25.5 / 199 / 60 |
| Veloz cuerda | 10.7 / 44 / 67 | 14.0 / 66 / 76 | 14.9 / 79 / 92 |
| Intermedia loca | 14.0 / 118 / 64 | 12.5 / 136 / 102 | 12.5 / 171 / 121 |
| Intermedia cuerda | 4.9 / 29 / 87 | 4.8 / 37 / 103 | 5.5 / 50 / 130 |
| Fuerte loca | 10.0 / 139 / 65 | 10.8 / 171 / 89 | 13.2 / 234 / 93 |
| Fuerte cuerda | 4.6 / 43 / 91 | 4.8 / 53 / 129 | 4.5 / 57 / 172 |

- **La veloz es la unica que pega mas seguido al subir de nivel** (+36 % de golpes de N1 a N3). La intermedia no: sube
  su velocidad de ataque de x0.5 a x1 y da los mismos golpes, y lo que quita sube solo por el dano.
- La intermedia loca recibe +59 % de N1 a N2, y da menos golpes: es la casilla donde empieza a perder el 1v1.

## Decima tanda: N3 contra menores con la tabla (*2026-11-05*)

Lo mismo que la octava con la tabla nueva. Sin vida de fusion: la vida es la de la tabla, por sinergia en las mixtas.
Limite 180 s, 10 zonas, 59.6 ticks o mas. Fase 1: 180 peleas, sin timeouts, 3 fusiones (6 filas repetidas). Fase 2: 20
peleas, 1 timeout, 1 fusion (2 filas repetidas). Los cuerdos siguieron en cordura 100 % en todos los eventos de la fase
1. Filas en `tools/eco_formula_data_niveles_n3_fase1.json` y `_fase2.json`.

| N3 | Vida | Contra N1 (2/3/4/5v1) | Contra N2 (2/3/4/5v1) | Total | Antes |
|---|---|---|---|---|---|
| Fuerte+veloz | 226 | 6/6 · 6/6 · 3/3 · 3/3 | 6/6 · 6/6 · 1/3 · 1/3 | 32/36 (89 %) | 33/36 (92 %) |
| Veloz+fuerte | 151 | 6/6 · 6/6 · 3/3 · 2/3 | 5/6 · 3/6 · 1/3 · 1/3 | 27/36 (75 %) | 15/36 (42 %) |
| Fuerte | 205 | 6/6 · 6/6 · 3/3 · 1/3 | 5/6 · 2/6 · 0/3 · 0/3 | 23/36 (64 %) | 35/36 (97 %) |
| Veloz | 125 | 6/6 · 6/6 · 1/3 · 1/3 | 3/6 · 2/6 · 0/3 · 0/3 | 19/36 (53 %) | 13/36 (36 %) |
| Intermedia | 160 | 5/6 · 3/6 · 3/3 · 0/3 | 2/6 · 1/6 · 0/3 · 0/3 | 14/36 (39 %) | 28/36 (78 %) |

Fase 2, fuerte+veloz 5v1: contra N1 **3/10** y 1 timeout (61 s, 51 % de vida); contra N2 **1/10** (35 s, 18 % de vida).
Sumando las dos fases: 6/13 y 2/13. En la octava, la fuerte hacia 10/10 y 7/10.

- **Se acabo la N3 que barre**: ninguna gana con constancia un 5v1, y contra N2 el 4v1 ya casi no sale.
- **Las mixtas son las mejores** porque la sinergia es lo unico que las separa de las puras. Las dos puras que pegan
  fuerte perdieron lo que les daba la vida sumada.
- **Ojo: la siembra exagera un poco a las mixtas N3.** La arena aplica la fila dos veces (`level - 1`), pero una fusion
  real promedia a los padres y suma una fila. Calculado del codigo, sin medir: la veloz+fuerte real tiene 138-148 de
  vida y x1.15-1.29 de dano (sembrada 151 y x1.32); la fuerte+veloz, x1.20-1.38 de velocidad (sembrada x1.44).
- **La intermedia paso de tercera a ultima.** La veloz y la veloz+fuerte subieron: antes no sumaban vida y las otras si.
- Duracion media 27-41 s; en la octava llegaba a 162 s. Sin timeouts en la fase 1.
- Con 3 a 6 peleas por casilla, cada casilla sola dice poco: la fuerte+veloz sale 3/3 contra N1 en 5v1 en la fase 1, y
  3/10 en la fase 2. El total de 36 tiene margen de ±16 puntos.

## Undecima tanda: la tabla en juego, por fases (*2026-11-06*)

Primera tanda con la tabla de [[Capsulas]] aplicada: la sola va loca, el grupo cuerdo, 12 zonas (+25 % de area) y 12 peleas
por casilla. Los fusionados van de rivales en todas las fases, salvo en N1, donde solo hay puras. 1344 peleas validas, 13
descartadas por 7 fusiones, 4 sin final. Fisica a 55 ticks o mas.

Columnas: **1v1 a 1v5**, peleas que gano la sola. **Sin final**: llego al limite de 120 s (180 en la fase 2). **Seg.**: duracion media. **Vida al
ganar**: la que le queda a la sola, en % de su maximo. **Sola**: por pelea. **Grupo**: por cuerpo de ese tipo, cuando va en el
grupo. **x golpe**: dano medio de cada golpe que conecta. **Sola: top dano**: peleas donde pego mas que cualquier cuerpo del
grupo. **Grupo: top dano**: peleas con dos tipos o mas en el grupo donde ese tipo pego mas por cuerpo. La segunda tabla de cada
fase da, por combate, *dano de la sola / el tipo del grupo que mas dano hizo por cuerpo*.

### Fase 1: mismo nivel

| Nivel | Cápsula | 1v1 | 1v2 | 1v3 | 1v4 | Gana % | Sin final | Seg. | Vida al ganar | Sola: daño | Sola: recibe | Sola: golpes | Sola: x golpe | Sola: DPS | Sola: top daño | Grupo: daño | Grupo: recibe | Grupo: golpes | Grupo: x golpe | Grupo: top daño |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| N1 | Veloz | 12/12 | 6/12 | 0/12 | 0/12 | 38% | 0 | 26 | 59% | 104 | 63 | 15.9 | 6.6 | 4.0 | 90% | 41 | 41 | 8.5 | 4.8 | 72% |
|  | Intermedia | 9/12 | 4/12 | 0/12 | 0/12 | 27% | 2 | 38 | 59% | 98 | 80 | 10.4 | 9.4 | 2.6 | 81% | 21 | 45 | 2.9 | 7.2 | 14% |
|  | Fuerte | 11/12 | 11/12 | 1/12 | 0/12 | 48% | 0 | 45 | 52% | 137 | 91 | 10.3 | 13.3 | 3.0 | 98% | 32 | 49 | 3.4 | 9.4 | 49% |
| N2 | Veloz | 12/12 | 7/12 | 0/12 | 0/12 | 40% | 0 | 19 | 72% | 126 | 70 | 14.8 | 8.5 | 6.7 | 77% | 51 | 40 | 8.2 | 6.2 | 57% |
|  | Veloz + fuerte | — | — | — | — | — | — | — | — | — | — | — | — | — | — | 61 | 49 | 7.6 | 8.1 | 75% |
|  | Veloz con inter. | — | — | — | — | — | — | — | — | — | — | — | — | — | — | 45 | 40 | 7.3 | 6.2 | 49% |
|  | Intermedia | 10/12 | 0/12 | 0/12 | 0/12 | 21% | 0 | 25 | 63% | 95 | 110 | 8.2 | 11.6 | 3.7 | 71% | 24 | 57 | 2.8 | 8.6 | 11% |
|  | Fuerte | 12/12 | 4/12 | 2/12 | 0/12 | 38% | 0 | 34 | 56% | 152 | 129 | 10.1 | 15.1 | 4.5 | 88% | 37 | 56 | 3.4 | 10.8 | 26% |
|  | Fuerte + veloz | — | — | — | — | — | — | — | — | — | — | — | — | — | — | 38 | 51 | 4.6 | 8.2 | 29% |
|  | Fuerte con inter. | — | — | — | — | — | — | — | — | — | — | — | — | — | — | 29 | 58 | 2.8 | 10.2 | 24% |
| N3 | Veloz | 11/12 | 8/12 | 0/12 | 1/12 | 42% | 0 | 17 | 63% | 172 | 91 | 16.1 | 10.7 | 10.3 | 88% | 72 | 47 | 9.7 | 7.5 | 60% |
|  | Veloz + fuerte | — | — | — | — | — | — | — | — | — | — | — | — | — | — | 73 | 61 | 7.7 | 9.5 | 67% |
|  | Veloz con inter. | — | — | — | — | — | — | — | — | — | — | — | — | — | — | 60 | 63 | 8.2 | 7.2 | 53% |
|  | Intermedia | 9/12 | 2/12 | 0/12 | 0/12 | 23% | 0 | 26 | 59% | 138 | 136 | 8.6 | 16.0 | 5.4 | 69% | 33 | 69 | 3.0 | 11.0 | 15% |
|  | Fuerte | 12/12 | 5/12 | 1/12 | 0/12 | 38% | 0 | 26 | 74% | 174 | 144 | 10.1 | 17.3 | 6.6 | 75% | 31 | 82 | 2.4 | 12.9 | 16% |
|  | Fuerte + veloz | — | — | — | — | — | — | — | — | — | — | — | — | — | — | 43 | 63 | 4.5 | 9.5 | 24% |
|  | Fuerte con inter. | — | — | — | — | — | — | — | — | — | — | — | — | — | — | 25 | 70 | 2.1 | 12.0 | 15% |

| Nivel | Sola | 1v1 | 1v2 | 1v3 | 1v4 |
|---|---|---|---|---|---|
| N1 | Veloz | 109 / Veloz 27 | 164 / Veloz 42 | 83 / Fuerte 36 | 63 / Veloz 31 |
| N1 | Intermedia | 90 / Veloz 66 | 131 / Veloz 52 | 98 / Veloz 49 | 73 / Veloz 34 |
| N1 | Fuerte | 99 / Fuerte 48 | 195 / Veloz 54 | 139 / Veloz 60 | 115 / Veloz 37 |
| N2 | Veloz | 143 / Veloz + fuerte 33 | 214 / Veloz + fuerte 68 | 68 / Veloz + fuerte 50 | 80 / Veloz + fuerte 43 |
| N2 | Intermedia | 117 / Veloz 134 | 106 / Veloz + fuerte 114 | 95 / Veloz + fuerte 62 | 61 / Veloz 55 |
| N2 | Fuerte | 114 / Veloz 165 | 210 / Veloz + fuerte 145 | 179 / Fuerte 84 | 107 / Veloz + fuerte 73 |
| N3 | Veloz | 145 / Veloz + fuerte 73 | 269 / Veloz con inter. 64 | 112 / Veloz 58 | 160 / Veloz + fuerte 52 |
| N3 | Intermedia | 147 / Veloz + fuerte 165 | 161 / Veloz + fuerte 110 | 130 / Veloz + fuerte 89 | 115 / Veloz + fuerte 68 |
| N3 | Fuerte | 157 / Fuerte + veloz 78 | 227 / Veloz con inter. 110 | 192 / Veloz + fuerte 88 | 120 / Veloz 100 |

### Fase 2: la sola de nivel mayor

En esta fase la sola siempre es pura; el nivel del grupo es el de la derecha.

| Nivel | Cápsula | 1v1 | 1v2 | 1v3 | 1v4 | Gana % | Sin final | Seg. | Vida al ganar | Sola: daño | Sola: recibe | Sola: golpes | Sola: x golpe | Sola: DPS | Sola: top daño | Grupo: daño | Grupo: recibe | Grupo: golpes | Grupo: x golpe | Grupo: top daño |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| N2 vs N1 | Veloz | 12/12 | 12/12 | 7/12 | 3/12 | 71% | 0 | 23 | 73% | 196 | 49 | 23.0 | 8.5 | 8.5 | 100% | 35 | 70 | 7.5 | 4.7 | 51% |
|  | Intermedia | 12/12 | 11/12 | 3/12 | 2/12 | 58% | 0 | 41 | 62% | 193 | 80 | 15.6 | 12.3 | 4.7 | 98% | 19 | 79 | 2.5 | 7.3 | 22% |
|  | Fuerte | 12/12 | 9/12 | 10/12 | 2/12 | 69% | 0 | 41 | 60% | 215 | 95 | 14.0 | 15.3 | 5.3 | 98% | 34 | 92 | 3.6 | 9.7 | 53% |
| N3 vs N1 | Veloz | 12/12 | 12/12 | 12/12 | 8/12 | 92% | 0 | 23 | 70% | 256 | 44 | 24.7 | 10.3 | 11.1 | 100% | 32 | 82 | 6.7 | 4.8 | 55% |
|  | Intermedia | 12/12 | 11/12 | 9/12 | 2/12 | 71% | 0 | 36 | 73% | 223 | 74 | 14.0 | 15.9 | 6.3 | 100% | 16 | 95 | 2.3 | 7.1 | 25% |
|  | Fuerte | 12/12 | 12/12 | 9/12 | 7/12 | 83% | 0 | 37 | 74% | 239 | 76 | 13.5 | 17.7 | 6.5 | 100% | 28 | 112 | 2.9 | 9.8 | 49% |
| N3 vs N2 | Veloz | 12/12 | 8/12 | 2/12 | 2/12 | 50% | 0 | 18 | 67% | 169 | 79 | 15.8 | 10.7 | 9.5 | 90% | 54 | 59 | 8.8 | 6.1 | 59% |
|  | Veloz + fuerte | — | — | — | — | — | — | — | — | — | — | — | — | — | — | 59 | 59 | 7.2 | 8.2 | 55% |
|  | Veloz con inter. | — | — | — | — | — | — | — | — | — | — | — | — | — | — | 55 | 66 | 9.0 | 6.1 | 69% |
|  | Intermedia | 12/12 | 4/12 | 2/12 | 0/12 | 38% | 0 | 23 | 79% | 160 | 109 | 9.9 | 16.1 | 6.9 | 85% | 27 | 76 | 3.0 | 9.1 | 25% |
|  | Fuerte | 12/12 | 10/12 | 4/12 | 1/12 | 56% | 0 | 30 | 73% | 221 | 117 | 12.6 | 17.5 | 7.3 | 98% | 33 | 99 | 2.9 | 11.4 | 18% |
|  | Fuerte + veloz | — | — | — | — | — | — | — | — | — | — | — | — | — | — | 35 | 63 | 4.3 | 8.1 | 22% |
|  | Fuerte con inter. | — | — | — | — | — | — | — | — | — | — | — | — | — | — | 26 | 92 | 2.6 | 10.3 | 16% |

| Nivel | Sola | 1v1 | 1v2 | 1v3 | 1v4 |
|---|---|---|---|---|---|
| N2 vs N1 | Veloz | 102 / Fuerte 6 | 212 / Veloz 19 | 230 / Veloz 30 | 242 / Veloz 25 |
| N2 vs N1 | Intermedia | 103 / Veloz 24 | 221 / Fuerte 41 | 203 / Veloz 53 | 244 / Fuerte 42 |
| N2 vs N1 | Fuerte | 97 / Veloz 24 | 182 / Veloz 64 | 303 / Veloz 43 | 276 / Fuerte 45 |
| N3 vs N1 | Veloz | 104 / Fuerte 10 | 211 / Veloz 13 | 321 / Veloz 34 | 387 / Veloz 26 |
| N3 vs N1 | Intermedia | 96 / Fuerte 17 | 213 / Veloz 32 | 299 / Veloz 44 | 282 / Veloz 41 |
| N3 vs N1 | Fuerte | 101 / Veloz 10 | 209 / Veloz 35 | 281 / Fuerte 39 | 363 / Veloz 47 |
| N3 vs N2 | Veloz | 135 / Veloz con inter. 20 | 206 / Veloz con inter. 57 | 168 / Veloz con inter. 59 | 168 / Veloz 43 |
| N3 vs N2 | Intermedia | 135 / Veloz con inter. 50 | 167 / Veloz con inter. 97 | 208 / Veloz + fuerte 85 | 130 / Veloz 61 |
| N3 vs N2 | Fuerte | 125 / Veloz + fuerte 46 | 257 / Veloz con inter. 87 | 273 / Veloz + fuerte 73 | 230 / Veloz + fuerte 71 |

### Fase 3: fusionadas solas

| Nivel | Cápsula | 1v1 | 1v2 | 1v3 | 1v4 | 1v5 | Gana % | Sin final | Seg. | Vida al ganar | Sola: daño | Sola: recibe | Sola: golpes | Sola: x golpe | Sola: DPS | Sola: top daño | Grupo: daño | Grupo: recibe | Grupo: golpes | Grupo: x golpe | Grupo: top daño |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| N2 | Veloz | — | — | — | — | — | — | — | — | — | — | — | — | — | — | — | 46 | 36 | 7.4 | 6.2 | 59% |
|  | Veloz + fuerte | 12/12 | 6/12 | 1/12 | 0/12 | 0/12 | 32% | 1 | 22 | 73% | 140 | 95 | 12.5 | 11.2 | 6.3 | 87% | 47 | 41 | 5.7 | 8.2 | 67% |
|  | Veloz con inter. | 11/12 | 10/12 | 1/12 | 0/12 | 0/12 | 37% | 0 | 18 | 65% | 124 | 76 | 14.3 | 8.6 | 6.8 | 80% | 45 | 39 | 7.4 | 6.1 | 42% |
|  | Intermedia | — | — | — | — | — | — | — | — | — | — | — | — | — | — | — | 21 | 46 | 2.3 | 8.9 | 12% |
|  | Fuerte | — | — | — | — | — | — | — | — | — | — | — | — | — | — | — | 26 | 44 | 2.4 | 10.8 | 24% |
|  | Fuerte + veloz | 11/12 | 4/12 | 0/12 | 0/12 | 0/12 | 25% | 0 | 28 | 57% | 122 | 101 | 10.6 | 11.6 | 4.4 | 80% | 25 | 40 | 3.1 | 8.2 | 19% |
|  | Fuerte con inter. | 9/12 | 4/12 | 0/12 | 0/12 | 0/12 | 22% | 0 | 31 | 61% | 134 | 135 | 9.3 | 14.3 | 4.3 | 75% | 23 | 58 | 2.2 | 10.5 | 14% |
| N3 | Veloz | — | — | — | — | — | — | — | — | — | — | — | — | — | — | — | 51 | 49 | 6.8 | 7.5 | 59% |
|  | Veloz + fuerte | 12/12 | 9/12 | 1/12 | 0/12 | 0/12 | 37% | 0 | 18 | 69% | 175 | 117 | 13.0 | 13.4 | 9.8 | 85% | 57 | 50 | 6.1 | 9.4 | 69% |
|  | Veloz con inter. | 12/12 | 5/12 | 1/12 | 0/12 | 0/12 | 30% | 0 | 14 | 63% | 125 | 87 | 12.0 | 10.4 | 8.7 | 80% | 50 | 47 | 6.6 | 7.6 | 47% |
|  | Intermedia | — | — | — | — | — | — | — | — | — | — | — | — | — | — | — | 24 | 47 | 2.2 | 10.9 | 9% |
|  | Fuerte | — | — | — | — | — | — | — | — | — | — | — | — | — | — | — | 31 | 60 | 2.5 | 12.5 | 24% |
|  | Fuerte + veloz | 12/12 | 3/12 | 1/12 | 0/12 | 0/12 | 27% | 0 | 25 | 66% | 147 | 115 | 10.9 | 13.5 | 5.9 | 80% | 28 | 43 | 2.9 | 9.5 | 11% |
|  | Fuerte con inter. | 12/12 | 4/12 | 0/12 | 0/12 | 0/12 | 27% | 1 | 27 | 71% | 155 | 135 | 9.5 | 16.3 | 5.8 | 88% | 26 | 55 | 2.2 | 11.7 | 18% |

| Nivel | Sola | 1v1 | 1v2 | 1v3 | 1v4 | 1v5 |
|---|---|---|---|---|---|---|
| N2 | Veloz + fuerte | 139 / Veloz 44 | 194 / Fuerte con inter. 77 | 170 / Fuerte + veloz 64 | 105 / Veloz 49 | 89 / Veloz 35 |
| N2 | Veloz con inter. | 108 / Veloz + fuerte 101 | 262 / Veloz 52 | 101 / Veloz 43 | 77 / Veloz con inter. 38 | 70 / Veloz 39 |
| N2 | Fuerte + veloz | 110 / Veloz 81 | 161 / Veloz + fuerte 71 | 148 / Veloz + fuerte 70 | 107 / Veloz 40 | 85 / Veloz 34 |
| N2 | Fuerte con inter. | 120 / Veloz 101 | 180 / Veloz con inter. 102 | 151 / Veloz con inter. 83 | 120 / Veloz 73 | 96 / Veloz + fuerte 51 |
| N3 | Veloz + fuerte | 148 / Veloz con inter. 34 | 250 / Veloz 68 | 189 / Veloz + fuerte 97 | 151 / Veloz con inter. 63 | 134 / Veloz + fuerte 57 |
| N3 | Veloz con inter. | 151 / Veloz + fuerte 84 | 175 / Veloz + fuerte 86 | 107 / Fuerte con inter. 51 | 74 / Veloz con inter. 51 | 117 / Veloz + fuerte 41 |
| N3 | Fuerte + veloz | 156 / Veloz + fuerte 98 | 209 / Veloz + fuerte 121 | 163 / Veloz 67 | 112 / Veloz 71 | 93 / Veloz + fuerte 45 |
| N3 | Fuerte con inter. | 156 / Veloz 67 | 183 / Veloz + fuerte 153 | 184 / Veloz 83 | 134 / Veloz + fuerte 69 | 117 / Veloz 55 |

### Lectura

*Lectura de Claude, sin confirmar. Con 12 peleas por casilla y rivales mezclados, una diferencia de 2 o 3 peleas no alcanza para
sacar nada.*

- La sola de igual nivel gana casi siempre el 1v1, reparte el 1v2, casi nunca gana el 1v3 y gano 1 de las 300 peleas de 1v4 y 1v5.
- En grupo, veloz + fuerte es quien mas dano hace por cuerpo en las tres fases; la intermedia, quien menos.
- Sola, la fuerte hace mas dano por pelea en casi todas las filas (en N3 contra N1 la supera la veloz) y la veloz siempre tiene mas DPS. La intermedia es la que menos gana en las fases 1 y 2.
- Fuerte + veloz gana casi lo mismo que fuerte con intermedia (25-27 % contra 22-27 %).
- La fuerte sola N1 gana 11/12 en 1v2 y en N2 y N3 baja a 4 y 5: alli enfrenta fusionados, en N1 no.

### La formula

*Modelo de Claude ajustado a los datos (sin confirmar por Tutupa). Con las 1340 peleas de las tres fases que tuvieron
ganador.* Es la vigente: la primera que cubre las siete variantes y bandos de distinto nivel. Sigue siendo la ley
cuadratica de Lanchester:

```
poder de un bando = (suma de vida efectiva) × (suma de fuerza)
  vida efectiva: la de la tabla de Capsulas × (1 + 0.112 × puntos de armadura de nacimiento)
  fuerza: la de su variante × 1.90^(nivel - 1)
  loco:   su poder × locura × 0.905^(nivel - 1)
P(gana el bando A) = poderA^k / (poderA^k + poderB^k),   k = 3.06
```

| Variante | Fuerza | Margen 90 % | Locura de su cuerpo |
|---|---|---|---|
| Veloz | 1.00 | fija | 3.78 |
| Veloz + fuerte | 1.08 | 0.91 a 1.30 | 3.78 |
| Veloz con intermedia | 1.09 | 0.90 a 1.31 | 3.78 |
| Fuerte + veloz | 0.62 | 0.48 a 0.77 | 4.03 |
| Fuerte | 0.43 | 0.34 a 0.52 | 4.03 |
| Fuerte con intermedia | 0.39 | 0.28 a 0.52 | 4.03 |
| Intermedia | 0.32 | 0.23 a 0.42 | 4.59 |

| Peleas que el ajuste no vio | Formula | Regla simple |
|---|---|---|
| Validacion cruzada, 5 partes | 1179/1340 (88 %) | 1183 (88 %) |
| Fase 1 afuera | 374/430 (87 %) | 280 (65 %) |
| Fase 2 afuera | 317/432 (73 %) | 150 (35 %) |
| Fase 3 afuera | 431/478 (90 %) | 337 (71 %) |

La regla simple dice "gana lo que mas gano en esa casilla". Con una fase afuera no conoce esas casillas y dice que gana
el grupo.

- **Empata con la regla simple donde hay casilla medida.** Lo que aporta es predecir lo que no se midio: otro nivel, otra
  mezcla de rivales, otra vida. Sin la fase 2 baja a 73 % porque es la unica con niveles distintos.
- **Error medio: 3.6 puntos** por formato y nivel. Lo peor: N3 contra N2 en 1v2 (predice 77 %, salio 61 %) y N2 contra N1 en
  1v3 (40 %, salio 56 %).
- **La fuerza mide cuanto rinde en grupo, no el dano del golpe.** La fuerte pega mas fuerte, pero rinde 0.43 de una veloz. Las
  tres de cuerpo veloz no se distinguen entre si. Fuerte + veloz rinde mas que la fuerte en grupo, aunque tenga menos vida.
- **La armadura de nacimiento ya cuenta**: cada punto vale +11 % de vida (entre 7 y 16 %).
- **El nivel pesa mucho**: x1.90 de fuerza por nivel (entre 1.75 y 2.08), ademas de la vida de la tabla.
- **El loco pierde ventaja al subir de nivel**: x0.905 por nivel (entre 0.83 y 0.98).
- **Comparada con la de la quinta tanda**: esa, sin reajustar y mirando solo el cuerpo, acierta 797 de 908 peleas de igual
  nivel (88 %). No cubre niveles distintos ni separa variantes.
- **Modelos**: una locura por variante no mejora (AIC 688.6 contra 689.4, con 4 parametros mas); una fuerza por cuerpo es peor
  (694.6). A menos de 2 puntos de AIC gana el de menos parametros.
- Ejemplo: fuerte loca N2 sin armadura (185 × 0.82 × 3.65 = 551) contra 2 veloces (210 × 3.8 = 798) → 24 %; contra 2 fuertes
  (370 × 1.63 = 605) → 43 %.
- **La fuerte pura cambio despues de estas peleas** (*2026-11-06*): mas vida, +1 de dano, mas movimiento y armadura 4 a 6, ver
  [[Capsulas]]. Vida y armadura entran solas en la formula; su fuerza de 0.43 se midio con el dano y el movimiento viejos, y las
  tandas duodecima y decimotercera dan 0.46 (entre 0.40 y 0.52) y 0.43 (entre 0.39 y 0.48): no se distinguen del 0.43, asi que la formula sigue valiendo para ella.
- Ajuste: `python tools/eco_formula_fit.py tools/eco_formula_data_fase_1.json tools/eco_formula_data_fase_2.json tools/eco_formula_data_fase_3.json`.
- **No cubre**: N4 y N5, hibridos solos contra niveles menores, ni peleas entre varios locos. **Falta**: llevarla al codigo (una
  funcion en `EcologyTuning` con estos numeros como knobs) y que `EcosystemPopulation` la use para las peleas lejos del jugador.

## Duodecima tanda: la fuerte con los valores nuevos (*2026-11-06*)

Pedido de Tutupa: medir solo la fuerte pura tras subirle vida, dano, movimiento y armadura ([[Capsulas]]). Mismas condiciones que
las fases 1 y 2 de la undecima tanda. **288 peleas** validas, 1 fusion, ninguna sin final; fisica en 59 ticks o mas. Filas en
`tools/eco_formula_data_fuerte_1.json` y `_2.json`. Vida, armadura (75 % nace con ella, 4 a 6 puntos) y dano por golpe medidos
coinciden con la tabla.

| Nivel | Cuando | 1v1 | 1v2 | 1v3 | 1v4 | Gana % | Seg. | Vida al ganar | Dano | Recibe | Golpes | x golpe | DPS |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| N1 | Antes | 11/12 | 11/12 | 1/12 | 0/12 | 48 % | 45 | 52 % | 137 | 91 | 10.3 | 13.3 | 3.0 |
|  | Ahora | 12/12 | 6/12 | 2/12 | 0/12 | 42 % | 43 | 63 % | 153 | 89 | 10.6 | 14.3 | 3.6 |
| N2 | Antes | 12/12 | 4/12 | 2/12 | 0/12 | 38 % | 34 | 56 % | 152 | 129 | 10.1 | 15.1 | 4.5 |
|  | Ahora | 12/12 | 7/12 | 1/12 | 0/12 | 42 % | 37 | 67 % | 170 | 127 | 10.6 | 16.0 | 4.6 |
| N3 | Antes | 12/12 | 5/12 | 1/12 | 0/12 | 38 % | 26 | 74 % | 174 | 144 | 10.1 | 17.3 | 6.6 |
|  | Ahora | 12/12 | 4/12 | 1/12 | 0/12 | 35 % | 32 | 67 % | 178 | 166 | 9.8 | 18.2 | 5.6 |
| N2 vs N1 | Antes | 12/12 | 9/12 | 10/12 | 2/12 | 69 % | 41 | 60 % | 215 | 95 | 14.0 | 15.3 | 5.3 |
|  | Ahora | 12/12 | 12/12 | 10/12 | 3/12 | 77 % | 40 | 70 % | 218 | 81 | 13.2 | 16.5 | 5.4 |
| N3 vs N1 | Antes | 12/12 | 12/12 | 9/12 | 7/12 | 83 % | 37 | 74 % | 239 | 76 | 13.5 | 17.7 | 6.5 |
|  | Ahora | 12/12 | 12/12 | 12/12 | 8/12 | 92 % | 41 | 74 % | 255 | 70 | 13.5 | 18.9 | 6.3 |
| N3 vs N2 | Antes | 12/12 | 10/12 | 4/12 | 1/12 | 56 % | 30 | 73 % | 221 | 117 | 12.6 | 17.5 | 7.3 |
|  | Ahora | 12/12 | 10/12 | 6/12 | 2/12 | 62 % | 28 | 72 % | 243 | 119 | 13.3 | 18.3 | 8.7 |

*Lectura de Claude, sin confirmar:*

- Contra su nivel no cambio: 59/144 antes, 57/144 ahora. Contra niveles menores subio: 100/144 a 111/144.
- En estas peleas las fuertes rivales tambien traen los valores nuevos: parte del buff se anula sola.
- Conecta los mismos golpes que antes, unos 10 contra su nivel. El movimiento no le dio mas golpes; lo que subio es el dano de cada uno.
- Sigue debajo de la veloz en DPS. Lo que la limita parece ser su velocidad de ataque y sus cargas, no llegar al rival.

## Decimotercera tanda: la fuerte con agarre real y Avance (*2026-11-06*)

Pedido de Tutupa: medir la fuerte pura con agarre real, super armor y el Avance a 0.7 s ([[Capsulas]]). Mismas condiciones que la
duodecima tanda. **288 peleas** validas, 2 fusiones, 1 sin final; fisica en 59 ticks o mas. Filas en
`tools/eco_formula_data_fuerte_b_1.json` y `_2.json`. "Tanda 12" es la duodecima, sin agarre real ni Avance.

| Nivel | Cuando | 1v1 | 1v2 | 1v3 | 1v4 | Gana % | Seg. | Vida al ganar | Dano | Recibe | Golpes | DPS |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| N1 | Tanda 12 | 12/12 | 6/12 | 2/12 | 0/12 | 42 % | 43 | 63 % | 153 | 89 | 10.6 | 3.6 |
|  | Ahora | 12/12 | 10/12 | 3/12 | 0/12 | 52 % | 52 | 49 % | 154 | 85 | 15.0 | 2.9 |
| N2 | Tanda 12 | 12/12 | 7/12 | 1/12 | 0/12 | 42 % | 37 | 67 % | 170 | 127 | 10.6 | 4.6 |
|  | Ahora | 12/12 | 6/12 | 0/12 | 0/12 | 38 % | 39 | 62 % | 146 | 131 | 11.4 | 3.8 |
| N3 | Tanda 12 | 12/12 | 4/12 | 1/12 | 0/12 | 35 % | 32 | 67 % | 178 | 166 | 9.8 | 5.6 |
|  | Ahora | 12/12 | 3/12 | 0/12 | 0/12 | 31 % | 32 | 67 % | 158 | 166 | 11.9 | 4.9 |
| N2 vs N1 | Tanda 12 | 12/12 | 12/12 | 10/12 | 3/12 | 77 % | 40 | 70 % | 218 | 81 | 13.2 | 5.4 |
|  | Ahora | 12/12 | 12/12 | 9/12 | 4/12 | 77 % | 47 | 69 % | 213 | 81 | 16.1 | 4.5 |
| N3 vs N1 | Tanda 12 | 12/12 | 12/12 | 12/12 | 8/12 | 92 % | 41 | 74 % | 255 | 70 | 13.5 | 6.3 |
|  | Ahora | 12/12 | 12/12 | 12/12 | 7/12 | 90 % | 42 | 71 % | 242 | 77 | 17.2 | 5.8 |
| N3 vs N2 | Tanda 12 | 12/12 | 10/12 | 6/12 | 2/12 | 62 % | 28 | 72 % | 243 | 119 | 13.3 | 8.7 |
|  | Ahora | 12/12 | 7/12 | 3/12 | 1/12 | 48 % | 33 | 68 % | 205 | 143 | 13.6 | 6.2 |

Golpes cuenta tambien los ticks del agarre, de 2 de dano cada uno.

### Ataques de cuerpo fuerte

Suma la loca y las cuerdas puras fuertes de las 288 peleas.

| Ataque | Salidas tanda 12 | Salidas ahora | Conecta tanda 12 | Conecta ahora | Golpes por salida tanda 12 | Golpes por salida ahora |
|---|---|---|---|---|---|---|
| Combo | 893 | 149 | 79 % | 79 % | 2.1 | 2.2 |
| Uppercut | 782 | 389 | 56 % | 62 % | 0.5 | 0.6 |
| Pusher | 574 | 291 | 55 % | 61 % | 0.5 | 0.6 |
| Avance | - | 1757 | - | 41 % | - | 1.0 |
| Agarre (disparos) | 1307 | 1115 | 47 % | 59 % | 0.5 | 0.6 |

El agarre stunea 535 veces, contra 53 en la tanda 12.

*Lectura de Claude, sin confirmar:*

- Ganar no cambio: 58/144 contra su nivel (57 en la tanda 12) y 103/144 contra menores (111). Con 48 peleas por fila, la baja de N3 vs N2 cabe en el azar.
- La fuerza estimada queda en 0.43 (entre 0.39 y 0.48), igual que la formula.
- El Avance se come al combo: sale desde 6.5 m, antes de que la fuerte llegue a los 2 m del combo. Es su ataque que mas sale y conecta la mitad de golpes por salida que el combo.
- En una muestra de 707 ventanas falladas, la distancia casi no baja: 6.7 m al empezar y al terminar, con el 52 % de los blancos en SPACING. El rival parece alejarse casi tan rapido como avanza el lunge.

## Bugs encontrados

- **Arreglado** (*2026-11-05*): la sonda frenaba el juego en `_finish_hit` si una zona se limpiaba con un golpe
  pendiente: `var victim: GroundedEnemy = rec.victim` asignaba un cuerpo liberado. Solo era de la sonda, no del juego.
  La fase 2 de la octava tanda se repitio entera.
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
  (`enemy_base.gd:621` "Parameter body is null" al listar excepciones). En `SlamAttack` ese arreglo llegaba
  tarde: ver el del target en el aire, abajo.
- **Arreglado** (*2026-11-04*): si el **dueño** del `SlamAttack` se liberaba a mitad del slam, la excepcion
  quedaba en el target con un RID muerto: ~170 errores "Parameter body is null" en
  `_sync_player_air_pass` (`get_collision_exceptions`) en 270 peleas, cada vez que el sobreviviente saltaba. El
  arreglo anterior solo cubria al target liberado. Ahora `SlamAttack._exit_tree` la quita. No cambia ningun
  resultado: era ruido del log. Comprobado en vivo: 1 excepcion, liberado el dueño, 0.
- **Arreglado** (*2026-11-04*): lo mismo con el Player: un enemigo liberado en el aire le dejaba su excepcion
  (`_sync_player_air_pass`), y reventaria en `PlayerWallSlide.assist_snap`. Ahora `EnemyBase._exit_tree`.
- **Arreglado** (*2026-11-05*): si el target del `SlamAttack` se liberaba con el dueño en el aire, la excepcion
  seguia en el dueño hasta aterrizar: ~38 errores "Parameter body is null" seguidos en 270 peleas, uno por frame.
  Ahora se quita en `tree_exiting` del target, antes de que muera su RID, y el camino por RID ya no existe. No
  cambia ningun resultado. Comprobado en vivo: target liberado 1 → 0, fin normal sin señal colgada, dueño
  liberado 1 → 0.
- **Arreglado** (*2026-11-05*): `EcosystemPopulation._apply_mob` casteaba `creature.body` sin guarda, y
  `_assign_mobs` lo llama justo cuando el cuerpo ya no es valido: cualquier cuerpo liberado por fuera de la
  poblacion frenaba el juego ("Trying to cast a freed object"). En las peleas no pasa, porque la poblacion
  pone `body = null`; lo dispararon dos pruebas que liberaban cuerpos con `free()`. Se descarto una vez como
  artefacto de la prueba, y era un bug.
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
- Mirar por que la intermedia loca pierde contra la veloz cuerda desde N2 (ver novena tanda). Sospecha, no medida: la
  veloz cuerda esquiva 75 % y la intermedia carga 0.6-0.9 s y su heavy conecta 38 %.
- La carga de la veloz N2 quedo invertida: loca 0.40 s, cuerda 0.39 s. En las demas casillas la loca carga mas rapido.
- La fuerte N3 esquiva mas loca (17 %) que cuerda (15 %): en las demas casillas la locura le baja el esquive.

## Relacionado

- [[Escena Prueba IA]]
- [[Ecosistema Vivo]]
- [[Ataques Enemigos]]
- [[IA]]
- [[Stun]]

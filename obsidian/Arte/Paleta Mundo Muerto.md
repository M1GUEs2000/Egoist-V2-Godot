---
title: Paleta Mundo Muerto
tags:
  - egoist
  - arte
  - convencion
status: active
system_status: E2
hito: H1
---

# Paleta Mundo Muerto

> [!abstract] Que es esta nota
> Todos los colores del mundo **muerto**: cielo, mar, cesped, luz. El mecanismo del cambio
> (quien pinta, con que tiempos, como funciona `world_blend`) esta en [[Viraje de Mundo]];
> el otro lado esta en [[Paleta Mundo Vivo]].
>
> Fuente unica de todos estos valores: `data/world_visual_tuning.tres`. Los hex de abajo son
> el valor del inspector — se documentan para leer la paleta de un vistazo, **no** para
> copiarlos a mano a otro lado.

## La lectura

Magenta y morado **oscuros**, y la escena entera baja de brillo: el sol pierde dos tercios de su
energia y se pone azul frio, lo que da la lectura de "noche" sin que el sol del cielo cambie de
color. Aparecen las estrellas. El cielo cae casi a negro rojizo por abajo.

**Contraste cruzado a proposito**: la luz ambiente es **roja** (`#5F121D`) y el sol es **azul**
(`#8CA6F2`). Calido en el relleno, frio en la direccional.

`world_blend = 1.0`

## Cielo

Mismas cuatro zonas que el vivo. Recordar que **la camara isometrica mira hacia abajo**: los dos
`ground_*` son los que se ven, los `sky_*` casi nunca.

| Zona | Propiedad | Hex | RGB (0-1) |
|---|---|---|---|
| Cenit (arriba de todo) | `dead_sky_top` | `#BA116D` | 0.729, 0.067, 0.427 |
| Horizonte del cielo | `dead_sky_horizon` | `#622C63` | 0.384, 0.173, 0.388 |
| Horizonte del suelo ← **se ve** | `dead_ground_horizon` | `#6F2949` | 0.436, 0.159, 0.288 |
| Fondo del suelo ← **se ve** | `dead_ground_bottom` | `#160404` | 0.085, 0.016, 0.017 |
| Nubes | `dead_cloud` | `#592E6B` | 0.35, 0.18, 0.42 |

**Estrellas**: `star_color = #FFFFFF`. No tienen par vivo/muerto — escalan con `blend` dentro del
shader, asi que aparecen solo aca. Se ven **tambien en la mitad de abajo** del domo (no dependen
de la interseccion de plano que gatea a las nubes), que es justo la mitad que la camara muestra.
Son lo que de verdad vende el mundo muerto en juego.

**Sol del cielo**: sigue siendo `#FFE600`, igual que en el vivo. No vira a proposito — ver la
advertencia en [[Viraje de Mundo]].

## Mar

| Capa | Propiedad | Hex | RGB (0-1) |
|---|---|---|---|
| Hondo | `dead_water_deep` | `#059B9B` | 0.020, 0.608, 0.608 |
| Bajo | `dead_water_shallow` | `#08AF9E` | 0.031, 0.686, 0.620 |
| Cresta de ola | `dead_water_crest` | `#0FCFA4` | 0.059, 0.812, 0.643 |
| Espuma | `dead_water_foam` | `#A7A7A7` | 0.655, 0.655, 0.655 |

> [!note] El mar muerto es turquesa, no morado
> A diferencia del cielo, el mar **no** se va al morado: se satura a un turquesa brillante y la
> espuma baja de blanco a gris medio. Es lo que mas separa a los dos mundos en pantalla, porque
> el mar ocupa medio encuadre y el salto celeste→turquesa se lee de inmediato. Que no acompañe
> al morado del cielo es una eleccion, no un descuido — pero si alguna vez el mundo muerto
> "no se lee muerto", este es el knob que mas lo empuja.

## Cesped

| Extremo | Propiedad | Hex | RGB (0-1) |
|---|---|---|---|
| A | `dead_grass_primary` | `#06A49C` | 0.024, 0.643, 0.612 |
| B | `dead_grass_secondary` | `#1D415B` | 0.114, 0.255, 0.357 |

El extremo A acompaña al turquesa del mar muerto; el B es un azul petroleo oscuro (que ademas
coincide exactamente con el color `dead` de `WorldColorsTuning`).

Detalle tecnico del shader (forma, viento, billboard, interaccion con la luz) en [[Cesped]].

## Luz

| Que | Propiedad | Hex | Valor |
|---|---|---|---|
| Luz ambiente | `dead_ambient` | `#5F121D` | 0.371, 0.070, 0.114 |
| Niebla | `dead_fog` | `#512A32` | 0.318, 0.163, 0.197 |
| Sol (direccional) | `dead_sun_color` | `#8CA6F2` | 0.55, 0.65, 0.95 |
| Energia del sol | `dead_sun_energy` | — | **0.35** |

> [!important] La caida de energia es media lectura de "noche"
> `dead_sun_energy = 0.35` contra `1.0` del vivo. El color azul solo no alcanza: sin la caida de
> brillo la escena se lee "de dia con luz azul", no de noche. Si se toca uno de los dos hay que
> mirar el otro.

> [!note] La niebla es el fondo
> `dead_fog` (`#512A32`) es el color que de verdad se lee como fondo de pantalla, por encima del
> cielo. Primer knob a mover si el mundo muerto no se ve como deberia.

## Piezas identitarias

Las piezas que existen solo en este mundo se pintan desde `WorldColorsTuning`, paleta **hermana
pero separada** de la atmosferica — ver [[Colores de mundo]].

| Que | Propiedad | Hex |
|---|---|---|
| Albedo | `dead` | `#1D415B` |
| Emision / glow | `dead_emission` | `#C1FE1A` |

> [!warning] Discrepancia abierta con la convencion escrita
> [[Colores de mundo]] declara **MORADO = muerto**, pero el `.tres` tiene hoy un azul petroleo
> (`#1D415B`) con emision verde lima. La convencion escrita y los valores reales no coinciden.
> No se toco nada: hay que decidir cual de los dos manda y alinear el otro.

## Relacionado

- [[Viraje de Mundo]]
- [[Paleta Mundo Vivo]]
- [[Cesped]]
- [[Colores de mundo]]
- [[Direccion de Arte]]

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

Morados, y la escena entera baja de brillo: el sol pierde casi la mitad de su energia y se pone
azul frio, lo que da la lectura de "noche" sin que el sol del cielo cambie de color. Aparecen las
estrellas. El cielo cae casi a negro por abajo.

Todo el relleno es **frio**: cielo morado, ambiente y niebla azules. El unico calido en pantalla
es lo que tiene que destacar.

> [!important] El mundo muerto entero es frio para que los bloques se lean
> La luz de una feature (`OmniLight3D` del [[Bloques|traversal block]]) **se suma** al color que ya
> tiene el pixel, no lo reemplaza: en el cesped la puntual aporta su color puro sin pasar por el
> albedo (ver [[Cesped]]). Dos consecuencias que atan esta paleta:
>
> - **Ningun elemento de fondo puede compartir familia de tono con un color de feature.** Un cielo
>   magenta detras de un bloque fucsia deja el halo sin contra que destacarse.
> - **Cuanto mas claro el albedo, menos se nota la luz encima.** Una luz de luminancia baja —el
>   fucsia `#EE005A` esta en 0.22— no mueve un pixel que ya arranca claro. Sobre un morado oscuro,
>   la misma luz salta.
>
> Si se agrega un color a este mundo, se elige contra los colores de [[Colores de mundo]], no solo
> contra el resto de la atmosfera.

`world_blend = 1.0`

## Cielo

Mismas cuatro zonas que el vivo. Recordar que **la camara isometrica mira hacia abajo**: los dos
`ground_*` son los que se ven, los `sky_*` casi nunca.

| Zona | Propiedad | Hex | RGB (0-1) |
|---|---|---|---|
| Cenit (arriba de todo) | `dead_sky_top` | `#6A2D74` | 0.415, 0.178, 0.455 |
| Horizonte del cielo | `dead_sky_horizon` | `#532454` | 0.327, 0.142, 0.330 |
| Horizonte del suelo ← **se ve** | `dead_ground_horizon` | `#414168` | 0.255, 0.254, 0.409 |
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

El cesped **nuevo** (`visual/grass_new/`, el que cubre el terreno) lleva cinco colores: tres de
mata y dos de acento. Todos morados salvo `accent2`, el unico calido de la paleta del piso.

| Slot | Propiedad | Hex | RGB (0-1) |
|---|---|---|---|
| Mata A | `dead_grass_new_albedo1` | `#4D2F5A` | 0.304, 0.184, 0.354 |
| Mata B | `dead_grass_new_albedo2` | `#AB71D2` | 0.671, 0.444, 0.825 |
| Mata C | `dead_grass_new_albedo3` | `#7449A8` | 0.457, 0.287, 0.657 |
| Acento oscuro | `dead_grass_new_accent1` | `#4E2F5A` | 0.306, 0.184, 0.353 |
| Acento claro | `dead_grass_new_accent2` | `#E87077` | 0.911, 0.439, 0.467 |

El cesped **viejo** (`visual/grass.gdshader`) sigue con sus dos extremos turquesa:

| Extremo | Propiedad | Hex | RGB (0-1) |
|---|---|---|---|
| A | `dead_grass_primary` | `#00A3A2` | 0.000, 0.641, 0.634 |
| B | `dead_grass_secondary` | `#1D415B` | 0.114, 0.255, 0.357 |

El extremo A acompaña al turquesa del mar muerto; el B es un azul petroleo oscuro (que ademas
coincide exactamente con el color `dead` de `WorldColorsTuning`).

> [!note] `accent2` es el unico calido que queda en el piso
> Cada card de acento del instancer pinta el 100% de sus briznas con su slot
> (`accent_probability2 = 1.0` en `grass_new_accent_light_material.tres`), asi que ese salmon no
> es una brizna suelta: es toda una card. Es el punto de la paleta del piso que mas compite con la
> luz de un bloque encima — ver la advertencia de [[#La lectura]].

Detalle tecnico del shader (forma, viento, billboard, interaccion con la luz) en [[Cesped]].

## Luz

| Que | Propiedad | Hex | Valor |
|---|---|---|---|
| Luz ambiente | `dead_ambient` | `#213742` | 0.130, 0.216, 0.257 |
| Niebla | `dead_fog` | `#2C384D` | 0.173, 0.219, 0.304 |
| Sol (direccional) | `dead_sun_color` | `#B4C6F7` | 0.708, 0.778, 0.969 |
| Energia del sol | `dead_sun_energy` | — | **0.6** |

> [!important] La caida de energia es media lectura de "noche"
> `dead_sun_energy = 0.6` contra `1.1` del vivo. El color azul solo no alcanza: sin la caida de
> brillo la escena se lee "de dia con luz azul", no de noche. Si se toca uno de los dos hay que
> mirar el otro.

> [!note] La niebla es el fondo
> `dead_fog` (`#2C384D`) es el color que de verdad se lee como fondo de pantalla, por encima del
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
- [[Bloques]]
- [[Colores de mundo]]
- [[Direccion de Arte]]

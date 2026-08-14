---
title: Paleta Mundo Vivo
tags:
  - egoist
  - arte
  - convencion
status: active
system_status: E2
hito: H1
---

# Paleta Mundo Vivo

> [!abstract] Que es esta nota
> Todos los colores del mundo **vivo**: cielo, mar, cesped, luz. El mecanismo del cambio
> (quien pinta, con que tiempos, como funciona `world_blend`) esta en [[Viraje de Mundo]];
> el otro lado esta en [[Paleta Mundo Muerto]].
>
> Fuente unica de todos estos valores: `data/world_visual_tuning.tres`. Los hex de abajo son
> el valor del inspector — se documentan para leer la paleta de un vistazo, **no** para
> copiarlos a mano a otro lado.

## La lectura

Verde-azulado claro y **luminoso**. Un dia despejado sobre agua: el cielo cierra en verde por
arriba y se enfria a turquesa hacia el horizonte, el mar es casi un solo azul medio y el
contraste lo pone la espuma blanca. La luz direccional esta a **blanco puro y energia plena**:
es el unico de los dos mundos donde el sol pega de verdad.

`world_blend = 0.0`

## Cielo

El domo tiene cuatro zonas. **La camara isometrica mira hacia abajo**, asi que de la esfera del
cielo se ve casi solo la mitad de abajo: los dos `ground_*` son los que de verdad mueven el
fondo, y los dos `sky_*` recien aparecen si el FOV asoma por encima del horizonte.

| Zona | Propiedad | Hex | RGB (0-1) |
|---|---|---|---|
| Cenit (arriba de todo) | `living_sky_top` | `#B0E2A9` | 0.690, 0.886, 0.663 |
| Horizonte del cielo | `living_sky_horizon` | `#7DB9A3` | 0.490, 0.725, 0.639 |
| Horizonte del suelo ← **se ve** | `living_ground_horizon` | `#5CACAB` | 0.362, 0.674, 0.669 |
| Fondo del suelo ← **se ve** | `living_ground_bottom` | `#2E5258` | 0.180, 0.323, 0.346 |
| Nubes | `living_cloud` | `#FFFFFF` | 1.0, 1.0, 1.0 |

**Estrellas**: no se ven. Escalan con `blend`, o sea valen cero en el mundo vivo.

**Sol del cielo**: `#FFE600` con `sun_strength = 15.0`. Vive en `world_sky_material.tres`, **no**
en el tuning, porque no vira con el mundo (ver la advertencia en [[Viraje de Mundo]]).

## Mar

Cuatro capas. El azul es **casi un solo tono a proposito**: las tres primeras estan a un paso
una de otra y todo el contraste lo pone el blanco de la espuma.

| Capa | Propiedad | Hex | RGB (0-1) |
|---|---|---|---|
| Hondo | `living_water_deep` | `#499BC2` | 0.286, 0.608, 0.761 |
| Bajo | `living_water_shallow` | `#5DAAC8` | 0.365, 0.667, 0.784 |
| Cresta de ola | `living_water_crest` | `#7CC3D1` | 0.486, 0.765, 0.820 |
| Espuma | `living_water_foam` | `#DDDFDC` | 0.867, 0.875, 0.863 |

La altura de ola se cuantiza en `color_steps = 3` bandas planas antes de elegir el color, que es
lo que da el escalonado tipo Wind Waker en vez de un degradado suave.

## Cesped

Dos extremos de un degradado **por mata**, no de raiz a punta de una hoja: un ruido de mundo
elige un punto entre A y B para cada parche.

El cesped **nuevo** (`visual/grass_new/`, el que cubre el terreno) lleva cinco colores: tres de
mata y dos de acento, todos en la familia verde-agua.

| Slot | Propiedad | Hex | RGB (0-1) |
|---|---|---|---|
| Mata A | `living_grass_new_albedo1` | `#85C0A1` | 0.522, 0.753, 0.631 |
| Mata B | `living_grass_new_albedo2` | `#84C9D3` | 0.518, 0.788, 0.827 |
| Mata C | `living_grass_new_albedo3` | `#78C0C1` | 0.471, 0.753, 0.757 |
| Acento oscuro | `living_grass_new_accent1` | `#85C0A1` | 0.521, 0.752, 0.633 |
| Acento claro | `living_grass_new_accent2` | `#8BC9E2` | 0.544, 0.787, 0.885 |

El cesped **viejo** (`visual/grass.gdshader`) usa dos extremos de un degradado **por mata**, no de
raiz a punta de una hoja: un ruido de mundo elige un punto entre A y B para cada parche.

| Extremo | Propiedad | Hex | RGB (0-1) |
|---|---|---|---|
| A | `living_grass_primary` | `#84C9D3` | 0.518, 0.788, 0.827 |
| B | `living_grass_secondary` | `#569E71` | 0.337, 0.620, 0.443 |

Detalle tecnico de los dos shaders (forma, viento, billboard, interaccion con la luz) en [[Cesped]].

## Luz

| Que | Propiedad | Hex | Valor |
|---|---|---|---|
| Luz ambiente | `living_ambient` | `#2B5B38` | 0.167, 0.356, 0.220 |
| Niebla | `living_fog` | `#85B0B8` | 0.520, 0.689, 0.723 |
| Sol (direccional) | `living_sun_color` | `#FFFFCA` | 1.0, 1.0, 0.792 |
| Energia del sol | `living_sun_energy` | — | **1.1** |

> [!note] La niebla es el fondo
> `living_fog` (`#85B0B8`) es el color que de verdad se lee como fondo de pantalla, por encima
> del cielo. Si el mundo vivo "no se ve como deberia", este es el primer knob a mover, no los
> del cielo.

Ademas, el `Environment` de la escena tiene **niebla volumetrica** encendida (anisotropy 0.6,
length 32) para los god rays, y glow limitado a los niveles 1 y 2 — los niveles altos producian
cuadros enormes de luz (ver [[Direccion de Arte]]).

## Piezas identitarias

Aparte de lo atmosferico, las piezas que existen solo en este mundo (bloques, spike walls,
enemigos) se pintan desde `WorldColorsTuning`, que es una paleta **hermana pero separada** — ver
[[Colores de mundo]] para el por que.

| Que | Propiedad | Hex |
|---|---|---|
| Albedo | `living` | `#1DBDA3` |
| Emision / glow | `living_emission` | `#EE005A` |

> [!warning] Discrepancia abierta con la convencion escrita
> [[Colores de mundo]] declara **NARANJA = vivo**, pero el `.tres` tiene hoy un turquesa
> (`#1DBDA3`) con emision magenta. La convencion escrita y los valores reales no coinciden.
> No se toco nada: hay que decidir cual de los dos manda y alinear el otro.

## Relacionado

- [[Viraje de Mundo]]
- [[Paleta Mundo Muerto]]
- [[Cesped]]
- [[Colores de mundo]]
- [[Direccion de Arte]]

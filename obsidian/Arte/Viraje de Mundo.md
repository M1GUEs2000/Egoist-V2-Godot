---
title: Viraje de Mundo
tags:
  - egoist
  - arte
  - convencion
status: active
system_status: E2
hito: H1
---

# Viraje de Mundo

> [!abstract] Que es esta nota
> Como cambia **el arte** cuando el jugador cambia de mundo: que se pinta, quien lo pinta y
> con que tiempos. Los valores concretos de cada mundo no viven aca — estan en
> [[Paleta Mundo Vivo]] y [[Paleta Mundo Muerto]].

## La idea en una frase

El mundo no se cambia: se **vira**. Todo lo atmosferico (cielo, mar, cesped, luz, niebla) se
interpola de una paleta a la otra en el mismo tiempo que la onda del switch tarda en barrer la
geometria, asi que fondo y piezas terminan de darse vuelta **juntos**.

## Los tres mecanismos (no se pisan)

Hay tres formas distintas de cambiar segun el mundo, y confundirlas es el error clasico:

| Mecanismo | Que mueve | Como decide | Donde vive |
|---|---|---|---|
| **Barrido por posicion** | La geometria del greybox | Cada pixel compara su distancia al origen contra `burn_radius`: el frente pasa por encima | `visual/world_burn.gdshader` (ver [[World Switch]]) |
| **Viraje por tiempo** | Cielo, mar, cesped, ambiente, niebla, sol | Un solo numero global, `world_blend`, viaja de 0 a 1 | `visual/world_visual.gd` + shaders |
| **Repintado discreto** | Bloques, spike walls, enemigos, grietas | Cambian de color de golpe al cambiar el mundo | `World.world_color()` (ver [[Colores de mundo]]) |

Por que el fondo no puede usar el barrido: el cielo se dibuja **al infinito** y el mar es un
**plano unico y enorme**. No tienen una posicion contra la que medir un frente esferico; si se
intentara, el mar quedaria partido al medio con media pantalla de cada color y un corte duro
entre las dos. Por eso el fondo vira parejo, por tiempo.

## `world_blend`: el numero que manda

Un unico global shader parameter, declarado en `project.godot > [shader_globals]`:

```
world_blend = 0.0   -> mundo VIVO
world_blend = 1.0   -> mundo MUERTO
```

Cualquier shader que quiera acompañar el viraje solo tiene que declararlo y mezclar sus dos
paletas con el. **No pasa por GDScript ni una sola vez por frame** — el mix lo hace la GPU:

```glsl
global uniform float world_blend;
// ...
float blend = clamp(world_blend, 0.0, 1.0);
vec3 deep = mix(deep_color.rgb, deep_color_dead.rgb, blend);
```

Lo publica `WorldVisual`. **Sin un nodo `WorldVisual` en la escena el global queda en 0** y todo
se dibuja para siempre con la paleta viva.

## Quien pinta que

`visual/world_visual.gd` (nodo `WorldVisual`, uno por escena) hace **dos cosas distintas**:

### 1. Empuja las paletas enteras, una sola vez

Al abrir la escena le escribe a cada shader **sus dos paletas completas** (`living_*` y `dead_*`)
y despues no lo vuelve a tocar. El shader se encarga solo.

| Destino | Material | Que recibe |
|---|---|---|
| Cielo | `visual/sky/world_sky_material.tres` | 4 zonas del domo x2 + nubes x2 + estrellas |
| Mar | `visual/water_toon_material.tres` | 4 capas de agua x2 |
| Cesped | los que se listen en `grass_materials` | 2 extremos del degradado x2 |

### 2. Interpola por frame lo que no es shader

Lo que no tiene forma de leer un global porque es propiedad de nodo o de `Environment`:

- `Environment.ambient_light_color`
- `Environment.fog_light_color`
- `DirectionalLight3D.light_color` y `light_energy`

> [!note] Por que la niebla se escribe SIEMPRE, este prendida o no
> Con la camara isometrica mirando hacia abajo, **el fondo de pantalla es niebla, no cielo**.
> `fog_sky_affect` la mete tambien por encima del domo. Si se cambian los colores del cielo y no
> los de la niebla, el viraje casi no se lee: la niebla lo tapa. Es el knob que mas mueve el fondo.

## Los tiempos

El viraje **dura exactamente lo que la onda**, para que no terminen desfasados:

```
duracion = max_radius / speed      # los mismos numeros que usa WorldScan
```

Si el switch cae **de golpe** (sin onda, o `speed = 0`) se usa el fallback
`instant_switch_duration` (hoy **0.3 s**).

`blend_curve` (hoy **1.35**) redistribuye el tiempo *dentro* del viraje sin cambiar la duracion
total: mayor que 1 arranca lento y se da vuelta sobre el cierre; menor que 1 se va de una y
desacelera. Como los extremos siguen cayendo en los mismos segundos, **no puede** desincronizar
el fondo de la onda.

## Fuente unica de la paleta

> [!important] Los colores se tocan en UN solo archivo
> `data/world_visual_tuning.tres` (`WorldVisualTuning`). **No** en
> `world_sky_material.tres`, **no** en `water_toon_material.tres`, **no** en el `.gdshader`.
> Los materiales conservan solo forma y movimiento: tiling y viento de nubes, tamaño y velocidad
> de espuma, altura de ola, orilla, transparencia. Los valores declarados dentro de cada
> `.gdshader` son unicamente el fallback para escenas sin `WorldVisual`.

Cambiar un color ahi cambia los dos mundos en todas las escenas que tengan el nodo.

## Tunear viendo el resultado

`WorldVisual` corre con `@tool`, o sea **tambien en el editor**:

- Editar cualquier color en `world_visual_tuning.tres` repinta el viewport al instante (el nodo
  escucha la señal `changed` del Resource).
- El export **`editor_preview_blend`** (grupo *Editor*, 0 a 1) fuerza el punto del viraje sin
  correr el juego: se puede ver el mundo muerto, o el punto medio de la transicion, desde el
  editor. En juego se ignora — ahi manda `WorldManager`.

## Excepciones a proposito

> [!warning] El disco del sol del cielo NO vira
> `world_sky.gdshader` dibuja un sol propio a partir de `LIGHT0_DIRECTION`, y **no** lee
> `world_blend`. La decision fue que la iluminacion se sienta nocturna en el mundo muerto, no que
> el sol cambie de color en el cielo. El que vira es el `DirectionalLight3D` de la escena
> (`living_sun_color` / `dead_sun_color`), que es la luz que de verdad ilumina la geometria.

- Las **estrellas** no tienen par vivo/muerto: escalan con `blend` dentro del shader, asi que
  valen cero en el vivo y se llenan en el muerto con un solo color.
- Las nubes del cielo solo existen mirando hacia arriba (`EYEDIR.y > 0`, interseccion de plano).
  Las estrellas se ven siempre, que es lo que cura el hemisferio de abajo — el unico que la
  camara isometrica muestra de verdad.

## Donde esta puesto

| Escena | `WorldVisual` |
|---|---|
| `world/lvl1-003.tscn` | Si |
| Resto de las escenas | No |

> [!warning] Escena sin el nodo = sin viraje
> El sistema entero depende de que el nodo exista en la escena. Una escena sin `WorldVisual`
> se dibuja siempre con la paleta viva y su luz no cambia al switchear. Agregarlo es un `Node`
> pelado con `visual/world_visual.gd` como script, en la raiz: encuentra solo el
> `WorldEnvironment` y la `DirectionalLight3D` entre sus hermanos.

## Estado

- Verificado en juego con MCP en `lvl1-003`: el switch mueve ambiente, niebla, sol, cielo y mar
  a los valores del `.tres`. **La paleta en si no esta aprobada** — el feel y el color los
  aprueba Tutupa jugando (E2→E3).
- **Cesped ya vira**: `visual/grass.gdshader` declara `global uniform float world_blend` y los
  cuatro uniforms `living_grass_*` / `dead_grass_*`, pisados por `WorldVisual` via
  `grass_materials`. Detalle tecnico del shader (forma, viento, billboard, interaccion con la luz)
  en [[Cesped]] — igual que el resto del fondo, la paleta todavia no esta aprobada jugando.

## Relacionado

- [[Paleta Mundo Vivo]]
- [[Paleta Mundo Muerto]]
- [[Cesped]]
- [[Colores de mundo]]
- [[World Switch]]
- [[Direccion de Arte]]

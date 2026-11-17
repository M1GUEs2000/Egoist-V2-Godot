---
title: Viraje de Mundo
tags:
  - egoist
  - arte
  - convencion
status: active
system_status: E4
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
| Cielo (domo) | `visual/sky/world_sky_material.tres` | 4 zonas del domo x2 + nubes x2 + estrellas |
| Cielo (panorama) | el `sky_material` del Environment, si es `campo_sky.gdshader` | `living_sky_panorama` y `dead_sky_panorama` del tuning |
| Mar ([[Agua]]) | `visual/water_toon_material.tres` | 4 capas de agua x2 |
| Cesped | los que se listen en `grass_materials` | 2 extremos del degradado x2 |
| Cesped por zonas | los que se listen en `grass_new_materials` | 3 zonas x (base + oscuro + punta) x2 |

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

> [!note] El cielo del campo vira con DOS panoramas, no con el domo procedural
> `stylized_scene_3` usa un panorama equirectangular, no `world_sky_material.tres`.
> `PanoramaSkyMaterial` tiene una sola textura, asi que ahi el cielo solo podia cambiar de golpe.
> `world/stylized_3/campo_sky.gdshader` muestrea DOS panoramas y los cruza con `world_blend`. El
> motivo de fondo es el mismo que explica esta nota: el cielo se dibuja al infinito y no tiene
> posicion contra la que medir el frente, asi que vira por tiempo.

> [!important] El panorama se elige en el tuning, y acepta CUALQUIER textura
> Las dos texturas salen de `living_sky_panorama` / `dead_sky_panorama` (grupo *Panorama del cielo*
> de `WorldVisualTuning`), como el resto de la paleta. Son `Texture2D` sueltos: sirve cualquier
> equirectangular, venga del pack AllSky o de afuera.
>
> Los enums `sky_preset` / `sky_preset_dead` del panel `Controls` quedan **inertes** cuando el
> tuning declara un `living_sky_panorama` — mismo gate que ya cedia los colores y el sol, por la
> misma razon: el panel escribe al mover un slider y `WorldVisual` reescribe en cada viraje, asi
> que sin el gate el enum parecia andar y despues perdia contra el primer cambio de mundo. Era
> exactamente por que el cielo "no se dejaba cambiar".
>
> Con el tuning vacio el cielo vuelve a ser del panel y de sus 10 presets, que es como venia. Es a
> proposito: ceder el cielo por el solo hecho de que exista un `WorldVisual` dejaria negras a las
> escenas que tienen el nodo pero no declaran panorama.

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

| Escena | `WorldVisual` | Tuning |
|---|---|---|
| `world/lvl1-003.tscn` | Si | `data/world_visual_tuning.tres` |
| `world/stylized/stylized_scene_3.tscn` | Si | `world/stylized_3/campo_world_visual_tuning.tres` |
| Resto de las escenas | No | — |

> [!important] El color del campo (y su cielo) se toca en el tuning, NO en el panel
> El panel `Campo/ControlsCombinado` conserva la **forma** — tamaño de manchon, umbrales, escalones
> de sombra, donde arranca la punta, tramado — pero sus knobs de **color** quedan inertes cuando la
> escena tiene un `WorldVisual`, igual que los del sol. Los 18 colores del campo (9 por mundo) viven
> en `campo_world_visual_tuning.tres`, grupo *Cesped nuevo vivo* / *Cesped nuevo muerto*.
> El gate es `WorldVisual.exists_in()`, y existe porque un panel escribe al mover un slider mientras
> `WorldVisual` reescribe en cada viraje: sin el, el knob parecia andar y despues perdia contra el
> primer cambio de mundo.

> [!note] Por que la escena 3 tiene su propio tuning
> El `.tres` de `data/` esta tuneado para el greybox de lvl1-003. El campo estilizado parte de otra
> luz (ambiente verde oscuro, niebla celeste, sol calido), asi que apuntarlo al tuning compartido le
> cambiaba el mundo VIVO — que no es lo que se queria tocar. El export `tuning` de `WorldVisual`
> existe justamente para esto: misma maquinaria, paleta por escena.

> [!warning] Escena sin el nodo = sin viraje
> El sistema entero depende de que el nodo exista en la escena. Una escena sin `WorldVisual`
> se dibuja siempre con la paleta viva y su luz no cambia al switchear. Agregarlo es un `Node`
> pelado con `visual/world_visual.gd` como script, en la raiz: encuentra solo el
> `WorldEnvironment` y la `DirectionalLight3D` entre sus hermanos.

## Estado

- Listo para el prototipo: el switch vira ambiente, niebla, sol, cielo y mar a los valores del
  `.tres` sincronizado con la onda; solo requiere correcciones de bugs.
- **Cesped ya vira**: `visual/grass.gdshader` declara `global uniform float world_blend` y los
  cuatro uniforms `living_grass_*` / `dead_grass_*`, pisados por `WorldVisual` via
  `grass_materials`. Detalle tecnico del shader (forma, viento, billboard, interaccion con la luz)
  en [[Cesped]].

## Relacionado

- [[Paleta Mundo Vivo]]
- [[Paleta Mundo Muerto]]
- [[Cesped]]
- [[Colores de mundo]]
- [[World Switch]]
- [[Direccion de Arte]]

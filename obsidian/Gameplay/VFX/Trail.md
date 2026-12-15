---
title: Trail
tags:
  - egoist
  - gameplay
  - vfx
  - combate
status: active
system_status: E4
hito: H1
---

# Trail

Estela de la hoja: el arco que deja el arma al golpear. Subnota de [[VFX]].

| Pieza | Archivo |
|---|---|
| Nucleo | `visual/ribbon_trail.gd` (`RibbonTrail`) |
| Nodo | `visual/sword_trail.gd` (`SwordTrail`) |
| Shader | `visual/sword_trail.gdshader` |
| Tuning | `SwordTrailTuning` → `data/weapons/sword/sword_trail_tuning.tres` |
| Check | `tools/check_sword_trail.gd` |

## Es procedural, no una card

No hay mesh ni textura de arco en disco. Cada frame se muestrea el par (base, punta) de la hoja en
coordenadas de **mundo**, las muestras mueren a los `lifetime` segundos y las vivas se emiten como
una tira de triangulos (`ImmediateMesh`, `PRIMITIVE_TRIANGLE_STRIP`).

La forma sale del **movimiento real** del hueso `hand_r`, que es donde `PlayerAnimationController`
cuelga la hoja (ver [[Animacion Espada]]). Es lo que hace que el arco no pueda desincronizarse del
golpe: no hay una segunda fuente de verdad que alinear.

El nodo es `top_level` a proposito. Sus vertices ya estan en mundo, asi que si heredara el transform
del arma o del Player la estela viajaria con el jugador en vez de quedarse donde se dibujo — que es
exactamente lo que la haria dejar de ser una estela.

> [!important] Cuando se dibuja NO se tunea
> La prenden y apagan las **ventanas de dano**, o sea que sale de los mismos
> `hitbox_open`/`hitbox_close` del [[Contrato AttackClip|AttackClip]] del paso. No hay un segundo
> lugar donde tunear cuando aparece el arco.

El cierre usa `stop()` y no un corte seco: la cola que ya se dibujo se desvanece sola por su
`lifetime`, asi un golpe interrumpido no hace desaparecer el arco de golpe.

## El arco es del GESTO, no del hitbox

> [!warning] Enganchar la estela a UNA ventana deja gestos sin arco
> Durante un tiempo la estela vivia dentro de `begin_damage_window`, que abre la hoja (y el disco
> aereo en las armas que lo tienen, hoy solo el [[Mazo]]).
> Parecia que cubria todo el arma "sin tocar `sword.gd`", pero **tres gestos no pasan por ahi** y
> salian sin arco: el X cargado (tiene su `ChargedDashHitbox` propio) y el Y cargado terrestre y el
> tap atras + Y (usan el hitbox **vertical**). No se rompio nunca — nacio asi y no se noto.

La hoja hace el mismo swing en los tres casos; **de que hitbox sale el dano es otra decision**. Por
eso el control vive en `WeaponBase.emit_trail()` / `stop_trail()` y lo llama cada ventana:

| Ventana | Que gestos | Donde |
|---|---|---|
| `begin_damage_window` | Los dos combos, los cuatro taps direccionales, la Y cargada aerea, el X cargado sin barra | `weapon_base.gd` |
| `run_vertical_window` | Y cargado terrestre, tap atras + Y | `weapon_base.gd` |
| `_begin_charged_dash_window` | X cargado terrestre y aereo | `sword.gd` |

> [!important] Una ventana nueva tiene que llamar `emit_trail()`
> Es la unica regla que hay que recordar al agregar una fuente de dano al arma. `check_sword_trail`
> falla si alguna funcion abre un hitbox (`begin_swing`) sin prender la estela.

El X cargado teletransporta al Player al otro lado del enemigo al conectar. Eso **no** tiende una
banda recta de varios metros: la corta sola `max_segment_length` (ver abajo), que existe justo para
este caso.

## La estela es tambien la posicion de la hoja

Los dos markers son el unico lugar del arma que sabe donde esta el filo en el mundo, asi que
`RibbonTrail` los publica para quien los necesite:

| Funcion | Devuelve |
|---|---|
| `closest_point_on_ribbon(p)` | El punto del segmento base→punta de ESTE frame mas cercano a `p`. |
| `sweep_direction()` | Por donde barre la punta, de las dos ultimas muestras. `Vector3.ZERO` en el primer frame de la ventana. |

Lo usa el impacto de la [[Espada]] para nacer en el filo y encarar el swing (ver [[VFX]]). Es la
misma logica que el arco: **una sola fuente de verdad**, la hoja real. La hitbox no sirve para esto
—es generosa por feel— y una hitbox extra "fina" solo para el VFX seria justo la segunda referencia
que este nodo existe para no tener.

## Contrato nodo ↔ shader

Las dos UV de la tira son toda la superficie compartida:

| UV | Significado |
|---|---|
| `UV.x` | **Edad** de la muestra. 0 = recien salida de la hoja, 1 = la cola a punto de morir. |
| `UV.y` | **A lo ancho** de la hoja. 0 = base (empunadura), 1 = punta. |

El shader es `blend_add`, `unshaded` y `depth_draw_never` (para que la tira no se tape a si misma
donde se cruza a mitad del swing), pero conserva el depth **test**: la estela no se ve a traves de
las paredes.

## Cableado en la escena

En `sword.tscn`: `TrailBase` y `TrailTip` son `Marker3D` hijos del `BladeMesh`, asi que viajan solos
al hueso con el reparent del payload (`hand_attachment_payload`). El nodo `Trail` cuelga de la raiz
del arma y **no** lleva ese grupo.

Los markers se declaran como `NodePath` pero se resuelven UNA vez en `_ready` y lo que se guarda es
la referencia al nodo: despues del reparent el path relativo ya no resuelve, pero el nodo es el mismo
objeto y sigue devolviendo la posicion correcta.

El Mazo no tiene estela: `WeaponBase` busca el nodo `Trail` por nombre y es opcional.

`SwordTrail` tambien prende y apaga el blur y las rayas del swing (`swing_fx` → nodo `SwingFx`, ver
[[Blur y Rayas de la Espada]]). Desde 2026-12-15 la cinta queda **oculta** por defecto
(`SwordTrailTuning.ribbon_visible = false`, por capas) pero sigue muestreando: de ella salen la
direccion del barrido y el punto de contacto. *(pendiente de aprobar jugando)*

> [!note] `RibbonTrail` volvio a tener un solo consumidor
> Su otro uso era `SprintTrail`, una cinta plana sobre dos markers laterales del Player. Se elimino
> el 2026-08-14, reemplazado por las [[Afterimages]] (ver [[Sprint]]). La base generica se queda
> igual: fue la **regla de 2** la que la justifico en su momento, y deshacer una abstraccion ya
> escrita y funcionando no gana nada — el proximo efecto de cinta la vuelve a necesitar.

## Tuning

`SwordTrailTuning` esta agrupado por decision, no por tipo de dato.

| Grupo | Knobs | Que decide |
|---|---|---|
| Color | `gradient`, `tint`, `meter_tint`, `brightness` | El gradiente lleva la **forma** (grises + alpha) y los tintes el **color**. El gradiente se recorre por edad: su extremo izquierdo es lo que acaba de salir de la hoja. **Su alpha es lo que apaga la cola** — un gradiente que termina opaco deja la estela cortada en seco. |
| Forma | `lifetime`, `base_fade`, `min_sample_distance`, `max_segment_length` | `lifetime` ES el largo del arco. `base_fade` afina la estela hacia la empunadura, que es lo que la hace leer como un corte y no como una cinta. |
| Erosion | `erosion_noise`, `erosion_scale`, `erosion_scroll`, `erosion_strength`, `erosion_softness` | Rompe el borde de la cola. El ruido es procedural (`NoiseTexture2D` + `FastNoiseLite`), sin PNG en disco. |

> [!important] El gradiente NO lleva el color
> Es escala de grises con su alpha; el color lo pone el tinte, porque el shader los **multiplica**.
> Un gradiente ya pintado de azul se apaga a negro en cuanto se lo tinta de rojo. `check_sword_trail`
> falla si el gradiente vuelve al default de Godot (negro→blanco), que deja la estela apagada en la
> hoja y encendida en la cola — al reves de lo que tiene que ser, y se confunde con "hay que tunear".

## El color dice si el golpe costo barra

`tint` azul = gesto gratis. `meter_tint` rojo = **el golpe pago meter**: RT en los taps direccionales,
cualquier cargado, sweet spot.

Es el unico canal que dice "esto costo" **mientras** el golpe sale. Todo lo demas que cambia con la
barra —mas dano, mas recorrido, el paso extra, la onda de corte— no se ve hasta que conecta o hasta
que el gesto ya termino.

Lo decide `WeaponBase._swing_paid_meter`, que se pone en false en **cada** `begin_routine()`: un
gesto que no lo declara es gratis por default, y por eso la rama sin barra de la X cargada —la que
cae a un swing normal— sale azul sola.

> [!warning] `with_meter` no alcanza para saber si costo
> En un tap `with_meter` **es** el RT que ya se cobro, pero en un cargado significa "solto en sweet
> spot" y el cargado paga su barra en las dos ramas. Por eso `run_attack_sequence` tiene un
> `paid_meter` aparte, que los tres cargados de la Espada pasan explicito.

Dos que se calibran contra otra cosa y no a ojo:

- **`lifetime`** contra el largo del golpe (los pasos de la cadena rondan 0.4 s). Por encima de eso
  la estela sobrevive al propio golpe y se empieza a ver desprendida de la hoja.
- **`max_segment_length`** contra la velocidad real del swing. Si la hoja salta mas que esto entre
  dos frames la estela se **corta** en vez de tender una banda recta gigante: es la proteccion
  contra los teleports que el juego ya tiene (el X cargado que atraviesa al enemigo, el world
  switch). Tiene que ser mayor que lo que la punta recorre en un frame a pleno swing — si no, se
  corta sola a mitad de golpe — y menor que el salto del dash.

## Verificacion

Estado **E4**: feel aprobado por Tutupa jugando (2026-08-27).

## Pendiente H1
- El azul/rojo de la hoja convive con los aros rojos de carga
  (`WeaponTuning.sweet_spot_indicator_color`): verificar jugando que el reloj siga legible sin
  confundirse con la estela del gesto.
- Falta la capa de **highlight** (ver [[Animacion Espada]] > H3): sobre lo que ya existe es una
  segunda tira mas delgada con su propio gradiente. `base_fade` es hoy un sustituto pobre.

## La slash card ya la reemplaza en parte

Desde 2026-10-08 los golpes cuya animacion tiene card en `WeaponTuning.slash_by_clip` dibujan la
[[Slash Card]] en vez de la estela. La estela **se sigue muestreando invisible** en esos golpes: el
impacto saca de ella el punto de contacto. La card cuelga de `emit_trail()` por la misma razon que
la estela (todos los swings pasan por ahi). Los clips sin card siguen con la estela.

## Relacionado

- [[VFX]]
- [[Slash Card]]
- [[Animacion Espada]]
- [[Espada]]
- [[Contrato AttackClip]]
- [[Combate]]

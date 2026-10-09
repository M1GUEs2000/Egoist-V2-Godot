---
title: Afterimages
tags:
  - egoist
  - gameplay
  - vfx
  - combate
  - sistema
status: active
system_status: E4
hito: H1
---

# Afterimages

Siluetas congeladas que el Player deja atras. Salen en **combate** (cuando un gesto gasta meter) y
en **traversal** (dash, doble salto, sprint y wall slide). Subnota de [[VFX]].

| Pieza | Archivo |
|---|---|
| Nodo | `visual/mesh_afterimages.gd` (`MeshAfterimages`) |
| Shader | `visual/mesh_afterimages.gdshader` |
| Tuning | `MeshAfterimagesTuning` → **un `.tres` por fuente** en `data/` |
| Escena | nodo `Afterimages` en `player.tscn` |

## Es la pose REAL, no una copia animada

`MeshInstance3D.bake_mesh_from_current_skeleton_pose()` hornea la deformacion del esqueleto de ESE
frame en un `ArrayMesh` suelto. El ghost resultante ya no depende del `Skeleton3D`: se queda quieto
mientras el maniqui sigue su golpe. Es el equivalente exacto del `BakeMesh()` de Unity, disponible
nativo desde Godot 4.4.

La fuente es cualquier `MeshInstance3D` bajo `Visual` que tenga **skin y esqueleto** — hoy uno solo,
`Visual/UAL2_Standard/Armature/Skeleton3D/Mannequin`, y por eso el efecto sale barato (un horneado
por pose). El personaje final de H3 puede llegar partido en varios meshes; ver "Costo" abajo.

> [!important] El ghost se ancla al MUNDO, no al Player
> Es el efecto entero: el jugador se va y la silueta se queda. Mismo criterio que el estallido del
> parry y el de [[#VfxSweetSpotActivate|sweet spot]]. Colgado del Player viajaria con el cuerpo y no
> se leeria ningun desplazamiento — o sea, no habria afterimage.
>
> Se copia el `global_transform` del **mesh**, no el del Player: el maniqui cuelga de un `Visual` con
> rotacion y escala propias (el UAL mira +Z y va con 180° en Y), y copiar solo la posicion perderia
> todo eso.

## Las cinco fuentes, y un perfil para cada una

La API es una sola: `activate(Source, sweet_spot := false)`. El llamador dice **que** es; el look
sale entero del `.tres` de esa fuente. Ningun sistema pasa colores ni tiempos.

| `Source` | Quien la pide | Perfil | Ritmo |
|---|---|---|---|
| `COMBAT` | `WeaponBase.mark_current_attack_paid_meter()` | `mesh_afterimages_tuning.tres` | por gesto |
| `DASH` | `PlayerDash.tick()`, solo en `force_dash` (el dodge y el airdash usan el dash de humo desde 2026-10-08, ver [[Dash y Airdash]]) | `mesh_afterimages_dash_tuning.tres` | continuo |
| `DOUBLE_JUMP` | `Player._burst_double_jump()` | `mesh_afterimages_double_jump_tuning.tres` | pulso |
| `SPRINT` | `Player._set_traversal_afterimages()` | `mesh_afterimages_sprint_tuning.tres` | continuo |
| `WALL_SLIDE` | `Player._set_traversal_afterimages()` | `mesh_afterimages_wall_slide_tuning.tres` | continuo |

> [!important] Un perfil por fuente, no uno con overrides
> Es la misma regla que los `AttackMovementProfile` de las armas (ver [[Armas]] > Un perfil por
> gesto): dos fuentes que hoy se sienten igual llevan perfiles separados igual, para poder tunearlas
> aparte sin que una arrastre a la otra. El sprint esta encendido la mitad de la partida y el dash
> dura 0.15 s — no hay un ritmo que sirva para los dos.

### Continuo se pide cada frame, y eso es todo el control

`activate()` **extiende** la ventana en vez de reiniciarla, asi que un estado sostenido se cubre
pidiendo siluetas cada frame mientras dure. No hay timer que arrancar ni que apagar: el
`active_time` de esos perfiles pasa a significar **cuanto sigue la cola despues de soltar**, y por
eso es corto (0.12 s).

Es la misma propiedad que ya necesitaba el combate por otro motivo: un gesto de varios pasos declara
que pago una vez **por paso**, y reiniciar dejaria un hueco entre paso y paso.

### Cual gana cuando dos se pisan

`COMBAT` le gana a todo; entre fuentes de traversal manda la ultima que pide.

Dashear a mitad de un cargado no puede cambiarle el color al gesto que costo barra: eso convertiria
el magenta en una señal poco confiable, que es justo lo que este efecto no puede permitirse. Es el
caso vivo del X cargado de la [[Espada]], que ES un `force_dash` — pide las dos, y sale magenta.

El wall slide le gana al sprint por especificidad (los dos son continuos y se dan juntos seguido).

> [!note] El umbral del sprint es heredado
> `PlayerTuning.sprint_afterimages_min_level` (0.35) es el que prendia la **cinta del sprint**, que
> estas siluetas reemplazaron y que se elimino el 2026-08-14 (ver [[Sprint]]). Sobrevivio porque
> sigue diciendo lo mismo —"estas corriendo en serio"— y porque es el mismo que decide el humo
> continuo: las tres señales del sprint entran juntas o no entra ninguna.

### Combate: enganchado al flag, no a cada gesto

`mark_current_attack_paid_meter()` es el **punto unico** por donde pasa la declaracion "este gesto
costo barra": lo llama `AttackSequenceRunner.run_attack_sequence` con RT (`with_meter`) o con pago
(`paid_meter`), y tambien los cargados del [[Mazo]] que todavia viven fuera de ese runner.

La alternativa era llamarlas desde `emit_trail()` o desde cada rutina de arma. Colgadas del flag que
**ya** decide el rojo de la [[Trail|estela]] es imposible que las dos digan cosas distintas sobre el
mismo golpe, y un gesto nuevo que cueste barra las hereda sin una linea de codigo.

`sweet_spot` ya esta resuelto en ese punto: `arm_sweet_spot` corre ANTES de la rutina del cargado
porque el arma necesita el flag para cobrar el meter con descuento (ver [[Sweet Spots]]). Dentro de
una ventana abierta el escalon solo puede SUBIR — un paso posterior que no acerto la ventana no
puede apagarselo a la cola que ya salio.

## El sweet spot brilla mas, y son escalas

Solo lo usa `COMBAT`; los perfiles de traversal lo traen apagado (`sweet_spot_enabled = false`), que
es lo correcto — no hay ventana de destreza que premiar en un dash.

`sweet_spot_*` son **multiplicadores** sobre los valores normales, no un segundo juego de knobs. Un
juego aparte se desincroniza al primer retuneo del look base — mismo criterio que la variante RT de
los taps, que es un porcentaje y no otro perfil (ver [[Armas]] > La variante RT es un porcentaje).

| Knob | Default | Que sube |
|---|---|---|
| `sweet_spot_brightness_scale` | 1.9 | La silueta entera. Primer knob si el escalon no se nota. |
| `sweet_spot_rim_scale` | 1.6 | Solo el CONTORNO. Es lo que mantiene la lectura de silueta en vez de mancha. |
| `sweet_spot_active_time_scale` | 1.0 | Cola mas larga (mas siluetas). Apagado por default. |
| `sweet_spot_interval_scale` | 1.0 | Siluetas mas juntas. **Es el multiplicador del costo**: a 0.5 se hornea el doble. |

## Dos colores, y cada uno dice de que sistema viene

| Fuente | Color | Por que ese |
|---|---|---|
| `COMBAT` | magenta `#EE005A` | El mismo `SwordTrailTuning.meter_tint` que ya dice "este golpe costo barra" mientras el golpe sale. La silueta y el arco de la hoja salen del mismo gesto, asi que salen del mismo color y se leen como una sola cosa. |
| Las cuatro de traversal | lima neon `#C1FE1A` | El verde de traversal del proyecto (`World.COLOR_TRAVERSAL_DASH`), el mismo que hablan el dash, el bloque verde, la estela y el humo del sprint. Ver [[Colores de mundo]]. |

El corte magenta/verde no es decorativo: separa **gastar recurso peleando** de **moverse**. Es la
misma frontera que ya tiene el [[Meter|meter button]], que hace las dos cosas con un solo boton.

Los dos son **copias del valor**, no lecturas de su fuente. El Player no tiene por que preguntarle a
un arma de que color brilla (y el [[Mazo]] ni siquiera tiene estela), y un perfil de traversal que
lea la constante no se podria sacar de la familia cuando haga falta. Si se retunean, se mueven a
mano — es el precio de no acoplar el Player al arma ni el `.tres` a una `const`.

> [!note] El perfil COMBAT tiene un segundo lector
> `mesh_afterimages_tuning.tres` tambien pinta el **dash de humo de los golpes pagados**
> (`MeterDashSmoke.color_profile`, ver [[Dash y Airdash]]): sus estelas, filo y escamas salen del
> mismo `tint` ↔ `gradient_tint` con el mismo ritmo. Aca SI se lee el recurso en vez de copiarlo: es
> el mismo gesto diciendo "esto costo barra", y retunear el gradiente tiene que mover los dos.
> *(2026-10-09)*

> [!note] El reloj de carga usa su propio color
> `WeaponTuning.sweet_spot_indicator_color` pinta los aros y el preview del HUD. La silueta mantiene
> su paleta porque sale junto con la estela del gesto, no junto con la carga. *(actualizado 2026-09-01)*

## Va en MEZCLA, no en aditivo

Estas siluetas salen alrededor del jugador, o sea **al aire libre**, y el mundo de Egoist es gris
claro (~0.75). En aditivo el efecto solo puede ir hacia el blanco: con brillo alto revienta en una
mancha sin forma y con brillo bajo desaparece. En `blend_mix` la silueta sobrevive contra cualquier
fondo, y **el glow no se pierde** — el `glow_hdr_threshold` del mundo es 1.0, asi que un color por
encima de 1 dispara el bloom igual. Misma decision que [[VFX#VfxClash|VfxClash]].

`depth_draw_never` evita que un ghost se tape a si mismo donde la pose se cruza, pero el depth
**test** queda: las siluetas no se ven a traves de las paredes. Tampoco proyectan sombra — una
silueta que da sombra delata que es geometria.

## Tuning

| Grupo | Knobs | Que decide |
|---|---|---|
| Color | `tint`, `brightness`, `rim_boost`, `fresnel_power`, `body_fill` | `body_fill` es el que separa "cascara" de "mancha": 0 = solo contorno, 1 = silueta llena. Por encima de ~0.4 deja de leer como fantasma y empieza a leer como una copia opaca del player. |
| Ritmo | `active_time`, `snapshot_interval`, `fade_time`, `max_ghosts` | `snapshot_interval` es el knob de COSTO, ver abajo. `max_ghosts` es presupuesto, no look. |
| Sweet spot | las cuatro escalas de arriba | El escalon de la ventana acertada. |

## Costo

> [!warning] Cada snapshot frena un instante el RenderingServer
> `bake_mesh_from_current_skeleton_pose()` tiene que bajar la geometria ya deformada desde la GPU, y
> la propia doc de Godot avisa del stall. `snapshot_interval` es el unico knob caro que hay aca.

Las fuentes de **pulso** son baratas y acotadas: el costo es `active_time / snapshot_interval`
horneados por gesto (~7 el dash, ~6 el doble salto), y solo salen cuando el jugador hace algo.

> [!warning] Las CONTINUAS no tienen techo de tiempo, solo de ritmo
> El sprint y el wall slide hornean `1 / snapshot_interval` veces **por segundo** mientras esten
> encendidos: ~12/s el sprint (0.085) y ~9/s el wall slide (0.11). Una carrera larga es el peor caso
> del efecto entero, y es el que hay que mirar con el profiler antes de bajarles el intervalo.
>
> Sus perfiles arrancan mas espaciados que los de pulso justamente por eso, no por gusto: bajarle el
> intervalo al sprint es la forma mas facil de convertir esto en un problema de rendimiento.

Todo se multiplica por la cantidad de meshes skineados — hoy uno solo (el maniqui), y por eso el
efecto sale barato. Un personaje de H3 partido en cinco lo quintuplica entero.

Sin pooling a proposito (marcado `# ponytail:` en el nodo): con un solo mesh el churn de `ArrayMesh`
todavia no se paga. Si el personaje de H3 llega partido, ahi entra reusar
`bake_mesh_from_current_skeleton_pose(existing)`.

## Verificacion

Estado **E4**: feel aprobado por Tutupa jugando (2026-08-27) en las cinco fuentes.

## Pendiente H1
- **El sprint es el riesgo de costo**: es el que mas rato esta encendido (ver arriba). Y ahora es
  ademas la señal PRINCIPAL de la carrera —la cinta que competia con el se elimino (ver [[Sprint]])—,
  asi que si no se lee bien no queda un respaldo detras.
- El **wall slide** casi no cambia de pose contra la pared: hay que ver si las siluetas se apilan
  encima de si mismas en vez de leerse como recorrido. Su `snapshot_interval` (0.11) es el mas alto
  de todos justamente por eso, y puede necesitar subir mas.
- Mirarlo contra fondo CLARO **y** contra un enemigo oscuro: va en mezcla justamente por lo primero,
  pero el brillo se calibro a ojo.
- El magenta convive con el amarillo→tomate del tajo de impacto y el rojo de los aros de carga. La
  [[Trail|estela]] ya tenia el mismo pendiente: hay que decidir el vocabulario de colores junto.
- Verificar que el lima neon nuevo de traversal no se pierda contra el cesped —que es el motivo del
  cambio— ni reviente contra el cielo claro. Toca a todo el vocabulario verde, no solo a esto (ver
  [[Colores de mundo]]).

## Relacionado

- [[VFX]]
- [[Trail]]
- [[Meter]]
- [[Sweet Spots]]
- [[Colores de mundo]]
- [[Sprint]]
- [[Dash y Airdash]]
- [[Wall Slide y Wall Jump]]
- [[Combate]]
- [[Traversal]]

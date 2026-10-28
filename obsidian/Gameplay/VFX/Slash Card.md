---
title: Slash Card
tags:
  - egoist
  - gameplay
  - vfx
  - combate
status: active
system_status: E3
hito: H1
---

# Slash Card

Arco de corte autorado en Blender que **reemplaza a la [[Trail|estela procedural]]** en los golpes de
la [[Espada]] cuya animacion tiene card asignada. Subnota de [[VFX]]. Es el intercambio que
[[Animacion Espada]] > H3 dejaba para mas adelante, adelantado a pedido de Tutupa (2026-10-08).

> [!important] Desde 2026-10-28 la card ES el golpe de la Espada
> Las animaciones de combate del Player se dejaron de reproducir (eran placeholder). La hoja y su
> hitbox **recorren la card** del paso con `CardBlade`: lo que se ve barrer es lo que pega. Detalle
> en [[Combate#De donde sale el arco de un golpe]]. La nota bajo a E2 mientras se probaba y volvio a **E3**: Tutupa
> aprobo jugando el golpe que sigue a la card (2026-10-28).
>
> - `VfxSlashArc.head_progress()` / `head_edges(progress)`: donde esta la cabeza del corte y sus
>   bordes interno/externo, medidos una vez por escena de la UV de la capa Base (`UV.x` = largo,
>   `UV.y` = ancho). No hay formula del arco: sirve para las cuatro variantes y cualquier re-export.
> - Un clip sin card no mueve la hoja, asi que la tabla cubre TODOS los clips de la Espada. Se
>   sumaron `Sword_Regular_B` (la diagonal de A espejada), `Sword_Heavy_Combo` (vertical de arriba
>   hacia abajo: el launcher espejado) y `Sword_Lunge` (como `Sword_Dash`). Son primer disparo,
>   sin ver en juego.
> - Para cambiar donde pega un golpe se tunea su card (`offset`, `rotation_degrees`, `scale`,
>   `mirror`): la hoja la sigue sola.

| Pieza | Archivo |
|---|---|
| Geometria | `assets/vfx/SlashBasico.glb` (coleccion SlashBasico de `tools/art_sources/slash_vfx_anatomy.blend`) · variantes `SlashCirculo.glb`, `SlashRecto.glb` y `SlashBlanco.glb`, ver abajo |
| Nodo | `visual/vfx_slash_arc.gd` (`VfxSlashArc`) · escenas `visual/vfx_slash_{basico,circulo,recto,blanco}.tscn` |
| Shader | `visual/vfx_slash_arc.gdshader` (port del grupo `SlashMask` de Blender) |
| Capas | `visual/vfx_slash_basico_{wind,base,highlight,specks}.tres` (las variantes solo traen Base propia) |
| Ubicacion por golpe | `SlashPlacement` (`data/slash_placement.gd`) |
| Tabla por animacion | `WeaponTuning.slash_by_clip` → `data/weapons/sword/sword_tuning.tres` |
| Check | `tests/test_slash_by_clip.gd` |

## Division Blender ↔ Godot

La misma que el impacto `VfxHitLinea` (ver [[VFX]]):

- **Blender pone la geometria**: una media luna plana de 300° (o el circulo / la franja recta, ver
  [[#Variantes de forma]]) con cuatro capas coplanares (Wind, Base,
  Highlight, Specks), UV "Arc" (a lo largo) y UV2 "Local". Re-exportar el glb cambia la forma sin
  tocar Godot. Las capas `Impact*` del glb se ocultan: el impacto lo pone el arma.
- **Godot pone la forma del corte, el color y el tiempo**: los drivers `slash_progress` /
  `slash_erode` de Blender son las `instance uniform` `progress` / `erode` de cada capa.

Va en `blend_mix`, no aditivo: sale al aire libre contra el mundo gris claro (ver
[[VFX#Aditivo o mezcla: lo decide el FONDO contra el que sale el efecto]]).

## Direccion del corte por paso: `AttackStep.cut` *(2026-10-28)*

> [!tip] La forma corta de pedir un golpe
> Cada paso de un `AttackSequence` dice **en palabras** hacia donde corta, y la card (y la hoja del
> Player, que la recorre) sale orientada sola. En el `.tres` es UNA linea dentro del
> sub-recurso del paso:
>
> ```text
> cut = "diagonal_izquierda_abajo_a_derecha_arriba"
> ```

Visto desde atras del atacante, de donde arranca a donde termina:

| `cut` | Corte | Giro que arma |
|---|---|---|
| `"tabla"` (default) | Como antes: la orientacion de `slash`, o la de `slash_by_clip` | — |
| `"horizontal_izquierda_a_derecha"` | Horizontal, izquierda → derecha | alabeo 0, `mirror` |
| `"horizontal_derecha_a_izquierda"` | Horizontal, derecha → izquierda | alabeo 0 |
| `"vertical_arriba_a_abajo"` | Vertical, arriba → abajo | alabeo -90, `mirror` |
| `"vertical_abajo_a_arriba"` | Vertical, abajo → arriba | alabeo -90 |
| `"diagonal_izquierda_abajo_a_derecha_arriba"` | Diagonal, izquierda abajo → derecha arriba | alabeo +30, `mirror` |
| `"diagonal_izquierda_arriba_a_derecha_abajo"` | Diagonal, izquierda arriba → derecha abajo | alabeo -30, `mirror` |
| `"diagonal_derecha_abajo_a_izquierda_arriba"` | Diagonal, derecha abajo → izquierda arriba | alabeo -30 |
| `"diagonal_derecha_arriba_a_izquierda_abajo"` | Diagonal, derecha arriba → izquierda abajo | alabeo +30 |

- Lo resuelve `AttackStep.resolved_slash()`: la tabla `AttackStep.CUTS` traduce cada nombre a
  alabeo + `mirror`. Las diagonales van a `AttackStep.DIAGONAL_DEGREES` (30, la del `Sword_Regular_A`
  aprobada jugando).
- Con un `cut`, la `slash` del paso (si la hay) solo aporta escena, `offset`, `scale` y
  `sweep_scale`: el giro lo pone el corte. Sin `slash`, sale la carta basica por defecto.
- Un clip al reves (`play_backwards`) ya no da vuelta un corte dicho en palabras: se descuenta.
- Sirve para el Player y para los enemigos (`MeleeAttack` lee lo mismo), en cualquier paso, incluidos
  los X cargados y los launchers de hitbox vertical.
- Un nombre mal tipeado no rompe: cae a la tabla y deja un `push_warning` con el `.tres`.
- `tests/test_slash_by_clip.gd` (`test_every_cut_sweeps_where_it_says`) mide la cabeza de la carta y
  comprueba que cada nombre barre hacia donde dice.
- Un paso sin animacion (`AttackClip` con nombre vacio) tambien dibuja su card, barriendo lo que dura
  su ventana (`WeaponBase.note_step_slash`).

## Es de la ANIMACION, no del golpe

> [!important] Una animacion, una card
> `WeaponTuning.slash_by_clip` mapea el nombre del clip (`AttackClip.clip`) a su `SlashPlacement`.
> Todo golpe que use ese clip —en cualquier combo, cargado o tap— dibuja la misma card. Las
> animaciones se repiten mucho entre gestos, asi que configurarla golpe por golpe era repetir lo
> mismo en cada `.tres`.

| Clip | Card |
|---|---|
| `Sword_Regular_A` | Diagonal, derecha → izquierda, de abajo hacia arriba (alabeo -30°) |
| `Sword_Regular_B` | La misma diagonal de vuelta, izquierda → derecha (alabeo -30°, `mirror`) — 2026-10-28 |
| `Sword_Dash` | Horizontal, izquierda → derecha (`mirror`) |
| `Sword_Lunge` | Como `Sword_Dash` (`mirror`) — 2026-10-28 |
| `Sword_Regular_C` | La vuelta, izquierda → derecha (`mirror`) |
| `Sword_Launcher` | Vertical, de abajo hacia arriba (alabeo -90°) |
| `Sword_Heavy_Combo` | Vertical, de arriba hacia abajo (alabeo -90°, `mirror`) — 2026-10-28 |

- Un clip con `play_backwards` barre **espejado** solo.
- `AttackStep.slash` pisa la tabla para un golpe puntual.
- Un clip sin entrada sigue con la estela de siempre.

### Gestos con card propia (`AttackStep.slash`)

Dos gestos piden una forma que su animacion no puede imponer a todos los que la comparten, asi que
la card va en el paso y no en la tabla:

| Gesto | Pasos | Card | Por que no va en la tabla |
|---|---|---|---|
| Adelante + X en piso (`sword_tap_forward_x_ground.tres`) | Los dos giros (`Sword_Regular_C`) | `vfx_slash_circulo.tscn`, `mirror` como la vuelta | `Sword_Regular_C` tambien es la vuelta del combo terrestre y del aereo, que conservan su media luna. |
| X + Salto (`sword_x_jump.tres`) | Subida (`Sword_Launcher`) y bajada (`Sword_Launcher` al reves) | `vfx_slash_recto.tscn`, de pie en el plano del swing | `Sword_Launcher` lo comparten media docena de gestos con el arco vertical de la tabla. |

### En los enemigos

`MeleeAttack` dibuja la card con el mismo armado que `WeaponBase._spawn_slash`, contra el cuerpo del
enemigo: primero `AttackStep.slash`, si no la de `vfx_tuning.slash_by_clip`. `VfxSlashArc.opacity`
(alpha real del tinte en el shader) deja que su card sea translucida. Ver
[[Ataques Enemigos]] > Efectos del golpe enemigo.

> [!note] Si un dia la vuelta TODA debe ser circulo
> Es mover la entrada `Sword_Regular_C` de `slash_by_clip` a la escena del circulo y sacar el
> `slash` de los pasos. Hoy no: Tutupa lo pidio para el gesto.

## Variantes de forma

Las tres salen de la misma anatomia (cuatro capas, mismo shader, mismos UV): solo cambia la malla.
Cada una tiene **su propia escena en el `.blend`**, con camara y curvas `slash_progress`/`slash_erode`
propias, para no tocar la de las otras.

| Variante | Escena Blender | Forma | Diferencia en Godot |
|---|---|---|---|
| Basico | `Scene` | Media luna de 300° | — |
| Circulo | `SlashCirculo` | El mismo arco estirado a 360° | Base con `length_` 1.0 y `taper` 0.35: con los valores del basico la cola se apagaba y dejaba un hueco, y no se leia como circulo cerrado. |
| Recto | `SlashRecto` | Franja de ~4.5 × 1.8 m (escala 1), casi recta, con la cola curvada hacia el lado concavo | La misma Base que el circulo. Sin girar queda acostada y barre de atras (+Z) hacia el frente (-Z); el lado convexo (filo + viento) es +X. |
| Blanco | `SlashBlanco` | Arco eliptico de 220° (radio 1.6 m, eje menor al 75%, se cierra un 5% en espiral) y banda angosta (~0.6 m): envuelve al cuerpo en vez de llenar el disco | Blanco y translucido (transparencia comun a las cuatro, ver abajo) y Base propia blanca (`vfx_slash_blanco_base.tres`, forma del circulo, `strength` 1). Es la **card de los enemigos**: la llevan los cuatro pasos de `melee_ground_combo.tres` (giro y `mirror` copiados de la tabla del player por animacion). |

> [!important] La curva y el ancho del Recto estan en la MALLA
> Cuanto se dobla la cola y la proporcion ancho/largo no son uniforms: cambiarlos es regenerar la
> malla en Blender (script de la escena `SlashRecto`) y re-exportar. El resto se tunea en el `.tres`.

### Transparencia (las cuatro cartas)

El glb solo trae geometria: el Transparent BSDF de Blender no viaja. En Godot la translucidez la ponen
tres knobs de `VfxSlashArc`, por escena, que pisan a las cuatro capas por instancia (no tocan los
`.tres` compartidos):

| Knob | Valor (aprobado jugando) | Que hace |
|---|---|---|
| `opacity` | 0.09 | Alpha de la carta entera. `MeleeAttack.slash_opacity` lo pisa cuando el enemigo toma prestada la del player. |
| `mask_alpha` | 0.05 | 0 = alpha plano tras el dither; 1 = el alpha sigue a la mascara y se desvanece hacia bordes y cola. |
| `dither_pixel_size` | 1 | Pixel de la trama Bayer. 0 = el de cada material (3). |

### El recto del X + Salto acompana TODA la subida

El X + Salto es un golpe que eleva: el Mover del Player sale a `pitch` 70° y recorre 5 m. La card no
viaja con el Player (`follow_player = false`), asi que para leerse como la estela de la subida tiene
que **cubrir el trayecto entero** desde donde arranca: inclinada como el Mover y del largo de la
subida.

| Paso | `rotation_degrees` | `offset` | `scale` | Lee como |
|---|---|---|---|---|
| Subida | (70, 0, -90) | (0, 1, -3.6) | 1.5 (~6.7 m de largo) | Inclinada como la subida, filo al frente y centrada a la altura del pecho como las otras cards; la punta de abajo queda tapada por el piso (el shader hace depth test). Toda delante del Player: Base desde ~0.2 m, filo ~1 m, viento ~2 m (como el basico). |
| Bajada (remate, clip al reves) | (-90, 90, 0) + `mirror` | (0, 1.3, -0.9) | 0.55 | Corte vertical corto hacia abajo. `mirror` anula el espejado automatico del clip al reves, que si no daria vuelta el filo hacia atras. |

Si se cambia el `pitch` o la `distance` del Mover de `sword_x_jump.tres`, la card de la subida se
re-tunea a mano: no lee el Mover.

> [!important] Mas grande = `scale`, mas adelante = `offset.z`; nunca escalar por eje
> La primera version (escala 1.1, centro a 0.85 m) metia la Base 1.6 m DETRAS del Player: leia como
> que salia del cuerpo. Se corrigio solo con escala uniforme y corriendo el centro hacia el frente:
> estirar un eje deforma la franja y se ve raro (Tutupa, 2026-10-09).
>
> La altura se lee contra el Player, no contra el piso: apoyada en el suelo (centro a 3.8 m) casi
> toda la franja quedaba por encima de el. Va centrada en el pecho (`offset.y` 1), como las demas.

> [!warning] La ventana vertical no conocia la card del paso
> Los dos pasos del X + Salto usan el hitbox vertical del launcher, y esa ventana
> (`WeaponBase.run_vertical_window_from_profile`) no pasa por `begin_sequence_step_damage_window`,
> que es donde se anotaba `AttackStep.slash`. Resultado: salia la card de la tabla para
> `Sword_Launcher` (el arco vertical) en vez del recto. Ahora el runner le pasa `step.slash` a la
> ventana vertical. *(2026-10-09)*

## Sale en `emit_trail`, que es donde pasan todos los swings

La card se resuelve en `WeaponBase._begin_swing_slash()`, colgado de `emit_trail()`. Es la misma
leccion que la estela (ver [[Trail#El arco es del GESTO, no del hitbox]]): colgada de la ventana de
la hoja, el launcher (hitbox vertical) y el dash del X cargado (hitbox propio) salian sin card.

- El clip sale de la señal `visual_clip_started` (el ultimo que arranco) y se **consume** en el
  swing: una ventana sin clip nuevo no hereda la card del golpe anterior.
- La estela se sigue muestreando **invisible**: de ella salen el punto de contacto y la orientacion
  del impacto.
- La card barre lo que el clip tiene abierta la hoja (`open_seconds`).

## Queda clavada en el aire

`SlashPlacement.follow_player = false` por default: la card se planta en el mundo donde arranco el
swing y no viaja con el Player. Tutupa lo pidio asi — siguiendolo leia como pegada al cuerpo.

## Tuning

| Donde | Knob | Que decide |
|---|---|---|
| `SlashPlacement` | `offset`, `rotation_degrees`, `mirror` | Donde y hacia donde barre. Sin girar esta acostada y barre derecha → izquierda por el frente. |
| `SlashPlacement` | `scale` (1.9) | Del porte del hitbox de la hoja y un poco por fuera: ~1.05 m adentro, ~3.1 m afuera. |
| `SlashPlacement` | `sweep_scale`, `follow_player` | Largo del barrido respecto de la ventana; si viaja con el Player. |
| `sword_tuning.tres` | `heavy_slash_tint`, `heavy_slash_opacity` (0.18) | La card de cada golpe de **Y**: tinte propio y el doble de opacidad que la de X (0.09, la de su escena). Lo aplica `Sword._style_slash` (hook de `WeaponBase`) al salir la card. *(2026-10-28, E2: falta verlo jugando; el color es provisorio)* |
| `vfx_slash_basico.tscn` | `erode_start` (0.4), `erode_time` (0.12 s), `erode_end` | Cuando arranca a comerse y cuanto tarda. Tutupa la pidio rapida, dos veces. |
| Capas `.tres` | `length_`, `taper`, `edge`, `noise_*`, `color`, `strength` | La forma de cada capa, valores tomados de Blender. |

## El impacto se cruza con la card

Con una card viva el impacto de la Espada (`VfxHitLinea`) no sigue la tangente del swing: encara la
**normal** del plano de la card, asi corte e impacto dibujan una cruz. Ver [[VFX#El impacto vive en el ENEMIGO, y la hoja solo lo apunta]].

## Verificacion

E3: implementado y con el feel del combo terrestre aprobado por Tutupa jugando (2026-10-08). El
launcher y el dash cargado se sumaron al final y falta que los pruebe. El circulo y el recto
(2026-10-09) tambien falta probarlos jugando; `tests/test_slash_by_clip.gd` vigila que sus pasos
conserven la card y que cada glb ligue sus cuatro capas.

## Pendiente

- Combo aereo: Tutupa va a describir sus swings; hoy hereda las cards por animacion.
- Probar jugando que la hoja siga a la card en todos los gestos, y las tres cards nuevas
  (`Sword_Regular_B`, `Sword_Heavy_Combo`, `Sword_Lunge`).
- El [[Mazo]] es legacy (2026-10-28): no se migra. Sin `Trail` nunca dibuja card y su hoja sigue
  dependiendo del clip, que ya no se reproduce.
- Limpieza: borrar `AttackClipPlayer`, el hit-slow, `maintain_animation` y los nombres de clip de los
  `.tres` (hoy solo eligen la card).
- Tinte por golpe pagado (el rojo de `meter_tint` de la estela) todavia no llega a la card.
- Probar jugando el circulo (Adelante + X) y el recto (X + Salto). La card de la subida esta
  calculada contra el Mover, no vista en juego; la de la bajada es un primer disparo.

## Relacionado

- [[VFX]]
- [[Trail]]
- [[Espada]]
- [[Animacion Espada]]
- [[Blender Pipeline]]

---
title: Meter Boost
tags:
  - egoist
  - gameplay
  - sistema
  - combate
status: active
system_status: E3
hito: H1
---

# Meter Boost

Segundo medidor del combate, de **0 a 100**, que premia la **variedad**. No se gasta ni se
gatilla: es un estado que subís peleando variado y que, al tope, **duplica todo el meter que
generes**. Es la contracara del [[Meter]] — el meter es el recurso que gastás, el boost es la
tasa a la que lo ganás. *(2026-08-11)*

> [!important] La pregunta que responde
> "¿Por qué usaría el resto del kit si machacando un botón ya mato?" El boost hace que la
> variedad **pague**, sin castigar al que repite: repetir sigue funcionando, solo que no
> acelera. El techo de generación de meter se abre encadenando cosas distintas.

## La regla madre: variedad, no cantidad

Lo que sube el boost **no es pegar**, es pegar **algo distinto de lo último que pegaste**.

- Repetir el mismo ataque (3 veces seguidas, o en un lapso corto) sube **muy poco**.
- Encadenar gestos distintos, cambiar de arma, meter el [[Brazo]], usar RT o cargados sube
  **mucho** más.
- Los **sweet spots** ([[Sweet Spots]]) suben **más que todo lo demás**: son el gesto de mayor
  destreza y el que más debe pagar.

## Identidad de una acción

Para saber si algo es "distinto" hace falta un nombre por gesto. **Ya existe**: cada ataque
declara un `kind` (`charged_x`, `tap_forward_y`, `air`, `tap_back_x`...) que el runner le pasa a
`AttackGlue.note_attack_started(kind, with_meter)`, y esa función **ya trata "mismo kind pero con
RT" como un ataque distinto**. Es exactamente el criterio que necesita el boost; hoy solo se usa
para debilitar el push repetido.

La identidad tiene **cuatro partes**, y cada una tapa un agujero distinto:

| Parte | Por qué está |
|---|---|
| **Arma** | `charged_x` existe en Espada **y** en Mazo: sin el prefijo se pisarían y cambiar de arma no contaría como variedad |
| **Kind** | El gesto en sí (`charged_x`, `tap_forward_y`, `air`...) |
| **Variante** | Qué golpe de la cadena es + si salió por la rama **espera** |
| **Tier** | Separa el RT de un tap del tap pelado — el mismo criterio de `note_attack_started` |

Ejemplo: `sword:air:2w:0` = segundo golpe del combo aéreo de Espada, por la rama espera, normal.

> [!bug] Los tres golpes de un combo eran el mismo gesto
> `wait_branch` es una variable **local** de `run_combo_chain` y `_combo_kind` se fija una sola vez,
> así que `X espera X X` y `X X X` compartían identidad — y peor: los tres pasos de cualquier combo
> también, porque el `kind` no distingue el paso. Completar un combo se castigaba **como si fuera
> machacar**.
>
> Lo arregla la **variante** (`AttackSequenceRunner.current_variant`): número de golpe en la cadena
> más una marca de rama espera. Ahora completar un combo construye boost y machacar el primer golpe
> no, que es la lectura que la mecánica siempre quiso tener. *(2026-08-11)*

## Frescura: cómo se decide cuánto suma

Cada identidad recuerda **cuándo la usaste por última vez**. La ganancia de un gesto es su
ganancia base escalada por su **frescura**:

```text
ganancia = ganancia_base × frescura(identidad)
```

| Frescura | Cuándo | Efecto |
|---|---|---|
| Piso (ej. `0.15`) | Recién la usaste | Casi no suma |
| Sube gradual | Van pasando los segundos | Vuelve a valer |
| `1.0` | Hace `boost_variety_recovery` segundos que no la tocás | Vale entero |

Repetir el mismo ataque tres veces hace que el 2º y el 3º caigan al piso. Encadenar cosas
distintas hace que cada una entre en `1.0`. Se recupera **sola** con el tiempo: no hay listas ni
ventanas de combo que administrar, y el ritmo entero se tunea con **un solo número**
(`boost_variety_recovery`) más el piso (`boost_repeat_floor`).

La frescura no solo escala la ganancia: también decide si el golpe **posterga el decaimiento**
(ver *El medidor siempre quiere caer*). Un gesto gastado pierde las dos cosas a la vez, y esa
doble pérdida es lo que hace que machacar sea claramente peor que variar.

> [!note] Por qué frescura y no una lista de "últimas N acciones"
> Una lista ("si está entre las últimas 3, vale 20%") es un escalón duro: la 4ª acción vale
> entero de golpe. La frescura es continua y se lee mejor jugando — un ataque "se recarga",
> no "sale de una cola".

## Tiers de ganancia

Un knob por tipo de acción, en `PlayerTuning` (grupo Meter Boost). RT y cargados valen **lo
mismo** entre sí; el sweet spot vale más.

| Acción | Knob | Relación |
|---|---|---|
| Golpe normal | `boost_gain_normal` | Base |
| Ataque cargado | `boost_gain_charged` | Igual que RT |
| Variante RT | `boost_gain_rt` | Igual que cargado |
| Sweet spot | `boost_gain_sweet_spot` | **El más alto** |
| Golpe del Brazo | `boost_gain_arm` | Ver [[Brazo]] |
| **Parry** | `boost_gain_parry` | Igual que RT/cargado |
| **Deflect** | `boost_gain_deflect` | Igual que RT/cargado |

### Parry y deflect

Contragolpear a un enemigo en su ventana (**parry**) y devolverle un proyectil (**deflect**)
alimentan el boost en el **mismo escalón que un RT o un cargado**. Son lecturas de la pelea, no
botones: el kit premia leer igual que premia variar. *(2026-08-11)*

Los dos llegan por la **misma señal** (`Hitbox.parried`), porque comparten el gancho `try_parry`
del objetivo. Se separan por lo que hay del otro lado: si el `owner_node` del hurtbox es un
`Projectile` es un deflect; cualquier otra cosa es un enemigo contragolpeado en su ventana.

> [!note] El nombre `try_parry` engaña
> Vive en el **objetivo** y significa "¿se puede parriar a esto ahora mismo?", no "yo parrio". Un
> `Hitbox.parried` que sale del arma del Player es un **acierto del Player**, no un fallo. Como
> `MeleeAttack` (enemigos) no extiende `WeaponBase`, engancharlo ahí lo deja player-only sin
> filtros extra. Detalle del mecanismo en [[Stun]] > Parry.

> [!note] Cargado y RT comparten valor, no knob
> Arrancan iguales pero con **knobs separados**, para poder despegarlos tuneando sin tocar
> código. Es la misma decisión que se tomó con las ganancias de meter por arma (ver [[Meter]]).

## Cuándo suma

Dos reglas que evitan que el boost se farmee:

- **Al conectar, no al apretar.** Mismo gancho donde vive el contador de combo
  (`WeaponBase._on_hit`, la señal `landed` del hitbox). Golpear al aire no paga.
- **Una vez por gesto, no por impacto.** Un ataque multi-hit no infla el boost por tener más
  hitboxes. Ya hay precedente para esto: `_push_repeat_scored_routine_id` en `AttackGlue` cuenta
  una vez por rutina.

## Al 100: +150% de meter

Con el boost lleno, **cualquier acción que genere meter rinde un 150% más**
(`boost_full_multiplier` = `2.5`, o sea ×2.5 sobre lo normal). *(2026-08-11: subido desde ×2 —
llegar a 100 se volvió mucho más caro, así que la recompensa acompaña.)*

- El multiplicador se aplica en `PlayerMeter._add()`, el cuello de botella único de todas las
  ganancias, y **solo con delta positivo**: los gastos (dash, cargados, drenaje del sprint) no
  se tocan.
- El boost **no se consume al llegar a 100**: se queda ahí mientras sigas alimentándolo. El bonus
  dura lo que dure el medidor arriba, no una ventana fija.

## Qué lo baja

| Causa | Efecto |
|---|---|
| Recibir daño | Escalón de castigo, **no reset** (ver abajo) |
| Pelear repetitivo | Decae: un golpe repetido no posterga la caída (ver abajo) |
| Dejar de pelear | Decae tras `boost_idle_grace` (1 s) sin un golpe fresco |

### El medidor siempre quiere caer

El boost no es un depósito: es una **presión constante**. Tras 1 segundo sin un golpe fresco
arranca el decaimiento y no para hasta que vuelvas a variar. Sostener 100 cuesta variedad
continua. *(2026-08-11)*

Dos cosas modulan la velocidad de la caída:

**Qué estás haciendo** — el corazón de la mecánica:

| Situación | Ritmo |
|---|---|
| Dejaste de pelear | `boost_decay_per_second` (3 pts/s) |
| Estás **machacando** (conectando gestos gastados) | ×`boost_repeat_decay_scale` (2.5) = **7.5 pts/s** |

**Qué tan alto estás** — lo alto es resbaladizo (`boost_decay_top_scale` = 1.5): en 100 cae un 50%
más rápido que en 0, interpolado por el camino. Sostener el tope cuesta más que sostener un tramo
medio, así el premio no se queda pegado solo; pero construir desde abajo sigue siendo cómodo, que
es la parte que no se quería castigar. *(2026-08-11)*

| Estado | Dejaste de pelear | Machacando |
|---|---|---|
| En 100 | 4.5 pts/s | 11.3 pts/s |
| En 50 | 3.8 pts/s | 9.4 pts/s |
| En 0 | 3 pts/s | 7.5 pts/s |

Como el ritmo cambia con la altura, la caída es exponencial y no lineal: **100 → 0 machacando
toma ~11 s**, y ~27 s si simplemente dejás de pelear. *(2026-08-11: bajado desde 5 / ×3, que
vaciaba el medidor demasiado rápido.)*

> [!important] Machacar es peor que no hacer nada
> Insistir con un gesto gastado no es solo "no rendir": **cuesta**, y cuesta el triple que
> quedarse quieto. Si repetir cayera al mismo ritmo que estar parado, el jugador no tendría
> ningún motivo para soltar el botón y buscar otra cosa — la mecánica solo funciona si la
> insistencia es activamente peor que la pausa. *(2026-08-11)*

> [!bug] Un golpe repetido no compra tregua
> Al principio **cualquier** golpe reiniciaba la gracia del decaimiento. Como un swing dura menos
> de un segundo, machacar el mismo botón reiniciaba la gracia sin parar y el medidor **se
> congelaba** en vez de caer — exactamente lo que la mecánica quería castigar.
>
> Ahora solo posterga la caída un golpe con frescura ≥ `boost_decay_pause_freshness` (0.4). Por
> debajo de eso el golpe suma su miseria pero **no** compra tregua, así que repetir deja caer el
> medidor igual de rápido que no pegar. Es la pieza que hace que "repetir no sirve" sea verdad y
> no solo un gain más chico.

### Castigo escalonado por daño

Comer **un** golpe no te vacía el medidor: te saca un escalón. Comerlos **seguidos** sale cada vez
más caro. *(2026-08-11)*

| Golpe | Castigo |
|---|---|
| 1º | −20% del techo |
| 2º dentro de `boost_damage_chain_window` (2 s) | −40% |
| 3º seguido | −60%, y así |

La escalera se reinicia por **dos vías**:

- **Dejar pasar la ventana** sin comer nada: el siguiente golpe vuelve a costar 20%.
- **Tocar 0**: llegar al fondo ya es el castigo máximo. Seguir escalando sobre un medidor vacío no
  castiga nada, así que la cuenta arranca de cero y el próximo golpe vuelve a ser el de 20%.

> [!note] Por qué escalonado y no reset
> Un reset a 0 hace que un solo golpe borre un minuto de juego limpio — el castigo no guarda
> proporción con el error. El escalón cobra barato el primer error y caro el descontrol: te podés
> comer un golpe y seguir, pero comerte tres seguidos te deja sin nada. *(Reemplaza el reset a 0
> del diseño original.)*

Los knobs son `boost_damage_penalty_step` (0.2 = 20% del techo por escalón) y
`boost_damage_chain_window` (2 s). El decaimiento por inactividad es aparte y evita que el bonus
sobreviva a una caminata entre encuentros.

## HUD

El número de arriba a la derecha **deja de ser el contador de combo** y pasa a mostrar el boost
de 0 a 100. El `ComboTracker` sigue vivo — las armas leen `hit_count` para su potencia — pero ya
no se dibuja.

## Dónde vive

| Pieza | Módulo |
|---|---|
| Medidor, frescura, decaimiento y castigo | `PlayerMeterBoost` (nodo hijo `MeterBoost` del Player, patrón `setup(body)`) |
| Identidad del gesto | `AttackGlue.current_kind()` + `current_window_id()` |
| Enganche al conectar | `WeaponBase._register_meter_boost` (desde `_on_hit`), `PlayerArm._on_hit` |
| Enganche de parry/deflect | `WeaponBase._on_parried` (señal `Hitbox.parried`) |
| Aplicación del multiplicador | `PlayerMeter._add()`, solo con delta positivo |
| Castigo por daño | `PlayerHealth._on_damaged` → `PlayerMeterBoost.on_damaged()` |
| Knobs | `PlayerTuning`, grupo Meter Boost |
| Vista | `HUD` (`MeterBoostLabel`) |

> [!warning] No es autoload
> Es estado **del jugador**, no global: va como componente hijo del Player, igual que
> `PlayerMeter` o `PlayerDash`. Ver [[Metodologia V2]] — los autoloads son última opción.

## Verificación

Estado **E3**: **feel aprobado por Tutupa** tras iterar jugando el 2026-08-11. La curva quedó
cerrada en esa sesión — se ajustaron ganancias, ritmos de decaimiento, escalado por altura y el
multiplicador del tope hasta que llegar a 100 costó lo que tenía que costar.

Lo que queda es **juice y edge cases**, no la mecánica:

- **Sin feedback visual en el tope.** El número no cambia de color, no late, no avisa nada al
  cruzar 100. Hoy el jugador solo se entera de que tiene el bonus si mira el meter subir más
  rápido. Es el hueco más grande que queda.
- **Parry y deflect se sumaron al final** y no se probaron jugando: el escalón (igual que RT) es
  una decisión de diseño, no un número validado.
- **Parry y golpe normal comparten la dedup por ventana.** Un swing que parria a un enemigo y
  conecta con otro en la misma ventana suma **una sola vez** (gana el que llegue primero). Se dejó
  así para no premiar dos veces el mismo gesto; si al jugarlo el parry se siente robado, es cambio
  chico.

> [!warning] El tuning de test tapa el bonus
> `player_tuning.tres` arranca con `meter_start_bars = 10.0` y el meter lleno (ver [[Meter]]). Con
> el meter contra el techo el ×2.5 no se puede ver: para evaluar el premio del tope hay que bajar
> el meter inicial primero.

## Relacionado

- [[Combate]]
- [[Meter]]
- [[Sweet Spots]]
- [[Taps Direccionales]]
- [[Brazo]]
- [[Armas]]

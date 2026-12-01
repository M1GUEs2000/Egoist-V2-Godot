# Biblia de Combate — Devil May Cry 3 In-Depth Combat Guide (+ Data Book)

Referencia técnica profunda basada en las 5h 22m de *Devil May Cry 3 In-Depth Combat Guide* (ExtremeGameplays) cruzada con el **DMC3SE Raising the Devil Data Book** (`pastebin.com/a7Ca1F0c`). Preparada como documento de diseño de combate para **Egoist V2**.

---

## 1. Arquitectura del Combate, DMD, Poise/Stun y Attack Levels

### 1.1 Los 4 Pilares de los Encuentros (`00:07:23 – 00:13:45`)
DMC3 no gira en torno a una sola mecánica dominante (como los agarres en *God of War* o *Blade Mode* en *Metal Gear Rising*), sino a un **ecosistema entrelazado** que obliga a resolver 1–2 de estas demandas en paralelo en todo momento:
1. **Ventanas de DPS según física del blanco**: Evaluar qué enemigo es y qué rutina de DPS aplica (*Moving*, *Cornered* o *Steady*) antes de que otro enemigo intervenga.
2. **Crowd Control dual (`01:00:27`)**:
   - **CC por Agrupación (*Training*)**: Juntar enemigos y golpearlos a la vez (*Million Stab*, *Nevan*, *Kalina Ann*, *DTE*).
   - **CC por Aislamiento + Desgaste (*Isolate & Drain*)**: Separar enemigos (esquina, *Skateboard*, geometría), bajarles el HP a estado crítico **sin matarlos**, y rematarlos juntos para evitar activar DT enemigo.
3. **Priorización y Aislamiento**: Eliminar primero amenazas estructurales (*Greed* spawner, *Enigma* zoner, *Bishop* healer) antes de que entren en DT.
4. **Juego semi-reactivo + Control de Cámara**:
   - **Regla Off-Screen (`00:53:45`)**: Casi ningún enemigo **inicia** un ataque fuera de cámara, pero sacar de cámara a un enemigo **NO cancela** un ataque ya iniciado.
   - **Wall Splat (`00:52:46`)**: Estampar un enemigo contra un muro anula su retroceso y lo fija en el lugar para *Corner DPS* y *Jump Cancelling*.

### 1.2 Escalado de Dificultad, DT Enemigo y Sistema de Stun/Poise (Data Book + `00:16:37`)

| Dificultad | HP Enemigos | Daño Enemigos | Armor (Poise) base | Cambio en DT enemigo |
|---|---:|---:|---:|---|
| Easy | 0.5x | 0.5x | 1 | — |
| Normal | 1.0x | 1.0x | 1 | — |
| Hard | 2.0x | 1.25x | 1 | — |
| **Dante Must Die (DMD)** | **3.0x** | **4.0x** | **1 → 5** | **Armor = 5x** (hiperarmadura por umbral) y **daño recibido -1/3** (~0.66x). |

- **Dos disparadores del DT enemigo en DMD**:
  1. **Por tiempo**: Al pasar cierto tiempo en la sala, los enemigos presentes activan DT solos.
  2. **Por bajas**: Al matar **2 enemigos** de una oleada, **todos los restantes de ese grupo activan DT** de inmediato (los que spawnean después entran sin DT).
- **Cómo opera el Stun / Poise en DT (`00:18:12 – 00:22:10`)**:
  - **Sin DT (`Armor = 1`)**: Casi cualquier ataque aplica sus propiedades (*flinch*, *knockback*, *launch*) al instante.
  - **Con DT (`Armor = 5`)**: El enemigo absorbe golpes ligeros y empujones (ej. *Stinger* no empuja) hasta acumular suficiente daño/impacto para cruzar su **umbral de stun (*DT guard break*)**. Una vez quebrado, vuelve a aceptar *flinch*, *launch*, *knockback* y *Skateboarding*.
  - **Cambio de clase física en DT**: Enemigos ligeros/desplazables (como *Sloth* o *Seven Hells*) se comportan temporalmente como **Steady Type** (~2 golpes aéreos sin retroceder antes de romperse), lo que los vuelve vulnerables a **Jump Cancel DPS**.
  - **Rompe-poise base**: *Helm Breaker* (60–200 según altura + 70 shockwave) quiebra el umbral de DT con rapidez y frena incluso a *Enigmas* en DT.

### 1.3 Clasificación de Ataques Enemigos: Attack Levels Lv1–Lv5 (Data Book)
DMC3 clasifica cada ataque enemigo en 5 niveles formales que gobiernan defensa, interrupción y parry:

| Attack Level | Regla mecánica | Qué exige al jugador |
|---|---|---|
| **Lv1** | Bloqueable con guardia normal; varios permiten *clash/parry* de arma | Bloqueo estándar, salto/strafe o weapon parry |
| **Lv2** | Ataque interrumpible / frenable con golpe del jugador | Presión ofensiva o interrupción directa |
| **Lv3** | Reflejable / *Clashable* (choque de armas o devolución) | Weapon parry con timing (ej. *Hell Vanguard*, proyectiles reflejables) |
| **Lv4** | **Rompe guardia normal** (no bloqueable pasivamente) | *Just Guard* (Royal Guard perfecto), salto con i-frames o strafe |
| **Lv5** | **Imparable** (hiperarmadura / no interrumpible) | Evasión pura (i-frames, posición, *Just Guard*) — nunca intentar tradear |

### 1.4 Kit Base, i-frames, Style Meter y Defensa Avanzada (`00:24:55 – 02:02:50`)
- **Salto (`X`) = mejor defensa del juego**: Altura variable según presión; **startup con i-frames** (**salto hacia atrás tiene MÁS i-frames**). **Doble salto (`Air Hike`) y Wall Jump NO tienen i-frames.**
- **Enemy Step**: Cuenta como salto base (**tiene i-frames**), resetea doble salto, resetea air dash/trick y cancela animaciones. Hitbox ubicada sobre la cabeza del enemigo.
- **Encadenamiento de i-frames (*i-frame chaining*)**:
  - `Salto → Air Dash (Trickster)` o `Salto → Wall Hike` (horizontal/vertical con i-frames).
  - **`Salto / Side Roll → Royal Guard`**: Si acertás, ganás **Just Guard** (0 daño, empuja, llena barra) o **Just Release** (`270` sin carga hasta **`2249`** con 3 orbes; Release normal = `260`–`1574`). Si fallás el timing, los i-frames del salto/roll te salvan igual.
- **Style Meter con efecto mecánico real**:
  - Sube por **variedad** y/o **alto daño simultáneo** (grupos).
  - En **S / SS / SSS**, los *Crazy Combos* ejecutan **más golpes dinámicamente** (incluso escalan *durante* la animación si el rango sube). En **SSS**, **todo Dante se mueve más rápido** (correr, atacar, saltar, rodar, taunt).
- **Devil Trigger (DT) y DTE**:
  - DT pasivo cambia al vuelo según arma melee equipada (ver tabla por arma).
  - **DTE**: Carga burbujas por encima de las 3 base (Lv2 = `200`, Lv3 = `600`, Lv4 = `800`, Lv5 = `1000`, Lv6 = `1200`, **Lv7 = `1500`** + `500` Style). No cancelable salvo pausando; uso avanzado = finisher tras golpe fuerte o remate de grupos ya drenados.
- **Defensa oculta en herramientas ofensivas**: *Strafing* (baitear sin gastar i-frames), *E&I Air Shooting* (retrasar caída / ganar elevación en 3–5 tiros), *Beowulf Killer Bee* hacia afuera (retirada táctica), y **Weapon Parrying** (colisionar hitboxes en ataques Lv1/Lv3).

---

## 2. Análisis Profundo de Armas y Roles (Melee + Fuego)

### 2.1 Taxonomía de los 3 Tipos de DPS (`04:08:51 – 04:16:40`)
El criterio central para evaluar cualquier arma en DMC3 no es el daño de un golpe aislado, sino **DPS efectivo + cancelabilidad (seguridad)** según la física del blanco:

1. **Moving Target (sufre knockback / se desplaza)**:
   - *Problema*: Los ataques aéreos de JC lo mandan lejos y cortan el bucle.
   - *Solución óptima*: **Weapon Cycling melee** (`Rebellion ↔ Agni & Rudra` con `R2 + Δ` simultáneos) que persigue aplicando daño/fuego continuo, o **Million Stab** (los atrapa en haz sostenido).
2. **Cornered Target (arrinconado contra pared — *Wall Splat*)**:
   - *Problema*: La pared frena el knockback, pero ataques lentos de alto compromiso (ej. *Real Impact / Divine Dragon*) te dejan expuesto por la espalda en DMD.
   - *Solución óptima*: **Agni & Rudra `Δ, ○, Δ, ○…`** (máximo DPS seguro en esquina, **cancelable con salto en cualquier frame**) o **Shotgun ↔ E&I Quick-Swap** (mantiene *wall-splat* constante).
3. **Steady Target (sin knockback: pesados, jefes o enemigos en DT)**:
   - *Solución óptima*: **Jump Cancelling aéreo ("The Big Three")**:
     1. **Beowulf Hammer JC** (`270`/hit — máximo DPS, ergonomía top).
     2. **Agni & Rudra Aerial Cross JC** (`200`/hit — muy alto DPS, más exigente en altura).
     3. **Shotgun JC** (más fácil y permisivo; el cono conecta incluso algo alto).

> **Loadout óptimo universal (`04:09:48`)**: `Rebellion + Agni & Rudra` (o `Beowulf` en vez de Rebellion para maximizar Steady DPS) + `Ebony & Ivory + Shotgun`.

---

### 2.2 Fichas Detalladas — Armas Melee (Devil Arms)

#### 1. REBELLION — *All-Rounder / Crowd Control / Utilidad* (`02:03:51 – 02:28:13`)
- **Tier / Elemento**: Esencial (*bread & butter*) | Neutral (sin elemento).
- **Compromiso**: **Bajo** — golpes simples con ventanas de cancelación muy generosas.
- **DT Form**: Ataque `1.10x` | Daño recibido `0.33x` | Velocidad `1.10x` | Regen HP `1.60` | Rasgo: **Air Glide** (`R1 + X` en aire).
- **Sinergias**: Pareja #1 del juego con **Agni & Rudra** (cycling, encadenado de launchers, buffering de *Drive*) o con **Beowulf**.

| Movimiento | Comando | Daño (Data Book) | Style Pts | Rol táctico y propiedades clave (Video) |
|---|---|---|---|---|
| **Combo A** | `Δ > Δ > Δ` | `100, 80, 130` | `150, 150, 200` | Rápido, cancelable, ideal para 1v1 y Weapon Cycling. |
| **Combo B** | `Δ >> Δ > Δ` | `100, (60+50+80), 130` | `150, 100×3, 200` | **Modelo de árbol de decisión**: 2.º hit (giro ciclónico) atrapa alrededor; 3.º sin mash = **knockback en área** (~mismo daño que finisher); 3.º con mash = *Million Stab*. **Casi todo cancelable con salto/roll**. |
| **Million Stab** | Combo B / Stinger / DM + mash | `(10 × hit) + 150` | `(30 × hit) + 300` | **CC tipo "haz constante"**: atrapa enemigos que entran al rango. Escala hits con Style Rank (S/SS/SSS). En 1v1 su DPS es menor que cadenas rápidas; brilla en grupos. Cancelable con salto en cualquier momento. |
| **Helm Breaker** | Aire `Δ` | `60–200 + 70` (onda) | `150–250 + 80` | **Escala por altura** (4 hits bajo vs ~2.5 alto). Rompe poise/DT, **destruye proyectiles de Enigma y los stunea incluso en DT**. Su pausa al caer es ideal para **bufferear `Stinger → Million Stab` a quemarropa**. |
| **Stinger (Lv1/2)** | `R1 + Fwd + Δ` | `130` | `200` | Gap-closer veloz; knockback en base (no empuja en DT hasta romper poise); cancelable con Royal Guard. |
| **High Time** | `R1 + Back + Δ` | `80` | `200` | Launcher base limpio; mantener `Δ` para perseguir en el aire. |
| **Drive** | Mantener `Δ` | `70` (hoja) + `300` (onda) | `100 + 300` | Proyectil penetrante de rango completo hasta pared. Lento en crudo, excelente vía **charge buffering entre armas**. |
| **Prop Shredder** | `○` (SM) | `20 + (8 × hit)` | `70 + (25 × hit)` | Launcher multi-hit (más rápido con Style Rank); excelente para **parry** (ej. proyectiles). |
| **Aerial Rave** | Aire `○` (SM) | `60, 60, 60, 90` | `100×3, 200` | Daño decente; el 4.º golpe da suspensión (*hover*). |
| **Sword Pierce** | `R1 + Fwd + ○` (SM) | `100 + (30×hit) + 30` | `200 + (50×hit) + 50` | **Mejor Round Trip de la saga**: clava/atonta al blanco (ej. Enigma) permitiendo disparar Spiral o bufferear Drive mientras regresa. |
| **Dance Macabre / Crazy Dance** | `R1 + Back + ○` (+ mash) (SM) | `50×3+25+50×2+(10×hit)+100` / `(40×hit)+150` | Alto Style | Gran generador de Style Meter; *Crazy Dance* fuerza al enemigo a cancelar su acción tras varias rotaciones. |

---

#### 2. AGNI & RUDRA — *Mejor Arma del Juego (3 Tipos de DPS + Burst + Fuego)* (`02:33:37 – 02:54:03`)
- **Tier / Elemento**: **#1 del juego** | **Fuego/Viento** (2.º mejor elemento: causa *falter* continuo a *Arachne* y daña *Blood-goyles* pequeños).
- **Compromiso**: **Alto ("unwieldy")** — casi cada input dispara 2+ golpes con animaciones largas; exige cancelar con salto mucho antes que Rebellion o te castigan en DMD.
- **DT Form**: Ataque `1.10x` | Daño recibido `0.25x` | Velocidad `1.05x` | Regen HP `2.00`.
- **Sinergias**: **Rebellion** (cycling `R2+Δ` para Moving Targets, encadenado de launchers, buffering de Drive).

| Movimiento | Comando | Daño (Data Book) | Style Pts | Rol táctico y propiedades clave (Video) |
|---|---|---|---|---|
| **Combo 1** | `Δ×5` | `60+60, 80, 80, 110, 90+150` | `100×2… 150+200` | Multi-hit por input; último golpe con knockback. Difícil de controlar si no cancelás temprano. |
| **Combo 2 / 3 (Million Slash)** | `Δ >> Δ >> Δ` (+ mash) | `60+60, 80+50, (10×hit)+150` | Hasta `(50×hit)+300` | Doble pausa → **Million Slash**: excelente CC 360° que escala hits con Style Rank. |
| **Aerial Cross** | Aire `Δ` | `200` | `200` | **Top 2 Jump Cancel DPS** ("Big Three"). Empuja a ligeros, pero **derrite Steady Targets y enemigos en DT**. Knockback escala con Style. |
| **Jet-Stream (Lv1–3)** | `R1 + Fwd + Δ` (hold) | `120` / `240` / `240+150` | Hasta `400+200` | Ráfaga continua que barre gran área, pero **no permite saltar inmediato al impactar** (alto compromiso). |
| **Whirl Wind** | `R1 + Back + Δ` | `40×2 + 80 + 60` | `50×2 + 200 + 100` | Doble barrido ascendente; mantener `Δ` para subir con el blanco. |
| **Crossed Swords** | `○` (SM) | `200` | `200` | Gran alcance horizontal; junto a `Δ` forma el **Corner Loop (`Δ, ○, Δ, ○…`)**, el mejor DPS seguro en esquina del juego. |
| **Sky Dance** | Aire `○` (SM) | `50×2 + 50×2 + 70 + 120` | `90×5 + 200` | **Tiempo de suspensión aérea muy largo** (*hover*). |
| **Crawler** | `R1 + Fwd + ○` (SM) | `(100+60) × 2–3` | `(150+80) × 2–3` | Onda terrestre de alcance indefinido que atraviesa enemigos en línea. |
| **Twister → Tempest → Ultimate Tempest** | `R1 + Back + ○` (+ mash `○`, luego **mash `Δ`**) (SM) | `80` → `350` → **Máx. burst del juego** | `90` → `350+` | **Técnica oculta**: tras entrar en giro de *Tempest*, cambiar a mashar **`Δ`** extiende el tornado más allá de la explosión. **Mayor daño único de DMC3**; combinado con DTE borra grupos. |

---

#### 3. NEVAN — *Control de Zona / AoE / Stalling Aéreo / Autosuficiente* (`02:54:04 – 03:06:32`)
- **Tier / Elemento**: **~2.ª mejor arma** | **Trueno** (muy subutilizado: solo aplica a *Blood-goyles* petrificados, chicos y grandes).
- **Compromiso**: Medio-bajo — muchos ataques son cancelables con salto y los murciélagos protegen pasivamente alrededor. **No necesita Swordmaster** (brilla con Trickster o Quicksilver).
- **DT Form**: Ataque `1.05x` | Daño recibido `0.33x` | Velocidad `1.10x` | **Regen HP `3.70`** (mejor cura del juego) | *Air Raid* (`Thunder Bolt 60`, `Vortex 60` invulnerable) es **muy débil en daño** comparado con DMC1.

| Movimiento | Comando | Daño (Data Book) | Style Pts | Rol táctico y propiedades clave (Video) |
|---|---|---|---|---|
| **Tune Up / Combo 1–3** | `Δ` / `Izq+Δ` / `Der+Δ` (hold) | `80` / `(50×hit)+100` / `200` | `150` / `200` | **Única arma con inputs izq/der relativos a Dante.** Murciélagos orbitando son **hitbox defensiva pasiva** (cortan ataques enemigos y **destruyen flechas de Enigma**), además **cuentan como proyectiles** (petrifican *Blood-goyles*, detonan *Wrath*). En `Der+Δ`, timing rítmico > mash (más área y daño). |
| **Jam Session** | `Izq + Δ` mash | `(12×hit) + 100` | `(50×hit) + 350` | AoE masivo que dispara el Style Meter; **cancelable con salto en medio del solo**; **mejor movimiento del juego para destruir las Summoned Swords de Vergil**. |
| **Air Play (Stalling aéreo)** | Aire `Δ` (+ alternar `□`) | `100` | `200` | **Stalling aéreo casi infinito**: ir de `□` a `Δ` instantáneo, pero **esperar el fin de `Δ` antes de pulsar `□`**. Permite flotar minutos sin DT. |
| **Reverb Shock (Lv1/2)** | `R1 + Fwd + Δ` | `100` | `200` | Avance con murciélagos; ideal para bufferear *Jam Session* y *Drive*. |
| **Bat Rift (Lv1/2)** | `R1 + Back + Δ` (hold) | `80+20` / `80+(50×hit)` | `200+100` | Launcher de área que deja al blanco retenido con murciélagos. |
| **Slash / Air Slash** | `○` / Aire `○` (SM) | `40+100` / `150+150` | `100+200` / `150+150` | Suelo muy lento (evitar); *Air Slash* tiene buen knockback (escala con Style). |
| **Feedback / Crazy Roll** | `R1 + Fwd + ○` (+ mash) (SM) | `(15×hit)+100` / `(30×hit)+150` | Hasta `(50×hit)+300` | Giro 360° cancelable; versión normal retiene al enemigo, mash aumenta daño/hits con Style. |

---

#### 4. BEOWULF — *Tier S Steady DPS / Elemento Luz / Single-Target* (`03:06:33 – 03:20:26`)
- **Tier / Elemento**: **Tier S** | **Luz** (**el elemento más útil del juego**: daño extra contra *Hell Vanguard*, *Damned Chessmen* y *Soul Eater*).
- **Compromiso**: **Alto (con trampa oculta)** — el **2.º golpe del combo básico tiene end-lag oculto** que impide saltar al instante; **muy mal Crowd Control** (hitboxes estrechas).
- **DT Form**: **Ataque `1.20x`** (máximo) | **Daño recibido `0.20x`** (máxima defensa/armor) | Velocidad `1.05x` | Regen HP `1.50`.
- **Nota de diseño (`03:07:04`)**: Aunque muchos golpes son cargables (`110~275`, `180~450`), en DMC3 **cargar ataques NO es el juego óptimo** en DMD (demasiado compromiso frente a *Hammer JC*).

| Movimiento | Comando | Daño (Data Book) | Style Pts | Rol táctico y propiedades clave (Video) |
|---|---|---|---|---|
| **The Hammer** | Aire `○` (SM) | **`270`** | `200` | **El ataque que hace a Beowulf Tier S.** Top #1 en **Jump Cancel DPS** (supera incluso a *A&R Aerial Cross JC*); comodísimo con *sliding* `X → ○`. Derrite *Vanguard* y *Chessmen* (doble sinergia: Steady + Luz). |
| **Killer Bee** | Aire `Δ` | `200` | `200` | Dive-kick con tracking; jump-cancelable al impactar y **herramienta defensiva de retirada táctica** saltando hacia afuera. |
| **Combo 1 / Combo 2 (Hyper Fist)** | `Δ×3` / `Δ>Δ>>Δ` (+ mash) | `110~275, 130~325, 150~375` / `(15×hit)+200` | Hasta `450` / `300+` | Combo 1 lanza; *Hyper Fist* gran daño 1v1 (**no cancelar antes del puño final**). Cuidado con el end-lag oculto del 2.º hit. |
| **Straight (Lv1/2)** | `R1 + Fwd + Δ` | `180~450` | `200~450` | Puñetazo veloz de buen alcance. |
| **Beast Uppercut → Rising / Diving Dragon** | `R1 + Back + Δ` (+ `Δ` / mash) | `120~300` → `200` → `~400–650` | `200~450` | Launcher; pulsar `Δ` al conectar asciende con el blanco para rematar con *Hammer*. |
| **Real Impact → Tornado** | `R1 + Back + ○` (+ mash) (SM) | `0 + 500 + 600` + `(100×hit)+100` | `900+` | Daño brutal e **invulnerabilidad completa si conecta**, pero arranque lentísimo: **trampa en DMD** si hay otros enemigos cerca. |
| **Zodiac / Volcano** | `○` / `Fwd + ○` (SM) | `150~375` / `200~500` | `200~450` | Pobre cobertura de área; muy situacionales. |

---

#### 5. CERBERUS — *Arma Temprana / Desplazada* (`02:28:14 – 02:33:36`)
- **Tier / Elemento**: **Más débil del juego** | **Hielo** (stunea *Abyss* y daña *Nevan* boss, pero el bono de 105% no compensa perder Rebellion/A&R/Beowulf). Desplazada desde Misión 5.
- **DT Form**: Ataque `1.05x` | Daño recibido `0.33x` | **Velocidad `1.20x`** (la más rápida) | Regen HP `2.00`.
- **Debilidades estructurales**: **Sin launcher base** (solo *Crystal* `70` en SM Nv2); *Ice Age* (`15×hit`, bloquea proyectiles) tiene un **recovery peligroso al terminar** que te deja vendido; JC aéreo mediocre (*Swing* `90`).
- **Únicos puntos rescatables**: Alcance medio-ancho engañoso, **Revolver** (`40 + 60×3 + 120` en Lv2) como setup a la altura de la cabeza para Enemy Step y para **bufferear Drive**, y *Million Carats* (`400`, AoE 360° en SM).

---

### 2.3 Fichas Detalladas — Armas de Fuego (Guns)

| Arma | Daño / Scaling (Data Book) | Rol y Mecánicas Clave | Problemas / Trade-offs |
|---|---|---|---|
| **Ebony & Ivory** | Lv1 `1.0x`, Lv2 `1.2x`, Lv3 `1.5x`; cada **10 tiros** empuja/flota. *Twosome* `10×hit`, *Rain Storm* `15×hit`, *Charge* `30×Lv`, *Wild Stomp* `(16×hit)+150`. | **Obligatoria en todo loadout**: (1) **Stalling aéreo** defensivo (3–5 tiros dan altura); (2) **Motor de Weapon Cycling** con Shotgun/Spiral; (3) **Fix del bug de giro de lock-on** (disparar 1 bala fuerza a Dante a encarar antes de *Stinger* para no sacar *High Time* por error); (4) Hitscan instantáneo para frenar *Blood-goyles*. En GS, alternar `□ ↔ ○` supera a *Charge Shot*. | Daño individual muy bajo. **Jump Issue (`03:27:32`)**: durante la transición entre apuntar/disparar y neutral, el juego **ignora el input de salto**. |
| **Shotgun** | Lv1 `6` / Lv2 `8` / Lv3 `10` perdigones; cada **5 tiros** knockback. *Close* `80–130`, *Fireworks* `16×hit`, *Gun Stinger* `50+130`. | **Top-tier (Loadout óptimo)**: (1) **JC más fácil y permisivo** de los Big Three (el cono conecta aunque estés algo alto); (2) **Quick-Swap con E&I** (`□` rápido + `L2` pausado) o **RG Cancel** para eliminar recarga; (3) **Knockback / Wall-splat** para empujar enemigos a esquinas. | Dispersión enorme; inútil a distancia. |
| **Spiral** | Lv1 `1.0x`, Lv2 `1.1x`, Lv3 `1.3x`; tiro normal `100` (knockdown); *Trick Shot* `70` (rebota), *Sniper* `200`, *Reflector* `120`. | **Especialista anti-rango**: (1) Penetración en línea; **2 tiros derriban a un Enigma**; (2) **Exploit de Style Meter**: no tiene decaimiento por repetición — haciendo Quick-Swap con E&I permite **subir gratis a SSS** a distancia; (3) En GS rebota tras cobertura (*Trick Shot*). | Recarga y recoil lentísimos sin quick-swap o RG cancel. |
| **Kalina Ann** | Lv1–3 sube velocidad (`1.0 → 1.6 → 2.4`); tiro normal `150` contacto + `100` radio; *Hysteric* `100 + 30×hit`; *Grapple* `150+30`. | **Splash / Knockback grupal a quemarropa en DMD**: (1) **2 tiros** petrifican/explotan *Blood-goyles*; (2) **Loop anti-Abyss** (explota su tendencia a volver al punto de impacto para drenar grupos en DMD); (3) Útil vs legiones de Arkham. | Alcance cortísimo (**~2 metros**); el quick-swap casi no la acelera. |
| **Artemis** | Lv1–3 `Max Lock +2/+3/+4`; tiro `70` (single) / `50` (multi); *Sphere* `40×5`; *Acid Rain* `200`. | Solo *styling* / juggling ligero. Única cualidad redentora: *Acid Rain* (Crazy Combo de *Sphere*). | "Muy inútil" en juego óptimo; superada en todo por las otras 3. |

---

### 2.4 Reglas Exactas de Técnicas Avanzadas (`03:46:58 – 04:29:04`)
1. **Jump Cancelling (JC)**:
   - **Ritmo asimétrico obligatorio**: `Jump → Attack` **instantáneo** (*sliding/snapping* con el pulgar), pero **`Attack → Jump` exige una micro-pausa** (saltar inmediato cancela el *startup* antes del impacto y hacés 0 daño).
   - **Ajuste dinámico de altura**: Si pasás por encima de la cabeza → esperar un instante antes de atacar; si bajás demasiado → retrasar `Attack` tras `Jump` para subir (DMC3 bloquea ataques aéreos muy cerca del piso).
2. **Weapon Cycling**:
   - **Melee**: `R2 + Δ` **simultáneos** (`Rebellion ↔ A&R` sin delay; con *A&R* podés meter 2 hits + 1 de *Rebellion* para maximizar fuego; con *Beowulf* solo 1 hit por cambio).
   - **Guns**: Mash `□` al máximo + pulsar `L2` pausado pasando siempre por **1 sola bala de E&I** para resetear Shotgun/Spiral.
3. **Buffering (dos mecanismos distintos)**:
   - **Buffering de Mash**: Empezar a mashar **durante el movimiento puente** (no al terminar). Ejemplos: mash `Fwd+Δ` cayendo en *Helm Breaker* → `Stinger → Million Stab` pegado al enemigo; mash `□` en ataque de Rebellion → `Wild Stomp` sin disparar balas previas; mash `Back+○` en golpe aéreo → `Tempest` al primer intento.
   - **Buffering de Carga entre Armas (Drive oculto)**: Mantener `Δ` durante un ataque de otra arma (*Revolver*, *Nevan*, *Sword Pierce*), cambiar a *Rebellion* sin soltar `Δ`, y soltar al acabar → *Drive* sale instantáneo sin aura previa.

---

## 3. Análisis Profundo del Roster de Enemigos (16 Arquetipos + Data Book)

> **Convención de números**: `HP (N / DMD)` muestra HP en Normal y en DMD (`×3`). En los ataques enemigos se muestra `Daño Normal (DMD ×4) | Attack Level`. Tasas `Melee / Ranged %` y multiplicadores elementales (`Thu / Fir / Win / Ice / Lig`) provienen del Data Book (`100` = normal, `>100` = debilidad, `<100` = resistencia).

### Familia A: Seven Hells (7 variantes sobre un mismo lenguaje base)

#### 1. Hell: Pride — *Fodder base* (`04:29:44`)
- **Stats**: HP `250 / 750` | Melee `100%` / Ranged `100%` | Elemental: todo `100`.
- **Ataques**: *Vertical Cut* `700 (2800) | Lv1` · *Horizontal Cut* `800 (3200) | Lv1`.
- **Física / Stun / DT**: Bajo poise base; **Launch ✓, Down ✓, Wall Splat ✓, Skateboard ✓, Block ✓**. En DT gana Armor 5x estándar.
- **Rol y Counters**: Prioridad baja; recurso para subir Style, generar DT o aislar/drenar en DMD.

#### 2. Hell: Lust — *Rusher rápido / Anti-aéreo* (`04:30:17`) — ⭐ *Favorito del autor*
- **Stats**: HP `750 / 2250` | Melee `100%` / Ranged `100%` | Elemental: todo `100`.
- **Ataques**: *Leap Cross Cut* `800 (3200) | Lv1` · *Anti-air Cut* `800 (3200) | Lv1`.
- **Comportamiento y Tells**: Muy agresivo; embiste con barrido (**puede amagar el inicio**) y tiene un **uppercut antiaéreo** pensado específicamente para castigar saltos descuidados.
- **Física / Stun / DT**: Launch ✓, Skateboard ✓, Wall Splat ✓. En **DT** se vuelve **mucho más agresivo y peligroso** (especialmente el antiaéreo).
- **Counters y Prioridad**: Prioridad media-alta. Aislar con *Skateboard* hacia esquina (`00:29:04`) y drenar antes de que entre en DT, o agrupar con *Million Stab*.

#### 3. Hell: Sloth — *Teleporter baiteable* (`04:31:50`)
- **Stats**: HP `1200 / 3600` | Melee `100%` / Ranged `100%` | Elemental: todo `100`.
- **Ataques**: *Teleport Sweep* `700 (2800) | Lv1`.
- **Comportamiento y Tells**: **Taunt inconfundible** antes de teletransportarse al barrido. **Regla off-screen**: desde fuera de cámara solo se teletransporta para *aparecer en pantalla*, nunca directo a atacar.
- **Física / Stun / DT**: En base = ligero (*Skateboard ✓*). En **DT** cambia a **Steady Type** con un **umbral de stun altísimo** (`04:33:50`) — requiere burst pesado (*Ultimate Tempest* o cadenas de Steady DPS) para quebrarlo.
- **Counters y Prioridad**: Prioridad media. Muy manipulable: leer taunt → saltar barrido → *Skateboard* a esquina o *Steady JC DPS* si está en DT.

#### 4. Hell: Wrath — *Bomba suicida con Friendly Fire* (`04:34:23`)
- **Stats**: HP `500 / 1500` | Melee `—` / **Ranged `500%`** | Elemental: todo `100`.
- **Ataques**: *Explosion* `1500 (6000) | Lv4` (**rompe guardia normal**; daña a Dante y a **otros enemigos**).
- **Física / Stun / DT**: No es enemigo de melee; vulnerable a cualquier proyectil (**incluidos murciélagos de Nevan**).
- **Counters y Prioridad**: Oportunista (úsalo como granada contra grupos). Seguro: dispararle de lejos. Avanzado: detonar de cerca y hacer **Just Guard (RG)** a la explosión Lv4 para llenar barra.

#### 5. Hell: Gluttony — *Fodder con vómito frontal* (`04:35:16`)
- **Stats**: HP `700 / 2100` | Melee `100%` / Ranged `100%` | Elemental: todo `100`.
- **Ataques**: *Sand Spit* `800 (3200) | Lv2` (interrumpible).
- **Física / Counters**: Reglas estándar *Seven Hells*; prioridad baja.

#### 6. Hell: Envy — *Fodder anti-launch* (`04:35:42`)
- **Stats**: HP `400 / 1200` | Melee `100%` / Ranged `100%` | Elemental: todo `100`.
- **Ataques**: *Vertical Cut* `700 (2800) | Lv1` · *Horizontal Cut* `800 (3200) | Lv1`.
- **Física / Stun**: **NO se puede lanzar (*Launch ✗*)**, bloquea como Pride, pero **SÍ se puede derribar (*Down ✓*) y hacer Skateboard ✓**.
- **Counters y Prioridad**: Prioridad baja-media. Derribar en suelo + *Skateboard* o agrupar para *Million Stab* en vez de intentar launchers.

#### 7. Hell: Greed — *Summoner / Spawner* (`04:36:25`)
- **Stats**: HP `1000 / 3000` | **Melee `66%` / Ranged `66%`** (resistencia natural a daño) | Elemental: todo `100`.
- **Ataques**: *Play Coffin* `600×2 | Lv2` · *Set Coffin* `400 | Lv2` (invoca enemigos continuamente).
- **Física / Stun**: **Steady Type puro (Knockback ✗)** con excelente hitbox en cabeza para **Jump Cancel DPS**.
- **Counters y Prioridad**: **Prioridad #1 absoluta**. Saltar directo a su cabeza y derretirlo con *JC DPS* (Beowulf/A&R) antes de que sature la arena.

---

### Familia B: Zoners, Gimmicks y Enjambres

#### 8. Enigma — *Zoner / Arquero* (`04:37:23`) — ❌ *El más odiado por el autor*
- **Stats**: HP `600 / 1800` | **Melee `150%`** / Ranged `100%` | Elemental: todo `100` (el autor lamenta que no sea débil a Trueno).
- **Ataques**: *Blue Shot* `300 (1200) | Lv1` · *Red Shot* `500 (2000) | Lv1`.
- **Comportamiento**: Dos variantes: **estáticos** (plataformas) y **móviles que retroceden mientras disparan**. A distancia tiran en arco parabólico (esquivable caminando/strafing o bajo techos); de cerca disparan **directo a la cara**. No inician ataques off-screen.
- **Física / Stun / DT**: No apto para combos libres. A quemarropa se interrumpen en bucle con **Helm Breaker** (destruye sus flechas y los frena **incluso en DT**) o knockback de *Shotgun*/*Spiral* (**2 tiros de Spiral los derriban**). En **DT** son letales con mucha HP.
- **Counters y Prioridad**: **Prioridad altísima**. Hard-counters: **Spiral** (desde off-screen/lejos), **Nevan** (~2m manteniendo `Δ`: el aura destruye todas las flechas mientras los mata), o **DTE**. En Vanilla: techos + strafe + loop de *Helm Breaker* + arrinconar a los móviles.
- **Crítica de diseño**: "Te obliga a jugar otro juego"; demasiado estricto y dependiente de hard-counters o memorización de sala.

#### 9. Soul Eater — *Acechador invisible* (`04:54:02`) — ❌ *2.º más odiado (aburrido)*
- **Stats**: HP `200 / 600` (HP bajísima) | Melee `100%` / Ranged `100%` | **Debilidad: Luz `120%`** (Beowulf).
- **Ataques**: **Grab `3000 (12000!) | Lv1`** (daño masivo) · *Grab Miss / Rush* `500 | Lv1`.
- **Comportamiento y Tells**: Intangible si lo mirás; solo se materializa y embiste al **darle la espalda**, avisando con un **audio cue claro**.
- **Counters y Prioridad**: Prioridad alta en grupo. Dar la espalda → oír cue → girar y castigar con **Beowulf** (Luz 120%) o *Shotgun*; alternativamente *Gunslinger* disparando hacia atrás o *Spiral* de lejos. *Nevan* exige mantener lock-on sin soltar.
- **Crítica de diseño**: Gimmick pasivo de espera que corta el ritmo de acción; aunque es justo, simplemente no es divertido.

#### 10. Blood-goyle (Small / Large) — *Enjambre volador bifásico* (`04:58:16`)
- **Stats**: Small `330 / 990` HP · Large `600 / 1800` HP | **Melee `5%` en sangre (`100%` en piedra)** / Ranged `30%` | **Trueno `110%`** (ambos, Nevan) · **Fuego `115%`** (**solo Small**, A&R).
- **Ataques**: *Collide Small* `1000 | Lv1` · *Collide Large* `1500 | Lv1` · *Split* (al recibir melee en sangre).
- **Comportamiento y Física**: **Melee en forma normal los divide/multiplica**. Deben recibir **proyectiles o ataques no-melee** (armas de fuego, murciélagos/solo de *Nevan*, explosión de *Tempest*) para **petrificarse** (recién ahí reciben `100%` melee y mueren). Petrificados son **Moving Type** (no Steady); si tardás, intentan destransformarse (podés mantenerlos en loop). Emiten **grito claro** antes de cargar.
- **Counters y Prioridad**: *E&I* (hitscan) para frenar cargas; *Shotgun/Kalina Ann* (2 tiros) / *Nevan* para petrificar al instante; usar **geometría/habitaciones** para aislarlos 1v1; rematar con A&R+Rebellion o Nevan.

#### 11. Dullahan — *Escudo frontal invulnerable* (`05:08:43`)
- **Stats**: HP `300 / 900` | Melee `100%` (espalda) / **Ranged `20%`** | Hielo `95%`.
- **Ataques**: *Shield* `50 | Lv1` · *Sword* `500 (2000) | Lv1` (incluye antiaéreo si saltás encima).
- **Física y Counters**: Inmune de frente; solo recibe daño por detrás. Prioridad baja: no saltar por encima, solo **strafear alrededor** y pegar por la espalda. Unidimensional.

---

### Familia C: Bruisers, Escuadrones Tácticos y Elites

#### 12. Arachne / Queen Arachne — *Bruiser móvil de enjambre* (`05:04:57`) — ⭐ *Favorito del autor*
- **Stats**: Normal `1400 / 4200` HP · Queen `2000 / 6000` HP | **Melee `110%`** / Ranged `60%` (`100%` derribada; Queen `30%` / `80%` derribada) | **Fuego/Viento `105%`** (A&R).
- **Ataques**: *Slice* `500–600 | Lv1` · *Rotation (pared)* `800–1000 | Lv2` · *Headbutt / Slice* `300–600 | Lv1` · **Silk / Acid Spit `100 | Lv4`** (inmoviliza; rompe guardia) · **Baby Phantom `100 | Lv5`** (crías al morir que se pegan y explotan; quitar con *side roll*).
- **Comportamiento y Tells**: Muy móviles, aparecen en grupo; **audio cue de tren** antes de embestir a toda velocidad; cuelgan en paredes para escupir telaraña/ácido.
- **Física / Stun**: **Middleweight engañoso (NO es Steady Type)**: aguanta golpes sueltos sin retroceder, pero **NO permite JC libre**; tras acumular daño **sí cae derribada (*knockdown*)**. **Fuego (A&R)** les induce **falter/tropiezo continuo** que rompe su ritmo.
- **Counters y Prioridad**: Prioridad alta + **control estricto de cámara** (minimizar cuántas están en pantalla). Al oír el tren: saltar + 1–2 tiros E&I → bajar con aéreo de A&R; en suelo, *Weapon Cycling* A&R + Rebellion.

#### 13. Damned Chessmen — *Escuadrón Táctico (6 piezas)* (`04:51:30`) — ⭐ *Muy elogiado*
- **Elemento común**: Todas las piezas son débiles a **Luz `105%` (Beowulf)** y resisten levemente Fuego/Viento (`95%`).
- **Física común**: **Steady Type puro** (**Knockback ✗, Launch ✗, Knockdown ✗**).

| Pieza | HP (N / DMD) | Melee / Ranged % | Ataques clave (Daño | Lv) | Particularidad táctica y JC |
|---|---:|---|---|---|---|
| **Pawn** | `700 / 2100` | `100 / 100` | *Cut* `700 | Lv1` · *Change* (M18 swap con Knight) | JC cabeza ✓ |
| **Knight** | `1000 / 3000` | `100 / 100` | *L-Jump* `1000 | Lv1` · *Horn Slice* `700 | Lv1` | **Ventana de JC muy pequeña** |
| **Bishop** | `1000 / 3000` | `100 / 100` | *Shells* `800 | Lv1` · **Regeneration (cura aliados)** | **Prioridad #1 del escuadrón**; JC ✓ |
| **Rook** | `1800 / 5400` | `100 / 100` | **Laser `1000 | Lv4`** · *Change* (M18) | **SIN hitbox de JC** (usar daño bruto o A&R `Δ↔○`) |
| **Queen** | `1800 / 5400` | `100 / 50` | **Rush `1500 | Lv5`** (atacar antes del aura morada) | Alta amenaza; Steady + Luz |
| **King** | `2300 / 6900` | `100 / 20` | **Energy Blast `2500 | Lv5`** · *Change* (M18 huye al ser atacado) | Blanco final; Steady + Luz |

#### 14. Hell Vanguard — *Elite / Mini-Boss Teleporter* (`04:47:20`)
- **Stats**: HP `2700 / 8100` | Melee `100%` / Ranged `100%` | **Debilidad: Luz `105%`** (Beowulf).
- **Ataques**: *Vertical Slice* `750 (3000) | Lv1` (clashable) · *Double Cut* `500 | Lv3` · **Teleport `1200 (4800) | Lv3`** (desde suelo o aire).
- **Comportamiento y Tells**: **Taunt** previo a teletransportar → 2 variantes RNG con tell visual claro: (1) suelo bajo tus pies se vuelve **agua oscura** → uppercut subterráneo; (2) **luz a un costado** → barrido horizontal a ras de suelo. Puede hacer **Parry/Clash** a tus ataques.
- **Física / Counters**: **Steady Type**. **Respuesta defensiva universal (sin estilo)**: ver taunt → **strafe + salto + 1 tiro de E&I** (cubre ambos RNG). Ofensiva: **Beowulf Hammer JC** (Steady + Luz).

#### 15. The Fallen — *Elite Volador / Wall-Phaser* (`05:09:51`) — ❌ *Odiado por comunidad*
- **Stats**: HP `1300 / 3900` | Melee `100%` / **Ranged `50%`** | **Resiste Luz `80%`**.
- **Ataques**: *Chop* `900 | Lv1` · *Sudden* `1200 | Lv2` · *Crosscut* `700 | Lv1` · *Sword Toss* `300 | Lv3` · **Sword Explosion `1500 (6000) | Lv5`** (con escudo).
- **Comportamiento y Física**: **Atraviesa paredes** (oculta tells si peleás cerca de muros). **Moving Type** y **SIN hitbox de JC**. Dos fases: con escudo (peligrosa explosión al clavar espada) → romper escudo → fase sin escudo (ataque ciclónico giratorio).
- **Counters**: **Alejarse de las paredes**, quedarse en el **suelo**, romper el escudo y en su ataque ciclónico **pegarse justo debajo de su núcleo** para descargar golpes rápidos de Rebellion sin saltar ni dashear.

#### 16. Abyss — *Elite Endgame / Evolución de Seven Hells* (`05:12:41`) — ⭐ *Favorito del autor*
- **Stats**: HP `1500 / 4500` | Melee `100%` / Ranged `100%` | **Debilidad: Hielo `105%`** (Cerberus: stunea en el sitio) · Resiste Fuego/Viento `95%`.
- **Ataques**: *Vertical Slice* `700 | Lv1` · *Cross Cut* `800 | Lv1` · *Projectile* `800 | Lv1` · *Chopped Red* `600 | Lv1`.
- **Comportamiento y Física**: Derribable y **Skateboardable** (consistente al bajarlos de su ataque aéreo). Se hunden en el suelo para reaparecer en el aire y disparar proyectil hacia abajo (básico: correr justo debajo; avanzado: bajarlos con *Helm Breaker* / A&R). **Mecánica de represalia determinista**: tras recibir *knockback*, **siempre contraatacan automáticamente** — castiga el mashing, pero el jugador experto lo mete en un **loop de castigo** (o usa **Kalina Ann** en bucle de splash en DMD).

---

## 4. Bajada Directa de Diseño para Egoist V2

### Patrones de alto valor para trasladar a Egoist V2
1. **Diferenciar Espada, Dagas, Puños y Brazo por "tipo físico de objetivo" y "compromiso"**:
   - **Espada** = *Rebellion* (all-rounder, árbol de decisión cancelable tipo *Combo B*, control de grupo y rompe-poise aéreo tipo *Helm Breaker*).
   - **Dagas** = *Agni & Rudra / Nevan* (presión móvil para *Moving Targets*, movilidad/cancelación rápida o control de espacio).
   - **Puños** = *Beowulf* (especialista *Steady DPS* / rompe-armadura single-target con alto riesgo/recompensa, cuidando no meter *end-lag oculto*).
   - **Brazo** = resuelve de forma orgánica lo que en DMC3 hacían *E&I*, *Skateboard* y *Trickster* (aislar enemigos, cerrar distancia a zoners, mantener aire).
2. **Adoptar Attack Levels (Lv1–Lv5) explícitos en ataques enemigos**:
   - Ya tenemos `Poise`, `Parry` por choque de armas y `Deflect`. Etiquetar cada ataque enemigo en 4–5 niveles claros (bloqueable / interrumpible / *clashable* / guard-break / imparable) vuelve legibles y consistentes las reglas de parry y stun.
3. **Poise / Armadura que cambie la clase física del enemigo**:
   - En nuestro **Ecosistema Vivo** (niveles 1–5 y locura), hacer que la armadura alta convierta temporalmente a un enemigo desplazable en **Steady Type** (hasta quebrar su *Poise*) crea el mismo ciclo táctico rico de DMD sin necesitar números inflados artificialmente.
4. **Familias modulares de enemigos con giros de una sola regla**:
   - En nuestras cápsulas/enemigos: partir de un lenguaje compartido (*wall splat*, derribo, tells claros) y variar **una sola regla por arquetipo** (antiaéreo tipo *Lust*, anti-launch tipo *Envy*, teleporter con taunt tipo *Sloth*, spawner *Steady* prioridad #1 tipo *Greed*, represalia determinista al *Push* tipo *Abyss*).
5. **Regla de cámara off-screen**:
   - Que los enemigos no inicien ataques fuera de cámara (pero completen los ya iniciados) hace justos los encuentros numerosos sin quitar tensión.

### Errores de DMC3 que debemos evitar en Egoist V2
1. **Zoners que huyen disparando y piden hard-counters (*Enigma*)**: todo ranged debe premiar cerrar distancia con el kit base/Brazo.
2. **Gimmicks de espera pasiva (*Soul Eater*)**: toda mecánica especial debe invitar a una acción activa del jugador (romper escudo, petrificar, parrear, usar el Brazo).
3. **Bloquear mecánicas core del jugador (*The Fallen*)**: nunca permitir que un enemigo ataque desde dentro de paredes ni desactivar el rebote/interacción aérea sin alternativa entretenida.
4. **End-lag oculto y bugs de input (*2.º hit de Beowulf*, *E&I Jump Issue*, giro lento de lock-on)**: si un ataque es cancelable, que sea consistente; el lock-on debe orientar instantáneamente al atacar y nunca comerse un salto en transiciones.
5. **Debilidades a medias (*Trueno de Nevan*, *Hielo de Cerberus*)**: cualquier afinidad/interacción de mundo (Vivo/Muerto) o arma debe cubrir un subconjunto claro del roster y generar **reacciones físicas visibles** (*falter*, *stun*, ruptura), no solo un +5% invisible.

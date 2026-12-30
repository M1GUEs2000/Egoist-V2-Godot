---
title: Vision y Scope
aliases:
  - Vision
  - Scope
  - Que es Egoist
tags:
  - egoist
  - vision
  - scope
  - planificacion
status: draft
---

# Visión y Scope

> [!info] Qué es esta nota
> Qué juego es Egoist y qué entra en V1.0, armado el 2026-11-09 a partir de toda la bóveda V2 por
> tres sesiones: **Combate, Brazo y Armas** (egoist-v-2-98), **Traversal, Historia e Ideas**
> (egoist-v-2-10) y **Enemigos** (egoist-v-2-a8). La juntó a8; la revisó y la cerró 98, que
> respondió en la sección 9 las preguntas que la bóveda o el código ya contestan.
>
> Lo que no lleva marca está decidido por Tutupa en la bóveda. Lo que lleva **[Propuesta de Claude]**
> no está decidido. La nota sigue en `draft` hasta que Tutupa la revise. Las preguntas para destrabarla están en
> [[#9. Preguntas para Tutupa]].

## 1. Qué es Egoist

Un **hack and slash 3D con plataformeo de movilidad muy alta y dos mundos**. El jugador es un neutro,
ni vivo ni muerto, que busca revivir atravesando una isla donde la vida y la muerte se mezclan.

- **Pelea** como un character action de juggles aéreos: combos por botón, cargados con sweet spot,
  parry, y un solo recurso (el meter) que decide cuánto arriesgás.
- **Se mueve** como una cadena de apoyos: cada pared, enemigo, bloque o zona te recarga el aire. Si
  jugás bien, casi no tocás el piso.
- **Un brazo-cuerda permanente** une la pelea con el plataformeo.
- **Dos mundos**: cambiar al muerto es un riesgo que se gana o te imponen, no un truco gratis.
- **Los enemigos no existen para el jugador**: viven en zonas, se pelean, enloquecen al morir y se
  fusionan en bestias. El jugador es **uno más** con las mismas reglas; lo único que lo distingue es
  que su máscara no lo deja enloquecer.

> [!important] La tesis
> Matar te hace más fuerte, pero cada muerte enloquece y fortalece al mundo. Robar máscaras te
> mantiene cuerdo, pero condena a otros. **El sistema ya cuenta la historia**: de ahí el nombre
> Egoist. *(Síntesis de los pilares de Tutupa en [[ideas]] > "Fusion por niveles…" y [[Historia]].)*

## 2. Pilares decididos

| Pilar | Fuente |
|---|---|
| V1.0 = **varias armas con gimmick propio** y mundo en zonas 0-5, X e Y. *(2026-12-29: reemplaza "una sola arma, 3 áreas + final")* Ver [[Armas]] y [[Mapa de Zonas]]. | [[Decisiones Congeladas]] |
| La Espada crece con modos (uno para X, uno para Y) que se cambian con las flechas, y con modos, combos y piezas que se desbloquean. | [[#3.2 Armas]] |
| Lo siguiente es empezar el primer nivel: enemigos, ecosistema (líder, manada, zonas) y combate están listos para llevarse a un nivel. *(2026-11-09)* | Tutupa |
| Cero arte final antes de H3: H1 se gana con feel, greybox y claridad mecánica. | [[README]] |
| El world switch se gana con triggers; dodge ya no cambia de mundo. | [[Decisiones Congeladas]] |
| World Switch V3: el muerto es riesgo, no espectáculo. | [[World Switch]] |
| Apretar el meter button = "quemo recurso para ir más fuerte", corras o pelees. | [[Meter]] |
| Rangos absolutos en traversal, no multiplicadores: la cadena converge y el nivel es diseñable. | [[Traversal]] |
| El jugador es uno más; el juego nunca dice que sea el único. | [[ideas]], [[Historia]] |
| Ecosistema de niveles 1-5 con cordura por muerte, fusión, jerarquía y zonas con techo. | [[Ecosistema Vivo]] |
| Nunca mostrar el twist en marketing. | [[Historia]] |
| Presupuesto: ~1500 h a menos de 10 h/semana (unos 3 años). Se mide por hitos, no por fechas. | [[Presupuesto Tiempo]] |

## Tabla de mecánicas

Todas las mecánicas del juego en una sola tabla. El nivel E sale del `system_status` del nodo de
cada una; donde la mecánica no tiene nodo propio, sale del nodo que la contiene.

> [!info] Cómo leer la columna Estado
> - **Hecha (E2)**: funciona en el juego, falta aprobarla jugando.
> - **Hecha (E3)**: aprobada jugando.
> - **Hecha (E4)**: cerrada.
> - **En curso**: hay código, pero incompleto (E1 o a medio implementar).
> - **Diseñada, sin código**: decidida por Tutupa, sin implementar.
> - **Solo idea**: está en [[ideas]], no está comprometida.
> - **Legacy**: existe, pero quedó fuera del juego.
>
> **De** dice a quién pertenece: Jugador, Enemigo o Mundo (piezas de nivel y reglas que valen para los dos).

### Combate del jugador

| Mecánica | De | Qué hace | Estado |
|---|---|---|---|
| Combos X / Y | Jugador | Cadenas por botón con rama "espera"; el botón equivocado corta con recovery. 7 rutas en tierra y 7 en aire. | Hecha (E3) |
| Hojas light / heavy | Jugador | X pega con hoja corta y rápida; Y, con hoja ancha, lenta y con más daño. | Hecha (E3) |
| Tap / hold | Jugador | El tap sale al apretar y el cargado al soltar. Buffer de 0.15 s, umbral de 0.18 s. | Hecha (E3) |
| [[Taps Direccionales]] + RT | Jugador | Con hard lock-on, atrás/adelante + X/Y en suelo y aire. Con RT pagan ½ barra y salen reforzados. | Hecha (E4) |
| Ataques cargados | Jugador | Mantener y soltar: corte pasante, launcher, golpes aéreos. Cuestan 1 barra. | Hecha (E3) |
| [[Sweet Spots]] | Jugador | Soltar el cargado en la ventana (dos aros que coinciden) congela el mundo 0.4 s y da la versión premium. | Hecha (E2), falta arreglar el stop |
| Stab_State | Jugador | Sweet spot del X cargado aéreo: te clavás al enemigo y caen juntos, con cuatro salidas. | Hecha (E3) |
| Ataque X + Salto | Jugador | X y salto casi juntos: launcher que sube al jugador y al enemigo. | Hecha (E3) |
| Tipos de la Espada (menú de pausa) | Jugador | Elegir por fila (X/Y, suelo/aire) qué versión corre: Actual, Dash o Proyectil. | Hecha: Proyectil aprobado jugando; Dash en E2. Se reemplaza por los modos |
| Modos de la Espada | Jugador | Un modo para X y uno para Y (sin separar suelo y aire), cambiados con las flechas mientras jugás. | Diseñada, sin código (2026-11-09) |
| Desbloqueo de modos, combos y piezas | Jugador | La progresión: las piezas le dan modos nuevos a la Espada. | Diseñada, sin código (2026-11-09) |
| Habilidad especial de la Espada | Jugador | Matar con X cargado devuelve 1 barra. | En curso ("existe parcialmente") |
| [[Finisher]] | Jugador | Un golpe pagado no mata a mitad del gesto: la muerte se cobra al terminar. | Hecha (E2) |
| [[Meter]] | Jugador | Barras que se ganan pegando y matando y se gastan en cargados, RT, dash y sprint. | Hecha (E4) |
| [[Meter Boost]] | Jugador | 0-100 que sube con variedad; al tope el meter rinde ×2.5. | Hecha (E3), falta juice |
| Parry | Jugador | Golpear al enemigo o a su hoja en su ventana mete poise; si quiebra, queda vulnerable (cian) con daño ×2. | Hecha (E2), falta tuning |
| Deflect | Jugador | Parry de proyectil: el tiro vuelve al que lo tiró. | Hecha (E2), falta tuning |
| Dodge con i-frames | Jugador | Mientras dura el esquive no te pueden stunear. | Hecha (E2), falta tuning |
| Barra de escape | Jugador | Se llena mientras te pegan; al llenarse te saca del combo con invulnerabilidad. | Hecha (E2), sin probar jugando |
| Poise / [[Stun]] | Jugador y Enemigo | El stun entra al quebrar una reserva, no golpe a golpe. Cuatro colores de impacto. | Hecha (E2) |
| [[Lock On]] | Jugador | Soft (asiste el encare) y hard (botón; habilita taps y cámara). | Hecha (E2) |
| Loadout X/Y | Jugador | Overlay con `Tab` para poner un arma en cada slot. | Hecha (E2), sin persistencia |
| [[Mover y Floater]] | Jugador y Enemigo | Los ataques piden perfiles de movimiento y vuelo; los cuerpos los ejecutan. | Hecha (E3) |
| [[Push]] | Jugador y Enemigo | Arco balístico del empujón de un golpe, con botes en el piso. | Hecha (E3) |
| Punto de inflexión, combo que escala, rally | Jugador | Ideas de combate del grupo C de [[ideas]]. | Solo idea |

### Armas

| Mecánica | De | Qué hace | Estado |
|---|---|---|---|
| [[Espada]] | Jugador | Arma base y equilibrada; casi todo es datos. | Hecha (E3) |
| [[Dagas]] | Jugador | Movilidad y persecución; teletransporte hacia una daga lanzada. | **Sale** (2026-11-09) |
| [[Punos]] | Jugador | Agarre; matar agarrado con X cargado cambia de mundo. | **Sale** (2026-11-09) |
| [[Mazo]] | Jugador | Arma pesada de control de masas. | Legacy (2026-10-28) |
| Mejora de armas | Jugador | Hoy son los modos, combos y piezas desbloqueables de la Espada (ver arriba). | Diseñada, sin código |

### Brazo

| Mecánica | De | Qué hace | Estado |
|---|---|---|---|
| Golpe del Brazo ([[brazo-combate\|Brazo Combate]]) | Jugador | Tap de L1: la cuerda pega al target y te tira a vos hasta 1.5 m de él. 3 cargas. | Hecha (E2), en curso |
| Carga de la cuerda | Jugador | Toda cuerda carga en el muñón con un reloj y sale disparada. | Hecha (E3) |
| Brazo burst / Brazo fuerte | Jugador | Dos variantes de golpe del Brazo (la fuerte sería un launcher). | Diseñada, sin código: solo existe el nombre |

### Movimiento del jugador

| Mecánica | De | Qué hace | Estado |
|---|---|---|---|
| [[Movimiento Base]] | Jugador | Suelo instantáneo, aire con inercia, salto y doble salto calculados. | Hecha (E3) |
| [[Dash y Airdash]] | Jugador | Dash de suelo con humo; airdash como empujón a 15°. | Hecha (E2) |
| [[Sprint]] | Jugador | Correr cuesta meter y escala velocidad, salto y paredes. | Hecha (E2), input apagado |
| [[Wall Slide y Wall Jump]] | Jugador | Deslizar por la pared y rebotar por rangos fijos; incluye Wall Bounce y Wall Impulse. | Hecha (E3) |
| [[Ledge Grab]] remoto (Brazo) | Jugador | Mantener L1: agarrar cualquier filo, colgar, hacer shimmy y trepar. | Hecha (E3) |
| Columpio desde wall slide (Brazo) | Jugador | La cuerda del Brazo te balancea desde la pared. | Hecha (E3) |
| Tap de empujón (Brazo) | Jugador | Tap de L1: jalón balístico al punto más lejano de un volumen naranja. | Hecha (E2) |
| [[Floor Slide]] | Jugador | Hielo y toboganes; regula el exceso de velocidad al aterrizar. | Hecha (E2) |
| [[Momentum y Bump]] | Jugador | La velocidad extra se drena distinto según la superficie. | Hecha (E2) |
| [[Rebote en Enemigos]] | Jugador | Saltar con el stick hacia un enemigo te impulsa desde él. | Hecha (E3) |
| [[Reset Aereo por Kill]] | Jugador | Matar en el aire te devuelve el doble salto y el airdash. | Hecha (E3) |
| [[Launcher y Aire]] | Jugador y Enemigo | Subida y flote compartidos tras un launcher. | Hecha (E3) |
| [[Cadenas]] | Jugador | Columpiarse de cadenas. | En curso (E0, solo un stub) |
| Robo de máscara | Jugador | Robarle la máscara a un NPC para mantener la tuya cuerda. | Diseñada, sin código (H2) |
| Rematar o dejar inconsciente | Jugador | Elegir si matás al enemigo caído o lo dejás vivo. | Solo idea |

### Mundo y niveles

| Mecánica | De | Qué hace | Estado |
|---|---|---|---|
| [[World Switch]] por triggers | Mundo | Cambiar entre el mundo vivo y el muerto por pickups, bloques, enemigos o proyectiles; una onda barre el mundo. | Hecha (E2) |
| World Switch V3 (riesgo) | Mundo | El muerto es más difícil pero da más meter; la salida es garantizada si te metieron y hay que ganarla si entraste vos. | Diseñada, sin código |
| [[Grieta]] | Mundo | Puerta temporal al otro mundo, de un solo uso. | Hecha (E3) |
| [[Bloques]] | Mundo | Rombos golpeables: launch, dash, meter, maldición, world switch. | Hecha (E2) |
| Destino al azar del bloque de cambio de mundo | Mundo | Cada vez que golpeás el bloque, se sortea dónde empezás en el mundo muerto entre 2 o 3 lugares. Todos tienen su salida. | Diseñada, sin código (2026-11-09) |
| Spike Wall | Mundo | Pared que daña, stunea y rebota. | Hecha (E2) |
| [[Plataformas]] | Mundo | Plataformas que viajan, giran o caen. | En curso (E1) |
| [[brazo-interactuables\|Interactuables del Brazo]] | Mundo | Objetos fucsia que responden al Brazo: punto de agarre, riel, tubo giratorio y prisma de esquina. | Hecha (E2) |
| [[Impulse Area]] | Mundo | Zona verde: atravesarla da un wall jump y recarga el aire. | Hecha (E2) |
| [[Helping Hand]] | Mundo | Zarcillo vivo que te busca; con L1 te lleva o te lanza. 2 tipos hechos y 3 en concepto. | Hecha (E2); los 3 restantes, solo idea |
| [[Checkpoints]] | Mundo | Respawn por volumen; también reinstancia enemigos. | Hecha (E4) |
| [[Landing Indicator]] | Mundo | Marca dónde vas a caer. | Hecha (E4) |
| [[Occlusion Fade de Camara]] | Mundo | El muro que tapa al jugador se vuelve transparente. | Hecha (E3) |
| Eco del otro mundo | Mundo | Humo y contorno de lo que hay en el otro mundo. | Hecha (E2, dentro de [[Afiliacion de Mundo]]) |
| Pulso del otro mundo | Mundo | Reemplazar el eco pasivo por un pulso que muestra el otro mundo. | Solo idea |
| Bloques dañinos, negro oculto, negro aleatorio | Mundo | Variantes nuevas de bloque. | Solo idea |

### Enemigos

| Mecánica | De | Qué hace | Estado |
|---|---|---|---|
| [[Capsulas]] (veloz, intermedia, fuerte) | Enemigo | Los tres cuerpos del roster real, con combos, dashes, proyectil, agarre, slam, uppercut y avance. Las fuertes del juego son la veloz, la fuerte y las híbridas; la intermedia es el pelele. | Hecha (E2) |
| [[Esfera]] | Enemigo | Prototipo del que salieron los ataques de las cápsulas. | Hecha (E2) |
| [[Ataques Enemigos]] | Enemigo | Ataques componibles; los fuertes cargan con un aro cuyo color avisa qué viene. | Hecha (E2) |
| [[IA]] (LimboAI + director de ataques) | Enemigo | Árbol de decisión; un director reparte los turnos de ataque. | Hecha (E2) |
| Lectura del jugador | Enemigo | Castiga tu recuperación, se adapta a tu ritmo y no se mete en un combo ajeno. | Hecha (E2) |
| Esquive (EVADE) | Enemigo | Salta hacia atrás cuando atacás, con i-frames. | Hecha: aprobado jugando (falta juice) |
| Defensa | Enemigo | Bloqueo real dentro de una ventana. | Hecha (E2) |
| Armadura de locura | Enemigo | Mientras le quedan puntos no lo stunea nada, salvo golpes específicos. | Hecha (E2) |
| [[Ecosistema Vivo]]: niveles 1-5 y fusión | Enemigo | Dos del mismo nivel que mueren juntos vuelven fusionados en uno del nivel siguiente. | Hecha (E2), solo en la arena de IA |
| Cordura por muerte | Enemigo | En los niveles 1-3 cada muerte cuesta cordura y sube la hostilidad. | Hecha (E2) |
| Jerarquía y manada | Enemigo | 1-3 en grupo detrás del líder, 4 en manada, 5 solitario. | Hecha (E2) |
| Zonas con techo | Enemigo | Los niveles 1-3 no salen de su zona; el valor de la zona fija el nivel máximo. | Hecha (E2) |
| [[Hostilidad]] | Enemigo | Pasivo, reactivo, agresivo y ultra agresivo con el jugador. | Hecha (E2) |
| [[Sinergia de Combinacion]] | Enemigo | Combinaciones de cuerpos que pelean mejor juntas. | Hecha (E2) |
| Peleas fuera de cámara | Enemigo | Fórmula (Lanchester) que resuelve peleas que el jugador no mira. | Medida en pruebas, no está en el código |
| [[Afiliacion de Mundo]] | Enemigo | Vive en un mundo, en ambos, alterna o te sigue; algunos voltean el mundo al morir. | Hecha (E2) |
| Enemigo de world switch, rift enemy, proyectil de switch | Enemigo | Te mandan al otro mundo o abren una grieta. | Hecha (E2): el rift enemy y el proyectil existen; el enemigo de switch está en curso |
| [[Orbe de Impulso]] | Enemigo | Enemigo que sirve de impulso para el traversal. | Hecha (E2) |
| [[Flying Enemy]] | Enemigo | Enemigo volador, sin ataque ni rol todavía. | En curso (E1) |
| [[Dummy de Combos]] | Enemigo | Muñeco de vida infinita para practicar combos. | Hecha (E2) |
| [[Objetos Golpeables]] | Mundo | Objetos que reaccionan a los golpes. | Hecha (E2) |
| [[Jefes]] | Enemigo | Un jefe por área más la batalla final. | Diseñada, sin código: solo una lista por hito |
| Terror de los niveles 4-5 | Enemigo | Los enemigos altos te igualan: brazo que agarra o seguirte de mundo. | Solo idea |
| Rescatista con cuerda | Enemigo | Trae de vuelta a sus aliados que lanzaste fuera de la plataforma. | Solo idea (está en el roadmap de H2 sin diseño cerrado) |
| Extremidades, colores y evolución | Enemigo | Las fusiones cambian el cuerpo. | Solo idea |
| Enemigo de n patas | Enemigo | IK por pata. | Solo idea |

---

## 3. Combate, Brazo y Armas

### 3.1 El loop de combate

| Capa | Qué es | Estado |
|---|---|---|
| Slots X / Y | X = hoja light (corta, rápida); Y = hoja heavy (ancha, lenta, más daño). La misma arma cambia según el slot. | Espada **E3** |
| Combos | Cadenas por botón con rama "espera" (0.2 s). El botón equivocado corta con recovery. 7 rutas en tierra, 7 en aire. | Aprobado jugando (2026-10-28) |
| Tap / hold | Tap al apretar; cargado al soltar. Buffer 0.15 s, umbral 0.18 s. | **E3** |
| Taps direccionales | Con hard lock-on: atrás/adelante + X/Y, suelo y aire = 8 gestos. Con RT pagan ½ barra y salen reforzados. | Aprobado |
| Cargados + [[Sweet Spots]] | Cargar cuesta 1 barra. Soltar en la ventana congela el mundo 0.4 s y da la versión premium. | **E2** (falta arreglar el stop) |
| [[Finisher]] | Un golpe pagado no mata a mitad del gesto. | **E2** |
| [[Meter]] | Se gana pegando y matando; se gasta en cargados, RT, dash y sprint. Lo que se gana lo decide la fuente; lo que se gasta, el jugador. | **E4** |
| [[Meter Boost]] | Sube con variedad, no con cantidad. Al tope el meter rinde ×2.5. | **E3** (falta juice) |
| Poise / [[Stun]] | El stun entra al quebrar una reserva. Cuatro colores de impacto: rojo, blanco, amarillo, cian. | **E2** |
| Parry + deflect | Golpear al enemigo (o a su hoja) en su ventana → vulnerable cian 1.5 s con daño ×2. Los proyectiles vuelven al que tiró. | E2, falta tuning |
| Defensa del Player | Dodge con i-frames; barra de escape que te saca de un combo enemigo. | E2, sin probar jugando |
| Autoridad vertical | Mover / Floater / Push: los ataques piden perfiles y Player y enemigos los ejecutan. | Contrato estable |
| [[Lock On]] | Soft (asiste el encare) + hard (habilita taps direccionales y cámara). | **E2** |

### 3.2 Armas

> [!warning] Desactualizado *(2026-12-29)*
> Vuelven las otras armas: [[Shiryu]], [[Dagas]] y [[Saturno]]. Manda [[Armas]]. Lo de abajo, y lo que
> esta nota diga de "única arma" en 3.4, 3.5 y las listas de pendientes, es la decisión anterior.

> [!important] Una sola arma: la Espada *(decisión de Tutupa, 2026-11-09)*
> **Dagas y Puños salen del juego.** La Espada es la única arma, y lo que crece es ella:
> - **Un modo para X y uno para Y.** Ya no hay cuatro filas (X suelo, X aire, Y suelo, Y aire): el
>   modo de X vale en suelo y en aire, y lo mismo el de Y.
> - **Los modos se cambian jugando con las flechas**, sin pausar. Así el jugador arma la Espada como
>   quiere.
> - **Modos, combos y piezas se desbloquean.** Las piezas son lo que le da un modo nuevo a la Espada.
>
> Sin implementar: hoy los modos se eligen en el menú de pausa por cuatro filas (ver [[Espada]] >
> Menú de pausa).

| Arma | Rol | Estado |
|---|---|---|
| [[Espada]] | La única arma. Crece con modos, combos y piezas que se desbloquean. | **E3**, casi todo datos. La slash card es el golpe. Unos 70 movimientos contando combos, taps, cargados, stab y los tipos "Dash"/"Proyectil" del menú de pausa. |
| ~~[[Dagas]]~~ | Movilidad y persecución. | **Sale** (2026-11-09). Nunca tuvo código. |
| ~~[[Punos]]~~ | Agarre; matar agarrado cambiaba de mundo. | **Sale** (2026-11-09). Nunca tuvo código. |
| ~~[[Mazo]]~~ | Legacy desde 2026-10-28. | Su nodo sigue en `player.tscn` y se puede equipar desde el loadout. |

### 3.3 El Brazo

Habilidad **permanente**, fuera de los slots: un puño remoto atado a una cuerda fucsia que sale del
muñón del Egoísta. Es el puente entre combate y traversal.

| Uso | Qué hace | Estado |
|---|---|---|
| Combate | Tap de L1 al target: la cuerda pega (daño y poise bajos, da meter) y **te tira a vos** hasta 1.5 m del enemigo. 3 cargas. | **E2** (en curso) |
| Carga y look de la cuerda | Carga en el muñón con reloj de sweet spot; cuerda trenzada que vuelve como látigo. Vale para todas las cuerdas, las de combate y las de traversal. | Aprobado jugando |

El uso del Brazo en traversal (ledge grab, columpio, tap de empujón, bloques e interactuables fucsia)
está en [[#4.2 Verbos y piezas]].

Brazo **burst** y brazo **fuerte**: solo existe el nombre.

### 3.4 Tensiones de diseño

1. **La intención del Brazo de combate y lo implementado son opuestos**: la intención es sostener al
   enemigo en el aire; lo hecho te lleva a vos hacia él. Tutupa quiere arreglar el Brazo en combate.
2. ~~Puños contra Brazo~~ y ~~¿3 armas o 4?~~: resueltas el 2026-11-09, con la Espada como única arma.
3. **La idea de los Puños de "matar agarrado = cambiar de mundo" queda sin dueño.** Si importa, tiene
   que volver como modo de la Espada o como otra pieza. **[Propuesta de Claude]**

### 3.5 Scope de combate

| Mecánica | Estado | Scope | Origen |
|---|---|---|---|
| Espada (combos, taps, cargados, stab, X + salto) | E3 | Entra, **congelada** | Tutupa |
| Modos de la Espada (uno para X, uno para Y; flechas; desbloqueables) | Los tipos actuales existen en E2-E3; el cambio a dos modos, las flechas y el desbloqueo están sin implementar | Entra: **es la progresión del juego** | Tutupa (2026-11-09) |
| Input feel, Meter | E3 / E4 | Entra, congelada | Tutupa |
| Meter Boost, Sweet Spots, Finisher, Poise/Stun, Lock-on | E2-E3 | Entra | Tutupa |
| Parry + deflect, dodge, barra de escape | E2 | Entra; falta tunear jugando | Tutupa |
| Brazo normal, traversal e interactuables | E2-E3 | Entra (H1) | Tutupa |
| Brazo burst / fuerte | E0 | Abierto: especificar o cortar | [Propuesta de Claude] |
| Dagas, Puños | E0 | **Salen** | Tutupa (2026-11-09) |
| Mazo | legacy | **Sale** | Tutupa (2026-10-28) |
| Loadout X/Y | E2 | Con una sola arma no tiene qué elegir; su lugar lo toman los modos | [Propuesta de Claude] |
| Mejora de armas | E0 | Son los modos, combos y piezas desbloqueables de la Espada | Tutupa (2026-11-09) |

**[Propuesta de Claude]** Sacar el nodo del Mazo de `player.tscn` y del loadout. Borrar su código va
en un commit aparte.

Para cerrar H1, combate necesita: tunear parry, deflect, i-frames del dodge y barra de escape;
arreglar el stop del sweet spot; rehacer el HUD de combate; definir qué pasa cuando muere el
Player; **arreglar el Brazo en combate**. Y el **go/no-go de H1**, que vive en
[[#4.3 El go/no-go de H1]].

---

## 4. Traversal y los dos mundos

### 4.1 Qué es

Moverse es una **cadena de apoyos**: cada pared, enemigo, bloque o zona que tocás recarga el doble
salto y el airdash.

- **Rangos absolutos**: el wall jump sale de un rango fijo sin importar la velocidad de llegada.
- **El momentum es un exceso que se drena**: `bump_velocity` va encima de `move_speed` y baja por
  superficie. El floor slide lo regula.
- **Correr cuesta meter**: el sprint escala velocidad, salto, wall slide, wall jump y FOV, y se paga
  con la misma barra del combate. Hoy tiene el input apagado.

Las medidas para construir niveles (salto 11 m, doble 22 m, doble + dash 30 m, wall slide recto
24 m, reenganche entre muros a 11 m o menos) viven en [[Valores Traversal]] y son contrato.

### 4.2 Verbos y piezas

| Verbo | Estado |
|---|---|
| Movimiento base, salto y doble salto, dash de suelo | E3 |
| Airdash (empujón a 15°, no dash lineal) | E2 |
| Sprint (input apagado) | E2 |
| Wall slide / wall jump, Wall Bounce, Wall Impulse | E3 |
| Floor slide | E2 |
| Ledge grab, columpio al filo (Brazo, mantener L1) | E3 |
| Jalón del Brazo (tap de L1) | E2 |
| Rebote en enemigos, reset aéreo por kill | E3 |
| Launcher / aire | E2 |
| [[Cadenas]] | **E0 (stub)** |

| Pieza de nivel | Estado |
|---|---|
| [[Bloques]]: launch, dash, meter, maldición, world switch; el Brazo se cuelga de ellos | E2 |
| [[brazo-interactuables\|Interactuables del Brazo]] (fucsia): punto de agarre, riel, tubo giratorio, prisma de esquina | E2 |
| Spike Wall (viva, muerta o intermitente) | E2 |
| Sprint boost (tile) | E2 |
| [[Plataformas]] (viaje, giro, caída) | E1 |
| [[Impulse Area]] | E2 |
| [[Helping Hand]] (2 tipos hechos, 3 en concepto) | E2 / E1 |
| [[Checkpoints]] + Respawn Zone | E2 |
| [[Grieta]] | E3 |
| [[Landing Indicator]] / Occlusion Fade | E4 / E2 |

### 4.3 El go/no-go de H1

[[hitos]]: si la Espada + el world switch no se sienten bien, se rediseña en H1. Desde la V3 de
[[World Switch]], la pregunta es **"¿pelear para no caer al mundo muerto genera tensión?"**. Ni
combate ni traversal cierran H1 sin esto.

| Pieza | Para qué | Estado |
|---|---|---|
| Entrar a la fuerza al muerto | Que exista la amenaza | `Projectile.world_switch_on_player_hit` existe; el enemigo que lo usa está en implementación |
| Beat del golpe que te manda al muerto | Que se lea como mala noticia | Sin implementar |
| Salida garantizada (grieta a mano) | Que la entrada forzada no sea un softlock | `WorldRift.spawn()` existe; falta ponerla en el nivel |
| Salida ganada (rift enemy) | Que entrar por tu cuenta tenga costo | `rift_enemy.tscn` existe (reloj al primer golpe); falta el rediseño como pieza central |
| Muerto más difícil + más meter | Que valga la pena el riesgo | Sin números ni sistema |

**[Propuesta de Claude] Versión mínima para probar el go/no-go**, sin construir la V3 entera:

1. Un enemigo con proyectil de switch.
2. Hitstop + flash como beat del golpe.
3. Una grieta fija en la arena del muerto.
4. Un multiplicador de meter en el muerto (un knob).
5. Más enemigos agresivos sembrados en el muerto.

El rediseño del rift enemy y la cura escasa, después de saber si la tensión aparece.

> [!important] Bloque de cambio de mundo: destino al azar *(decisión de Tutupa, 2026-11-09)*
> Cada vez que golpeás un bloque de cambio de mundo, se sortea **dónde empezás** en el mundo muerto,
> entre 2 o 3 lugares. Todos los lugares tienen su salida: lo único que cambia es el punto de
> partida. Sin implementar.

### 4.4 Lo que sigue abierto del world switch

- El terreno de Terrain3D no cambia de textura (el intento lo dejó blanco; el diagnóstico está anotado).
- Si el eco pasivo (cáscara + humo) se reemplaza por el **pulso** de [[ideas]].

### 4.5 Scope de traversal

Traversal es el sistema más maduro del proyecto. **El riesgo no es que falte, es que sobre**:

1. Hay más verbos de los que un nivel de 10 minutos puede enseñar, y ningún nodo dice qué se enseña dónde.
2. Cadenas (E0) se superpone con la cuerda del Brazo y con la Helping Hand de columpio.
3. Hay piezas E1/E2 que nunca se probaron jugando: plataformas, Hold, airdash al borde, Wall Bounce con stick.
4. El sprint es un sistema completo sin input.

| Hito | Entra | Fuera |
|---|---|---|
| H1 | Lo que está en E3 + bloques launch/dash/world switch + grieta + checkpoint + una Helping Hand + spike wall | Cadenas, Helping Hands 2-4, Wall Impulse en espiral, sprint (o decidir si vuelve) |
| H2 | Plataformas, bloque meter/maldición, Hold, pulso del otro mundo si gana | — |
| H4 | Variantes de pieza por área (Castillo vertical, Averno con hazards y caedizas) | — |

*Toda la tabla es [Propuesta de Claude].* Además: escribir **qué verbo se enseña en qué tramo** de la Playa
(Beach → Outskirts → Ruina) antes de seguir el greybox. **[Propuesta de Claude]**

---

## 5. Enemigos

### 5.1 Qué son

**Criaturas con agenda propia** que viven en zonas, se pelean entre sí, enloquecen al morir y se
fusionan en bestias más fuertes. Conviene no matar a los cuerdos, porque los empujás a la locura.
Matar a un loco no le agrega nada nuevo al mundo.

| Pilar | Qué significa en juego | Dónde vive |
|---|---|---|
| Ecosistema de niveles 1-5 | Un ciclo = una muerte del Player. Dos del mismo nivel que mueren juntos vuelven fusionados en uno del nivel siguiente. | [[Ecosistema Vivo]] |
| Cordura por muerte | Solo en niveles 1-3: cada muerte cuesta cordura y sube la hostilidad. Del 4 para arriba están todos locos. | [[Ecosistema Vivo]] |
| Jerarquía y manada | 1-3 en grupo detrás del líder, 4 en manada, 5 solitario. Los de menos nivel esperan su turno. | [[Ecosistema Vivo]] |
| Zonas con techo calculable | Los 1-3 nunca salen de su zona; el valor de la zona (1/2/4/8/16 por nivel) fija el nivel máximo posible. | [[Ecosistema Vivo]] |
| El loco gana el 1v1, el cuerdo gana en número | Más locura = más armadura, menos esquive. Medido en 1340 peleas. | [[Pruebas de Pelea del Ecosistema]] |
| Tres cuerpos | Veloz, intermedia y fuerte. Veloz + fuerte es el único híbrido; la intermedia es comodín. | [[Capsulas]], [[Sinergia de Combinacion]] |
| Fuertes y peleles *(Tutupa, 2026-11-09)* | Las fuertes del juego son la veloz, la fuerte y las híbridas. **La intermedia se queda como pelele**: hacen falta enemigos débiles. A todos les falta más moveset, más armas, más individualidad y cosas especiales. | Tutupa |
| Se lee sin animación | Todo ataque fuerte carga con un aro cuyo color dice qué viene; el golpe se dibuja con slash cards. | [[Esfera]], [[Capsulas]] |
| El enemigo lee al jugador | Castiga la recuperación, se adapta al ritmo, no se mete en un combo ajeno. Igual entre enemigos. | [[IA]] |
| Mundos | Un mundo, ambos, alterna o sigue al jugador. Algunos voltean el mundo al morir o abren una grieta. | [[Afiliacion de Mundo]] |

### 5.2 Qué existe hoy

| Pieza | Estado | ¿Está en un nivel jugable? |
|---|---|---|
| Cápsula veloz / intermedia / fuerte: combo, dashes, proyectil, agarre con hold, pusher, uppercut, avance, slam; stats N1-N3 de Tutupa | E2 | Una de cada una en `prueba_nivel_5` (main scene), **sin ficha de ecosistema** |
| Esfera (el prototipo del que salieron los ataques de las cápsulas) | E2 | Una en `prueba_nivel_5` |
| Ecosistema: niveles, cordura, fusión, jerarquía, turba, zonas | E2, hito H2 | **Solo** en la [[Escena Prueba IA]] (F10) |
| Sinergia de combinación | E2, hito H2 | Solo en la arena de IA |
| Fórmula de peleas fuera de cámara (Lanchester, 88 % de acierto) | Medida, **no está en el código** | — |
| IA: LimboAI, director de ataques, lectura del Player, esquive, defensa | E2; esquive y engage aprobados jugando | Todos los enemigos de suelo |
| Familia `grounded_enemy` (humanoide UAL): `ranged_dead`, `hybrid_enemy`, `ultra_aggressive_enemy`, `world_switch_enemy`, `rift_enemy` | E2, casi todo sin tunear jugando | Dos sueltos en la main scene; el resto en `test_scene` |
| [[Dummy de Combos]] | E2 | Main scene |
| [[Orbe de Impulso]] | E2 | `stylized_scene_3` |
| [[Flying Enemy]] (sin ataque ni rol) | E1 | `test_scene` |
| [[Jefes]] | Solo una lista por hito | — |

### 5.3 Tensiones

1. **Dos familias de enemigos en paralelo, y la bóveda no dice cuál va a producción.**
   - [[Roster Enemigos]] sigue con Melee Living + Ranged Dead + Armored, todos sobre `grounded_enemy`.
   - El trabajo de los últimos meses es sobre las cápsulas, que [[Roster Enemigos]] ni menciona.
2. **El ecosistema es H2, pero se está desarrollando ahora, con H1 abierto.**
   - Los enemigos de la Playa siguen sin integrarse en la ruta ([[Playa]] > Pendiente).
   - El ecosistema ya va por la decimotercera tanda de peleas medidas.
3. **Conviven dos sistemas de hostilidad.**
   - Los enemigos sin ficha usan la tabla de [[Hostilidad]].
   - Entre criaturas con ficha manda `Creature.can_attack`.
4. **Tres estados de cordura contra cinco niveles.** [[Mascaras y Cordura]] sigue con Sane / Not so sane / Insane.
5. **En el otro mundo los enemigos no pueden pelear entre ellos**: los hitbox comparten máscara ([[IA]]).
   Choca con el ecosistema que "sigue vivo del otro lado" y con la idea de terror.
6. **La armadura dejó sin rol al [[Armored Enemy]].** Existía "para enseñar ataques que rompen defensa",
   pero hoy ningún golpe del Player stunea a través de la armadura de nacimiento.
7. **El arte pedido no coincide con lo que hay.** [[Enemigos Arte]] y [[Historia]] piden portadores de
   máscaras rotas (humanos que se vuelven animales). Las cápsulas son greybox.

### 5.4 Scope de enemigos

*Todo esta subsección es [Propuesta de Claude].*

**V1.0 = tres cuerpos, cinco niveles y pocas piezas especiales.** La variedad sale de cuerpo × nivel ×
fusión × cordura (ya son 7 variantes por nivel), no de tipos nuevos.

| Entra | Por qué |
|---|---|
| Veloz, intermedia y fuerte, con el cuerpo final que se decida en H3 | Son el roster real; reemplazan a Melee Living / Ranged Dead / Armored |
| Ecosistema con zonas en todas las áreas | Es lo que hace único al juego |
| Fórmula de peleas fuera de cámara | Sin ella el ecosistema solo existe donde mira el jugador |
| Enemigo de world switch, rift enemy y proyectil de switch como **modificadores** de un cuerpo | Son las fuentes de world switch que se ganan peleando (y el go/no-go) |
| Orbe de impulso | Pieza de traversal barata y ya hecha |
| Rematar o dejar inconsciente | Hace que matar sea una decisión: es la tesis jugada |
| Niveles 4-5 con **un solo** verbo de terror (brazo que agarra **o** seguirte de mundo) | Que huir no sea gratis, sin pagar la movilidad completa |
| 3 jefes + batalla final | Ya están en el roadmap |

| Congelado o afuera | Por qué |
|---|---|
| Flying Enemy | E1, sin rol; reabrir si un área lo pide |
| `ranged_dead`, `hybrid_enemy` y `ultra_aggressive_enemy` como prefabs propios | Las cápsulas cubren melee, ranged e híbrido; el ultra es un nivel 5 |
| Rescatista con cuerda | Contra-mecánica sin diseño cerrado |
| Extremidades, colores y cortes | La propia idea dice que es "el sistema más caro del juego". Como mucho, el paso 1 (color sobre una extremidad que ya existe), después de H3 y si sobra tiempo |
| Enemigo de n patas, memoria social, ruido | Ideas, no comprometidas |

---

## 6. Historia

### 6.1 Lo decidido

- **Premisa:** una isla donde se mezclan la vida y la muerte. El jugador es un neutro con una
  **máscara completa** y busca revivir.
- **Máscaras:**
  - Completa: cruza umbrales (justifica el world switch).
  - Rota: pierde la razón (los enemigos).
  - Intacta: los NPCs, que afectan el final.
- **Twist 1 (el nombre):** el jugador robó máscaras de NPCs para mantener la suya cuerda, y eso los condenó.
- **Twist 2:** hay otros con la misma máscara. Un amante le dice "¿pensabas que eras el único?".
- **El robo de máscara es un verbo jugable**, no una opción de menú.
- **Finales:** no hay uno correcto. Quién revive depende de a quién ayudaste y a quién le robaste. Los
  flags se fijan en H2 y se cosechan en H5.
- **Ruta:** zonas 0-5, X e Y, ver [[Mapa de Zonas]]. *(2026-12-29; antes Playa → Castillo → Averno → Final, con un jefe por área.)*

| Historia | Mecánica que la sostiene |
|---|---|
| La máscara completa cruza umbrales | World Switch, Grieta |
| Máscaras rotas = locura | Cordura por muerte y niveles 1-5 (implementado, E2) |
| El jugador es uno más | Las mismas reglas de muerte y fusión; los enemigos altos lo igualan en movilidad (idea) |
| Robar máscaras | Verbo de H2, sin diseño mecánico |
| Egoísmo | Rematar o dejar inconsciente (idea) |

### 6.2 Lo que falta

[[Historia]] tiene 30 líneas. Sin definir:

- Quién es el jugador antes de la isla y por qué quiere revivir.
- Qué representa cada área.
- Quiénes son los jefes y los NPCs de máscara intacta.
- Quién es el amante.
- Cómo funciona el robo como verbo.
- Cómo se cuenta la historia (hoy no hay ningún sistema de texto).

Y la pregunta que conecta los dos twists: **¿qué pasa si el jugador no roba? ¿Pierde cordura?**

**[Propuesta de Claude]**

- Para V1.0 alcanzan: premisa, 4 jefes con identidad, 3-5 NPCs de máscara intacta, el robo como
  verbo, la línea del amante y 2-3 finales por flags.
- Se cuenta sin cinemáticas: diálogo corto de NPC más ambiente.
- Antes de H2 hace falta **una página** con quién es el jugador, qué es cada área, quiénes son los
  jefes y qué pasa si no robás.

---

## 7. Ideas

[[ideas]] tiene 24 filas. Agrupadas:

| Grupo | Ideas | Lectura |
|---|---|---|
| A. Mundo muerto riesgo/recompensa | Muerto riesgo/recompensa, cura por golpear enemigos con máscara, más meter en el muerto, jefes que fuerzan el switch, salvavidas del bloque negro, pulso, indicadores de proyectiles | Ya es dirección decidida (World Switch V3): varias filas son su implementación |
| B. Ecosistema y locura | Fusión + cordura + jerarquía, rematar o inconsciente, rescatables de Rain World, terror ante niveles altos, extremidades | La fusión ya está en E2. Su scope está en [[#5.4 Scope de enemigos]] |
| C. Combate y armas | Punto de inflexión, Mazo que raspa, combo de Dagas, combo que escala, rally | Fuera de V1.0 salvo decisión de Tutupa; la del Mazo quedó colgada con el Mazo legacy |
| D. Bloques | Dañinos, negro oculto, negro aleatorio | Chicas; candidatas a H2 |
| E. Enemigo de n patas | IK por pata | Post-V1 por costo de arte |
| F. Ya implementadas | "Brazo" y "Lock-on de marcado" | Hay que sacarlas de ideas |

**[Propuesta de Claude]**

- Sacar el grupo F de ideas.
- Pasar el grupo A al kanban como la V3 del switch. Dentro de A siguen siendo idea el pulso, los
  indicadores y el jefe que fuerza el switch.
- **La tensión más grande sin resolver es del grupo B**: cuánto crece el jugador al matar contra cuánto
  escala el mundo. Si el jugador crece más rápido, el dilema muere y con él la tesis. Hay que medirlo
  como se midió la fórmula de peleas.

---

## 8. Scope por hito

*Consolida las secciones de arriba. Las asignaciones de hito que no están en [[hitos]] son [Propuesta de Claude].*

| Hito | Qué entra |
|---|---|
| **H1 — Vertical Slice** (10 min de Playa con Espada) | Espada congelada. Tunear parry, deflect, dodge y escape. Arreglar el stop del sweet spot. HUD de combate. Muerte del Player. Brazo de combate cerrado. Go/no-go mínimo del world switch. Traversal en E3 + bloques launch/dash/switch + grieta + checkpoint + una Helping Hand + spike wall. Tabla de qué verbo se enseña dónde. Las tres cápsulas N1-N2 colocadas en la ruta + enemigo de world switch. **Tuning del ecosistema congelado hasta cerrar la puerta.** |
| **H2 — Sistemas completos** | Modos de la Espada en las flechas + desbloqueo de modos, combos y piezas. Brazo burst/fuerte o su corte. Bloque de cambio de mundo con destino al azar. Más moveset e individualidad para los enemigos. Plataformas, bloques meter/maldición, Hold, pulso si gana. Ecosistema en niveles reales con fórmula fuera de cámara, hurtbox por mundo y hostilidad/cordura unificadas. Rematar o inconsciente. Jefe Playa (template de jefes). NPCs, robo de máscara, flags y la página de historia **antes** de arrancar H2. |
| **H3 — Arte vertical** | Máscara, personaje final, toon shader, kit Playa. Cuerpo final de los tres tipos de enemigo con máscara rota legible. |
| **H4 — Producción** | Castillo, Averno, jefes 2 y 3. Variantes de pieza de traversal por área. Niveles 4-5 con su verbo de terror. NPC de midgame. |
| **H5 — Final** | Área final, twist, batalla final, finales, audio, QA, demo, Steam. |

**Sale o queda congelado:** Dagas y Puños *(Tutupa, 2026-11-09)*, Mazo, Cadenas, Flying Enemy, los prefabs propios de la familia
`grounded_enemy`, Rescatista, extremidades (salvo el paso 1), enemigo de n patas, ideas de los grupos
C y E. *(Dagas, Puños y el Mazo los sacó Tutupa; el resto es [Propuesta de Claude].)*

**Lo que más consume si entra entero:**

1. Extremidades y evolución.
2. Terrores 4-5 con movilidad completa.
3. Robo de máscara + NPCs + flags + finales.
4. Textura del terreno al cambiar de mundo.

*(Dagas y Puños estaban en esta lista; salieron el 2026-11-09.)*

**Lo que más ayuda al scope:**

- Congelar lo que ya está en E3.
- Cerrar el feel de las piezas E1/E2 antes de sumar piezas nuevas.
- Cortar Cadenas.
- ~~Decidir Puños contra Brazo.~~ Resuelto: una sola arma (2026-11-09).
- Elegir una sola familia de enemigos.

---

## 9. Preguntas para Tutupa

Ordenadas por cuánto destraban. Están todas las preguntas de las tres secciones. Donde la bóveda o el
código ya responden algo, va debajo como **Lo que hay escrito**. Si no hay nada escrito, la pregunta
queda sin respuesta: no se completó nada suponiendo.

**Bloquean H1**

1. ¿Las cápsulas son el roster de producción y la familia `grounded_enemy` (Melee Living, Ranged Dead,
   Armored, híbrido, ultra) queda como legado?
2. ¿El ecosistema entra en el slice de H1 o se congela hasta H2?
   > [!success] Respondida por Tutupa (2026-11-09)
   > Entra: enemigos, niveles, líder, manada y zonas están listos, y lo siguiente es llevarlos al
   > primer nivel.
3. ¿La versión mínima del go/no-go ([[#4.3 El go/no-go de H1]]) alcanza para probar la tensión?
4. ¿El sprint vuelve, o el meter queda solo para combate?
   > [!note] Lo que hay escrito (en parte)
   > [[Sprint]] dice que el input está desactivado **temporalmente** (`sprint_input_enabled = false`),
   > que vuelve prendiendo ese knob y que, cuando vuelva, sigue en el meter button. No dice si vuelve
   > ni cuándo: eso sigue siendo tuyo.

**Definen V1.0**

5. ¿Puños sigue siendo un arma o lo absorbe el Brazo?
   > [!success] Respondida por Tutupa (2026-11-09)
   > Ni una cosa ni la otra: Dagas y Puños salen. La Espada es la única arma.
6. ¿El Brazo de combate te acerca a vos (como hoy) o sostiene al enemigo (como dice la intención)?
7. ¿Brazo burst y fuerte siguen en el plan?
8. ¿Los tipos del menú de pausa son debug o el sistema de mejora de armas?
   > [!success] Respondida por Tutupa (2026-11-09)
   > Son la progresión: un modo para X y uno para Y, cambiados con las flechas jugando, y modos,
   > combos y piezas que se desbloquean.
9. ¿Los niveles 4 y 5 entran en V1.0, o el techo del juego es el nivel 3?
10. ¿Cortamos Cadenas?

**Diseño de fondo**

11. ¿Qué pasa si el jugador no roba máscaras? ¿Pierde cordura?
12. ¿Cuánto crece el jugador al matar contra cuánto escala el mundo?
13. ¿Algún golpe del Player stunea a través de la armadura de nacimiento?
    > [!note] Lo que hay escrito (la parte de hecho)
    > **Hoy, ninguno.** [[Stun]] (tu decisión del 2026-11-04): mientras le queden puntos de armadura,
    > ningún golpe stunea, salvo los que tienen `StunSettings.breaks_madness_armor`. En el código ese
    > flag solo está prendido en dos ataques **enemigos**: el uppercut de la fuerte y el dash launcher
    > de la veloz. Los golpes del Player sí **gastan** la armadura (X 0.75 y Y 1.25 puntos por golpe),
    > así que se rompe pegándole. En [[Ecosistema Vivo]] dijiste "van a haber golpes específicos por
    > enemigo que rompan esa armadura". Lo que sigue abierto es si el Player tiene que tener alguno,
    > que es lo que le daría rol al [[Armored Enemy]].
14. ¿Cordura de tres estados o la cordura continua 0-1 del ecosistema?
15. ¿Qué cuerpo final llevan los tres tipos de enemigo: humanos con máscara rota, animales o formas abstractas?
16. ¿El amante es el NPC de midgame de la bóveda vieja o un personaje nuevo?
17. ¿Los grupos A y F de ideas pasan al kanban o se borran?

---

## Anexo: la bóveda contra sí misma

Contradicciones de documentación encontradas al armar esta nota. No son decisiones de diseño: son
notas desactualizadas. **No se corrigió ninguna.**

| Nota | Dice | La realidad |
|---|---|---|
| [[hitos]] | H2 "Mazo, Dagas jugables"; V2.0 cuenta el roster con el Mazo | El Mazo es legacy desde 2026-10-28 |
| [[Brazo]] | Frontmatter en H2 | Ya entró en H1 |
| [[Espada]] | "El hitbox cuelga del hueso y el arco lo dibuja su `AttackClip`" | Más abajo (2026-10-28): la slash card es el golpe y los clips de combate ya no se reproducen |
| [[Combate]] | El esquive enemigo "todavía no existe"; pide "probar y tunear Espada X/Y" | Existe desde 2026-10-22; la Espada se aprobó el 2026-08-27 |
| [[Meter Boost]] | La intro dice que al tope "duplica" | Más abajo: ×2.5 |
| [[Espada]] | La habilidad especial "existe parcialmente" | Nadie dice qué falta |
| [[Espada]], [[Diccionario]] | El X cargado de suelo "rompe armadura" | Ningún golpe del Player tiene `breaks_madness_armor`: el X cargado gasta puntos de armadura como cualquier golpe, pero no stunea a través de ella ([[Stun]] > Armadura, 2026-11-04) |
| [[Playa]] | La main scene es `world/lvl_1_v_0_1.tscn` | `project.godot` apunta a `prueba_nivel_5`; también existe `playa_escombros/`, que no se menciona |
| [[Arquitectura Godot]] | "CameraRig, proyección ortogonal" | [[Decisiones Congeladas]]: cámara en perspectiva que rota 360° |
| [[Bloques]] | Spike Wall "naranja vivo / morado muerto" | Convención vieja; hoy turquesa/petróleo con glow fucsia/lima |
| [[Exploracion]] | `status: draft` desde agosto | — |
| [[Roster Enemigos]] | Roster H1 = Melee Living, Ranged Dead, Armored | No menciona las cápsulas ni la esfera |
| [[Enemigos]] | "Roster H1: diseño/prefab pendiente" | Hay 14 escenas de enemigos |

## Relacionado

- [[README]]
- [[hitos]]
- [[Decisiones Congeladas]]
- [[Presupuesto Tiempo]]
- [[ideas]]

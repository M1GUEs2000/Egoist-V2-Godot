---
title: Backlog
tags:
  - egoist
  - tareas
status: active
---

# Backlog

Fuente de todas las subtareas (plugin **Tasks**). Cada tarea es una linea `- [ ]` con su **etapa** (la casilla) y el/los **nodo(s)** al final como `[[wikilink]]`. Las vistas se arman solas en [[tareas]].

Etapas (casilla → estado del ciclo E0-E4): `[ ]` Por implementar (E0) · `[/]` Implementacion (E1) · `[t]` Tuning (E2) · `[f]` Tuning final (E3) · `[x]` Completada (E4). Cambiar de etapa = clic en la casilla (cicla en orden). Para ver las tareas de un nodo, mira sus backlinks o filtra `description includes <Nodo>`.

## Tareas

- [x] Atacar desde la pared: golpe solo de torso sobre el loop del wall slide (el maniqui no se despega del muro) y tope de los dos primeros golpes del combo aereo — [[Wall Slide y Wall Jump]] [[Player]] ✅ 2026-08-27
- [ ] Espada: quitar del codigo que matar con X cargado devuelva 1 barra (`PlayerMeter.gain_on_kill`, `meter_charged_kill_window`); ya salio del diseño (2026-12-29) — [[Espada]] [[Meter]]
- [ ] Definir que pasa tras la muerte del player (hoy solo estado global) — [[Combate]]
- [ ] Ecosistema: resolver las peleas que el jugador no ve con la formula medida (Lanchester, 88 % de acierto en 1340 peleas): funcion en `EcologyTuning` con sus numeros como knobs y uso desde `EcosystemPopulation` — [[Ecosistema Vivo]] [[Pruebas de Pelea del Ecosistema]]
- [ ] Rediseñar el HUD de combate: armas, meter, combo y cooldowns — [[Combate]]
- [x] Decidir el knockback de golpes normales — [[Combate]] ✅ 2026-08-04
- [x] Implementar Visual de mundos (WorldVisual: 2 Environments + lerp) — [[Colores de mundo]] ✅ 2026-08-04
- [x] Scan de cambio de mundo: tunear world_scan_tuning (velocidad, radio, brillo/trama, luz) y validar que la revelacion barrida no rompa el feel del switch — [[World Switch]] ✅ 2026-08-04
- [/] Crear prefabs/escenas: player, melee, ranged, armored, bloques y pickups — [[Enemigos]] [[Arquitectura Godot]]
- [t] Greybox del primer tramo de Playa: `lvl_1_v_0_1.tscn` es la escena principal con ruta modular, Player, HUD y pickups de switch; falta integrar el roster H1 y validarlo jugando — [[Playa]]
- [ ] Playtest externo con 2-3 personas — [[Playa]]
- [ ] Ragdoll de aterrizaje: headless + tunear pose acostada, radio GroundSense, getup/spin/gravity — [[Stun]] [[Enemigos]]
- [x] Reset aereo por kill/carga: probar doble salto/airdash por kill + reduccion de caida por cargas — [[Reset Aereo por Kill]] ✅ 2026-08-04
- [x] Dash del bloque verde: probar el daño al atravesar — [[Bloques]] ✅ 2026-08-04
- [x] Rebote en enemigos: probar el push sin dañar — [[Rebote en Enemigos]] ✅ 2026-08-04
- [ ] Mazo aereo: probar AOE cilindrico + slam_bounce, rebote del jugador arriba+adelante, combo X de 2 — [[Mazo]]
- [x] Espada X/Y: iterar combos/angulos/ventanas + mano orbital; tunear sword_tuning — [[Espada]] [[Combate]] ✅ 2026-08-04
- [ ] Mazo: probar combos jugando; loadout X/Y + placeholder — [[Mazo]]
- [x] Sweet spots de la Espada: crear el efecto extra que se dispara al SOLTAR el cargado en el momento justo (timing, no nivel maximo), para TODOS sus cargados (X/Y, terrestre y aereo) — heredan del ataque cargado, no del base — [[Espada]] [[Combate]] ✅ 2026-08-04
- [ ] Sweet spots del Mazo: crear el efecto extra que se dispara al SOLTAR el cargado en el momento justo (timing, no nivel maximo), para TODOS sus cargados (X/Y, terrestre y aereo) — heredan del ataque cargado, no del base — [[Mazo]] [[Combate]]
- [x] Movimiento del player: tunear player_tuning (momentum, dash, wall slide/jump, gracia) — [[Movimiento Base]] ✅ 2026-08-04
- [t] IA por hostilidad: tunear percepcion/FLEE-HIDE jugando — [[IA]]
- [x] Stun universal + spike wall: probar en player y enemigos — [[Stun]] [[Combate]] ✅ 2026-08-04
- [t] Enemigo de world switch: probar latido, fogonazo de muerte y su costo (vida/stun) jugando — [[Afiliacion de Mundo]] [[World Switch]]
- [t] Combo entre dos armas: verificar sin daño fantasma por cancel_routines — [[Combate]]
- [x] Corregir la propiedad de las señales de Mover: al iniciar un recorrido nuevo, `mover_cancelled(SUPERSEDED)` del recorrido reemplazado no debe quemar los slots diferidos ni cerrar el bookkeeping del `AttackMovementProfile` nuevo — [[Mover y Floater]] [[Espada]] [[Combate]] ✅ 2026-08-14
- [x] Hacer que `PlayerCombat.cancel_input()` descarte el press/cargado sin ejecutarlo al recibir stun o volver al spawn; hoy delega en `InputBuffer.release()` y puede disparar el hold cancelado — [[Input Feel]] [[Stun]] [[Combate]] ✅ 2026-08-04
- [x] Impedir que se empiece a cargar otro ataque mientras sigue ejecutándose un cargado; además, proteger el cierre tardío de la Y cargada aérea para que una rutina anterior no apague el estado de otra — [[Input Feel]] [[Espada]] [[Combate]] ✅ 2026-08-04
- [/] Occlusion fade de camara: tunear feel/valores — [[Occlusion Fade de Camara]]
- [x] Tunear el bloom del glow (WorldEnvironment) jugando — [[Combate]] ✅ 2026-08-27
- [x] Verificacion headless del batch (--import, --quit-after 2) — [[Arquitectura Godot]] ✅ 2026-08-27
- [t] I-frames del dodge del player: implementados (dodge_iframe_duration, gate en Player.try_apply_stun + Hurtbox.can_receive_hit vía dash.is_invulnerable). Falta tunear el valor jugando; el esquive enemigo (EVADE) tiene i-frames desde 2026-11-04 (`evade_iframe_fraction`, ver [[Comportamientos]]) — [[Combate]] [[Stun]]
- [x] Entender y documentar el stun threshold efectivo: el umbral instantaneo (`power >= threshold`) se reemplazo por el medidor de poise — [[Stun]] [[Combate]]
- [x] Poise (stagger): correr headless del medidor nuevo — [[Stun]] [[Combate]] ✅ 2026-08-04
- [x] Poise: tunear reservas por enemigo, poise por arma/ataque, drenaje, escalera de degradacion y el fogonazo blanco del golpe absorbido — [[Stun]] [[Combate]] [[Espada]] [[Mazo]] ✅ 2026-08-04
- [t] Hostilidad/ecosistema: hacer que todos los enemigos consideren al ultra agresivo tambien como enemigo valido y validar el targeting sin flip-flop grave — prefab `ultra_aggressive_enemy.tscn` + score de utility (proximidad/compromiso) + stuck-check; falta headless y tunear pesos/stats jugando — [[Ultra Agresivo]] [[Ecosistema Vivo]] [[IA]]
- [t] Enemigo hibrido: seleccion por bandas/pesos implementada — cerca combo, media lunge cargado, solape lunge/proyectil y lejos proyectil; `AttackLoadout` inyectable + `hybrid_enemy.tscn` con WorldSwitchTrigger ON_DEATH. Falta tunear bandas/cadencia/lunge jugando — [[Ataques Enemigos]] [[Ranged Dead]] [[World Switch]] [[IA]]
- [x] VFX de presencia para enemigos y objetos: humo + afterimages (capa constante) y borde encendido que late, con el humo enganchado al pulso (capa por pulsos) — cascara `other_world_shell.gdshader` en `WorldMembership`; el cuerpo fuera de mundo ya no desaparece; falta headless y tunear tiempos/intensidades jugando — [[Enemigos]] [[Objetos Golpeables]] [[Colores de mundo]] [[Afiliacion de Mundo]] ✅ 2026-08-04
- [ ] Activity enemiga: implementar una actividad idle real dentro del comportamiento enemigo y definir cuando cae a `ACTIVITY` vs `ROAM`/`GUARD` — [[Comportamientos]] [[IA]]
- [x] Camara que rota: implementado offset de yaw por stick (`camera_left`/`camera_right`) libre (360°, sin clamp ni recentrado automatico) sobre `center_yaw`; falta headless, tunear `yaw_speed` jugando y el centro por area (hoy `center_yaw` es fijo) — [[Camara]] ✅ 2026-08-04
- [x] Zoom de camara en lock-on: la distancia escala segun separacion jugador-target (`lock_zoom_min_distance`/`lock_zoom_max_distance` entre `lock_zoom_near_separation`/`lock_zoom_far_separation`) y el yaw ya no orbita a la espalda del jugador; falta headless y tunear `lock_focus_weight`/rango de zoom jugando — [[Lock On]] ✅ 2026-08-04
- [ ] Arreglar el agarre del brazo en traversal — [[brazo-traversal|Brazo Traversal]]
- [/] Brazo normal (combate): `arm_tap_sequence.tres` con 3 `AttackStep` sin repeat, un golpe por press (sin rafaga); sin limite de golpes ni recarga (solo la cadencia); sin tiron: el puño solo pega, con floaters en el aire (`air_hit_player_floater` / `air_hit_enemy_floater`); falta tunear jugando — [[brazo-combate|Brazo Combate]]
- [ ] Brazo burst y brazo fuerte (launcher): dos variantes nuevas del Brazo, cada una con su propio `AttackSequence` y tuning (usos/cargas, cadencia, daño); pendiente de especificar — [[Brazo]] [[brazo-combate|Brazo Combate]]
- [/] Enemigo de la grieta: su reloj arranca con el PRIMER golpe recibido (no es un timer suelto); al cumplirse se va al otro mundo y deja una [[Grieta]] cruzable donde estaba, de un solo uso y con ventana antes de cerrarse. Irse no voltea el mundo de nadie: cruzar la grieta si. Modulos `RiftSpawner` + `WorldRift` (detonable por cualquier sistema, no solo por este enemigo) + prefab `rift_enemy.tscn`; falta headless y tunear jugando el delay, la ventana y la lectura visual — [[Grieta]] [[World Switch]] [[Afiliacion de Mundo]]
- [/] Enemigo con proyectil de world switch: variante de `RangedAttack`/`Projectile` que cambia el mundo al impactar al JUGADOR (`world_switch_on_player_hit` en `Projectile`); falta headless y armar el `projectile_scene` con el flag activo — [[World Switch]] [[Ataques Enemigos]]
- [f] EVADE enemigo (esquive humano): aprobado jugando — salta hacia atras (recto o diagonal, sorteado), distancia tuneable con evade_distance; i-frames desde 2026-11-04 (`evade_iframe_fraction`). Faltan juice y edge cases — [[Comportamientos]] [[IA]] [[Stun]]
- [f] Engage en rango: aprobado jugando — el melee entra, pega, retrocede de cara y orbita en vez de plantarse encima. Faltan juice y edge cases — [[Comportamientos]] [[IA]]
- [x] Giro comprometido del combo: aprobado jugando — combo_turn_speed entre golpes, combo_swing_turn_speed durante el swing — [[Comportamientos]] [[IA]] ✅ 2026-08-27
- [/] Animacion del player sobre el maniqui UAL: `PlayerAnimationController` (locomocion Idle/Walk/Sprint, ninja jump, wall slide con rotacion a la pared, stun con pose congelada, arma en mano via BoneAttachment3D) + clips por golpe de Espada/Mazo via `WeaponBase.visual_clip_started`, escalados a la duracion mecanica; probe verde (`probe_animaciones_player`, 30 fases). RESUELTO el maniqui al reves (180° en Y sobre `UAL2_Standard` dentro de `Visual`, player y enemigo; `face_wall` re-invertido) — re-validar jugando. **Ademas el wall slide se ve HORIZONTAL y debe ser vertical**: los clips `Slide_*` de UAL2 son un derrape de piso (acostado); rotar la pose para deslizar de pie contra el muro o reemplazar por una pose vertical propia. Despues: tunear grip del arma en mano (`hand_attach_*`), umbrales/blend, tramos de stun, y re-ubicar el fogonazo de poise-chip — [[Player]] [[Animacion Espada]] [[Animacion Mazo]] [[Animacion]]
- [/] Animacion enemiga — RESUELTOS el maniqui al reves (180° en `UAL2_Standard`) y la espada sin anclar (opcion A: `BoneAttachment3D` en `hand_r` con copia del `BladeMesh`, arma orbital invisible con hitbox intacto, por codigo en `EnemyAnimationController` asi lo heredan todos los prefabs); probe verde (`probe_animaciones_ia`, fase `arma_en_mano`). Falta re-validar jugando y tunear el grip (`hand_attach_*`) — [[Animacion]] [[Enemigos]]
- [x] Estela de la Espada: `SwordTrail` procedural (tira de `ImmediateMesh` muestreada del hueso `hand_r`, gradiente + erosion por ruido). Se prende y apaga con la ventana de dano de la hoja, asi que sale sola en los dos combos, los cuatro taps, el X cargado y la Y cargada. Tuneado `sword_trail_tuning.tres` jugando: `lifetime`, `max_segment_length` contra la velocidad real del swing, y el gradiente — [[Trail]] [[VFX]] [[Espada]] ✅ 2026-08-27
- [ ] H3: rim light contextual del jugador: la linea de outline debe reemplazarse por el color de una luz local cercana, con intensidad por proximidad. Requiere resolver el puente entre el postproceso de outline y las luces/materiales del personaje final; no se mantiene ninguna capa experimental en el player hoy — [[VFX]] [[Personaje y Mascara]]
- [ ] H3: cambiar la estela procedural de la Espada por una **slash card** — mesh de arco autorado con UV espejada y textura channel-packed, en las capas base / highlight / support. Es el intercambio inverso al de hoy: la card deja DIRIGIR la forma del corte (no queda atada al recorrido del arma) a cambio de alinearla a mano contra cada animacion. Por eso espera a H3, cuando los ataques de Espada esten hechos en Blender y haya animacion final que valga la pena alinear. Del marco de capas, la que mas se nota y hoy no existe es el **highlight**: mas chico, mas brillante y con el taper agresivo que le corresponde a una espada — [[Trail]] [[Animacion Espada]] [[Espada]]
- [x] Retirar el fallback FSM de GroundedEnemy (use_simple_fsm + _update_fsm / _process_*): LimboAI es el backend unico — [[IA]] ✅ 2026-08-27
- [x] Lock-on vertical: ultimos detalles de rango/angulo/reticle para enemigos aereos + indicador de aterrizaje del target cuando corresponda — [[Lock On]] [[Landing Indicator]] ✅ 2026-08-27
- [x] Bloques traversal: probar combinaciones, glow por proximidad e impulsos — [[Bloques]] ✅ 2026-08-27
- [x] Arreglar el tap adelante y atras: debe dispararse solo con el input del tap, no cuando el joystick pasa por esa direccion al dar una vuelta — [[Input Feel]] [[Movimiento Base]] ✅ 2026-08-14
- [x] Agrandar la hitbox del rebote en enemigos — [[Rebote en Enemigos]] ✅ 2026-08-27
- [x] Convertir el sprint en estado de velocidad: sostener el boton para mantenerlo y que consuma meter mientras dura, en vez de cargar y quedar activo gratis. HECHO (2026-07-28): ademas se descongelo el nivel en el aire, asi soltar apaga la carrera en pleno salto. Tuneado jugando `sprint_meter_drain_per_second` — [[Sprint]] [[Meter]] ✅ 2026-08-27
- [x] Meter por arma: la ganancia por golpe/kill salio de `PlayerTuning` y vive en el `.tres` de cada arma. Espada y Mazo separados de verdad — [[Meter]] [[Espada]] [[Mazo]] ✅ 2026-08-27
- [x] Cobrar el Y cargado terrestre (launcher) de Espada y Mazo: 1 barra, sin barra cae al tap. Jugado el balance — [[Meter]] [[Espada]] [[Mazo]] ✅ 2026-08-27
- [x] Preview de gasto del meter en el HUD: el tramo que un cargado va a consumir late sobre las barras, con el color del glow del arma. Jugado el ritmo del latido y los alphas — [[Meter]] [[Combate]] ✅ 2026-08-27
- [x] Decidir si el meter button debe cobrar dos veces: sostenerlo moviendose paga el drenaje del sprint Y el costo del tap direccional, porque son el mismo boton. Salidas: descontarle al tap lo que ya cobro el sprint, cobrar solo el mayor de los dos, o dejarlo asi si al jugarlo se siente bien — [[Meter]] [[Sprint]] [[Taps Direccionales]] ✅ 2026-08-14
- [x] Verificar headless los cambios de meter/sprint del 2026-07-28: se commitearon sin `--import` (no habia Godot en la maquina) — [[Meter]] ✅ 2026-08-14
- [x] Tunear valores finales de wall slide, wall impulse y sprint — [[Wall Slide y Wall Jump]] [[Sprint]] ✅ 2026-08-27
- [x] Arreglar las pendientes al BAJAR: NO era el snap (0.6 alcanza) ni `floor_max_angle` (las rampas llegan a 43.6°, tope 45°) ni el Terrain3D. Medido con sonda en `lvl1-003`: bajando, `move_and_slide` termina el frame despegado y no registra colision — el piso lo repone `apply_floor_snap`, que no deja entrada, asi que `World.on_solid_floor` veia la lista vacia y devolvia false ~la mitad de los frames mientras `is_on_floor()` decia true. Eso ponia `air_state` en AIRBORNE intermitente: pose aerea parpadeante, salto en pendiente sin poder cargarse (salia aereo al maximo) y step-up muerto. Quieto en la misma rampa nunca fallaba. Fix: lista vacia = suelo real. Aprobado jugando; los enemigos heredan el arreglo via `GroundLocomotion` — [[Movimiento Base]] [[Traversal]] ✅ 2026-08-14
- [x] Ver por que los traversal blocks no iluminan al terreno ni al cesped: su luz/glow de proximidad no llega al Terrain3D ni al shader del cesped nuevo. Revisar si el cesped y el terreno responden a luces puntuales o si el toon shader las descarta — [[Bloques]] [[Cesped]] [[VFX]] ✅ 2026-08-14
- [x] Fundacion tecnica Godot: proyecto 4.7, autoloads, estructura feature-based, Health/Hurtbox/Hitbox, tuning — [[Arquitectura Godot]]
- [x] Particulas greybox: polvo al correr, polvo wall-slide y dash brillante — [[Movimiento Base]]
- [x] Precedencia rebote-vs-slam del Mazo — [[Rebote en Enemigos]] [[Mazo]]
- [t] Plataforma componible: viaje, giro y caida por exports — [[Plataformas Moviles]] [[Traversal]]
- [ ] Arreglar el stop del sweet spot — [[Sweet Spots]] [[Combate]]
- [ ] Autoridad del cuerpo del player: hoy `_physics_process` ya ordena por prioridad (stun > arm_grab > pusher > mover TOTAL > dash > normal) pero no tiene nombre, y el trio `wall_slide.cancel()` / `floor_slide.cancel()` / `enemy_bounce.cancel()` esta copiado en 10 lugares de `player.gd`; cada metodo que toma el cuerpo (`apply_stun`, `bump`, `force_dash`, `request_mover`, `request_float`) elige a mano su propio subconjunto de cancelaciones. De ahi salieron dos bugs ya documentados en el codigo: el `only_floater` que cancelaba el wall slide en silencio y el float pedido durante el dash. NO es una FSM: es (a) colapsar el trio en `_cancel_surface_states()` y (b) nombrar la prioridad que ya existe, mismo movimiento que hizo [[Plan Autoridad Vertical]] para el eje Y — [[Movimiento Base]] [[Combate]]

## Relacionado

- [[tareas]]
- [[hitos]]
- [[ideas]]
